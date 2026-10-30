import json
import os
from pathlib import Path
import subprocess
import sys
import threading
import time
import tempfile
import unittest
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HELPER = Path(__file__).resolve().parents[1] / 'scripts/swing-http.py'
SECRET = 'unique-private-token'
PASSWORD = 'unique-private-password'


class Handler(BaseHTTPRequestHandler):
    target_hits = []
    def log_message(self, *args):
        pass
    def do_GET(self):
        self.respond()
    def do_POST(self):
        self.respond()
    def respond(self):
        if self.server.target:
            self.target_hits.append((self.path, dict(self.headers)))
            self.send_response(200)
            self.end_headers()
            return
        length = int(self.headers.get('Content-Length', '0'))
        self.server.requests.append((self.command, self.headers.get('Authorization'), self.rfile.read(length)))
        path = self.path.strip('/')
        if path == 'auth/login' and getattr(self.server, 'redirect_login', False):
            self.send_response(307)
            self.send_header('Location', self.server.destination)
            self.end_headers()
            return
        if getattr(self.server, 'swing_fixture', False) and path == 'auth/login':
            payload = json.dumps({'accesstoken': 'fixture-token'}).encode()
            self.send_response(200)
            self.send_header('Content-Type', 'application/json')
            self.end_headers()
            self.wfile.write(payload)
            return
        if getattr(self.server, 'swing_fixture', False) and path.startswith('search/?'):
            payload = json.dumps({'results': [{'trackhash': 'abc', 'title': 'Song', 'filepath': '/music/song'}], 'more': False}).encode()
            self.send_response(200)
            self.send_header('Content-Type', 'application/json')
            self.end_headers()
            self.wfile.write(payload)
            return
        if path == 'slow':
            time.sleep(0.3)
        status = int(path) if path.isdigit() else 200
        self.send_response(status)
        if 300 <= status < 400:
            self.send_header('Location', self.server.destination)
        self.end_headers()
        try:
            self.wfile.write(b'received response')
        except BrokenPipeError:
            pass


class TransportTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.target = ThreadingHTTPServer(('127.0.0.1', 0), Handler)
        cls.target.target = True
        cls.source = ThreadingHTTPServer(('127.0.0.1', 0), Handler)
        cls.source.target = False
        cls.source.requests = []
        cls.source.destination = 'http://127.0.0.1:%d/target' % cls.target.server_port
        cls.threads = []
        for server in (cls.source, cls.target):
            thread = threading.Thread(target=server.serve_forever, daemon=True)
            thread.start()
            cls.threads.append(thread)

    @classmethod
    def tearDownClass(cls):
        for server in (cls.source, cls.target):
            server.shutdown()
            server.server_close()
        for thread in cls.threads:
            thread.join()

    def request(self, path, method='GET', timeout=1000, url=None):
        payload = {'url': url or 'http://127.0.0.1:%d/%s' % (self.source.server_port, path),
                   'method': method, 'headers': {'Authorization': 'Bearer ' + SECRET},
                   'body': PASSWORD if method == 'POST' else None, 'timeout': timeout}
        env = dict(os.environ, http_proxy='http://127.0.0.1:1', no_proxy='')
        result = subprocess.run([sys.executable, str(HELPER)], input=json.dumps(payload) + '\n',
                                text=True, capture_output=True, env=env, timeout=3)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertNotIn(SECRET, result.stdout + result.stderr)
        self.assertNotIn(PASSWORD, result.stdout + result.stderr)
        self.assertEqual(result.stderr, '')
        return json.loads(result.stdout)

    def test_redirects_never_follow_for_get_or_post(self):
        Handler.target_hits.clear()
        for method in ('GET', 'POST'):
            for status in (301, 302, 303, 307, 308):
                with self.subTest(method=method, status=status):
                    result = self.request(str(status), method)
                    self.assertEqual(result, {'status': status, 'responseText': 'received response'})
                    sent = self.source.requests[-1]
                    self.assertEqual(sent, (method, 'Bearer ' + SECRET, PASSWORD.encode() if method == 'POST' else b''))
        self.assertEqual(Handler.target_hits, [])

    def test_response_status_and_body(self):
        for status in (200, 201, 401, 403, 404, 409):
            with self.subTest(status=status):
                self.assertEqual(self.request(str(status)), {'status': status, 'responseText': 'received response'})

    def test_timeout_and_invalid_url_are_sanitized(self):
        self.assertEqual(self.request('slow', timeout=30), {'error': 'timeout'})
        self.assertEqual(self.request('', url='http://%s:%s@127.0.0.1/' % (SECRET, PASSWORD)), {'error': 'network'})

    @unittest.skipUnless(os.environ.get('WAYLAND_DISPLAY'), 'Wayland display required')
    def test_quickshell_adapter_executes_request(self):
        project = HELPER.parent.parent
        with tempfile.TemporaryDirectory(dir='/tmp/opencode') as temporary:
            root = Path(temporary)
            (root / 'plugin').symlink_to(project)
            (root / 'shell.qml').write_text((project / 'tests/integration/SwingHttp.qml').read_text())
            env = os.environ.copy()
            env.update({'SWING_TEST_URL': 'http://127.0.0.1:%d' % self.source.server_port,
                        'SWING_TEST_PLUGIN': str(project), 'QT_QPA_PLATFORM': 'wayland',
                        'XDG_STATE_HOME': str(root / 'state')})
            result = subprocess.run(['qs', '--no-color', '-p', str(root)], env=env,
                                    capture_output=True, text=True, timeout=8)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn('SWING_HTTP_PASS', result.stdout + result.stderr)

    @unittest.skipUnless(os.environ.get('WAYLAND_DISPLAY'), 'Wayland display required')
    def test_quickshell_abort_and_timeout(self):
        project = HELPER.parent.parent
        with tempfile.TemporaryDirectory(dir='/tmp/opencode') as temporary:
            root = Path(temporary)
            (root / 'plugin').symlink_to(project)
            (root / 'shell.qml').write_text((project / 'tests/integration/SwingHttpCancel.qml').read_text())
            env = os.environ.copy()
            env.update({'SWING_TEST_URL': 'http://127.0.0.1:%d' % self.source.server_port,
                        'SWING_TEST_PLUGIN': str(project), 'QT_QPA_PLATFORM': 'wayland',
                        'XDG_STATE_HOME': str(root / 'state')})
            result = subprocess.run(['qs', '--no-color', '-p', str(root)], env=env,
                                    capture_output=True, text=True, timeout=8)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn('SWING_HTTP_CANCEL_PASS', result.stdout + result.stderr)

    @unittest.skipUnless(os.environ.get('WAYLAND_DISPLAY'), 'Wayland display required')
    def test_quickshell_login_does_not_follow_redirect(self):
        project = HELPER.parent.parent
        Handler.target_hits.clear()
        self.source.redirect_login = True
        try:
            with tempfile.TemporaryDirectory(dir='/tmp/opencode') as temporary:
                root = Path(temporary)
                (root / 'plugin').symlink_to(project)
                (root / 'shell.qml').write_text((project / 'tests/integration/SwingAuthRedirect.qml').read_text())
                env = os.environ.copy()
                env.update({'SWING_TEST_URL': 'http://127.0.0.1:%d' % self.source.server_port,
                            'QT_QPA_PLATFORM': 'wayland', 'XDG_STATE_HOME': str(root / 'state')})
                result = subprocess.run(['qs', '--no-color', '-p', str(root)], env=env,
                                        capture_output=True, text=True, timeout=8)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertIn('SWING_AUTH_REDIRECT_PASS', result.stdout + result.stderr)
                self.assertEqual(Handler.target_hits, [])
        finally:
            self.source.redirect_login = False

    @unittest.skipUnless(os.environ.get('WAYLAND_DISPLAY'), 'Wayland display required')
    def test_quickshell_login_and_search(self):
        project = HELPER.parent.parent
        self.source.swing_fixture = True
        try:
            with tempfile.TemporaryDirectory(dir='/tmp/opencode') as temporary:
                root = Path(temporary)
                (root / 'plugin').symlink_to(project)
                (root / 'shell.qml').write_text((project / 'tests/integration/SwingHttpSuccess.qml').read_text())
                env = os.environ.copy()
                env.update({'SWING_TEST_URL': 'http://127.0.0.1:%d' % self.source.server_port,
                            'QT_QPA_PLATFORM': 'wayland', 'XDG_STATE_HOME': str(root / 'state')})
                result = subprocess.run(['qs', '--no-color', '-p', str(root)], env=env,
                                        capture_output=True, text=True, timeout=8)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertIn('SWING_HTTP_LOGIN_PASS', result.stdout + result.stderr)
                self.assertNotIn('fixture-password', result.stdout + result.stderr)
                self.assertNotIn('fixture-token', result.stdout + result.stderr)
        finally:
            self.source.swing_fixture = False


if __name__ == '__main__':
    unittest.main()

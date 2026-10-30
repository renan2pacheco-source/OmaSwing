import io
import importlib.util
import json
import queue
import subprocess
import sys
import threading
import unittest
import urllib.error
import urllib.request
import wave
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

HELPER = Path(__file__).resolve().parents[1] / 'scripts' / 'swing-player.py'
TOKEN = 'fictional-test-token'


class RedirectTest(unittest.TestCase):
    def test_playback_range_and_cross_origin_redirects(self):
        audio = io.BytesIO()
        with wave.open(audio, 'wb') as wav:
            wav.setparams((1, 2, 8000, 80000, 'NONE', 'not compressed'))
            wav.writeframes(bytes(160000))
        body = audio.getvalue()
        seen, leaked = [], []

        class Destination(BaseHTTPRequestHandler):
            def do_GET(self):
                leaked.append(self.headers.get('Authorization'))
                self.send_response(200)
                self.end_headers()
            def log_message(self, *args): pass

        destination = ThreadingHTTPServer(('127.0.0.1', 0), Destination)
        class Source(BaseHTTPRequestHandler):
            def do_GET(self):
                seen.append((self.path, self.headers.get('Authorization'), self.headers.get('Range')))
                if self.path in ('/302', '/307'):
                    self.send_response(int(self.path[1:]))
                    self.send_header('Location', f'http://127.0.0.1:{destination.server_port}/stolen')
                    self.end_headers()
                    return
                range_header = self.headers.get('Range')
                start = int(range_header.split('=')[1].split('-')[0]) if range_header else 0
                self.send_response(206 if range_header else 200)
                self.send_header('Content-Type', 'audio/wav')
                self.send_header('Accept-Ranges', 'bytes')
                self.send_header('Content-Length', str(len(body) - start))
                if range_header:
                    self.send_header('Content-Range', f'bytes {start}-{len(body)-1}/{len(body)}')
                self.end_headers()
                try: self.wfile.write(body[start:])
                except (BrokenPipeError, ConnectionResetError): pass
            def log_message(self, *args): pass

        source = ThreadingHTTPServer(('127.0.0.1', 0), Source)
        for server in (source, destination):
            threading.Thread(target=server.serve_forever, daemon=True).start()
        process = subprocess.Popen([sys.executable, str(HELPER), '--null-audio'], stdin=subprocess.PIPE,
                                   stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        messages = queue.Queue()
        def read_messages():
            for line in process.stdout:
                messages.put(json.loads(line))
        threading.Thread(target=read_messages, daemon=True).start()
        def send(command, request_id=None):
            process.stdin.write(json.dumps({'command': command, 'request_id': request_id}) + '\n')
            process.stdin.flush()
        def response(request_id):
            while True:
                message = messages.get(timeout=8)
                if message.get('request_id') == request_id: return message
        try:
            base = f'http://127.0.0.1:{source.server_port}'
            send(['swing-load', base + '/audio', TOKEN])
            while messages.get(timeout=8).get('event') != 'file-loaded':
                pass
            send(['get_property', 'path'], 1)
            path = response(1).get('data')
            self.assertTrue(path and path.startswith('http://127.0.0.1:'), path)
            req = urllib.request.Request(path, headers={'Range': 'bytes=100-'})
            with urllib.request.urlopen(req, timeout=3) as result:
                self.assertEqual(result.status, 206)
                self.assertEqual(result.read(), body[100:])
            self.assertTrue(any(p == '/audio' and auth == 'Bearer ' + TOKEN for p, auth, _ in seen))
            self.assertTrue(any(r == 'bytes=100-' for _, _, r in seen))
            spec = importlib.util.spec_from_file_location('swing_player', HELPER)
            module = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(module)
            proxy = module.StreamProxy()
            try:
                for code in (302, 307):
                    url = proxy.load(base + '/' + str(code), TOKEN)
                    for headers in ({}, {'Range': 'bytes=100-'}):
                        with self.assertRaises(urllib.error.HTTPError) as failure:
                            urllib.request.urlopen(urllib.request.Request(url, headers=headers), timeout=3)
                        failure.exception.close()
                    send(['swing-load', base + '/' + str(code), TOKEN])
                    while True:
                        event = messages.get(timeout=8)
                        if event.get('event') == 'end-file' and event.get('reason') == 'error':
                            break
            finally:
                proxy.close()
            self.assertEqual(leaked, [])
        finally:
            process.stdin.close()
            process.wait(timeout=5)
            process.stdout.close()
            process.stderr.close()
            for server in (source, destination):
                server.shutdown()
                server.server_close()


if __name__ == '__main__': unittest.main()

#!/usr/bin/env python3
"""Bridge private stdin/stdout to an mpv JSON IPC socket without token files."""

import json
import secrets
import selectors
import signal
import socket
import subprocess
import sys
import threading
import urllib.error
import urllib.parse
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


class StreamProxy:
    def __init__(self):
        self.stream = None
        proxy = self

        class Handler(BaseHTTPRequestHandler):
            def log_message(self, *args):
                pass

            def do_GET(self):
                stream = proxy.stream
                if not stream or self.path != stream[0]:
                    self.send_error(404)
                    return
                _, url, token = stream
                headers = {"Authorization": "Bearer " + token}
                if self.headers.get("Range"):
                    headers["Range"] = self.headers["Range"]
                request = urllib.request.Request(url, headers=headers)
                opener = urllib.request.build_opener(urllib.request.ProxyHandler({}), NoRedirect())
                try:
                    with opener.open(request, timeout=15) as response:
                        self.send_response(response.status)
                        for name in ("Content-Type", "Content-Length", "Content-Range", "Accept-Ranges"):
                            if response.headers.get(name):
                                self.send_header(name, response.headers[name])
                        self.end_headers()
                        while chunk := response.read(65536):
                            self.wfile.write(chunk)
                except urllib.error.HTTPError as error:
                    error.close()
                    try:
                        self.send_error(502)
                    except OSError:
                        pass
                except (OSError, ValueError):
                    try:
                        self.send_error(502)
                    except OSError:
                        pass

        self.server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        self.server.daemon_threads = True
        self.thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        self.thread.start()

    def load(self, url, token):
        parsed = urllib.parse.urlsplit(url)
        if parsed.scheme not in ("http", "https") or not parsed.hostname or parsed.username or parsed.password:
            raise ValueError("invalid stream URL")
        path = "/" + secrets.token_urlsafe(32)
        self.stream = (path, url, token)
        return "http://127.0.0.1:%d%s" % (self.server.server_port, path)

    def close(self):
        self.stream = None
        self.server.shutdown()
        self.server.server_close()
        self.thread.join()


def main() -> int:
    def terminate(_signal: int, _frame: object) -> None:
        raise SystemExit(0)

    signal.signal(signal.SIGTERM, terminate)
    parent, child = socket.socketpair()
    command = ["mpv", "--no-config", "--idle=yes", "--no-video", "--really-quiet",
               "--input-ipc-client=fd://" + str(child.fileno())]
    if "--null-audio" in sys.argv[1:]:
        command.append("--ao=null")
    try:
        player = subprocess.Popen(command, pass_fds=(child.fileno(),),
                                  stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                                  stderr=subprocess.DEVNULL)
    except OSError:
        print(json.dumps({"event": "player-error"}), flush=True)
        return 1
    child.close()
    proxy = StreamProxy()
    selector = selectors.DefaultSelector()
    selector.register(sys.stdin.buffer, selectors.EVENT_READ, "stdin")
    selector.register(parent, selectors.EVENT_READ, "mpv")
    buffers = {"stdin": b"", "mpv": b""}
    try:
        while player.poll() is None:
            for key, _ in selector.select(timeout=0.5):
                data = key.fileobj.read1(65536) if key.data == "stdin" else parent.recv(65536)
                if not data:
                    return 0
                buffers[key.data] += data
                while b"\n" in buffers[key.data]:
                    line, buffers[key.data] = buffers[key.data].split(b"\n", 1)
                    if key.data == "stdin":
                        try:
                            message = json.loads(line)
                            command = message.get("command")
                            if isinstance(command, list) and command and command[0] == "swing-load":
                                url = proxy.load(command[1], command[2])
                                message["command"] = ["loadfile", url, "replace"]
                                line = json.dumps(message).encode()
                        except (ValueError, TypeError, IndexError, AttributeError):
                            continue
                        parent.sendall(line + b"\n")
                    else:
                        try:
                            message = json.loads(line)
                        except ValueError:
                            continue
                        if message.get("event") in ("property-change", "end-file", "file-loaded") or "request_id" in message:
                            print(json.dumps(message, separators=(",", ":")), flush=True)
        return 1
    finally:
        proxy.close()
        selector.close()
        parent.close()
        player.terminate()
        try:
            player.wait(timeout=3)
        except subprocess.TimeoutExpired:
            player.kill()
            player.wait()


if __name__ == "__main__":
    sys.exit(main())

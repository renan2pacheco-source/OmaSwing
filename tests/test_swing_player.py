import json
import io
import os
import signal
import subprocess
import sys
import tempfile
import threading
import unittest
import wave
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path


HELPER = Path(__file__).resolve().parents[1] / "scripts" / "swing-player.py"


class SwingPlayerTest(unittest.TestCase):
    @unittest.skipUnless(os.environ.get("WAYLAND_DISPLAY"), "Wayland display required")
    def test_quickshell_swing_navigation_and_session_isolation(self):
        project = HELPER.parent.parent
        for fixture, marker in (("SwingSearch.qml", "SWING_SEARCH_PASS"),
                                ("SwingPlayer.qml", "SWING_PLAYER_PASS"),
                                ("SwingScrobble.qml", "SWING_SCROBBLE_PASS")):
            with self.subTest(fixture=fixture), tempfile.TemporaryDirectory(dir="/tmp/opencode") as temporary:
                root = Path(temporary)
                (root / "plugin").symlink_to(project)
                (root / "Commons").symlink_to("/usr/share/omarchy/shell/Commons")
                (root / "Ui").symlink_to("/usr/share/omarchy/shell/Ui")
                (root / "shell.qml").write_text((project / "tests/integration" / fixture).read_text())
                env = os.environ.copy()
                env.update({"QT_QPA_PLATFORM": "wayland", "QT_QPA_PLATFORMTHEME": "generic",
                            "XDG_STATE_HOME": str(root / "state")})
                result = subprocess.run(["qs", "--no-color", "-p", str(root)], env=env,
                                        capture_output=True, text=True, timeout=8)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertIn(marker, result.stdout + result.stderr)

    def test_termination_stops_mpv_child(self):
        process = subprocess.Popen([sys.executable, str(HELPER), "--null-audio"],
                                   stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                   text=True)
        try:
            process.stdin.write(json.dumps({"command": ["get_property", "pause"], "request_id": 1}) + "\n")
            process.stdin.flush()
            json.loads(process.stdout.readline())
            children = Path(f"/proc/{process.pid}/task/{process.pid}/children").read_text().split()
            self.assertEqual(len(children), 1)
            child_pid = int(children[0])
            process.send_signal(signal.SIGTERM)
            process.wait(timeout=5)
            self.assertFalse(Path(f"/proc/{child_pid}").exists(), "mpv child survived logout")
        finally:
            if process.poll() is None:
                process.kill()
                process.wait()
            process.stdin.close()
            process.stdout.close()
            process.stderr.close()

    def test_mpv_ipc_round_trip_and_clean_shutdown(self):
        process = subprocess.Popen(
            [sys.executable, str(HELPER), "--null-audio"],
            stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
            text=True,
        )
        try:
            process.stdin.write(json.dumps({"command": ["get_property", "pause"], "request_id": 93}) + "\n")
            process.stdin.flush()
            response = json.loads(process.stdout.readline())
            self.assertEqual(response["request_id"], 93)
            self.assertEqual(response["error"], "success")
        finally:
            process.stdin.close()
            process.wait(timeout=5)
            process.stdout.close()
            process.stderr.close()
        self.assertEqual(process.returncode, 0)

    def test_stream_uses_authorization_header_without_exposing_token(self):
        audio = io.BytesIO()
        with wave.open(audio, "wb") as output:
            output.setparams((1, 2, 8000, 8000, "NONE", "not compressed"))
            output.writeframes(bytes(16000))
        seen = []

        class Handler(BaseHTTPRequestHandler):
            def do_GET(self):
                seen.append(self.headers.get("Authorization"))
                self.send_response(200)
                self.send_header("Content-Type", "audio/wav")
                self.end_headers()
                self.wfile.write(audio.getvalue())

            def log_message(self, *args):
                pass

        server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        process = subprocess.Popen(
            [sys.executable, str(HELPER), "--null-audio"],
            stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
            text=True,
        )
        try:
            for command in (["set_property", "http-header-fields", ["Authorization: Bearer test-secret"]],
                            ["loadfile", f"http://127.0.0.1:{server.server_port}/song"]):
                process.stdin.write(json.dumps({"command": command}) + "\n")
            process.stdin.flush()
            while True:
                line = process.stdout.readline()
                self.assertTrue(line, "player exited before playback")
                self.assertNotIn("test-secret", line)
                event = json.loads(line)
                if event.get("event") == "file-loaded":
                    break
            self.assertEqual(seen, ["Bearer test-secret"])
        finally:
            process.stdin.close()
            process.wait(timeout=5)
            process.stdout.close()
            process.stderr.close()
            server.shutdown()
            server.server_close()
            thread.join()

    @unittest.skipUnless(os.environ.get("WAYLAND_DISPLAY"), "Wayland display required")
    def test_replay_after_end_of_track(self):
        audio = io.BytesIO()
        with wave.open(audio, "wb") as output:
            output.setparams((1, 2, 8000, 8000, "NONE", "not compressed"))
            output.writeframes(bytes(16000))
        data = audio.getvalue()

        requests = []

        class Handler(BaseHTTPRequestHandler):
            def do_GET(self):
                requests.append(self.path)
                self.send_response(200)
                self.send_header("Content-Type", "audio/wav")
                self.send_header("Content-Length", str(len(data)))
                self.end_headers()
                self.wfile.write(data)

            def log_message(self, *args):
                pass

        server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            with tempfile.TemporaryDirectory(dir="/tmp/opencode") as temporary:
                root = Path(temporary)
                project = HELPER.parent.parent
                (root / "plugin").symlink_to(project)
                (root / "shell.qml").write_text((project / "tests/integration/SwingReplay.qml").read_text())
                wrapper = root / "mpv"
                wrapper.write_text('#!/bin/sh\nexec /usr/bin/mpv --ao=null "$@"\n')
                wrapper.chmod(0o755)
                env = os.environ.copy()
                env.update({"SWING_TEST_URL": f"http://127.0.0.1:{server.server_port}",
                            "SWING_TEST_PLUGIN": str(project), "PATH": str(root) + ":" + env["PATH"],
                            "QT_QPA_PLATFORM": "wayland", "QT_QPA_PLATFORMTHEME": "generic"})
                result = subprocess.run(["qs", "--no-color", "-p", str(root)], env=env,
                                        capture_output=True, text=True, timeout=8)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertIn("SWING_REPLAY_PASS", result.stdout + result.stderr)
                self.assertGreaterEqual(len(requests), 2, "Track was not fetched again after play")
        finally:
            server.shutdown()
            server.server_close()
            thread.join()

    @unittest.skipUnless(os.environ.get("WAYLAND_DISPLAY"), "Wayland display required")
    def test_quickshell_play_pause_seek(self):
        audio = io.BytesIO()
        with wave.open(audio, "wb") as output:
            output.setparams((1, 2, 8000, 80000, "NONE", "not compressed"))
            output.writeframes(bytes(160000))
        data = audio.getvalue()
        seen = []

        class Handler(BaseHTTPRequestHandler):
            def do_GET(self):
                seen.append(self.headers.get("Authorization"))
                if self.path.startswith("/favorites/tracks"):
                    body = json.dumps({"tracks": [{"trackhash": "fav", "title": "Favorite", "filepath": "/music/fav.wav"}], "total": 1}).encode()
                    self.send_response(200)
                    self.send_header("Content-Type", "application/json")
                    self.send_header("Content-Length", str(len(body)))
                    self.end_headers()
                    self.wfile.write(body)
                    return
                self.send_response(200)
                self.send_header("Content-Type", "audio/wav")
                self.send_header("Content-Length", str(len(data)))
                self.end_headers()
                self.wfile.write(data)

            def log_message(self, *args):
                pass

        server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            with tempfile.TemporaryDirectory(dir="/tmp/opencode") as temporary:
                root = Path(temporary)
                project = HELPER.parent.parent
                (root / "plugin").symlink_to(project)
                (root / "shell.qml").write_text((project / "tests/integration/SwingPlayback.qml").read_text())
                wrapper = root / "mpv"
                wrapper.write_text('#!/bin/sh\nexec /usr/bin/mpv --ao=null "$@"\n')
                wrapper.chmod(0o755)
                env = os.environ.copy()
                env.update({"SWING_TEST_URL": f"http://127.0.0.1:{server.server_port}",
                            "SWING_TEST_PLUGIN": str(project), "PATH": str(root) + ":" + env["PATH"],
                            "QT_QPA_PLATFORM": "wayland", "QT_QPA_PLATFORMTHEME": "generic"})
                result = subprocess.run(["qs", "--no-color", "-p", str(root)], env=env,
                                        capture_output=True, text=True, timeout=10)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertIn("SWING_PLAYBACK_PASS", result.stdout + result.stderr)
                self.assertNotIn("fixture-token", result.stdout + result.stderr)
                self.assertEqual(seen, ["Bearer fixture-token"] * 3)
        finally:
            server.shutdown()
            server.server_close()
            thread.join()


if __name__ == "__main__":
    unittest.main()

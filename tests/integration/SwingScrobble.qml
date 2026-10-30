import QtQuick
import Quickshell
import "plugin" as Plugin

ShellRoot {
  property var calls: []
  QtObject {
    id: fakeApi
    function streamUrl(item) { return item && item.swingFilepath ? "http://localhost/audio" : "" }
    function logTrack(hash, timestamp, duration, callback) { calls.push({hash: hash, duration: duration}); callback("") }
  }
  Plugin.SwingPlayer { id: player; api: fakeApi; accessToken: "test" }
  Timer {
    interval: 50; running: true
    onTriggered: {
      player.currentItem = {swingTrackHash: "first", swingFilepath: "/a"}
      player.playing = true
      player.recordListeningPosition(0, 1000)
      for (var i = 1; i <= 6; i++) player.recordListeningPosition(i, 1000 + i * 1000)
      player.recordListeningPosition(100, 8000)
      player.recordListeningPosition(101, 9000)
      player.stop()
      if (calls.length !== 1 || calls[0].hash !== "first" || calls[0].duration !== 7)
        throw new Error("Listening duration included seek or missed playback")
      player.currentItem = {swingTrackHash: "short", swingFilepath: "/b"}
      player.playing = true
      player.recordListeningPosition(0, 1000)
      player.recordListeningPosition(2, 3000)
      player.stop()
      if (calls.length !== 1) throw new Error("Short playback was scrobbled")
      player.currentItem = {swingTrackHash: "old-session", swingFilepath: "/c"}
      player.playing = true
      player.recordListeningPosition(0, 1000)
      for (var j = 1; j <= 6; j++) player.recordListeningPosition(j, 1000 + j * 1000)
      player.accessToken = "new-session"
      if (calls.length !== 1) throw new Error("Old session was logged to new session")
      console.log("SWING_SCROBBLE_PASS")
      Qt.quit()
    }
  }
}

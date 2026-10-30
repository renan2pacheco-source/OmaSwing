import QtQuick
import Quickshell
import "plugin" as Plugin

ShellRoot {
  Plugin.SwingApi { id: api; serverUrl: Quickshell.env("SWING_TEST_URL") }
  Plugin.SwingPlayer {
    id: player
    pluginDir: Quickshell.env("SWING_TEST_PLUGIN")
    serverUrl: api.serverUrl
    accessToken: "fixture-token"
    api: api
  }
  Timer {
    interval: 100
    running: true
    onTriggered: player.play({swingTrackHash: "test", swingFilepath: "/test.wav"}, [])
  }
  Timer {
    interval: 2500
    running: true
    onTriggered: {
      if (!player.ended) { console.log("SWING_REPLAY_NO_EOF"); Qt.quit(); return }
      player.toggle()
      verify.start()
    }
  }
  Timer {
    id: verify
    interval: 700
    onTriggered: {
      if (!player.currentItem || player.error) {
        console.log("SWING_REPLAY_FAIL", player.ended, player.playing, player.position, player.error)
        Qt.quit()
        return
      }
      console.log("SWING_REPLAY_PASS")
      player.stop()
      Qt.quit()
    }
  }
}

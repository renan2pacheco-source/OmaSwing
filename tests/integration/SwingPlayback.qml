import QtQuick
import Quickshell
import "plugin" as Plugin

ShellRoot {
  Plugin.Service { id: service }
  Timer {
    interval: 100
    running: true
    onTriggered: {
      service.swingAuth.serverUrl = Quickshell.env("SWING_TEST_URL")
      service.swingAuth.accessToken = "fixture-token"
      service.loadLibrary("tracks", false)
      var songs = [
        {type: "track", swingTrackHash: "test", swingFilepath: "/music/test.wav", name: "Test"},
        {type: "track", swingTrackHash: "test2", swingFilepath: "/music/test.wav", name: "Next"}
      ]
      var qmlSequence = {0: songs[0], 1: songs[1], length: 2}
      service.playItem(songs[0], qmlSequence, "")
    }
  }
  Timer {
    interval: 4000
    running: true
    onTriggered: {
      if (service.lastError) throw new Error("Playback error: " + service.lastError)
      if (service.libraryItems("tracks").length !== 1 || service.libraryItems("tracks")[0].name !== "Favorite") {
        console.log("SWING_FAVORITES_FAIL")
        Qt.quit()
        return
      }
      if (!service.playing || service.positionSeconds <= 0 || service.title !== "Test")
        throw new Error("Playback did not advance")
      service.setShuffle(true)
      if (!service.shuffle) { console.log("SWING_SHUFFLE_FAIL"); Qt.quit(); return }
      service.setShuffle(false)
      service.cycleRepeat()
      if (service.repeatMode !== "context") { console.log("SWING_REPEAT_FAIL"); Qt.quit(); return }
      service.cycleRepeat()
      service.cycleRepeat()
      if (service.repeatMode !== "off") { console.log("SWING_REPEAT_FAIL"); Qt.quit(); return }
      if (service.queue.length !== 1 || service.queue[0].name !== "Next") {
        console.log("SWING_QUEUE_FAIL")
        Qt.quit()
        return
      }
      service.seekSeconds(9.5)
      waitNext.start()
    }
  }
  Timer {
    id: waitNext
    interval: 3000
    onTriggered: {
      if (service.title !== "Next" || service.queue.length !== 0)
        throw new Error("Swing queue did not advance at end of track")
      service.togglePlayback()
      verifyPause.start()
    }
  }
  Timer {
    id: verifyPause
    interval: 500
    onTriggered: {
      if (service.playing) throw new Error("Pause failed")
      service.seekSeconds(2)
      verifySeek.start()
    }
  }
  Timer {
    id: verifySeek
    interval: 600
    onTriggered: {
      if (service.positionSeconds < 1.5) throw new Error("Seek failed")
      service.swingAuth.logout()
      console.log("SWING_PLAYBACK_PASS")
      Qt.quit()
    }
  }
}

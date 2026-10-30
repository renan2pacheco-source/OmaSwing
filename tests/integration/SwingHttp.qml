import QtQuick
import Quickshell
import "plugin" as Plugin

ShellRoot {
  property var activeRequest: null
  Plugin.SwingHttp { id: http; pluginDir: Quickshell.env("SWING_TEST_PLUGIN") }
  Timer {
    interval: 50
    running: true
    onTriggered: {
      activeRequest = http.createRequest()
      activeRequest.onreadystatechange = function() {
        if (activeRequest.readyState !== 4) return
        if (activeRequest.status !== 200 || activeRequest.responseText !== "received response") {
          console.log("SWING_HTTP_FAIL")
          Qt.quit()
          return
        }
        console.log("SWING_HTTP_PASS")
        Qt.quit()
      }
      activeRequest.onerror = function() { console.log("SWING_HTTP_FAIL"); Qt.quit() }
      activeRequest.open("GET", Quickshell.env("SWING_TEST_URL") + "/200")
      activeRequest.timeout = 3000
      activeRequest.send()
    }
  }
}

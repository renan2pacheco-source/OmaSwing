import QtQuick
import Quickshell
import "plugin" as Plugin

ShellRoot {
  property var timed: null
  property var cancelled: null
  property int timeoutCalls: 0
  property int cancelledCalls: 0
  Plugin.SwingHttp { id: http; pluginDir: Quickshell.env("SWING_TEST_PLUGIN") }
  Timer {
    interval: 50
    running: true
    onTriggered: {
      cancelled = http.createRequest()
      cancelled.onreadystatechange = function() { if (cancelled.readyState === 4) cancelledCalls++ }
      cancelled.onerror = function() { cancelledCalls++ }
      cancelled.ontimeout = function() { cancelledCalls++ }
      cancelled.open("GET", Quickshell.env("SWING_TEST_URL") + "/slow")
      cancelled.send()
      cancelled.abort()
      timed = http.createRequest()
      timed.open("GET", Quickshell.env("SWING_TEST_URL") + "/slow")
      timed.timeout = 40
      timed.ontimeout = function() { timeoutCalls++ }
      timed.onerror = function() { timeoutCalls += 100 }
      timed.send()
    }
  }
  Timer {
    interval: 900
    running: true
    onTriggered: {
      if (timeoutCalls === 1 && cancelledCalls === 0) console.log("SWING_HTTP_CANCEL_PASS")
      else console.log("SWING_HTTP_CANCEL_FAIL")
      Qt.quit()
    }
  }
}

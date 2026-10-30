import QtQuick
import Quickshell
import "plugin" as Plugin

ShellRoot {
  Plugin.Service { id: service }
  Connections {
    target: service.swingAuth
    function onLoginSucceeded() { service.search("song", "track") }
  }
  Timer {
    interval: 50
    running: true
    onTriggered: {
      service.swingAuth.serverUrl = Quickshell.env("SWING_TEST_URL")
      service.swingAuth.login("fixture-user", "fixture-password")
    }
  }
  Timer {
    interval: 2000
    running: true
    onTriggered: {
      if (service.swingAuth.loginBusy || service.searchLoading || service.searchItems("track").length !== 1)
        console.log("SWING_HTTP_LOGIN_FAIL")
      else console.log("SWING_HTTP_LOGIN_PASS")
      Qt.quit()
    }
  }
}

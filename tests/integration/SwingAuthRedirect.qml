import QtQuick
import Quickshell
import "plugin" as Plugin

ShellRoot {
  Plugin.Service { id: service }
  Timer {
    interval: 50
    running: true
    onTriggered: {
      service.swingAuth.serverUrl = Quickshell.env("SWING_TEST_URL")
      service.swingAuth.login("fixture-user", "fixture-password")
    }
  }
  Timer {
    interval: 1500
    running: true
    onTriggered: {
      if (service.swingAuth.loginBusy || service.swingAuth.accessToken || !service.swingAuth.error) {
        console.log("SWING_AUTH_REDIRECT_FAIL")
      } else console.log("SWING_AUTH_REDIRECT_PASS")
      Qt.quit()
    }
  }
}

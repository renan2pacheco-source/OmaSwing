import QtQuick
import Quickshell.Io

Item {
  id: root
  visible: false
  property var auth: null
  property var queue: []
  property var current: null

  Component.onCompleted: {
    if (auth) enqueue({kind: "lookup", url: auth.serverUrl, generation: auth.loginGeneration})
  }

  function enqueue(operation) {
    queue = queue.concat([operation])
    runNext()
  }
  function save(url, token) { enqueue({kind: "save", url: url, token: token}) }
  function clear(url) { enqueue({kind: "clear", url: url}) }
  function runNext() {
    if (current || queue.length === 0) return
    current = queue[0]
    queue = queue.slice(1)
    var attrs = ["service", "omaswing", "kind", "swing-access-token", "server", current.url]
    if (current.kind === "save") {
      process.command = ["sh", "-c", "IFS= read -r token; printf %s \"$token\" | secret-tool store --label='OmaSwing session' \"$@\"", "sh"].concat(attrs)
    } else {
      process.command = ["secret-tool", current.kind === "lookup" ? "lookup" : "clear"].concat(attrs)
    }
    process.running = true
  }

  Process {
    id: process
    stdinEnabled: true
    stdout: StdioCollector {
      onStreamFinished: {
        if (root.current && root.current.kind === "lookup" && root.auth)
          root.auth.restoreSession(text.trim(), root.current.generation, root.current.url)
      }
    }
    stderr: StdioCollector {}
    onStarted: {
      if (root.current && root.current.kind === "save") {
        write(root.current.token + "\n")
        root.current.token = ""
      }
    }
    onExited: function(code) {
      if (code !== 0 && root.current && root.current.kind === "save" && root.auth)
        root.auth.error = "Conectado, mas não foi possível salvar a sessão no chaveiro."
      root.current = null
      Qt.callLater(root.runNext)
    }
  }
}

pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io

Item {
  id: root
  visible: false
  property string pluginDir: ""

  // Assign xhrFactory: function() { return swingHttp.createRequest() }.
  function createRequest() { return requestComponent.createObject(root) }

  Component {
    id: requestComponent
    Item {
      id: request
      visible: false
      property int readyState: 0
      property int status: 0
      property string responseText: ""
      property int timeout: 0
      property var onreadystatechange: null
      property var onerror: null
      property var ontimeout: null
      property string method: ""
      property string url: ""
      property var headers: ({})
      property var body: null
      property bool sent: false
      property bool finished: false

      function open(verb, address, async) {
        if (sent || async === false) throw new Error("Invalid request state")
        method = String(verb)
        url = String(address)
        headers = ({})
        readyState = 1
        if (onreadystatechange) onreadystatechange()
      }
      function setRequestHeader(name, value) {
        if (readyState !== 1 || sent) throw new Error("Invalid request state")
        headers[String(name)] = String(value)
      }
      function send(data) {
        if (readyState !== 1 || sent) throw new Error("Invalid request state")
        sent = true
        body = data === undefined || data === null ? null : String(data)
        if (timeout > 0) { deadline.interval = timeout; deadline.start() }
        process.running = true
      }
      function abort() {
        if (finished) return
        finished = true
        deadline.stop()
        process.running = false
        readyState = 0
        request.destroy()
      }
      function fail(kind) {
        if (finished) return
        finished = true
        deadline.stop()
        process.running = false
        readyState = 4
        if (kind === "timeout") { if (ontimeout) ontimeout() }
        else if (onerror) onerror()
        request.destroy()
      }
      function receive(line) {
        if (finished) return
        var result
        try { result = JSON.parse(line) } catch (e) { fail("network"); return }
        if (result.error) { fail(result.error); return }
        if (typeof result.status !== "number" || typeof result.responseText !== "string") { fail("network"); return }
        finished = true
        deadline.stop()
        status = result.status
        responseText = result.responseText
        readyState = 4
        if (onreadystatechange) onreadystatechange()
        request.destroy()
      }
      Timer { id: deadline; repeat: false; onTriggered: request.fail("timeout") }
      Process {
        id: process
        command: ["python3", "-u", root.pluginDir + "/scripts/swing-http.py"]
        stdinEnabled: true
        onRunningChanged: {
          if (running && !request.finished) {
            write(JSON.stringify({method: request.method, url: request.url, headers: request.headers,
                                  body: request.body, timeout: request.timeout}) + "\n")
            request.headers = ({})
            request.body = null
          }
        }
        onExited: function(exitCode, exitStatus) { if (!request.finished) request.fail("network") }
        stdout: SplitParser { onRead: function(line) { request.receive(line) } }
      }
    }
  }
}

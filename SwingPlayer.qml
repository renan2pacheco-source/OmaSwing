import QtQuick
import Quickshell.Io
import "Api.js" as Api

Item {
  id: root
  visible: false
  property string pluginDir: ""
  property string serverUrl: ""
  property string accessToken: ""
  property var currentItem: null
  property var items: []
  property int index: -1
  property bool playing: false
  property bool ended: false
  property real position: 0
  property real duration: 0
  property real volume: 1
  property bool shuffle: false
  property string repeatMode: "off"
  property var shuffleRemaining: []
  property var shuffleHistory: []
  property string error: ""
  property var pendingItem: null
  property var api: null
  property real listenedSeconds: 0
  property real lastListeningPosition: -1
  property real lastListeningTime: 0
  property real listeningStarted: 0

  onAccessTokenChanged: { listenedSeconds = 0; stop() }
  onServerUrlChanged: { listenedSeconds = 0; stop() }

  function send(command, requestId) {
    var message = {command: command}
    if (requestId !== undefined) message.request_id = requestId
    if (playerProcess.running) playerProcess.write(JSON.stringify(message) + "\n")
  }

  function play(item, sourceItems) {
    if (!accessToken || !api || !api.streamUrl(item)) return false
    var source = Api.arrayValues(sourceItems).slice()
    var selected = -1
    for (var i = 0; i < source.length; i++)
      if (source[i] && source[i].swingTrackHash === item.swingTrackHash) { selected = i; break }
    if (selected < 0) { source = [item]; selected = 0 }
    items = source
    index = selected
    resetShuffle()
    startItem(item)
    return true
  }

  function startItem(item) {
    var url = api && api.streamUrl(item)
    if (!url || !accessToken) { error = "Música indisponível para reprodução."; return }
    finishListening()
    currentItem = item
    ended = false
    position = 0
    duration = Math.max(0, Number(item.durationMs) || 0) / 1000
    error = ""
    pendingItem = item
    if (!playerProcess.running) playerProcess.running = true
    else loadPending()
  }

  function loadPending() {
    if (!pendingItem || !accessToken || !api) return
    var url = api.streamUrl(pendingItem)
    pendingItem = null
    send(["swing-load", url, accessToken])
    send(["set_property", "pause", false])
  }

  function toggle() {
    if (ended && currentItem) startItem(currentItem)
    else send(["cycle", "pause"])
  }
  function seek(value) { send(["seek", Math.max(0, Number(value) || 0), "absolute"]) }
  function setVolume(value) {
    volume = Math.max(0, Math.min(1, Number(value) || 0))
    send(["set_property", "volume", volume * 100])
  }
  function resetShuffle() {
    var remaining = []
    for (var i = 0; i < items.length; i++) if (i !== index) remaining.push(i)
    shuffleRemaining = remaining
    shuffleHistory = []
  }
  function setShuffle(value) { shuffle = value === true; resetShuffle() }
  function cycleRepeat() { repeatMode = repeatMode === "off" ? "context" : (repeatMode === "context" ? "track" : "off") }
  function next() {
    if (shuffle && items.length > 1) {
      if (!shuffleRemaining.length && repeatMode === "context") resetShuffle()
      if (!shuffleRemaining.length) return
      var remaining = shuffleRemaining.slice()
      var slot = Math.floor(Math.random() * remaining.length)
      shuffleHistory = shuffleHistory.concat([index])
      index = remaining.splice(slot, 1)[0]
      shuffleRemaining = remaining
    } else if (index + 1 < items.length) index++
    else if (repeatMode === "context" && items.length) index = 0
    else return
    startItem(items[index])
  }
  function previous() {
    if (shuffle && shuffleHistory.length) {
      var history = shuffleHistory.slice()
      shuffleRemaining = shuffleRemaining.concat([index])
      index = history.pop()
      shuffleHistory = history
      startItem(items[index])
    } else if (index > 0) { index--; startItem(items[index]) } else seek(0)
  }
  function enqueue(item) {
    if (!currentItem || !api || !api.streamUrl(item)) return false
    items = items.concat([item])
    if (shuffle) shuffleRemaining = shuffleRemaining.concat([items.length - 1])
    return true
  }
  function stop() {
    finishListening()
    pendingItem = null
    currentItem = null
    if (playerProcess.running) playerProcess.running = false
    items = []
    index = -1
    playing = false
    ended = false
    position = 0
    duration = 0
  }

  function recordListeningPosition(value, now) {
    var positionValue = Number(value)
    var timeValue = Number(now)
    if (!currentItem || !playing || !isFinite(positionValue) || !isFinite(timeValue)) {
      lastListeningPosition = -1
      return
    }
    if (!listeningStarted) listeningStarted = Math.floor(timeValue / 1000)
    if (lastListeningPosition >= 0) {
      var elapsed = (timeValue - lastListeningTime) / 1000
      var advanced = positionValue - lastListeningPosition
      if (elapsed > 0 && elapsed <= 5 && advanced > 0 && advanced <= elapsed + 0.5)
        listenedSeconds += Math.min(advanced, elapsed)
    }
    lastListeningPosition = positionValue
    lastListeningTime = timeValue
  }

  function finishListening() {
    var item = currentItem
    var seconds = Math.floor(listenedSeconds)
    var started = listeningStarted
    listenedSeconds = 0
    lastListeningPosition = -1
    lastListeningTime = 0
    listeningStarted = 0
    if (item && item.swingTrackHash && seconds >= 5 && started > 0 && accessToken && api)
      api.logTrack(item.swingTrackHash, started, seconds, function(error) {})
  }

  function handleLine(line) {
    var event
    try { event = JSON.parse(line) } catch (e) { return }
    if (event.event === "player-error") { error = "Não foi possível iniciar o mpv."; return }
    if (event.event === "file-loaded") send(["get_property", "pause"], 901)
    else if (event.request_id === 901 && event.error === "success") playing = event.data === false
    else if (event.event === "property-change") {
      if (event.name === "pause") { playing = event.data === false; lastListeningPosition = -1 }
      else if (event.name === "time-pos") {
        position = Math.max(0, Number(event.data) || 0)
        recordListeningPosition(position, Date.now())
      }
      else if (event.name === "duration" && Number(event.data) > 0) duration = Number(event.data)
    } else if (event.event === "end-file") {
      if (event.reason === "eof") {
        finishListening()
        playing = false
        ended = true
        if (repeatMode === "track" && currentItem) startItem(currentItem)
        else next()
      }
      else if (event.reason === "error") { playing = false; error = "Não foi possível reproduzir a música." }
    }
  }

  Process {
    id: playerProcess
    command: ["python3", "-u", root.pluginDir + "/scripts/swing-player.py"]
    stdinEnabled: true
    onRunningChanged: {
      if (running) {
        root.send(["observe_property", 1, "pause"])
        root.send(["observe_property", 2, "time-pos"])
        root.send(["observe_property", 3, "duration"])
        root.loadPending()
      } else if (root.pendingItem) {
        root.pendingItem = null
        root.error = "Não foi possível iniciar o player."
      } else if (root.currentItem) {
        root.playing = false
        root.error = "O player de música foi encerrado."
      }
    }
    stdout: SplitParser { onRead: function(line) { root.handleLine(line) } }
  }
}

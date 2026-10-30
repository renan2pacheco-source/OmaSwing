import QtQuick

Item {
  id: root
  visible: false
  property string serverUrl: ""
  property string accessToken: ""
  property var xhrFactory: function() { return new XMLHttpRequest() }
  property int sessionGeneration: 0
  property int searchGeneration: 0
  property var searchRequest: null
  onAccessTokenChanged: sessionGeneration++
  onServerUrlChanged: sessionGeneration++

  function normalizeTrack(track) {
    if (!track || !track.trackhash) return null
    var artists = Array.isArray(track.artists) ? track.artists : []
    var names = []
    var links = []
    var completeLinks = true
    for (var i = 0; i < artists.length; i++) {
      if (!artists[i] || !artists[i].name) continue
      names.push(String(artists[i].name))
      var artist = normalizeArtist(artists[i])
      if (artist) links.push(artist)
      else completeLinks = false
    }
    return {
      kind: "item", type: "track", id: String(track.trackhash),
      uri: "", name: String(track.title || "Untitled"), subtitle: names.join(", "),
      album: String(track.album || ""), artists: completeLinks ? links : [],
      albumItem: track.albumhash && track.album ? normalizeAlbum({albumhash: track.albumhash,
        title: track.album, albumartists: track.albumartists, image: track.image}) : null,
      durationMs: Math.max(0, Number(track.duration) || 0) * 1000,
      imageUrl: artworkUrl(track.image, "thumbnail"), swingTrackHash: String(track.trackhash),
      swingFilepath: String(track.filepath || ""), swingFavorite: track.is_favorite === true
    }
  }

  function normalizeArtist(artist) {
    if (!artist || !artist.artisthash) return null
    return {kind: "context", type: "artist", id: String(artist.artisthash), uri: "",
      name: String(artist.name || "Artist"), subtitle: "Artist", imageUrl: artworkUrl(artist.image, "artist")}
  }

  function normalizeAlbum(album) {
    if (!album || !album.albumhash) return null
    var artists = Array.isArray(album.albumartists) ? album.albumartists : []
    var names = []
    for (var i = 0; i < artists.length; i++)
      if (artists[i] && artists[i].name) names.push(String(artists[i].name))
    return {kind: "context", type: "album", id: String(album.albumhash), uri: "",
      name: String(album.title || "Album"), subtitle: names.join(", "), imageUrl: artworkUrl(album.image, "thumbnail")}
  }

  function artworkUrl(image, kind) {
    var value = String(image || "")
    var parts = value.split("?")
    if (!/^[A-Za-z0-9_-]+\.(webp|jpg)$/i.test(parts[0]) || parts.length > 2 || !serverUrl) return ""
    var query = ""
    if (parts.length === 2) {
      if (!/^pathhash=[A-Za-z0-9_-]+$/.test(parts[1])) return ""
      query = "?" + parts[1]
    }
    return serverUrl.trim().replace(/\/+$/, "") + "/img/" + kind + "/small/" + encodeURIComponent(parts[0]) + query
  }

  function contextDetails(item, callback) {
    if (!accessToken || !item || !item.id || ["artist", "album"].indexOf(item.type) < 0) {
      callback([], "Artista ou álbum inválido.")
      return
    }
    var request = xhrFactory()
    var generation = sessionGeneration
    var finished = false
    function finish(items, error) {
      if (finished) return
      finished = true
      if (generation === root.sessionGeneration) callback(items, error)
    }
    request.onreadystatechange = function() {
      if (request.readyState !== XMLHttpRequest.DONE) return
      if (request.status !== 200) { finish([], "Não foi possível carregar as músicas."); return }
      var body
      try { body = JSON.parse(request.responseText) } catch (e) { body = null }
      if (!body || !Array.isArray(body.tracks)) { finish([], "Resposta inválida do servidor."); return }
      var items = []
      for (var i = 0; i < body.tracks.length; i++) {
        var track = root.normalizeTrack(body.tracks[i])
        if (track) items.push(track)
      }
      finish(items, "")
    }
    request.onerror = function() { finish([], "Não foi possível alcançar o servidor.") }
    request.ontimeout = function() { finish([], "A solicitação demorou demais.") }
    try {
      var base = serverUrl.trim().replace(/\/+$/, "")
      request.open(item.type === "artist" ? "GET" : "POST", item.type === "artist"
        ? base + "/artist/" + encodeURIComponent(String(item.id)) + "?tracklimit=-1" : base + "/album")
      request.timeout = 15000
      request.setRequestHeader("Authorization", "Bearer " + accessToken)
      if (item.type === "album") request.setRequestHeader("Content-Type", "application/json")
      request.send(item.type === "album" ? JSON.stringify({albumhash: String(item.id)}) : null)
    } catch (e) { finish([], "Não foi possível carregar as músicas.") }
    return request
  }

  function streamUrl(track) {
    if (!track || !track.swingTrackHash || !track.swingFilepath || !serverUrl) return ""
    return serverUrl.trim().replace(/\/+$/, "") + "/file/"
      + encodeURIComponent(String(track.swingTrackHash)) + "/legacy?filepath="
      + encodeURIComponent(String(track.swingFilepath))
  }

  function logTrack(hash, timestamp, duration, callback) {
    var seconds = Math.floor(Number(duration))
    var started = Math.floor(Number(timestamp))
    if (!accessToken || !hash || !isFinite(seconds) || seconds < 5 || !isFinite(started) || started <= 0) {
      callback("Não foi possível registrar a reprodução.")
      return
    }
    var request = xhrFactory()
    var generation = sessionGeneration
    var finished = false
    function finish(error) {
      if (finished) return
      finished = true
      if (generation === root.sessionGeneration) callback(error)
    }
    request.onreadystatechange = function() {
      if (request.readyState === XMLHttpRequest.DONE)
        finish(request.status >= 200 && request.status < 300 ? "" : "Não foi possível registrar a reprodução.")
    }
    request.onerror = function() { finish("Não foi possível alcançar o servidor.") }
    request.ontimeout = function() { finish("A solicitação demorou demais.") }
    try {
      request.open("POST", serverUrl.trim().replace(/\/+$/, "") + "/logger/track/log")
      request.timeout = 15000
      request.setRequestHeader("Authorization", "Bearer " + accessToken)
      request.setRequestHeader("Content-Type", "application/json")
      request.send(JSON.stringify({trackhash: String(hash), timestamp: started, duration: seconds, source: "tr:" + String(hash)}))
    } catch (e) { finish("Não foi possível registrar a reprodução.") }
  }

  function topStats(kind, period, callback) {
    if (!accessToken || ["tracks", "artists"].indexOf(kind) < 0
        || ["week", "month", "year", "alltime"].indexOf(period) < 0) {
      callback([], "Parâmetros de estatísticas inválidos."); return
    }
    var request = xhrFactory()
    var generation = sessionGeneration
    var finished = false
    function finish(items, error) {
      if (finished) return
      finished = true
      if (generation === root.sessionGeneration) callback(items, error)
    }
    request.onreadystatechange = function() {
      if (request.readyState !== XMLHttpRequest.DONE) return
      if (request.status !== 200) { finish([], "Não foi possível carregar as estatísticas."); return }
      var body
      try { body = JSON.parse(request.responseText) } catch (e) { body = null }
      if (!body || !Array.isArray(body[kind])) { finish([], "Resposta inválida do servidor."); return }
      var items = []
      for (var i = 0; i < body[kind].length; i++) {
        var item = kind === "tracks" ? root.normalizeTrack(body[kind][i]) : root.normalizeArtist(body[kind][i])
        if (item) items.push(item)
      }
      finish(items, "")
    }
    request.onerror = function() { finish([], "Não foi possível alcançar o servidor.") }
    request.ontimeout = function() { finish([], "A solicitação demorou demais.") }
    try {
      request.open("GET", serverUrl.trim().replace(/\/+$/, "") + "/logger/top-" + kind + "?duration=" + period + "&limit=20")
      request.timeout = 15000
      request.setRequestHeader("Authorization", "Bearer " + accessToken)
      request.send()
    } catch (e) { finish([], "Não foi possível carregar as estatísticas.") }
  }

  function discover(callback) {
    if (!accessToken) { callback([], "Entre no Swing Music primeiro."); return }
    var request = xhrFactory()
    var generation = sessionGeneration
    var finished = false
    function finish(items, error) {
      if (finished) return
      finished = true
      if (generation === root.sessionGeneration) callback(items, error)
    }
    request.onreadystatechange = function() {
      if (request.readyState !== XMLHttpRequest.DONE) return
      if (request.status !== 200) { finish([], "Não foi possível carregar as recomendações."); return }
      var groups
      try { groups = JSON.parse(request.responseText) } catch (e) { groups = null }
      if (!Array.isArray(groups)) { finish([], "Resposta inválida do servidor."); return }
      var items = []
      var seen = {}
      for (var i = 0; i < groups.length; i++) {
        if (!groups[i]) continue
        var group = groups[i].top_streamed_weekly_artists || groups[i].top_streamed_monthly_artists
        var rows = group && Array.isArray(group.items) ? group.items : []
        for (var j = 0; j < rows.length; j++) {
          var artist = rows[j] && rows[j].type === "artist" ? root.normalizeArtist(rows[j].item) : null
          if (artist && !seen[artist.id]) { seen[artist.id] = true; items.push(artist) }
        }
      }
      finish(items, "")
    }
    request.onerror = function() { finish([], "Não foi possível alcançar o servidor.") }
    request.ontimeout = function() { finish([], "A solicitação demorou demais.") }
    try {
      request.open("GET", serverUrl.trim().replace(/\/+$/, "") + "/nothome/?limit=30")
      request.timeout = 15000
      request.setRequestHeader("Authorization", "Bearer " + accessToken)
      request.send()
    } catch (e) { finish([], "Não foi possível carregar as recomendações.") }
  }

  function home(callback) {
    if (!accessToken) { callback([], "Entre no Swing Music primeiro."); return }
    var request = xhrFactory()
    var generation = sessionGeneration
    var finished = false
    function finish(items, error) {
      if (finished) return
      finished = true
      if (generation === root.sessionGeneration) callback(items, error)
    }
    request.onreadystatechange = function() {
      if (request.readyState !== XMLHttpRequest.DONE) return
      if (request.status !== 200) { finish([], "Não foi possível carregar seu histórico."); return }
      var body
      try { body = JSON.parse(request.responseText) } catch (e) { body = null }
      if (!Array.isArray(body)) { finish([], "Resposta inválida do servidor."); return }
      var items = []
      for (var i = 0; i < body.length; i++) {
        var group = body[i] && body[i].recently_played
        if (!group || !Array.isArray(group.items)) continue
        for (var j = 0; j < group.items.length; j++) {
          var row = group.items[j]
          if (!row || row.type !== "track") continue
          var track = root.normalizeTrack(row.item)
          if (track && track.swingFilepath) items.push(track)
        }
      }
      finish(items, "")
    }
    request.onerror = function() { finish([], "Não foi possível alcançar o servidor.") }
    request.ontimeout = function() { finish([], "A solicitação demorou demais.") }
    try {
      request.open("GET", serverUrl.trim().replace(/\/+$/, "") + "/nothome/?limit=30")
      request.timeout = 15000
      request.setRequestHeader("Authorization", "Bearer " + accessToken)
      request.send()
    } catch (e) { finish([], "Não foi possível carregar seu histórico.") }
  }

  function setFavorite(hash, favorite, callback) {
    if (!accessToken || !hash) { callback("Não foi possível alterar o favorito."); return }
    var request = xhrFactory()
    var generation = sessionGeneration
    var finished = false
    function finish(error) {
      if (finished) return
      finished = true
      if (generation === root.sessionGeneration) callback(error)
    }
    request.onreadystatechange = function() {
      if (request.readyState === XMLHttpRequest.DONE)
        finish(request.status >= 200 && request.status < 300 ? "" : "Não foi possível alterar o favorito.")
    }
    request.onerror = function() { finish("Não foi possível alcançar o servidor.") }
    request.ontimeout = function() { finish("A solicitação demorou demais.") }
    try {
      request.open("POST", serverUrl.trim().replace(/\/+$/, "") + (favorite ? "/favorites/add" : "/favorites/remove"))
      request.timeout = 15000
      request.setRequestHeader("Authorization", "Bearer " + accessToken)
      request.setRequestHeader("Content-Type", "application/json")
      request.send(JSON.stringify({hash: String(hash), type: "track"}))
    } catch (e) { finish("Não foi possível alterar o favorito.") }
  }

  function playlists(callback) {
    if (!accessToken) { callback([], "Entre no Swing Music primeiro."); return }
    var request = xhrFactory()
    var generation = sessionGeneration
    var finished = false
    function finish(items, error) {
      if (finished) return
      finished = true
      if (generation === root.sessionGeneration) callback(items, error)
    }
    request.onreadystatechange = function() {
      if (request.readyState !== XMLHttpRequest.DONE) return
      if (request.status !== 200) { finish([], "Não foi possível carregar as playlists."); return }
      var body
      try { body = JSON.parse(request.responseText) } catch (e) { body = null }
      if (!body || !Array.isArray(body.data)) { finish([], "Resposta inválida do servidor."); return }
      var items = []
      for (var i = 0; i < body.data.length; i++) {
        var playlist = body.data[i]
        if (playlist && playlist.id !== undefined && playlist.id !== null) {
          var imageUrl = root.artworkUrl(playlist.image, "thumbnail")
          var images = Array.isArray(playlist.images) ? playlist.images : []
          for (var j = 0; !imageUrl && j < images.length; j++)
            imageUrl = root.artworkUrl(images[j] && images[j].image, "thumbnail")
          items.push({id: String(playlist.id), type: "playlist", kind: "context", uri: "",
            name: String(playlist.name || "Playlist"), imageUrl: imageUrl})
        }
      }
      finish(items, "")
    }
    request.onerror = function() { finish([], "Não foi possível alcançar o servidor.") }
    request.ontimeout = function() { finish([], "A solicitação demorou demais.") }
    try {
      request.open("GET", serverUrl.trim().replace(/\/+$/, "") + "/playlists")
      request.timeout = 15000
      request.setRequestHeader("Authorization", "Bearer " + accessToken)
      request.send()
    } catch (e) { finish([], "Não foi possível carregar as playlists.") }
  }

  function createPlaylist(name, callback) {
    var value = String(name || "").trim()
    if (!accessToken || !value) { callback(null, "Informe o nome da playlist."); return }
    var request = xhrFactory()
    var generation = sessionGeneration
    var finished = false
    function finish(item, error) {
      if (finished) return
      finished = true
      if (generation === root.sessionGeneration) callback(item, error)
    }
    request.onreadystatechange = function() {
      if (request.readyState !== XMLHttpRequest.DONE) return
      if (request.status < 200 || request.status >= 300) {
        finish(null, request.status === 409 ? "Já existe uma playlist com esse nome." : "Não foi possível criar a playlist.")
        return
      }
      var body
      try { body = JSON.parse(request.responseText) } catch (e) { body = null }
      var row = body && body.playlist
      if (!row || row.id === undefined || row.id === null) { finish(null, "Resposta inválida do servidor."); return }
      finish({id: String(row.id), type: "playlist", kind: "context", uri: "",
        name: String(row.name || value), imageUrl: ""}, "")
    }
    request.onerror = function() { finish(null, "Não foi possível alcançar o servidor.") }
    request.ontimeout = function() { finish(null, "A solicitação demorou demais.") }
    try {
      request.open("POST", serverUrl.trim().replace(/\/+$/, "") + "/playlists/new")
      request.timeout = 15000
      request.setRequestHeader("Authorization", "Bearer " + accessToken)
      request.setRequestHeader("Content-Type", "application/json")
      request.send(JSON.stringify({name: value.slice(0, 100)}))
    } catch (e) { finish(null, "Não foi possível criar a playlist.") }
  }

  function removePlaylistTrack(id, hash, index, callback) {
    if (!accessToken || !/^\d+$/.test(String(id)) || !hash || !Number.isInteger(index) || index < 0) {
      callback("Música ou posição inválida."); return
    }
    var request = xhrFactory()
    var generation = sessionGeneration
    var finished = false
    function finish(error) {
      if (finished) return
      finished = true
      if (generation === root.sessionGeneration) callback(error)
    }
    request.onreadystatechange = function() {
      if (request.readyState === XMLHttpRequest.DONE)
        finish(request.status >= 200 && request.status < 300 ? "" : "Não foi possível remover a música.")
    }
    request.onerror = function() { finish("Não foi possível alcançar o servidor.") }
    request.ontimeout = function() { finish("A solicitação demorou demais.") }
    try {
      request.open("POST", serverUrl.trim().replace(/\/+$/, "") + "/playlists/" + encodeURIComponent(String(id)) + "/remove-tracks")
      request.timeout = 15000
      request.setRequestHeader("Authorization", "Bearer " + accessToken)
      request.setRequestHeader("Content-Type", "application/json")
      request.send(JSON.stringify({tracks: [{trackhash: String(hash), index: index}]}))
    } catch (e) { finish("Não foi possível remover a música.") }
  }

  function addPlaylistTrack(id, hash, callback) {
    if (!accessToken || !/^\d+$/.test(String(id)) || !hash) { callback("Playlist ou música inválida."); return }
    var request = xhrFactory()
    var generation = sessionGeneration
    var finished = false
    function finish(error) {
      if (finished) return
      finished = true
      if (generation === root.sessionGeneration) callback(error)
    }
    request.onreadystatechange = function() {
      if (request.readyState !== XMLHttpRequest.DONE) return
      finish(request.status >= 200 && request.status < 300 ? ""
        : (request.status === 409 ? "A música já está na playlist." : "Não foi possível adicionar à playlist."))
    }
    request.onerror = function() { finish("Não foi possível alcançar o servidor.") }
    request.ontimeout = function() { finish("A solicitação demorou demais.") }
    try {
      request.open("POST", serverUrl.trim().replace(/\/+$/, "") + "/playlists/" + encodeURIComponent(String(id)) + "/add")
      request.timeout = 15000
      request.setRequestHeader("Authorization", "Bearer " + accessToken)
      request.setRequestHeader("Content-Type", "application/json")
      request.send(JSON.stringify({itemtype: "tracks", itemhash: String(hash)}))
    } catch (e) { finish("Não foi possível adicionar à playlist.") }
  }

  function playlistTracks(id, start, callback) {
    if (!accessToken || !/^\d+$/.test(String(id))) { callback([], "Playlist inválida.", false); return }
    var offset = Math.max(0, Math.floor(Number(start) || 0))
    var request = xhrFactory()
    var generation = sessionGeneration
    var finished = false
    function finish(items, error, more, nextOffset) {
      if (finished) return
      finished = true
      if (generation === root.sessionGeneration) callback(items, error, more, nextOffset)
    }
    request.onreadystatechange = function() {
      if (request.readyState !== XMLHttpRequest.DONE) return
      if (request.status !== 200) { finish([], "Não foi possível carregar a playlist.", false); return }
      var body
      try { body = JSON.parse(request.responseText) } catch (e) { body = null }
      if (!body || !Array.isArray(body.tracks)) { finish([], "Resposta inválida do servidor.", false); return }
      var items = []
      for (var i = 0; i < body.tracks.length; i++) {
        var item = root.normalizeTrack(body.tracks[i])
        if (item) { item.playlistPosition = offset + i; items.push(item) }
      }
      finish(items, "", body.tracks.length === 50, offset + body.tracks.length)
    }
    request.onerror = function() { finish([], "Não foi possível alcançar o servidor.", false) }
    request.ontimeout = function() { finish([], "A solicitação demorou demais.", false) }
    try {
      request.open("GET", serverUrl.trim().replace(/\/+$/, "") + "/playlists/" + encodeURIComponent(String(id))
        + "?start=" + offset + "&limit=50")
      request.timeout = 15000
      request.setRequestHeader("Authorization", "Bearer " + accessToken)
      request.send()
    } catch (e) { finish([], "Não foi possível carregar a playlist.", false) }
  }

  function favoriteTracks(callback, start) {
    if (!accessToken) { callback([], "Entre no Swing Music primeiro."); return }
    var offset = Math.max(0, Math.floor(Number(start) || 0))
    var request = xhrFactory()
    var generation = sessionGeneration
    var finished = false
    function finish(items, error, rawCount) {
      if (finished) return
      finished = true
      if (generation !== root.sessionGeneration) return
      callback(items, error, rawCount === 50, offset + (rawCount || 0))
    }
    request.onreadystatechange = function() {
      if (request.readyState !== XMLHttpRequest.DONE) return
      if (request.status !== 200) { finish([], "Não foi possível carregar os favoritos."); return }
      var body
      try { body = JSON.parse(request.responseText) } catch (e) { body = null }
      if (!body || !Array.isArray(body.tracks)) { finish([], "Resposta inválida do servidor."); return }
      var items = []
      for (var i = 0; i < body.tracks.length; i++) {
        var item = root.normalizeTrack(body.tracks[i])
        if (item) items.push(item)
      }
      finish(items, "", body.tracks.length)
    }
    request.onerror = function() { finish([], "Não foi possível alcançar o servidor.") }
    request.ontimeout = function() { finish([], "A solicitação demorou demais.") }
    try {
      request.open("GET", serverUrl.trim().replace(/\/+$/, "") + "/favorites/tracks?start="
        + offset + "&limit=50")
      request.timeout = 15000
      request.setRequestHeader("Authorization", "Bearer " + accessToken)
      request.send()
    } catch (e) { finish([], "Não foi possível carregar os favoritos.") }
  }

  function searchTracks(query, callback) {
    if (!accessToken) { callback([], "Entre no Swing Music primeiro."); return }
    var request = xhrFactory()
    var generation = sessionGeneration
    var finished = false
    function finish(items, error) {
      if (finished) return
      finished = true
      if (generation !== root.sessionGeneration) {
        callback([], "A sessão foi alterada.")
        return
      }
      callback(items, error)
    }
    request.onreadystatechange = function() {
      if (request.readyState !== XMLHttpRequest.DONE) return
      if (request.status !== 200) { finish([], "Não foi possível buscar músicas."); return }
      var body
      try { body = JSON.parse(request.responseText) } catch (e) { body = null }
      if (!body || !Array.isArray(body.results)) { finish([], "Resposta inválida do servidor."); return }
      finish(body.results, "")
    }
    request.onerror = function() { finish([], "Não foi possível alcançar o servidor.") }
    request.ontimeout = function() { finish([], "A busca demorou demais.") }
    try {
      request.open("GET", serverUrl.trim().replace(/\/+$/, "")
        + "/search/?itemtype=tracks&q=" + encodeURIComponent(query))
      request.timeout = 15000
      request.setRequestHeader("Authorization", "Bearer " + accessToken)
      request.send()
    } catch (e) { finish([], "Não foi possível iniciar a busca.") }
  }

  function cancelSearch() {
    searchGeneration++
    if (searchRequest) {
      try { searchRequest.abort() } catch (e) {}
      searchRequest = null
    }
  }

  function abortRequest(request) {
    if (request) try { request.abort() } catch (e) {}
  }

  function search(query, type, callback) {
    return searchPage(query, type, "0", callback)
  }

  function searchPage(query, type, offset, callback) {
    var category = String(type || "track")
    if (["track", "artist", "album"].indexOf(category) < 0) {
      callback({}, "Este tipo de busca não está disponível no Swing Music.")
      return
    }
    if (!accessToken) { callback({}, "Entre no Swing Music primeiro."); return }
    var start = /^\d+$/.test(String(offset)) ? Math.max(0, Math.floor(Number(offset))) : 0
    var request = xhrFactory()
    var session = sessionGeneration
    var generation = ++searchGeneration
    searchRequest = request
    var finished = false
    function finish(groups, error) {
      if (finished) return
      finished = true
      if (generation !== root.searchGeneration || session !== root.sessionGeneration) return
      root.searchRequest = null
      callback(groups, error)
    }
    request.onreadystatechange = function() {
      if (request.readyState !== XMLHttpRequest.DONE) return
      if (request.status !== 200) { finish({}, "Não foi possível buscar músicas."); return }
      var body
      try { body = JSON.parse(request.responseText) } catch (e) { body = null }
      if (!body || !Array.isArray(body.results)) { finish({}, "Resposta inválida do servidor."); return }
      var items = []
      for (var i = 0; i < body.results.length; i++) {
        var item = category === "artist" ? root.normalizeArtist(body.results[i])
          : (category === "album" ? root.normalizeAlbum(body.results[i]) : root.normalizeTrack(body.results[i]))
        if (item) items.push(item)
      }
      var groups = ({})
      groups[category] = {items: items, next: body.more === true ? String(start + 30) : "", previous: "", total: start + items.length}
      finish(groups, "")
    }
    request.onerror = function() { finish({}, "Não foi possível alcançar o servidor.") }
    request.ontimeout = function() { finish({}, "A busca demorou demais.") }
    try {
      request.open("GET", serverUrl.trim().replace(/\/+$/, "")
        + "/search/?itemtype=" + (category === "artist" ? "artists" : (category === "album" ? "albums" : "tracks"))
        + "&q=" + encodeURIComponent(query) + "&start=" + start + "&limit=30")
      request.timeout = 15000
      request.setRequestHeader("Authorization", "Bearer " + accessToken)
      request.send()
    } catch (e) { finish({}, "Não foi possível iniciar a busca.") }
    return request
  }
}

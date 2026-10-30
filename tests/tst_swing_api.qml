import QtQuick
import QtTest
import ".." as Plugin

TestCase {
  id: testCase
  name: "SwingApi"
  property var request: null
  Component { id: apiComponent; Plugin.SwingApi {} }

  function makeRequest() {
    request = {
      open: function(method, url) { this.method = method; this.url = url },
      setRequestHeader: function(name, value) { this.headerName = name; this.headerValue = value },
      send: function(body) { this.body = body },
      finish: function(status, data) {
        this.status = status
        this.responseText = JSON.stringify(data)
        this.readyState = XMLHttpRequest.DONE
        this.onreadystatechange()
      }
    }
    return request
  }

  function test_statsUsesSwingCharts() {
    var api = createTemporaryObject(apiComponent, testCase)
    api.serverUrl = "http://hp:1970"
    api.accessToken = "token"
    api.xhrFactory = makeRequest
    var result = null
    api.topStats("tracks", "month", function(items, error) { result = items })
    compare(request.url, "http://hp:1970/logger/top-tracks?duration=month&limit=20")
    request.finish(200, {tracks: [{trackhash: "abc", title: "Song"}]})
    compare(result[0].id, "abc")
    api.topStats("artists", "alltime", function(items, error) { result = items })
    request.finish(200, {artists: [{artisthash: "artist", name: "Artist"}]})
    compare(result[0].id, "artist")
  }

  function test_removePlaylistTrackUsesExactPosition() {
    var api = createTemporaryObject(apiComponent, testCase)
    api.serverUrl = "http://hp:1970"
    api.accessToken = "token"
    api.xhrFactory = makeRequest
    var result = null
    api.removePlaylistTrack("42", "abc", 7, function(error) { result = error })
    compare(request.url, "http://hp:1970/playlists/42/remove-tracks")
    compare(request.method, "POST")
    compare(JSON.parse(request.body).tracks[0].index, 7)
    compare(JSON.parse(request.body).tracks[0].trackhash, "abc")
    request.finish(200, {})
    compare(result, "")
  }

  function test_discoverLoadsSwingArtists() {
    var api = createTemporaryObject(apiComponent, testCase)
    api.serverUrl = "http://hp:1970"
    api.accessToken = "token"
    api.xhrFactory = makeRequest
    var result = null
    api.discover(function(items, error) { result = items })
    request.finish(200, [{top_streamed_weekly_artists: {items: [
      {type: "artist", item: {artisthash: "artist", name: "Artist", image: "a.webp"}}
    ]}}, {top_streamed_monthly_artists: {items: [
      {type: "artist", item: {artisthash: "artist", name: "Artist"}}
    ]}}])
    compare(result.length, 1)
    compare(result[0].id, "artist")
  }

  function test_playlistsUseServerArtwork() {
    var api = createTemporaryObject(apiComponent, testCase)
    api.serverUrl = "http://hp:1970"
    api.accessToken = "test-token"
    api.xhrFactory = makeRequest
    var result = null
    api.playlists(function(items, error) { result = items })
    request.finish(200, {data: [
      {id: 1, image: "None", images: [{image: "abc.webp?pathhash=xyz"}]},
      {id: 2, image: "cover.webp", images: []},
      {id: 3, images: [{image: "../../secret"}]}
    ]})
    compare(result[0].imageUrl, "http://hp:1970/img/thumbnail/small/abc.webp?pathhash=xyz")
    compare(result[1].imageUrl, "http://hp:1970/img/thumbnail/small/cover.webp")
    compare(result[2].imageUrl, "")
  }

  function test_scrobbleUsesAuthenticatedSwingEndpoint() {
    var api = createTemporaryObject(apiComponent, testCase)
    api.serverUrl = "http://127.0.0.1:1970/"
    api.accessToken = "test-token"
    api.xhrFactory = makeRequest
    var result = null
    api.logTrack("abc", 1700000000, 12, function(error) { result = error })
    compare(request.method, "POST")
    compare(request.url, "http://127.0.0.1:1970/logger/track/log")
    var body = JSON.parse(request.body)
    compare(body.trackhash, "abc")
    compare(body.timestamp, 1700000000)
    compare(body.duration, 12)
    compare(body.source, "tr:abc")
    verify(body.userid === undefined)
    request.finish(201, {msg: "recorded"})
    compare(result, "")
  }

  function test_scrobbleRejectsShortAndStalePlays() {
    var api = createTemporaryObject(apiComponent, testCase)
    api.serverUrl = "http://127.0.0.1:1970"
    api.accessToken = "first"
    api.xhrFactory = makeRequest
    request = null
    var result = null
    api.logTrack("abc", 1700000000, 4, function(error) { result = error })
    verify(result !== "")
    compare(request, null)
    result = null
    api.logTrack("abc", 1700000000, 5, function(error) { result = error })
    api.accessToken = "second"
    request.finish(201, {})
    compare(result, null)
  }

  function test_homeLoadsOnlyPlayableHistoryFromHeterogeneousGroups() {
    var api = createTemporaryObject(apiComponent, testCase)
    api.serverUrl = "http://127.0.0.1:1970/"
    api.accessToken = "test-token"
    api.xhrFactory = makeRequest
    var result = null
    api.home(function(items, error) { result = {items: items, error: error} })
    compare(request.url, "http://127.0.0.1:1970/nothome/?limit=30")
    compare(request.headerValue, "Bearer test-token")
    request.finish(200, [{recently_played: {items: [
      {type: "track", item: {trackhash: "abc", title: "Song", filepath: "/music/song"}},
      {type: "album", item: {title: "Album"}}, {type: "track", item: {title: "Invalid"}}
    ]}}, {other: {items: [{type: "track", item: {trackhash: "other"}}]}}])
    compare(result.error, "")
    compare(result.items.length, 1)
    compare(result.items[0].swingFilepath, "/music/song")
  }

  function test_homeEmptyErrorsAndStaleSession() {
    var api = createTemporaryObject(apiComponent, testCase)
    api.serverUrl = "http://127.0.0.1:1970"
    api.accessToken = "first"
    api.xhrFactory = makeRequest
    var result = null
    api.home(function(items, error) { result = {items: items, error: error} })
    request.finish(200, [])
    compare(result.items.length, 0)
    compare(result.error, "")
    api.home(function(items, error) { result = {items: items, error: error} })
    request.finish(200, {})
    verify(result.error !== "")
    result = null
    api.home(function(items, error) { result = {items: items, error: error} })
    api.accessToken = "second"
    request.finish(200, [])
    compare(result, null)
  }

  function test_searchUsesAuthenticatedSwingEndpoint() {
    var api = createTemporaryObject(apiComponent, testCase)
    api.serverUrl = "http://127.0.0.1:1970/"
    api.accessToken = "test-token"
    api.xhrFactory = makeRequest
    var result = null
    api.searchTracks("rock & roll", function(items, error) { result = {items: items, error: error} })
    compare(request.method, "GET")
    compare(request.url, "http://127.0.0.1:1970/search/?itemtype=tracks&q=rock%20%26%20roll")
    compare(request.headerName, "Authorization")
    compare(request.headerValue, "Bearer test-token")
    request.finish(200, {results: [{title: "Song"}]})
    compare(result.items[0].title, "Song")
    compare(result.error, "")
  }

  function test_sessionChangeDiscardsOldResults() {
    var api = createTemporaryObject(apiComponent, testCase)
    api.serverUrl = "http://127.0.0.1:1970"
    api.accessToken = "first"
    api.xhrFactory = makeRequest
    var result = null
    api.searchTracks("song", function(items, error) { result = {items: items, error: error} })
    api.accessToken = "second"
    request.finish(200, {results: [{title: "old account"}]})
    verify(result !== null)
    compare(result.items.length, 0)
    verify(result.error !== "")
  }

  function test_trackIsMappedForExistingMediaRows() {
    var api = createTemporaryObject(apiComponent, testCase)
    var track = api.normalizeTrack({trackhash: "abc", title: "Song", album: "Album",
      artists: [{name: "Artist"}], duration: 180})
    compare(track.kind, "item")
    compare(track.type, "track")
    compare(track.id, "abc")
    compare(track.name, "Song")
    compare(track.subtitle, "Artist")
    compare(track.album, "Album")
    compare(track.durationMs, 180000)
    compare(api.normalizeTrack({title: "Missing hash"}), null)
  }

  function test_trackArtistLinksUseSwingIdentity() {
    var api = createTemporaryObject(apiComponent, testCase)
    var track = api.normalizeTrack({trackhash: "song", artists: [{name: "Artist", artisthash: "artist123"}]})
    compare(track.artists[0].kind, "context")
    compare(track.artists[0].type, "artist")
    compare(track.artists[0].id, "artist123")
  }

  function test_trackAlbumLinkUsesSwingIdentity() {
    var api = createTemporaryObject(apiComponent, testCase)
    var track = api.normalizeTrack({trackhash: "song", albumhash: "album123", album: "Album"})
    compare(track.albumItem.kind, "context")
    compare(track.albumItem.type, "album")
    compare(track.albumItem.id, "album123")
  }

  function test_trackRetainsFilepathForStreaming() {
    var api = createTemporaryObject(apiComponent, testCase)
    var track = api.normalizeTrack({trackhash: "abc", title: "Song", filepath: "/music/Album/Song.mp3"})
    compare(track.swingFilepath, "/music/Album/Song.mp3")
  }

  function test_streamUrlEscapesHashAndFilepathWithoutCredentials() {
    var api = createTemporaryObject(apiComponent, testCase)
    api.serverUrl = "http://127.0.0.1:1970/"
    api.accessToken = "secret-token"
    var url = api.streamUrl({swingTrackHash: "a/b", swingFilepath: "/music/A & B.mp3"})
    compare(url, "http://127.0.0.1:1970/file/a%2Fb/legacy?filepath=%2Fmusic%2FA%20%26%20B.mp3")
    verify(url.indexOf(api.accessToken) < 0)
    compare(api.streamUrl({swingTrackHash: "a"}), "")
  }

  function test_favoriteTracksUseSwingAndNormalize() {
    var api = createTemporaryObject(apiComponent, testCase)
    api.serverUrl = "http://127.0.0.1:1970"
    api.accessToken = "test-token"
    api.xhrFactory = makeRequest
    var result = null
    api.favoriteTracks(function(items, error) { result = {items: items, error: error} })
    compare(request.method, "GET")
    compare(request.url, "http://127.0.0.1:1970/favorites/tracks?start=0&limit=50")
    compare(request.headerValue, "Bearer test-token")
    request.finish(200, {tracks: [{trackhash: "abc", title: "Favorite", filepath: "/music/test.mp3"}]})
    compare(result.items[0].name, "Favorite")
    compare(result.items[0].swingFilepath, "/music/test.mp3")
    compare(result.error, "")
  }

  function test_favoritePagingUsesRawPageLength() {
    var api = createTemporaryObject(apiComponent, testCase)
    api.serverUrl = "http://127.0.0.1:1970"
    api.accessToken = "test-token"
    api.xhrFactory = makeRequest
    var more = false
    var next = 0
    api.favoriteTracks(function(items, error, hasMore, nextOffset) { more = hasMore; next = nextOffset }, 50)
    var raw = []
    for (var i = 0; i < 50; i++) raw.push(i === 0 ? {} : {trackhash: "id" + i})
    request.finish(200, {tracks: raw})
    compare(more, true)
    compare(next, 100)
  }

  function test_favoriteMutationUsesSwingAndDropsStaleResponse() {
    var api = createTemporaryObject(apiComponent, testCase)
    api.serverUrl = "http://127.0.0.1:1970"
    api.accessToken = "test-token"
    api.xhrFactory = makeRequest
    var result = null
    api.setFavorite("0123456789abcdef", true, function(error) { result = error })
    compare(request.method, "POST")
    compare(request.url, "http://127.0.0.1:1970/favorites/add")
    compare(JSON.parse(request.body).hash, "0123456789abcdef")
    compare(JSON.parse(request.body).type, "track")
    request.finish(200, {msg: "Added to favorites"})
    compare(result, "")
    api.setFavorite("0123456789abcdef", false, function(error) { result = error })
    compare(request.url, "http://127.0.0.1:1970/favorites/remove")
    result = null
    api.accessToken = "new-session"
    request.finish(200, {msg: "Removed"})
    compare(result, null)
  }

  function test_normalizedTrackRetainsFavoriteState() {
    var api = createTemporaryObject(apiComponent, testCase)
    compare(api.normalizeTrack({trackhash: "abc", is_favorite: true}).swingFavorite, true)
    compare(api.normalizeTrack({trackhash: "abc", is_favorite: false}).swingFavorite, false)
  }

  function test_favoriteMutationReportsFailure() {
    var api = createTemporaryObject(apiComponent, testCase)
    api.serverUrl = "http://127.0.0.1:1970"
    api.accessToken = "test-token"
    api.xhrFactory = makeRequest
    var error = null
    api.setFavorite("0123456789abcdef", true, function(message) { error = message })
    request.finish(500, {msg: "server error"})
    verify(error !== "")
    verify(error.indexOf("test-token") < 0)
  }

  function test_playlistListUsesSwingIdentity() {
    var api = createTemporaryObject(apiComponent, testCase)
    api.serverUrl = "http://127.0.0.1:1970"
    api.accessToken = "test-token"
    api.xhrFactory = makeRequest
    var result = null
    api.playlists(function(items, error) { result = {items: items, error: error} })
    compare(request.url, "http://127.0.0.1:1970/playlists")
    request.finish(200, {data: [{id: 7, name: "Minha playlist"}]})
    compare(result.items[0].id, "7")
    compare(result.items[0].name, "Minha playlist")
    compare(result.items[0].type, "playlist")
    compare(result.items[0].uri, "")
  }

  function test_playlistTracksAreAuthenticatedAndPaged() {
    var api = createTemporaryObject(apiComponent, testCase)
    api.serverUrl = "http://127.0.0.1:1970"
    api.accessToken = "test-token"
    api.xhrFactory = makeRequest
    var result = null
    api.playlistTracks("7", 50, function(items, error, more) { result = {items: items, error: error, more: more} })
    compare(request.url, "http://127.0.0.1:1970/playlists/7?start=50&limit=50")
    compare(request.headerValue, "Bearer test-token")
    request.finish(200, {tracks: [{trackhash: "abc", title: "Song", filepath: "/music/song"}]})
    compare(result.items[0].swingFilepath, "/music/song")
    compare(result.more, false)
  }

  function test_playlistPagingCountsRawRows() {
    var api = createTemporaryObject(apiComponent, testCase)
    api.serverUrl = "http://127.0.0.1:1970"
    api.accessToken = "test-token"
    api.xhrFactory = makeRequest
    var next = 0
    api.playlistTracks("7", 50, function(items, error, more, offset) { next = offset })
    var raw = []
    for (var i = 0; i < 50; i++) raw.push(i === 0 ? {} : {trackhash: "id" + i})
    request.finish(200, {tracks: raw})
    compare(next, 100)
  }

  function test_createPlaylistUsesSwingEndpoint() {
    var api = createTemporaryObject(apiComponent, testCase)
    api.serverUrl = "http://127.0.0.1:1970"
    api.accessToken = "test-token"
    api.xhrFactory = makeRequest
    var result = null
    api.createPlaylist("Minha lista", function(item, error) { result = {item: item, error: error} })
    compare(request.method, "POST")
    compare(request.url, "http://127.0.0.1:1970/playlists/new")
    compare(JSON.parse(request.body).name, "Minha lista")
    request.finish(201, {playlist: {id: 12, name: "Minha lista"}})
    compare(result.item.id, "12")
    compare(result.item.type, "playlist")
    compare(result.error, "")
  }

  function test_addTrackToPlaylistUsesSwingContract() {
    var api = createTemporaryObject(apiComponent, testCase)
    api.serverUrl = "http://127.0.0.1:1970"
    api.accessToken = "test-token"
    api.xhrFactory = makeRequest
    var result = null
    api.addPlaylistTrack("12", "0123456789abcdef", function(error) { result = error })
    compare(request.method, "POST")
    compare(request.url, "http://127.0.0.1:1970/playlists/12/add")
    compare(JSON.parse(request.body).itemtype, "tracks")
    compare(JSON.parse(request.body).itemhash, "0123456789abcdef")
    request.finish(200, {msg: "Done"})
    compare(result, "")
  }

  function test_searchReturnsExistingSearchControllerShape() {
    var api = createTemporaryObject(apiComponent, testCase)
    api.serverUrl = "http://127.0.0.1:1970"
    api.accessToken = "test-token"
    api.xhrFactory = makeRequest
    var result = null
    api.search("song", "track", function(groups, error) { result = {groups: groups, error: error} })
    compare(request.url, "http://127.0.0.1:1970/search/?itemtype=tracks&q=song&start=0&limit=30")
    request.finish(200, {results: [{trackhash: "abc", title: "Song", artists: [{name: "Artist"}], duration: 60}], more: true})
    compare(result.groups.track.items[0].id, "abc")
    compare(result.groups.track.next, "30")
    compare(result.error, "")
  }

  function test_searchNextPageUsesOffsetAndPreservesMore() {
    var api = createTemporaryObject(apiComponent, testCase)
    api.serverUrl = "http://127.0.0.1:1970"
    api.accessToken = "test-token"
    api.xhrFactory = makeRequest
    var result = null
    api.searchPage("song", "track", "30", function(groups, error) { result = {groups: groups, error: error} })
    compare(request.url, "http://127.0.0.1:1970/search/?itemtype=tracks&q=song&start=30&limit=30")
    request.finish(200, {results: [{trackhash: "next", title: "Next"}], more: true})
    compare(result.groups.track.items[0].id, "next")
    compare(result.groups.track.next, "60")
    compare(result.error, "")
  }

  function test_artistAndAlbumSearchNormalizeAndPaginate() {
    var api = createTemporaryObject(apiComponent, testCase)
    api.serverUrl = "http://127.0.0.1:1970"
    api.accessToken = "test-token"
    api.xhrFactory = makeRequest
    var result = null
    api.searchPage("art", "artist", "30", function(groups, error) { result = {groups: groups, error: error} })
    compare(request.url, "http://127.0.0.1:1970/search/?itemtype=artists&q=art&start=30&limit=30")
    request.finish(200, {results: [{artisthash: "artist123", name: "Artist"}], more: true})
    compare(result.groups.artist.items[0].id, "artist123")
    compare(result.groups.artist.items[0].type, "artist")
    compare(result.groups.artist.next, "60")
    api.search("album", "album", function(groups, error) { result = {groups: groups, error: error} })
    compare(request.url, "http://127.0.0.1:1970/search/?itemtype=albums&q=album&start=0&limit=30")
    request.finish(200, {results: [{albumhash: "album123", title: "Album", albumartists: [{name: "Artist"}]}], more: false})
    compare(result.groups.album.items[0].name, "Album")
    compare(result.groups.album.items[0].subtitle, "Artist")
    compare(result.groups.album.next, "")
  }

  function test_artworkUrlsEncodeImageAndExcludeTokens() {
    var api = createTemporaryObject(apiComponent, testCase)
    api.serverUrl = "http://127.0.0.1:1970/"
    api.accessToken = "secret-token"
    var track = api.normalizeTrack({trackhash: "abc", image: "cover.webp?pathhash=abc123"})
    compare(track.imageUrl, "http://127.0.0.1:1970/img/thumbnail/small/cover.webp?pathhash=abc123")
    var artist = api.normalizeArtist({artisthash: "a", name: "Artist", image: "artist.webp"})
    compare(artist.imageUrl, "http://127.0.0.1:1970/img/artist/small/artist.webp")
    verify(artist.imageUrl.indexOf("secret-token") < 0)
    compare(api.normalizeTrack({trackhash: "a", image: "https://evil.invalid/cover.webp"}).imageUrl, "")
  }

  function test_artistAndAlbumDetailsReturnPlayableTracks() {
    var api = createTemporaryObject(apiComponent, testCase)
    api.serverUrl = "http://127.0.0.1:1970"
    api.accessToken = "test-token"
    api.xhrFactory = makeRequest
    var result = null
    api.contextDetails({type: "artist", id: "abc"}, function(items, error) { result = {items: items, error: error} })
    compare(request.method, "GET")
    compare(request.url, "http://127.0.0.1:1970/artist/abc?tracklimit=-1")
    request.finish(200, {tracks: [{trackhash: "one", title: "Song", filepath: "/music/song"}]})
    compare(result.items[0].swingFilepath, "/music/song")
    api.contextDetails({type: "album", id: "def"}, function(items, error) { result = {items: items, error: error} })
    compare(request.method, "POST")
    compare(request.url, "http://127.0.0.1:1970/album")
    compare(JSON.parse(request.body).albumhash, "def")
    request.finish(200, {tracks: [{trackhash: "two", title: "Album Song", filepath: "/music/album"}]})
    compare(result.items[0].name, "Album Song")
  }
}

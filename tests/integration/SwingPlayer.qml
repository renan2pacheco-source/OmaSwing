import QtQuick
import Quickshell
import "plugin" as Plugin

ShellRoot {
  property var requests: []
  Plugin.SwingApi { id: api; serverUrl: "http://127.0.0.1:1970" }
  Plugin.SwingPlayer { id: player; api: api; serverUrl: api.serverUrl }
  Plugin.Service { id: service }
  Timer {
    interval: 50
    running: true
    onTriggered: {
      if (player.play({swingTrackHash: "abc", swingFilepath: "/music/song.mp3"}, []))
        throw new Error("Playback started without a session")
      player.accessToken = "test"
      if (player.play({swingTrackHash: "abc"}, []))
        throw new Error("Playback started without a filepath")
      var ended = {swingTrackHash: "ended", swingFilepath: "/music/ended", name: "Ended"}
      player.currentItem = ended
      player.items = [ended]
      player.index = 0
      player.position = 5
      player.handleLine('{"event":"end-file","reason":"eof"}')
      player.toggle()
      if (player.position !== 0) throw new Error("Play did not restart the finished track")
      player.handleLine('{"request_id":901,"error":"success","data":false}')
      if (!player.playing) throw new Error("Loaded playback state did not update")
      player.handleLine('{"request_id":901,"error":"success","data":true}')
      if (player.playing) throw new Error("Paused playback state did not update")
      player.stop()
      service.swingAuth.accessToken = "test"
      service.swingApi.xhrFactory = function() {
        var request = {
          open: function(method, url) { this.url = url },
          setRequestHeader: function() {},
          send: function() {},
          finish: function(title) {
            this.status = 200
            this.responseText = JSON.stringify({tracks: [{trackhash: title, title: title}]})
            this.readyState = XMLHttpRequest.DONE
            this.onreadystatechange()
          },
          finishData: function(data) {
            this.status = 200
            this.responseText = JSON.stringify(data)
            this.readyState = XMLHttpRequest.DONE
            this.onreadystatechange()
          }
        }
        requests.push(request)
        return request
      }
      service.loadLibrary("tracks", false)
      if (!service.swingFavoritesLoading) throw new Error("Favorites request did not start")
      service.swingAuth.serverUrl = "http://new-server:1970"
      if (service.swingAuth.accessToken) throw new Error("Server change retained old credentials")
      if (service.swingFavoritesLoading) throw new Error("Server change left favorites loading")
      service.swingAuth.accessToken = "new-test"
      service.loadLibrary("tracks", false)
      if (requests.length !== 2) throw new Error("New server could not start favorites request")
      requests[0].finish("old")
      if (!service.swingFavoritesLoading) throw new Error("Old response interrupted the new request")
      requests[1].finish("new")
      if (service.swingFavorites.length !== 1 || service.swingFavorites[0].name !== "new")
        throw new Error("Favorites did not use the new server")
      var track = {type: "track", swingTrackHash: "1234567890abcdef", swingFavorite: false}
      service.toggleSaved(track)
      if (!service.isSavedBusy(track) || requests.length !== 3)
        throw new Error("Favorite mutation did not start")
      service.toggleSaved(track)
      if (requests.length !== 3) throw new Error("Duplicate favorite mutation started")
      requests[2].finish("unused")
      if (service.isSavedBusy(track) || !service.isSaved(track))
        throw new Error("Favorite mutation did not update state")
      service.loadLibrary("tracks", false, true)
      service.toggleSaved(track)
      requests[4].finish("unused")
      requests[3].finish("stale")
      if (service.isSaved(track) || service.swingFavorites.some(function(row) { return row.name === "stale" }))
        throw new Error("Old favorites response overwrote a mutation")
      service.activate("search")
      if (requests.length !== 6) throw new Error("Restored Swing session did not load sidebar playlists")
      requests[5].finishData({data: [{id: 7, name: "Swing Playlist"}]})
      if (service.swingPlaylists.length !== 1 || service.sidebarItems[0].name !== "Swing Playlist")
        throw new Error("Swing playlists missing from sidebar")
      service.setLibraryFilter("album")
      if (service.sidebarPlaylists().length !== 0) throw new Error("Swing sidebar filter ignored")
      service.setLibraryFilter("all")
      if (service.sidebarPlaylists().length !== 1) throw new Error("Swing sidebar filter did not reset")
      service.openPlaylist(service.swingPlaylists[0])
      requests[6].finishData({tracks: [{trackhash: "track", title: "Song", filepath: "/music/song"}]})
      if (service.swingPlaylistItems.length !== 1 || service.swingPlaylistItems[0].name !== "Song")
        throw new Error("Swing playlist tracks missing")
      var created = null
      service.createPlaylist("New playlist", function(item) { created = item })
      if (requests.length !== 8 || !service.playlistActionBusy)
        throw new Error("Swing playlist creation did not start")
      requests[7].finishData({playlist: {id: 8, name: "New playlist"}})
      if (!created || created.id !== "8" || service.swingPlaylists[0].id !== "8")
        throw new Error("Swing playlist creation failed")
      service.addItemToPlaylist(track, service.swingPlaylists[1])
      if (requests.length !== 9 || !service.playlistActionBusy)
        throw new Error("Swing playlist add did not start")
      requests[8].finishData({msg: "Done"})
      if (service.playlistActionBusy || requests.length !== 10)
        throw new Error("Swing playlist add did not refresh")
      requests[9].finishData({tracks: [{trackhash: "track", title: "Song", filepath: "/music/song"}]})
      service.openView("home", false)
      if (requests.length !== 11) throw new Error("Swing home request did not start")
      requests[10].finishData([{recently_played: {items: [
        {type: "track", item: {trackhash: "recent", title: "Recent", filepath: "/music/recent"}}
      ]}}])
      if (service.homeItems("recent").length !== 1 || service.homeItems("recent")[0].name !== "Recent")
        throw new Error("Swing home did not show recent music")
      service.openDetail({kind: "context", type: "artist", id: "artist", name: "Artist"})
      if (requests.length !== 12 || !service.swingDetailLoading)
        throw new Error("Swing artist details did not start")
      requests[11].finishData({tracks: [{trackhash: "song", title: "Artist song", filepath: "/music/song"}]})
      if (service.swingDetailItems.length !== 1 || service.swingDetailItems[0].name !== "Artist song")
        throw new Error("Swing artist tracks missing")
      service.playItem({type: "track", id: "abc", swingTrackHash: "abc"}, [], "")
      if (service.lastError.indexOf("Swing") < 0)
        throw new Error("Swing playback did not reject the invalid track safely")
      service.lastError = ""
      service.loadPlaybackState(null, true)
      service.swingHomeLoaded = false
      service.activate("home")
      if (requests.length !== 13) throw new Error("Opening Swing home did not load history")
      requests[12].finishData([])
      if (!service.swingHomeLoaded) throw new Error("Swing home history was not loaded")
      service.openPlaylist({id: 99, type: "playlist", name: "Large playlist"})
      var batch = []
      for (var i = 0; i < 50; i++) batch.push({trackhash: String(i), filepath: "/track" + i})
      requests[13].finishData({tracks: batch})
      if (requests.length !== 15) throw new Error("Playlist pagination did not continue automatically")
      requests[14].finishData({tracks: [{trackhash: "last", filepath: "/last"}]})
      if (service.swingPlaylistItems.length !== 51 || service.swingPlaylistItemsMore)
        throw new Error("Large playlist did not load completely")
      var removed = service.swingPlaylistItems[50]
      if (removed.playlistPosition !== 50) throw new Error("Playlist position was lost")
      service.removePlaylistItem(removed, removed.playlistPosition, service.swingSelectedPlaylist)
      if (requests.length !== 16 || !service.playlistActionBusy)
        throw new Error("Swing playlist removal did not start")
      requests[15].finishData({msg: "Done"})
      if (requests.length !== 17 || service.playlistActionBusy)
        throw new Error("Swing playlist did not reload after removal")
      requests[16].finishData({tracks: []})
      checkSpotify.start()
    }
  }
  Timer {
    id: checkSpotify
    interval: 300
    onTriggered: {
      if (service.lastError) throw new Error("Swing playback requested Spotify state")
      console.log("SWING_PLAYER_PASS")
      Qt.quit()
    }
  }
}

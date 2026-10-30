import QtQuick
import Quickshell
import "plugin" as Plugin

ShellRoot {
  Plugin.Service { id: service }
  Plugin.Panel { id: panel; service: service; width: 1280; height: 800 }
  Plugin.MediaRow {
    id: swingRow
    itemData: ({type: "track", swingTrackHash: "hash", uri: ""})
    service: service
    showSave: true
  }
  Plugin.SearchPage { id: searchPage; panel: panel; width: 900; height: 600 }
  function findButton(item, label) {
    if (!item) return null
    if (item.text === label && typeof item.clicked === "function") return item
    var children = item.children || []
    for (var i = 0; i < children.length; i++) {
      var result = findButton(children[i], label)
      if (result) return result
    }
    return null
  }

  Timer {
    interval: 100
    running: true
    onTriggered: {
      service.playlists = [{id: "spotify-old", type: "playlist", name: "Spotify cache", uri: "spotify:playlist:old"}]
      service.rebuildSidebarItems()
      service.swingAuth.accessToken = "test-token"
      if (!swingRow.saveActionVisible) throw new Error("Swing favorite action is hidden")
      if (service.sidebarItems.length) throw new Error("Spotify cache leaked into Swing sidebar")
      panel.currentTab = "search"
      if (!panel.searchFieldAvailable) throw new Error("Swing search field is disabled")
      if (panel.searchFieldPlaceholder !== "Search Swing Music") throw new Error("Search field names the wrong provider")
      if (panel.pageTitle() !== "Search Swing Music") throw new Error("Search title names the wrong provider")
      panel.searchText = "artist search"
      var artistsButton = findButton(searchPage, "Artists")
      if (!artistsButton) throw new Error("Artist search button is missing")
      artistsButton.clicked()
      if (service.searchActiveType !== "artist") throw new Error("Artist tab did not start a search")
      panel.searchText = ""
      panel.chooseTab("home")
      if (panel.currentTab !== "home") throw new Error("Swing home returns to login")
      panel.chooseTab("queue")
      if (panel.currentTab !== "queue") throw new Error("Swing queue returns to login")
      panel.chooseTab("library")
      if (panel.currentTab !== "library") throw new Error("Swing library returns to login")
      panel.chooseTab("playlists")
      if (panel.currentTab !== "playlists") throw new Error("Swing playlist returns to login")
      panel.openItem({kind: "context", type: "artist", id: "abc", name: "Artist"})
      if (panel.currentTab !== "detail" || !service.swingDetailItem || service.swingDetailItem.name !== "Artist")
        throw new Error("Swing artist details did not open")
      if (panel.pageTitle() !== "Artist") throw new Error("Swing detail title is incorrect")
      var detailView = panel.pageComponent().createObject(null)
      if (!detailView || detailView.objectName !== "swing-detail") throw new Error("Swing detail view not loaded")
      detailView.destroy()
      console.log("SWING_SEARCH_PASS")
      Qt.quit()
    }
  }
}

import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Ui

Item {
  id: page
  objectName: "swing-detail"
  property var panel: null

  Column {
    anchors.fill: parent
    spacing: Style.space(8)

    Row {
      id: heading
      width: parent.width
      spacing: Style.space(8)

      Text {
        width: Math.max(40, parent.width - play.width - parent.spacing)
        text: page.panel.service && page.panel.service.swingDetailItem
          ? page.panel.service.swingDetailItem.name : "Loading…"
        color: page.panel.foreground
        font.family: page.panel.fontFamily
        font.pixelSize: Style.font.subtitle
        font.bold: true
        elide: Text.ElideRight
      }
      Button {
        id: play
        text: "Play"
        iconText: "󰐊"
        foreground: page.panel.foreground
        enabled: page.panel.service && page.panel.service.swingDetailItems.length > 0
        onClicked: {
          var items = page.panel.service.swingDetailItems
          page.panel.activateMedia(items[0], items, "")
        }
      }
    }

    MediaCollection {
      width: parent.width
      height: Math.max(40, parent.height - heading.height - parent.spacing)
      service: page.panel.service
      sourceItems: page.panel.service ? page.panel.service.swingDetailItems : []
      showFilter: false
      showQueue: true
      showSave: true
      showPlaylist: true
      browseContexts: false
      loading: page.panel.service && page.panel.service.swingDetailLoading
      emptyMessage: loading ? "Loading songs…" : "No songs available."
      onActivated: function(item, items, uri) { page.panel.activateMedia(item, items, uri) }
      onOpened: function(item) { page.panel.openItem(item) }
      onQueued: function(item) { if (page.panel.service) page.panel.service.addToQueue(item) }
      onPlaylistRequested: function(item) { page.panel.openPlaylistPicker(item) }
      onSaveToggled: function(item) { if (page.panel.service) page.panel.service.toggleSaved(item) }
    }
  }
}

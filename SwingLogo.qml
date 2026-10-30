import QtQuick
import QtQuick.Effects

Image {
  id: logo
  property color color: "white"
  source: "swing-logo.svg"
  fillMode: Image.PreserveAspectFit
  sourceSize.width: 56
  sourceSize.height: 56
  layer.enabled: true
  layer.effect: MultiEffect {
    colorization: 1.0
    colorizationColor: logo.color
  }
}

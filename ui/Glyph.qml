import QtQuick
import QtQuick.Shapes
import "Icons.js" as Icons

Item {
  id: root
  property string name
  property color ink
  // A mark drawn small needs a heavier line to stay visible beside the bar's
  // own icons; the default keeps every other glyph as it was.
  property real weight: 1.6
  Shape {
    width: 24
    height: 24
    transformOrigin: Item.TopLeft
    scale: root.width / 24
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
      strokeColor: root.ink
      fillColor: ["previous","next","play","pause"].includes(root.name) ? root.ink : "transparent"
      strokeWidth: root.name === "settings" ? 4 : root.weight
      capStyle: ShapePath.RoundCap
      joinStyle: ShapePath.RoundJoin
      PathSvg { path: Icons.path(root.name) }
    }
  }
}

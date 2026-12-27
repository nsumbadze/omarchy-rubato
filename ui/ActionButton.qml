import QtQuick
import QtQuick.Controls as Controls
import qs.Commons

Rectangle {
  id: root
  required property Tokens theme
  property string icon
  property string text
  property string hint: text
  property string trailing
  property bool tip: true
  property bool handleDoubleClick: false
  property bool selected: false
  property bool marker: false
  property bool primary: false
  property color outline: "transparent"
  property bool hoverAccent: false
  property bool focusable: true
  property color ink: theme.fg
  property color fill: selected ? theme.soft : "transparent"
  property int size: Style.space(18)
  property int textSize: Style.space(12)
  property int pad: Style.space(5)
  readonly property bool hot: hit.containsMouse || activeFocus
  readonly property color foreground: hot && hoverAccent ? theme.accent : ink
  signal clicked()
  signal pressed()
  implicitWidth: Math.ceil((icon ? size : 0) + (text ? caption.implicitWidth : 0) + (icon && text ? content.spacing : 0)
    + (trailing ? tail.width + content.spacing : 0)) + pad * 2
  implicitHeight: Style.space(30)
  radius: theme.corner(7)
  color: !hot ? fill : fill.a === 0 ? theme.hover : primary ? Qt.lighter(fill, 1.1) : Qt.tint(fill, "#33888888")
  border.color: activeFocus ? theme.accent : outline
  border.width: activeFocus ? 2 : outline.a > 0 ? 1 : 0
  opacity: enabled ? 1 : 0.4
  scale: hit.pressed ? 0.96 : 1
  Behavior on color { ColorAnimation { duration: root.theme.feedback } }
  Behavior on scale { NumberAnimation { duration: root.theme.feedback } }
  activeFocusOnTab: focusable && enabled
  Accessible.role: Accessible.Button
  Accessible.name: hint || text
  Accessible.selected: selected
  Accessible.onPressAction: activate()
  function activate() { if (enabled) { pressed(); clicked() } }
  Keys.onSpacePressed: event => { if (!event.isAutoRepeat && !event.modifiers) activate() }
  Keys.onReturnPressed: event => { if (!event.isAutoRepeat && !event.modifiers) activate() }
  Keys.onEnterPressed: event => { if (!event.isAutoRepeat && !event.modifiers) activate() }
  Controls.ToolTip.visible: tip && hint !== "" && hint !== text && hit.containsMouse
  Controls.ToolTip.delay: 550
  Controls.ToolTip.text: hint.replace(/&/g,"&amp;").replace(/</g,"&lt;")
  Row {
    id: content
    anchors.centerIn: parent
    spacing: Style.space(6)
    Glyph {
      visible: !!root.icon
      anchors.verticalCenter: parent.verticalCenter
      width: root.size
      height: width
      ink: root.foreground
      name: root.icon
    }
    Label {
      id: caption
      visible: !!root.text
      anchors.verticalCenter: parent.verticalCenter
      width: Math.max(0, Math.min(implicitWidth, root.width - 2*root.pad - (root.icon ? root.size + content.spacing : 0)
        - (root.trailing ? tail.width + content.spacing : 0)))
      font.family: root.theme.family
      font.pixelSize: root.textSize
      color: root.foreground
      text: root.text
    }
    Glyph {
      id: tail
      visible: !!root.trailing
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(12)
      height: width
      ink: root.foreground
      name: root.trailing
    }
  }
  Rectangle {
    visible: root.marker && root.selected
    width: Style.space(4)
    height: width
    radius: root.theme.round ? width/2 : 0
    color: root.ink
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: parent.bottom
  }
  MouseArea {
    id: hit
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onPressed: root.pressed()
    onClicked: root.clicked()
    // Consume the second bar click before it reaches the background gesture.
    onDoubleClicked: mouse => {
      mouse.accepted = root.handleDoubleClick
      if (mouse.accepted) root.activate()
    }
  }
}

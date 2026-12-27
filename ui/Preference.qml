pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import qs.Commons

Item {
  id: row
  required property Tokens theme
  required property string title
  required property var value
  property var choices: []
  property var format: v => String(v)
  signal edited(var next)
  readonly property bool toggle: typeof value === "boolean"
  implicitHeight: Style.space(38)
  opacity: enabled ? 1 : 0.4
  width: parent?.width ?? 0
  // Fit the widest choice so neither the control nor its menu is cut short.
  readonly property real widest: Math.ceil(Math.max(0, ...choices.map(v => metrics.advanceWidth(format(v)))))
  FontMetrics { id: metrics; font: display.font }
  Label {
    anchors.left: parent.left
    anchors.right: row.toggle ? pill.left : selector.left
    anchors.rightMargin: Style.space(6)
    height: parent.height
    text: row.title
    color: row.theme.fg
    font.family: row.theme.family
    font.pixelSize: Style.space(13)
  }
  Rectangle {
    id: pill
    visible: row.toggle
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    width: Style.space(32)
    height: Style.space(18)
    radius: row.theme.round ? height/2 : 0
    color: row.value ? row.theme.accent : row.theme.line
    border.width: click.activeFocus || hit.containsMouse ? 1 : 0
    border.color: row.theme.fg
    Behavior on color { ColorAnimation { duration: row.theme.feedback } }
    Rectangle {
      width: Style.space(12)
      height: width
      radius: row.theme.round ? width/2 : 0
      x: Style.space(row.value ? 17 : 3)
      anchors.verticalCenter: parent.verticalCenter
      color: row.value ? row.theme.bg : row.theme.fg
      Behavior on x { NumberAnimation { duration: row.theme.feedback } }
    }
  }
  Item {
    id: click
    visible: row.toggle
    anchors.fill: parent
    activeFocusOnTab: visible
    Accessible.role: Accessible.CheckBox
    Accessible.name: row.title
    Accessible.checked: !!row.value
    Accessible.onPressAction: row.edited(!row.value)
    Keys.onSpacePressed: row.edited(!row.value)
    Keys.onReturnPressed: row.edited(!row.value)
    MouseArea {
      id: hit
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: row.edited(!row.value)
    }
  }
  Controls.ComboBox {
    id: selector
    readonly property int optionHeight: Style.space(28)
    readonly property int visibleRows: Math.min(count, 7)
    readonly property bool scrollable: count > visibleRows
    visible: !row.toggle
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    width: Math.min(row.width*0.6,Math.max(Style.space(55),row.widest+Style.space(scrollable ? 44 : 33)))
    height: Style.space(28)
    Accessible.name: row.title
    model: row.choices
    leftPadding: Style.space(mirrored ? 21 : 9)
    rightPadding: Style.space(mirrored ? 9 : 21)
    currentIndex: row.choices.indexOf(row.value)
    onActivated: index => row.edited(row.choices[index])
    contentItem: Label {
      id: display
      color: row.theme.fg
      font.family: row.theme.family
      text: row.toggle ? "" : row.format(row.value)
    }
    indicator: Glyph {
      name: "down"
      width: Style.space(10)
      height: width
      x: selector.mirrored ? Style.space(7) : selector.width-width-Style.space(7)
      anchors.verticalCenter: parent.verticalCenter
      ink: row.theme.dim
    }
    background: Rectangle {
      radius: row.theme.corner(7)
      color: selector.hovered ? row.theme.hover : row.theme.soft
      border.color: selector.activeFocus ? row.theme.accent : row.theme.line
    }
    popup: Controls.Popup {
      width: selector.width
      implicitHeight: selector.visibleRows * selector.optionHeight + 2*padding
      padding: Style.space(4)
      margins: 6
      y: selector.height + Style.space(3)
      onOpened: {
        // Center on a whole row, leaving the first and last choices reachable.
        const first = Math.max(0, Math.min(selector.currentIndex - Math.floor(selector.visibleRows/2),
          selector.count - selector.visibleRows))
        list.positionViewAtIndex(first, ListView.Beginning)
      }
      background: Rectangle { color: row.theme.bg; radius: row.theme.corner(7); border.color: row.theme.frameColor }
      contentItem: ListView {
        id: list
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        snapMode: ListView.SnapToItem
        Controls.ScrollBar.vertical: Controls.ScrollBar {
          policy: selector.scrollable ? Controls.ScrollBar.AlwaysOn : Controls.ScrollBar.AlwaysOff
          padding: 0
          contentItem: Rectangle {
            implicitWidth: Style.space(3)
            radius: width/2
            color: row.theme.dim
          }
          background: null
        }
        model: selector.delegateModel
        currentIndex: selector.highlightedIndex
      }
    }
    delegate: Controls.ItemDelegate {
      id: option
      required property int index
      required property var modelData
      readonly property bool selected: selector.currentIndex === index
      width: list.width - (selector.scrollable ? Style.space(6) : 0)
      height: selector.optionHeight
      leftPadding: Style.space(7)
      rightPadding: Style.space(selector.scrollable ? 16 : 7)
      Label {
        visible: selector.scrollable && option.selected
        anchors.right: parent.right
        anchors.rightMargin: Style.space(5)
        anchors.verticalCenter: parent.verticalCenter
        color: row.theme.accent
        text: "✓"
      }
      contentItem: Label {
        font.family: row.theme.family
        color: option.selected ? row.theme.accent : row.theme.fg
        text: row.format(option.modelData)
      }
      background: Rectangle {
        radius: row.theme.corner(5)
        color: selector.highlightedIndex === option.index ? row.theme.hover
          : option.selected ? Qt.alpha(row.theme.accent, 0.1) : "transparent"
      }
    }
  }
}

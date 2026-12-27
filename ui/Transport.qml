pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Services.Mpris
import qs.Commons

Item {
  id: row
  implicitWidth: buttons.implicitWidth
  required property Tokens theme
  required property var strings
  readonly property var service: theme.service
  readonly property var session: service?.current
  readonly property var player: session?.player
  property bool bar: false
  property var hostBar: null
  // Omarchy routes left clicks and sets the pointer from its target list.
  // Hidden controls are skipped by the bar's hit test.
  property var registeredBar: null
  function syncBar(host) {
    if (registeredBar === host) return
    for (const button of [previousButton, centerButton, nextButton]) {
      registeredBar?.unregisterClickTarget?.(button)
      host?.registerClickTarget?.(button)
    }
    registeredBar = host
  }
  onHostBarChanged: syncBar(hostBar)
  Component.onCompleted: syncBar(hostBar)
  Component.onDestruction: syncBar(null)
  property bool compact: false
  readonly property alias playItem: centerButton
  property int spacing: Style.space(bar ? 3 : theme.nativeStyle ? 7 : 15)
  component Action: ActionButton {
    id: control
    required property string action
    readonly property bool main: action === "playPause"
    property var target
    readonly property bool pressable: enabled
    function triggerPress(button) {
      if (button === Qt.LeftButton) activate()
    }
    handleDoubleClick: row.bar
    theme: row.theme
    enabled: !!row.service?.allowed(action)
    focusable: !row.bar
    // The bar is too short for a tooltip: it would cover the button.
    tip: !row.bar
    visible: !row.bar || main || (!row.compact && enabled && action !== "shuffle" && action !== "repeat")
    width: row.bar ? Style.space(21) : main ? theme.button : Style.space(32)
    height: row.bar ? Math.min(row.height,Style.space(26)) : width
    anchors.verticalCenter: parent.verticalCenter
    radius: theme.corner(primary ? 15 : 7)
    size: Style.space(row.bar ? 13 : main ? 19 : 18)
    marker: !row.bar
    primary: main && !row.bar
    hoverAccent: !main
    outline: primary && theme.nativeStyle ? theme.accent : "transparent"
    fill: primary ? (theme.fusion ? theme.accent : theme.raised) : selected ? theme.soft : "transparent"
    ink: primary ? (theme.fusion ? theme.bg : theme.accent) : (main && !row.compact) || selected ? theme.accent : action === "repeat" || action === "shuffle" ? theme.dim : theme.fg
    icon: main ? (row.session?.playing ? "pause" : "play") : action
    hint: row.strings.t(icon)
    onPressed: target = row.session
    // The bar may deliver a click without its press. See BarWidget.
    onClicked: {
      const captured = target === undefined ? row.session : target
      target = undefined
      row.service?.dispatch(captured,action)
    }
  }
  Row {
    id: buttons
    spacing: row.spacing
    height: row.height
    Action { action: "shuffle"; selected: !!row.player?.shuffle }
    Action { id: previousButton; action: "previous" }
    Action {
      id: centerButton
      action: "playPause"
    }
    Action { id: nextButton; action: "next" }
    Action {
      action: "repeat"
      selected: !!row.player?.loopState
      hint: row.strings.t(row.player?.loopState === MprisLoopState.Track ? "repeatOne" : selected ? "repeatAll" : "repeat")
      Label {
        visible: row.player?.loopState === MprisLoopState.Track
        anchors.centerIn: parent
        text: "1"
        font.pixelSize: Style.space(8)
        color: row.theme.accent
      }
    }
  }
}

pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import qs.Ui as Ui
import qs.Commons
import "ui" as Rubato
import "media/SessionModel.js" as Model

Ui.BarWidget {
  id: root
  moduleName: "io.github.nsumbadze.rubato"
  readonly property var mediaService: bar?.shell?.serviceFor(moduleName) ?? null
  readonly property var session: mediaService?.current ?? null
  readonly property var window: QsWindow.window
  property var registered: null
  onMediaServiceChanged: {
    registered?.unregister(root)
    registered = mediaService
    registered?.register(root)
  }
  readonly property var prefs: mediaService?.prefs.bar ?? ({})
  readonly property var geometry: prefs.monitorOverrides?.[window?.screen?.name] ?? prefs
  readonly property int budget: Math.min(Style.space(Math.max(32, Math.min(480, Number(geometry.maxWidth) || 260))),
    Math.floor((window?.screen?.width || 1920) / 7))
  readonly property string mode: Model.mode(prefs.compactBar && geometry.mode !== "icon" ? "compact" : geometry.mode, budget / Style.space(100) * 100, vertical)
  readonly property bool disc: mode === "disc"
  // Without a title to click, or with a play button beside it, a plain click
  // opens the panel. The disc carries the equalizer mark rather than a control,
  // so it reads like the icon here. The other button always does the opposite.
  readonly property bool clickOpens: prefs.primaryAction === "panel"
    || (prefs.primaryAction !== "playPause" && (mode === "icon" || mode === "compact" || disc))
  readonly property bool full: mode === "full"
  readonly property string preset: mediaService?.prefs.appearance.preset ?? "fusion"
  Rubato.Tokens { id: tokens; service: root.mediaService; followSystem: true; barInk: root.bar?.barForeground ?? "transparent" }
  // The cover the layout shows: the turning disc, or the small tile.
  readonly property var cover: root.disc ? discCover.item : barCover
  readonly property color accent: tokens.accent
  readonly property bool opened: !!mediaService && mediaService.panelOwner === root
  readonly property var coverItem: cover
  readonly property alias markItem: discMark
  readonly property alias labelItem: label
  // About how many characters the title has room for, for the settings page.
  readonly property int titleChars: Math.floor(label.available / Math.max(1, titleMetrics.averageCharacterWidth))
  FontMetrics { id: titleMetrics; font: label.font }
  readonly property alias playItem: transport.playItem
  readonly property alias panel: popup.item
  property bool popoutSwitchClosing: false

  function close() {
    if (opened) mediaService.panelOwner = null
    if (bar) bar.hideTooltip(root)
  }
  function closeForPopoutSwitch() {
    popoutSwitchClosing = true
    close()
    popoutSwitchClosing = false
  }
  property bool requestingSettings: false
  function openSettings() {
    if (!mediaService || mediaService.locked) return
    requestingSettings = true
    open()
    if (panel?.loadedContent) panel.loadedContent.configuring = true
    requestingSettings = false
  }
  function open() {
    if (mediaService && (session || requestingSettings) && bar && !bar.sessionLocked) {
      popup.active = true
      if (popup.item) mediaService.panelOwner = root
    }
  }
  function togglePanel() { if (opened) close(); else open() }

  onSessionChanged: if (!session && !panel?.loadedContent?.configuring) close()
  onVisibleChanged: if (!visible) close()
  Component.onDestruction: registered?.unregister(root)
  visible: requestingSettings || (opened && !!panel?.loadedContent?.configuring)
    || (!!session && (session.playing || prefs.showPaused !== false))
  readonly property int titlePadding: Style.space(10)
  implicitWidth: !visible ? 0 : mode === "icon" || disc ? barSize
    : prefs.textAlign === "fitContent" ? Math.min(budget, Math.ceil(content.implicitWidth) + 2*titlePadding) : budget
  implicitHeight: visible ? barSize : 0
  Behavior on implicitWidth {
    enabled: tokens.motion && root.visible && !root.vertical && root.implicitWidth < root.budget
    NumberAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic }
  }
  clip: true

  Rectangle {
    anchors.centerIn: parent
    width: root.width
    height: Math.min(root.height,Style.space(35))
    radius: tokens.corner(8)
    // Like other Omarchy widgets, sit directly on the bar until hovered.
    color: hit.containsMouse ? tokens.hover : Qt.alpha(tokens.hover,0)
    Behavior on color { ColorAnimation { duration: tokens.feedback } }
  }

  Timer { id: wheelGuard; interval: root.prefs.wheelAction === "volume" ? 65 : 400 }
  property real accumulated: 0
  Timer { id: wheelDecay; interval: 220; onTriggered: root.accumulated = 0 }
  onPrefsChanged: accumulated = 0
  function wheel(delta) {
    if (!delta || wheelGuard.running || prefs.wheelAction === "none") return
    if (prefs.wheelAction === "volume") mediaService?.adjustVolume(delta > 0 ? 0.05 : -0.05)
    else {
      if (accumulated * delta < 0) accumulated = 0
      accumulated += delta
      wheelDecay.restart()
      if (Math.abs(accumulated) < 80) return
      accumulated = 0
      mediaService?.dispatch(session,delta > 0 ? "previous" : "next")
    }
    wheelGuard.start()
  }
  MouseArea {
    id: hit
    anchors.fill: parent
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
    cursorShape: Qt.PointingHandCursor
    // Omarchy's bar can take the left press and pass on only the click.
    // Without a press of our own, act on the player shown now.
    property var pressedSession
    onPressed: pressedSession = root.session
    onCanceled: pressedSession = undefined
    onClicked: mouse => {
      const captured = pressedSession === undefined ? root.session : pressedSession
      pressedSession = undefined
      if (root.bar?.traySectionDragActive || captured?.id !== root.session?.id) return
      if (mouse.button === Qt.MiddleButton) {
        if (root.prefs.middleAction === "next") root.mediaService?.dispatch(captured,"next")
        else root.mediaService?.adjustVolume(0)
      } else if (mouse.button === (root.clickOpens ? Qt.LeftButton : Qt.RightButton)) root.togglePanel()
      else root.mediaService?.dispatch(captured,"playPause")
    }
    onEntered: if (root.session) root.bar?.showTooltip(root,root.session.label.replace(/</g,"‹").replace(/>/g,"›"))
    onExited: root.bar?.hideTooltip(root)
    onWheel: event => {
      const dy = event.angleDelta.y || event.pixelDelta.y
      event.accepted = !event.modifiers && !!dy && root.prefs.wheelAction !== "none"
      if (event.accepted) root.wheel(dy)
    }
  }
  Translations { id: catalog; directory: Qt.resolvedUrl("i18n") }
  Row {
    id: content
    anchors.verticalCenter: parent.verticalCenter
    x: {
      const spare = root.width - width
      if (label.visible && spare > 2*root.titlePadding) {
        if (root.prefs.textAlign === "left") return root.titlePadding
        if (root.prefs.textAlign === "right") return spare - root.titlePadding
      }
      return Math.round(spare/2)
    }
    spacing: Style.space(7)
    Rubato.Cover {
      id: barCover
      artwork: visible ? root.mediaService?.artwork ?? null : null
      accent: tokens.accent
      motion: tokens.motion
      anchors.verticalCenter: parent.verticalCenter
      visible: !root.disc && root.mode !== "icon" && root.mode !== "title" && root.budget >= Style.space(115)
      width: Math.min(root.barSize,Style.space(19))
      height: width
      radius: tokens.corner(3)
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.togglePanel()
      }
    }
    Rubato.Glyph {
      anchors.verticalCenter: parent.verticalCenter
      visible: root.mode === "icon"
      name: "wave"
      ink: root.session?.playing ? tokens.accent : tokens.dim
      width: Style.space(16)
      height: width
    }
    // The disc exists only in its own layout: the animation is never created
    // for the wide sizes, so nothing turns behind a hidden cover.
    Item {
      anchors.verticalCenter: parent.verticalCenter
      visible: root.disc
      width: Math.min(root.barSize,Style.space(21))
      height: width
      Loader {
        id: discCover
        anchors.fill: parent
        active: root.disc
        sourceComponent: Rubato.Cover {
          circle: true
          artwork: root.mediaService?.artwork ?? null
          accent: tokens.accent
          motion: tokens.motion
          // A full turn every 12 seconds: reads as playing without distracting.
          // Paused mid-turn, a record waits there instead of snapping upright.
          // Without a cover the tile draws its own mark and only that turns.
          // The turn goes to the artwork, not to the tile, so the circle's
          // antialiased rim is drawn once instead of being resampled per frame.
          RotationAnimation on angle {
            running: true
            paused: !(root.visible && tokens.motion && (root.session?.playing ?? false))
            from: 0
            to: 360
            duration: 12000
            loops: Animation.Infinite
            easing.type: Easing.Linear
            direction: RotationAnimation.Clockwise
          }
        }
      }
      // The mark rides the record: it follows the cover's own angle instead of
      // running a second animation that could drift out of step. It is drawn
      // smaller and translucent so the artwork still reads through it, with a
      // soft shadow for a pale cover. With no cover the placeholder tile
      // already draws its own wave, so this one would double it.
      Rubato.Glyph {
        id: discMark
        anchors.centerIn: parent
        visible: discCover.item?.ready ?? false
        width: parent.width * 0.53
        height: width
        rotation: discCover.item?.angle ?? 0
        opacity: 0.8
        name: "wave"
        weight: 3
        ink: "white"
        layer.enabled: true
        layer.effect: MultiEffect {
          shadowEnabled: true
          shadowColor: Qt.alpha("black",0.85)
          shadowBlur: 0.6
          shadowVerticalOffset: 0
        }
      }
    }
    Rubato.Label {
      id: label
      visible: root.mode !== "icon" && !root.disc
      anchors.verticalCenter: parent.verticalCenter
      // Reserve the title column so a new track cannot move the controls.
      // Fit content may resize again once the pointer leaves the buttons.
      readonly property real available: Math.max(0, root.budget - 2*root.titlePadding
        - (barCover.visible ? barCover.width+parent.spacing : 0)
        - (transport.visible ? transport.width+parent.spacing : 0)
        - (pin.visible ? pin.width+parent.spacing : 0))
      width: transport.visible && root.prefs.textAlign !== "fitContent" ? available
        : Math.min(available, controlsHover.titleWidth >= 0 ? controlsHover.titleWidth : implicitWidth)
      color: tokens.fg
      opacity: (root.prefs.textOpacity ?? 100) / 100
      font.family: tokens.family
      font.pixelSize: Style.space(12)
      font.bold: root.prefs.boldTitle !== false
      horizontalAlignment: root.prefs.textAlign === "left" ? Text.AlignLeft
        : root.prefs.textAlign === "right" ? Text.AlignRight : Text.AlignHCenter
      text: root.mode === "icon" ? "" : Model.barTitle(root.session, root.prefs)
      Accessible.name: root.session?.label ?? ""
    }
    Rubato.Glyph {
      id: pin
      anchors.verticalCenter: parent.verticalCenter
      visible: !!root.mediaService?.selection.pinned && root.mode !== "icon" && !root.disc
      name: "pin"
      ink: tokens.accent
      width: Style.space(13)
      height: width
    }
    Rubato.Transport {
      id: transport
      theme: tokens
      strings: catalog
      visible: root.full || root.mode === "compact"
      bar: true
      hostBar: root.bar
      HoverHandler {
        id: controlsHover
        property real titleWidth: -1
        onHoveredChanged: titleWidth = hovered ? label.width : -1
      }
      compact: !root.full
      height: root.barSize
    }
  }
  Loader {
    id: popup
    active: false
    source: "ui/Popup.qml"
    onLoaded: item.widget = root
  }
}

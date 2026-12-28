pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons

Column {
  id: root
  required property var service
  required property var strings
  required property Tokens theme
  // Opened on a page from the player. Back returns there, not to the menu.
  property bool direct: false
  readonly property var prefs: service.prefs
  readonly property string app: service.current?.app || ""
  readonly property string appName: service.current?.source || app
  readonly property string screenName: service.panelOwner?.window?.screen?.name ?? ""
  readonly property var overrides: prefs.bar.monitorOverrides
  readonly property var screenLayout: overrides[screenName]
  property string page: ""
  property string confirmation: ""
  property string deleteTarget: ""
  property bool failed: false
  signal done()
  spacing: Style.space(10)

  function t(key) { return strings.t(key) }
  function back() {
    if (confirmation) confirmation = ""
    else if (page === "history") page = "privacy"
    else if (page && !direct) page = ""
    else done()
  }
  function write(group, key, value) {
    failed = !service.update(group, key, value)
  }
  function overrideLayout(key, value) {
    const copy = Object.assign({}, service.entry.bar?.monitorOverrides)
    if (key === "screen" && screenLayout) delete copy[screenName]
    else {
      const base = screenLayout || prefs.bar
      const next = Object.assign({},copy[screenName],{mode: base.mode, maxWidth: base.maxWidth})
      if (key !== "screen") next[key] = value
      copy[screenName] = next
    }
    write("bar", "monitorOverrides", copy)
  }
  function confirm() {
    switch (confirmation) {
      case "networkWarning": failed = !service.setArtwork("https"); break
      case "spotifyWarning": failed = !service.setArtwork("spotify"); break
      case "browserWarning": write("interruption", "browserTrigger", "sustained"); break
      case "historyWarning": failed = !service.setHistory("record"); break
      case "localWarning": write("privacy", "historyScope", "local"); break
      case "clearCovers": service.artwork.clearCache(); break
      case "clear": service.history.clear(""); break
      case "deleteApp": if (deleteTarget) service.history.clear(deleteTarget); break
    }
    confirmation = ""
  }
  function change(key, value, group = page) {
    if (group === "bar" && key === "mode" && prefs.bar.compactBar) write("bar", "compactBar", false)
    if (group === "bar" && (key === "screen" || (screenLayout && ["maxWidth", "mode"].includes(key)))) {
      overrideLayout(key, value)
    } else if (key === "historyPolicy") {
      if (value === "record") confirmation = "historyWarning"
      else failed = !service.setHistory(value)
    } else if (key === "historyScope" && value === "local") confirmation = "localWarning"
    else if (key === "artworkPolicy") {
      if (value === "https") confirmation = "networkWarning"
      else if (value === "spotify") confirmation = "spotifyWarning"
      else failed = !service.setArtwork(value)
    }
    else if (key === "browserTrigger" && value === "sustained") confirmation = "browserWarning"
    else if (key === "applications") {
      const copy = Object.assign({},service.entry.priority?.applications)
      copy[app] = value
      write(group, key, copy)
    } else if (key === "excludedApplications") {
      const list = prefs[group].excludedApplications
      write(group, key, value ? list.concat([app]) : list.filter(v => v !== app))
    } else write(group, key, value)
  }
  // Keep these lists independent of preference values. Rebuilding a row
  // while it is being edited would drop keyboard focus.
  function sections() {
    const exclude = group => app ? [{title: appName, rows: [[group, "excludedApplications"]]}] : []
    switch (page) {
      case "appearance": return [{title: "", rows: [["appearance","artworkAccent"], ["appearance","motion"]]}]
      case "bar": return [
        {title: t("layout"), rows: [["bar","mode",["adaptive","icon","disc","title","compact","artwork","full"]],
          ["bar","maxWidth",widths]].concat(screenName ? [["bar","screen"]] : [], [["bar","showPaused"]])},
        {title: t("barText"), note: t("barTextHint"), rows: [
          ["bar","trackFormat",["trackTitle","artistTitle","artistOnly"]],
          ["bar","textAlign",["center","left","right","fitContent"]],
          ["bar","maxChars"],
          ["bar","textOpacity",[100,85,70,55,40]], ["bar","boldTitle"]]},
        {title: t("mouse"), note: t("mouseHint"), rows: [["bar","primaryAction",["auto","playPause","panel"]], ["bar","middleAction",["mute","next"]],
          ["bar","wheelAction",["track","volume","none"]]]}]
      case "playback": return [
        {title: t("selection"), rows: [["playback","follow"], ["playback","selectionProtectionSeconds",[0,10,30,60,120]]]},
        {title: t("panelControls"), rows: [["playback","remaining"], ["playback","swipe"],
          ["playback","seekStepSeconds",[5,10,15,30]], ["audio","showMixer"]]}]
      case "priority": return app ? [{title: appName, rows: [["priority","applications",[3,2,1,0,-1,-2,-3]],
        ["priority","excludedApplications"]]}] : []
      case "interruption": return [{title: "", rows: [["interruption","mode",["disabled","pause","resume"]],
        ["interruption","browserTrigger",["explicit","sustained"]],
        ["interruption","resumeDelayMs",[1000,1500,2000,3000,5000]]]}].concat(exclude("interruption"))
      case "privacy": return [{title: "", rows: [["privacy","historyPolicy",["ask","record","never"]],
        ["privacy","historyScope",["session","local"]], ["privacy","retentionDays",[1,7,14,30,60,90]],
        ["privacy","excludeBrowsers"]]}].concat(exclude("privacy"))
      default: return []
    }
  }
  // The bar never takes more than a seventh of the display. Offer only
  // widths that make a difference there.
  readonly property var widths: {
    const limit = (service.panelOwner?.window?.screen?.width || 1920) / 7
    const all = [120,160,200,260,320,400,480]
    const last = all.findIndex(v => Style.space(v) >= limit)
    return last < 0 ? all : all.slice(0,last+1)
  }
  // A limit longer than the title's room would never cut anything. Leave one
  // character for the ellipsis. Bound per row, so a new width does not rebuild
  // the page.
  readonly property var charLimits: {
    const room = service.panelOwner?.titleChars ?? 101
    return [0,10,15,20,25,30,35,40,50,60,80,100].filter(v => v < room)
  }
  function title(group, key) {
    if (key === "screen") return t("screen").replace("%1", () => screenName)
    if (key === "mode") return t(group === "bar" ? "barMode" : "interruptionMode")
    return t(key)
  }
  function read(key, group = page) {
    if (key === "artworkPolicy") return service.artwork.policy
    if (key === "screen") return !!screenLayout
    if (key === "applications") return Number(prefs.priority.applications[app]) || 0
    if (key === "excludedApplications") return !!prefs[group]?.excludedApplications?.includes(app)
    if (group === "bar" && ["mode","maxWidth"].includes(key)) {
      const layout = screenLayout || prefs.bar
      if (key === "maxWidth") return Math.min(layout.maxWidth, widths[widths.length-1])
      // Earlier versions had a separate compact switch that overrode the size.
      return prefs.bar.compactBar && layout.mode !== "icon" ? "compact" : layout.mode
    }
    // A saved limit that no longer fits has no effect, so show it as none.
    if (key === "maxChars" && prefs.bar.maxChars >= (service.panelOwner?.titleChars ?? 101)) return 0
    return prefs[group]?.[key]
  }
  // A setting that has no effect yet stays visible, but cannot be changed.
  function applies(key) {
    if (key === "artworkAccent") return prefs.appearance.colorMode === "theme"
    if (["maxWidth","trackFormat","textAlign","maxChars","textOpacity","boldTitle"].includes(key))
      return !["icon","disc"].includes(read("mode","bar"))
    if (key === "browserTrigger") return prefs.interruption.mode !== "disabled"
    if (key === "resumeDelayMs") return prefs.interruption.mode === "resume"
    return true
  }
  function display(key, v) {
    if (key === "mode" && page === "bar") return t("size_" + v)
    if (typeof v !== "number") return t(String(v))
    const number = Commons.I18n.formatNumber(key === "resumeDelayMs" ? v/1000 : v)
    switch (key) {
      case "applications": return v ? (v > 0 ? "+" : "") + number : t("normal")
      case "selectionProtectionSeconds": return v ? t("seconds").replace("%1", number) : t("off")
      case "seekStepSeconds":
      case "resumeDelayMs": return t("seconds").replace("%1", number)
      case "retentionDays": return strings.tn("days", v).replace("%1", number)
      case "maxWidth": return number + " px"
      case "maxChars": return v ? number : t("noLimit")
      case "textOpacity": return number + "%"
      default: return number
    }
  }
  function summary(name) {
    switch (name) {
      case "appearance": return t(prefs.appearance.preset)
      case "bar": return t("size_" + read("mode","bar"))
      case "playback": return t(prefs.playback.follow ? "auto" : "manual")
      case "interruption": return t(prefs.interruption.mode)
      case "privacy": return t(prefs.privacy.historyEnabled ? "recording" : "off")
      default: return ""
    }
  }

  component Note: Label {
    width: parent.width
    maximumLineCount: 20
    wrapMode: Text.Wrap
    color: root.theme.dim
    font.family: root.theme.family
    lineHeightMode: Text.FixedHeight
    lineHeight: Style.space(18)
  }
  component Heading: Label {
    width: parent.width
    color: root.theme.dim
    font.family: root.theme.family
    font.pixelSize: Style.space(11)
    font.weight: Font.DemiBold
  }
  component Card: Rectangle {
    default property alias content: rows.data
    property int pad: Style.space(4)
    width: parent.width
    height: rows.implicitHeight + 2*pad
    radius: root.theme.cardRadius
    color: root.theme.cardFill
    border.width: 1
    border.color: root.theme.line
    Column {
      id: rows
      x: Style.space(12)
      y: parent.pad
      width: parent.width - 2*x
    }
  }
  // A full-width menu row. The highlight reaches past the card's padding.
  component NavRow: ActionButton {
    id: nav
    property string glyph
    property string caption
    property string summary
    property bool forward: true
    property bool danger: false
    x: -Style.space(8)
    width: parent.width + Style.space(16)
    height: Style.space(40)
    radius: theme.corner(9)
    theme: root.theme
    hint: summary ? caption + ", " + summary : caption
    tip: false
    RowLayout {
      anchors.fill: parent
      anchors.leftMargin: Style.space(8)
      anchors.rightMargin: Style.space(8)
      spacing: Style.space(11)
      Glyph {
        visible: !!nav.glyph
        name: nav.glyph
        ink: nav.hot ? nav.theme.accent : nav.theme.dim
        Layout.preferredWidth: Style.space(17)
        Layout.preferredHeight: Style.space(17)
      }
      Label {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        font.family: nav.theme.family
        font.pixelSize: Style.space(13)
        color: nav.danger ? Commons.Color.urgent : nav.theme.fg
        text: nav.caption
      }
      Label {
        visible: !!text
        font.family: nav.theme.family
        color: nav.theme.dim
        text: nav.summary
      }
      Glyph {
        visible: nav.forward
        name: "forward"
        ink: nav.theme.dim
        rotation: Commons.I18n.rightToLeft ? 180 : 0
        Layout.preferredWidth: Style.space(11)
        Layout.preferredHeight: Style.space(11)
      }
    }
  }
  component Choices: Column {
    id: group
    required property string key
    required property var values
    width: parent.width
    spacing: Style.space(6)
    Heading { text: root.t(group.key) }
    Rectangle {
      width: parent.width
      height: Style.space(34)
      radius: root.theme.corner(9)
      color: root.theme.soft
      border.width: 1
      border.color: root.theme.line
      RowLayout {
        anchors.fill: parent
        anchors.margins: Style.space(3)
        spacing: Style.space(2)
        Repeater {
          model: group.values
          ActionButton {
            required property string modelData
            theme: root.theme
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 1
            Layout.minimumWidth: 0
            pad: Style.space(2)
            enabled: !root.prefs.future
            text: root.t(modelData)
            selected: root.read(group.key,"appearance") === modelData
            fill: selected ? theme.raised : "transparent"
            ink: selected ? theme.accent : theme.fg
            Accessible.name: root.t(group.key) + " " + text
            Accessible.checked: selected
            onClicked: if (!selected) root.change(group.key, modelData, "appearance")
          }
        }
      }
    }
  }

  RowLayout {
    width: parent.width
    height: Style.space(30)
    spacing: Style.space(8)
    ActionButton {
      theme: root.theme
      icon: "back"
      size: Style.space(16)
      hint: root.t("back")
      rotation: Commons.I18n.rightToLeft ? 180 : 0
      Layout.preferredWidth: Style.space(30)
      Layout.leftMargin: -Style.space(7)
      onClicked: root.back()
    }
    Label {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      font.family: root.theme.family
      font.pixelSize: Style.space(15)
      font.bold: true
      text: root.t(root.page || "settings")
      color: root.theme.fg
    }
  }
  Note {
    visible: root.failed || root.prefs.future || root.service.history.failed
    text: root.t(root.prefs.future ? "future" : root.failed ? "saveError" : "storageError")
  }

  Column {
    width: parent.width
    visible: !!root.confirmation
    spacing: Style.space(12)
    readonly property bool deleting: ["clear","deleteApp","clearCovers"].includes(root.confirmation)
    id: consent
    Card {
      pad: Style.space(12)
      Note {
        color: root.theme.fg
        text: !root.confirmation ? "" : root.confirmation === "deleteApp" ? root.t("deleteAppText").replace("%1", () => root.appName)
          : root.t({clear: "clearText", clearCovers: "clearCoversText"}[root.confirmation] || root.confirmation)
      }
    }
    RowLayout {
      width: parent.width
      spacing: Style.space(8)
      ActionButton {
        theme: root.theme
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        Layout.preferredHeight: Style.space(34)
        fill: theme.soft
        text: root.t("cancel")
        onClicked: root.confirmation = ""
      }
      ActionButton {
        theme: root.theme
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        Layout.preferredHeight: Style.space(34)
        enabled: !root.prefs.future
        primary: true
        fill: consent.deleting ? Commons.Color.urgent : theme.accent
        ink: theme.bg
        text: root.t(consent.deleting ? "delete" : "enable")
        onClicked: root.confirm()
      }
    }
  }

  Column {
    width: parent.width
    visible: !root.page && !root.confirmation
    spacing: Style.space(10)
    Card {
      Repeater {
        model: ["appearance","bar","playback","priority","interruption","privacy"]
        NavRow {
          required property string modelData
          glyph: modelData === "appearance" ? "look" : modelData
          caption: root.t(modelData)
          summary: root.summary(modelData)
          onClicked: { root.direct = false; root.page = modelData }
        }
      }
    }
    Card {
      NavRow {
        glyph: "shortcuts"
        caption: root.t("shortcuts")
        onClicked: { root.direct = false; root.page = "shortcuts" }
      }
      NavRow {
        visible: !!root.service.current?.player?.canRaise
        glyph: "raise"
        forward: false
        caption: root.t("raiseApp").replace("%1", () => root.appName)
        onClicked: root.service.dispatch(root.service.current,"raise")
      }
    }
  }

  Column {
    width: parent.width
    visible: !!root.page && !root.confirmation
    spacing: Style.space(12)
    Note {
      visible: ["priority","interruption","privacy"].includes(root.page)
      text: !visible ? "" : root.page === "priority" && !root.app ? root.t("noPlayer") : root.t(root.page + "Hint")
    }

    Card {
      visible: root.page === "appearance" && !!root.service.current
      pad: Style.space(10)
      TrackHeader {
        width: parent.width
        preview: true
        tokens: root.theme
        row: root.service.current
        artwork: visible ? root.service.artwork : null
        unknown: root.t("unknown")
      }
    }
    Column {
      width: parent.width
      spacing: Style.space(12)
      visible: root.page === "appearance"
      Choices { key: "preset"; values: ["fusion","native","minimal"] }
      Choices { visible: root.theme.fusion; key: "coverLayout"; values: ["auto","tile","banner"] }
      Choices { key: "themeMode"; values: ["system","light","dark"] }
      Choices { key: "colorMode"; values: ["theme","dynamic"] }
      Column {
        width: parent.width
        spacing: Style.space(6)
        Choices { key: "artworkPolicy"; values: ["off","local-safe","spotify","https"] }
        Note { text: root.t(root.service.artwork.status) }
        Note {
          visible: root.service.artwork.policy === "off" && !!text
          text: root.service.artwork.cacheStatus ? root.t(root.service.artwork.cacheStatus) : ""
        }
      }
      Card {
        visible: root.service.artwork.failed || root.service.artwork.policy === "off"
        NavRow {
          visible: root.service.artwork.failed
          forward: false
          caption: root.t("retry")
          onClicked: root.service.artwork.refresh(true)
        }
        NavRow {
          visible: root.service.artwork.policy === "off"
          enabled: !root.prefs.future && !root.service.artwork.busy
          caption: root.t("clearCovers")
          onClicked: root.confirmation = "clearCovers"
        }
      }
    }

    Repeater {
      model: root.sections()
      Column {
        id: section
        required property var modelData
        width: parent?.width ?? 0
        spacing: Style.space(6)
        Heading { visible: !!text; text: section.modelData.title }
        Card {
          Repeater {
            model: section.modelData.rows
            Preference {
              required property var modelData
              readonly property string group: modelData[0]
              readonly property string key: modelData[1]
              theme: root.theme
              enabled: !root.prefs.future && root.applies(key)
              title: root.title(group,key)
              value: root.read(key,group)
              choices: key === "maxChars" ? root.charLimits : modelData[2] || []
              format: v => root.display(key,v)
              onEdited: next => root.change(key,next,group)
            }
          }
        }
        Note { visible: !!text; text: section.modelData.note ?? "" }
      }
    }
    Note {
      visible: root.page === "interruption" && root.prefs.interruption.mode !== "disabled"
      text: root.t(root.prefs.interruption.mode === "resume" ? "automationWarning" : "browserNote")
    }
    Card {
      visible: ["priority","interruption","privacy"].includes(root.page) && !!root.prefs[root.page]?.excludedApplications?.length
      NavRow {
        forward: false
        enabled: !root.prefs.future
        caption: root.t("removeExclusions")
        summary: Commons.I18n.formatNumber(root.prefs[root.page]?.excludedApplications?.length ?? 0)
        onClicked: root.write(root.page, "excludedApplications", [])
      }
    }
    Card {
      visible: root.page === "playback"
      NavRow {
        forward: false
        enabled: !root.prefs.future
        caption: root.t("reset")
        onClicked: {
          root.write("playback","follow",true)
          root.service.select(root.service.current, "auto")
        }
      }
    }
    Card {
      visible: root.page === "privacy"
      NavRow {
        visible: root.prefs.privacy.historyEnabled
        caption: root.t("history")
        onClicked: root.page = "history"
      }
      NavRow {
        visible: !!root.app
        danger: true
        forward: false
        caption: root.t("deleteApp").replace("%1", () => root.appName)
        onClicked: { root.deleteTarget = root.app; root.confirmation = "deleteApp" }
      }
      NavRow {
        danger: true
        forward: false
        caption: root.t("clear")
        onClicked: root.confirmation = "clear"
      }
    }

    Card {
      visible: root.page === "shortcuts"
      Repeater {
        model: root.page !== "shortcuts" ? [] : [
          ["playPause","Space / K"],["seekKeys","← / →"],["skip","Shift + ← / →"],["volume","↑ / ↓"],["mute","M"],
          ["players","S"],["selectPlayer","1 – 9"],["transferKey","Shift + 1 / 2"],["pin","P"]]
          .concat(root.prefs.audio.showMixer ? [["mixer","Shift + M"]] : [], [["back","Esc"],["collapsePanel","B"]])
        RowLayout {
          id: keyRow
          required property var modelData
          width: parent?.width ?? 0
          height: Style.space(30)
          Label {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            font.family: root.theme.family
            font.pixelSize: Style.space(13)
            color: root.theme.fg
            text: root.t(keyRow.modelData[0])
          }
          Rectangle {
            implicitWidth: cap.implicitWidth+Style.space(14)
            implicitHeight: Style.space(21)
            radius: root.theme.corner(5)
            border.color: root.theme.line
            color: root.theme.soft
            Label {
              id: cap
              anchors.centerIn: parent
              font.pixelSize: Style.space(11)
              color: root.theme.fg
              text: keyRow.modelData[1]
            }
          }
        }
      }
    }

    Note {
      visible: root.page === "history" && !root.service.history.rows.length
      text: root.t("noHistory")
    }
    Card {
      visible: root.page === "history" && !!root.service.history.rows.length
      ListView {
        id: recent
        width: parent.width
        height: Math.min(6,count)*Style.space(44)
        clip: true
        activeFocusOnTab: true
        model: root.page === "history" ? root.service.history.rows.slice().reverse() : []
        delegate: Item {
          id: played
          required property var modelData
          width: recent.width
          height: Style.space(44)
          Column {
            width: parent.width
            anchors.verticalCenter: parent.verticalCenter
            Label {
              width: parent.width
              color: root.theme.fg
              font.family: root.theme.family
              font.pixelSize: Style.space(13)
              text: played.modelData.title
            }
            Label {
              width: parent.width
              color: root.theme.dim
              font.family: root.theme.family
              font.pixelSize: Style.space(11)
              text: [played.modelData.artist, played.modelData.app].filter(Boolean).join(" · ")
            }
          }
        }
      }
    }
  }
}

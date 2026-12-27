import QtQuick
import QtTest
import Quickshell
import qs.Commons

ShellRoot {
  id: root
  readonly property string plugin: "io.github.nsumbadze.rubato"
  readonly property string base: "file://" + Quickshell.env("OMARCHY_PATH") + "/shell/"
  readonly property string repo: Quickshell.env("RUBATO_URL")
  property var service
  property var registry
  property var facade
  property var bar
  property var published: null
  property bool sessionLocked: false
  property real angle: 0
  property int waits: 0
  property var bootIntro: null
  property var settings: ({id: plugin})
  function pluginShellForId(id) { return id === plugin ? facade : null }
  function configure(position) {
    const controls = Quickshell.env("RUBATO_PAGE") === "controls"
    const config = {position, background:"opaque", layout:{
      left:controls ? [] : [settings], centerEnd:controls ? [settings] : [], center:[{id:"test.clock"}], right:[]}}
    // The installed shell publishes the previous config to plugin facades.
    facade.barConfig = published || config
    published = config
    if (bar) bar.barConfig = config
    return config
  }
  function component(path) {
    const c = Qt.createComponent(path)
    if (c.status !== Component.Ready) throw Error(c.errorString())
    return c
  }
  function install() {
    registry.register(plugin, component(repo + "BarWidget.qml"), {firstParty:false, pluginId:plugin})
  }
  Fixture { id: fixture }
  Component { id: inputFactory; TestEvent {} }
  Component {
    id: clock
    Item {
      implicitWidth: 90
      implicitHeight: 28
      Text { anchors.centerIn: parent; color: "white"; text: "12:30" }
    }
  }
  Component.onCompleted: {
    registry = component(base + "services/BarWidgetRegistry.qml").createObject(root)
    facade = component(base + "services/PluginShellApi.qml").createObject(root, {
      pluginId:plugin,
      _serviceLookup:key => key === root.plugin ? root.service : null,
      _updateSettings:(key, entry) => {
        if (key !== root.plugin) return false
        root.settings = Object.assign({}, entry, {id: root.plugin})
        root.configure(root.bar.position)
        return true
      }
    })
    service = component(repo + "Service.qml").createObject(null, {shell:facade})
    registry.register("test.clock", clock, {firstParty:true})
    install()
    bar = component(base + "plugins/bar/Bar.qml").createObject(null, {
      glassSyncedLook:"opaque", shell:root, barWidgetRegistry:registry, barConfig:configure("top")
    })
    // Reassign after construction so the layout contains JavaScript arrays.
    configure("top")
  }

  function check(ok, message) {
    if (!ok) throw Error(message + " " + JSON.stringify(bar.debugBarGeometry()))
  }
  Timer {
    running: true
    repeat: true
    interval: 600
    property int step: 0
    property int center
    property real playX
    onTriggered: {
      try {
        const bar = root.bar
        const widget = bar.moduleWidgets(root.plugin)[0]
        const slots = bar.debugBarGeometry()
        const slot = slots.find(s => s.id === root.plugin)
        const clockSlot = slots.find(s => s.id === "test.clock")
        const service = root.service
        if (Quickshell.env("RUBATO_PAGE") === "controls") {
          const input = inputFactory.createObject(root)
          const play = widget.playItem
          const x = play.mapToItem(null, play.width/2, play.height/2).x
          if (step++ === 0) {
            service.players = [fixture]
            service.update("bar", "textAlign", "left")
            fixture.trackTitle = "Short"
          } else if (step === 2) {
            root.check(widget.full && play.visible, "full transport")
            playX = x
            fixture.trackTitle = "Long title ".repeat(8)
          } else if (step === 3) {
            root.check(x === playX, "stable play position")
            const hostSlot = bar.moduleSlots.find(s => s.activeItem === widget)
            const pointer = hostSlot.children.find(c => c.heldTarget !== undefined)
            let backgroundClicks = 0
            let watched = 0
            function watch(item) {
              if (item.doubleClicked && item.suppressClick !== undefined && item !== pointer) {
                watched++
                item.doubleClicked.connect(() => backgroundClicks++)
              }
              for (const child of item.children) watch(child)
            }
            watch(widget.window.contentItem)
            root.check(watched > 0, "bar gesture area present")
            for (const action of ["next", "previous", "playPause"]) {
              const button = bar.clickTargets.find(t => t.action === action && t.visible)
              root.check(button && bar.moduleTargetClickable(button), action + " pointer target")
              input.mouseMove(button, button.width/2, button.height/2, 1, 0, 0)
              root.check(pointer.cursorShape === Qt.PointingHandCursor, action + " hand cursor")
              const before = fixture.uniqueId
              const state = fixture.playbackState
              input.mouseDoubleClickSequence(button, button.width/2, button.height/2, Qt.LeftButton, 0, 1)
              const delta = action === "next" ? 2 : action === "previous" ? -2 : 0
              root.check(fixture.uniqueId === before + delta && fixture.playbackState === state,
                action + " double click " + (fixture.uniqueId-before))
            }
            root.check(fixture.toggleCalls === 2 && !backgroundClicks, "two toggles without bar gestures")
            service.update("bar", "textAlign", "fitContent")
            fixture.trackTitle = "Tiny"
          } else if (step === 4) {
            playX = x
            input.mouseMove(play, play.width/2, play.height/2, 1, 0, 0)
            fixture.trackTitle = "Long title ".repeat(8)
          } else {
            root.check(x === playX, "fit content holds controls under the pointer")
            console.log("RUBATO_PASS controls")
            Qt.quit()
          }
          return
        }
        if (Quickshell.env("RUBATO_PAGE") === "fractional") {
          const scales = [1, 1.25, 1.6, 2, 1]
          const scale = scales[step]
          if (!service.players.length) {
            fixture.trackArtUrl = "file://" + Quickshell.env("HOME") + "/Music/album.png"
            service.players = [fixture]
            return
          }
          if (!widget.coverItem.ready) return
          if (widget.window.screen.width !== Math.round(1920 / scale)) return
          if (!widget.opened) {
            const cover = widget.coverItem
            const state = fixture.playbackState
            root.check(cover.visible && cover.rounded, "rounded cover at " + scale)
            inputFactory.createObject(root).mouseClick(cover, cover.width/2, cover.height/2, Qt.LeftButton, 0, 1)
            root.check(widget.opened && fixture.playbackState === state, "cover opens at " + scale)
            return
          }
          root.check(widget.panel.backingWindowVisible && widget.panel.reveal === 1, "panel visible at " + scale)
          widget.close()
          if (++step === scales.length) {
            console.log("RUBATO_PASS scaled bar")
            Qt.quit()
          } else console.log("SCALE", scales[step], "requested")
          return
        }
        switch (step++) {
          case 0:
            root.check(widget && widget.mediaService === service && !slot.visible && clockSlot.visible, "initial")
            center = clockSlot.x
            service.players = [fixture]
            break
          case 1:
            root.check(slot.visible && slot.x + slot.width < center && clockSlot.x === center, "placement")
            widget.open()
            fixture.trackTitle = "Long title ".repeat(100)
            break
          case 2:
            root.check(widget.opened && widget.panel.loadedContent && center === clockSlot.x, "popup")
            root.sessionLocked = true
            break
          case 3:
            root.check(!widget.opened && service.locked, "lock")
            root.sessionLocked = false
            root.check(service.update("bar","maxWidth",128), "settings")
            break
          case 4:
            root.check(service.prefs.bar.maxWidth === 128 && slot.visible, "width change")
            root.configure("left")
            break
          case 5:
            root.check(widget.vertical && slot.visible && widget.mode === "icon", "vertical")
            widget.open()
            break
          case 6:
            root.check(widget.opened && widget.panel.loadedContent, "left panel")
            widget.close()
            root.configure("bottom")
            break
          case 7:
            root.check(!widget.vertical && slot.visible && clockSlot.x === center, "bottom")
            widget.open()
            break
          case 8:
            root.check(widget.opened && widget.panel.loadedContent, "bottom panel")
            widget.close()
            root.configure("right")
            break
          case 9:
            root.check(widget.vertical && slot.visible, "right")
            widget.open()
            break
          case 10:
            root.check(widget.opened && widget.panel.loadedContent, "right panel")
            root.registry.unregister(root.plugin)
            break
          case 11:
            root.check(!service.widgets.length && !service.panelOwner, "unregister")
            root.install()
            break
          case 12:
            root.check(service.widgets.length === 1 && widget.session && slot.visible, "reload")
            service.players = []
            break
          case 13:
            root.check(!slot.visible, "empty")
            root.check(IpcRegistry.call("rubato", "settings", []).ran, "settings IPC")
            break
          case 14:
            root.check(slot.visible && widget.opened && widget.panel.loadedContent.configuring, "empty settings")
            service.players = [fixture]
            widget.panel.loadedContent.settingsPage.page = "priority"
            service.update("audio", "showMixer", false)
            root.check(!service.prefs.audio.showMixer, "a saved setting shows at once")
            service.update("playback", "swipe", false)
            root.check(!service.prefs.playback.swipe && !service.prefs.audio.showMixer, "a second change keeps the first")
            service.update("audio", "showMixer", true)
            widget.panel.loadedContent.settingsPage.change("excludedApplications", true)
            break
          case 15:
            root.check(!widget.session && widget.opened && widget.panel.loadedContent.configuring, "last player excluded")
            widget.close()
            break
          case 16:
            root.check(!slot.visible && !widget.opened, "collapsed after exclusion")
            IpcRegistry.call("rubato", "settings", [])
            break
          case 17:
            root.check(widget.opened && widget.panel.loadedContent.configuring, "reopen settings")
            widget.panel.loadedContent.settingsPage.write("priority", "excludedApplications", [])
            widget.panel.loadedContent.configuring = false
            break
          case 18:
            root.check(slot.visible && widget.session && widget.opened, "recover excluded player")
            widget.panel.loadedContent.mixing = true
            IpcRegistry.call("rubato", "settings", [])
            break
          case 19:
            root.check(widget.panel.loadedContent.configuring && !widget.panel.loadedContent.mixing &&
                       !service.audio.mixerOpen, "exclusive settings view")
            widget.close()
            root.configure("top")
            service.update("bar", "maxWidth", 260)
            service.update("bar", "mode", "compact")
            break
          case 20: {
            // The bar takes the left press over every widget and passes on
            // only the click, so these events must go through its own area.
            const input = inputFactory.createObject(root)
            const click = (item, button) => input.mouseClick(item, item.width/2, item.height/2, button, 0, 1)
            const play = widget.playItem
            root.check(widget.mode === "compact" && play.visible, "compact widget")
            const state = fixture.playbackState
            click(widget.labelItem, Qt.LeftButton)
            root.check(widget.opened && fixture.playbackState === state, "title click opens the panel through the bar")
            click(widget.labelItem, Qt.LeftButton)
            root.check(!widget.opened, "a second title click closes it")
            click(widget.coverItem, Qt.LeftButton)
            root.check(widget.opened, "cover click opens the panel through the bar")
            widget.close()
            click(play, Qt.LeftButton)
            root.check(!widget.opened && fixture.playbackState !== state, "play button works through the bar")
            click(widget.labelItem, Qt.RightButton)
            root.check(!widget.opened && fixture.playbackState === state, "title right click toggles playback")
            service.update("bar", "mode", "title")
            service.update("bar", "textOpacity", 55)
            break
          }
          case 21: {
            const input = inputFactory.createObject(root)
            const click = button => input.mouseClick(widget.labelItem, widget.labelItem.width/2, widget.labelItem.height/2, button, 0, 1)
            root.check(widget.mode === "title" && widget.labelItem.visible && !widget.coverItem.visible
              && !widget.playItem.visible, "title only")
            root.check(Math.abs(widget.labelItem.opacity - 0.55) < 0.01, "title opacity")
            const state = fixture.playbackState
            click(Qt.LeftButton)
            root.check(!widget.opened && fixture.playbackState !== state, "title only click toggles playback")
            click(Qt.RightButton)
            root.check(widget.opened, "title only right click opens the panel")
            widget.close()
            service.update("bar", "mode", "disc")
            break
          }
          case 22:
            root.check(widget.mode === "disc" && widget.coverItem.visible && widget.coverItem.circle
              && !widget.labelItem.visible && !widget.playItem.visible
              && widget.implicitWidth === widget.barSize, "cover only disc")
            fixture.playbackState = 1
            root.angle = widget.coverItem.angle
            break
          case 23:
            // With no cover the tile's own mark turns instead of the artwork.
            root.check(!widget.coverItem.ready && widget.coverItem.angle !== root.angle,
              "the mark turns without a cover")
            fixture.trackArtUrl = "file://" + Quickshell.env("HOME") + "/Music/album.png"
            break
          case 24:
            // The cover helper rewrites the image in a separate process.
            if (!widget.coverItem.ready && root.waits < 20) { root.waits += 1; step -= 1; break }
            root.check(widget.coverItem.ready && widget.coverItem.angle !== root.angle,
              "the cover turns while a cover plays")
            root.check(Math.abs(widget.markItem.rotation - widget.coverItem.angle) < 0.01 && widget.markItem.visible,
              "the mark rides the record")
            break
          case 25: {
            const input = inputFactory.createObject(root)
            const state = fixture.playbackState
            input.mouseClick(widget, widget.width/2, widget.height/2, Qt.LeftButton, 0, 1)
            root.check(widget.opened && fixture.playbackState === state, "disc click opens the panel")
            widget.close()
            input.mouseClick(widget, widget.width/2, widget.height/2, Qt.RightButton, 0, 1)
            root.check(!widget.opened && fixture.playbackState !== state, "disc right click toggles playback")
            service.update("bar", "mode", "adaptive")
            break
          }
          case 26:
            root.check(widget.mode !== "disc" && !widget.coverItem.circle && widget.labelItem.visible,
              "leaving the disc shows a plain cover and the title")
            service.update("bar", "mode", "disc")
            fixture.playbackState = 2
            break
          case 27: {
            root.angle = widget.coverItem.angle
            break
          }
          case 28:
            root.check(widget.coverItem.angle === root.angle, "a paused disc stops where it was")
            fixture.playbackState = 1
            fixture.trackTitle = "Big TV"
            service.update("bar", "mode", "title")
            service.update("bar", "boldTitle", false)
            service.update("bar", "textAlign", "left")
            break
          case 29:
            root.check(widget.labelItem.mapToItem(widget, 0, 0).x === widget.titlePadding
              && !widget.labelItem.font.bold, "left aligned regular title")
            service.update("bar", "textAlign", "right")
            break
          case 30:
            root.check(Math.abs(widget.labelItem.mapToItem(widget, widget.labelItem.width, 0).x
              - widget.width + widget.titlePadding) < 1, "right aligned title")
            service.update("bar", "textAlign", "fitContent")
            service.update("bar", "trackFormat", "artistTitle")
            service.update("bar", "maxChars", 10)
            break
          case 31:
            root.check(widget.labelItem.text === "Artist — B…" && widget.width < widget.budget,
              "artist with capped title fits the content")
            fixture.desktopEntry = "chromium"
            break
          case 32:
            root.check(widget.labelItem.text === "Big TV" && widget.width ===
              Math.ceil(widget.labelItem.width) + 2*widget.titlePadding, "browser title shrinks without channel")
            console.log("RUBATO_PASS installed bar")
            Qt.quit()
        }
      } catch (e) { console.error(e); Qt.exit(1) }
    }
  }
}

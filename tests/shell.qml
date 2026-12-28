import qs.Commons as Commons
import QtQuick
import QtTest as Test
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Hyprland
import qs.Commons
import qs.Ui as Ui

ShellRoot {
  id: root
  property var service: null
  property var first: null
  property var second: null

  function load(file, parent, props) {
    const component = Qt.createComponent(Quickshell.env("RUBATO_URL") + file)
    if (component.status !== Component.Ready) throw Error(component.errorString())
    const item = component.createObject(parent, props)
    if (!item) throw Error("could not load " + file)
    return item
  }

  function check(ok, message) {
    if (!ok) { console.error("Error: " + message); Qt.exit(1) }
  }

  FileView {
    id: disk
    path: Quickshell.env("RUBATO_DISK") || ""
    blockWrites: true
  }
  QtObject {
    id: facade
    property var barConfig: ({layout: {left: [{id: "io.github.nsumbadze.rubato"}]}})
    function updateEntryInline(key, next) {
      if (key !== bar.pluginId) return false
      barConfig = {layout:{left:[Object.assign({id:key}, next)]}}
      if (disk.path) disk.setText(JSON.stringify(barConfig))
      return true
    }
    function serviceFor(key) {
      return key === "io.github.nsumbadze.rubato" ? root.service : null
    }
  }
  Ui.PluginBarApi {
    id: bar
    pluginId: "io.github.nsumbadze.rubato"
    moduleName: pluginId
    shell: facade
    barSize: 28
    barForeground: "white"
  }
  property bool failedJob: false
  Item { id: host }
  property var surface: null
  property var otherSurface: null
  Timer {
    id: settled
    interval: 300
    onTriggered: {
      root.check(root.first.session.playing && root.second.session.source === "sampleB", "D-Bus update")
      console.log("RUBATO_PASS")
      Qt.quit()
    }
  }
  Timer {
    id: lateChecks
    interval: 300
    onTriggered: {
      root.check(root.failedJob, "a helper that cannot start reports failure")
      console.log("RUBATO_PASS")
      Qt.quit()
    }
  }
  Component { id: inputFactory; Test.TestEvent {} }
  function gestures(view) {
    const input = inputFactory.createObject(view)
    const cover = view.header.coverItem
    const timeline = view.seek
    const previous = fixture.uniqueId
    input.mousePress(cover,70,35,Qt.LeftButton,0,1)
    input.mouseMove(cover,12,34,1,Qt.LeftButton,0)
    input.mouseRelease(cover,12,34,Qt.LeftButton,0,1)
    check(fixture.uniqueId === previous+1 && !view.configuring,"horizontal cover swipe")
    input.mousePress(timeline,40,10,Qt.LeftButton,0,1)
    input.mouseMove(timeline,100,10,1,Qt.LeftButton,0)
    fixture.position=70
    input.mouseRelease(timeline,100,10,Qt.LeftButton,0,1)
    check(Math.abs(fixture.position-100*fixture.length/timeline.width)<1,"drag beats position update")
    input.mousePress(timeline,60,10,Qt.LeftButton,0,1)
    fixture.uniqueId++
    fixture.position=8
    input.mouseRelease(timeline,120,10,Qt.LeftButton,0,1)
    check(fixture.position===8,"replacement during drag")
    service.update("bar","wheelAction","volume")
    input.mouseWheel(first,40,10,0,0,0,120,1)
    check(Math.abs(fixture.volume-0.7)<0.001,"wheel on real widget")
    input.mouseClick(first,40,10,Qt.MiddleButton,0,1)
    check(fixture.volume===0,"middle mute")
    first.close()
    for (const mode of ["icon","compact"]) {
      service.update("bar","mode",mode)
      const state = fixture.playbackState
      input.mouseClick(first,4,14,Qt.LeftButton,0,1)
      check(first.opened && fixture.playbackState===state,mode+" click opens the panel")
      input.mouseClick(first,4,14,Qt.RightButton,0,1)
      check(first.opened && fixture.playbackState!==state,mode+" right click toggles playback")
      fixture.playbackState = state
      first.close()
    }
    service.update("bar","mode","adaptive")
    first.open()
    view.forceActiveFocus()
    input.keyClick(Qt.Key_M,0,1)
    check(Math.abs(fixture.volume-0.7)<0.001,"keyboard unmute")
    input.keyClick(Qt.Key_Tab,0,1)
    check(view.header.metadataFocused,"Tab to metadata")
    input.keyClick(Qt.Key_Question,0,1)
    check(view.settingsPage?.page==="shortcuts","open help with focused key")
    input.keyClick(Qt.Key_Escape,0,1)
    check(!view.configuring && first.opened,"Escape backs out")
    view.configuring=true
    view.settingsPage.page="playback"
    view.settingsPage.write("appearance","themeMode","light")
    check(view.visuals.light,"local light theme")
    view.settingsPage.write("appearance","themeMode","dark")
    check(!view.visuals.light,"local dark theme")
    view.settingsPage.write("appearance","themeMode","system")
    view.configuring=false
  }
  Timer {
    id: finish
    property string retryPath: ""
    interval: Quickshell.env("RUBATO_PAGE") === "spotify" ? 10500 : 1400
    onTriggered: {
      root.check(root.first.opened && root.first.panel.loadedContent, "mapped popup")
      const page = Quickshell.env("RUBATO_PAGE")
      if (page === "regression") { regression.start(); return }
      if (page === "gestures") root.gestures(root.first.panel.loadedContent)
      if (page === "players" || page === "players-small") {
        const view = root.first.panel.loadedContent
        const list = view.playerList
        const top = list.mapToItem(view, 0, 0).y
        root.check(list.visible && list.count === 2 && top >= 0 && top + list.height <= view.height + 1,
          "both player rows inside the popup")
        if (page === "players-small") root.check(view.height < view.implicitHeight, "restricted popup height")
      }
      if (page === "spotify") {
        const art = root.service.artwork
        root.check(art.spotifyCover && art.policy === "spotify" && !!art.image && !art.failed, "Spotify remote cover")
        root.check(root.first.panel.loadedContent.header.coverItem.ready, "Spotify thumbnail visible")
        console.log("RUBATO_PASS Spotify CDN to panel")
        Qt.quit()
        return
      }
      if (["art", "wide", "rounded"].includes(page)) {
        const header = root.first.panel.loadedContent.header
        root.check(header.coverItem.ready, "thumbnail decoded")
        root.check(root.service.artwork.status === "coverReady", "Qt confirmed the loaded thumbnail")
        root.check(header.landscape === (page === "wide"), "thumbnail shape")
        if (page === "wide") root.check(Math.abs(header.coverItem.width / header.coverItem.height - 16/9) < 0.03, "landscape ratio")
        // Fusion keeps soft corners even when Hyprland uses square ones.
        if (page === "rounded") root.check(header.coverItem.rounded, "rounded GPU cover")
        const art = root.service.artwork
        root.check(art.image.startsWith("file://" + Quickshell.env("XDG_CACHE_HOME") + "/omarchy-rubato/"), "sanitized thumbnail")
        root.check(art.accent.r > 0.9 && art.accent.g > 0.6 && art.accent.b < 0.4, "dynamic accent")
        if (!retryPath) {
          retryPath = art.image
          art.reportDecode(art.generation - 1, retryPath, false)
          root.check(art.status === "coverReady", "ignore stale decode errors")
          art.reportDecode(art.generation, retryPath, false)
          root.check(art.status === "coverDisplay" && !art.image, "surface Qt image failure")
          art.reportDecode(art.generation, retryPath, true)
          root.check(art.failed && !art.decoded, "ignore late acknowledgement")
          art.refresh(true)
          root.check(art.rebuild && art.status === "coverLoading", "retry bypasses rejected thumbnail")
          restart()
          return
        }
        root.check(art.image === retryPath && art.decoded, "rebuilt thumbnail returned to the panel")
        root.service.update("appearance","artworkPolicy","off")
        root.check(!art.image && !art.url && !art.decoded, "clear artwork")
        art.clearCache()
      }
      if (page === "players-small") {
        root.check(!root.first.panel.loadedContent.seek.sampling, "offscreen timeline stops")
        root.first.panel.loadedContent.choosing = false
      }
      root.first.panel.loadedContent.configuring = false
      root.first.panel.loadedContent.mixing = false
      root.check(root.first.panel.loadedContent.seek.sampling, "visible progress")
      stress.start()
    }
  }
  Timer {
    id: stress
    interval: 32
    repeat: true
    property int cycles: 0
    onTriggered: {
      for (let i = 0; i < 5; ++i) {
        root.first.close()
        root.first.open()
      }
      cycles += 5
      if (cycles < 500) return
      stop()
      if (root.otherSurface) {
        root.check(root.second.budget !== root.first.budget, "per-screen budget")
        root.second.open()
        root.check(!root.first.opened && root.second.opened, "popup handoff")
        root.second.close()
      }
      root.check(!root.service.history.failed && root.service.history.rows.length === 1, "private history write")
      if (Quickshell.env("RUBATO_PAGE") === "art")
        root.check(root.service.artwork.cacheStatus === "coversCleared", "private cover deletion")
      root.check(root.service.widgets.length === 2, "widget registration count")
      root.first.close()
      root.check(!root.first.panel.loadedContent.seek.sampling, "stopped progress")
      console.log("RUBATO_PASS")
      Qt.quit()
    }
  }

  Timer {
    id: hotplug
    property int phase: 0
    repeat: true
    interval: 600
    onTriggered: {
      const w=root.first
      if (phase===0) {
        root.check(w.opened && w.panel.screen.name==="HEADLESS-1" && w.panel.loadedContent.activeFocus,"first screen focus")
        console.log("OUTPUT disable")
      } else if (phase===1) {
        root.check(Quickshell.screens.length===1 && !w.opened && !w.panel.visible && !w.panel.loadedContent.settingsPage?.confirmation,"unplug dismiss")
        console.log("OUTPUT enable")
      } else if (phase===2) {
        root.check(Quickshell.screens.length===2,"screen returned")
        root.service.unregister(w)
        w.destroy()
        root.surface.destroy()
        const screen=Quickshell.screens.find(s=>s.name==="HEADLESS-1")
        root.surface=root.load("tests/window.qml",null,{screen})
        root.first=root.load("BarWidget.qml",root.surface.contentItem,{bar:bar})
      } else if (phase===3) {
        // The host rebuilds its output content item after Wayland removal.
        w.open()
      }
      else {
        root.check(w.panel.screen.name==="HEADLESS-1" && w.panel.loadedContent.activeFocus,"focus after reattach")
        w.close()
        console.log("RUBATO_PASS hotplug")
        Qt.quit()
      }
      phase++
    }
  }

  Profile { id: profile; harness: root; player: fixture }
  Regression { id: regression; harness: root; player: fixture; target: browser }
  Component.onCompleted: {
    // In a running Omarchy shell these are already used by stock services and the bar.
    if (Quickshell.env("RUBATO_BENCH")) {
      console.log("HOST", Mpris.players.values.length, Pipewire.nodes.values.length,
        Style.font.body, Commons.Color.popups.text, Commons.I18n.language, Hyprland.monitors.values.length)
      if (Quickshell.env("RUBATO_BENCH") === "baseline") return
    }
    first = load("BarWidget.qml", host, {bar})
    check(!first.visible && !first.implicitWidth, "missing service")
    service = load("Service.qml", null, {})
    service.shell = facade
    second = load("BarWidget.qml", host, {bar})
    check(first.mediaService === service && second.mediaService === service, "shared service")
  }

  Timer {
    running: !Quickshell.env("RUBATO_BENCH")
    interval: 800
    onTriggered: {
      if (Quickshell.env("RUBATO_DISK")) {
        facade.barConfig = JSON.parse(disk.text())
        const s=root.service
        if (Quickshell.env("RUBATO_WRITE")==="1") {
          root.check(s.update("playback","follow",false) && s.update("bar","middleAction","next") &&
            s.update("bar","trackFormat","artistTitle") && s.update("bar","maxChars",25) &&
            s.update("bar","textAlign","fitContent") && s.update("bar","boldTitle",false),"disk save")
        } else {
          root.check(!s.prefs.playback.follow && s.prefs.bar.middleAction==="next" &&
            s.prefs.bar.trackFormat==="artistTitle" && s.prefs.bar.maxChars===25 &&
            s.prefs.bar.textAlign==="fitContent" && !s.prefs.bar.boldTitle &&
            s.prefs.playback.seekStepSeconds===17 && s.entry.bar.custom===42 && s.entry.extra==="keep" &&
            s.prefs.bar.monitorOverrides["HEADLESS-1"].maxWidth===170 && !s.prefs.privacy.remoteArtwork,"fresh process settings")
        }
        console.log("RUBATO_PASS disk")
        Qt.quit()
        return
      }
      const ipc = IpcRegistry.call("rubato", "status", [])
      root.check(ipc.ran, "missing IPC handler")
      console.log("RUBATO_COUNTS", ipc.output)
      if (Quickshell.env("RUBATO_LIVE_COVERS") === "1") {
        liveCovers.panel = root.load("ui/MediaPanel.qml", host, {
          service: root.service, strings: {tn: k => k, t: k => ["held", "diagnostics"].includes(k) ? "%1" : k},
          showing: true, width: 340
        })
        liveCovers.start()
        return
      }
      if (Quickshell.env("RUBATO_LIVE") !== "1") {
        if (Quickshell.env("RUBATO_BUS_TEST") === "history") {
          root.service.players = [fixture]
          root.check(root.service.setHistory("record"), "record consent")
          historyTest.start()
          return
        }
        if (Quickshell.env("RUBATO_BUS_TEST") === "focus") {
          root.check(root.service.audio.sink?.name === "TestHeadphones" && root.service.audio.route, "private output")
          root.service.update("interruption", "mode", "resume")
          focusTest.start()
          return
        }
        if (Quickshell.env("RUBATO_BUS_TEST") === "1") {
          const s = root.service
          if (s.sessions.length !== 2 || s.current.source !== "sampleA" || s.sessions[1].source !== "sampleB") {
            Qt.exit(1)
            return
          }
          root.check(s.select(s.sessions[1]), "source select")
          root.check(s.select(s.current, "pin"), "pin")
          root.check(!s.select(s.sessions[0]), "pin retained")
          root.check(IpcRegistry.call("rubato", "playPause", []).ran, "IPC toggle")
          root.check(s.dispatch(s.current, "seek", 30), "D-Bus seek")
          settled.start()
          return
        }
        root.check(!root.first.visible && !root.second.visible, "expected empty private bus")
        if (Quickshell.env("RUBATO_PANEL") === "1") {
          const page = Quickshell.env("RUBATO_PAGE")
          if (page === "profile") { profile.start(); return }
          const screen = page==="hotplug" ? Quickshell.screens.find(s=>s.name==="HEADLESS-1") : Quickshell.screens[0]
          root.surface = root.load("tests/window.qml", null, {screen})
          if (page === "dual") {
            root.check(Quickshell.screens.length === 2, "two screens")
            root.otherSurface = root.load("tests/window.qml", null, {screen:Quickshell.screens[1]})
            root.second.parent = root.otherSurface.contentItem
          }
          root.first.parent = root.surface.contentItem
          root.first.x = root.shot ? Math.round((root.surface.width - root.first.width) / 2) : page === "preview" ? 226 : 250
          root.first.y = 2
          fixture.identity = "Harmonic"
          fixture.trackTitle = "Northern Lines"
          fixture.trackArtist = "Glass Harbour"
          root.service.players = [fixture]
          if (root.shot) root.stage()
          root.first.open()
          const view = root.first.panel.loadedContent
          if (root.shot) {
            if (page === "players") { root.service.players = [fixture, browser]; view.choosing = true }
            else if (page !== "player") { view.configuring = true; view.settingsPage.page = page === "settings" ? "" : page }
            shotDone.start()
            return
          }
          if (page==="hotplug") {
            view.configuring=true
            view.settingsPage.page="privacy"
            view.settingsPage.confirmation="clear"
            hotplug.start()
            return
          }
          root.service.update("privacy", "historyScope", "local")
          root.service.setHistory("record")
          Qt.callLater(function() {
            root.service.history.enqueue("append", {add:{app:"fixture", at: Math.floor(Date.now()/1000), title:"Track", artist:"Artist"}})
          })
          if (page === "players" || page === "players-small") {
            root.service.players = [fixture, browser]
            view.choosing = true
          } else if (page === "spotify") {
            root.service.setArtwork("spotify")
            root.service.update("appearance", "colorMode", "dynamic")
            fixture.trackArtUrl = "https://i.scdn.co/image/ab67616d0000b2732c5b24ecfa39523a75c993c4"
          } else if (["art", "wide", "rounded"].includes(page)) {
            root.service.update("appearance", "colorMode", "dynamic")
            // Fusion crops every cover to its hero. Native keeps landscape tiles.
            if (page === "wide") root.service.update("appearance", "preset", "native")
            fixture.trackArtUrl = "file://" + Quickshell.env("HOME") + "/Music/album.png"
          } else if (page === "mixer") view.mixing = true
          else if (page === "minimal" || page === "native") root.service.update("appearance", "preset", page)
          else if (page && page !== "preview" && page !== "dual" && page !== "gestures" && page !== "regression") {
            view.configuring = true
            view.settingsPage.page = page === "settings" ? "" : page
          }
          finish.start()
          return
        }
        try { root.exercise() } catch (e) { console.error(e); Qt.exit(1); return }
        lateChecks.start()
        return
      }
      console.log("RUBATO_PASS")
      Qt.quit()
    }
  }

  Connections {
    target: root.service?.history ?? null
    function onRowsChanged() {
      if (historyTest.deleting) root.check(!target.rows.length, "stale worker restored deleted history")
    }
  }
  Timer {
    id: historyTest
    interval: 500
    repeat: true
    property int step: 0
    property bool deleting: false
    onTriggered: {
      const s = root.service
      const h = s.history
      switch (step++) {
        case 0:
          root.check(h.recording && !h.local && !h.rows.length, "session-only consent")
          fixture.identity = "Firefox"
          break
        case 1:
          root.check(!h.eligible.length && !Object.keys(h.observed).length, "browser excluded")
          fixture.identity = "Fixture"
          break
        case 2:
          root.check(h.eligible.length === 1 && !h.rows.length, "delayed recording")
          fixture.trackTitle = "Revised"
          interval = 31000
          break
        case 3:
          root.check(h.rows.length === 1 && h.rows[0].title === "Revised", "record after sustained playback")
          interval = 500
          fixture.playbackState = 2
          break
        case 4:
          fixture.playbackState = 1
          break
        case 5:
          root.check(h.eligible.length === 1 && h.observed[h.eligible[0].id + "/" + h.eligible[0].track] === 0,
            "resuming does not record twice")
          s.update("privacy", "remoteArtwork", true)
          break
        case 6:
          root.check(h.rows.length === 1, "artwork permission preserves session history")
          s.update("privacy", "historyScope", "local")
          break
        case 7:
          root.check(h.local && !h.rows.length, "no transfer of previous session history")
          h.enqueue("append", {add:{app:"fixture", title:"Temporary", artist:"Artist", at:Math.floor(Date.now()/1000)}})
          deleting = true
          h.clear("")
          interval = 1200
          break
        case 8:
          root.check(!h.rows.length && !h.failed && !h.queue.length, "clear during write")
          s.setHistory("never")
          root.check(!h.recording, "opt out")
          console.log("RUBATO_PASS history lifecycle")
          Qt.quit()
      }
    }
  }

  Timer {
    id: focusTest
    interval: 2400
    repeat: true
    property int step: 0
    onTriggered: {
      const s = root.service
      const a = s.sessions.find(row => row.source === "sampleA")
      const b = s.sessions.find(row => row.source === "sampleB")
      switch (step++) {
        case 0:
        case 2:
          root.check(s.armed && a.playing && !b.playing && !s.held.length, "ready for interruption")
          root.check(s.select(b) && s.dispatch(b, "play"), "start competitor")
          break
        case 1:
          root.check(!a.playing && s.held[0] === a && b.playing, "pause acknowledgement")
          root.check(s.dispatch(b, "pause"), "end competitor")
          break
        case 3:
          root.check(!a.playing && b.playing && !s.held.length && s.audio.sink?.name === "TestSpeakers", "route cancellation")
          root.check(s.dispatch(b, "pause"), "end after route change")
          break
        case 4:
          root.check(!a.playing && !b.playing && !s.held.length, "no speaker resume")
          console.log("RUBATO_PASS guarded resume")
          Qt.quit()
      }
    }
  }

  // Documentation screenshots. Every name and cover here is fictional.
  readonly property bool shot: !!Quickshell.env("RUBATO_SHOT")
  property var backdrop: null
  function stage() {
    backdrop = load("tests/Backdrop.qml", null, {screen: Quickshell.screens[0]})
    bar.barSize = 32
    first.y = 0
    fixture.trackAlbum = "Low Light Atlas"
    fixture.trackArtUrl = "file://" + Quickshell.env("HOME") + "/Music/album.png"
    fixture.identity = "Spotify"
    browser.trackTitle = "Building a warm pad from scratch"
    service.update("appearance", "colorMode", "dynamic")
    if (Quickshell.env("RUBATO_SHOT") !== "1") service.update("appearance", "preset", Quickshell.env("RUBATO_SHOT"))
    first.x = Qt.binding(() => Math.round((surface.width - first.width) / 2))
  }
  Timer { id: shotDone; interval: 6000; onTriggered: { console.log("RUBATO_PASS screenshot"); Qt.quit() } }
  Fixture { id: fixture }
  Fixture {
    id: browser
    dbusName: "org.mpris.MediaPlayer2.chromium.instance2"
    identity: "Chromium"
    trackTitle: "Night Train"
    trackArtist: "Signal Studio"
    playbackState: 2
  }

  // Only select targets inside this test service. No transport commands.
  Timer {
    id: liveCovers
    property var panel: null
    property bool spotify: true
    property int target: 0
    property int ticks: 0
    property bool failed: false
    repeat: true
    interval: 100
    onTriggered: {
      const s = root.service
      const row = s.sessions.find(r => spotify
        ? /^org\.mpris\.MediaPlayer2\.spotify($|\.)/i.test(r.name)
        : r.browser && String(r.player.trackArtUrl).startsWith("file:///tmp/"))
      if (!target && row && s.select(row, "pin")) {
        target = row.id
        s.setArtwork(spotify ? "spotify" : "local-safe")
        s.update("appearance", "colorMode", "dynamic")
      }
      const matched = target && s.current?.id === target && root.first.session?.id === target
        && root.second.session?.id === target
      const ready = matched && s.artwork.status === "coverReady"
        && [panel.header.coverItem, root.first.coverItem, root.second.coverItem].every(
          item => item.visible && item.ready && item.source === s.artwork.image)
      if (!ready && ++ticks < 120 && !(matched && s.artwork.failed)) return
      console.log("RUBATO_COVER", spotify ? "Spotify" : "Browser", matched ? s.artwork.status : "noTarget", !!ready)
      if (!ready) failed = true
      s.setArtwork("off")
      if (spotify) {
        spotify = false
        ticks = target = 0
        return
      }
      stop()
      if (failed) Qt.exit(1)
      else { console.log("RUBATO_PASS"); Qt.quit() }
    }
  }

  function exercise() {
    service.players = [fixture]
    check(first.visible && second.visible && first.session.playing, "playing")
    const label = first.labelItem
    check(label.textFormat === Text.PlainText && label.text.includes("<img"), "plain text")
    const panel = load("ui/MediaPanel.qml", host, { service, strings: {tn: k => k, t: k => ["held", "diagnostics"].includes(k) ? "%1" : k}, showing: true, width: 340 })
    check(panel.seek.sampling, "progress enabled")
    service.players = [fixture, browser]
    const destination = () => service.sessions.find(r=>r.player===browser)
    browser.refuse = true
    check(service.transferTo(destination()), "handoff queued")
    service.evaluate()
    check(fixture.pauseCalls === 0 && service.transfer && browser.playCalls === 1, "wait for acknowledgement")
    browser.uniqueId++
    service.evaluate()
    check(!service.transfer && fixture.pauseCalls === 0, "replacement cancels handoff")
    browser.refuse = false
    check(service.transferTo(destination()), "handoff retry")
    service.evaluate()
    service.evaluate()
    check(fixture.pauseCalls === 1 && browser.playCalls === 2 && service.current.player === browser, "one pause after acknowledgement")
    fixture.playbackState = 1
    browser.playbackState = 2
    service.select(service.sessions.find(r=>r.player===fixture))
    service.toggleSession(destination())
    check(browser.playbackState === 1 && fixture.pauseCalls === 1, "independent row playback")
    service.toggleSession(destination())
    panel.shortcut(Qt.Key_M,0)
    check(fixture.volume===0,"selected player mute")
    panel.shortcut(Qt.Key_M,0)
    check(fixture.volume===0.65,"unmute restores selected player")
    fixture.volumeSupported=false
    panel.shortcut(Qt.Key_Up,0)
    check(fixture.volume===0.65,"unsupported volume ignored")
    fixture.volumeSupported=true
    service.update("bar","wheelAction","volume")
    first.wheel(120)
    first.wheel(120)
    check(Math.abs(fixture.volume-0.7)<0.001,"wheel throttle")
    service.update("appearance","motion",false)
    check(!panel.visuals.motion,"motion disabled")
    service.update("appearance","motion",true)
    Style.reduceMotion = true
    check(!panel.visuals.motion,"system reduced motion")
    Style.reduceMotion = false
    panel.shortcut(Qt.Key_Question,0)
    check(panel.settingsPage?.page==="shortcuts","shortcut guide")
    panel.back()
    check(!panel.configuring,"back from a shortcut returns to the player")
    panel.configuring=true
    panel.settingsPage.page="bar"
    panel.back()
    check(panel.configuring && !panel.settingsPage.page,"back from a page returns to the menu")
    panel.back()
    check(!panel.configuring,"back from the menu closes settings")
    panel.shortcut(Qt.Key_Right,0)
    check(fixture.position===96,"seek step")
    panel.shortcut(Qt.Key_Left,0)
    panel.choosing = true
    const list = panel.playerList
    const browserId = service.sessions.find(r => r.player === browser).id
    check(list.order.length === 2 && list.order[list.currentIndex] === service.current.id, "cursor starts on target")
    list.currentIndex = list.order.indexOf(browserId)
    browser.playbackState = 1
    check(service.sessions[0].id === browserId && list.order[list.currentIndex] === browserId, "stable cursor across reorder")
    browser.playbackState = 2
    list.choose(browserId)
    check(!panel.choosing && first.session.id === browserId && second.session.id === browserId
      && fixture.playbackState === 1 && browser.playbackState === 2, "switch targets without transport")
    panel.choosing = true
    service.select(service.current, "pin")
    check(!panel.choosing && !panel.canChoose, "pin closes chooser")
    service.select(service.current, "pin")
    panel.choosing = true
    service.players = [fixture]
    check(!panel.choosing && !list.order.length, "removed player closes chooser")
    check(service.update("bar", "maxWidth", 180), "save width")
    check(first.budget === Style.space(180) && second.budget === first.budget, "preferences shared")
    check(service.update("appearance", "preset", "minimal") && service.prefs.bar.maxWidth === 180, "merge")
    const job = load("PrivateJob.qml", null, {command: ["/nonexistent/helper"]})
    job.finishedRequest.connect((input, result) => { failedJob = input?.operation === "probe" && result === null })
    job.start({operation: "probe"})
    check(!service.prefs.privacy.historyEnabled && !service.prefs.privacy.remoteArtwork, "safe defaults")
    bar.sessionLocked = true
    check(service.locked && !service.dispatch(service.current, "next"), "locked command")
    bar.sessionLocked = false
    service.unregister(first)
    service.unregister(second)
    check(service.locked && !service.dispatch(service.current, "playPause"), "no widgets")
    service.register(first)
    service.register(second)
    const removed = service.current
    service.players = []
    service.players = [fixture]
    check(removed.id !== service.current.id && !service.dispatch(removed, "next"), "stale instance")
    const oldRow = service.current
    service.dispatch(oldRow, "next")
    check(!service.dispatch(oldRow, "seek", 12) && fixture.position === 86, "stale seek")
    check(service.dispatch(service.current, "seek", 500) && fixture.position === 243, "clamp")
    service.dispatch(service.current, "shuffle")
    service.dispatch(service.current, "repeat")
    check(fixture.shuffle && fixture.loopState === 2, "shuffle and repeat")
    fixture.canSeek = false
    check(!service.dispatch(service.current, "seek", 22), "capability")
    panel.header.coverClicked()
    check(panel.settingsPage?.page === "appearance", "cover opens appearance")
    for (const page of ["appearance", "bar", "playback", "priority", "interruption", "privacy", "shortcuts", "history", ""]) panel.settingsPage.page = page
    const settings = panel.settingsPage
    settings.page = "bar"
    check(settings.sections()[0].rows[0][2].includes("disc"), "the disc is offered as a size")
    service.update("bar", "compactBar", true)
    check(settings.read("mode", "bar") === "compact", "old compact switch shows as a size")
    settings.change("mode", "full", "bar")
    check(settings.read("mode", "bar") === "full" && !service.prefs.bar.compactBar, "choosing a size replaces it")
    service.update("bar", "maxWidth", 480)
    check(settings.widths.includes(settings.read("maxWidth", "bar")), "only offer widths that fit the display")
    service.panelOwner = first
    const wideLimits = settings.charLimits
    check(wideLimits.length > 1 && wideLimits.every(v => v < first.titleChars) && !wideLimits.includes(100),
      "only offer character limits that fit the title")
    service.update("bar", "maxChars", 100)
    check(settings.read("maxChars", "bar") === 0, "an oversized limit shows as none")
    service.update("bar", "maxChars", 10)
    check(settings.read("maxChars", "bar") === 10, "a fitting limit is kept")
    service.update("bar", "maxChars", 0)
    service.update("bar", "maxWidth", 160)
    check(settings.charLimits.length < wideLimits.length, "a narrower widget offers fewer limits")
    service.panelOwner = null
    service.update("bar", "maxWidth", 180)
    settings.change("mode", "adaptive", "bar")
    settings.page = "appearance"
    for (const preset of ["native", "fusion", "minimal"]) {
      settings.change("preset", preset)
      check(panel.visuals.preset === preset && first.preset === preset && second.preset === preset, "live style handoff")
    }
    fixture.trackArtUrl = "https://example.invalid/art.png"
    check(!service.artwork.url && settings.read("artworkPolicy") === "local-safe", "remote artwork starts off")
    settings.change("artworkPolicy", "https")
    check(settings.confirmation === "networkWarning" && !service.artwork.url, "remote confirmation required")
    settings.back()
    check(!service.prefs.privacy.remoteArtwork, "cancel permission")
    settings.change("artworkPolicy", "https")
    settings.confirm()
    check(settings.read("artworkPolicy") === "https" && service.artwork.url === fixture.trackArtUrl, "remote permission")
    service.update("appearance", "remoteArtwork", false)
    check(!service.artwork.url && !service.prefs.privacy.remoteArtwork, "legacy revocation")
    settings.change("artworkPolicy", "https")
    settings.confirm()
    check(service.prefs.privacy.remoteArtwork && service.entry.appearance.remoteArtwork === undefined, "reconfirm")
    settings.change("artworkPolicy", "off")
    settings.change("artworkPolicy", "spotify")
    check(settings.confirmation === "spotifyWarning" && !service.artwork.url, "Spotify consent")
    settings.confirm()
    check(!service.artwork.url && !service.prefs.privacy.remoteArtwork, "Spotify rejects arbitrary hosts")
    fixture.trackArtUrl = "https://i.scdn.co/image/" + "a".repeat(40)
    check(service.artwork.url === fixture.trackArtUrl, "allow Spotify cover")
    const prefix = "file:///tmp/omarchy-rubato/"
    const digest = "a".repeat(64)
    const art = service.artwork
    check(art.isThumbnail(prefix + digest + ".png"), "legacy cache name")
    check(art.isThumbnail(prefix + digest + "-" + digest + ".png"), "current cache name")
    check(!art.isThumbnail("https://example.invalid/omarchy-rubato/" + digest + ".png"), "reject remote worker output")
    check(!art.decoded && art.status === "coverLoading", "no success before decoding")
    art.reportDecode(art.generation, "", true)
    check(!art.decoded, "ignore empty decode acknowledgement")
    art.acceptResult({error:"coverDenied"})
    check(IpcRegistry.call("rubato", "artworkStatus", []).output === "coverDenied", "artwork diagnostics")
    art.acceptResult({error:"https://example.invalid/private"})
    check(art.status === "coverFailed", "no arbitrary error content")
    art.refresh()
    const albumGeneration = service.artwork.generation
    fixture.next()
    check(service.artwork.generation === albumGeneration, "keep Spotify art across tracks")
    settings.change("artworkPolicy", "local-safe")
    check(!service.artwork.url && !service.prefs.privacy.remoteArtwork, "revoke permission")
    fixture.trackArtUrl = "file:///Music/current-cover.jpg"
    const fileGeneration = service.artwork.generation
    fixture.trackArtist = "Corrected artist"
    check(fileGeneration === service.artwork.generation, "ignore metadata edits")
    fixture.next()
    check(fileGeneration < service.artwork.generation, "refresh reused local file")
    fixture.trackArtUrl = ""
    panel.configuring = false
    panel.mixing = true
    panel.showing = false
    check(!panel.seek.sampling, "closed progress")
    panel.destroy()
    fixture.trackTitle = "x".repeat(2000)
    check(first.session.title.length === 512 && first.implicitWidth <= Style.space(260), "bounded")
    service.dispatch(service.current, "playPause")
    check(!second.session.playing && first.visible, "pause")
    bar.vertical = true
    check(first.implicitWidth === 28 && !label.text.includes("Artist"), "vertical icon")
    service.players = []
    check(!first.visible && !second.implicitHeight, "removal")
    const legacy = {id:bar.pluginId,extra:"kept",bar:{wheelAction:"none",extra:9},
      playback:{seekStepSeconds:17},appearance:{preset:"native"}}
    facade.barConfig={layout:{left:[legacy]}}
    check(service.update("bar","middleAction","next") && service.update("appearance","motion",false),
      "upgrade old inline preferences")
    const saved=JSON.parse(JSON.stringify(facade.barConfig))
    const old = service
    service = null
    old.destroy()
    check(!first.mediaService && !second.mediaService, "detachment")
    facade.barConfig=saved
    service=load("Service.qml",null,{shell:facade})
    check(service.entry.extra==="kept" && service.entry.bar.extra===9 && service.prefs.bar.middleAction==="next"
      && service.prefs.bar.wheelAction==="none" && service.prefs.playback.seekStepSeconds===17
      && !service.prefs.appearance.motion && service.prefs.appearance.preset==="native",
      "restart preserves unknown fields, existing choices and new preferences")
  }
}

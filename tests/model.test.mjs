import test from "node:test"
import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { runInNewContext } from "node:vm"

const model = {}
runInNewContext(readFileSync(new URL("../media/SessionModel.js", import.meta.url), "utf8"), model)
const snapshot = (...players) => model.snapshot(players, "Playing", "Paused")
const a = { dbusName: "org.mpris.MediaPlayer2.a", identity: "A", playbackState: "Playing" }
const b = { ...a, dbusName: "org.mpris.MediaPlayer2.b", identity: "B", trackTitle: "Track" }

test("empty, stopped, incomplete and proxy sessions stay hidden", () => {
  assert.equal(snapshot(null, {}, { ...a, playbackState: "Stopped" },
    { ...a, identity: " " }, { ...a, desktopEntry: "playerctld" },
    { ...a, dbusName: "org.mpris.MediaPlayer2.playerctld" }).length, 0)
})
test("playing wins, equivalent players sort independently of titles and discovery order", () => {
  assert.equal(snapshot(b, a)[0].label, "A")
  assert.equal(snapshot({ ...a, trackTitle: "Z" }, b)[0].label, "Z")
  assert.equal(snapshot({ ...a, playbackState: "Paused" }, b)[0].label, "Track")
})
test("bounded single-line plain text preserves international names", () => {
  assert.equal(snapshot({ ...a, trackTitle: "  <img>\n\u202eTrack", trackArtist: "სცენა" })[0].label,
    "სცენა — <img> Track")
  assert.equal(model.clean("x".repeat(100000)).length, 512)
  assert.equal(model.clean({}), "")
})
test("truncation counts code points and never splits an emoji", () => {
  assert.equal(model.truncate("a".repeat(255) + "🎵b", 256), "a".repeat(255) + "🎵")
  assert.equal(model.truncate("a" + "🎵".repeat(300), 256), "a" + "🎵".repeat(255))
  assert.equal(model.truncate("🎵", 256), "🎵")
  assert.equal(model.clean("a".repeat(511) + "🎵b"), "a".repeat(511) + "🎵")
  assert.ok(model.clean("a" + "🎵".repeat(100000)).isWellFormed())
  // The store cannot load in Node, so check that it uses the shared helper.
  const store = readFileSync(new URL("../HistoryStore.qml", import.meta.url), "utf8")
  for (const field of ["title", "artist"]) assert.ok(store.includes(`${field}: Model.truncate(r.${field}, 256)`))
})
test("IPC includes counts only", () => {
  const sessions = snapshot(a, { ...b, playbackState: "Paused" })
  assert.equal(JSON.stringify(model.summary(3, sessions)), '{"discovered":3,"playing":1,"paused":1}')
})

const palette = {}
runInNewContext(readFileSync(new URL("../ui/Palette.js", import.meta.url), "utf8"), palette)
test("album accents prefer a readable hue over monochrome borders", () => {
  const background = {r:0.04, g:0.08, b:0.06}
  const gold = {r:1, g:0.78, b:0.23, a:1}
  const color = palette.accent([{r:0,g:0,b:0,a:1}, {r:1,g:1,b:1,a:1}, gold], background)
  assert.equal(color.r, gold.r)
  assert.equal(color.b, gold.b)
  assert.ok(palette.contrast(color, palette.blend(background, color, 0.24)) >= 4.5)
  assert.equal(palette.accent([{...gold,a:0.1}], background), null)
  assert.equal(palette.accent([], background), null)
})

test("light and dark artwork stay readable on the base panel across theme changes", () => {
  for (let n=0; n<=100; ++n) {
    const bg = {r:n/100, g:n/100, b:n/100}
    for (const c of [{r:0,g:0,b:0}, {r:1,g:1,b:1}, {r:0.5,g:0.05,b:0.3}]) {
      const color = palette.accent([{...c,a:1}], bg)
      assert.ok(palette.contrast(color, bg) >= 4.5)
    }
  }
})

test("header ink keeps its contrast above the estimated artwork wash", () => {
  for (const gray of [0.12,0.97]) {
    const bg={r:gray,g:gray,b:gray}
    for (const c of [{r:1,g:0,b:0.25},{r:0.5,g:0.5,b:0.5},{r:1,g:1,b:0},{r:0,g:0,b:0},{r:1,g:1,b:1}]) {
      const accent=palette.accent([{...c,a:1}],bg)
      const surface=palette.blend(bg,accent,gray<0.5?0.36:0.24)
      assert.ok(palette.contrast(palette.headerInk(accent,surface,1),surface)>=4.5)
    }
  }
})

test("bar formatting keeps browser channel names out of the title", () => {
  const song = {artist:"White Lies", title:"Big TV", source:"Spotify"}
  assert.equal(model.barTitle(song, {}), "Big TV")
  assert.equal(model.barTitle(song, {trackFormat:"artistTitle"}), "White Lies — Big TV")
  assert.equal(model.barTitle(song, {trackFormat:"artistOnly"}), "White Lies")
  assert.equal(model.barTitle({...song, artist:""}, {trackFormat:"artistOnly"}), "Big TV")
  for (const trackFormat of ["trackTitle", "artistTitle", "artistOnly"]) {
    assert.equal(model.barTitle({...song, browser:true}, {trackFormat}), "Big TV")
  }
  assert.equal(model.barTitle({title:"🎵猫abc"}, {maxChars:2}), "🎵猫…")
  assert.equal(model.barTitle(song, {maxChars:6}), "Big TV")
})

import test from "node:test"
import assert from "node:assert/strict"
import {readFileSync} from "node:fs"
import {runInNewContext} from "node:vm"

function load(path) {
  const api = {}
  runInNewContext(readFileSync(new URL("../" + path + ".js", import.meta.url), "utf8"), api)
  return api
}
const arb = load("policy/Arbitration")
const engine = load("policy/Interruptions")
const settings = load("settings/Settings")
const model = load("media/SessionModel")
const a = {id:1, name:"a", app:"spotify", track:1, playing:true, priority:0, canPlay:true, canPause:true}
const b = {...a, id:2, app:"vlc", name:"b"}
const c = {...a, id:3, app:"mpv", name:"c"}
const web = {...b, browser:true}
const pause = r => ({...r, playing:false})
function simulator(overrides = {}) {
  let state = engine.initial()
  const config = {mode:"resume", resumeDelayMs:1500, browserTrigger:"explicit", excludedApplications:[], ...overrides}
  return (now, rows, expected = "", manual, route = "headphones") => {
    const next = engine.advance(state, rows, now, config, route, manual)
    assert.equal(next.actions.map(e => e.kind + e.id).join(","), expected, "at " + now)
    state = next.state
    return state
  }
}
function interrupted(overrides) {
  const step = simulator(overrides)
  step(0,[a])
  step(10,[a,b])
  step(610,[a,b],"pause1")
  step(650,[pause(a),b])
  return step
}
test("pin survives new playback but not instance replacement", () => {
  let s = arb.decide(arb.initial(),[a],0,{kind:"pin",id:1},30000)
  s = arb.decide(s,[pause(a),b],60000)
  assert.equal(s.selected,1)
  s = arb.decide(s,[{...a,id:5},b],60001)
  assert.equal(s.pinned,0)
  assert.equal(s.selected,2)
})
test("incumbency and meaningful selection outrank metadata", () => {
  let s = arb.decide(arb.initial(),[b,a],0)
  assert.equal(s.selected,1)
  s = arb.decide(s,[b,a],3000,{kind:"select",id:2},30000)
  assert.equal(arb.decide(s,[a,pause(b)],32999).selected,2)
  assert.equal(arb.decide(s,[a,pause(b)],33000).selected,1)
  assert.equal(arb.decide(s,[a,{...b,title:"Ad"}],34000).selected,2)
})
test("higher priority browser must stabilize before taking control", () => {
  const rows = [a,{...web,priority:1}]
  let s = arb.decide(arb.initial(),[a],0)
  s = arb.decide(s,rows,2000)
  assert.equal(arb.decide(s,rows,3499).selected,1)
  assert.equal(arb.decide(s,rows,3500).selected,2)
})
test("startup, disabled, transient activity, browser autoplay and exclusions", () => {
  for (const config of [{mode:"disabled"},{excludedApplications:["spotify"]},{}]) {
    const step = simulator(config)
    step(0,[a,b]); step(2000,[a]); step(2100,[a,b]); step(2200,[a])
    step(2500,[a,web]); step(6000,[a,web])
  }
})
test("sustained browser opt-in and explicit handoff follow the same delay", () => {
  for (const optIn of [true,false]) {
    const step = simulator({browserTrigger:optIn ? "sustained" : "explicit"})
    step(0,[a])
    step(5,[a,web],"",optIn ? null : {kind:"handoff",id:2})
    step(1504,[a,web]); step(1505,[a,web],"pause1")
  }
})
test("one restore after confirmation and grace, with no echo", () => {
  const step = interrupted()
  step(700,[pause(a)]); step(2199,[pause(a)]); step(2200,[pause(a)],"play1")
  step(2230,[a]); step(4500,[a])
})
test("no resume on manual override, track replacement, restart, lock, route change or pause-only", () => {
  for (const kind of ["manual","track","restart","lock","route","pause"]) {
    const step = interrupted({mode:kind === "pause" ? "pause" : "resume"})
    const row = pause({...a,track:kind === "track" ? 9 : 1,id:kind === "restart" ? 9 : 1})
    const route = kind === "lock" ? "" : kind === "route" ? "speakers" : "headphones"
    step(710,[row],"",kind === "manual" ? {id:1,kind:"override"} : null,route)
    step(2500,[row],"",null,route)
  }
})
test("nested native interruptions unwind once per episode", () => {
  const step = interrupted()
  step(700,[pause(a),b,c]); step(1300,[pause(a),b,c],"pause2")
  step(1350,[pause(a),pause(b),c]); step(1500,[pause(a),pause(b)])
  step(3000,[pause(a),pause(b)],"play2")
  step(3010,[pause(a),b]); step(4000,[pause(a)]); step(5500,[pause(a)],"play1")
})
test("unacknowledged pause and manual restarts never grant ownership", () => {
  const step = simulator()
  step(0,[a]); step(10,[a,b]); step(610,[a,b],"pause1"); step(2111,[a,b])
  step(2200,[pause(a)]); step(5000,[pause(a)])
  const manual = interrupted()
  manual(670,[a,b]); manual(720,[a]); manual(3000,[a])
})
test("manual action on a pending victim invalidates a later pause", () => {
  const step = simulator()
  step(0,[a]); step(10,[a,b]); step(200,[a,b],"",{kind:"override",id:1}); step(610,[a,b])
})
test("malformed and future settings fail closed", () => {
  for (const raw of [null, 3, {schema:2,privacy:{historyPolicy:"record",historyEnabled:true,remoteArtwork:true}},
    {privacy:{historyPolicy:"never",historyEnabled:true},interruption:{mode:"duck"}}]) {
    const prefs = settings.validate(raw)
    assert.equal(prefs.privacy.historyEnabled,false)
    assert.equal(prefs.privacy.remoteArtwork,false)
    assert.equal(prefs.interruption.mode,"disabled")
  }
  assert.equal(settings.validate({bar:{maxWidth:999}}).bar.maxWidth,480)
})
test("geometry degrades and time labels handle live/long sessions", () => {
  assert.equal(model.mode("full",400,true),"icon")
  assert.equal(model.mode("title",260,false),"title")
  assert.equal(model.mode("title",125,false),"title")
  assert.equal(model.mode("title",400,true),"icon")
  assert.equal(settings.validate({bar:{mode:"title"}}).bar.mode,"title")
  assert.equal(settings.validate({}).bar.textOpacity,100)
  assert.equal(settings.validate({bar:{textOpacity:5}}).bar.textOpacity,40)
  assert.equal(settings.validate({bar:{textOpacity:"x"}}).bar.textOpacity,100)
  assert.equal(model.mode("disc",400,true),"disc")
  assert.equal(model.mode("disc",40,false),"disc")
  assert.equal(settings.validate({bar:{mode:"disc"}}).bar.mode,"disc")
  assert.equal(model.mode("adaptive",125,false),"compact")
  assert.equal(model.mode("adaptive",210,false),"artwork")
  assert.equal(model.mode("adaptive",260,false),"full")
  assert.equal(model.clock(3601),"1:00:01")
  assert.equal(model.duration({lengthSupported:true,positionSupported:true,length:Infinity}),0)
})
test("ambiguous streams and reused node IDs do not establish identity", () => {
  const matcher = load("policy/StreamMatching")
  const stream = {id:4, node:{}, serial:9, appId:"spotify"}
  assert.equal(matcher.association(stream,[stream],[a]),1)
  assert.equal(matcher.association(stream,[stream,stream],[a]),null)
  assert.equal(matcher.association(stream,[stream],[a,a]),null)
  assert.equal(matcher.association(stream,[stream],[{...a,browser:true}]),null)
  assert.equal(matcher.sameStream(stream,{...stream,node:{}}),false)
  assert.equal(matcher.sameStream(stream,{...stream,serial:10}),false)
  const missing = {...stream, serial:undefined}
  assert.equal(matcher.sameStream(missing,missing),false)
})
test("lost acknowledgements, late timers and pauses during stabilization cannot restore", () => {
  const late = interrupted()
  late(800,[pause(a)])
  late(33000,[pause(a)])
  const stopped = simulator()
  stopped(0,[a])
  stopped(10,[a,b])
  stopped(50,[pause(a),b])
  stopped(70,[a,b])
  stopped(610,[a,b])
})
test("explicit browser start, disabled browser autoplay and metadata-only changes", () => {
  const step = simulator()
  step(0,[a,pause(web)])
  step(5,[a,pause(web)],"",{id:2,kind:"play"})
  step(80,[a,web])
  step(1580,[a,web],"pause1")
  step(1600,[pause(a),web])
  step(1900,[pause(a),{...web,track:3}])
})
test("a new explicit handoff supersedes pending automatic and explicit leaders", () => {
  const step = simulator()
  step(0,[a])
  step(10,[a,b])
  step(30,[a,b],"",{kind:"handoff",id:1})
  step(45,[a,b],"",{kind:"handoff",id:2})
  step(610,[a,b])
  step(630,[a,b])
  step(645,[a,b],"pause1")
})
test("explicit handoff overrides priority even while an automatic proposal is pending", () => {
  const step = simulator()
  const high = {...c,priority:5}
  step(0,[a,high])
  step(10,[a,b,high])
  step(20,[a,b,high],"",{kind:"handoff",id:2})
  step(620,[a,b,high],"pause1,pause3")
})

test("explicit pair transfer waits for the same destination, never a replacement", () => {
  const h = load("policy/Handoff")
  const job = h.begin(a, pause(b), 10, "headphones", 0)
  const status = (rows, time=100, route="headphones", selected=1, pinned=0) =>
    h.check(job, rows, time, route, selected, pinned)
  assert.equal(status([a,pause(b),c]),"wait")
  assert.equal(status([a,b,c]),"pause")
  for (const rows of [[a,c],[b],[pause(a),b],[a,{...b,track:2}],[{...a,canPause:false},b]])
    assert.equal(status(rows),"cancel")
  assert.equal(status([a,b],2010),"cancel")
  assert.equal(status([a,b],50,"speakers"),"cancel")
  assert.equal(status([a,b],50,"headphones",1,1),"cancel")
  assert.equal(h.begin(a,{...pause(b),canPlay:false},10,"out",0),null)
})

test("manual follow and old settings survive reload", () => {
  const raw = {bar:{primaryAction:"playPause",wheelAction:"none"},playback:{seekStepSeconds:17,follow:false}}
  const prefs = settings.validate(JSON.parse(JSON.stringify(raw)))
  assert.equal(prefs.bar.primaryAction,"playPause")
  assert.equal(prefs.bar.wheelAction,"none")
  assert.equal(prefs.playback.seekStepSeconds,17)
  let s = arb.decide(arb.initial(),[a],0,null,0,false)
  for (const t of [100,3000]) s = arb.decide(s,[pause(a),b],t,null,0,prefs.playback.follow)
  assert.equal(s.selected,a.id)
  assert.equal(arb.decide(s,[pause(a),b],4000,null,0,true).selected,b.id)
})

test("row override preserves another claim and suppresses the delayed start", () => {
  const step = interrupted()
  step(700,[pause(a),b,pause(c)],"",{kind:"row",id:3})
  step(800,[pause(a),b,c])
  step(1500,[pause(a),b,c])
  step(1600,[pause(a),pause(b),pause(c)])
  step(3200,[pause(a),pause(b),pause(c)],"play1")
})

test("handoff must observe the requested pause, retaining both identities", () => {
  const h=load("policy/Handoff")
  const job={...h.begin(a,pause(b),10,"out",0),pausing:true}
  const check=(rows,time=100)=>h.check(job,rows,time,"out",1,0)
  assert.equal(check([a,b]),"wait")
  assert.equal(check([pause(a),b]),"complete")
  assert.equal(check([a,b],2010),"cancel")
  for (const rows of [[a,pause(b)], [a,c], [a,{...b,track:5}], [{...a,canPause:false},b]])
    assert.equal(check(rows),"cancel")
})

test("duplicate stream numbers survive reorder, removal and ID reuse", () => {
  const m=load("policy/StreamMatching")
  const x={id:2,serial:10,node:{},label:"Long application"}
  const y={...x,id:3,serial:11,node:{}}
  const z={...x,serial:12,node:{}}
  const old=m.numbered([x,y],[])
  assert.ok(old.every(r=>r.duplicate))
  const kept=m.numbered([y],old)
  assert.equal(kept[0].duplicate,false)
  const current=m.numbered([z,y],kept)
  assert.equal(current[1].number,old[1].number)
  assert.notEqual(current[0].number,current[1].number)
  assert.ok(!m.sameStream(old[0],current[0]))
})

test("manual transfer isolates the pair and cannot mutate the prior ledger", () => {
  const old=engine.initial()
  old.claims={1:{track:10},2:{track:20},3:{track:30}}
  old.pending={4:{victims:[{id:1},{id:2},{id:3}]}}
  old.expectPlay={1:{},3:{expiry:1000}}
  const next=engine.isolatePair(old,{from:1,to:2},0)
  assert.deepEqual(Object.keys(next.claims),["3"])
  assert.equal(next.pending[4].victims.length,1)
  assert.equal(next.pending[4].victims[0].id,3)
  assert.equal(old.pending[4].victims.length,3)
  assert.equal(next.expectPlay[2].row,true)
  assert.equal(next.expectPlay[3].expiry,1000)
})

test("Fusion shows music covers whole and video thumbnails as a banner", () => {
  assert.equal(model.banner("auto",true,1,"Album"),false)
  assert.equal(model.banner("auto",true,1,""),false)
  assert.equal(model.banner("auto",true,16/9,""),true)
  assert.equal(model.banner("auto",false,1,"Album"),false)
  assert.equal(model.banner("auto",false,1,""),true)
  assert.equal(model.banner("tile",true,16/9,""),false)
  assert.equal(model.banner("banner",true,1,"Album"),true)
})

test("a full history queue drops writes but never deletions", () => {
  const history = load("policy/HistoryQueue")
  let queue = []
  for (let n=0; n<64; ++n) queue = history.add(queue,{operation:"append",n})
  assert.equal(queue.length,64)
  for (const operation of ["append","read"]) assert.equal(history.add(queue,{operation}),null)
  const removed = history.add(queue,{operation:"remove",remove:"vlc"})
  assert.equal(removed.length,65)
  assert.equal(removed[64].remove,"vlc")
  assert.equal(history.add(removed,{operation:"remove",remove:"mpv"}).length,66)
  const cleared = history.add(removed,{operation:"clear"})
  assert.equal(cleared.length,1)
  assert.equal(cleared[0].operation,"clear")
})

test("bar text preferences preserve defaults and bound character limits", () => {
  const bar = settings.validate({bar:{trackFormat:"bad", textAlign:"bad", maxChars:-2}}).bar
  assert.equal(bar.trackFormat, "trackTitle")
  assert.equal(bar.textAlign, "center")
  assert.equal(bar.boldTitle, true)
  assert.equal(bar.maxChars, 0)
  assert.equal(settings.validate({bar:{maxChars:500}}).bar.maxChars, 100)
})

// Also exercised directly in Node. Keep Qt objects out of returned records.
function clean(value) {
  if (typeof value !== "string") return ""
  return truncate(value, 512)
    .replace(/[\u0000-\u001f\u007f-\u009f\u2028\u2029\u202a-\u202e\u2066-\u2069]/g, " ")
    .replace(/\s+/g, " ").trim()
}

// Count code points so that a limit never splits an emoji. A code point is at
// most two units, so the first slice bounds the work without losing any.
function truncate(text, limit) {
  return Array.from(text.slice(0, limit * 2)).slice(0, limit).join("")
}

function snapshot(players, playing, paused) {
  const sessions = []
  for (let index = 0; index < players.length; index++) {
    const player = players[index]
    if (!player || !player.dbusName) continue
    if (/^org\.mpris\.MediaPlayer2\.playerctld(?:\.|$)/i.test(player.dbusName)
        || player.desktopEntry === "playerctld") continue

    const active = player.playbackState === playing
    if (!active && player.playbackState !== paused) continue

    const title = clean(player.trackTitle)
    const artist = clean(player.trackArtist)
    const source = clean(player.identity) || clean(player.desktopEntry)
    const label = [artist, title].filter(Boolean).join(" — ") || source
    if (!label) continue
    sessions.push({
      index, name: player.dbusName, playing: active, title, artist, source, label,
      album: clean(player.trackAlbum), track: player.uniqueId
    })
  }

  // A display order only. No control or restoration may use a bus name as
  // proof of instance identity. Title updates must never reorder the bar.
  return sessions.sort((a, b) => {
    if (a.playing !== b.playing) return a.playing ? -1 : 1
    return a.name < b.name ? -1 : a.name > b.name ? 1 : 0
  })
}

// Keep the full session label for tooltips and accessibility. Browser artists
// are often channel names, so only apply artist formats to other players.
function barTitle(row, prefs) {
  if (!row) return ""
  let text = row.title || (row.browser ? "" : row.artist) || row.source || ""
  if (!row.browser && row.artist) {
    if (prefs.trackFormat === "artistOnly") text = row.artist
    if (prefs.trackFormat === "artistTitle" && row.title) text = row.artist + " — " + row.title
  }
  if (!prefs.maxChars) return text
  const chars = Array.from(text)
  return chars.length > prefs.maxChars ? chars.slice(0, prefs.maxChars).join("").trim() + "…" : text
}

function summary(discovered, sessions) {
  const playing = sessions.filter(session => session.playing).length
  return { discovered, playing, paused: sessions.length - playing }
}

function duration(player) {
  return player && player.lengthSupported && player.positionSupported
    && Number.isFinite(player.length) && player.length > 0 ? player.length : 0
}

function allowed(player, action) {
  if (!player || !player.canControl) return false
  switch (action) {
    case "play": return !!player.canPlay
    case "pause": return !!player.canPause
    case "raise": return !!player.canRaise
    case "previous": return !!player.canGoPrevious
    case "next": return !!player.canGoNext
    case "playPause": return !!player.canTogglePlaying
    case "shuffle": return !!player.shuffleSupported
    case "repeat": return !!player.loopSupported
    case "seek": return !!player.canSeek && duration(player) > 0 && player.uniqueId != null
    default: return false
  }
}

function clock(seconds) {
  const whole = Number.isFinite(seconds) ? Math.max(0, Math.floor(seconds)) : 0
  const minutes = Math.floor(whole / 60)
  const pad = n => (n < 10 ? "0" : "") + n
  return (minutes >= 60 ? Math.floor(minutes / 60) + ":" + pad(minutes % 60) : minutes)
    + ":" + pad(whole % 60)
}

// Width is the conservative screen budget in logical, unscaled theme units.
function mode(requested, width, vertical) {
  // The disc is the widget's whole width, so no budget applies to it.
  if (requested === "disc") return "disc"
  if (vertical || width < 88 || requested === "icon") return "icon"
  if (requested === "title") return "title"
  if (width < 150 || requested === "compact") return "compact"
  if (width < 226 || requested === "artwork") return "artwork"
  return "full"
}

// Fusion shows wide video thumbnails as a banner and album covers whole.
// Before a cover loads, an album name is the best sign of music.
function banner(layout, ready, aspect, album) {
  if (layout !== "auto") return layout === "banner"
  return ready ? aspect >= 1.3 : !album
}

function application(player) {
  const bus = player.dbusName.replace(/^org\.mpris\.MediaPlayer2\./i, "")
  const app = (clean(player.desktopEntry) || bus.split(".")[0]).toLowerCase()
  return /^[a-z0-9][a-z0-9._-]{0,127}$/.test(app) ? app : "unknown"
}

function browser(player) {
  return /chrom(e|ium)|brave|firefox|browser|vivaldi|opera|edge|librewolf|waterfox|zen-browser|youtube|floorp|epiphany|thorium/i
    .test([player.dbusName, clean(player.desktopEntry), clean(player.identity)].join(" "))
}

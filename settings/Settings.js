function choice(value, options) {
  return options.includes(value) ? value : options[0]
}
function bounded(value, fallback, lo, hi) {
  return Number.isFinite(value) ? Math.min(hi, Math.max(lo, Math.round(value))) : fallback
}
function list(value) {
  return Array.isArray(value) ? value.filter(v => typeof v === "string" && v.length <= 128).slice(0, 128) : []
}
function geometry(raw) {
  return {
    mode: choice(raw?.mode, ["adaptive", "icon", "disc", "title", "compact", "artwork", "full"]),
    maxWidth: bounded(raw?.maxWidth, 260, 32, 480)
  }
}
function validate(raw) {
  const future = raw?.schema != null && raw.schema !== 1
  const s = future ? {} : raw || {}
  const priority = {}
  for (const k of Object.keys(s.priority?.applications || {}).slice(0, 128)) {
    if (/^[a-z0-9][a-z0-9._-]{0,127}$/.test(k))
      priority[k] = bounded(s.priority.applications[k], 0, -10, 10)
  }
  const overrides = {}
  for (const k of Object.keys(s.bar?.monitorOverrides || {}).slice(0, 32)) {
    if (/^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$/.test(k))
      overrides[k] = geometry(s.bar.monitorOverrides[k])
  }
  const policy = choice(s.privacy?.historyPolicy, ["ask", "record", "never"])
  return {
    schema: 1, future,
    appearance: {
      motion: s.appearance?.motion !== false,
      themeMode: choice(s.appearance?.themeMode, ["system", "light", "dark"]),
      preset: choice(s.appearance?.preset, ["fusion", "native", "minimal"]),
      coverLayout: choice(s.appearance?.coverLayout, ["auto", "tile", "banner"]),
      colorMode: choice(s.appearance?.colorMode, ["theme", "dynamic"]),
      artworkAccent: s.appearance?.artworkAccent === true,
      artworkPolicy: choice(s.appearance?.artworkPolicy, ["local-safe", "off", "spotify"])
    },
    bar: Object.assign(geometry(s.bar), {
      monitorOverrides: overrides, showPaused: s.bar?.showPaused !== false,
      wheelAction: choice(s.bar?.wheelAction, ["track", "none", "volume"]),
      middleAction: choice(s.bar?.middleAction, ["mute", "next"]),
      compactBar: s.bar?.compactBar === true,
      trackFormat: choice(s.bar?.trackFormat, ["trackTitle", "artistTitle", "artistOnly"]),
      textAlign: choice(s.bar?.textAlign, ["center", "left", "right", "fitContent"]),
      maxChars: bounded(s.bar?.maxChars, 0, 0, 100),
      boldTitle: s.bar?.boldTitle !== false,
      textOpacity: bounded(s.bar?.textOpacity, 100, 40, 100),
      primaryAction: choice(s.bar?.primaryAction, ["auto", "playPause", "panel"])
    }),
    playback: {
      follow: s.playback?.follow !== false,
      remaining: s.playback?.remaining !== false,
      swipe: s.playback?.swipe !== false,
      seekStepSeconds: bounded(s.playback?.seekStepSeconds, 10, 1, 60),
      selectionProtectionSeconds: bounded(s.playback?.selectionProtectionSeconds, 30, 0, 300)
    },
    priority: { applications: priority, excludedApplications: list(s.priority?.excludedApplications) },
    interruption: {
      mode: choice(s.interruption?.mode, ["disabled", "pause", "resume"]),
      browserTrigger: choice(s.interruption?.browserTrigger, ["explicit", "sustained"]),
      resumeDelayMs: bounded(s.interruption?.resumeDelayMs, 1500, 1000, 10000),
      excludedApplications: list(s.interruption?.excludedApplications)
    },
    audio: { showMixer: s.audio?.showMixer !== false },
    privacy: {
      historyPolicy: policy, historyEnabled: policy === "record" && s.privacy?.historyEnabled === true,
      historyScope: choice(s.privacy?.historyScope, ["session", "local"]),
      retentionDays: bounded(s.privacy?.retentionDays, 14, 1, 90),
      excludeBrowsers: s.privacy?.excludeBrowsers !== false,
      excludedApplications: list(s.privacy?.excludedApplications),
      // Earlier builds could write a revocation to the appearance group.
      remoteArtwork: s.privacy?.remoteArtwork === true && s.appearance?.remoteArtwork !== false
    }
  }
}

# Verification and release checklist

## Reproduce locally

Run from the root on an Omarchy development machine. The integration scripts
use temporary runtime directories. They never install Rubato. Do not run
the internal QML or Python fixtures directly against a desktop bus.

```sh
node --test tests/*.test.mjs
/usr/bin/python3 -B tests/private_io_test.py
bash tests/lint.sh
bash tests/smoke.sh
bash tests/smoke.sh --mpris
bash tests/smoke.sh --focus
bash tests/smoke.sh --history
bash tests/smoke.sh --audio
bash tests/smoke.sh --disk
bash tests/smoke.sh --panel "" regression
bash tests/smoke.sh --panel "" hotplug
bash tests/smoke.sh --panel "" profile
bash tests/smoke.sh --host /tmp/rubato-host.png
bash tests/smoke.sh --host "" fractional
bash tests/smoke.sh --host "" controls
bash tests/smoke.sh --panel /tmp/rubato.png preview
bash tests/smoke.sh --panel /tmp/rubato-cover.png art
bash tests/smoke.sh --panel /tmp/rubato-dual.png dual
bash tests/smoke.sh --panel /tmp/rubato-players.png players-small
bash tests/smoke.sh --panel /tmp/rubato-gestures.png gestures
bash tests/smoke.sh --live
bash tests/smoke.sh --benchmark 30
```

- The fractional host test clicks loaded artwork at 1×, 1.25×, 1.6×, 2× and
  back at 1× on a private 1920×1080 output. It uses Mesa software OpenGL
  so Qt Quick runs the cover masks and effects.
- Node exercises the QML JavaScript source, dispatch guards, arbitration,
  nested interruptions, malformed preferences and the package structure.
- Python uses generated images and temporary private state. The image test
  needs PyGObject and a working GdkPixbuf backend.
- Lint resolves the installed shell's modules through a temporary import
  directory. The generic QObject members of host facades and dynamic
  Loader items are checked at runtime. The script also runs
  `omarchy plugin validate .`.
- The default smoke test checks the shared service, two widget instances,
  playback, scrubber, settings pages, vertical layout and cleanup.
- The gestures scenario uses QtTest input on a private Sway surface for
  swipe, position updates during a drag, replacement during seek, wheel,
  middle click, keyboard focus, help and Escape. The default test also
  re-creates the service with serialized in-memory settings.
- The MPRIS fixture uses dbus-python and GLib on an isolated session bus.
  It verifies target selection, pinning, a single toggle and a seek to
  30 seconds at the protocol boundary.
- Focus mode uses two MPRIS fixtures and two null PipeWire sinks. It checks
  the exact D-Bus call sequence for one pause and resume cycle followed by
  another interruption with a default output change. The second cycle must
  leave both players paused. This simulates a sink switch, not a physical
  jack disconnect on a single sink.
- History mode takes about 36 seconds. It waits through the real 30-second
  recording threshold, checks browser exclusion and metadata changes, then
  clears history while a helper write is in flight. The test checks that
  stale rows stay hidden and the temporary history file is gone.
- Audio mode uses pw-cli and pw-dump to create and inspect three disconnected
  nodes. Two playback streams have identical labels. Only the selected node
  may change volume and mute. The other playback stream and the capture
  stream must retain their original properties.
  It also checks unmute at external zero and 70%, muted edits, rapid toggles
  and stale writes after replacing a fourth disposable node.
- Disk mode runs two separate Quickshell processes against a temporary
  FileView-backed settings facade. The installed host's disk writer still
  requires a separate desktop check.
- Regression mode uses a private sink, three fictional players, QtTest events
  and delayed state changes to check playback ownership, both transfer
  acknowledgements, modifier handling, focus and stale gesture cancellation.
- Hotplug requires swaymsg and /usr/bin/wtype. The latter provides a keyboard
  seat without sending keys. The test disables and re-enables one output on
  the temporary compositor's private IPC socket and rebuilds its bar fixture.
- Host mode runs installed plugins/bar/Bar.qml, services/BarWidgetRegistry.qml
  and services/PluginShellApi.qml in headless Sway with a temporary home.
  It checks clock stability with a fixed center fixture, popup loading on
  all four edges, settings published one write late, lock, removal while open, re-registration and empty
  collapse. Settings IPC must recover an excluded last player and dismiss
  an active mixer. The host callbacks and settings storage are in memory.
- The panel test requires Sway, grim and a headless wlroots backend.
  It opens the native layer-shell panel, tests temporary history storage
  with fictional data and exercises 500 open/close calls in small batches.
  The dual scenario uses logical scale 1.5 and 1.0 and checks panel handoff.
  The art scenario generates a local PNG in a temporary home, checks the
  sanitized thumbnail and dynamic accent, then disables artwork and deletes
  cached files. Use wide for 16:9 artwork or rounded for an OpenGL mask
  check with Mesa software rendering. The standard Qt software renderer
  displays the image without a mask.
  Prefix a page with shot- to capture documentation images, for example
  `--panel /tmp/player.png shot-player`. Pages include player, players and
  any settings page. A fourth argument selects a style. These use a fictional
  library, tests/cover.png and Mesa software rendering. Set RUBATO_THEME to
  a stock Omarchy theme name to change the colors; the default is jade-horse.
  The photos in the images are CC0, from Wikimedia Commons: Lofoten by
  Johannes Groll, and a Schmidt synthesizer by Klaus P. Rausch, recolored.
  Other screenshot arguments include native, minimal, settings, privacy,
  interruption and mixer. Missing Hyprland and desktop portal messages are
  expected in isolation. QML warnings and errors fail the run.
- Live mode observes the actual session's MPRIS counts without controlling
  players. It does not exercise the installed bar or edit shell.json.
- GitHub Actions runs the portable checks and a pinned host validator and
  marketplace checker. The latter requires the adjacent checkout prepared
  by CI. It does not publish a listing or confer marketplace verification.

### Optional online artwork test

Run `bash tests/smoke.sh --panel "" spotify` explicitly to test a fixed
public Spotify image in the isolated panel. This contacts i.scdn.co and
uses a temporary cache. It reads no personal player metadata and changes
no live settings. The normal test suite does not request remote covers.

With Spotify and Chrome or Chromium active or paused, run
`bash tests/smoke.sh --live-covers` to check both live images. This
explicitly permits a Spotify CDN fetch for the current cover. The test
uses a temporary cache and in-memory preferences. It switches the test
service between the two sessions and requires Qt to load each thumbnail
in the offscreen panel and both bar widgets. It sends no playback commands.

## Performance

The profile scenario takes about four minutes and uses two headless Sway
outputs with the software Qt renderer. It records shell CPU ticks, elapsed
seconds, RSS and PSS in KiB. The stages include a minute without players,
closed and open playback, local cover changes, 100 complete panel cycles,
60 rapid toggles and recovery. Each complete cycle waits 400 ms per edge
and checks the actual reveal endpoint and unmapped window. The faster
500-call smoke scenario checks reentrancy only. Neither measures physical
GPU frame times or helper process memory.

The shorter --benchmark probe uses an offscreen shell, a private session bus and a private
PipeWire server. Run alone. It compares a host using native shell modules
with that host plus the plugin and two widgets. It reads CPU ticks from
/proc and proportional memory from smaps_rollup. A single 30-second sample
during development returned 32,258 KiB baseline and 41,152 KiB with Rubato
(+8.69 MiB), with 0.000% and 0.033% CPU respectively. An earlier six-second
comparison with an almost empty host added 14.15 MiB. These short probes
have different baselines and cannot establish real desktop performance.

For release, repeat five ten-minute samples for an empty registry, paused
sessions and playing sessions. Target incremental CPU of 0.1%, 0.2% and
0.3% of one core respectively and at most 12 MiB PSS without artwork.
Measure the open panel separately, targeting 1% CPU and 24 MiB additional
steady PSS with artwork. Use Qt Quick profiling and event timestamps for
warm and cold first frames (100/200 ms p95), explicit switching (50 ms p95)
and 95% of animated frames inside the display interval. Compare memory
and listener counts before and after lifecycle tests. Report regressions.

## Manual checks before a release

The automated tests cannot cover these. Repeat them for each release.

- Check installation, update, disable, removal, shell reload and stock key
  coexistence in an actual disposable Omarchy login. Verify that settings
  round-trip through the real host, including recovery after exclusion.
- Check Spotify, Chromium, Firefox, VLC, mpv with MPRIS and a local music
  player. Exercise autoplay, muted playback, missing metadata, invalid
  durations, duplicate browser processes and changing tracks during seek.
- Test output switches, headphone disconnects, sleep, lock and conflicting
  manual controls. Confirm resume cancellation with real players and devices.
  Keep ducking unavailable until safe crash recovery is demonstrated.
- Check physical laptop and dual-display hotplug, all bar positions, clock
  alignment, RTL, large fonts, theme switching and keyboard accessibility.
- Review the optional helper, cache limits and HTTPS behavior with controlled
  public endpoints. Validate all release performance targets and compare
  everyday use with the built-in controller during a working week.
- Require a clean CI run and a security review of the changes before tagging.
  Submit the reviewed commit to the marketplace separately.

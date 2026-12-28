<p align="center">
  <img src="docs/logo.svg" width="112" alt="">
</p>

<h1 align="center">Rubato</h1>

<p align="center"><strong>A media controller and mixer for the Omarchy bar.</strong></p>

<p align="center">
  <img src="docs/demo.gif" width="860" alt="Rubato opens from the bar, turns Spotify down in the mixer, moves playback to a YouTube video in one click, then shows its three styles and follows five Omarchy themes">
</p>

Keep Spotify pinned while you browse, hand playback over to a video, or turn
down one application without touching the others.

- **Players.** Pick which player the bar controls. Pin a paused player to
  keep it there even when something else starts playing.
- **Hand off.** Move from music to a video in one click. Rubato pauses the
  music only after the video reports it's playing.
- **Mixer.** Adjust or mute individual PipeWire streams.
- **Smart interruption.** Pause background music when another player starts,
  and optionally resume it afterwards. Off by default.
- **Displays.** Use full controls at your desk and an icon on the laptop.
  Both bars control the same player.
- **Private.** No account, telemetry or browser extension. History and
  remote covers are off until you allow them.

### Three styles

![Fusion with an album cover, Fusion with a video banner, Native and Minimal](docs/styles.png)

All three use your Omarchy theme font and colors. Set **Colors** to Dynamic
to take the accent and a soft glow from the cover instead.

- **Fusion** is the default. Album covers sit beside the title, and wide
  video thumbnails run across the top of the panel. Progress and volume are
  segmented meters. You can choose one cover layout for everything.
- **Native** is the compact one. It looks like the rest of Omarchy, with
  corners that follow Hyprland's rounding.
- **Minimal** has a large centered cover, a thin progress line and a faint
  frame.

## Install

This command installs Rubato from the repository’s default branch.

```sh
omarchy plugin add https://github.com/nsumbadze/omarchy-rubato.git --enable
```

Choose a bar section when prompted. Rubato runs inside the Omarchy shell
alongside the built-in media service. It leaves your media keys alone.

Developed on Omarchy 4.6.1 with the built-in bar. Start a player that
exposes MPRIS, such as Spotify or VLC. Some players, including mpv, may
need their own MPRIS integration.

Playback and the mixer use the shell's existing modules. On Arch, local
history needs `python`. Covers also need `python-gobject` and `gdk-pixbuf2`.
No Spotify credentials, browser extension or playerctl daemon required.

## Use

**Click the cover in the bar** to open Rubato. With the icon, the turning
cover or the title-and-play-button size, click anywhere outside the play
button. The bar hides when there are no eligible players. You can still open
settings with `omarchy-shell rubato settings`.

| Gesture | Action |
| --- | --- |
| Click the title | Play or pause. In the icon and compact sizes, open or close the panel |
| Right-click | The opposite of a left click |
| Click the cover in the bar | Open or close the panel |
| Middle-click the bar widget | Mute the player, or skip to the next track if configured |
| Scroll over the widget | Change tracks by default, optionally adjust player volume or do nothing |
| Drag the timeline | Preview the position and seek on release |
| Click the right timestamp | Switch between time remaining and total duration |
| Click the cover in the panel | Open Appearance |
| Swipe the cover sideways | Previous or next track, when enabled |
| Click **…** | Open settings |

### Switch players

<p align="center">
  <img src="docs/players.png" width="420" alt="Players drawer with Spotify playing, a YouTube video paused in Chromium and a button to play Chromium and pause Spotify">
</p>

Open **Players**. Click a row to select it without changing playback.
The play or pause button beside a row controls just that player. Unpin
before switching.

To move from music to a tutorial in one click, choose **Play Chromium &
pause Spotify** in the example above. Rubato waits up to two seconds for
each player to confirm its part. If either step times out, check both
rows. Rubato won't retry the pause or automatically restart the music
after a manual handoff.

### Smart interruption

Choose pause only or automatic resume under **… → Smart interruption**. For a browser, start playback from Rubato or choose **Play
this instead** on a video that's already playing. Automatic triggering
after sustained browser playback is optional. Ads, autoplay and background
tabs can look the same as a video you started yourself.

**Keep paused** cancels all pending resumes. **Resume now** starts the
indicated player and cancels the rest. Changing the default output cancels
automatic resume. Some headphone switches and manual actions are invisible
to Rubato, so use pause only if unexpected speaker playback would be a
problem. Avoid running a second audio focus manager.

Automatic ducking is unavailable because a lowered stream volume can
persist after a shell crash.

## Keys

These work while the panel has focus. Press **?** for the shortcut guide.

| Key | Action |
| --- | --- |
| Tab / Shift+Tab, Space | Move focus and activate the focused button |
| K | Play or pause |
| Home / End | Jump to the start or end of the focused timeline |
| ← / →, Shift+← / Shift+→ | Seek, or change tracks with Shift |
| ↑ / ↓, M | Adjust or mute player volume when supported |
| Shift+M | Toggle Mixer when enabled |
| S, P | Toggle Players, pin or unpin |
| 1–9 | Select a player |
| Shift+1 / Shift+2 | Hand off to the first or second player |
| Esc, B | Go back, or dismiss the focused panel with B |

Player volume keys leave the system output alone. They stop increasing
volume at 100%. If a player is already above 100%, volume down reduces
it by five percentage points at a time.

## Settings

<p align="center">
  <img src="docs/settings.png" width="760" alt="The settings menu next to the Appearance page">
</p>

Open **…** and pick a page. Changes apply immediately.

- **Appearance.** Choose a style, theme and colors, and how Fusion shows
  covers. Light and Dark affect the panel alone. The bar always matches Omarchy.
- **Bar.** Choose what the bar shows and what the mouse does. **Cover only**
  turns the artwork in place, like a record, stops it while paused or when
  animations are off, and keeps the equalizer mark over a loaded cover. With no
  cover it turns the mark on a plain equalizer tile. **Title only** hides
  the cover and buttons. Under **Bar text**, choose the title, artist or both
  for non-browser players. Browsers keep the page or video title. Align the
  contents left, right or center, or choose **Fit content** to shrink the widget
  for short tracks. Set a character limit (only lengths that fit
  the current width are offered), adjust **Title opacity** or turn off
  **Bold title**. The full label stays available on hover. One display can
  have its own layout. The widget never takes more than a seventh of the
  display, and vertical bars use an icon unless you choose **Cover only**.
- **Playback.** Follow new playback or stay on your choice, set the seek
  step and show or hide the mixer.
- **Session priority.** Give a player priority or exclude an application.
- **Smart interruption.** Pause and resume rules.
- **History and privacy.** Off by default. Keep history until restart or opt
  into a private local file. Browsers are excluded by default. History stays
  on your machine.

### Covers

Click the cover or equalizer tile to see the current permission and retry
a failed load. Remote covers are off by default.

| Artwork | What Rubato can load |
| --- | --- |
| Off | Show the equalizer tile |
| Local | Owned images under Music or Pictures and supported temporary Chrome or Chromium PNGs |
| Spotify | Local images and Spotify cover URLs on `i.scdn.co` |
| HTTPS | Local images and player-supplied covers on public HTTPS hosts |

For Spotify, choose **Spotify** and confirm. For YouTube, the browser
must provide a supported image. HTTPS lets a player direct requests to
other hosts, which can learn your IP address and track choice.

Spotify covers can be reused for seven days. Thumbnails may remain even
with history off. Choose **Off → Delete cached covers** to clear them.
See [Privacy and security](SECURITY.md) for file locations and safeguards.

## Commands

```sh
omarchy-shell rubato toggle
omarchy-shell rubato settings
omarchy-shell rubato status
```

| After `omarchy-shell rubato` | Action |
| --- | --- |
| `toggle`, `settings` | Toggle the panel or open settings |
| `playPause`, `play`, `pause`, `previous`, `next` | Control the selected player |
| `sourceNext`, `sourcePrevious`, `togglePin` | Switch players or toggle the pin |
| `cancelInterruption` | Cancel pending resumes without starting playback |
| `artworkStatus` | Show cover status without URLs, paths or metadata |
| `status` | Count discovered, playing and paused sessions |

Stock media keys can target a different player from the one you've pinned.
Bind an unused Hyprland shortcut to `omarchy-shell rubato toggle` to open
the panel. To have media keys follow the pin, replace the corresponding
user bindings instead of adding duplicates. Leave system volume and mute
bindings alone.

## Update or remove

For a standard installation, run just the command you need. Disabling
can remove inline preferences. Clear history and cached covers in Rubato
before removal if you want those files deleted too.

```sh
omarchy plugin update io.github.nsumbadze.rubato
omarchy plugin disable io.github.nsumbadze.rubato
omarchy plugin remove io.github.nsumbadze.rubato
```

## Development

```sh
node --test tests/*.test.mjs
/usr/bin/python3 -B tests/private_io_test.py
bash tests/lint.sh
bash tests/smoke.sh
```

See [Testing](docs/testing.md) for isolated QML renders, MPRIS and
PipeWire tests, performance measurements and open release checks.
[Architecture](docs/architecture.md) covers the shared service and
player selection. [Contributing](CONTRIBUTING.md) explains how to submit changes.

## License

[MIT](LICENSE)

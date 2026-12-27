#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
cleanup() {
  for pid in ${keyboard:-} ${hotplug:-} ${compositor:-} ${audio:-}; do
    kill "$pid" 2>/dev/null || true
    wait "$pid" || true
  done
  rm -rf "$work"
}
trap cleanup EXIT
export OMARCHY_PATH=${OMARCHY_PATH:-/usr/share/omarchy}
mkdir "$work/config"
for module in Commons Ui; do
  ln -s "$OMARCHY_PATH/shell/$module" "$work/config/$module"
done
cp tests/shell.qml tests/Fixture.qml tests/Profile.qml tests/Regression.qml "$work/config/"
export RUBATO_URL="$(node -p 'require("url").pathToFileURL(process.cwd() + "/").href')"
export QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QT_QPA_PLATFORMTHEME= QT_STYLE_OVERRIDE=
unset WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE RUBATO_BENCH RUBATO_DISK RUBATO_WRITE
export RUBATO_LIVE_COVERS=0 RUBATO_LIVE=0 RUBATO_PANEL=0 RUBATO_BUS_TEST=0
original_runtime=${XDG_RUNTIME_DIR:-/run/user/$UID}
export XDG_CACHE_HOME="$work/cache" XDG_RUNTIME_DIR="$work"
echo "<busconfig><type>session</type><listen>unix:tmpdir=$work</listen><policy context=\"default\"><allow send_destination=\"*\"/><allow receive_sender=\"*\"/><allow own=\"*\"/></policy></busconfig>" > "$work/bus.conf"
limit=35
runner=(dbus-run-session --config-file="$work/bus.conf" --)
if [[ ${1:-} == --live || ${1:-} == --live-covers ]]; then
  if [[ $1 == --live-covers ]]; then export RUBATO_LIVE_COVERS=1 XDG_STATE_HOME="$work/state"; fi
  export DBUS_SESSION_BUS_ADDRESS=${DBUS_SESSION_BUS_ADDRESS:-unix:path=$original_runtime/bus}
  export RUBATO_LIVE=1
  export PIPEWIRE_RUNTIME_DIR="$original_runtime"
  runner=()
else
  unset PIPEWIRE_REMOTE PIPEWIRE_CORE PIPEWIRE_CONFIG_DIR PIPEWIRE_CONFIG_NAME
  export PIPEWIRE_RUNTIME_DIR="$work"
  export XDG_STATE_HOME="$work/state"
  if [[ ${1:-} == --mpris || ${1:-} == --focus ]]; then
    export RUBATO_BUS_TEST=1
    runner+=(/usr/bin/python3 -B tests/mpris.py)
  fi
  if [[ ${1:-} == --history ]]; then
    export RUBATO_BUS_TEST=history
    limit=50
  fi
  if [[ ${1:-} == --benchmark ]]; then
    seconds=${2:-5}
    [[ "$seconds" =~ ^[1-9][0-9]{0,3}$ ]] || exit 2
    limit=$((seconds * 2 + 30))
    runner+=(/usr/bin/python3 -B tests/benchmark.py "$seconds")
  fi
  if [[ ${1:-} == --focus || ${3:-} == regression ]]; then
    export XDG_CONFIG_HOME="$work/config"
    if [[ $1 == --focus ]]; then export RUBATO_BUS_TEST=focus; fi
    mkdir -p "$XDG_CONFIG_HOME/pipewire/pipewire.conf.d"
    cat > "$XDG_CONFIG_HOME/pipewire/pipewire.conf.d/99-test.conf" <<'CONF'
context.objects = [
  { factory = adapter args = { factory.name = support.null-audio-sink node.name = TestHeadphones media.class = Audio/Sink audio.position = [ FL FR ] } }
  { factory = adapter args = { factory.name = support.null-audio-sink node.name = TestSpeakers media.class = Audio/Sink audio.position = [ FL FR ] } }
  { factory = metadata args = { metadata.name = default } }
]
CONF
  fi
  pipewire >"$work/audio.log" 2>&1 &
  audio=$!
  for _ in {1..50}; do [[ -S "$work/pipewire-0" ]] && break; sleep 0.05; done
  [[ -S "$work/pipewire-0" ]] || { cat "$work/audio.log"; exit 1; }
  export PIPEWIRE_REMOTE="$work/pipewire-0"
  if [[ ${1:-} == --focus || ${3:-} == regression ]]; then
    pw-metadata -n default 0 default.audio.sink '{"name":"TestHeadphones"}' Spa:String:JSON
  fi
  if [[ ${1:-} == --audio ]]; then
    cp tests/audio.qml "$work/config/shell.qml"
    runner+=(/usr/bin/python3 -B tests/audio.py)
  fi
fi
RUBATO_CAPTURE=${2:-}
if [[ ${1:-} == --host ]]; then
  export HOME="$work/home" XDG_CONFIG_HOME="$work/home/.config"
  mkdir -p "$XDG_CONFIG_HOME" "$HOME/Music"
  # The disc layout turns only a decoded cover, so the fixture needs a real
  # local image. Any PNG will do: the helper rewrites it to a thumbnail.
  cp tests/cover.png "$HOME/Music/album.png"
  cp tests/host.qml "$work/config/shell.qml"
fi
if [[ ${1:-} == --panel || ${1:-} == --host ]]; then
  unset SWAYSOCK DISPLAY
  printf 'output * mode 1280x720\n' > "$work/sway.conf"
  case "${3:-}" in
    controls) printf "output * mode 1920x1080\n" > "$work/sway.conf" ;;
    fractional)
      unset QT_QUICK_BACKEND
      export QSG_RHI_BACKEND=opengl LIBGL_ALWAYS_SOFTWARE=1
      printf "output * mode 1920x1080\n" > "$work/sway.conf" ;;
    dual|hotplug)
      export WLR_HEADLESS_OUTPUTS=2
      printf 'output HEADLESS-1 scale 1.5\noutput HEADLESS-2 mode 1920x1080\n' >> "$work/sway.conf" ;;
    art|wide|rounded|profile)
      export HOME="$work/home" XDG_CONFIG_HOME="$work/home/.config"
      mkdir -p "$HOME/Music" "$XDG_CONFIG_HOME"
      if [[ $3 == profile ]]; then
        limit=320
        export WLR_HEADLESS_OUTPUTS=2
        printf "output HEADLESS-1 scale 1.5\noutput HEADLESS-2 mode 1920x1080\n" >> "$work/sway.conf"
        runner+=(/usr/bin/python3 -B tests/profile.py)
      fi
      if [[ $3 == rounded ]]; then
        unset QT_QUICK_BACKEND
        export QSG_RHI_BACKEND=opengl LIBGL_ALWAYS_SOFTWARE=1
      fi
      /usr/bin/python3 -I - "$HOME/Music/album.png" "$3" <<'ART'
import gi
import sys
gi.require_version("GdkPixbuf", "2.0")
from gi.repository import GdkPixbuf
cover = GdkPixbuf.Pixbuf.new(GdkPixbuf.Colorspace.RGB, False, 8, 640, 360 if sys.argv[2] == "wide" else 640)
cover.fill(0xffc245ff)
cover.savev(sys.argv[1], "png", [], [])
if sys.argv[2] == "profile":
    cover.fill(0x2666aaff)
    cover.savev(sys.argv[1].replace("album.png","other.png"),"png",[],[])
ART
      ;;
    shot-*)
      export HOME="$work/home" XDG_CONFIG_HOME="$work/home/.config"
      mkdir -p "$HOME/Music" "$XDG_CONFIG_HOME"
      cp tests/cover.png "$HOME/Music/album.png"
      mkdir -p "$HOME/.local/state/omarchy/current"
      ln -s "$OMARCHY_PATH/themes/${RUBATO_THEME:-jade-horse}" "$HOME/.local/state/omarchy/current/theme"
      printf 'output * mode 3200x1800 scale 2\n' > "$work/sway.conf"
      unset QT_QUICK_BACKEND
      export QSG_RHI_BACKEND=opengl LIBGL_ALWAYS_SOFTWARE=1 ;;
    players-small)
      printf 'output * mode 800x400\n' > "$work/sway.conf" ;;
    preview)
      printf 'output * mode 960x640 scale 2 bg #101b1d solid_color\n' > "$work/sway.conf" ;;
  esac
  WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 WLR_RENDERER=pixman sway -c "$work/sway.conf" >"$work/sway.log" 2>&1 &
  compositor=$!
  for _ in {1..100}; do [[ -S "$work/wayland-1" ]] && break; sleep 0.05; done
  [[ -S "$work/wayland-1" ]] || { cat "$work/sway.log"; exit 1; }
  export WAYLAND_DISPLAY=wayland-1 QT_QPA_PLATFORM=wayland RUBATO_PANEL=1
  export RUBATO_PAGE=${3:-} RUBATO_SHOT=
  if [[ $RUBATO_PAGE == shot-* ]]; then
    export RUBATO_PAGE=${RUBATO_PAGE#shot-} RUBATO_SHOT=${4:-1}
  fi
  if [[ $1 == --host && $RUBATO_PAGE == fractional ]]; then
    socket="$work/sway-ipc.$UID.$compositor.sock"
    (
      for scale in 1.25 1.6 2 1; do
        until grep -Fqs "SCALE $scale requested" "$work/log"; do sleep 0.1; done
        swaymsg -s "$socket" output HEADLESS-1 scale "$scale"
      done
    ) &
    hotplug=$!
  fi
  if [[ $RUBATO_PAGE == hotplug ]]; then
    socket="$work/sway-ipc.$UID.$compositor.sock"
    [[ -S "$socket" ]] || exit 2
    # Give this input-free compositor a keyboard seat. Send no keystrokes.
    WAYLAND_DISPLAY="$work/wayland-1" /usr/bin/wtype -s 10000 &
    keyboard=$!
    (
      for event in disable enable; do
        for _ in {1..100}; do
          if grep -qs "OUTPUT $event" "$work/log"; then break; fi
          sleep 0.1
        done
        swaymsg -s "$socket" output HEADLESS-1 "$event"
      done
    ) &
    hotplug=$!
  fi
  if [[ -n ${RUBATO_CAPTURE:-} ]]; then
    (sleep "$([[ -n $RUBATO_SHOT ]] && echo 5 || echo 2)"; grim "$RUBATO_CAPTURE") &
  fi
fi
if [[ ${1:-} == --disk ]]; then
  export RUBATO_DISK="$work/settings.json"
  echo '{"layout":{"left":[{"id":"io.github.nsumbadze.rubato","extra":"keep","bar":{"custom":42,"monitorOverrides":{"HEADLESS-1":{"mode":"compact","maxWidth":170}}},"playback":{"seekStepSeconds":17}}]}}' > "$RUBATO_DISK"
  RUBATO_WRITE=1 timeout -k 1 "$limit" "${runner[@]}" qs -p "$work/config" --no-color 2>&1 | tee "$work/write.log"
  grep -q RUBATO_PASS "$work/write.log"
  if grep -Eq "TypeError|ReferenceError|Error:|Binding loop|WARN scene|ERROR" "$work/write.log"; then exit 1; fi
fi
timeout -k 1 "$limit" "${runner[@]}" qs -p "$work/config" --no-color 2>&1 | tee "$work/log"
grep -q RUBATO_PASS "$work/log"
if [[ ${1:-} == --history ]]; then
  [[ ! -e "$work/state/omarchy-rubato/history.json" ]]
fi
if grep -Eq "TypeError|ReferenceError|Error:|Binding loop|WARN scene|ERROR" "$work/log"; then exit 1; fi

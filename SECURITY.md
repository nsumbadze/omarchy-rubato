# Privacy and security

The plugin runs inside Omarchy's Quickshell process. Treat the plugin and
its optional helper as code running with your desktop user's permissions.
Report vulnerabilities privately through the repository's GitHub security
advisory channel when available. Do not attach credentials, listening
metadata, private URLs or full shell logs to a public issue.

## Data flow

Quickshell reads the session bus and PipeWire graph. Metadata is bounded,
displayed as plain text and omitted from the status IPC response. Rubato
collects no credentials, sends no telemetry and never uploads history.
Media applications themselves may use their own network connections.

Settings live in Rubato's inline bar entry in Omarchy's shell.json. The
plugin calls its own scoped update API. It does not edit the host file
directly. Application priorities, exclusions and per-display overrides can
reveal the names of applications and displays you use.

## Artwork

Only the selected session's visible artwork is requested. A short-lived
helper receives a JSON request over stdin. It runs separately under your
user account with process limits. This is not a security sandbox.

Local input accepts owned regular files under ~/Music and ~/Pictures
without symlink traversal. For browser sessions the helper also accepts
temporary PNGs directly under /tmp with a .com.google.Chrome. or
.org.chromium.Chromium. prefix and six alphanumeric characters. Browser
identity can be spoofed. The opened descriptor must refer to a regular
file owned by the current user with mode 0600 and one link. The same size,
decode and thumbnail cache rules apply. Browser artwork may leave cached
thumbnails even with history off. Turn artwork off and delete cached covers
to remove them. Many players store cached covers elsewhere, so
some artwork will be unavailable. Remote loading requires explicit opt-in.
Spotify mode allows local files plus only HTTPS URLs at i.scdn.co with an
/image/ path and a 40-digit hexadecimal ID. The helper checks that exact
format on each redirect and rejects queries. Any player can supply such a
URL. The separate HTTPS mode contacts player-specified public HTTPS hosts on port 443 with the supplied
path and query. A server can infer your IP address, timing and track choice.
The helper does not use browser cookies, authentication or proxy settings.
It checks the destination again on each redirect and connects to a validated
address with certificate and hostname verification.

The helper restricts input to 8 MiB, PNG or JPEG, at most 3072 pixels per
side and 9 million pixels. It exports a new PNG at most 512 pixels per side.
Some images with embedded metadata are deliberately rejected. The system
decoder can use its own subprocesses. Keep the decoder and TLS packages
updated. Only sanitized files enter the shell's image and palette components.

The private cache lives at `$XDG_CACHE_HOME/omarchy-rubato/`, normally
`~/.cache/omarchy-rubato/`. The target limits are 48 covers and 32 MiB.
Valid thumbnails can be reused for seven days from creation. This is a
freshness limit, not an automatic deletion schedule. File names contain a
digest of the input bytes or Spotify image URL and a digest of the output.
A known Spotify ID can be matched to its cache entry. Other remote images
are requested again before checking for identical content. No raw URL or
title is saved in an index. Covers can reveal listening activity even when
history is off. Choose **Appearance → Artwork → Off → Delete cached covers**
to erase Rubato's thumbnails, including those from previous releases.

## History

Ask first and Never both keep recording disabled. Selecting Record requires
confirmation. The default session scope retains up to 50 recent records
in memory and clears them when the service is destroyed. Local file storage
needs separate confirmation. After 30 seconds of observed playback, a
record can contain the application key, title, artist and minute-rounded
time. A recognized browser is excluded by default. Browser detection is
heuristic and private-window detection is unavailable.

The private file is `$XDG_STATE_HOME/omarchy-rubato/history.json`, normally
`~/.local/state/omarchy-rubato/history.json`. New directories use mode 0700
and files use 0600. Files are unencrypted. A same-user process or a backup
can read them. The helper caps history at 2,000 entries or 2 MiB and applies
retention on read and append. Entries dated in the future, left by a clock
that stepped back, stay until their own date expires. The panel displays the latest 50 entries.
A disabled plugin does not schedule cleanup.

Turning recording off leaves saved records intact. Use History and privacy
to clear all data or remove the current application's records. Both also
apply to a private file left from an earlier choice of storage. Interrupted
writes can leave a temporary file in the same private directory. Rubato
removes these on a later write and whenever you clear history or covers.
For malformed data, a mode other than 0600 or a second hard link the helper
fails closed. Clear the file explicitly to recover. There is no sync, remote export or background indexing.

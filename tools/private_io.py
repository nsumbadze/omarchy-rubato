"""One request per invocation. No user data in arguments, diagnostics or environment."""
import hashlib
import http.client
import ipaddress
import json
import os
from pathlib import Path
import re
import resource
import signal
import socket
import ssl
import stat
import struct
import sys
import tempfile
import time
from urllib.parse import unquote, urljoin, urlsplit

MIB = 1024 * 1024
SPOTIFY_COVER = re.compile(r"https://i\.scdn\.co/image/[0-9a-fA-F]{40}")
CACHE_FILE = re.compile(r"(?:[a-f0-9]{64}-)?[a-f0-9]{64}\.png")
BROWSER_FILE = re.compile(r"/tmp/\.(?:com\.google\.Chrome|org\.chromium\.Chromium)\.[A-Za-z0-9]{6}")
PARTIAL_FILE = re.compile(r"\.rubato-.+|tmp[a-z0-9_]{8}")
CACHE_TTL = 7 * 86400


def directory(kind):
    base = Path(os.environ.get("XDG_" + kind + "_HOME") or
                Path.home() / (".cache" if kind == "CACHE" else ".local/state"))
    if not base.is_absolute():
        raise ValueError()
    path = base / "omarchy-rubato"
    path.mkdir(mode=0o700, parents=True, exist_ok=True)
    info = path.lstat()
    if not stat.S_ISDIR(info.st_mode) or info.st_uid != os.getuid() or info.st_mode & 0o077:
        raise ValueError()
    return path


def sweep(folder, age=60):
    # A canceled or timed out helper cannot run its own cleanup.
    for path in folder.iterdir():
        if PARTIAL_FILE.fullmatch(path.name):
            try:
                if time.time() - path.lstat().st_mtime >= age:
                    path.unlink(missing_ok=True)
            except FileNotFoundError:
                continue


def atomic(path, data):
    sweep(path.parent)
    with tempfile.NamedTemporaryFile(dir=path.parent, prefix=".rubato-", delete=False) as output:
        try:
            output.write(data)
            output.flush()
            os.fsync(output.fileno())
            os.replace(output.name, path)
        finally:
            Path(output.name).unlink(missing_ok=True)


def read_regular(path, limit, *, dir_fd=None, private=False):
    with os.fdopen(os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=dir_fd), "rb") as f:
        info = os.fstat(f.fileno())
        if not stat.S_ISREG(info.st_mode) or info.st_size > limit or info.st_uid != os.getuid():
            raise ValueError()
        if private and (stat.S_IMODE(info.st_mode) != 0o600 or info.st_nlink != 1):
            raise ValueError()
        value = f.read(limit + 1)
        if len(value) > limit:
            raise ValueError()
        return value


def clean(value):
    # A lone surrogate is valid in JSON input but cannot be encoded as UTF-8.
    return value.encode("utf-8", "ignore").decode() if isinstance(value, str) else value


def history(request):
    path = directory("STATE") / "history.json"
    if request["operation"] == "clear":
        path.unlink(missing_ok=True)
        sweep(path.parent, 0)
        return []
    try:
        data = json.loads(read_regular(path, 2 * MIB, private=True))
    except FileNotFoundError:
        data = []
    if not isinstance(data, list):
        raise ValueError()
    now = int(time.time())
    cutoff = now - max(1, min(90, int(request["days"]))) * 86400
    if "add" in request:
        data.append(request["add"])
    rows = []
    size = 2
    for row in reversed(data[-2000:]):
        if not isinstance(row, dict) or set(row) != {"app", "title", "artist", "at"}:
            continue
        row = {key: clean(value) for key, value in row.items()}
        # A row from the future only means that the clock stepped back. Keep it
        # unchanged, so that it expires normally once the clock is right again.
        if type(row["at"]) is not int or row["at"] < cutoff:
            continue
        if not all(isinstance(row[k], str) and len(row[k]) <= 256 for k in ("title", "artist", "app")):
            continue
        if row["app"] == request.get("remove"):
            continue
        size += len(json.dumps(row, ensure_ascii=False).encode()) + 2
        if size > 2 * MIB:
            break
        rows.append(row)
    rows.reverse()
    if rows != data or "add" in request:
        atomic(path, json.dumps(rows, ensure_ascii=False).encode())
    return rows[-50:]


def local(url, browser=False):
    if url.netloc or url.query or url.fragment:
        raise ValueError()
    if browser and BROWSER_FILE.fullmatch(url.path):
        # MPRIS identity is only a hint. Check the opened file itself.
        fd = os.open("/tmp", os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
        try:
            data = read_regular(Path(url.path).name, 8 * MIB, dir_fd=fd, private=True)
        finally:
            os.close(fd)
        if not data.startswith(b"\x89PNG\r\n\x1a\n"):
            raise ValueError()
        return data
    path = Path(unquote(url.path, errors="strict"))
    for base in (Path.home() / "Music", Path.home() / "Pictures"):
        if not path.is_relative_to(base) or ".." in path.parts:
            continue
        # Walk from the home directory with no symlinks, including intermediate directories.
        fd = os.open(Path.home(), os.O_RDONLY | os.O_DIRECTORY)
        try:
            for part in path.relative_to(Path.home()).parts[:-1]:
                child = os.open(part, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=fd)
                os.close(fd)
                fd = child
            return read_regular(path.name, 8 * MIB, dir_fd=fd)
        finally:
            os.close(fd)
    raise ValueError()


class CoverError(ValueError):
    """Only fixed error codes can cross the helper boundary."""


def connect(host):
    results = socket.getaddrinfo(host, 443, type=socket.SOCK_STREAM)
    for _, _, _, _, address in results:
        ip = ipaddress.ip_address(address[0])
        if not ip.is_global or ip.is_multicast or ip.is_reserved or getattr(ip, "ipv4_mapped", None):
            raise CoverError("coverBlocked")
    # Try a second validated route if the first address is unreachable.
    # Never re-resolve the host or retry after a certificate failure.
    for family, kind, proto, _, address in results[:3]:
        try:
            with socket.socket(family, kind, proto) as sock:
                sock.settimeout(1.5)
                sock.connect(address)
                sock.settimeout(5)
                return ssl.create_default_context().wrap_socket(sock, server_hostname=host)
        except ssl.SSLError:
            raise
        except OSError:
            continue
    raise CoverError("coverNetwork")


def download(value, spotify_only=False):
    for _ in range(4):
        # Check the complete destination again on each redirect.
        if spotify_only and not SPOTIFY_COVER.fullmatch(value):
            raise ValueError()
        u = urlsplit(value)
        if (u.scheme != "https" or not u.hostname or u.port not in (None, 443)
                or u.username is not None or "%" in u.netloc or len(value) > 4096):
            raise ValueError()
        connection = http.client.HTTPSConnection(u.hostname, timeout=5)
        try:
            connection.sock = connect(u.hostname)
            connection.request("GET", (u.path or "/") + ("?" + u.query if u.query else ""),
                               headers={"Accept": "image/jpeg, image/png", "User-Agent": "Rubato/1.0"})
            response = connection.getresponse()
            if response.status in (301, 302, 303, 307, 308):
                location = response.headers.get("Location")
                if not location:
                    raise CoverError("coverServer")
                value = urljoin(value, location)
                continue
            if response.status != 200:
                raise CoverError({403: "coverDenied", 404: "coverNotFound", 429: "coverRateLimit"}
                                 .get(response.status, "coverServer"))
            if response.headers.get_content_type() not in ("image/png", "image/jpeg"):
                raise CoverError("coverFormat")
            data = response.read(8 * MIB + 1)
            if len(data) > 8 * MIB:
                raise CoverError("coverFormat")
            return data
        finally:
            connection.close()
    raise ValueError()


def image_format(data):
    # Check dimensions before invoking the system loader. Its decoder can be a
    # separate process with its own resource limits on recent GdkPixbuf builds.
    if data.startswith(b"\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR"):
        width, height = struct.unpack_from(">II", data, 16)
        kind = "png"
        offset = 8
        while offset < len(data):
            length, tag = struct.unpack_from(">I4s", data, offset)
            if tag in (b"acTL", b"iCCP", b"zTXt", b"iTXt", b"eXIf"):
                raise ValueError()
            offset += length + 12
            if tag == b"IEND":
                break
        if offset != len(data) or tag != b"IEND":
            raise ValueError()
    elif data.startswith(b"\xff\xd8\xff"):
        kind = "jpeg"
        offset = 2
        width = height = 0
        while offset < len(data):
            prefix, tag, size = struct.unpack_from(">BBH", data, offset)
            if prefix != 255 or size < 2:
                raise ValueError()
            if tag in (0xc0, 0xc1, 0xc2):
                height, width = struct.unpack_from(">HH", data, offset + 5)
                break
            if tag == 0xda:
                raise ValueError()
            offset += size + 2
    else:
        raise ValueError()
    if max(width, height) > 3072 or not 0 < width * height <= 9000000:
        raise ValueError()
    return kind


def raster(data):
    import gi
    try:
        gi.require_version("GdkPixbuf", "2.0")
    except ValueError as error:
        # PyGObject is present, but the GdkPixbuf typelib is not.
        raise ImportError() from error
    from gi.repository import GdkPixbuf

    kind = image_format(data)
    loader = GdkPixbuf.PixbufLoader.new_with_type(kind)
    valid = False

    def size(reader, w, h):
        nonlocal valid
        valid = 0 < max(w, h) <= 3072 and 0 < w * h <= 9000000
        scale = min(1, 512 / max(1, w, h)) if valid else 0
        reader.set_size(max(1, round(w * scale)), max(1, round(h * scale)))

    loader.connect("size-prepared", size)
    try:
        loader.write(data)
    finally:
        loader.close()
    image = loader.get_pixbuf()
    if not valid or not image or max(image.get_width(), image.get_height()) > 512:
        raise ValueError()
    # Copy only pixels, discarding source metadata.
    clean = GdkPixbuf.Pixbuf.new_from_bytes(image.read_pixel_bytes(), image.get_colorspace(),
        image.get_has_alpha(), 8, image.get_width(), image.get_height(), image.get_rowstride())
    return clean.save_to_bufferv("png", [], [])[1]


def thumbnails(folder):
    return [path for path in folder.iterdir() if CACHE_FILE.fullmatch(path.name)]


def clear_covers():
    folder = directory("CACHE")
    for path in thumbnails(folder):
        path.unlink(missing_ok=True)
    sweep(folder, 0)
    return True


def evict(folder, newest):
    files = []
    for path in thumbnails(folder):
        try:
            files.append((path, path.lstat()))
        except FileNotFoundError:
            # Another helper can delete covers at the same time.
            continue
    files.sort(key=lambda f: (f[0] == newest, f[1].st_mtime_ns), reverse=True)
    used = 0
    for i, (path, info) in enumerate(files):
        used += info.st_size
        if i >= 48 or used > 32 * MIB:
            path.unlink(missing_ok=True)


def cached_cover(folder, key):
    # The source key locates a candidate. Check the sanitized bytes independently.
    for path in thumbnails(folder):
        if not path.name.startswith(key + "-"):
            continue
        try:
            age = time.time() - path.lstat().st_mtime
            if not 0 <= age < CACHE_TTL:
                continue
            png = read_regular(path, 2 * MIB)
            if hashlib.sha256(png).hexdigest() != path.stem.split("-")[1]:
                continue
            if image_format(png) == "png" and max(struct.unpack_from(">II", png, 16)) <= 512:
                return path.as_uri()
        except (ValueError, OSError, struct.error):
            continue
    return None


def fetch_cover(value, spotify_only=False):
    try:
        return download(value, spotify_only=spotify_only)
    except CoverError:
        raise
    except ssl.SSLError as error:
        raise CoverError("coverTls") from error
    except (OSError, http.client.HTTPException) as error:
        raise CoverError("coverNetwork") from error
    except (ValueError, KeyError) as error:
        raise CoverError("coverBlocked") from error


def cover(request):
    value = request["url"]
    if not isinstance(value, str) or len(value) > 4096 or any(ord(c) < 32 for c in value):
        raise ValueError()
    u = urlsplit(value)
    remote = request.get("remote")
    data = None
    if u.scheme == "file":
        try:
            if remote == "off":
                raise ValueError()
            data = local(u, browser=request.get("browser") is True and remote in ("local-safe", "spotify", "https"))
        except (ValueError, OSError) as error:
            raise CoverError("coverLocal") from error
    elif u.scheme == "https" and remote in ("spotify", "https"):
        # Only Spotify's fixed-format image IDs can bypass a new request.
        # Other URLs may be mutable or contain private, expiring parameters.
        if not SPOTIFY_COVER.fullmatch(value):
            if remote == "spotify":
                raise ValueError()
            data = fetch_cover(value)
    else:
        raise ValueError()
    try:
        folder = directory("CACHE")
    except (ValueError, OSError) as error:
        raise CoverError("storageError") from error
    source = b"bytes:" + data if data is not None else b"spotify:" + value.encode("ascii")
    key = hashlib.sha256(source).hexdigest()
    hit = None if request.get("rebuild") is True else cached_cover(folder, key)
    if hit:
        return hit
    if data is None:
        data = fetch_cover(value, spotify_only=True)
    try:
        png = raster(data)
    except ImportError as error:
        raise CoverError("coverDecoder") from error
    except Exception as error:
        raise CoverError("coverFormat") from error
    path = folder / (key + "-" + hashlib.sha256(png).hexdigest() + ".png")
    atomic(path, png)
    evict(folder, path)
    return path.as_uri()


if __name__ == "__main__":
    os.umask(0o077)
    signal.alarm(9)
    resource.setrlimit(resource.RLIMIT_AS, (384 * MIB, 384 * MIB))
    resource.setrlimit(resource.RLIMIT_CPU, (4, 4))
    resource.setrlimit(resource.RLIMIT_FSIZE, (3 * MIB, 3 * MIB))
    try:
        request = json.loads(sys.stdin.buffer.read(65536))
        if request["operation"] == "cover":
            try:
                result = cover(request)
            except (CoverError, OSError) as error:
                if request.get("diagnostics") is not True:
                    raise
                result = {"error": error.args[0] if isinstance(error, CoverError) else "storageError"}
        elif request["operation"] == "clearCovers":
            result = clear_covers()
        elif request["operation"] in ("read", "append", "remove", "clear"):
            result = history(request)
        else:
            raise ValueError()
        print(json.dumps(result, ensure_ascii=False))
    except Exception:
        sys.exit(1)

import importlib.util
import json
import os
from pathlib import Path
import secrets
import subprocess
import tempfile
import time
import unittest
from unittest.mock import patch

HELPER = Path(__file__).resolve().parents[1] / "tools/private_io.py"
spec = importlib.util.spec_from_file_location("private_io", HELPER)
io = importlib.util.module_from_spec(spec)
spec.loader.exec_module(io)


class PrivateTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)
        self.env = dict(HOME=str(self.home), XDG_STATE_HOME=str(self.home / "state"),
                        XDG_CACHE_HOME=str(self.home / "cache"))
        (self.home / "Music").mkdir()

    def run_helper(self, ok=True, **args):
        result = subprocess.run(["/usr/bin/python3", "-I", str(HELPER)], env=self.env,
                                input=json.dumps(args), text=True, capture_output=True, timeout=12)
        self.assertEqual(ok, result.returncode == 0, result.stderr)
        self.assertEqual(result.stderr, "")
        if ok:
            return json.loads(result.stdout)
        self.assertEqual(result.stdout, "")

    def test_missing_decoder(self):
        class Gi:
            @staticmethod
            def require_version(*_):
                raise ValueError("Namespace GdkPixbuf not available")
        with patch.dict("sys.modules", gi=Gi):
            with self.assertRaises(ImportError):
                io.raster(b"")

    def test_private_storage(self):
        row = dict(app="sample", title="Track", artist="Artist", at=int(time.time()))
        self.assertEqual(self.run_helper(operation="append", days=1, add=row), [row])
        path = self.home / "state/omarchy-rubato/history.json"
        self.assertEqual(path.stat().st_mode & 0o777, 0o600)
        self.assertEqual(path.parent.stat().st_mode & 0o777, 0o700)
        self.assertEqual(self.run_helper(operation="remove", days=1, remove="sample"), [])
        self.run_helper(operation="append", days=1, add=dict(row, at=0))
        self.assertEqual(self.run_helper(operation="read", days=1), [])
        # Files left by a killed helper contain private data too.
        partial = path.with_name(".rubato-killed")
        partial.write_text("private")
        self.run_helper(operation="append", days=1, add=row)
        self.assertTrue(partial.exists(), "a recent file may belong to a running helper")
        os.utime(partial, (1, 1))
        self.run_helper(operation="append", days=1, add=row)
        self.assertFalse(partial.exists())
        legacy = path.with_name("tmpab12cd_9")
        legacy.write_text("private")
        self.assertEqual(self.run_helper(operation="clear", days=1), [])
        self.assertFalse(legacy.exists())
        path.write_text("{")
        path.chmod(0o600)
        self.run_helper(False, operation="read", days=1)
        self.assertEqual(path.read_text(), "{")
        self.run_helper(operation="clear")
        self.assertFalse(path.exists())

    def test_history_file_must_be_private(self):
        row = dict(app="sample", title="Track", artist="Artist", at=int(time.time()))
        self.run_helper(operation="append", days=1, add=row)
        path = self.home / "state/omarchy-rubato/history.json"
        path.chmod(0o644)
        self.run_helper(False, operation="read", days=1)
        path.chmod(0o600)
        link = path.with_name("copy.json")
        link.hardlink_to(path)
        self.run_helper(False, operation="append", days=1, add=row)
        link.unlink()
        self.assertEqual(self.run_helper(operation="read", days=1), [row])

    def test_unknown_operation(self):
        row = dict(app="sample", title="Track", artist="Artist", at=int(time.time()))
        for operation in ("probe", "", None, ["read"]):
            self.run_helper(False, operation=operation, days=1, add=row)
        self.run_helper(False, days=1, add=row)
        self.assertFalse((self.home / "state").exists())

    def test_clock_step_back(self):
        now = int(time.time())
        rows = [dict(app="sample", title=title, artist="Artist", at=at)
                for title, at in (("Before", now + 7200), ("After", now))]
        for row in rows:
            self.run_helper(operation="append", days=1, add=row)
        path = self.home / "state/omarchy-rubato/history.json"
        self.assertEqual(self.run_helper(operation="read", days=1), rows)
        self.assertEqual(json.loads(path.read_text()), rows)
        with patch.dict(os.environ, self.env), patch.object(io.time, "time", return_value=now + 86400 + 3600):
            self.assertEqual(io.history(dict(operation="read", days=1)), rows[:1])
        with patch.dict(os.environ, self.env), patch.object(io.time, "time", return_value=now + 86400 + 7201):
            self.assertEqual(io.history(dict(operation="read", days=1)), [])

    def test_unicode_history(self):
        row = dict(app="sample", title="a" * 255 + "\U0001f3b5", artist="Artist", at=int(time.time()))
        self.assertEqual(self.run_helper(operation="append", days=1, add=row), [row])
        self.run_helper(operation="clear", days=1)
        broken = dict(row, title="Track \ud83c", artist="\udfb5Artist")
        self.assertEqual(self.run_helper(operation="append", days=1, add=broken),
                         [dict(row, title="Track ", artist="Artist")])

    def test_network(self):
        for bad in ("http://example.org/", "https://localhost:8443/", "https://user@localhost/",
                    "https://127.0.0.1/", "https://[::1]/", "https://169.254.169.254/"):
            self.run_helper(False, operation="cover", url=bad, remote="https")
        with patch.object(io, "connect", side_effect=AssertionError()):
            with self.assertRaises(ValueError):
                io.cover({"url": "https://example.org/a", "remote": False})

    def test_diagnostic_codes(self):
        path = self.home / "Music" / "private.jpg"
        request = dict(operation="cover", url=path.as_uri(), diagnostics=True)
        self.assertEqual(self.run_helper(**request), {"error": "coverLocal"})
        path.write_bytes(b"invalid")
        self.assertEqual(self.run_helper(**request), {"error": "coverFormat"})
        with patch.object(io, "connect"), patch.object(io.http.client, "HTTPSConnection") as client:
            for status, reason in [(403, "coverDenied"), (404, "coverNotFound"),
                                   (429, "coverRateLimit"), (503, "coverServer")]:
                client.return_value.getresponse.return_value.status = status
                with self.assertRaisesRegex(io.CoverError, reason):
                    io.fetch_cover("https://example.org/private")

    def test_redirect_without_location(self):
        with patch.object(io, "connect"), patch.object(io.http.client, "HTTPSConnection") as client:
            response = client.return_value.getresponse.return_value
            response.status = 302
            response.headers = io.http.client.HTTPMessage()
            with self.assertRaisesRegex(io.CoverError, "coverServer"):
                io.fetch_cover("https://example.org/private")
            client.return_value.request.assert_called_once()

    def test_connection_fallback(self):
        addresses = [(io.socket.AF_INET, io.socket.SOCK_STREAM, 6, "", (ip, 443))
                     for ip in ("1.1.1.1", "8.8.8.8")]
        with patch.object(io.socket, "getaddrinfo", return_value=addresses), \
                patch.object(io.socket, "socket") as factory, patch.object(io.ssl, "create_default_context") as tls:
            sock = factory.return_value.__enter__.return_value
            sock.connect.side_effect = [OSError(), None]
            io.connect("example.org")
            self.assertEqual(sock.connect.call_count, 2)
            tls.return_value.wrap_socket.assert_called_once_with(sock, server_hostname="example.org")
            sock.connect.reset_mock()
            sock.connect.side_effect = None
            tls.return_value.wrap_socket.side_effect = io.ssl.SSLCertVerificationError()
            with self.assertRaisesRegex(io.CoverError, "coverTls"):
                io.fetch_cover("https://example.org/test")
            self.assertEqual(sock.connect.call_count, 1)
            sock.connect.reset_mock()
            addresses.append((io.socket.AF_INET, io.socket.SOCK_STREAM, 6, "", ("127.0.0.1", 443)))
            with self.assertRaisesRegex(io.CoverError, "coverBlocked"):
                io.connect("example.org")
            sock.connect.assert_not_called()

    def test_spotify_only(self):
        allowed = "https://i.scdn.co/image/" + "a" * 40
        with patch.object(io, "connect", side_effect=AssertionError("unexpected request")):
            for bad in (allowed + "?id=x", allowed + "#x", allowed[:-1], allowed + "/extra",
                        allowed.replace("i.scdn.co", "i.scdn.co.example.org"), "https://example.org"):
                with self.assertRaises(ValueError):
                    io.cover({"url": bad, "remote": "spotify"})
        with patch.object(io, "connect") as connect, patch.object(io.http.client, "HTTPSConnection") as client:
            response = client.return_value.getresponse.return_value
            response.status = 302
            response.headers = {"Location": "https://example.org/image/" + "a" * 40}
            with self.assertRaises(ValueError):
                io.download(allowed, spotify_only=True)
            connect.assert_called_once_with("i.scdn.co")
            response.status = 200
            response.headers = io.http.client.HTTPMessage()
            response.headers["Content-Type"] = "image/jpeg"
            response.read.return_value = b"fixture"
            self.assertEqual(io.download(allowed, spotify_only=True), b"fixture")

    def test_cover_cache(self):
        import gi
        gi.require_version("GdkPixbuf", "2.0")
        from gi.repository import GdkPixbuf
        image = GdkPixbuf.Pixbuf.new(GdkPixbuf.Colorspace.RGB, False, 8, 240, 240)
        image.fill(0x1475cdff)
        jpeg = image.save_to_bufferv("jpeg", [], [])[1]
        url = "https://i.scdn.co/image/" + "a" * 40
        request = {"url": url, "remote": "spotify"}
        with patch.dict(os.environ, self.env), patch.object(io, "download", return_value=jpeg) as fetch:
            uri = io.cover(request)
            path = Path(uri.removeprefix("file://"))
            self.assertNotIn("a" * 40, path.name)
            with patch.object(io, "raster", side_effect=AssertionError("duplicate decode")):
                self.assertEqual(io.cover(request), uri)
            fetch.assert_called_once_with(url, spotify_only=True)
            with self.assertRaises(ValueError):
                io.cover(dict(request, remote="off"))
            self.assertEqual(io.cover(dict(request, rebuild=True)), uri)
            self.assertEqual(fetch.call_count, 2)
            path.write_bytes(b"invalid")
            self.assertEqual(io.cover(request), uri)
            os.utime(path, (1, 1))
            self.assertEqual(io.cover(request), uri)
            self.assertEqual(fetch.call_count, 4)
            path.unlink()
            other = self.home / "untouched"
            other.write_bytes(b"private")
            path.symlink_to(other)
            self.assertEqual(io.cover(request), uri)
            self.assertFalse(path.is_symlink())
            self.assertEqual(other.read_bytes(), b"private")
            for i in range(53):
                (path.parent / (f"{i:064x}.png")).write_bytes(b"old")
            io.cover(dict(request, url="https://example.org/one", remote="https"))
            self.assertEqual(len(io.thumbnails(path.parent)), 48)
            marker = path.parent / "keep.txt"
            marker.touch()
            self.assertTrue(self.run_helper(operation="clearCovers"))
            self.assertTrue(marker.exists())
            self.assertFalse(io.thumbnails(path.parent))

    def test_eviction_race(self):
        folder = self.home / "covers"
        folder.mkdir()
        files = [folder / f"{i:064x}.png" for i in range(50)]
        for i, path in enumerate(files):
            path.write_bytes(b"old")
            os.utime(path, (i + 1, i + 1))
        gone = folder / ("f" * 64 + ".png")
        with patch.object(io, "thumbnails", return_value=[gone, *files]):
            io.evict(folder, files[0])
        self.assertEqual(sorted(folder.iterdir()), [files[0], *files[3:]])

    def test_browser_artwork(self):
        import gi
        gi.require_version("GdkPixbuf", "2.0")
        from gi.repository import GdkPixbuf
        image = GdkPixbuf.Pixbuf.new(GdkPixbuf.Colorspace.RGB, False, 8, 48, 32)
        image.fill(0x00cc99ff)
        path = Path("/tmp") / (".com.google.Chrome." + secrets.token_hex(3))
        path.touch(mode=0o600, exist_ok=False)
        self.addCleanup(path.unlink, missing_ok=True)
        path.write_bytes(image.save_to_bufferv("png", [], [])[1])
        request = dict(operation="cover", remote="local-safe", url=path.as_uri(), browser=True)
        self.assertTrue(self.run_helper(**request).endswith(".png"))
        for change in (dict(browser=False), dict(remote="off"), dict(url=path.as_uri() + "?q"),
                       dict(url=path.as_uri().replace("/tmp/", "/tmp/../tmp/"))):
            self.run_helper(False, **(request | change))
        path.chmod(0o644)
        self.run_helper(False, **request)
        path.chmod(0o600)
        link = path.with_name(".org.chromium.Chromium." + secrets.token_hex(3))
        link.hardlink_to(path)
        self.addCleanup(link.unlink, missing_ok=True)
        self.run_helper(False, **request)
        link.unlink()
        link.symlink_to(path)
        self.run_helper(False, **(request | dict(url=link.as_uri())))
        path.write_bytes(image.save_to_bufferv("jpeg", [], [])[1])
        self.run_helper(False, **request)

    def test_paths(self):
        path = self.home / "Music" / "image.png"
        path.write_text("<svg/>")
        for bad in (path.as_uri(), "file:///etc/passwd", "data:text/plain,abc", "file://server/a"):
            self.run_helper(False, operation="cover", url=bad)
        path.unlink()
        path.symlink_to("/etc/passwd")
        self.run_helper(False, operation="cover", url=path.as_uri())

    def test_image(self):
        import gi
        gi.require_version("GdkPixbuf", "2.0")
        from gi.repository import GdkPixbuf
        path = self.home / "Music" / "cover.png"
        for size in (800, 3100):
            image = GdkPixbuf.Pixbuf.new(GdkPixbuf.Colorspace.RGB, False, 8, size, 100)
            image.fill(0x00cc99ff)
            image.savev(str(path), "png", [], [])
            result = self.run_helper(size == 800, operation="cover", url=path.as_uri())
            if result:
                clean = Path(result.removeprefix("file://"))
                self.assertEqual(clean.parent, self.home / "cache/omarchy-rubato")
                self.assertEqual(GdkPixbuf.Pixbuf.new_from_file(str(clean)).get_width(), 512)


if __name__ == "__main__":
    unittest.main()

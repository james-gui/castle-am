"""Castle AM's authenticated loopback companion for the iOS Simulator."""

from __future__ import annotations

import errno
import json
import math
import os
import re
import secrets
import shutil
import stat
import tempfile
import threading
import time
from contextlib import contextmanager
from datetime import date, datetime, timedelta
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from socketserver import TCPServer

from . import brief, inspire, market

PORT = 58271
SUPPORT = Path.home() / "Library/Application Support/CastleAM"
CACHE = market.DEFAULT_CACHE.parent
IDENT = re.compile(r"[a-zA-Z0-9_-]{1,64}")
MEDIA = {"cover.jpg": "image/jpeg", "film.mp4": "video/mp4"}
MAX_BODY = 16 * 1024
STORAGE = "Castle AM couldn’t save the file. Check free space and permissions on the Mac."
MARKET = "Couldn’t refresh prices. Check the Mac’s connection and Massive Keychain entry."
RENDER = "Couldn’t make this film. Check the Mac’s renderer and voice setup, then try again."
REPLAY = "Couldn’t open the historical replay."
INTERRUPTED = "The Mac stopped before confirming your morning reel. Open Reels to try again."
MORNING_ERRORS = {
    "market": MARKET,
    "storage": STORAGE,
    "render": RENDER,
    "replay": REPLAY,
    "stopped": INTERRUPTED,
}
PHASES = {"Directing shots", "Recording voice", "Building scenes", "Animating", "Finishing"}
# The renderer starts at 7%. Keep the displayed count and the fraction tied
# to completed holdings, including during a provider pause.
PRICE_COUNT = len(market.SHARES)
MARKET_STEPS = {
    ("checking", 0): "Checking prices",
    ("queued", 0): "Waiting for refresh",
    ("headlines", PRICE_COUNT): "Checking headlines",
    ("limited", PRICE_COUNT): "Waiting for Massive · news",
    **{("prices", n): f"Checking price {n + 1} of {PRICE_COUNT}" for n in range(PRICE_COUNT)},
    **{("limited", n): f"Waiting for Massive · {n}/{PRICE_COUNT}" for n in range(PRICE_COUNT)},
}
PHASES.update(MARKET_STEPS.values())
# Do not forward exception text or provider bodies, even for a recognized error type.
YOUTUBE_ERRORS = {
    "invalid_url": (400, "Paste a YouTube Short, watch link or youtu.be link."),
    "keychain": (503, "Unlock the Gemini key in the Mac’s Keychain."),
    "credentials": (503, "Check the Gemini key and project permissions on the Mac."),
    "billing": (402, "Gemini has no credit for this request. Import a clip or choose a style."),
    "quota": (429, "Gemini’s request limit was reached. Try again later."),
    "network": (503, "Check the Mac’s connection and try again."),
    "model": (503, "The configured Gemini model is unavailable."),
    "schema": (502, "Gemini declined the analysis settings."),
    "unavailable": (422, "Can’t view this video. Try a public Short or import a clip."),
    "analysis_failed": (422, "Couldn’t identify a clear style. Try another clip."),
}


class Problem(Exception):
    def __init__(self, status, code, message):
        super().__init__(message)
        self.status = status
        self.body = {"code": code, "error": message}


class Cancelled(Exception):
    pass


def _private(folder):
    folder.mkdir(mode=0o700, parents=True, exist_ok=True)
    info = folder.lstat()
    if not stat.S_ISDIR(info.st_mode) or info.st_uid != os.getuid():
        raise OSError("Unsafe Castle AM directory.")
    if stat.S_IMODE(info.st_mode) != 0o700:
        folder.chmod(0o700)


def _save(path, data):
    """Publish a complete, owner-only file. A failed update leaves the old one intact."""
    temp = None
    try:
        with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as out:
            temp = Path(out.name)
            out.write(data)
            out.flush()
            os.fsync(out.fileno())
        temp.replace(path)
    finally:
        if temp is not None:
            temp.unlink(missing_ok=True)


def _token(folder):
    path = folder / "token"
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    except FileNotFoundError:
        token = secrets.token_hex(32)
        _save(path, token.encode())
        return token
    with os.fdopen(fd, "rb") as handle:
        info = os.fstat(fd)
        if not stat.S_ISREG(info.st_mode) or info.st_nlink != 1 or info.st_uid != os.getuid():
            raise OSError("Unsafe pairing file.")
        os.fchmod(fd, 0o600)
        token = handle.read(65)
    if not re.fullmatch(rb"[0-9a-f]{64}", token):
        raise OSError("Invalid pairing file.")
    return token.decode()


def _encode(obj):
    return json.dumps(obj, ensure_ascii=False, separators=(",", ":"), allow_nan=False).encode()


def _object(pairs):
    obj = dict(pairs)
    if len(obj) != len(pairs):
        raise ValueError("Duplicate key.")
    return obj


def _decode(raw):
    obj = json.loads(raw.decode("utf-8"), object_pairs_hook=_object)
    if not isinstance(obj, dict):
        raise TypeError("Expected an object.")
    _encode(obj)  # Reject non-finite numbers and unpaired UTF-16 surrogates.
    return obj


def _preferences(raw):
    try:
        if raw.keys() - brief.DEFAULTS.keys():
            raise ValueError()
        return brief.preferences(raw)
    except (ValueError, TypeError, AttributeError):
        raise Problem(400, "invalid_settings", "Check the film settings and morning time.") from None


def _fields(obj, strings, numbers=()):
    return (
        isinstance(obj, dict)
        and all(isinstance(obj.get(k), str) and obj[k] for k in strings)
        and all(type(obj.get(k)) in (int, float) and math.isfinite(obj[k]) for k in numbers)
    )


def _validate_episode(doc, ident):
    """One damaged manifest must not break decoding the iOS library."""
    if (
        not _fields(
            doc,
            ("id", "createdAt", "asOf", "provider", "lead", "title", "director"),
            ("change", "total", "duration"),
        )
        or doc["id"] != ident
        or not 0 < doc["duration"] <= 3600
        or not isinstance(doc.get("chapters"), list)
        or not doc["chapters"]
    ):
        raise ValueError()
    brief.preferences({k: doc[k] for k in ("style", "music", "voice", "length")})
    date.fromisoformat(doc["asOf"])
    created = market._timestamp(doc["createdAt"])
    for part in doc["chapters"]:
        if not _fields(part, ("id", "symbol", "text", "title", "stat"), ("at", "duration")):
            raise ValueError()
        if not 0 <= part["at"] < doc["duration"] or not 0 < part["duration"] <= doc["duration"]:
            raise ValueError()
        if part.get("source") is not None:
            source = part["source"]
            if not _fields(source, ("id", "symbol", "source", "title", "url", "publishedAt")):
                raise ValueError()
            if not isinstance(source.get("summary"), str) or not source["url"].startswith("https://"):
                raise ValueError()
    return created


@contextmanager
def _directory(name, parent=None):
    fd = os.open(name, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=parent)
    try:
        yield fd
    finally:
        os.close(fd)


def _file(folder, name):
    fd = os.open(name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=folder)
    info = os.fstat(fd)
    if not stat.S_ISREG(info.st_mode) or not info.st_size or info.st_nlink != 1 or info.st_uid != os.getuid():
        os.close(fd)
        raise ValueError()
    return os.fdopen(fd, "rb")


def _read_json(folder, name, limit):
    with _file(folder, name) as handle:
        data = handle.read(limit + 1)
        if len(data) > limit:
            raise ValueError()
        return _decode(data)


@contextmanager
def _episode(root, ident):
    # All subsequent reads and unlinks are relative to the pinned directory.
    try:
        if not isinstance(ident, str) or not IDENT.fullmatch(ident):
            raise ValueError()
        with _directory(root) as base, _directory(ident, base) as folder:
            doc = _read_json(folder, "episode.json", 256 * 1024)
            stamp = _validate_episode(doc, ident)
            for name in MEDIA:
                with _file(folder, name):
                    pass
            yield base, folder, stamp, doc
    except (OSError, ValueError, TypeError, KeyError, RecursionError, OverflowError):
        raise Problem(404, "episode_missing", "This film is no longer available on the Mac.") from None


def _library(root):
    try:
        with _directory(root) as base:
            names = os.listdir(base)
    except OSError:
        return []
    items = []
    for name in names:
        try:
            with _episode(root, name) as (_, _, stamp, doc):
                items.append((stamp, doc))
        except Problem:
            continue
    return [doc for _, doc in sorted(items, key=lambda row: (row[0], row[1]["id"]), reverse=True)]


def _render(*args):
    # Keep the dashboard and offline tests independent of the movie dependencies.
    from . import studio

    return studio.generate(*args)


def _restore_morning(record):
    """Rebuild only a known job shape. A persisted running claim has no surviving worker."""
    if not isinstance(record, dict):
        return None
    ident, status = record.get("id"), record.get("status")
    if not isinstance(ident, str) or not re.fullmatch(r"[0-9a-f]{32}", ident):
        return None
    episode = error = None
    if status == "ready":
        episode = record.get("episode")
        if not isinstance(episode, str) or not IDENT.fullmatch(episode):
            return None
    elif status == "running":
        status, error = "failed", INTERRUPTED
    elif status == "failed":
        code = record.get("failure")
        error = MORNING_ERRORS.get(code, RENDER) if isinstance(code, str) else RENDER
    elif status != "cancelled":
        return None
    return {
        "id": ident,
        "trigger": "morning",
        "status": status,
        "phase": status.capitalize(),
        "progress": 1.0 if status == "ready" else 0.0,
        "episode": episode,
        "error": error,
    }


class Bridge:
    def __init__(self, support=SUPPORT, cache=CACHE, *, now=datetime.now, render=_render):
        self.support, self.cache = Path(support), Path(cache)
        self.films = self.cache / "films"
        self.now, self.render = now, render
        _private(self.support)
        _private(self.cache)
        self.token = _token(self.support)
        self.lock = threading.RLock()
        self.settings = brief.preferences({})
        self.first = self.last = None
        self.issue = self.schedule_issue = ""
        self.refreshing = False
        self.job = self.morning_job = self.worker = None
        self.cancelled = threading.Event()
        self.attempts = {"/youtube": [], "/refresh": []}
        self.personal = self._cached()
        self.checked = time.monotonic()
        self.path = self.support / "settings.json"
        try:
            raw = _read_json(None, self.path, MAX_BODY)
            settings = _preferences(raw["settings"])
            first = date.fromisoformat(raw["first"]) if raw["first"] else None
            last = date.fromisoformat(raw["last"]) if raw["last"] else None
            if settings["enabled"] != (first is not None):
                raise ValueError()
            self.settings, self.first, self.last = settings, first, last
            if last:
                self.morning_job = _restore_morning(raw.get("morningJob"))
        except FileNotFoundError:
            pass
        except (Problem, OSError, ValueError, TypeError, KeyError, RecursionError):
            self.schedule_issue = "Couldn’t read saved settings. Save them again to enable morning films."

    def _cached(self):
        try:
            data = market.cached(self.cache / "market")
            _encode(data)
            return data
        except (market.MarketError, OSError, ValueError, TypeError, RecursionError, OverflowError):
            self.issue = MARKET
            return None

    def _store(self, settings, first, last, morning):
        data = {"settings": settings, "first": first and first.isoformat(), "last": last and last.isoformat()}
        if morning:
            # The alert date and job identity are one atomic claim. Never persist provider text.
            record = {key: morning[key] for key in ("id", "status", "episode")}
            if morning["error"]:
                record["failure"] = next(
                    (code for code, message in MORNING_ERRORS.items() if message == morning["error"]),
                    "render",
                )
            data["morningJob"] = record
        _save(self.path, _encode(data))
        self.settings, self.first, self.last, self.morning_job = settings, first, last, morning
        self.schedule_issue = ""

    def configure(self, prefs):
        with self.lock:
            first = self.first
            if not prefs["enabled"]:
                first = None
            elif not first or self.settings["minute"] != prefs["minute"]:
                now = self.now()
                hour, minute = divmod(prefs["minute"], 60)
                alert = now.replace(hour=hour, minute=minute, second=0, microsecond=0)
                first = now.date() + timedelta(days=int(now > alert))
            self._store(prefs, first, self.last, self.morning_job)

    def tick(self):
        """Claim a local alert day before launching work, including across midnight."""
        with self.lock:
            if not self.settings["enabled"] or not self.first or self._running():
                return
            now = self.now()
            offset = now.hour * 60 + now.minute + 10 - self.settings["minute"]
            if offset < 0:
                return
            day = now.date() + timedelta(days=offset // 1440)
            if day < self.first or (self.last and day <= self.last):
                return
            try:
                self.start(self.settings, "morning", alert_day=day)
            except OSError:
                self.schedule_issue = STORAGE

    def state(self):
        with self.lock:
            if time.monotonic() - self.checked >= 60:
                self.personal = self._cached()
                self.checked = time.monotonic()
            state = {
                "personal": self.personal,
                "settings": self.settings,
                "job": self.job and self.job.copy(),
                "morningJob": self.morning_job and dict(self.morning_job, alertDate=self.last.isoformat()),
                "refreshing": self.refreshing,
                "issue": self.schedule_issue or self.issue,
            }
        # Take the job snapshot first. A ready job has already published its files.
        state["episodes"] = _library(self.films)
        morning = state["morningJob"]
        if (
            morning
            and morning["status"] == "ready"
            and not any(item["id"] == morning["episode"] for item in state["episodes"])
        ):
            morning.update(
                status="failed",
                phase="Failed",
                episode=None,
                progress=0.0,
                error="Your morning reel is no longer on the Mac. Open Reels to make a new one.",
            )
        return state

    def _limit(self, path):
        with self.lock:
            now = time.monotonic()
            recent = [t for t in self.attempts[path] if now - t < 60]
            if len(recent) >= 6:
                raise Problem(429, "rate_limit", "Please wait a minute before trying again.")
            self.attempts[path] = recent + [now]

    def _personal(self, refresh=False):
        try:
            # A standalone refresh must never change or cancel a concurrent film.
            callbacks = {} if refresh else {"progress": self._market_progress, "wait": self._market_wait}
            data = market.snapshot(self.cache / "market", refresh=refresh, **callbacks)
            if not isinstance(data, dict) or data.get("provider") != "Massive":
                raise market.MarketError(MARKET)
            _encode(data)  # A malformed refresh must leave the last usable edition intact.
        except Cancelled:
            raise
        except Exception:  # noqa: BLE001 — contain provider failures at the worker boundary
            with self.lock:
                self.issue = MARKET
            raise market.MarketError(MARKET) from None
        with self.lock:
            self.personal = data
            self.checked = time.monotonic()
            self.issue = "Showing the last saved market close." if data.get("stale") else ""
        return data

    def _refresh(self):
        try:
            self._personal(refresh=True)
        except market.MarketError:
            pass
        finally:
            with self.lock:
                self.refreshing = False

    def _running(self):
        return self.job is not None and self.job["status"] == "running"

    def start(self, prefs, trigger="manual", *, alert_day=None):
        with self.lock:
            if self._running():
                raise Problem(409, "busy", "A film is already in progress.")
            job = {
                "id": secrets.token_hex(16),
                "status": "running",
                "phase": "Preparing",
                "progress": 0.0,
                "episode": None,
                "error": None,
                "trigger": trigger,
            }
            if alert_day is not None:
                self._store(self.settings, self.first, alert_day, job)
            self.cancelled.clear()
            self.job = job
            self.worker = threading.Thread(target=self._generate, args=(prefs,), daemon=True)
            try:
                self.worker.start()
            except RuntimeError:
                self._finish(status="failed", phase="Failed", error=RENDER)
            return self.job.copy()

    def _finish(self, **changes):
        # Hold the same lock through publication so a manual job cannot replace this result,
        # and persist current settings even if the user edited them during the render.
        with self.lock:
            self.job.update(**changes)
            if self.job is self.morning_job:
                try:
                    self._store(self.settings, self.first, self.last, self.morning_job)
                except OSError:
                    self.schedule_issue = STORAGE

    def _progress(self, phase, fraction):
        with self.lock:
            if self.cancelled.is_set():
                raise Cancelled()
            if phase in PHASES:
                self.job["phase"] = phase
            self.job["progress"] = min(1.0, max(self.job["progress"], fraction))

    def _market_progress(self, stage, completed):
        if type(stage) is str and type(completed) is int:
            phase = MARKET_STEPS.get((stage, completed))
            if phase:
                self._progress(phase, 0.02 + 0.04 * completed / PRICE_COUNT)

    def _market_wait(self, seconds):
        if self.cancelled.wait(seconds):
            raise Cancelled()

    def _generate(self, prefs):
        error = RENDER
        try:
            replay = prefs["edition"] == "replay"
            with self.lock:
                self.job["phase"] = "Loading replay" if replay else "Checking prices"
                morning = self.job["trigger"] == "morning" and prefs["edition"] == "personal"
            self._progress(None, 0.02)
            if morning:
                # Read once without the job lock. The schedule and saved Mac choices stay intact.
                from . import phone_publication

                prefs = phone_publication.morning_preferences(self.support, prefs)
            snapshot = market.historical() if replay else self._personal()
            self._progress(None, 0.05)
            _private(self.films)
            episode = self.render(snapshot, prefs, self.films, self._progress)
            self._finish(status="ready", phase="Ready", progress=1.0, episode=episode["id"])
        except Cancelled:
            pass
        except market.MarketError:
            error = REPLAY if replay else MARKET
        except OSError as exc:
            if exc.errno in (errno.ENOSPC, errno.EDQUOT, errno.EACCES, errno.EROFS):
                error = STORAGE
        except Exception:  # noqa: BLE001 — renderer errors can include private data
            error = RENDER
        else:
            if not replay:
                # Outside the job lock. A missing folder or failed sync cannot undo a ready reel.
                try:
                    from . import phone_publication

                    phone_publication.publish(self, snapshot, prefs, episode)
                except Exception:  # noqa: BLE001 — never forward a local path or provider text
                    pass
            return
        with self.lock:
            if self.cancelled.is_set():
                self._finish(status="cancelled", phase="Cancelled")
            else:
                self._finish(status="failed", phase="Failed", error=error)

    def stop(self):
        with self.lock:
            self.cancelled.set()
            worker = self.worker
        if worker and worker.is_alive():
            worker.join(timeout=5)

    def post(self, path, body):
        if path in ("/settings", "/generate"):
            prefs = _preferences(body)
            if path == "/generate":
                return self.start(prefs)
            self.configure(prefs)
        elif path == "/refresh" and not body:
            with self.lock:
                if not self.refreshing:
                    self._limit(path)
                    thread = threading.Thread(target=self._refresh, daemon=True)
                    thread.start()
                    self.refreshing = True
        elif path == "/youtube" and body.keys() == {"url"}:
            self._limit(path)
            try:
                return inspire.analyze_youtube(body["url"], cache_dir=self.cache / "styles")
            except inspire.InspireError as exc:
                code = exc.code if exc.code in YOUTUBE_ERRORS else "analysis_failed"
                status, message = YOUTUBE_ERRORS[code]
                raise Problem(status, code, message) from None
            except (OSError, ValueError, RuntimeError):
                raise Problem(503, "network", YOUTUBE_ERRORS["network"][1]) from None
        elif path == "/cancel" and body.keys() == {"id"}:
            with self.lock:
                if not self.job or self.job["id"] != body["id"]:
                    raise Problem(404, "job_missing", "This job is no longer active.")
                if self._running():
                    self.cancelled.set()
                    self.job["phase"] = "Cancelling"
        elif path == "/delete" and body.keys() == {"id"}:
            with self.lock, _episode(self.films, body["id"]) as (base, folder, _, _):
                if set(os.listdir(folder)) != {*MEDIA, "episode.json"}:
                    raise Problem(409, "extra_files", "Check the film folder on the Mac before deleting.")
                try:
                    for name in (*MEDIA, "episode.json"):
                        os.unlink(name, dir_fd=folder)
                    os.rmdir(body["id"], dir_fd=base)
                except OSError:
                    raise Problem(500, "storage", STORAGE) from None
        elif path in ("/refresh", "/youtube", "/delete", "/cancel"):
            raise Problem(400, "invalid_body", "Check the request fields.")
        else:
            raise Problem(404, "not_found", "Unknown request.")
        return {"ok": True}


class Handler(BaseHTTPRequestHandler):
    timeout = 10
    server_version = "CastleAM"
    sys_version = ""

    def log_message(self, *args):
        # An invalid URL, request line or header can contain a secret.
        pass

    def _headers(self, status, mime, size):
        self.close_connection = True
        self.send_response(status)
        self.send_header("Content-Type", mime)
        self.send_header("Content-Length", str(size))
        self.send_header("Cache-Control", "no-store")
        self.send_header("Connection", "close")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.end_headers()

    def _json(self, body, status=200):
        data = _encode(body)
        self._headers(status, "application/json; charset=utf-8", len(data))
        if self.command != "HEAD":
            self.wfile.write(data)

    def send_error(self, code, *args, **kwargs):
        # Override the standard HTML error pages, including parser errors.
        if self.request_version == "HTTP/0.9":
            self.request_version = "HTTP/1.0"
        if code == 501:
            self._json({"error": "Use GET or POST.", "code": "method"}, 405)
        else:
            self._json({"error": "Invalid HTTP request.", "code": "bad_request"}, code)

    def parse_request(self):
        if not super().parse_request():
            return False
        self.app = self.server.app
        port = self.server.server_port
        hosts = self.headers.get_all("Host", [])
        auth = self.headers.get_all("Authorization", [])
        if self.request_version == "HTTP/0.9" or self.raw_requestline.split()[1].startswith(b"//"):
            self.send_error(400)
        elif len(hosts) != 1 or hosts[0].lower() not in (f"127.0.0.1:{port}", f"localhost:{port}"):
            self._json({"error": "Use the local Castle AM server.", "code": "host"}, 403)
        elif "Origin" in self.headers:
            self._json({"error": "Use the Castle AM app.", "code": "origin"}, 403)
        elif len(auth) != 1 or not secrets.compare_digest(
            auth[0].encode("latin-1"), b"Bearer " + self.app.token.encode()
        ):
            self._json({"error": "Reconnect the app to Castle AM on the Mac.", "code": "unauthorized"}, 401)
        elif "Transfer-Encoding" in self.headers or len(self.headers.get_all("Content-Length", [])) > 1:
            self.send_error(400)
        else:
            return True
        return False

    def _body(self):
        length = self.headers.get("Content-Length")
        if length is None:
            raise Problem(411, "length_required", "Send a JSON request with a length.")
        if not re.fullmatch(r"[0-9]{1,12}", length):
            raise Problem(400, "invalid_length", "Invalid request size.")
        size = int(length)
        if size > MAX_BODY:
            raise Problem(413, "too_large", "This request is too large.")
        if (
            len(self.headers.get_all("Content-Type", [])) != 1
            or self.headers.get_content_type() != "application/json"
        ):
            raise Problem(415, "content_type", "Send JSON in UTF-8.")
        try:
            raw = self.rfile.read(size)
            if len(raw) != size:
                raise ValueError()
            return _decode(raw)
        except (ValueError, TypeError, RecursionError, OverflowError):
            raise Problem(400, "invalid_json", "Send one valid JSON object.") from None

    def _dispatch(self):
        try:
            if self.command == "POST":
                self._json(self.app.post(self.path, self._body()))
            elif self.path == "/state":
                self._json(self.app.state())
            elif self.path == "/job":
                with self.app.lock:
                    job = self.app.job and self.app.job.copy()
                self._json({"job": job})
            elif match := re.fullmatch(r"/file/([a-zA-Z0-9_-]{1,64})/(cover\.jpg|film\.mp4)", self.path):
                ident, name = match.groups()
                with _episode(self.app.films, ident) as (_, folder, _, _):
                    handle = _file(folder, name)
                with handle:
                    self._headers(200, MEDIA[name], os.fstat(handle.fileno()).st_size)
                    shutil.copyfileobj(handle, self.wfile, 128 * 1024)
            else:
                raise Problem(404, "not_found", "Unknown request.")
        except Problem as problem:
            self._json(problem.body, problem.status)
        except (ConnectionError, TimeoutError):
            self.close_connection = True
        except OSError:
            self._json({"error": STORAGE, "code": "storage"}, 500)
        except Exception:  # noqa: BLE001 — keep unexpected failures out of the HTTP response
            self._json({"error": "Castle AM couldn’t complete the request.", "code": "internal"}, 500)

    do_GET = do_POST = _dispatch


class Server(ThreadingHTTPServer):
    """One process owns the local port and checks the morning clock while serving."""

    def __init__(self, app=None, *, port=PORT):
        super().__init__(("127.0.0.1", port), Handler)
        try:
            self.app = app or Bridge()
        except Exception:
            self.server_close()
            raise
        self.next_tick = 0

    def server_bind(self):
        # HTTPServer normally performs a hostname lookup. Loopback needs none.
        TCPServer.server_bind(self)
        self.server_name, self.server_port = self.server_address

    def service_actions(self):
        if time.monotonic() >= self.next_tick:
            self.next_tick = time.monotonic() + 1
            self.app.tick()

    def handle_error(self, request, client_address):
        # Disconnected clients must never print request data or a traceback.
        pass

    def server_close(self):
        super().server_close()
        if hasattr(self, "app"):
            self.app.stop()


def main():
    try:
        with Server() as server:
            print("Castle AM is ready. Press Control-C to stop.", flush=True)
            server.serve_forever()
    except KeyboardInterrupt:
        return 0
    except Exception:  # noqa: BLE001 — never print a raw exception on startup
        print("Castle AM couldn’t start. Check the local port and Mac storage.", flush=True)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())

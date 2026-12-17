"""Opt-in Mac publication of the exact personal reel that just finished rendering."""

from __future__ import annotations

import fcntl
import hashlib
import os
import re
import secrets
import stat
import sys
from contextlib import contextmanager
from datetime import date
from pathlib import Path

from . import bridge, brief, market
from tools import export_phone_brief as phone

CONFIG = "phone-folder.json"
LATEST = "Latest.castlebrief"
MORNING_STYLE = "MorningStyle.json"
STYLE_FIELDS = ("style", "voice", "music", "length")
MAX_STYLE = 4096
FOLDER_FILES = {".DS_Store", LATEST, MORNING_STYLE}
# macOS sys/stat.h. Some system Python versions omit this flag.
SF_DATALESS = getattr(stat, "SF_DATALESS", 0x40000000)
RESULTS = {
    "waiting": "Waiting for the next personal reel.",
    "writing": "An update is in progress or was interrupted. The next render will check it.",
    "saved": "Saved on this Mac. Check Files on iPhone to confirm sync.",
    "skipped": "Couldn’t confirm the latest close and reel. Refresh prices and make a personal reel.",
    "blocked": "Check that the folder is available, private and unchanged, and that the Mac has free space.",
}


def _check(ok):
    if not ok:
        raise ValueError("Invalid iPhone sharing configuration.")


def _owner(info, mode):
    _check(info.st_uid == os.getuid() and stat.S_IMODE(info.st_mode) == mode)


@contextmanager
def _lock(support):
    # A separate lock survives atomic replacement of the local configuration.
    with bridge._directory(support) as root:
        _owner(os.fstat(root), 0o700)
        fd = os.open(".phone-folder.lock", os.O_RDWR | os.O_CREAT | os.O_NOFOLLOW | os.O_NONBLOCK,
                     0o600, dir_fd=root)
        try:
            info = os.fstat(fd)
            _owner(info, 0o600)
            _check(stat.S_ISREG(info.st_mode) and info.st_nlink == 1 and info.st_size == 0)
            fcntl.flock(fd, fcntl.LOCK_EX)
            yield
        finally:
            os.close(fd)


def _order(record):
    _check(isinstance(record["day"], str) and isinstance(record["created"], str))
    return date.fromisoformat(record["day"]), market._timestamp(record["created"])


def status(support):
    """Read only the owner's local consent record. No writes or provider access."""
    try:
        with bridge._directory(support) as root:
            _owner(os.fstat(root), 0o700)
            with bridge._file(root, CONFIG) as file:
                _owner(os.fstat(file.fileno()), 0o600)
                raw = file.read(bridge.MAX_BODY + 1)
    except FileNotFoundError:
        return None
    _check(len(raw) <= bridge.MAX_BODY)
    state = bridge._decode(raw)
    _check(set(state) == {"grant", "path", "device", "inode", "last", "pending", "result"})
    _check(re.fullmatch("[0-9a-f]{32}", state["grant"]) and state["result"] in RESULTS)
    _check(type(state["device"]) is int and type(state["inode"]) is int)
    _check(Path(state["path"]).is_absolute() and state["path"].isprintable())
    pending = state["pending"]
    if pending is not None:
        _check(set(pending) == {"file", "inode", "record"})
        _check(re.fullmatch(r"\.castle-[0-9a-f]{32}\.tmp", pending["file"]) and type(pending["inode"]) is int)
    for record in (state["last"], pending and pending["record"]):
        if record is not None:
            _check(set(record) == {"day", "created", "digest"} and re.fullmatch("[0-9a-f]{64}", record["digest"]))
            _order(record)
    return state


def _save(support, state):
    bridge._save(support / CONFIG, bridge._encode(state))


def destination(path):
    """Resolve once for display before consent. Reject redirects on subsequent use."""
    path = Path(path).expanduser()
    _check(path.is_absolute() and not path.is_symlink() and str(path).isprintable())
    path = path.resolve(strict=True)
    _check(not path.is_relative_to(phone.ROOT.resolve()) and path != Path.home().resolve())
    return path


def enable(support, path):
    """Called only after the owner accepts the privacy notice for this exact folder."""
    _check(destination(path) == path and not path.is_relative_to(support.resolve()))
    bridge._private(support)
    with _lock(support), bridge._directory(path) as folder:
        _check(status(support) is None)
        info = os.fstat(folder)
        _check(info.st_uid == os.getuid() and not (info.st_mode & 0o022))
        _check(not (set(os.listdir(folder)) - {".DS_Store"}))
        os.fchmod(folder, 0o700)
        _owner(os.fstat(folder), 0o700)
        _save(support, dict(grant=secrets.token_hex(16), path=str(path), device=info.st_dev, inode=info.st_ino,
                            last=None, pending=None, result="waiting"))


def disable(support):
    """Revocation never needs access to the synced folder or deletes exported copies."""
    if status(support) is not None:
        with _lock(support):
            if status(support) is not None:
                (support / CONFIG).unlink()


@contextmanager
def _shared_folder(state):
    path = Path(state["path"])
    _check(not (getattr(path.lstat(), "st_flags", 0) & SF_DATALESS))
    _check(destination(path) == path)
    with bridge._directory(path) as folder:
        info = os.fstat(folder)
        _owner(info, 0o700)
        _check((info.st_dev, info.st_ino) == (state["device"], state["inode"]))
        yield folder


def _preset(raw):
    _check(0 < len(raw) <= MAX_STYLE)
    doc = bridge._decode(raw)
    _check(type(doc.get("version")) is int and doc["version"] == 1)
    if set(doc) == {"version", "useMac"}:
        _check(doc["useMac"] is True)
        return {}
    _check(set(doc) == {"version", *STYLE_FIELDS})
    _check(type(doc["style"]) is dict and set(doc["style"]) == set(brief.STYLE_KEYS))
    validated = brief.preferences(doc)
    return {key: validated[key] for key in STYLE_FIELDS}


def morning_preferences(support, prefs):
    """Take one snapshot for this scheduled personal render. Never edit Mac settings."""
    if prefs.get("edition") != "personal":
        return prefs
    try:
        state = status(support)
        if state is None:
            return prefs
        with _shared_folder(state) as folder:
            names = set(os.listdir(folder))
            # Also enforce exact casing on case-insensitive volumes.
            _check(MORNING_STYLE in names and not names - FOLDER_FILES)
            info = os.stat(MORNING_STYLE, dir_fd=folder, follow_symlinks=False)
            _check(stat.S_ISREG(info.st_mode) and info.st_uid == os.getuid() and info.st_nlink == 1)
            _check(stat.S_IMODE(info.st_mode) in (0o600, 0o644) and 0 < info.st_size <= MAX_STYLE)
            _check(not (getattr(info, "st_flags", 0) & SF_DATALESS))
            with bridge._file(folder, MORNING_STYLE) as handle:
                opened = os.fstat(handle.fileno())
                _check(_identity(opened) == _identity(info) and not (getattr(opened, "st_flags", 0) & SF_DATALESS))
                raw = handle.read(MAX_STYLE + 1)
                _check(len(raw) == info.st_size and _identity(os.fstat(handle.fileno())) == _identity(info))
            _check(_identity(os.stat(MORNING_STYLE, dir_fd=folder, follow_symlinks=False)) == _identity(info))
            overrides = _preset(raw)
        current = status(support)
        if overrides and current and current["grant"] == state["grant"]:
            return dict(prefs, **overrides)
    except Exception:  # noqa: BLE001 — preserve Mac rendering if a synced preset is unavailable
        pass
    return prefs


def _media(folder, name, limit):
    with bridge._file(folder, name) as handle:
        size = os.fstat(handle.fileno()).st_size
        _check(0 < size <= limit)
        data = handle.read(size + 1)
        _check(len(data) == size)
        return data


def _package(companion, snapshot, prefs, episode):
    now = companion.now().astimezone(market.UTC)
    state = dict(personal=snapshot, settings=prefs, episodes=[episode], issue="", refreshing=False)
    close = phone.ledger(state, now)
    film = phone.select_film(state, close, now)
    _check(all(film[key] == prefs[key] for key in STYLE_FIELDS))
    with bridge._episode(companion.films, film["id"]) as (_, folder, _, saved):
        _check(saved == episode)
        video = _media(folder, "film.mp4", phone.MAX_MOVIE)
        cover = _media(folder, "cover.jpg", phone.MAX_COVER)
    data = phone.package(close, film, video, cover, companion.token.encode())
    record = dict(day=close["asOf"], created=film["createdAt"], digest=hashlib.sha256(data).hexdigest())
    return record, data


def _identity(info):
    return info.st_dev, info.st_ino, info.st_ctime_ns, info.st_size, info.st_nlink


def _discard_stage(folder, pending):
    # Never delete a different object left at our temporary name.
    try:
        info = os.stat(pending["file"], dir_fd=folder, follow_symlinks=False)
    except FileNotFoundError:
        return
    _owner(info, 0o600)
    _check(stat.S_ISREG(info.st_mode) and info.st_ino == pending["inode"])
    if info.st_nlink != 1:
        latest = os.stat(LATEST, dir_fd=folder, follow_symlinks=False)
        _check(info.st_nlink == 2 and os.path.samestat(info, latest))
    os.unlink(pending["file"], dir_fd=folder)


def _previous(folder, state):
    pending = state["pending"]
    if pending:
        _discard_stage(folder, pending)
    # Never infer ownership from a name, extension, or a parseable brief alone.
    _check(not (set(os.listdir(folder)) - FOLDER_FILES))
    try:
        file = bridge._file(folder, LATEST)
    except FileNotFoundError:
        return None
    with file:
        info = os.fstat(file.fileno())
        _owner(info, 0o600)
        _check(state["last"] or state["pending"])
        _check(info.st_size <= phone.MAX_MOVIE + phone.MAX_COVER + 2 * phone.MAX_JSON + phone.MIB)
        digest = hashlib.sha256()
        for _ in range((info.st_size + phone.MIB - 1) // phone.MIB):
            digest.update(file.read(phone.MIB))
        _check(_identity(os.fstat(file.fileno())) == _identity(info))
    # Recover a crash between installing the file and acknowledging it locally.
    for candidate in (state["last"], pending and pending["record"]):
        if candidate and candidate["digest"] == digest.hexdigest():
            state.update(last=candidate, pending=None, result="saved")
            return _identity(info)
    raise ValueError("Unrecognized file.")


def _create_only(folder, temp):
    if sys.platform != "darwin":
        os.link(temp, LATEST, src_dir_fd=folder, dst_dir_fd=folder, follow_symlinks=False)
        return
    # Use macOS's exclusive rename so the sync provider need not support hard links.
    from ctypes import CDLL, c_char_p, c_int, c_uint, get_errno

    rename = CDLL(None, use_errno=True).renameatx_np
    rename.argtypes = [c_int, c_char_p, c_int, c_char_p, c_uint]
    if rename(folder, os.fsencode(temp), folder, os.fsencode(LATEST), 0x4):  # RENAME_EXCL
        raise OSError(get_errno(), "Couldn’t install the first brief.")


def _install(folder, previous, data, record, support, state):
    temp = ".castle-" + secrets.token_hex(16) + ".tmp"
    fd = os.open(temp, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600, dir_fd=folder)
    pending = dict(file=temp, inode=os.fstat(fd).st_ino, record=record)
    try:
        with os.fdopen(fd, "wb") as file:
            os.fchmod(fd, 0o600)
            # Journal the digest and temporary file identity before writing private data.
            state.update(pending=pending, result="writing")
            _save(support, state)
            file.write(data)
            file.flush()
            os.fsync(fd)
            info = _identity(os.fstat(fd))
        _check(_identity(os.stat(temp, dir_fd=folder, follow_symlinks=False)) == info)
        if previous is None:
            # Create-only even if a different app adds a file while we are writing.
            _create_only(folder, temp)
        else:
            _check(_identity(os.stat(LATEST, dir_fd=folder, follow_symlinks=False)) == previous)
            os.replace(temp, LATEST, src_dir_fd=folder, dst_dir_fd=folder)
    finally:
        _discard_stage(folder, pending)


def _publish(support, state, record, data):
    with _shared_folder(state) as folder:
        previous = _previous(folder, state)
        if state["last"] and _order(record) <= _order(state["last"]):
            return
        _install(folder, previous, data, record, support, state)
        state.update(last=record, pending=None, result="saved")


def publish(companion, snapshot, prefs, episode):
    """Called only for a successful render. Never pick a different film from the library."""
    if prefs.get("edition") != "personal":
        return
    support = companion.support
    consent = status(support)
    if consent is None:
        return
    try:
        prepared = _package(companion, snapshot, prefs, episode)
    except Exception:  # noqa: BLE001 — failed validation must not expose private input
        prepared = None
    with _lock(support):
        # Opt-out or a different destination during packaging cancels this publication.
        state = status(support)
        if state is None or state["grant"] != consent["grant"]:
            return
        if prepared is None:
            state["result"] = "skipped"
        else:
            try:
                _publish(support, state, *prepared)
            except (OSError, ValueError, RuntimeError):
                state["result"] = "blocked"
        _save(support, state)

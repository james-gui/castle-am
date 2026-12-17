"""Prepare one private Castle AM brief for offline viewing on your own iPhone."""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import plistlib
import re
import tempfile
from datetime import datetime
from http.client import HTTPConnection, HTTPException
from pathlib import Path
from struct import error as StructError, unpack_from
from urllib.parse import unquote, urlsplit

if __name__ == "__main__" and not __package__:
    import sys

    sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from server import bridge, brief, market
from tools import run_simulator

MIB = 1024 * 1024
MAX_STATE, MAX_JSON, MAX_MOVIE, MAX_COVER = 16 * MIB, 2 * MIB, 80 * MIB, 3 * MIB
ROOT = Path(__file__).resolve().parents[1]
PRICE_SOURCE = "https://massive.com/docs/rest/stocks/aggregates/custom-bars"
OFFLINE = "Open Run Castle.command on this Mac and leave its companion running."
REFRESH = "Refresh prices and news in Castle AM and wait for a confirmed Massive close."
RENDER = "Create a personal reel for the latest close in Castle AM and wait for it to finish."
INVALID = "The saved brief could not be verified. Refresh the close and make a new personal reel."
FAILED = "Couldn’t read a complete brief from Castle AM. Check the companion and try again."
PRIVATE = "Choose a new .castlebrief file outside the project in an existing private folder."
# Only studio-generated identifiers are portable. They cannot collide with the bundled replays.
GENERATED = re.compile(r"[0-9a-f]{32}")
UNSAFE = re.compile(
    r"(?i)(?:[\x00-\x1f\x7f\\]|://|(?:^|\s)~/|/(?:users|home|private|tmp|var|volumes)/"
    r"|\bbearer\s|\b(?:access[_-]?token|api[_-]?key|authorization|password|token)\s*[:=]|[a-f0-9]{64})"
)


class ExportError(Exception):
    """Only fixed instructions, never provider responses, headers or exception text."""


def require(ok, message=INVALID):
    if not ok:
        raise ExportError(message)


def get(token, path, mime, limit):
    # Direct loopback only. HTTPConnection neither follows redirects nor reads proxy settings.
    connection = HTTPConnection("127.0.0.1", bridge.PORT, timeout=15)
    try:
        connection.request("GET", path, headers={"Authorization": b"Bearer " + token})
        response = connection.getresponse()
        size = response.getheader("Content-Length", "")
        require(
            response.status == 200
            and response.getheader("Server", "").strip() == "CastleAM"
            and response.getheader("Content-Type", "").split(";")[0] == mime
            and response.getheader("Transfer-Encoding") is None
            and response.getheader("Content-Encoding") is None
            and re.fullmatch(r"[0-9]{1,9}", size)
            and 0 < int(size) <= limit,
            FAILED,
        )
        data = response.read(int(size))
        require(len(data) == int(size), FAILED)
        return data
    finally:
        connection.close()


def ledger(state, now):
    raw = state.get("personal")
    require(
        isinstance(raw, dict)
        and raw.get("provider") == "Massive"
        and raw.get("stale") is False
        and state.get("issue") == ""
        and state.get("refreshing") is False
        and raw.get("asOf") == market._last_close(now).isoformat()
        and 0 <= market._age(raw, now) < 86400,
        REFRESH,
    )
    # Rebuild the ledger from the fixed basket. This also drops provider/debug fields
    # nested inside a holding, and checks all totals by the companion's cent rounding.
    dates = raw["dates"]
    require(2 <= len(dates) <= 373 and sorted(set(dates)) == dates)
    prices = {}
    for holding in raw["holdings"]:
        symbol, series = holding["symbol"], holding["history"]
        require(symbol not in prices and symbol in market.SHARES)
        require(market.SHARES[symbol] == (holding["name"], holding["shares"]))
        require(len(series) == len(dates) and all(type(n) in (int, float) for n in series))
        prices[symbol] = dict(zip(dates, series))
    result = market._summary(prices, [], provider="Massive", fetched=market._timestamp(raw["fetchedAt"]))
    require(all(result[k] == raw[k] for k in ("lead", "previousDate", "total", "previousTotal", "change", "history")))
    require(raw["priceSource"] == PRICE_SOURCE)
    result["priceSource"] = PRICE_SOURCE
    return result


def text(value, limit):
    require(isinstance(value, str) and 0 < len(value) <= limit and not UNSAFE.search(value))
    return value


def citation(article, symbol):
    # Preserve attribution only for the stories actually used in the film.
    # Provider URLs sometimes contain tracking data. Never transfer query strings or fragments.
    url = article["url"]
    require(isinstance(url, str) and len(url) <= 2048 and not re.search(r"[\s\\\x00-\x1f]", url))
    parts = urlsplit(url)
    require(
        parts.scheme == "https" and parts.hostname and parts.netloc.lower() == parts.hostname
        and re.fullmatch(r"(?:[a-z0-9][a-z0-9-]{0,62}\.)+[a-z]{2,63}", parts.hostname)
        and not parts.hostname.endswith((".local", ".internal", ".localhost", ".lan"))
        and not UNSAFE.search(unquote(parts.path))
        and article["symbol"] == symbol
        and article["id"] == hashlib.sha256(url.encode()).hexdigest()[:24]
    )
    public = parts._replace(query="", fragment="").geturl()
    return dict(
        id=hashlib.sha256(public.encode()).hexdigest()[:24], symbol=symbol, url=public,
        title=text(article["title"], 512), source=text(article["source"], 100), summary="",
        publishedAt=market._iso(market._timestamp(article["publishedAt"])),
    )


def select_film(state, close, now):
    prefs = brief.preferences(state["settings"])
    candidates = []
    for row in state["episodes"]:
        if not all(row.get(k) == close[k] for k in ("provider", "asOf", "lead", "total", "change")):
            continue
        require(all(type(row[k]) in (int, float) for k in ("total", "change")))
        require(isinstance(row["id"], str) and bridge.IDENT.fullmatch(row["id"]))
        # A folder may also contain explicitly named studio previews alongside generated reels.
        if not GENERATED.fullmatch(row["id"]):
            continue
        created = market._timestamp(row["createdAt"])
        require(created.date().isoformat() >= close["asOf"] and created <= now)
        matches = all(row[k] == prefs[k] for k in ("style", "voice", "length", "music"))
        candidates.append(((matches, created, row["id"]), row))
    require(candidates, RENDER)
    _, row = max(candidates, key=lambda pair: pair[0])
    require(sum(other["id"] == row["id"] for other in state["episodes"]) == 1)
    style = brief.preferences({k: row[k] for k in ("style", "voice", "music", "length")})
    duration = row["duration"]
    require(type(duration) in (float, int) and 0 < duration <= 3600)
    require(row["director"] in ("Studio", "Astra", "Studio fallback"))
    require(isinstance(row["chapters"], list) and 1 <= len(row["chapters"]) <= 64)
    chapters, end = [], 0
    for part in row["chapters"]:
        at, length = part["at"], part["duration"]
        require(type(at) in (float, int) and type(length) in (float, int) and length > 0)
        require(abs(at - end) < 0.01 and 0 <= at < duration)
        end = at + length
        require(part["id"] in ("intro", "lead", "news", "second", "recap", "outro"))
        require(part["symbol"] in market.SHARES)
        chapter = dict(id=part["id"], symbol=part["symbol"], at=at, duration=length,
                       text=text(part["text"], 1024), title=text(part["title"], 256), stat=text(part["stat"], 100))
        if part.get("source") is not None:
            chapter["source"] = citation(part["source"], part["symbol"])
            if chapter["source"] not in close["news"]:
                close["news"].append(chapter["source"])
        chapters.append(chapter)
    require(abs(end - duration) < 0.01)
    return dict(
        id=row["id"], createdAt=market._iso(market._timestamp(row["createdAt"])),
        asOf=close["asOf"], provider="Massive", lead=close["lead"], change=close["change"], total=close["total"],
        title=text(row["title"], 256), director=row["director"], duration=duration, chapters=chapters,
        **{k: style[k] for k in ("style", "voice", "music", "length")},
    )


def metadata(token):
    state = bridge._decode(get(token, "/state", "application/json", MAX_STATE))
    now = datetime.now(market.UTC)
    close = ledger(state, now)
    film = select_film(state, close, now)
    return close, film


def boxes(data):
    # The local renderer writes small, ordinary ISO BMFF boxes (no extended sizes).
    for _ in range(64):
        if not data:
            return
        size, kind = unpack_from(">I4s", data)
        require(8 <= size <= len(data))
        yield kind, data[8:size]
        data = data[size:]
    require(not data)


def box(data, kind):
    match, = [body for tag, body in boxes(data) if tag == kind]
    return match


def verify_media(video, cover, duration):
    # Inspect the track descriptions, not just an "avc1" string in the file brand.
    movie = memoryview(video)
    require([tag for tag, _ in boxes(movie)] == [b"ftyp", b"moov", b"free", b"mdat"])
    require(len(box(movie, b"mdat")) > 1024 and not box(movie, b"free"))
    moov = box(movie, b"moov")
    require([tag for tag, _ in boxes(moov)] == [b"mvhd", b"trak", b"trak", b"udta"])
    # The only movie metadata from our encoder is its version. No locations, tags or attachments.
    meta = box(box(moov, b"udta"), b"meta")
    (tag, encoder), = boxes(box(meta[4:], b"ilst"))
    require(tag == b"\xa9too" and re.fullmatch(rb"Lavf[0-9.]+", box(encoder, b"data")[8:]))
    scale, units = unpack_from(">II", box(moov, b"mvhd"), 12)
    require(scale and abs(units / scale - duration) < 0.1)
    codecs = []
    for kind, track in boxes(moov):
        if kind != b"trak":
            continue
        info = box(box(track, b"mdia"), b"minf")
        # Exactly one self-contained data reference. Never send external media paths.
        ref = box(box(info, b"dinf"), b"dref")
        require(ref == bytes.fromhex("00000000 00000001 0000000c 75726c20 00000001"))
        entries = box(box(info, b"stbl"), b"stsd")
        (codec, sample), = boxes(entries[8:])
        codecs.append(codec)
        if codec == b"avc1":
            width, height = unpack_from(">HH", sample, 24)
            require(width in (360, 540, 720, 1080) and width * 16 == height * 9)
            require(box(sample[78:], b"avcC")[0] == 1)
    require(codecs == [b"avc1", b"mp4a"])
    require(cover.startswith(b"\xff\xd8\xff\xe0\x00\x10JFIF\0") and cover.endswith(b"\xff\xd9"))
    require(b"\xff\xe1" not in cover and b"\xff\xfe" not in cover)
    frame = cover.index(b"\xff\xc0")
    require(unpack_from(">HH", cover, frame + 5) == (height, width))


def encode(document):
    data = json.dumps(document, ensure_ascii=False, allow_nan=False, separators=(",", ":")).encode()
    require(len(data) <= MAX_JSON)
    return data


def package(close, film, video, cover, token):
    """Shared format and checks for an authenticated export or a just-rendered local reel."""
    require(0 < len(video) <= MAX_MOVIE and 0 < len(cover) <= MAX_COVER)
    verify_media(video, cover, film["duration"])
    payload = dict(version=1, market=encode(close), episode=encode(film), video=video, cover=cover)
    data = plistlib.dumps(payload, fmt=plistlib.FMT_BINARY)
    require(all(marker not in data for marker in (token, b"Bearer ", b"file://", b"/Users/", b"/private/")))
    return data


def target(output, day):
    path = Path(output).expanduser() if output else Path.home() / "Downloads" / f"Castle AM {day}.castlebrief"
    parent = path.parent.resolve()
    require(
        path.suffix == ".castlebrief" and parent.is_dir() and not parent.is_relative_to(ROOT.resolve()),
        PRIVATE,
    )
    destination = parent / path.name
    if os.path.lexists(destination):
        raise FileExistsError
    return destination


def export(output=None):
    if not run_simulator.probe():
        raise ExportError(OFFLINE)
    token = run_simulator.pairing_token()
    close, film = metadata(token)
    destination = target(output, close["asOf"])
    base = "/file/" + film["id"] + "/"
    video = get(token, base + "film.mp4", "video/mp4", MAX_MOVIE)
    cover = get(token, base + "cover.jpg", "image/jpeg", MAX_COVER)
    data = package(close, film, video, cover, token)
    # A refresh, deletion or later render can race a large download.
    require(metadata(token) == (close, film), "The close or selected reel changed. Run the export again.")
    # Create-only publication avoids following or replacing an existing file or symlink.
    with tempfile.NamedTemporaryFile(dir=destination.parent) as temp:
        os.fchmod(temp.fileno(), 0o600)
        temp.write(data)
        temp.flush()
        os.fsync(temp.fileno())
        os.link(temp.name, destination)
    return destination


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, help="New .castlebrief path (default: Downloads)")
    args = parser.parse_args(argv)
    try:
        destination = export(args.output)
    except ExportError as exc:
        parser.exit(1, str(exc) + "\n")
    except FileExistsError:
        parser.exit(1, "This file already exists. Move it or choose a new --output path.\n")
    except (ValueError, KeyError, IndexError, TypeError, ArithmeticError, AttributeError,
            RecursionError, StructError, market.MarketError):
        parser.exit(1, INVALID + "\n")
    except (HTTPException, OSError):
        parser.exit(1, FAILED + " " + PRIVATE + "\n")
    except RuntimeError:
        parser.exit(1, PRIVATE + "\n")
    print("Saved", destination)
    print("Keep this brief private. Transfer it to your own iPhone and open it in Castle AM.")


if __name__ == "__main__":
    main()

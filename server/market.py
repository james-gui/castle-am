"""Local Castle AM market data. No credentials, raw data, or network calls on import."""

from __future__ import annotations

import argparse
import fcntl
import getpass
import hashlib
import html
import http.client
import json
import math
import os
import re
from pathlib import Path
import ssl
import subprocess
import tempfile
import threading
import time
from contextlib import contextmanager
from datetime import date, datetime, time as wall_time, timedelta, timezone
from decimal import Decimal, ROUND_HALF_UP
from urllib.parse import urlencode, urlsplit
from zoneinfo import ZoneInfo

# A direct launch needs the same sibling modules as "python -m server.market".
if __name__ == "__main__" and not __package__:
    import sys

    sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
    __package__ = "server"

from .brief import select_report

UTC = timezone.utc
EASTERN = ZoneInfo("America/New_York")
ROOT = Path(__file__).resolve().parent
DEFAULT_CACHE = Path.home() / "Library/Caches/CastleAM/market"
SHARES = {
    "AMZN": ("Amazon", 24),
    "AAPL": ("Apple", 22),
    "GOOGL": ("Alphabet", 15),
    "MSFT": ("Microsoft", 14),
    "META": ("Meta", 8),
    "NVDA": ("Nvidia", 28),
    "TSLA": ("Tesla", 12),
    "JPM": ("JPMorgan Chase", 15),
}
ALIASES = {
    "AMZN": ("amazon", "aws"),
    "AAPL": ("apple", "iphone"),
    "GOOGL": ("google", "alphabet", "waymo"),
    "MSFT": ("microsoft", "azure"),
    "META": ("meta", "facebook", "instagram"),
    "NVDA": ("nvidia",),
    "TSLA": ("tesla",),
    "JPM": ("jpmorgan", "jp morgan", "j.p. morgan"),
}
_KEYCHAIN_SERVICE = "com.jamesgui.castleam.benzinga"
_lock = threading.RLock()


class MarketError(Exception):
    """Safe to display. Never includes a provider response, request headers or private URL."""


def _iso(stamp):
    return stamp.astimezone(UTC).isoformat(timespec="seconds").replace("+00:00", "Z")


def _timestamp(raw):
    value = datetime.fromisoformat(raw.replace("Z", "+00:00"))
    if value.tzinfo is None:
        raise ValueError("A time zone is required")
    return value.astimezone(UTC)


def _key():
    value = os.environ.get("MASSIVE_API_KEY", "").strip()
    if not value:
        try:
            result = subprocess.run(
                ["/usr/bin/security", "find-generic-password", "-a", getpass.getuser(),
                 "-s", _KEYCHAIN_SERVICE, "-w"],
                capture_output=True, timeout=90, check=False,
            )
            if result.returncode == 0:
                value = result.stdout.decode("ascii", errors="ignore").strip()
        except (OSError, subprocess.TimeoutExpired):
            pass
    if len(value) < 8 or not value.isascii() or not value.isprintable() or " " in value:
        raise MarketError("Massive key unavailable. Check the Castle AM Keychain entry.")
    return value


def _storage(path):
    folder = Path(path).expanduser()
    folder.mkdir(parents=True, exist_ok=True, mode=0o700)
    return folder


def _read(path):
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None


def _write(path, value):
    # Writes are private even if an existing parent directory has broader permissions.
    temp = None
    try:
        with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as file:
            temp = Path(file.name)
            file.write(json.dumps(value, separators=(",", ":"), allow_nan=False).encode())
            file.flush()
            os.fsync(file.fileno())
        temp.replace(path)
    finally:
        if temp is not None:
            temp.unlink(missing_ok=True)


@contextmanager
def _exclusive(folder, waiting=None):
    # A generation job can be queued behind a manual refresh in this process
    # or a CLI fetch in another. Let it cancel without interrupting the owner.
    while not _lock.acquire(blocking=waiting is None):
        waiting()
    try:
        with (folder / "market.lock").open("a") as handle:
            flags = fcntl.LOCK_EX | (fcntl.LOCK_NB if waiting else 0)
            while True:
                try:
                    fcntl.flock(handle, flags)
                    break
                except BlockingIOError:
                    if waiting is None:
                        raise
                    waiting()
            yield
    finally:
        _lock.release()


def _reserve(folder, *, wait=None):
    """Keep a rolling five-request window shared across process restarts."""
    path = folder / "requests.json"
    while True:
        now = time.time()
        raw = _read(path)
        recent = sorted(t for t in (raw if isinstance(raw, list) else [])
                        if isinstance(t, (int, float)) and 0 <= now - t < 61)
        if len(recent) < 5:
            _write(path, recent + [now])
            return
        (wait or time.sleep)(max(0.1, recent[0] + 61 - now))


def _request(key, endpoint, options):
    # HTTPSConnection never follows a redirect to another server. No key in URLs.
    context = ssl.create_default_context()
    if not context.cert_store_stats().get("x509_ca") and Path("/etc/ssl/cert.pem").is_file():
        context.load_verify_locations("/etc/ssl/cert.pem")
    connection = http.client.HTTPSConnection("api.massive.com", timeout=15, context=context)
    try:
        headers = {"Authorization": "Bearer " + key, "Accept": "application/json",
                   "User-Agent": "CastleAM/1.0 (personal local demo)"}
        connection.request("GET", endpoint + "?" + urlencode(options), headers=headers)
        response = connection.getresponse()
        if response.status in (401, 403):
            raise MarketError("Massive returned " + str(response.status) +
                              ". Check the key and Stocks or News access.")
        if response.status == 429:
            raise MarketError("Massive rate limit reached. Please retry in a minute.")
        if response.status != 200:
            raise MarketError(f"Massive returned HTTP {response.status}.")
        body = response.read(8_000_000)
        if key.encode("ascii") in body:
            raise MarketError("Massive returned an unsafe response.")
        data = json.loads(body)
        if not isinstance(data, dict) or data.get("status") not in ("OK", "DELAYED"):
            raise MarketError("Massive did not return usable data.")
        return data
    except (OSError, ValueError, http.client.HTTPException):
        raise MarketError("Massive could not be reached or returned an invalid response.") from None
    finally:
        connection.close()


def _bars(payload, symbol, end):
    if payload.get("ticker") != symbol or payload.get("adjusted") is False:
        raise MarketError("Missing or incompatible bars for " + symbol + ".")
    series = {}
    try:
        for item in payload["results"]:
            # The start was midnight Eastern and changed to 21:00 on the prior
            # Eastern evening in Dec 2026. Both fall on the session date in UTC.
            day = datetime.fromtimestamp(item["t"] / 1000, UTC).date()
            close = float(item["c"])
            if not math.isfinite(close) or close <= 0 or day.isoformat() in series:
                raise MarketError("Invalid or duplicate daily close for " + symbol + ".")
            if day <= end:
                series[day.isoformat()] = close
    except (KeyError, TypeError, ValueError, OverflowError, OSError):
        raise MarketError("Incomplete bars for " + symbol + ".") from None
    if len(series) < 2:
        raise MarketError("Missing daily history for " + symbol + ".")
    if not _daily_pair(*sorted(series)[-2:]):
        raise MarketError("Missing consecutive trading closes for " + symbol + ".")
    return series


def _valid_series(series, target):
    if not isinstance(series, dict) or len(series) < 2:
        return False
    try:
        previous, latest = sorted(series)[-2:]
        return latest == target.isoformat() and _daily_pair(previous, latest) and all(
            date.fromisoformat(day).isoformat() == day
            and type(value) in (int, float) and math.isfinite(value) and value > 0
            for day, value in series.items()
        )
    except (ValueError, TypeError, OverflowError):
        return False


def _prepare(folder, stage, completed, progress, wait, *, cached=False):
    # Only send a fixed event name and the number already checked. Never pass
    # symbols, provider data, request details or a countdown to the job.
    def checking():
        if progress is not None:
            progress(stage, completed)

    def limited(seconds):
        if progress is not None:
            progress("limited", completed)
        (wait or time.sleep)(seconds)
        checking()

    checking()
    if not cached:
        _reserve(folder, wait=limited)


def _prices(folder, key, end, *, progress=None, wait=None):
    result = {}
    start = end - timedelta(days=372)
    for symbol in SHARES:
        path = folder / f"{symbol}.json"
        data = _read(path)
        valid = (isinstance(data, dict) and data.get("forDate") == end.isoformat()
                 and _valid_series(data.get("history"), end))
        _prepare(folder, "prices", len(result), progress, wait, cached=valid)
        if valid:
            result[symbol] = data["history"]
            continue
        payload = _request(key, f"/v2/aggs/ticker/{symbol}/range/1/day/{start}/{end}",
                           {"adjusted": "true", "sort": "asc", "limit": 5000})
        history = _bars(payload, symbol, end)
        _write(path, {"forDate": end.isoformat(), "history": history})
        result[symbol] = history
    return result


def _money(value):
    return Decimal(str(value)).quantize(Decimal("0.01"), rounding=ROUND_HALF_UP)


def _pct(part, base):
    return round(float(part * 100 / base), 6)


def _summary(prices, articles, *, provider, fetched, stale=False, notice=""):
    try:
        dates = sorted(set.intersection(*(set(prices[s]) for s in SHARES)))
        if len(dates) < 2 or any(date.fromisoformat(day).isoformat() != day for day in dates):
            raise ValueError()
        if provider == "Massive" and not _daily_pair(dates[-2], dates[-1]):
            raise MarketError("The holdings do not share two consecutive trading closes.")
        positions, totals = [], [Decimal(0) for _ in dates]
        for symbol, (name, shares) in SHARES.items():
            closes = [float(prices[symbol][d]) for d in dates]
            if any(not math.isfinite(px) or px <= 0 for px in closes):
                raise ValueError()
            # Sum positions in cents so the displayed ledger reconciles exactly.
            values = [_money(Decimal(str(px)) * shares) for px in closes]
            totals = [a + b for a, b in zip(totals, values)]
            current, previous = Decimal(str(closes[-1])), Decimal(str(closes[-2]))
            positions.append(dict(
                symbol=symbol, name=name, shares=shares, history=closes,
                price=closes[-1], previousPrice=closes[-2], value=float(values[-1]),
                change=float(values[-1] - values[-2]), changePct=_pct(current - previous, previous),
            ))
    except (KeyError, ValueError, TypeError, ArithmeticError):
        raise MarketError("Could not align eight valid price histories.") from None
    for position in positions:
        position["weight"] = _pct(Decimal(str(position["value"])), totals[-1])
    lead = max(positions, key=lambda p: (abs(p["change"]), p["value"]))["symbol"]
    order = {p["symbol"]: abs(p["change"]) for p in positions}
    stories = sorted(articles, key=lambda a: (a["publishedAt"][:10], order[a["symbol"]],
                                              a["publishedAt"]), reverse=True)
    return dict(
        provider=provider, fetchedAt=_iso(fetched), asOf=dates[-1], previousDate=dates[-2],
        dates=dates, history=list(map(float, totals)), total=float(totals[-1]),
        previousTotal=float(totals[-2]), change=float(totals[-1] - totals[-2]),
        changePct=_pct(totals[-1] - totals[-2], totals[-2]), lead=lead,
        holdings=positions, news=stories, stale=stale, notice=notice,
    )


def historical():
    """Stable, redistributable demo. No key or network required."""
    result = _read(ROOT / "replay.json")
    if not isinstance(result, dict):
        raise MarketError("Missing or unreadable October 2025 replay.")
    return result

# Published full NYSE closures. An unscheduled closure or missing observation is
# shown as stale until we can prove the data covers the requested trading day.
_HOLIDAYS = frozenset(json.loads((ROOT / "exchange-closures.json").read_text(encoding="utf-8")))


def _last_close(now):
    local = now.astimezone(EASTERN)
    target = local.date()
    if local.time() < wall_time(20, 15):
        target -= timedelta(days=1)
    return _session_on_or_before(target)


def _session_on_or_before(target):
    while target.weekday() >= 5 or target.isoformat() in _HOLIDAYS:
        target -= timedelta(days=1)
    return target


def _daily_pair(previous, latest):
    """Only the final change needs adjacent trading sessions. Earlier gaps stay visible in history."""
    try:
        day = date.fromisoformat(latest)
        return (latest == _session_on_or_before(day).isoformat()
                and previous == _session_on_or_before(day - timedelta(days=1)).isoformat())
    except (TypeError, ValueError, OverflowError):
        return False


def _clean(value):
    if not isinstance(value, str):
        return ""
    return " ".join(html.unescape(value).split())


def _article(item, now):
    try:
        title, url = _clean(item["title"]), item["article_url"]
        source = _clean(item["publisher"]["name"])
        stamp = _timestamp(item["published_utc"])
        symbols = item["tickers"]
        if not isinstance(symbols, list) or not isinstance(url, str):
            return
        parts = urlsplit(url)
        if (not title or not source or parts.scheme != "https" or not parts.hostname
                or parts.username or parts.password or "." not in parts.hostname
                or re.search(r"[?&](?:api_?key|access_token|token|sig|signature)=", url, re.I)
                or any(c.isspace() for c in url) or "\\" in url or len(url) > 2048):
            return
        if not now - timedelta(days=7) <= stamp <= now:
            return
        # Multi-stock recaps can carry dozens of incidental ticker tags.
        # Keep only issuer-specific titles or an unambiguous single-ticker story.
        tagged = set("GOOGL" if t == "GOOG" else t for t in symbols)
        best = None
        for symbol in SHARES:
            if symbol not in tagged:
                continue
            names = ALIASES[symbol] + (symbol.lower(),)
            found = re.search(r"\b(?:" + "|".join(map(re.escape, names)) + r")\b", title.lower())
            if found and (best is None or found.start() < best[0]):
                best = (found.start(), symbol)
        if best is None and len(tagged) == 1 and tagged.intersection(SHARES):
            best = (len(title), next(iter(tagged)))
        if best is None:
            return
        identity = hashlib.sha256(url.encode()).hexdigest()[:24]
        return dict(id=identity, symbol=best[1], title=title, url=url, source=source,
                    publishedAt=_iso(stamp), summary="", timestampSource=url)
    except (AttributeError, KeyError, TypeError, ValueError, OverflowError):
        return


def _articles(payload, now):
    rows = payload.get("results")
    if not isinstance(rows, list):
        raise MarketError("Massive news response did not contain a list.")
    seen = set()
    by_symbol = {}
    results = []
    for item in rows:
        story = _article(item, now)
        if story is None:
            continue
        title = re.sub(r"\W+", "", story["title"].casefold())
        url = story["url"].partition("?")[0]
        if title in seen or url in seen:
            continue
        seen.update((title, url))
        results.append(story)
        by_symbol.setdefault(story["symbol"], []).append(story)

    # Keep the newest headline. Only replace the runner-up for a better sourced report.
    keep = set()
    day = _last_close(now)
    for symbol, candidates in by_symbol.items():
        candidates.sort(key=lambda row: row["publishedAt"], reverse=True)
        pair = candidates[:2]
        if len(candidates) > 2:
            holding = dict(symbol=symbol, name=SHARES[symbol][0])
            _, report = select_report(candidates, [holding], day, now)
            if report and report["source"] not in pair:
                pair[1] = report["source"]
        keep.update(row["id"] for row in pair)
    return [row for row in results if row["id"] in keep]


def _validated_cache(folder):
    doc = _read(folder / "snapshot.json")
    try:
        if not isinstance(doc, dict) or doc.get("provider") != "Massive":
            return
        _timestamp(doc["fetchedAt"])
        if (len(doc["dates"]) < 2 or doc["asOf"] != doc["dates"][-1]
                or doc["previousDate"] != doc["dates"][-2]
                or not _daily_pair(doc["previousDate"], doc["asOf"])):
            return
        if len(doc["holdings"]) != len(SHARES) or not isinstance(doc["news"], list):
            return
        if {p["symbol"]: p["shares"] for p in doc["holdings"]} != {s: n for s, (_, n) in SHARES.items()}:
            return
        if any(len(p["history"]) != len(doc["dates"]) for p in doc["holdings"]):
            return
        if (doc["total"] != doc["history"][-1] or not math.isfinite(doc["change"])
                or doc["previousTotal"] != doc["history"][-2]):
            return
        return doc
    except (IndexError, KeyError, TypeError, ValueError, AttributeError):
        return


def _age(doc, now):
    return (now - _timestamp(doc["fetchedAt"])).total_seconds()


def cached(cache_dir=DEFAULT_CACHE):
    """Read only. No keychain, network or file creation. Returns None on a cold start."""
    doc = _validated_cache(Path(cache_dir).expanduser())
    now = datetime.now(UTC)
    if doc and (doc["asOf"] != _last_close(now).isoformat() or not 0 <= _age(doc, now) < 86400):
        return dict(doc, stale=True, notice="Cached data. Prices and headlines may be out of date.")
    return doc


def snapshot(cache_dir=DEFAULT_CACHE, *, refresh=False, progress=None, wait=None):
    """Fetch a personal edition. A cold start can take over 61 s at five requests/minute.

    Call off the UI thread. Use cached() for immediate first paint. On an outage
    return a visibly dated, stale prior edition or raise MarketError if none exists.
    Historical demo playback is a separate explicit historical() call.
    A job may supply progress(stage, completed) and an interruptible wait(seconds).
    """
    def queued():
        if progress is not None:
            progress("queued", 0)
        (wait or time.sleep)(0.25)

    try:
        folder = _storage(cache_dir)
        with _exclusive(folder, queued if progress or wait else None):
            if progress is not None:
                progress("checking", 0)
            now = datetime.now(UTC)
            target = _last_close(now)
            old = _validated_cache(folder)
            ttl = 60 if refresh else 3600
            if old and old["asOf"] == target.isoformat() and 0 <= _age(old, now) < ttl:
                return old
            try:
                key = _key()
                series = _prices(folder, key, target, progress=progress, wait=wait)
                errors = []
                try:
                    _prepare(folder, "headlines", len(series), progress, wait)
                    payload = _request(key, "/v2/reference/news",
                                       {"sort": "published_utc", "order": "desc", "limit": 500})
                    articles = _articles(payload, datetime.now(UTC))
                except MarketError as failure:
                    articles = []
                    errors.append("Headlines unavailable. " + str(failure))
                result = _summary(series, articles, provider="Massive", fetched=datetime.now(UTC))
                result.update(priceSource="https://massive.com/docs/rest/stocks/aggregates/custom-bars",
                              license="Massive · personal use, subject to plan rights")
                if result["asOf"] != target.isoformat():
                    errors.insert(0, "Some closes are missing. Showing the last aligned trading day.")
                    result["stale"] = True
                if not articles and not errors:
                    errors.append("No matching company headlines in the latest batch.")
                result["notice"] = " ".join(errors)
                _write(folder / "snapshot.json", result)
                return result
            except MarketError as failure:
                if old:
                    return dict(old, stale=True, notice=str(failure) + " Showing the previous edition.")
                raise
    except OSError:
        raise MarketError("Could not access the private Castle market cache.") from None


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--refresh", action="store_true", help="Recheck news after a 60-second cooldown")
    cli.add_argument("--historical", action="store_true", help="Use the offline October 2025 replay")
    args = cli.parse_args()
    try:
        info = historical() if args.historical else snapshot(refresh=args.refresh)
    except MarketError as exc:
        cli.exit(1, str(exc) + "\n")
    print(info["provider"], info["asOf"], len(info["holdings"]), "holdings,",
          len(info["dates"]), "closes,", len(info["news"]), "articles")
    if info["notice"]:
        print(info["notice"])

"""Author the factual beats and their on-screen counterparts from one ledger."""

from __future__ import annotations

import re
from datetime import date, datetime, timedelta

from . import director
from .inspire import style_preset

TOPICS = dict(
    AMZN="retail",
    MSFT="software",
    AAPL="mobile",
    NVDA="chips",
    META="social",
    GOOGL="cloud",
    TSLA="cars",
    JPM="finance",
)
TITLES = dict(ink="Ink noir", dimensional="After hours", pixel="Arcade", editorial="Ticker tape")
STYLE_KEYS = ("treatment", "motion", "palette", "texture", "type", "cut", "pace")
DEFAULTS = {
    "style": {k: style_preset("dimensional")[k] for k in STYLE_KEYS},
    "voice": "heart",
    "music": True,
    "length": "full",
    "edition": "personal",
    "direct": False,
    "enabled": False,
    "minute": 420,
}
CHOICES = dict(
    treatment=set(TITLES),
    motion={"spring", "smooth", "snap"},
    texture={"clean", "grain", "halftone"},
    type={"kinetic", "steady"},
    cut={"hard", "wipe", "dissolve"},
)


def preferences(raw):
    if type(raw) is not dict:
        raise ValueError("Expected settings.")
    out = dict(DEFAULTS)
    for k in ("enabled", "music", "direct"):
        if k in raw:
            if type(raw[k]) is not bool:
                raise ValueError("Invalid switch.")
            out[k] = raw[k]
    for k, values in (
        ("voice", ("heart", "michael")),
        ("length", ("full", "quick")),
        ("edition", ("personal", "replay")),
    ):
        if k in raw:
            if raw[k] not in values:
                raise ValueError("Invalid preference.")
            out[k] = raw[k]
    minute = raw.get("minute", 420)
    if type(minute) is not int or not 0 <= minute <= 1439:
        raise ValueError("Choose a valid time.")
    out["minute"] = minute
    style = raw.get("style", DEFAULTS["style"])
    if type(style) is not dict:
        raise ValueError("Missing rendering style.")
    for k, valid in CHOICES.items():
        if type(style.get(k)) is not str or style[k] not in valid:
            raise ValueError("Invalid style.")
    if type(style.get("pace")) not in (int, float) or not 0.9 <= style["pace"] <= 1.15:
        raise ValueError("Invalid pace.")
    palette = style.get("palette")
    if (
        not isinstance(palette, list)
        or len(palette) != 3
        or not all(isinstance(c, str) and re.fullmatch("#[0-9A-Fa-f]{6}", c) for c in palette)
    ):
        raise ValueError("Invalid palette.")
    out["style"] = {k: style[k] for k in STYLE_KEYS}
    return out


def cash(n, cents=False):
    if cents or (0 < abs(n) < 1):
        return f"${abs(n):,.2f}"
    return f"${abs(n):,.0f}"


def signed(n, cents=True):
    return ("+" if n > 0 else "−" if n < 0 else "") + cash(n, cents)


def motion(n):
    return ("added " if n > 0 else "cost you ") + cash(n) if n else "finished flat"


def _combined(rows):
    # Individual contributions already have cent precision in the ledger.
    return sum(round(r["change"] * 100) for r in rows) / 100


def _parts(rows):
    # The phone has room for six labels. Keep every cent in the chart.
    shown = rows if len(rows) <= 6 else rows[:5]
    parts = [dict(symbol=r["symbol"], change=r["change"]) for r in shown]
    if len(shown) < len(rows):
        parts.append(dict(symbol="OTHERS", change=_combined(rows[5:])))
    return parts


def _october(snap, rows, quick, add):
    """Keep both published versions of the October 31 film in sync with the bundled movies."""
    disclosure = next((n for n in snap["news"] if n.get("id") == "disclosure-AMZN-2025-10-30"), None)
    if not disclosure or len(rows) != 8 or [r["symbol"] for r in rows[:3]] != ["AMZN", "TSLA", "META"]:
        return _personal(snap, rows, quick, add)
    lead, second = rows[:2]
    opening = f"You finished Friday up {cash(snap['change'])}."
    if not quick:
        opening += " How did one stock move more than all eight together?"
    add("intro", lead, text=opening)
    add(
        "lead",
        lead,
        text=f"Amazon rose {lead['changePct']:.1f}%. Your {lead['shares']} shares {motion(lead['change'])}.",
    )
    source = dict(source=disclosure, news=disclosure["title"], topic="cloud")
    add(
        "news",
        lead,
        title="Inside Amazon",
        label="AWS  /  Q3 SALES",
        stat="18%",
        text="Here's the twist. Amazon's cloud business brought in just 18% of sales.",
        **source,
    )
    add(
        "news",
        lead,
        title="Operating profit",
        label="AWS  /  OPERATING PROFIT",
        stat="66%",
        text="Its share of operating profit? Nearly two thirds.",
        camera="pull",
        variant=0,
        **source,
    )
    finish = f"That leaves you with {cash(snap['total'])}."
    if quick:
        finish = f"Your other 7 holdings {motion(_combined(rows[1:]))}. " + finish
    else:
        add("second", second, text=f"Tesla also {motion(second['change'])}.")
        rest = rows[2:]
        add(
            "recap",
            lead,
            rest=rest,
            text=f"Of the remaining 6, Meta {motion(rest[0]['change'])}. All 6 together {motion(_combined(rest))}.",
        )
    add("outro", lead, text=finish)
    return "How Amazon moved more than your portfolio"


# Only read short, unambiguous issuer actions. A ticker tag alone is insufficient.
_NEWS_SUBJECTS = {
    "GOOGL": ("Google",),
    "JPM": ("JPMorgan", "J.P. Morgan", "JP Morgan"),
    "META": ("Meta Platforms",),
}
_ACTION = re.compile(
    r"(launches|launched|unveils|unveiled|introduces|introduced|releases|released|"
    r"opens|opened|acquires|acquired|signs|signed|wins|won|reports|reported|announces|announced)"
    r" ([\w$%&,'’ -]+(?:\.\d+[\w% ]*)?)",
    re.IGNORECASE,
)
_SPECULATION = re.compile(
    r"\b(after|ahead|amid|anticipat\w*|as|because|behind|before|boost\w*|buy|can|could|drive\w*|"
    r"estimat\w*|expect\w*|forecast\w*|future|guidance|how|likely|may|might|next|outlook|plans?|"
    r"possibl\w*|potential|predict\w*|price|project\w*|ralli\w*|rally|rumou?r\w*|sell|shares?|"
    r"should|stock|surge\w*|target\w*|to|tomorrow|why|will|would|you|your)\b",
    re.IGNORECASE,
)


def _event(row, article):
    """Extract one complete statement, leaving any commentary in the linked original."""
    name, symbol = row["name"], row["symbol"]
    # Keep the actual subject, including Google when the holding is Alphabet.
    subjects = (name, symbol, *_NEWS_SUBJECTS.get(symbol, ()))
    for actor in sorted(subjects, key=len, reverse=True):
        subject = rf"{re.escape(actor)}(?: Inc\.?| Corp(?:oration)?\.?)? "
        match = re.match(subject, article["title"], re.IGNORECASE)
        if match:
            if actor != symbol:
                name = actor
            break
    else:
        return None
    clause = article["title"][match.end() :].removesuffix(".")
    clause = re.sub(
        r"^(?:has )?(?:(?:just|recently|officially|finally|also) )?", "", clause, flags=re.IGNORECASE
    )
    publisher = article["source"]
    if re.match(r"filed (?:its )?(?:Form )?10-Q(?:$|\.\s)", clause, re.IGNORECASE):
        title = "Quarterly filing"
        stat = "10-Q"
        fact = "filed its quarterly report"
    else:
        action = _ACTION.fullmatch(clause)
        if not action or len(clause) > 70 or len(clause.split()) > 10 or _SPECULATION.search(clause):
            return None
        title = name + " in the news"
        stat = "In focus"
        fact = action[1].lower() + " " + action[2]
    return dict(
        title=title,
        label=symbol + "  /  COMPANY NEWS",
        stat=stat,
        text=f"{publisher} says {name} {fact}.",
        source=article,
        news=article["title"],
    )


def _news(snap, featured):
    """Prefer a concrete action over a routine filing, then the freshest eligible report."""
    if snap.get("stale") or not snap.get("news"):
        return None, None
    day = date.fromisoformat(snap["asOf"])
    try:
        fetched = datetime.fromisoformat(snap["fetchedAt"].replace("Z", "+00:00"))
    except (AttributeError, KeyError, ValueError):
        return None, None
    if not fetched.tzinfo:
        return None, None
    return select_report(snap["news"], featured, day, fetched)


def select_report(articles, featured, day, fetched):
    """Use the same eligibility checks when selecting headlines and writing a reel."""
    options = []
    for article in articles:
        if not isinstance(article, dict):
            continue
        row = next((r for r in featured if r["symbol"] == article.get("symbol")), None)
        if not row or not all(
            isinstance(article.get(k), str) and article[k]
            for k in ("id", "source", "title", "url", "publishedAt")
        ):
            continue
        if not isinstance(article.get("summary"), str) or not article["url"].startswith("https://"):
            continue
        if len(article["source"]) > 36 or len(article["source"].split()) > 5:
            continue
        try:
            stamp = datetime.fromisoformat(article["publishedAt"].replace("Z", "+00:00"))
        except ValueError:
            continue
        if not stamp.tzinfo or not timedelta(0) <= fetched - stamp <= timedelta(days=4):
            continue
        if abs((stamp.date() - day).days) > 3:
            continue
        event = _event(row, article)
        if event:
            options.append((event["stat"] != "10-Q", stamp, row, event))
    return max(options, key=lambda item: item[:2])[2:] if options else (None, None)


def _amount(n):
    """Keep small moves exact, and signal when a spoken dollar amount is rounded."""
    if abs(n) < 10 or n == round(n):
        return cash(n, cents=n != round(n))
    return ("nearly " if round(abs(n)) > abs(n) else "about ") + cash(n)


def _impact(n):
    return ("added " if n > 0 else "lost ") + _amount(n) if n else "held steady"


def _move(row, shares=False):
    name, change, pct = row["name"], row["change"], row["changePct"]
    unit = "share" if row["shares"] == 1 else "shares"
    if not change:
        verb = "was" if row["shares"] == 1 else "were"
        return f"Your {row['shares']} {name} {unit} {verb} worth {_amount(row['value'])}."
    if not pct:
        return f"Your {name} position {_impact(change)}."
    direction = "rose" if pct > 0 else "fell"
    percent = f"{abs(pct):.2f}".rstrip("0").rstrip(".")
    size = percent + "%" if percent != "0" else "less than 0.01%"
    if shares:
        return f"{name} {direction} {size}. Your {row['shares']} {unit} {_impact(change)}."
    impact = "adding" if change > 0 else "costing you"
    return f"{name} {direction} {size}, {impact} {_amount(change)}."


def _opening(snap, rows, quick):
    day = date.fromisoformat(snap["asOf"])
    when = day.isoformat() if snap.get("stale") else day.strftime("%A")
    delta = snap["change"]
    lead, count = rows[0], len(rows)
    name, diff = lead["name"], lead["change"]
    up = sum(row["change"] > 0 for row in rows)
    down = sum(row["change"] < 0 for row in rows)
    result = "gain" if delta > 0 else "loss"
    start = f"You finished {when} " + (
        ("up " if delta > 0 else "down ") + _amount(delta) + "." if delta else "flat."
    )
    hook = ""
    if not diff:
        title = "An unchanged closing balance"
        hook = "Every position held steady."
    elif not delta:
        title = "How gains and losses canceled out"
        hook = "Your gains exactly matched your losses."
    elif count == 1:
        title = f"Your {name} {result}"
    elif up + down == 1:
        title = f"Only {name} moved"
        hook = "Just one position changed in value."
    elif abs(diff) == abs(rows[1]["change"]):
        title = "A tie for the biggest dollar move"
    elif diff * delta < 0:
        title = f"A {result} despite {name}’s {'rise' if diff > 0 else 'drop'}"
    elif abs(diff) > abs(delta):
        title = f"What offset {name}’s {result}?"
        if _amount(diff) != _amount(delta):
            hook = f"How did one stock {'gain' if delta > 0 else 'lose'} more than that?"
    elif (share := _net_share(diff, delta)) and diff / delta >= 0.4:
        title = f"{name} accounted for {share} of your net {result}"
    else:
        title = f"{name} led your portfolio’s {result}"
    if not hook and count > 1:
        movers = up if delta > 0 else down
        verb = "rose" if delta > 0 else "fell"
        subject = f"All {count}" if movers == count else f"{movers} of {count}"
        hook = f"{subject} stocks {verb}."
    return title, start if quick or not hook else f"{start} {hook}"


def _net_share(diff, delta):
    # Opposing moves and near-total contributions are clearer as dollars.
    value = 100 * diff / delta if delta else 0
    return f"{value:.0f}%" if 10 <= value < 99.5 else None


def _comparison(snap, lead, quick):
    """Use the previous close for weight and the signed net change for contribution."""
    name, symbol = lead["name"], lead["symbol"]
    diff, delta = lead["change"], snap["change"]
    start = round(lead["value"] - diff, 2)
    weight = 100 * start / snap["previousTotal"] if snap["previousTotal"] else 0
    share = _net_share(diff, delta)
    if share:
        result = "gain" if delta > 0 else "loss"
        stat = share
        label = f"{symbol}  /  SHARE OF NET {result.upper()}"
        text = f"That’s {stat} of your net {result}."
        if not quick and 0.05 <= weight < 99.95:
            text = (
                f"That’s {stat} of your net {result}, from {round(weight, 1):g}% of your starting balance."
            )
    elif 0.05 <= weight < 99.95:
        stat = f"{weight:.1f}%"
        label = f"{symbol}  /  STARTING WEIGHT"
        text = f"At the previous close, {name} made up {stat} of your portfolio."
    else:
        stat = cash(start, True)
        label = f"{symbol}  /  PREVIOUS CLOSE"
        text = f"Your {name} position was worth {_amount(start)} at the previous close."
    return dict(title="Position size", label=label, stat=stat, text=text)


def _rest(rows, brief=False, offset=0):
    if len(rows) == 1:
        return f"Your {rows[0]['name']} position {_impact(rows[0]['change'])}."
    total = _combined(rows)
    if not total and rows[0]["change"]:
        return f"Across your other {len(rows)} holdings, gains and losses canceled out."
    if brief:
        return f"The rest {_impact(total)}."
    if not total:
        value = round(sum(r["value"] for r in rows), 2)
        return f"Your other {len(rows)} holdings held steady at {_amount(value)} combined."
    if offset * total < 0:
        opposing = next(row for row in rows if row["change"] * total > 0)
        if abs(opposing["change"]) >= abs(offset) / 5:
            return (
                f"Of the other {len(rows)}, {opposing['name']} {_impact(opposing['change'])}. "
                f"Together, those {len(rows)} {_impact(total)}."
            )
    return f"Your other {len(rows)} holdings {_impact(total)}."


def _personal(snap, rows, quick, add):
    lead = rows[0]
    title, opening = _opening(snap, rows, quick)
    add("intro", lead, text=opening)
    second = rows[1] if len(rows) > 1 and rows[1]["change"] else None
    subject, event = _news(snap, rows[:2] if second else [lead])
    if quick and event:
        # Put the comparison beside the dollar figure to leave airtime for the source.
        share = _net_share(lead["change"], snap["change"])
        result = "GAIN" if snap["change"] > 0 else "LOSS"
        impact = f"{share} OF NET {result}" if share else "YOUR IMPACT"
        add("lead", lead, text=_move(lead), impact=impact)
    else:
        add("lead", lead, text=_move(lead, shares=True))
        add("news", lead, **_comparison(snap, lead, quick))
    if subject is lead:
        add("news", lead, **event)
    if second and (not quick or subject is second):
        text = _move(second) if not quick else f"{second['name']} {_impact(second['change'])}."
        add("second", second, text=text)
        if subject is second:
            add("news", second, **event)
        rest = rows[2:]
    else:
        rest = rows[1:]
    total = snap["total"]
    if 0 < abs(snap["change"]) < 1:
        finish = f"You closed at {cash(total, True)}."
    elif total >= 10 and total != round(total):
        finish = f"You closed near {cash(total)}."
    else:
        finish = f"You closed at {_amount(total)}."
    if rest:
        offset = lead["change"] if not quick and not event else 0
        info = _rest(rest, brief=quick and event is not None, offset=offset)
        if quick:
            finish = info + " " + finish
        else:
            add("recap", lead, rest=rest, text=info)
    add("outro", lead, text=finish)
    return title


def script(snap, prefs, plan=None):
    plan = director.validate(plan or director.builtin(prefs["style"]["treatment"]))
    quick = prefs["length"] == "quick"
    rows = sorted(snap["holdings"], key=lambda h: (-abs(h["change"]), -h["value"]))
    if not rows:
        raise ValueError("A film needs at least one holding.")
    beats = []

    def add(key, row, *, rest=None, impact="YOUR IMPACT", **options):
        amount = snap if key in ("intro", "outro") else row
        symbol = row["symbol"]
        beat = dict(
            id=key,
            symbol=symbol,
            topic=TOPICS.get(symbol, "finance"),
            delta=amount["change"],
            value=amount.get("value", snap["total"]),
            changePct=amount["changePct"],
            history=amount["history"][-22:],
            stat=signed(amount["change"]),
            **plan[key],
        )
        if key == "intro":
            day = date.fromisoformat(snap["asOf"])
            count = len(rows)
            label = day.strftime("%A").upper() + f"  /  {count} STOCK" + ("S" if count != 1 else "")
            beat.update(title="Your portfolio", label=label)
        elif key in ("lead", "second"):
            label = row["name"] if len(row["name"]) + len(impact) <= 29 else symbol
            beat.update(title=row["name"], label=label.upper() + "  /  " + impact)
        elif key == "recap":
            net = _combined(rest)
            beat.update(
                title="The rest",
                label=f"REMAINING {len(rest)}  /  COMBINED",
                delta=net,
                stat=signed(net),
                parts=_parts(rest),
            )
        elif key == "outro":
            beat.update(title="Closing balance", label="CLOSING BALANCE", stat=cash(snap["total"], True))
        beat.update(options)
        beats.append(beat)

    author = _october if snap["provider"] == "Historical replay" else _personal
    return author(snap, rows, quick, add), beats

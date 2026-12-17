"""Author the factual beats and their on-screen counterparts from one ledger."""

from __future__ import annotations

import re
from datetime import date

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


def tie_news(news, sym):
    """Prefer an identifiable event over a prediction or a price recap."""
    candidates = [n for n in news if n["symbol"] == sym]
    for n in candidates:
        if re.search(r"filed (its )?10-Q", n["title"], re.I):
            return n
        if (
            re.search(
                r"filed|earnings|reported|reports|announces|release[sd]|unveil|launch|introduces|acqui[rs]|agreement|order|contract|deal|approval|ruling",
                n["title"],
                re.I,
            )
            and "?" not in n["title"]
        ):
            return n
    return None


def news_beat(quote, news, replay):
    symbol = quote["symbol"]
    name = quote["name"]
    source = tie_news(news, symbol)
    if replay and symbol == "AMZN":
        source = next((n for n in news if n["id"] == "disclosure-AMZN-2025-10-30"), None)
        if source:
            return dict(
                title="Inside Amazon",
                label="AWS  /  Q3 SALES",
                stat="18%",
                topic="cloud",
                text="Here's the twist. Amazon's cloud business brought in just 18% of sales.",
                source=source,
                news=source["title"],
            )
    if not source:
        return None
    title = source["title"]
    if symbol == "NVDA" and re.search("filed (its )?10-Q", title, re.I):
        # Mention the reported event only. Never convert an outlook into a prediction.
        return dict(
            title="Quarterly filing",
            label="NVIDIA  /  COMPANY NEWS",
            stat="10-Q",
            text="Nvidia filed its quarterly report. That filing breaks down sales, expenses and risks.",
            source=source,
            news=title,
            topic="chips",
        )
    # Attribute rather than invent causality. Only read a short descriptive clause.
    first = re.split(r"[|?]|(?<=[a-z])\. ", title)[0].strip(" .—-")
    if (
        len(first) > 90
        or len(first.split()) > 14
        or "?" in title
        or re.search(
            r"\b(you|could|will|should|why|how|these|this|might|best|buy|sell|price target|bargain)\b",
            first,
            re.I,
        )
    ):
        return None
    return dict(
        title=name + " in the news",
        label="NEWS  /  " + symbol,
        stat="In focus",
        text=f"{source['source']} reports: {first}.",
        source=source,
        news=title,
        topic="chips" if re.search("gpu|chip|micron", first, re.I) else TOPICS[symbol],
    )


def script(snap, prefs, plan=None):
    plan = director.validate(plan or director.builtin(prefs["style"]["treatment"]))
    quick = prefs["length"] == "quick"
    rows = sorted(snap["holdings"], key=lambda h: (-abs(h["change"]), -h["value"]))
    lead, second = rows[:2]
    day = date.fromisoformat(snap["asOf"])
    delta = snap["change"]
    positive = delta > 0
    total = snap["total"]
    first_name = lead["name"]
    diff = lead["change"]
    beats = []

    def add(key, row, **options):
        beat = dict(
            id=key,
            symbol=row["symbol"],
            topic=TOPICS[row["symbol"]],
            delta=row["change"],
            value=row["value"],
            changePct=row["changePct"],
            history=row["history"][-22:],
            **plan[key],
        )
        beat.update(options)
        beats.append(beat)

    replay = snap["provider"] == "Historical replay"
    average = sum(r["change"] > 0 for r in rows)
    first = news_beat(lead, snap["news"], replay)
    other = news_beat(second, snap["news"], replay) if not first else None
    ahead = abs(diff) > abs(delta) + 1 and diff * delta > 0
    change = "up" if positive else "down"
    start = (
        f"You finished {day.strftime('%A')} {change} {cash(delta)}."
        if delta
        else "Your portfolio finished flat."
    )
    if ahead:
        hook = "How did one stock move more than all eight together?"
        title = f"How {first_name} moved more than your portfolio"
    elif abs(diff + second["change"]) > abs(delta) * 0.8 and diff * second["change"] > 0:
        hook = "Two stocks did most of the work." if positive else "Two stocks took the biggest hit."
        title = f"{first_name} and {second['name']} led the day"
    else:
        hook = (
            f"{average} of your eight stocks gained ground."
            if average
            else "None of your eight stocks gained ground."
        )
        title = f"{first_name} made the biggest move"
    add(
        "intro",
        lead,
        title="Your portfolio",
        label=day.strftime("%A").upper() + "  /  8 STOCKS",
        stat=signed(delta),
        delta=delta,
        value=total,
        changePct=snap["changePct"],
        history=snap["history"][-22:],
        text=start if quick else start + " " + hook,
    )
    pct = lead["changePct"]
    price_line = (
        f"{first_name} {'rose' if pct > 0 else 'fell'} {abs(pct):.1f}%."
        if abs(pct) >= 0.05
        else f"{first_name} barely moved."
    )
    add(
        "lead",
        lead,
        title=first_name,
        label=first_name.upper() + "  /  YOUR IMPACT",
        stat=signed(diff),
        text=f"{price_line} Your {lead['shares']} shares {motion(diff)}.",
    )
    if first:
        add("news", lead, **first)
        if replay and lead["symbol"] == "AMZN":
            add(
                "news",
                lead,
                title="Operating profit",
                label="AWS  /  OPERATING PROFIT",
                stat="66%",
                topic="cloud",
                text="Its share of operating profit? Nearly two thirds.",
                source=first["source"],
                news=first["news"],
                camera="pull",
                variant=0,
            )
    elif not other and not quick:
        weight = 100 * (lead["value"] - diff) / snap["previousTotal"]
        add(
            "news",
            lead,
            title="Position size",
            label=lead["symbol"] + "  /  STARTING WEIGHT",
            stat=f"{weight:.1f}%",
            text=f"That's the effect of position size. {first_name} started at {weight:.1f}% of your portfolio.",
        )
    if not quick or other:
        add(
            "second",
            second,
            title=second["name"],
            label=second["name"].upper() + "  /  YOUR IMPACT",
            stat=signed(second["change"]),
            text=f"{second['name']} {'also ' if diff * second['change'] > 0 else ''}{motion(second['change'])}.",
        )
        if other:
            add("news", second, **other)
        rest = rows[2:]
    else:
        rest = rows[1:]
    remainder = round(sum(x["change"] for x in rest), 2)
    info = f"Your other {len(rest)} holdings {motion(remainder)}."
    if not quick:
        opposite = next((r for r in rest if r["change"] * delta < 0 and abs(r["change"]) > 10), None)
        if opposite:
            info = f"Of the remaining {len(rest)}, {opposite['name']} {motion(opposite['change'])}. All {len(rest)} together {motion(remainder)}."
        add(
            "recap",
            lead,
            title="The rest",
            label=f"REMAINING {len(rest)}  /  COMBINED",
            stat=signed(remainder),
            delta=remainder,
            text=info,
            parts=[{"symbol": r["symbol"], "change": r["change"]} for r in rest],
        )
    finish = f"That leaves you with {cash(total)}."
    if quick:
        finish = info + " " + finish
    add(
        "outro",
        lead,
        title="Closing balance",
        label="CLOSING BALANCE",
        stat=cash(total, True),
        delta=delta,
        changePct=snap["changePct"],
        history=snap["history"][-22:],
        value=total,
        text=finish,
    )
    return title, beats

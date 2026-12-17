"""Reduce a local CSV snapshot to six historical USD closes per ticker.
Repeatable with the public snapshot named below, no member data needed.
"""

import argparse
import csv
import hashlib
import io
import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DATES = [24, 27, 28, 29, 30, 31]
HISTORY = "https://huggingface.co/datasets/mospira/sp500-daily-candles-2025"
NAMES = "https://github.com/datasets/s-and-p-500-companies/blob/main/data/constituents.csv"
LABELS = {
    "AAPL": "Apple",
    "MSFT": "Microsoft",
    "GOOG": "Alphabet C",
    "GOOGL": "Alphabet",
    "AMZN": "Amazon",
    "NVDA": "Nvidia",
    "CVX": "Chevron",
    "XOM": "ExxonMobil",
    "META": "Meta",
    "CMG": "Chipotle",
    "SBUX": "Starbucks",
    "V": "Visa",
    "TSLA": "Tesla",
    "BRK": "Berkshire Hathaway",
    "NFLX": "Netflix",
    "WMT": "Walmart",
    "JPM": "JPMorgan Chase",
    "JNJ": "Johnson & Johnson",
    "MA": "Mastercard",
    "AVGO": "Broadcom",
    "ORCL": "Oracle",
    "COST": "Costco",
    "BAC": "Bank of America",
    "AMD": "AMD",
    "ABT": "Abbott",
    "FSLR": "First Solar",
    "FI": "Fiserv",
    "WBD": "Warner Bros. Discovery",
    "BK": "BNY Mellon",
    "AES": "AES",
    "IPG": "Interpublic Group",
    "EA": "Electronic Arts",
    "MMM": "3M",
    "AVB": "AvalonBay",
    "BLDR": "Builders FirstSource",
    "CAG": "Conagra",
    "CPB": "Campbell’s",
    "CTRA": "Coterra",
    "CTVA": "Corteva",
    "CZR": "Caesars",
    "DAY": "Dayforce",
    "EMN": "Eastman Chemical",
    "ENPH": "Enphase",
    "EPAM": "EPAM",
    "EQR": "Equity Residential",
    "HOLX": "Hologic",
    "K": "Kellanova",
    "KMX": "CarMax",
    "KVUE": "Kenvue",
    "LKQ": "LKQ",
    "LW": "Lamb Weston",
    "MHK": "Mohawk",
    "MKTX": "MarketAxess",
    "MMC": "Marsh McLennan",
    "MOH": "Molina Healthcare",
    "MTCH": "Match Group",
    "PAYC": "Paycom",
    "POOL": "Pool Corp",
    "TAP": "Molson Coors",
    "TECH": "Bio-Techne",
}


def subset(path, names_path):
    names = {x["Symbol"]: x["Security"] for x in csv.DictReader(io.StringIO(names_path.read_text()))}
    names.update(LABELS)
    reduced = {}
    wanted = {f"2025-10-{i}": i for i in DATES}
    for r in csv.DictReader(io.StringIO(path.read_text())):
        day = wanted.get(r["date"][:10])
        if day is None:
            continue
        s = r["ticker"]
        px = float(r["close"])
        if not math.isfinite(px) or px <= 0 or day in reduced.setdefault(s, {}):
            raise ValueError((s, day, px))
        reduced[s][day] = px
    tickers = {
        s: [names.get(s, s)] + [p[d] for d in DATES]
        for s, p in sorted(reduced.items())
        if len(p) == len(DATES)
    }
    for k, pair in {
        "AMZN": [222.86, 244.22],
        "MSFT": [525.76, 517.81],
        "GOOGL": [281.48, 281.19],
    }.items():
        if tickers[k][-2:] != pair:
            raise ValueError(f"Changed close for {k}. Review required.")
    return {
        "url": HISTORY,
        "names": NAMES,
        "sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
        "dates": DATES,
        "prices": tickers,
    }


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("history", type=Path)
    p.add_argument("constituents", type=Path)
    a = p.parse_args()
    doc = subset(a.history, a.constituents)
    print(len(doc["prices"]), "symbols")
    (ROOT / "assets" / "quotes.json").write_text(
        json.dumps(doc, ensure_ascii=False, separators=(",", ":")) + "\n"
    )

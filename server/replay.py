"""Build the offline public replay from the local MIT-licensed daily candles archive.

Run from the repository root with python3 -m server.replay <source.csv>.
The exact source and expected SHA-256 are recorded in assets/quotes.json.
"""

import argparse
import csv
from datetime import datetime
from hashlib import sha256
import json
from pathlib import Path

from .market import ROOT, SHARES, UTC, _summary


# Use timestamps from public SEC filing acceptance (Eastern, converted to UTC).
# The one non-SEC item uses the date and time printed by Nokia in EET.
FACTS = {
    "AMZN": (
        "Amazon’s cloud unit earned nearly two thirds of operating profit",
        "2025-10-30T20:13:01Z", "1018724/0001018724-25-000121",
    ),
    "AAPL": (
        "Apple reports $102.5 billion in quarterly sales, up 8%",
        "2025-10-30T20:30:35Z", "320193/0000320193-25-000077",
    ),
    "MSFT": (
        "Azure and other cloud revenue grew 40% at Microsoft",
        "2025-10-29T20:07:42Z", "789019/0001193125-25-256310",
    ),
    "GOOGL": (
        "Alphabet’s Google Cloud revenue rose 34% to $15.2 billion",
        "2025-10-29T20:01:48Z", "1652044/0001652044-25-000087",
    ),
    "META": (
        "A one-time tax charge cut Meta’s quarterly net income by $15.93 billion",
        "2025-10-29T20:08:34Z", "1326801/0001628280-25-047114",
    ),
    "NVDA": (
        "Nvidia plans a $1 billion investment in Nokia",
        "2025-10-28T15:30:00Z", "",
    ),
    "TSLA": (
        "Tesla revenue grew 12% as operating income fell 40%",
        "2025-10-22T20:06:36Z", "1318605/0001628280-25-045861",
    ),
    "JPM": (
        "JPMorgan Chase earned $14.4 billion in the third quarter",
        "2025-10-14T10:30:57Z", "19617/0001628280-25-044845",
    ),
}

EXTRA = {
    "TSLA": {
        "url": "https://www.sec.gov/Archives/edgar/data/1318605/000162828025045861/exhibit991.htm",
        "context": "Tesla reported third-quarter revenue of $28.1 billion. Operating expenses "
                   "rose 50% from a year earlier. Operating income fell to $1.62 billion.",
    },
    "JPM": {
        "url": "https://www.sec.gov/Archives/edgar/data/19617/000162828025044845/"
               "a3q25erfexhibit991narrative.htm",
        "context": "JPMorgan Chase reported third-quarter net income of $14.4 billion, "
                   "up 12% from a year earlier. Earnings came to $5.07 per share.",
    },
}
NOKIA = ("https://www.nokia.com/newsroom/inside-information-nvidia-to-make-usd-1-billion-equity-"
         "investment-in-nokia-in-addition-to-new-strategic-partnership-nokias-board-resolved-on-"
         "directed-share-issuance-to-nvidia/")


def story_list():
    ledger = {r["key"]: r for r in json.loads((ROOT.parent / "src/ledger.json").read_text())}
    articles = []
    for symbol, (title, timestamp, accession) in FACTS.items():
        item = EXTRA[symbol] if symbol in EXTRA else ledger[symbol]
        if accession:
            cik, code = accession.split("/")
            reference = ("https://www.sec.gov/Archives/edgar/data/" + cik + "/" +
                         code.replace("-", "") + "/" + code + "-index.htm")
        else:
            reference = NOKIA
        source = "Nvidia and Nokia" if symbol == "NVDA" else SHARES[symbol][0]
        articles.append(dict(
            symbol=symbol, id="disclosure-" + symbol + "-" + timestamp[:10],
            title=title, source=source, publishedAt=timestamp, url=item["url"],
            summary=item["context"], timestampSource=reference,
        ))
    return articles


def replay(csv_file, fetched):
    base = json.loads((ROOT.parent / "assets/quotes.json").read_text())
    if sha256(csv_file.read_bytes()).hexdigest() != base["sha256"]:
        raise ValueError("Archive checksum mismatch. Review any changed data before rebuilding.")
    prices = {s: {} for s in SHARES}
    with csv_file.open(newline="") as f:
        for row in csv.DictReader(f):
            symbol, day = row["ticker"], row["date"][:10]
            if symbol in SHARES and day <= "2025-10-31":
                prices[symbol][day] = float(row["close"])
    for s in SHARES:
        end = [prices[s][f"2025-10-{d:02}"] for d in base["dates"]]
        if end != base["prices"][s][1:]:
            raise ValueError("Historical price changed for " + s)
    doc = _summary(prices, story_list(), provider="Historical replay", fetched=fetched,
                   notice="October 2025 replay · simulated holdings")
    doc["priceSource"] = base["url"]
    doc["license"] = "MIT · mospira/sp500-daily-candles-2025 · server/replay.LICENSE"
    return doc


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("csv", type=Path)
    args = parser.parse_args()
    replay_doc = replay(args.csv, datetime.now(UTC))
    (ROOT / "replay.json").write_text(json.dumps(replay_doc, ensure_ascii=False, indent=2) + "\n")
    print(len(replay_doc["dates"]), "aligned US market closes through", replay_doc["asOf"])

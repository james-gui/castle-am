"""Replay or re-fetch a bounded edition. No member data ever goes upstream."""

import argparse
import json
import os
import re
import time
import urllib.request
from html.parser import HTMLParser
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def read(path):
    return json.loads((ROOT / path).read_text())


class Body(HTMLParser):
    def __init__(self):
        super().__init__()
        self.hidden = 0
        self.chunks = []

    def handle_starttag(self, tag, attrs):
        if tag in ("script", "style", "noscript", "svg"):
            self.hidden += 1

    def handle_endtag(self, tag):
        if tag in ("script", "style", "noscript", "svg"):
            self.hidden = max(0, self.hidden - 1)

    def handle_data(self, text):
        if not self.hidden:
            self.chunks.append(text)


def parse(page):
    parser = Body()
    parser.feed(page)
    body = " ".join(" ".join(parser.chunks).split())
    return re.sub(r"\s+(?=[%.,])", "", body).replace("$ ", "$")


def number(match, mode=None):
    vals = [float(x.lower().replace(",", "").replace("flat", "0")) for x in match.groups()]
    if len(vals) == 2:
        if mode == "share":
            return round(100 * vals[0] / vals[1])
        return round((vals[0] / vals[1] - 1) * 100, 1)
    return vals[0]


def extract(row, text):
    values = []
    for regex, expected in [("rx", "a"), ("rx2", "b")]:
        m = re.search(row[regex], text, re.IGNORECASE)
        if m is None:
            raise ValueError("Missing evidence for " + row["label" if expected == "a" else "label2"])
        measured = number(m, row.get("mode")) * (row.get("sign2", 1) if expected == "b" else 1)
        if measured != row[expected]:
            raise ValueError("Number changed. Hold for review")
        values.append(measured)
    clean = {k: v for k, v in row.items() if k not in ["rx", "rx2"]}
    clean["a"], clean["b"] = values
    return clean


def gather(online=False):
    entries = read("src/ledger.json")
    fixtures = {r["url"]: " ".join(r["snippets"]) for r in read("assets/evidence.json")}
    out = []
    failures = []
    for row in entries:
        try:
            url = row["url"]
            if online:
                agent = os.environ.get("SOURCE_USER_AGENT", "")
                if "@" not in agent:
                    raise ValueError(
                        "Set SOURCE_USER_AGENT to your name and contact email for the filing sites"
                    )
                time.sleep(0.5)
                req = urllib.request.Request(
                    url, headers={"User-Agent": agent, "Accept": "text/html"}
                )
                with urllib.request.urlopen(req, timeout=20) as r:
                    body = parse(r.read(6000000).decode("utf-8", errors="replace"))
            else:
                body = fixtures[url]
            out.append(extract(row, body))
        except (OSError, ValueError, KeyError, re.error) as e:
            failures.append((row["id"], str(e)))
    if failures:
        raise ValueError(f"{len(out)} sources matched. Held for review: {failures}")
    return out


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--refresh",
        action="store_true",
        help="Check original releases on the network instead of archived extracts",
    )
    args = parser.parse_args()
    results = gather(args.refresh)
    print(json.dumps(results, ensure_ascii=False, indent=2))

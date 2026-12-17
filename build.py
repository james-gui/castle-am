"""Compile one offline HTML file using the Python standard library."""

import base64
import json
import os
import sys
from pathlib import Path

from tools.gather import gather

root = Path(__file__).resolve().parent
os.chdir(root)


def b64(path):
    return base64.b64encode(Path(path).read_bytes()).decode()


def read(path):
    return Path(path).read_text(encoding="utf-8")


def js(x):
    return json.dumps(x, ensure_ascii=False).replace("</", r"<\/")


fonts = {
    "DM": "dm-sans",
    "Black": "archivo-black",
    "Bric": "bricolage-grotesque",
    "Mono": "ibm-plex-mono",
}
styles = ""
for k, v in fonts.items():
    f = b64("assets/fonts/" + v + ".woff2")
    weight = "100 900" if k in ["DM", "Bric"] else "400"
    styles += (
        "@font-face{font-family:"
        + k
        + ";src:url(data:font/woff2;base64,"
        + f
        + ') format("woff2");font-weight:'
        + weight
        + ";font-display:block}\n"
    )
bank = json.loads(read("assets/voice.json"))
data = (
    "const FEED="
    + js(gather())
    + ", QUOTES="
    + js(json.loads(read("assets/quotes.json")))
    + ", BASKETS="
    + js(json.loads(read("src/presets.json")))
    + ", BANK="
    + js(bank)
    + ";"
)
src = "\n".join(
    read("src/" + f + ".js") for f in ["engine", "narration", "mix", "film", "icons", "export", "app"]
)
license_text = {
    "Codec source": "Mediabunny v1.66.8, https://registry.npmjs.org/mediabunny/-/mediabunny-1.66.8.tgz"
}
for license_path in sorted(Path("assets").rglob("*.LICENSE")):
    license_text[license_path.stem] = read(license_path)
license_block = (
    '<script id="component-notices" type="application/json">' + js(license_text) + "</script>"
)
html = (
    """<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover"><title>Castle AM · Your portfolio reel</title><meta name="theme-color" content="#faf9f5"><link rel="icon" href="data:,"><style>"""
    + styles
    + read("src/app.css")
    + "</style><body>"
    + read("src/app.html")
    + '<script>\n"use strict";\n'
    + data
    + "\n"
    + read("assets/codec.min.js")
    + "\n"
    + src
    + "</script>"
    + license_block
    + "</body></html>"
)
out = Path(sys.argv[1] if len(sys.argv) > 1 else "index.html")
out.write_text(html, encoding="utf-8")
print(out, len(html), "bytes")

"""Create the offline walkthrough from a fixed list of historical assets."""

import argparse
import os
from pathlib import Path
import re
import tempfile
from urllib.parse import unquote
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

ROOT = Path(__file__).resolve().parents[1]
FILES = {
    "Before-the-scroll.mp4": "docs/Before-the-scroll.mp4",
    "Before-the-scroll.srt": "docs/Before-the-scroll.srt",
    "Castle-AM-demo.mp4": "docs/Castle-AM-demo.mp4",
    "Castle-AM-demo.srt": "docs/Castle-AM-demo.srt",
    "assets/Amazon.mp4": "ios/Reels/morning/film.mp4",
    "Data license.txt": "server/replay.LICENSE",
    "assets/morning-switch.png": "docs/assets/morning-switch.png",
    "assets/morning-playing.png": "docs/assets/morning-playing.png",
    "assets/morning-resume.png": "docs/assets/morning-resume.png",
}


def viewer():
    """Keep the player and replace the developer setup with product decisions."""
    page = (ROOT / "docs/Watch.html").read_text(encoding="utf-8")
    notes = (ROOT / "docs/assets/design-notes.html").read_text(encoding="utf-8")
    page = page.replace("Set up on iPhone ↓", "Design notes ↓")
    page = page.replace("../ios/Reels/morning/film.mp4", "assets/Amazon.mp4")
    start = page.index('  <section id="setup"')
    page = page[:start] + "\n" + notes + page[page.index("</main>", start):]
    # The phone disclosure is specific to the Xcode guide.
    start = page.index("""document.querySelector('a[href="#setup"]')""")
    page = page[:start] + page[page.index("switchFilm(0);", start):]
    links = re.findall(r'(?:src|href)="([^"]+)"', page) + re.findall(r"file:'([^']+)'", page)
    for url in links:
        if url.startswith("https://www.sec.gov/Archives/"):
            continue
        if url.startswith("#") and f'id="{url[1:]}"' in page:
            continue
        if unquote(url) not in FILES:
            raise ValueError(f"Unexpected walkthrough link: {url}")
    return page.encode("utf-8")


def package(target):
    """Build next to the requested output and verify every byte before publishing."""
    if target.suffix.lower() != ".zip":
        raise ValueError("Choose a .zip filename")
    if target.exists():
        raise FileExistsError(f"Choose a new name. {target} already exists.")
    contents = {"Start Here.html": viewer()}
    for name, source in FILES.items():
        path = ROOT / source
        if path.resolve(strict=True) != path:
            raise ValueError(f"Expected a regular project file: {source}")
        contents[name] = path.read_bytes()
    with tempfile.TemporaryDirectory(dir=target.parent) as scratch:
        candidate = Path(scratch) / "walkthrough.zip"
        with ZipFile(candidate, "w") as archive:
            for name, data in contents.items():
                entry = ZipInfo("Castle AM/" + name, date_time=(2026, 12, 16, 0, 0, 0))
                entry.external_attr = 0o100644 << 16
                archive.writestr(entry, data, compress_type=ZIP_DEFLATED)
        with ZipFile(candidate) as archive:
            for name, expected in contents.items():
                if archive.read("Castle AM/" + name) != expected:
                    raise ValueError(f"Round trip failed: {name}")
        os.link(candidate, target)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="New ZIP file in an existing folder")
    args = parser.parse_args()
    try:
        package(args.output)
    except (OSError, ValueError) as error:
        parser.error(str(error))
    print(f"Unpack {args.output} and open Castle AM/Start Here.html.")


if __name__ == "__main__":
    main()

"""Astra art direction. No quotes, URLs, articles, files or member data leave the Mac.

Only finite scene controls from a closed vocabulary are accepted. Model output
can never be executed. A live job cannot supply its own instructions.
"""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

MODEL = "gpt-6.3-astra"
SHOTS = ("intro", "lead", "news", "second", "recap", "outro")
CAMERAS = ("push", "pull", "slide", "orbit")
DEFAULT = {
    "dimensional": ["push", "orbit", "slide", "push", "slide", "pull"],
    "ink": ["push", "pull", "push", "slide", "push", "pull"],
    "pixel": ["slide", "push", "slide", "push", "slide", "pull"],
    "editorial": ["pull", "slide", "push", "orbit", "slide", "pull"],
}
ART = {
    "dimensional": "A low-poly character movie with tactile objects and expressive acting.",
    "ink": "Graphic novel with an expressive night-shift cat analyst. Quiet suspense.",
    "pixel": "Side-scrolling arcade city. Pixel-art objects, pickups and rooftop tableaux.",
    "editorial": "Minimal abstract financial graphics. A modernist trading desk in motion.",
}
FIELDS = {
    "camera": {"type": "string", "enum": list(CAMERAS)},
    "variant": {"type": "integer", "enum": [0, 1, 2]},
}
SHOT_SCHEMA = {
    "type": "object",
    "properties": FIELDS,
    "required": list(FIELDS),
    "additionalProperties": False,
}
SCHEMA = {
    "type": "object",
    "properties": {shot: SHOT_SCHEMA for shot in SHOTS},
    "required": list(SHOTS),
    "additionalProperties": False,
}


class DirectionError(Exception):
    pass


def validate(value):
    if not isinstance(value, dict) or set(value) != set(SHOTS):
        raise DirectionError("Incomplete camera plan.")
    for record in value.values():
        if (
            not isinstance(record, dict)
            or set(record) != set(FIELDS)
            or record["camera"] not in CAMERAS
            or type(record["variant"]) is not int
            or record["variant"] not in (0, 1, 2)
        ):
            raise DirectionError("Invalid shot.")
    return value


def builtin(treatment):
    return {
        shot: dict(camera=cam, variant=i % 3) for i, (shot, cam) in enumerate(zip(SHOTS, DEFAULT[treatment]))
    }


def direct(treatment: str, *, timeout=55):
    brief = ART[treatment]
    cli = shutil.which("codex")
    if not cli:
        raise DirectionError("Install Codex or choose the studio camera plan.")
    prompt = f"""You are directing six 9:16 shots for an original 30 second film.
{brief}
The shots in order are an opening establishing shot, a lead company's reveal,
its news cutaway, a second company, a reconciliation, and the final balance.
Plan a rhythm of motivated camera changes. Choose each shot's camera and variation.
0 is a wide shot, 1 mid, 2 a detail. Keep faces and major objects centered.
No tools. Return only a valid JSON shot plan using the schema."""
    env = {
        k: v
        for k, v in os.environ.items()
        if k in ("HOME", "TMPDIR", "PATH", "USER", "LOGNAME", "LANG", "LC_ALL", "CODEX_HOME")
    }
    with tempfile.TemporaryDirectory(prefix="castle-direction-") as root:
        schema = Path(root) / "schema.json"
        result = Path(root) / "plan.json"
        schema.write_text(json.dumps(SCHEMA))
        try:
            proc = subprocess.run(
                [
                    cli,
                    "exec",
                    "--ignore-user-config",
                    "--ignore-rules",
                    "--ephemeral",
                    "--skip-git-repo-check",
                    "--sandbox",
                    "read-only",
                    "--model",
                    MODEL,
                    "-c",
                    'model_reasoning_effort="low"',
                    "--output-schema",
                    str(schema),
                    "-o",
                    str(result),
                    "-",
                ],
                text=True,
                input=prompt,
                env=env,
                cwd=root,
                timeout=timeout,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.PIPE,
            )
            if proc.returncode or not result.is_file() or result.stat().st_size > 4096:
                raise DirectionError("Astra unavailable. Check your Codex login and plan allowance.")
            return validate(json.loads(result.read_text()))
        except (OSError, subprocess.TimeoutExpired, ValueError) as exc:
            raise DirectionError("Camera planning failed. The studio plan is available.") from exc


if __name__ == "__main__":
    import sys

    print(json.dumps(direct(sys.argv[1] if len(sys.argv) > 1 else "dimensional"), indent=2))

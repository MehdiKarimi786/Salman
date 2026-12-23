"""Generate natural Persian neural TTS audio clips for all 32 alphabet letters.

Uses Microsoft Azure/Edge Neural Persian voices via `edge-tts` (default:
`fa-IR-DilaraNeural`, or pass `--voice fa-IR-FaridNeural` for a male voice)
and writes one MP3 per letter into `assets/audio/<id>.mp3`.

Usage:
    pip install edge-tts
    python tools/generate_audio.py
"""

from __future__ import annotations

import argparse
import asyncio
import sys
from pathlib import Path

import edge_tts
import edge_tts.communicate

# Include OS root certificates (e.g. Windows Certificate Store) alongside
# certifi so TLS verification works behind corporate/enterprise proxies.
edge_tts.communicate.SSL_CTX.load_default_certs()

DEFAULT_VOICE = "fa-IR-DilaraNeural"
DEFAULT_RATE = "-10%"
DEFAULT_OUTPUT_DIR = Path("assets/audio")

# (letter_id, spoken_persian_text)
# Uses natural Persian spellings for the letter names so the neural voice
# articulates each letter clearly without clipping short syllables.
LETTERS: list[tuple[str, str]] = [
    ("alef", "اَلِف"),
    ("be", "بِه"),
    ("pe", "پِه"),
    ("te", "تِه"),
    ("se", "ثِه"),
    ("jim", "جیم"),
    ("che", "چِه"),
    ("he_jimi", "حِه"),
    ("khe", "خِه"),
    ("dal", "دال"),
    ("zal", "ذال"),
    ("re", "رِه"),
    ("ze", "زِه"),
    ("zhe", "ژِ"),
    ("sin", "سین"),
    ("shin", "شین"),
    ("sad", "صاد"),
    ("zad", "ضاد"),
    ("ta", "طا"),
    ("za", "ظا"),
    ("eyn", "عین"),
    ("gheyn", "غین"),
    ("fe", "فِه"),
    ("qaf", "قاف"),
    ("kaf", "کاف"),
    ("gaf", "گاف"),
    ("lam", "لام"),
    ("mim", "میم"),
    ("nun", "نون"),
    ("vav", "واو"),
    ("he", "هِه"),
    ("ye", "یِه"),
]


async def synthesize_letter(
    letter_id: str,
    text: str,
    output_dir: Path,
    voice: str,
    rate: str,
) -> Path:
    out_path = output_dir / f"{letter_id}.mp3"
    communicate = edge_tts.Communicate(text=text, voice=voice, rate=rate)
    await communicate.save(str(out_path))
    return out_path


async def generate_all(
    output_dir: Path,
    voice: str,
    rate: str,
    only: set[str] | None = None,
) -> None:
    output_dir.mkdir(parents=True, exist_ok=True)
    selected = [
        (letter_id, text)
        for letter_id, text in LETTERS
        if only is None or letter_id in only
    ]
    if not selected:
        raise SystemExit(f"No matching letter IDs in --only: {sorted(only or [])}")

    for idx, (letter_id, text) in enumerate(selected, start=1):
        out_path = await synthesize_letter(letter_id, text, output_dir, voice, rate)
        size_kb = out_path.stat().st_size / 1024
        print(f"[{idx:02d}/{len(selected):02d}] {letter_id:8s} ({text}) -> {out_path} ({size_kb:.1f} KB)")


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Generate Persian neural TTS MP3s for all 32 letters."
    )
    parser.add_argument(
        "--voice",
        default=DEFAULT_VOICE,
        help=f"Edge neural voice name (default: {DEFAULT_VOICE}; male: fa-IR-FaridNeural).",
    )
    parser.add_argument(
        "--rate",
        default=DEFAULT_RATE,
        help=f"Speaking rate adjustment (default: {DEFAULT_RATE.replace('%', '%%')}).",
    )
    parser.add_argument(
        "--output-dir",
        type=Path,
        default=DEFAULT_OUTPUT_DIR,
        help=f"Destination folder for MP3 files (default: {DEFAULT_OUTPUT_DIR}).",
    )
    parser.add_argument(
        "--only",
        nargs="+",
        help="Optional list of letter IDs to regenerate (e.g. --only alef be pe).",
    )
    return parser.parse_args()


def main() -> None:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    args = parse_args()
    only = set(args.only) if args.only else None
    asyncio.run(generate_all(args.output_dir, args.voice, args.rate, only=only))


if __name__ == "__main__":
    main()

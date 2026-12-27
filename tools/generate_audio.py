"""Generate natural Persian neural TTS audio clips for all 32 letters and 36 words.

Uses Microsoft Azure/Edge Neural Persian voices via `edge-tts` (default:
`fa-IR-DilaraNeural`, or pass `--voice fa-IR-FaridNeural` for a male voice)
and writes MP3s into `assets/audio/<id>.mp3` (letters) and
`assets/audio/words/<id>.mp3` (words).

Usage:
    pip install edge-tts
    python tools/generate_audio.py
    python tools/generate_audio.py --words
    python tools/generate_audio.py --all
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
DEFAULT_WORDS_OUTPUT_DIR = Path("assets/audio/words")

# (letter_id, spoken_persian_text)
# Uses natural Persian spellings for the letter names so the neural voice
# articulates each letter clearly without clipping short syllables.
LETTERS: list[tuple[str, str]] = [
    ("alef", "الِف"),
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

# (word_id, tts_persian_text)
# Uses natural Iranian Persian spellings/diacritics so the neural voice
# articulates every consonant and vowel cleanly without clipping.
WORDS: list[tuple[str, str]] = [
    ("ab", "آب"),
    ("baba", "بابا"),
    ("nan", "نان"),
    ("bad", "باد"),
    ("tut", "توت"),
    ("gol", "گُل"),
    ("shab", "شَب"),
    ("mah", "ماه"),
    ("sib", "سیب"),
    ("fil", "فیل"),
    ("miz", "میز"),
    ("bagh", "باغ"),
    ("pedar", "پِدَرر"),
    ("madar", "مادَر"),
    ("dast", "دَست"),
    ("chatr", "چَتْر!"),
    ("zorrat", "ذُرَّت"),
    ("zheleh", "ژِله"),
    ("howz", "هُزْ!"),
    ("zarf", "ظرف"),
    ("komak", "کُمَک"),
    ("ketab", "کِتاب"),
    ("khaneh", "خانِه"),
    ("mahi", "ماهی"),
    ("gorbeh", "گُربِه"),
    ("anar", "اَنار"),
    ("jujeh", "جوجِه"),
    ("tuti", "طوطی"),
    ("qashoq", "قاشُقّ"),
    ("mosallas", "مُسَلَّس"),
    ("eynak", "عینَک"),
    ("derakht", "دِرَخت"),
    ("baran", "باران"),
    ("setareh", "سِتارِه"),
    ("sabun", "صابون"),
    ("salam", "سَلام"),
]

# Optional per-word speaking rate overrides for short or tricky words.
WORD_RATE_OVERRIDES: dict[str, str] = {
    "pedar": "-20%",
    "chatr": "-15%",
    "zorrat": "-15%",
    "howz": "-25%",
    "zarf": "-20%",
    "qashoq": "-20%",
    "mosallas": "-15%",
}


async def synthesize_item(
    item_id: str,
    text: str,
    output_dir: Path,
    voice: str,
    rate: str,
) -> Path:
    out_path = output_dir / f"{item_id}.mp3"
    communicate = edge_tts.Communicate(text=text, voice=voice, rate=rate)
    await communicate.save(str(out_path))
    return out_path


async def generate_batch(
    items: list[tuple[str, str]],
    output_dir: Path,
    voice: str,
    rate: str,
    only: set[str] | None = None,
    rate_overrides: dict[str, str] | None = None,
) -> None:
    output_dir.mkdir(parents=True, exist_ok=True)
    selected = [
        (item_id, text)
        for item_id, text in items
        if only is None or item_id in only
    ]
    if not selected:
        raise SystemExit(f"No matching IDs in --only: {sorted(only or [])}")

    overrides = rate_overrides or {}
    for idx, (item_id, text) in enumerate(selected, start=1):
        item_rate = overrides.get(item_id, rate)
        out_path = await synthesize_item(item_id, text, output_dir, voice, item_rate)
        size_kb = out_path.stat().st_size / 1024
        print(f"[{idx:02d}/{len(selected):02d}] {item_id:10s} ({text}) -> {out_path} ({size_kb:.1f} KB)")


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Generate Persian neural TTS MP3s for letters and/or words."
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
        help=f"Destination folder for letter MP3 files (default: {DEFAULT_OUTPUT_DIR}).",
    )
    parser.add_argument(
        "--words-output-dir",
        type=Path,
        default=DEFAULT_WORDS_OUTPUT_DIR,
        help=f"Destination folder for word MP3 files (default: {DEFAULT_WORDS_OUTPUT_DIR}).",
    )
    parser.add_argument(
        "--words",
        action="store_true",
        help="Generate word audio MP3s instead of letter audio MP3s.",
    )
    parser.add_argument(
        "--all",
        action="store_true",
        help="Generate both letter and word audio MP3s.",
    )
    parser.add_argument(
        "--only",
        nargs="+",
        help="Optional list of IDs to regenerate (e.g. --only alef be, or --words --only ab komak).",
    )
    return parser.parse_args()


def main() -> None:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    args = parse_args()
    only = set(args.only) if args.only else None

    async def _run() -> None:
        if args.all:
            await generate_batch(LETTERS, args.output_dir, args.voice, args.rate, only=only)
            await generate_batch(
                WORDS,
                args.words_output_dir,
                args.voice,
                args.rate,
                only=only,
                rate_overrides=WORD_RATE_OVERRIDES,
            )
        elif args.words:
            await generate_batch(
                WORDS,
                args.words_output_dir,
                args.voice,
                args.rate,
                only=only,
                rate_overrides=WORD_RATE_OVERRIDES,
            )
        else:
            await generate_batch(LETTERS, args.output_dir, args.voice, args.rate, only=only)

    asyncio.run(_run())


if __name__ == "__main__":
    main()

# Salman Tools

## `generate_font.py` — build `Salman.ttf` from the letter SVGs

Generates a TrueType Persian font from the handwriting-guide SVGs in
`assets/letters/` (115 letterforms covering all 32 letters in their
isolated, initial, medial and final positions).

### Requirements

- Python 3.8+
- [fontTools](https://github.com/fonttools/fonttools)

```bash
pip install fonttools
```

### Usage

Run from the project root:

```bash
python tools/generate_font.py
```

Options:

| Option | Default | Description |
| --- | --- | --- |
| `--svg-dir` | `assets/letters` | Folder containing the letter SVGs. |
| `--output` | `assets/fonts/Salman.ttf` | Path of the generated font. |
| `--trim-connector` | `30.0` | Length (in SVG px) trimmed from the flat baseline connector on joining sides. Increase it for tighter joins, decrease it for looser ones. |

Example:

```bash
python tools/generate_font.py --svg-dir assets/letters --output build/Salman.ttf --trim-connector 24
```

### How it works

1. **Reads the SVGs.** Only the letter body strokes and dots (`#CFD8DC`)
   are used. Number badges and directional arrows are ignored.
2. **Converts strokes to outlines.** Each stroke (`M`, `L`, `Q`, `C` path
   commands) is sampled and expanded into a filled outline with round caps,
   because fonts need closed filled contours. Dots become circles.
3. **Maps the coordinates.** The SVG grid is 400×400 with the writing
   baseline at `y = 270`. It is scaled by `3.4` into a 1000 units-per-em
   font with the baseline at `y = 0`.
4. **Handles connections.** Initial and medial forms connect on the left, and
   medial and final forms connect on the right. The baseline connector ends
   sit on the glyph edges so adjacent letters join on the baseline.
5. **Adds OpenType shaping.** The `init`, `medi` and `fina` features
   (script `arab`) pick the right form automatically when text is typeset.

### What the font contains

- All 32 Persian letters, plus `آ` (U+0622, built from `alef_initial.svg`).
- Extra code points for common variants: Arabic `ك` maps to `ک`, `ي` and `ى`
  map to `ی`, and `ہ` (U+06C1) maps to `ه`.
- Space, no-break space, ZWNJ (`U+200C`), ZWJ (`U+200D`) and tatweel (`ـ`).
- Punctuation: `.` `!` `-` `–` `—` `،` `؟`.

### Known limitations

- Persian digits (`۰–۹`) and the `لا` ligature are not included yet.
- Spacing and joins are a first pass and may need tuning with `--trim-connector`.
- Strokes are expanded to outlines with simple polygons, so contours are
  made of many short line segments (no quadratic curves).
- The font is not yet registered in `pubspec.yaml`.

### When to re-run

Re-run the script after editing any SVG in `assets/letters/` to keep the font
in sync. The SVGs are the single source of truth.

> **Note:** Use LF line endings for all files in this repository, including
> this script and README.

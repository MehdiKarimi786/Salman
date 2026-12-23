# Salman Tools — `generate_audio.py`

## `generate_audio.py` — generate Persian neural TTS audio clips

Generates natural-sounding Persian pronunciation clips (`assets/audio/<id>.mp3`)
for all 32 letters of the Persian alphabet using Microsoft Azure/Edge Neural
Persian voices via [`edge-tts`](https://github.com/rany2/edge-tts).

### Requirements

- Python 3.8+
- `edge-tts`

```bash
pip install edge-tts
```

### Usage

Run from the project root:

```bash
python tools/generate_audio.py
```

Options:

| Option | Default | Description |
| --- | --- | --- |
| `--voice` | `fa-IR-DilaraNeural` | Neural Persian voice (`fa-IR-DilaraNeural` female, `fa-IR-FaridNeural` male). |
| `--rate` | `-10%` | Speaking rate adjustment (e.g. `-15%`, `+0%`). |
| `--output-dir` | `assets/audio` | Destination directory for the generated MP3 files. |
| `--only` | *(all 32)* | Regenerate only the specified letter IDs (e.g. `--only alef be pe`). |

Example (switch to the male Persian voice):

```bash
python tools/generate_audio.py --voice fa-IR-FaridNeural
```

Example (regenerate a few specific letters):

```bash
python tools/generate_audio.py --only be pe te
```

### Output

Writes 32 MP3 files into `assets/audio/` matching each letter's `id` in
`lib/data/persian_alphabet.dart` (`alef.mp3` through `ye.mp3`). The Flutter app
plays these bundled assets directly via `LetterSpeaker`, falling back to device
TTS only if an audio file cannot be played.

### Replacing with human recordings

You can replace any or all files in `assets/audio/<id>.mp3` with your own
recorded MP3 files using the same filenames—no Dart code changes are required.

> **Note:** Use LF line endings for all files in this repository, including
> this script and README.

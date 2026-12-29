# laconic-mac-ocr

On-device OCR for macOS with Apple Vision, as a small Swift CLI. It reads the slides out of a
video (a lecture, a talk, a screen recording of a deck) and recovers the links on them: every
link is checked, what OCR misread by one character is repaired, and the rest is left for a person.

Nothing leaves the Mac except the link checks, which request each link's headers.

**Status:** v0.1 does `slides` and `links`. Images and PDFs are next; the plan is to replace
[mac-ocr](https://github.com/privatenumber/mac-ocr) with a native binary and one JSON contract,
without npm. See [Docs/Design.md](Docs/Design.md) for the decisions and the measurements behind
them.

## Build and install

Requires macOS 13 or later and a Swift 6 toolchain. Which recognition languages exist depends on
the macOS version; `--languages` is checked against this Mac.

```bash
swift build -c release
cp .build/release/laconic-mac-ocr ~/.local/bin/   # or anywhere on your PATH
swift test                                   # 33 tests; the OCR ones make their slides and video on the spot
```

## Use

```bash
# Slides: <stem>.slides.json (every stage of every slide) and <stem>.slides.md (to read)
laconic-mac-ocr slides --languages ru-RU,en-US --ignore-text "ИСП РАН" lecture-8-360p.mp4

# Links on those slides: links.tsv and links.md, each link checked over HTTP
laconic-mac-ocr links --corrections corrections.tsv --out . *.slides.json
```

`<stem>` is the video's name without its extension or a trailing `-<height>p` tag, so
`lecture-8-360p.mp4` gives `lecture-8.slides.json`.

`slides` options:

| Option | Default | What |
|---|---|---|
| `--languages` | detected | Recognition languages in priority order. Name both for mixed text: `ru-RU,en-US`. |
| `--ignore-text` | — | Drop a line such as a logo. Case, spacing and Latin/Cyrillic look-alikes are ignored. Repeatable. |
| `--keep-vertical` | off | Keep vertical text. By default it is dropped: on slides it is a decorative band. |
| `--step` | 2 | Seconds between sampled frames. |
| `--threshold` | 6 | Whole-frame grey difference (0–255) that starts a new stretch. |
| `--text-threshold` | 2 | Grey difference inside the text that makes it compare words before and after. |
| `--min-chars` | 25 | A stretch with less text is not a slide. |
| `--debug` | off | Print every sample's differences and every decision, to calibrate the thresholds. |

`links` reads `*.slides.json`, or plain text files. It writes:

- `links.tsv` with columns `source`, `time`, `context`, `url`, `status`, `state`, `via`,
  `ocr_text`, `final_url`, `note`.
- `links.md`, which ends with the links that need a person.

`--corrections` takes a TSV of `ocr_text`, `url`, `note`. A url of `-` means "not a link". The
fixes are re-applied on every run. `--titles` takes `source`, `title` pairs for the headings.

## Shape

```
laconic-mac-ocr (executable, ArgumentParser): slides, links
        └── LaconicMacOCRCore (library, testable)
                ├── SlideExtractor   ← AVFoundation decode, three change signals, one read per stretch
                ├── TextRecognizer   ← the only Vision text-recognition call
                ├── LinkFinder → LinkRecovery (LinkChecking seam: HTTP in the CLI, a table in tests)
                └── SlideDeck, SlideMarkdown, LinksReport   ← the JSON, TSV and Markdown contracts
```

## Skill

[`skills/laconic-mac-ocr/`](skills/) teaches an agent when and how to run the CLI, and how to
close the loop on links that need a look. Install it next to the binary: see
[skills/README.md](skills/README.md).

## License

Apache 2.0 — see [`LICENSE.txt`](LICENSE.txt).

---
name: laconic-mac-ocr
description: >-
  On-device OCR of lecture, talk and screen-recording videos on macOS with the laconic-mac-ocr CLI
  (Apple Vision, no cloud): pull every slide out of a video as timestamped text, then find the links
  on those slides, check each over HTTP, repair one-character OCR misreadings, and close the loop on
  the rest by reading the frame. Use whenever someone wants the slides, the slide text, or the URLs
  shown in a video — "extract the slides", "what links were on the slides", "OCR this lecture / talk /
  WWDC session", "вытащи слайды из видео", "какие ссылки были на слайдах", "распознай текст со
  слайдов" — or has a transcript without the URLs the speaker pointed at. Also checks the links in any
  plain text file, and reads single images — "what does this screenshot say", "find the button's
  coordinates". PDFs are still mac-ocr's job until laconic-mac-ocr gains `pdf`.
---

# laconic-mac-ocr — slides and links out of videos

## Before running

`command -v laconic-mac-ocr`. If it is missing, build it from the repository
(`swift build -c release`) and put `.build/release/laconic-mac-ocr` on the PATH.

## Workflow

1. **Slides.** `laconic-mac-ocr slides --languages ru-RU,en-US VIDEO…` writes `<stem>.slides.json`
   and `<stem>.slides.md` next to each video (`--out DIR` to change). Name every language on the
   slides. Add `--ignore-text "<logo>"` for a logo on every slide.
2. **Skim one `.slides.md`.** The headings should read as slide titles. If slides are missing,
   see *Thresholds*.
3. **Links.** `laconic-mac-ocr links --out DIR *.slides.json` writes `links.tsv` and `links.md`.
4. **Close the loop on "Need a look".** For each row:
   - Save the frame: `laconic-mac-ocr frame VIDEO --at 06:41`. Then look at the PNG.
   - If the URL is legible, add a row to a corrections TSV: the exact `ocr_text` from
     `links.tsv`, the URL, and a note naming the frame's time.
   - If the text is not a link, use `-` as the URL.
   - Re-run `links` with `--corrections FILE`.
   - A `dead` or `broken` link whose frame reads correctly is simply gone. Leave it.
   - A `moved` link loads, but on an index or category page that no longer names it. The article
     may be in the Wayback Machine, or at a new address you can find by its title.

## Single images

`laconic-mac-ocr image FILE…` reads still images — screenshots, renders, photos:

- Plain run prints the recognised lines in reading order; several files get `== path` headers.
- `--boxes --scale 3` prints `x,y,w,h<TAB>text` in points for a 3× screenshot — tap coordinates.
  Tap the text's own centre, not the row around it: a Form button is smaller than its row.
- `--find TEXT` prints only matching lines and exits 1 when a file has none — use it to assert a
  screen actually shows what you expect before tapping.
- `--region x,y,w,h` reads only that fraction of the image; boxes still cover the whole image.
- `--json` gives `{schema, image, width, height, lines}` per file.

## Rules

- **Read the frame before correcting.** A correction is a claim about what the slide says.
- **A page that loads after a redirect is not proof.** The CLI reports sign-in walls as `auth`
  and refuses repairs that land on another page. Don't hand-fix around that.
- **Confidence has three levels** (0.3, 0.5, 1). Don't filter on it finely.
- **Small text in picture-in-picture shots is unreliable at 360p.** A higher-quality video helps;
  upscaling doesn't.

## Thresholds

Only change these when the output looks wrong. Check with `slides --debug` first, which prints
`d=` (whole frame) and `text=` (inside the text) for every sample.

- **Slides missing:** lower `--text-threshold` (default 2). A lower threshold costs reads, never a
  wrong split.
- **One slide cut into many by lecturer shots:** raise `--threshold` (default 6).

## Output

- **`.slides.json`**: `schema`, `video`, `duration`, `step`, `threshold`, `textThreshold`, and
  `slides[]`.
  - Each slide has `start`, `end`, `frame`, `title` and `lines[]`.
  - Each line has `text`, `confidence` and `box` (x, y, w, h, normalised, origin top left).
  - It keeps every stage of a build-up. The `.md` shows the fullest stage.
- **`links.tsv`**: `source`, `time`, `context`, `url`, `status`, `state`, `via`, `ocr_text`,
  `final_url`, `note`.
  - `state` is one of `ok`, `blocked`, `auth`, `moved`, `broken`, `tls`, `dead`.
  - `via` is one of `ocr`, `joined`, `repaired`, `corrected`.

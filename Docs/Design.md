# Design

Decisions, with what they beat and the measurements behind them. The numbers come from the
first corpus this ran on: 15 FSTEC/ISP RAS lectures, about 3.6 hours of 360p video in Russian and
English, 2026-09-21.

## Scope

**v0.2 reads slides out of videos, the links on them, and the text in still images.
PDFs come next, to replace [mac-ocr](https://github.com/privatenumber/mac-ocr).**

mac-ocr already reads images and PDFs with the same Vision engine, the same options
(`-l ru-RU -l en-US`, `--no-language-correction`) and the same per-line JSON. But it ships
through npm, and it has no video input. Neither it nor the video tools found — slide-extractor
(OpenCV and Tesseract), ocrvid, a Video-OCR skill that needs ffmpeg — recover links. One native
Swift binary with one JSON contract is the goal; `pdf` is the next command.

## Decoding: AVFoundation, not ffmpeg

`AVAssetReader` decodes sequentially, with hardware decoding and no dependency. The machine this
was built on has no ffmpeg. Keeping one frame every 2 s, the whole corpus takes 4 min 56 s. The
whole-frame signal alone took 3 min 4 s; the in-text signal and the reads it triggers cost the
rest.

## Where one slide ends and the next begins

Three signals, cheapest first:

1. **Whole-frame grey difference** between consecutive samples (64×36 thumbnail, mean absolute
   difference, 0–255). Above 6 a stretch ends. On a 12-minute lecture it was cleanly bimodal:
   273 of 365 samples under 4, 77 over 20. It catches every cut between lecturer and slide.
2. **The change inside the text regions**, measured over the text cells of both frames (Vision's
   text-rectangle detection, which finds text without reading it). Above 2, the words are
   compared.
3. **The words**, read from the frames before and after. A new title, or less than half the words
   shared, splits the stretch.

Why the second and third exist: **the whole-frame difference cannot see one slide replace another
on the same template.** A synthetic three-slide deck scored 1.27 and 0.96 at its changes, against
0.02 for a still frame and up to about 4 for a lecturer moving. The first version therefore
returned the last slide only, and lost the other two without a trace. Inside the text regions the
same changes score 6.6 and 8.7.

The in-text signal alone can't decide either. In picture-in-picture shots the lecturer moves
across a blurred enlargement of the slide behind them, and that scores 3–8 as well. So it only
*triggers* a word comparison; a trigger costs two reads and never splits on its own.

On the FSTEC corpus, which has frequent cuts to the lecturer, the third signal changed little:
589 stages became 591. Checked word by word (every earlier stage's words against the new stages
within 12 s), **no slide was lost**. The cuts had protected the old splitter there; a plain
recording of a deck would not.

The price of splitting when in doubt: **4 duplicate entries across 15 lectures.** Each is a
small-print slide in picture-in-picture, read differently from two frames, whose garbled titles
differ. A missed split would lose a slide silently, so the duplicates are kept.

Rejected:
- **Text-layout distance** (Jaccard over the text cells) as the trigger: titles of the same
  width moved it by 0.02.
- **A lower whole-frame threshold**: it can't separate a text change (~1) from a lecturer
  moving (up to ~4).
- **Reading a frame at fixed intervals**: it costs reads everywhere, and still misses slides
  shown for less than the interval.

## Which frame to read, and what to keep

The **last** frame of a stretch of two or more samples:

- A slide that builds up bullet by bullet shows the most at its end.
- A one-sample stretch is almost always a fade.
- A stretch with fewer than 25 recognised characters is the lecturer or a logo, not a slide.

**The JSON keeps every stage**, merging a neighbour only when one's words nearly contain the
other's (85%), and never when that would drop a line that looks like a link. **The Markdown is a
reading view**:

- It folds neighbouring stages that share a title, compared on letters and digits only, so
  "(1/2)" and "(2/2)" stay apart.
- It shows each slide's fullest stage.

The slide title is the first line with six or more letters or digits.

## Recognition

- **Language correction is off.** It "corrects" URLs and identifiers.
- **Vertical text is dropped**: a line more than three times taller than wide. On slides that
  is a decorative band. The FSTEC lectures carry «Институт системного программирования РАН» down
  the right edge, 0.02 of the width and up to 0.85 of the height.
- **`--ignore-text` drops a line such as a logo.** It compares after folding case, spacing and
  Latin/Cyrillic look-alikes, because OCR reads «РАН» back as «PAH».
- **Confidence is a three-level signal.** Over 8,445 lines it took exactly three values: 0.3, 0.5
  and 1. Don't threshold it finely.
- **Small print in picture-in-picture shots is beyond 360p.** A 360p frame (640×360) gave several
  errors per URL. Upscaling the frame 2–3× before recognition fixed some lines and broke others;
  a higher-quality source is the fix. See *Corrections*.

## Images

`image` reads one still per file — screenshots, renders, photos — through the same
`TextRecognizer` as the slides path, with two differences:

- **Boxes stay in whole-image coordinates.** `--region` narrows what gets *read* (the crop is
  recognised, then each box is mapped back), never what gets *reported*: `--boxes`, `--json` and
  `--find` always speak about the file the caller opened. A crop-relative box would need the
  region to interpret — and a consumer tapping coordinates would have to re-derive it.
- **Vertical text is kept** (`keepsVerticalText: true`). The slide rule — drop lines more than
  three times taller than wide — exists for decorative side bands. On a screenshot a lone "I" or
  "1" is legitimately tall; the cost of keeping a band is one extra line, the cost of dropping a
  glyph is a wrong read.
- **`--find` boxes are word-precise.** Vision's `.accurate` range boxes cover the word or words
  containing the match, so "AB" inside "ABAB" is two hits on one box and collapses to a single
  row. The printed text stays the full line; `--json` reports the same boxes.

Decode goes through ImageIO's thumbnail path with `kCGImageSourceCreateThumbnailWithTransform`,
so EXIF orientation is applied at full size — the stored pixels of a rotated photo come back
upright, and `width`/`height` in `--json` are the displayed ones.

## Links

1. **Candidates.** A URL with a scheme, or a bare `name.tld/…` from a fixed list of top-level
   domains. A URL that ends its line, followed by one unbroken URL-ish token, is also offered
   rejoined, because slides wrap long URLs.
2. **Check.** A GET that stops at the headers, with a browser User-Agent and a 300 ms pause
   between requests.
3. **Repair.** After a clear miss (404, 410, no such host), try the spellings one OCR-confusable
   character away (`O`/`0`, `l`/`1`/`I`, `rn`/`m`). Keep one **only if it loads the page it asked
   for**. Measured: gitlab.ispras.ru sends a *misspelt* project path to `/users/sign_in` (200) and
   answers the real, private one with a plain 404. The first version accepted `svace-supp0rt`
   over a correctly read `svace-support` because of it. A redirect to a sign-in page is reported
   as `auth`, not `ok`.
4. **Moved.** A redirect that drops the link's identity lands on an index, not the page. The
   identity is its last path segment when that is a slug (eight or more characters with a hyphen
   or underscore) or a number of five or more digits. Measured on the corpus: a ZecOps article now
   answers with Jamf's blog category page, and a SpecterOps post with the blog's front page, both
   200. Habr's move to `/companies/dsec/articles/468691` keeps its id and stays `ok`. Shortener
   codes such as `bit.ly/3ARSuTJ` are not slug-like, so they may redirect anywhere.
5. **Corrections.** What is garbled worse is fixed by a person looking at the frame. The fix goes
   in a TSV keyed by the exact OCR text and is re-applied on every run, so it survives re-runs.
6. **Drop and dedupe.** A bare `name.tld` whose host doesn't exist was never a link (`obj.next`).
   A link read twice in one source is kept once.

Out of scope: canonical keys. Consumers key links their own way; telegram-kb, for example, uses
`url_canonical`. `links.tsv` gives each link as used and its `final_url`, so both can be keyed.

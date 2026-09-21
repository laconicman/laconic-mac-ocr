# Skills

One skill ships with this package:

- **[`laconic-mac-ocr/`](laconic-mac-ocr/)** — when to run the CLI, the slides → links workflow,
  and how to close the loop on links OCR could not read.

## Prerequisite

The `laconic-mac-ocr` binary must be on your `PATH`. See **Build and install** in the
[root README](../README.md).

## Install the skill

Copy it, which takes a snapshot of what's checked in:

```bash
cp -R skills/laconic-mac-ocr ~/.claude/skills/laconic-mac-ocr
```

Or link it, so it follows this checkout:

```bash
ln -s "$PWD/skills/laconic-mac-ocr" ~/.claude/skills/laconic-mac-ocr
```

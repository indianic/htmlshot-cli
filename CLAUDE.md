# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

**htmlshot** — A macOS bash script that batch-screenshots HTML files to images using headless Chromium (Puppeteer). Self-installs Node.js + Puppeteer + Chromium on first run into `~/.htmlshot`.

## Architecture

Single-file tool with two layers:

- **`htmlshot.sh`** — Bash wrapper (compatible with macOS bash 3.2+). Handles argument parsing, dependency bootstrapping (Node via Homebrew, Puppeteer), HTML file discovery, job file creation (TSV: input path → output path), and progress display.
- **Embedded `runner.js`** — Node/Puppeteer script written at runtime to `~/.htmlshot/runner.js`. Reads the job file, launches one Chromium instance, iterates pages, emits `@@OK`/`@@FAIL`/`@@DONE`/`@@FATAL` protocol lines on stdout that the bash wrapper parses for progress.

## Key Paths

- `~/.htmlshot/` — Runtime home: `node_modules/`, `runner.js`, `install.log`
- Job file: temp file (`mktemp -t htmlshot.XXXXXX`), cleaned up on exit via trap

## Running

```bash
# Make executable (first time)
chmod +x htmlshot.sh

# Basic: single file
./htmlshot.sh ./page.html ./output-dir

# Folder of HTML files, full-page, retina
./htmlshot.sh ./html-folder ./shots -f -s 2

# Dry run (no rendering, just shows what would happen)
./htmlshot.sh ./src ./out --dry-run

# Force reinstall dependencies
./htmlshot.sh ./page.html ./out --clean
```

## Communication Protocol (bash ↔ Node)

Configuration passes via `HS_*` environment variables (e.g., `HS_WIDTH`, `HS_FORMAT`, `HS_DARK`). The Node runner emits tab-separated protocol lines: `@@TOTAL`, `@@OK`, `@@FAIL`, `@@FATAL`, `@@DONE`. The bash wrapper parses these to drive the progress bar and summary.

## Development Notes

- No build step, no tests, no linter — it's a single self-contained shell script.
- Format normalization: `jpg` is mapped to `jpeg` internally; file extension uses `.jpg`.
- Recursive folder mode is flat output — name collisions silently overwrite.
- Existing output files are skipped unless `--overwrite` is passed.

#!/usr/bin/env bash
#
# ╦ ╦╔╦╗╔╦╗╦  ╔═╗╦ ╦╔═╗╔╦╗
# ╠═╣ ║ ║║║║  ╚═╗╠═╣║ ║ ║
# ╩ ╩ ╩ ╩ ╩╩═╝╚═╝╩ ╩╚═╝ ╩
#
# htmlshot — Batch-screenshot HTML files using headless Chromium.
# Accepts a single .html file OR a folder of HTML files and renders each one
# to an image (same basename) inside a target folder. Auto-installs its
# dependencies (Node.js via Homebrew + Puppeteer/Chromium) on first run.
#
# Author: built for Sandeep
# License: MIT
#
# Compatible with macOS default bash 3.2+.
# ---------------------------------------------------------------------------

VERSION="1.0.0"
APP_NAME="htmlshot"
APP_HOME="${HOME}/.htmlshot"
RUNNER="${APP_HOME}/runner.js"
JOBFILE=""

# ---------------------------------------------------------------------------
# Defaults
# ---------------------------------------------------------------------------
SOURCE=""
TARGET=""
WIDTH="1280"
HEIGHT="800"
SCALE="1"
WIDTH_SET="0"         # did the user pass --width?
SCALE_SET="0"         # did the user pass --scale?
STITCH=""             # "" = auto (on for full-page URL captures), 1/0 to force
FORMAT="png"          # png | jpeg | webp  (jpg is accepted and mapped to jpeg)
QUALITY=""            # 0-100, only for jpeg/webp
FULLPAGE="0"
RECURSIVE="0"
DELAY="0"             # ms to wait after load, before capture
WAITUNTIL="networkidle2"   # load|domcontentloaded|networkidle0|networkidle2
WAITUNTIL_SET="0"          # did the user pick --wait-until explicitly?
SELECTOR=""           # capture only a single CSS-selected element
TIMEOUT="30000"       # navigation timeout (ms)
STATES="1"            # capture each in-page state (nav sections / modals)   [default on]
STATE_SELECTOR=""     # CSS for trigger elements (default: in-page anchor links)
AUTOTABS="1"          # auto-detect nav/tab groups (JS-driven prototypes)     [default on]
TABMIN="3"            # min sibling buttons/links for a container to count as tabs
CRAWL="1"             # recursive crawl: nested menus, sub-tabs, modals, tabs  [default on]
CRAWLDEPTH="3"        # how many levels deep the crawler follows
MAXSHOTS="120"        # per-file safety cap on captured states
FOLLOW="0"            # URL mode: follow links and screenshot each page
SAMEDOMAIN="1"        # when following, stay on the seed's domain
MAXPAGES="50"         # follow mode: max pages to screenshot
FOLLOWDEPTH="2"       # follow mode: how many link-hops from the seed
MODE_SET="0"          # did the user explicitly choose a state mode?
URLMODE="0"           # is the source an http(s) URL?
LOGIN="0"             # perform a form login before capturing
LOGIN_URL=""          # page with the login form (defaults to the source URL)
LOGIN_USER=""         # username/email value  (or $HTMLSHOT_USERNAME)
LOGIN_PASS=""         # password value        (or $HTMLSHOT_PASSWORD)
USER_SEL=""           # CSS for the username field (auto-detected if empty)
PASS_SEL=""           # CSS for the password field (default input[type=password])
SUBMIT_SEL=""         # CSS for the submit control  (auto-detected if empty)
LOGIN_WAIT="2500"     # ms to wait after submitting the login form
NOBASE="0"            # skip the initial (unclicked) screenshot
DARK="0"
OVERWRITE="0"
DRYRUN="0"
CLEAN="0"
NOCOLOR="0"
QUIET="0"

# ---------------------------------------------------------------------------
# Argument parsing
# ---------------------------------------------------------------------------
# Interpret a flag value as a boolean → prints 1 (on) or 0 (off).
# Accepts no/false/0/off/n (any case) as off; anything else is on.
parse_bool() {
  case "$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')" in
    no|false|0|off|n|disable|disabled) printf '0' ;;
    *)                                  printf '1' ;;
  esac
}

POS=()
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help)        SHOW_HELP=1; shift ;;
    -v|--version)     echo "${APP_NAME} ${VERSION}"; exit 0 ;;
    -o|--output)      TARGET="$2"; shift 2 ;;
    -w|--width)       WIDTH="$2"; WIDTH_SET="1"; shift 2 ;;
    -H|--height)      HEIGHT="$2"; shift 2 ;;
    -s|--scale)       SCALE="$2"; SCALE_SET="1"; shift 2 ;;
    --stitch)         STITCH="1"; shift ;;
    --stitch=*)       STITCH="$(parse_bool "${1#*=}")"; shift ;;
    --no-stitch)      STITCH="0"; shift ;;
    -f|--full-page)   FULLPAGE="1"; shift ;;
    -r|--recursive)   RECURSIVE="1"; shift ;;
    -F|--format)      FORMAT="$2"; shift 2 ;;
    -q|--quality)     QUALITY="$2"; shift 2 ;;
    -d|--delay)       DELAY="$2"; shift 2 ;;
    --wait-until)     WAITUNTIL="$2"; WAITUNTIL_SET="1"; shift 2 ;;
    --selector)       SELECTOR="$2"; shift 2 ;;
    --timeout)        TIMEOUT="$2"; shift 2 ;;
    --states)         STATES="1"; MODE_SET="1"; shift ;;
    --states=*)       STATES="$(parse_bool "${1#*=}")"; MODE_SET="1"; shift ;;
    --no-states)      STATES="0"; MODE_SET="1"; shift ;;
    --state-selector) STATE_SELECTOR="$2"; STATES="1"; MODE_SET="1"; shift 2 ;;
    --auto-tabs)      AUTOTABS="1"; MODE_SET="1"; shift ;;
    --auto-tabs=*)    AUTOTABS="$(parse_bool "${1#*=}")"; MODE_SET="1"; shift ;;
    --no-auto-tabs)   AUTOTABS="0"; MODE_SET="1"; shift ;;
    --tab-min)        TABMIN="$2"; shift 2 ;;
    --crawl)          CRAWL="1"; MODE_SET="1"; shift ;;
    --crawl=*)        CRAWL="$(parse_bool "${1#*=}")"; MODE_SET="1"; shift ;;
    --no-crawl)       CRAWL="0"; MODE_SET="1"; shift ;;
    --crawl-depth)    CRAWLDEPTH="$2"; CRAWL="1"; MODE_SET="1"; shift 2 ;;
    --max-shots)      MAXSHOTS="$2"; shift 2 ;;
    --follow)         FOLLOW="1"; shift ;;
    --follow=*)       FOLLOW="$(parse_bool "${1#*=}")"; shift ;;
    --follow-depth)   FOLLOWDEPTH="$2"; FOLLOW="1"; shift 2 ;;
    --max-pages)      MAXPAGES="$2"; shift 2 ;;
    --same-domain=*)  SAMEDOMAIN="$(parse_bool "${1#*=}")"; shift ;;
    --allow-external) SAMEDOMAIN="0"; shift ;;
    --login)          LOGIN="1"; shift ;;
    --login-url)      LOGIN_URL="$2"; LOGIN="1"; shift 2 ;;
    --username|--user) LOGIN_USER="$2"; LOGIN="1"; shift 2 ;;
    --password)       LOGIN_PASS="$2"; LOGIN="1"; PASS_CLI="1"; shift 2 ;;
    --user-selector)  USER_SEL="$2"; shift 2 ;;
    --pass-selector)  PASS_SEL="$2"; shift 2 ;;
    --submit-selector) SUBMIT_SEL="$2"; shift 2 ;;
    --login-wait)     LOGIN_WAIT="$2"; shift 2 ;;
    --no-base)        NOBASE="1"; shift ;;
    --dark)           DARK="1"; shift ;;
    --overwrite)      OVERWRITE="1"; shift ;;
    -n|--dry-run)     DRYRUN="1"; shift ;;
    --clean)          CLEAN="1"; shift ;;
    --no-color)       NOCOLOR="1"; shift ;;
    --quiet)          QUIET="1"; shift ;;
    --)               shift; while [ $# -gt 0 ]; do POS+=("$1"); shift; done ;;
    -*)               echo "Unknown option: $1  (try --help)" >&2; exit 2 ;;
    *)                POS+=("$1"); shift ;;
  esac
done

# Positional fallbacks:  htmlshot <source> [target]
[ -z "$SOURCE" ] && [ ${#POS[@]} -ge 1 ] && SOURCE="${POS[0]}"
[ -z "$TARGET" ] && [ ${#POS[@]} -ge 2 ] && TARGET="${POS[1]}"

# ---------------------------------------------------------------------------
# Colors (TTY-aware)
# ---------------------------------------------------------------------------
if [ -t 1 ] && [ "$NOCOLOR" != "1" ]; then
  C_RESET=$'\033[0m'; C_BOLD=$'\033[1m'; C_DIM=$'\033[2m'
  C_RED=$'\033[31m'; C_GREEN=$'\033[32m'; C_YELLOW=$'\033[33m'
  C_BLUE=$'\033[34m'; C_MAGENTA=$'\033[35m'; C_CYAN=$'\033[36m'; C_GREY=$'\033[90m'
else
  C_RESET=""; C_BOLD=""; C_DIM=""; C_RED=""; C_GREEN=""; C_YELLOW=""
  C_BLUE=""; C_MAGENTA=""; C_CYAN=""; C_GREY=""
fi

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
info()  { [ "$QUIET" = "1" ] || printf "  ${C_CYAN}›${C_RESET} %s\n" "$*"; }
ok()    { [ "$QUIET" = "1" ] || printf "  ${C_GREEN}✔${C_RESET} %s\n" "$*"; }
warn()  { printf "  ${C_YELLOW}!${C_RESET} %s\n" "$*" >&2; }
die()   { printf "  ${C_RED}✘ %s${C_RESET}\n" "$*" >&2; exit 1; }

banner() {
  [ "$QUIET" = "1" ] && return
  printf "\n"
  printf "  ${C_CYAN}${C_BOLD}╦ ╦╔╦╗╔╦╗╦  ╔═╗╦ ╦╔═╗╔╦╗${C_RESET}\n"
  printf "  ${C_CYAN}${C_BOLD}╠═╣ ║ ║║║║  ╚═╗╠═╣║ ║ ║ ${C_RESET}\n"
  printf "  ${C_CYAN}${C_BOLD}╩ ╩ ╩ ╩ ╩╩═╝╚═╝╩ ╩╚═╝ ╩ ${C_RESET}${C_DIM}v%s${C_RESET}\n" "$VERSION"
  printf "  ${C_GREY}HTML → image, in batch, with headless Chromium${C_RESET}\n\n"
}

repeat_char() {  # $1 = count, $2 = char
  local n="$1" ch="$2" out="" k=0
  while [ "$k" -lt "$n" ]; do out="$out$ch"; k=$((k+1)); done
  printf '%s' "$out"
}

# Portable absolute path (macOS-safe, no realpath dependency)
abspath() {
  if [ -d "$1" ]; then
    ( cd "$1" 2>/dev/null && pwd )
  else
    local d b
    d="$(dirname "$1")"; b="$(basename "$1")"
    ( cd "$d" 2>/dev/null && printf '%s/%s\n' "$(pwd)" "$b" )
  fi
}

# Turn a URL into a filename stem: strip scheme, keep host+path, slugify.
url_slug() {
  local u="$1"
  u="${u#http://}"; u="${u#https://}"
  u="${u%%#*}"          # drop fragment
  u="${u%/}"            # drop trailing slash
  local s
  s="$(printf '%s' "$u" | tr -c 'A-Za-z0-9' '-' | tr -s '-')"
  s="${s#-}"; s="${s%-}"
  [ -z "$s" ] && s="page"
  printf '%s' "$(printf '%s' "$s" | cut -c1-80)"
}

SPIN_FRAMES=('⠋' '⠙' '⠹' '⠸' '⠼' '⠴' '⠦' '⠧' '⠇' '⠏')
spin() {  # $1 = pid, $2 = message
  local pid="$1" msg="$2" i=0
  while kill -0 "$pid" 2>/dev/null; do
    printf "\r  ${C_CYAN}%s${C_RESET} %s" "${SPIN_FRAMES[$((i % ${#SPIN_FRAMES[@]}))]}" "$msg"
    i=$((i+1)); sleep 0.1
  done
  printf "\r\033[K"
}

draw_bar() {  # $1 = current, $2 = total, $3 = label
  [ "$QUIET" = "1" ] && return
  local cur="$1" total="$2" name="$3" width=22
  [ "${total:-0}" -le 0 ] && return
  # In follow/crawl modes the true total isn't known upfront and cur can exceed
  # the seed count — grow the denominator so the bar reads sanely (never >100%).
  [ "$cur" -gt "$total" ] && total="$cur"
  local filled=$(( cur * width / total ))
  [ "$filled" -gt "$width" ] && filled=$width
  local empty=$(( width - filled )) pct=$(( cur * 100 / total ))
  local bar="$(repeat_char "$filled" '█')$(repeat_char "$empty" '░')"
  printf "\r  ${C_CYAN}%s${C_RESET} ${C_DIM}%3d%%${C_RESET} ${C_GREY}%s/%s${C_RESET} %s\033[K" \
    "$bar" "$pct" "$cur" "$total" "$name"
}

cleanup() { [ -n "$JOBFILE" ] && [ -f "$JOBFILE" ] && rm -f "$JOBFILE"; }
trap cleanup EXIT INT TERM

# ---------------------------------------------------------------------------
# Help
# ---------------------------------------------------------------------------
show_help() {
  banner
  cat <<EOF
  ${C_BOLD}USAGE${C_RESET}
    ${APP_NAME} ${C_CYAN}<source>${C_RESET} ${C_CYAN}<target>${C_RESET} [options]
    ${APP_NAME} ${C_CYAN}-o <target>${C_RESET} <source> [options]

    ${C_DIM}<source>${C_RESET}  A single .html/.htm file, a folder of them, or an http(s) URL.
    ${C_DIM}<target>${C_RESET}  Output folder for the images (created if missing).

  ${C_BOLD}OPTIONS${C_RESET}
    ${C_GREEN}-o, --output${C_RESET} DIR        Target folder (alt to positional arg)
    ${C_GREEN}-w, --width${C_RESET} PX           Viewport width            ${C_DIM}(default 1280)${C_RESET}
    ${C_GREEN}-H, --height${C_RESET} PX          Viewport height           ${C_DIM}(default 800)${C_RESET}
    ${C_GREEN}-s, --scale${C_RESET} N            Device scale / retina     ${C_DIM}(default 1, use 2)${C_RESET}
    ${C_GREEN}-f, --full-page${C_RESET}          Capture full scroll height
    ${C_GREEN}-F, --format${C_RESET} FMT         png | jpeg | webp         ${C_DIM}(default png)${C_RESET}
    ${C_GREEN}-q, --quality${C_RESET} N          Quality 0-100 (jpeg/webp)
    ${C_GREEN}-r, --recursive${C_RESET}          Recurse into subfolders
    ${C_GREEN}-d, --delay${C_RESET} MS           Wait after load before capture
    ${C_GREEN}    --wait-until${C_RESET} EVENT   load|domcontentloaded|networkidle0|networkidle2
    ${C_GREEN}    --selector${C_RESET} CSS       Capture only one element (e.g. ".card")
    ${C_GREEN}    --timeout${C_RESET} MS         Navigation timeout        ${C_DIM}(default 30000)${C_RESET}
  ${C_BOLD}STATE CAPTURE${C_RESET} ${C_DIM}(all ON by default for local files; disable with =no)${C_RESET}
    ${C_GREEN}    --crawl${C_RESET}[=no]         Deep crawl: nested menus, sub-tabs, modals, in-modal tabs
    ${C_GREEN}    --auto-tabs${C_RESET}[=no]     Auto-detect nav/tab groups (JS prototypes, no anchors)
    ${C_GREEN}    --states${C_RESET}[=no]        In-page states via anchors / --state-selector
    ${C_GREEN}    --state-selector${C_RESET} CSS Trigger elements to click  ${C_DIM}(default in-page <a href="#..">)${C_RESET}
    ${C_GREEN}    --tab-min${C_RESET} N          Min sibling buttons to count as a tab group ${C_DIM}(default 3)${C_RESET}
    ${C_GREEN}    --crawl-depth${C_RESET} N      How many levels deep to follow    ${C_DIM}(default 3)${C_RESET}
    ${C_GREEN}    --max-shots${C_RESET} N        Per-file cap on captured states    ${C_DIM}(default 120)${C_RESET}
    ${C_GREEN}    --no-base${C_RESET}            Skip the initial (unclicked) shot
    ${C_DIM}Tip: pass a plain screenshot with  --crawl=no --auto-tabs=no --states=no${C_RESET}

  ${C_BOLD}URL SOURCES${C_RESET} ${C_DIM}(source may be an http(s) URL; state capture OFF unless opted in)${C_RESET}
    ${C_DIM}URLs default to 1440px wide @2x retina, wait-until=load, and stitched full-page.${C_RESET}
    ${C_GREEN}    --stitch${C_RESET}[=no]        Tiled retina full-page capture ${C_DIM}(auto-on for -f URLs)${C_RESET}
    ${C_GREEN}    --follow${C_RESET}[=no]        Follow links & shot each page ${C_DIM}(honors --crawl per page)${C_RESET}
    ${C_GREEN}    --follow-depth${C_RESET} N     Link-hops from the seed URL        ${C_DIM}(default 2)${C_RESET}
    ${C_GREEN}    --max-pages${C_RESET} N        Max pages to screenshot           ${C_DIM}(default 50)${C_RESET}
    ${C_GREEN}    --same-domain${C_RESET}=no     Allow off-domain links ${C_DIM}(alias: --allow-external)${C_RESET}

  ${C_BOLD}LOGIN${C_RESET} ${C_DIM}(fill a form once; the session is reused for every capture)${C_RESET}
    ${C_GREEN}    --login${C_RESET}              Enable form login (with env-provided creds)
    ${C_GREEN}    --login-url${C_RESET} URL      Page holding the form  ${C_DIM}(default: the source URL)${C_RESET}
    ${C_GREEN}    --username${C_RESET} V         Username/email    ${C_DIM}(or export HTMLSHOT_USERNAME)${C_RESET}
    ${C_GREEN}    --password${C_RESET} V         Password          ${C_DIM}(or export HTMLSHOT_PASSWORD — preferred)${C_RESET}
    ${C_GREEN}    --user-selector${C_RESET} CSS  Username field    ${C_DIM}(auto-detected if omitted)${C_RESET}
    ${C_GREEN}    --pass-selector${C_RESET} CSS  Password field    ${C_DIM}(default input[type=password])${C_RESET}
    ${C_GREEN}    --submit-selector${C_RESET} CSS Submit control   ${C_DIM}(auto-detected / Enter key)${C_RESET}
    ${C_GREEN}    --login-wait${C_RESET} MS      Wait after submit                 ${C_DIM}(default 2500)${C_RESET}
    ${C_GREEN}    --dark${C_RESET}               Emulate prefers-color-scheme: dark
    ${C_GREEN}    --overwrite${C_RESET}          Overwrite existing images (else skip)
    ${C_GREEN}-n, --dry-run${C_RESET}            List what would be captured, do nothing
    ${C_GREEN}    --clean${C_RESET}              Reinstall dependencies
    ${C_GREEN}    --quiet${C_RESET}              Suppress decorative output
    ${C_GREEN}    --no-color${C_RESET}           Disable ANSI colors
    ${C_GREEN}-h, --help${C_RESET}               Show this help
    ${C_GREEN}-v, --version${C_RESET}            Show version

  ${C_BOLD}EXAMPLES${C_RESET}
    ${C_DIM}# One file -> ./shots/index.png${C_RESET}
    ${APP_NAME} ./index.html ./shots

    ${C_DIM}# A whole prototype folder, full-page, retina${C_RESET}
    ${APP_NAME} ./felt-prototype ./shots -f -s 2

    ${C_DIM}# Recursive, JPEG at 85% quality, dark mode${C_RESET}
    ${APP_NAME} ./src -o ./out -r -F jpeg -q 85 --dark

    ${C_DIM}# Mobile-sized capture of a single component${C_RESET}
    ${APP_NAME} ./ui.html ./out -w 390 -H 844 --selector ".phone"

    ${C_DIM}# Admin panel: shot the base view + every in-page nav section${C_RESET}
    ${APP_NAME} ./admin.html ./out --states -f

    ${C_DIM}# Capture each modal opened by buttons with data-modal-trigger${C_RESET}
    ${APP_NAME} ./admin.html ./out --state-selector "[data-modal-trigger]"

    ${C_DIM}# JS-driven prototype (design export): auto-shot every tab/screen${C_RESET}
    ${APP_NAME} "./Admin Panel.dc.html" ./out --auto-tabs -f -d 400

    ${C_DIM}# Deep is the DEFAULT now — this alone crawls every tab/modal${C_RESET}
    ${APP_NAME} ./prototypes ./out -f

    ${C_DIM}# Just the base view, no clicking around${C_RESET}
    ${APP_NAME} ./page.html ./out --crawl=no --auto-tabs=no --states=no

    ${C_DIM}# Single live URL (base screenshot only)${C_RESET}
    ${APP_NAME} https://example.com ./out -f

    ${C_DIM}# Crawl a site, same-domain only, 2 hops, up to 40 pages${C_RESET}
    ${APP_NAME} https://example.com ./out --follow --follow-depth 2 --max-pages 40 -f

    ${C_DIM}# Log in, then deep-crawl the whole authenticated backend${C_RESET}
    ${C_DIM}# (password from env keeps it out of shell history)${C_RESET}
    export HTMLSHOT_PASSWORD='s3cret'
    ${APP_NAME} https://app.example.com/dashboard ./out \\
      --login-url https://app.example.com/login --username admin@ex.com \\
      --follow --crawl -f

  ${C_GREY}First run downloads Node (via Homebrew if needed) + Chromium into ${APP_HOME}${C_RESET}
EOF
}

[ -n "${SHOW_HELP:-}" ] && { show_help; exit 0; }

# ---------------------------------------------------------------------------
# Validate inputs
# ---------------------------------------------------------------------------
banner

[ -z "$SOURCE" ] && die "No source given. Run '${APP_NAME} --help'."
case "$SOURCE" in
  http://*|https://*) URLMODE="1" ;;
esac
[ "$URLMODE" = "1" ] || [ -e "$SOURCE" ] || die "Source not found: $SOURCE"
[ -z "$TARGET" ] && die "No target folder given. Run '${APP_NAME} --help'."

# For live URLs, don't click around by default (a stray click could mutate a
# real site). Base screenshot only, unless the user explicitly picks a mode.
if [ "$URLMODE" = "1" ] && [ "$MODE_SET" != "1" ]; then
  STATES="0"; AUTOTABS="0"; CRAWL="0"
fi
# Live sites rarely reach 'networkidle' (ads/analytics/websockets keep traffic
# flowing), so default URL sources to 'load' unless the user chose otherwise.
if [ "$URLMODE" = "1" ] && [ "$WAITUNTIL_SET" != "1" ]; then
  WAITUNTIL="load"
fi
# Better defaults for live URLs: desktop width + retina scale for crisp text.
if [ "$URLMODE" = "1" ]; then
  [ "$WIDTH_SET" != "1" ] && WIDTH="1440"
  [ "$SCALE_SET" != "1" ] && SCALE="2"
fi

# Stitch mode: auto-on for full-page captures (tiled retina capture avoids
# Chrome's height limit and renders every section). Off for element/selector
# shots and non-PNG. Explicit --stitch / --no-stitch overrides.
if [ -z "$STITCH" ]; then
  if [ "$URLMODE" = "1" ] && [ "$FULLPAGE" = "1" ] && [ -z "$SELECTOR" ]; then
    STITCH="1"
  else
    STITCH="0"
  fi
fi
# Link-following only makes sense for a URL source.
[ "$FOLLOW" = "1" ] && [ "$URLMODE" != "1" ] && \
  warn "--follow only applies to http(s) URL sources; ignoring." && FOLLOW="0"

# Login setup: fall back to env vars for credentials, default the login page to
# the source URL, and sanity-check.
if [ "$LOGIN" = "1" ]; then
  [ -z "$LOGIN_USER" ] && LOGIN_USER="${HTMLSHOT_USERNAME:-}"
  [ -z "$LOGIN_PASS" ] && LOGIN_PASS="${HTMLSHOT_PASSWORD:-}"
  [ -z "$LOGIN_URL" ] && [ "$URLMODE" = "1" ] && LOGIN_URL="$SOURCE"
  [ -z "$LOGIN_URL" ] && die "Login needs a form page — pass --login-url URL."
  [ -z "$LOGIN_PASS" ] && warn "No password provided (use --password or export HTMLSHOT_PASSWORD)."
  [ "$PASS_CLI" = "1" ] && warn "Tip: prefer \$HTMLSHOT_PASSWORD over --password (avoids shell history)."
fi

# Normalize format (jpg -> jpeg) and derive file extension
FMT_LC="$(printf '%s' "$FORMAT" | tr '[:upper:]' '[:lower:]')"
case "$FMT_LC" in
  jpg|jpeg) FORMAT="jpeg"; EXT="jpg" ;;
  png)      FORMAT="png";  EXT="png" ;;
  webp)     FORMAT="webp"; EXT="webp" ;;
  *) die "Unsupported format: $FORMAT (use png, jpeg or webp)" ;;
esac

case "$WAITUNTIL" in
  load|domcontentloaded|networkidle0|networkidle2) : ;;
  *) warn "Unknown --wait-until '$WAITUNTIL', using networkidle2"; WAITUNTIL="networkidle2" ;;
esac

# ---------------------------------------------------------------------------
# Dependencies: Node.js + Puppeteer (first run only)
# ---------------------------------------------------------------------------
ensure_node() {
  command -v node >/dev/null 2>&1 && return 0
  warn "Node.js not found."
  if command -v brew >/dev/null 2>&1; then
    info "Installing Node.js via Homebrew..."
    brew install node >/dev/null 2>&1 &
    spin "$!" "Installing Node.js (one time)…"
    wait "$!"
    command -v node >/dev/null 2>&1 || die "Node.js install failed. Install it manually: https://nodejs.org"
    ok "Node.js installed."
  else
    die "Node.js and Homebrew are both missing.
     Install Homebrew first:  /bin/bash -c \"\$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)\"
     Or install Node directly: https://nodejs.org"
  fi
}

ensure_puppeteer() {
  mkdir -p "$APP_HOME"
  if [ "$CLEAN" = "1" ]; then
    info "Cleaning previous install..."
    rm -rf "$APP_HOME/node_modules" "$APP_HOME/package.json" "$APP_HOME/package-lock.json"
  fi
  if [ -d "$APP_HOME/node_modules/puppeteer" ] && [ -d "$APP_HOME/node_modules/pngjs" ]; then
    return 0
  fi
  info "First-time setup — installing Puppeteer + Chromium (~150–300 MB)."
  ( cd "$APP_HOME" \
      && [ -f package.json ] || npm init -y >/dev/null 2>&1
    cd "$APP_HOME" && npm install puppeteer pngjs --silent >"$APP_HOME/install.log" 2>&1 ) &
  spin "$!" "Downloading Chromium — this can take a minute on first run…"
  wait "$!"
  if [ ! -d "$APP_HOME/node_modules/puppeteer" ]; then
    warn "Install log: $APP_HOME/install.log"
    die "Puppeteer install failed. Check the log above, then retry with --clean."
  fi
  ok "Dependencies ready."
}

write_runner() {
  cat > "$RUNNER" <<'NODE_EOF'
'use strict';
const fs = require('fs');
const path = require('path');
const { pathToFileURL } = require('url');
const puppeteer = require('puppeteer');
let PNG = null;
try { PNG = require('pngjs').PNG; } catch (e) { /* stitching unavailable */ }

const E = process.env;
const opt = {
  width:    parseInt(E.HS_WIDTH || '1280', 10),
  height:   parseInt(E.HS_HEIGHT || '800', 10),
  scale:    parseFloat(E.HS_SCALE || '1'),
  fullPage: E.HS_FULLPAGE === '1',
  format:   (E.HS_FORMAT || 'png').toLowerCase(),
  quality:  E.HS_QUALITY ? parseInt(E.HS_QUALITY, 10) : undefined,
  delay:    parseInt(E.HS_DELAY || '0', 10),
  waitUntil:E.HS_WAITUNTIL || 'networkidle2',
  selector: E.HS_SELECTOR || '',
  timeout:  parseInt(E.HS_TIMEOUT || '30000', 10),
  dark:     E.HS_DARK === '1',
  states:   E.HS_STATES === '1',
  stateSelector: E.HS_STATE_SELECTOR || 'a[href^="#"]:not([href="#"])',
  noBase:   E.HS_NOBASE === '1',
  autoTabs: E.HS_AUTOTABS === '1',
  tabMin:   parseInt(E.HS_TABMIN || '3', 10),
  crawl:    E.HS_CRAWL === '1',
  crawlDepth: parseInt(E.HS_CRAWLDEPTH || '3', 10),
  maxShots: parseInt(E.HS_MAXSHOTS || '120', 10),
  stitch:   E.HS_STITCH === '1',
};

const emit = (s) => process.stdout.write(s + '\n');
const oneLine = (s) => String(s || 'error').replace(/[\t\r\n]+/g, ' ').slice(0, 180);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

// Slugify a discovered trigger label into a filename-safe suffix.
const slugify = (s, i) => {
  let slug = String(s || '').toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '').slice(0, 40);
  return slug || ('state-' + (i + 1));
};

(async () => {
  const jobFile = process.argv[2];
  let lines;
  try {
    lines = fs.readFileSync(jobFile, 'utf8').split('\n').filter(Boolean);
  } catch (e) {
    emit('@@FATAL\tcannot read job file');
    process.exit(1);
  }
  emit('@@TOTAL\t' + lines.length);

  let browser;
  try {
    const launchOpts = {
      headless: true,
      args: ['--no-sandbox', '--disable-setuid-sandbox', '--hide-scrollbars',
             '--force-color-profile=srgb'],
    };
    if (E.HS_CHROME_PATH) {
      launchOpts.executablePath = E.HS_CHROME_PATH;
    }
    browser = await puppeteer.launch(launchOpts);
  } catch (e) {
    emit('@@FATAL\t' + oneLine(e.message || 'browser launch failed'));
    process.exit(1);
  }

  // Navigate resiliently. Live sites with constant background traffic (ads,
  // analytics, websockets) never reach networkidle, so a *timeout* usually
  // still leaves a fully painted page — treat it as non-fatal and screenshot
  // what rendered. Real failures (DNS, connection refused) still throw.
  async function gotoResilient(page, url) {
    try {
      await page.goto(url, { waitUntil: opt.waitUntil, timeout: opt.timeout });
    } catch (e) {
      if (!/timeout/i.test((e && e.message) || '')) throw e;
    }
  }

  // Prepare a page for a complete full-page capture: promote lazy images to
  // eager, scroll through so IntersectionObserver reveals fire, then wait for
  // images to finish decoding. Without this, real sites show blank bands where
  // below-the-fold content was never asked to load.
  async function autoScroll(page) {
    try {
      // 0) Make animations/transitions instant, and force common scroll-reveal
      //    patterns to their final visible state so a section can't be caught
      //    mid-fade (the usual cause of a blank band below the hero).
      await page.addStyleTag({ content:
        '*,*::before,*::after{animation-duration:0s!important;animation-delay:0s!important;'
        + 'transition-duration:0s!important;transition-delay:0s!important;scroll-behavior:auto!important}'
        + '[data-aos],.wow,.reveal,.reveal-up,.fade,.fade-in,.fade-up,.fade-in-up,'
        + '.animate,.animated,.aos-init,[class*="fadeIn"],[class*="reveal"]'
        + '{opacity:1!important;transform:none!important;visibility:visible!important}'
      }).catch(() => {});
      // 1) Un-lazy images, and add the "revealed" class that popular libraries
      //    (AOS, wow.js) toggle on scroll, in case CSS alone isn't enough.
      await page.evaluate(() => {
        document.querySelectorAll('[data-aos]').forEach((e) => e.classList.add('aos-animate'));
        document.querySelectorAll('.wow').forEach((e) => e.classList.add('animated'));
      }).catch(() => {});
      await page.evaluate(() => {
        document.querySelectorAll('img[loading="lazy"]').forEach((i) => { i.loading = 'eager'; });
        document.querySelectorAll('img,source,[data-src],[data-srcset],[data-bg],[data-background]')
          .forEach((el) => {
            const ds = el.getAttribute('data-src'); if (ds) el.setAttribute('src', ds);
            const ss = el.getAttribute('data-srcset'); if (ss) el.setAttribute('srcset', ss);
            const bg = el.getAttribute('data-bg') || el.getAttribute('data-background');
            if (bg) el.style.backgroundImage = 'url("' + bg + '")';
          });
      });
      // 2) Scroll through, pausing so reveal animations and lazy loads trigger.
      await page.evaluate(async () => {
        await new Promise((resolve) => {
          let total = 0;
          const step = Math.max(300, Math.floor(window.innerHeight * 0.9));
          const timer = setInterval(() => {
            window.scrollBy(0, step);
            total += step;
            if (total >= (document.documentElement.scrollHeight - window.innerHeight)) {
              clearInterval(timer); resolve();
            }
          }, 220);
          setTimeout(() => { clearInterval(timer); resolve(); }, 15000);
        });
        window.scrollTo(0, 0);
      });
      // 3) Wait for images to finish loading (bounded).
      await page.evaluate(async () => {
        const imgs = Array.from(document.images);
        await Promise.all(imgs.map((i) => (i.complete && i.naturalWidth)
          ? Promise.resolve()
          : new Promise((r) => {
              i.addEventListener('load', r, { once: true });
              i.addEventListener('error', r, { once: true });
              setTimeout(r, 4000);
            })));
      });
      // 4) Un-stick position:sticky elements so pinned sidebars / columns render
      //    once in normal document flow instead of repeating in every stitched
      //    strip. (Sticky occupies the same flow space as static, so layout is
      //    preserved — only the scroll-follow behaviour is dropped.)
      if (opt.stitch) {
        await page.evaluate(() => {
          document.querySelectorAll('body *').forEach((el) => {
            if (getComputedStyle(el).position === 'sticky') {
              el.style.setProperty('position', 'static', 'important');
            }
          });
        }).catch(() => {});
      }
      await sleep(500);
    } catch (e) { /* best effort */ }
  }

  // Capture a tall page as sharp retina tiles stitched with pngjs — this avoids
  // Chrome's ~32k-px screenshot limit and keeps text crisp at high DPR. Fixed /
  // sticky elements (nav, chat widgets) are shown only on the first tile so they
  // don't repeat down the image.
  async function stitchCapture(page, outPath) {
    const vh = opt.height;
    const cssW = opt.width;
    const cssH = await page.evaluate(() => Math.max(
      document.documentElement.scrollHeight,
      document.body ? document.body.scrollHeight : 0,
      document.documentElement.clientHeight));
    // Cap total device pixels so a very tall page can't exhaust memory: drop the
    // scale factor if height * dsf would exceed the ceiling.
    let dsf = opt.scale;
    const MAX_PX_H = 40000;
    if (cssH * dsf > MAX_PX_H) dsf = Math.max(1, Math.floor(MAX_PX_H / cssH));
    if (dsf !== opt.scale) {
      await page.setViewport({ width: cssW, height: vh, deviceScaleFactor: dsf });
      await sleep(150);
    }
    // Tag position:fixed elements (viewport-anchored overlays — chat widgets,
    // cookie bars, floating nav). They'd repeat in every scrolled strip, so we
    // show them on the FIRST strip only. (Sticky elements were already un-stuck
    // during hydration, so they render once in flow and need no handling here.)
    await page.evaluate(() => {
      document.querySelectorAll('body *').forEach((el) => {
        if (getComputedStyle(el).position === 'fixed') el.setAttribute('data-hs-fx', '1');
      });
    });
    const Wpx = Math.round(cssW * dsf);
    const Hpx = Math.round(cssH * dsf);
    const out = new PNG({ width: Wpx, height: Hpx });
    // Scroll a viewport at a time and screenshot each — real scrolling drives
    // scroll-triggered / pinned sections into their painted state (which a
    // single full-page composite misses). pngjs stitching then sidesteps
    // Chrome's ~32k-px single-screenshot height limit.
    let first = true;
    for (let y = 0; y < cssH; y += vh) {
      const scrollY = Math.min(y, Math.max(0, cssH - vh));
      await page.evaluate((sy, hide) => {
        window.scrollTo(0, sy);
        document.querySelectorAll('[data-hs-fx]').forEach((el) => {
          el.style.visibility = hide ? 'hidden' : '';
        });
      }, scrollY, !first);
      await sleep(Math.max(320, opt.delay));
      let buf;
      try { buf = await page.screenshot({ type: 'png' }); }
      catch (e) { first = false; continue; }
      const tile = PNG.sync.read(buf);
      const destY = Math.round(scrollY * dsf);
      const copyH = Math.min(tile.height, Hpx - destY);
      if (copyH > 0) {
        PNG.bitblt(tile, out, 0, 0, Math.min(tile.width, Wpx), copyH, 0, destY);
      }
      first = false;
    }
    await page.evaluate(() => document.querySelectorAll('[data-hs-fx]').forEach((el) => {
      el.style.visibility = ''; el.removeAttribute('data-hs-fx');
    }));
    fs.writeFileSync(outPath, PNG.sync.write(out));
  }

  // Take one screenshot of the current page state to `outPath`.
  async function shoot(page, outPath) {
    const type = opt.format === 'jpg' ? 'jpeg' : opt.format;
    // High-quality path: stitch retina tiles for full-page PNG captures.
    if (opt.stitch && opt.fullPage && !opt.selector && type === 'png' && PNG) {
      await stitchCapture(page, outPath);
      return;
    }
    const shot = { path: outPath, type };
    if ((type === 'jpeg' || type === 'webp') && opt.quality != null) {
      shot.quality = opt.quality;
    }
    if (opt.selector) {
      const el = await page.$(opt.selector);
      if (!el) throw new Error('selector not found: ' + opt.selector);
      await el.screenshot(shot);
    } else {
      shot.fullPage = opt.fullPage;
      await page.screenshot(shot);
    }
  }

  // In-page state-discovery helper. Injected at document start (so it survives
  // reloads) and used by the crawler to find tab groups + modal-opener buttons.
  const HS_INJECT = () => {
    const CLICKABLE = 'button, [role="tab"], a[href^="#"]';
    // Buttons that typically OPEN something (modal / detail / editor).
    const OPEN_RE = /(^\s*[++＋])|\b(new|add|create|edit|open|view|details?|manage|configure|preview|invite|upgrade|compose)\b/i;
    // Never click these — destructive, closing, or decorative.
    const SKIP_RE = /(delete|remove|log ?out|sign ?out|cancel|close|save|submit|✕|✖|×|◀|▶)/i;
    function list(tabMin) {
      const all = Array.from(document.querySelectorAll(CLICKABLE))
        .filter((el) => el.offsetParent !== null || el.getClientRects().length);
      const members = new Set();
      const byParent = new Map();
      all.forEach((el) => {
        const p = el.parentElement; if (!p) return;
        if (!byParent.has(p)) byParent.set(p, []);
        byParent.get(p).push(el);
      });
      byParent.forEach((kids) => {
        if (kids.length >= tabMin) kids.forEach((k) => members.add(k));
      });
      const out = [], seen = new Set();
      all.forEach((el) => {
        const text = (el.textContent || '').trim();
        let kind = null;
        if (members.has(el)) kind = 'tab';
        else if (OPEN_RE.test(text) && !SKIP_RE.test(text)) kind = 'open';
        if (!kind) return;
        const href = el.getAttribute('href');
        let key = (href && href.charAt(0) === '#') ? href.slice(1)
          : (el.getAttribute('data-shot') || el.id || text);
        key = key.replace(/\s+/g, ' ').trim().slice(0, 40);
        const sig = kind + '::' + key.toLowerCase();
        if (seen.has(sig)) return;
        seen.add(sig);
        out.push({ sig, label: key, kind, el });
      });
      return out;
    }
    window.__HS = {
      candidates(tabMin) {
        return list(tabMin).map((c) => ({ sig: c.sig, label: c.label, kind: c.kind }));
      },
      click(sig, tabMin) {
        const c = list(tabMin).find((x) => x.sig === sig);
        if (!c) return false;
        try { c.el.scrollIntoView({ block: 'center' }); } catch (e) {}
        c.el.click();
        return true;
      },
    };
  };

  // Create a page wired up the same way everywhere: dialog auto-dismiss, the
  // discovery helper (crawl only), viewport and dark-mode emulation.
  async function newPageReady() {
    const page = await browser.newPage();
    page.on('dialog', (d) => { d.dismiss().catch(() => {}); });
    if (opt.crawl) await page.evaluateOnNewDocument(HS_INJECT);
    await page.setViewport({ width: opt.width, height: opt.height, deviceScaleFactor: opt.scale });
    if (opt.dark) {
      await page.emulateMediaFeatures([{ name: 'prefers-color-scheme', value: 'dark' }]);
    }
    return page;
  }

  // Capture an already-loaded page: base shot + all in-page states (deep crawl,
  // or shallow tab/anchor states). `pageUrl` is what a crawl reload navigates to.
  // Returns the number of screenshots written.
  async function captureStates(page, pageUrl, outPath) {
    const base = path.basename(outPath);
    const ext = path.extname(outPath);
    const dir = path.dirname(outPath);
    const stem = path.basename(outPath, ext);
    let shots = 0;

    if (!opt.noBase) { await shoot(page, outPath); shots++; }

    if (opt.crawl) {
      const usedNames = new Set();
      const goPath = async (sigs) => {
        await gotoResilient(page, pageUrl);
        await sleep(Math.max(opt.delay, 250));
        for (const s of sigs) {
          const ok = await page.evaluate((sig, tm) => window.__HS.click(sig, tm), s, opt.tabMin);
          if (!ok) return false;
          await sleep(Math.max(opt.delay, 400));
        }
        return true;
      };
      const capture = async (labels) => {
        let name = labels.map((l, i) => slugify(l, i)).join('__');
        let uniq = name, k = 1;
        while (usedNames.has(uniq)) { k += 1; uniq = name + '-' + k; }
        usedNames.add(uniq);
        await shoot(page, path.join(dir, stem + '__' + uniq + ext));
        shots++;
      };
      const crawl = async (sigs, labels, known, depth) => {
        await capture(labels);
        if (depth >= opt.crawlDepth || shots >= opt.maxShots) return;
        const cands = await page.evaluate((tm) => window.__HS.candidates(tm), opt.tabMin);
        const known2 = new Set(known);
        cands.forEach((c) => known2.add(c.sig));
        for (const c of cands) {
          if (known.has(c.sig)) continue;
          if (shots >= opt.maxShots) break;
          if (await goPath(sigs.concat(c.sig))) {
            await crawl(sigs.concat(c.sig), labels.concat(c.label), known2, depth + 1);
          }
        }
      };
      await sleep(Math.max(opt.delay, 250));
      const roots = await page.evaluate((tm) => window.__HS.candidates(tm), opt.tabMin);
      const baseKnown = new Set(roots.map((c) => c.sig));
      for (const c of roots) {
        if (shots >= opt.maxShots) break;
        if (await goPath([c.sig])) {
          await crawl([c.sig], [c.label], baseKnown, 1);
        }
      }
      if (shots >= opt.maxShots) {
        emit('@@WARN\t' + base + '\treached --max-shots ' + opt.maxShots + ' (crawl truncated)');
      }
    } else if (opt.states || opt.autoTabs) {
      const tagTriggers = () => page.evaluate((mode, sel, minSib) => {
        const clickable = 'button, [role="tab"], a[href^="#"]';
        let els;
        if (mode === 'auto') {
          const chosen = [], used = new Set(), containers = new Set();
          document.querySelectorAll(clickable).forEach((el) => {
            if (el.parentElement) containers.add(el.parentElement);
          });
          containers.forEach((c) => {
            const kids = Array.from(c.children).filter(
              (ch) => ch.matches && ch.matches(clickable));
            if (kids.length >= minSib) {
              kids.forEach((k) => { if (!used.has(k)) { used.add(k); chosen.push(k); } });
            }
          });
          els = chosen;
        } else {
          els = Array.from(document.querySelectorAll(sel));
        }
        return els.map((el, i) => {
          el.setAttribute('data-hs-tab', String(i));
          const href = el.getAttribute('href');
          let s = (href && href.charAt(0) === '#') ? href.slice(1) : '';
          if (!s) s = el.getAttribute('data-shot') || el.id || (el.textContent || '').trim();
          return s;
        });
      }, opt.autoTabs ? 'auto' : 'sel', opt.stateSelector, opt.tabMin);

      const labels = await tagTriggers();
      const seen = {};
      const names = labels.map((s, i) => {
        let slug = slugify(s, i);
        if (seen[slug] != null) { seen[slug] += 1; slug = slug + '-' + seen[slug]; }
        else { seen[slug] = 0; }
        return slug;
      });
      for (let i = 0; i < names.length; i++) {
        try {
          await gotoResilient(page, pageUrl);
          if (opt.delay > 0) await sleep(opt.delay);
          await tagTriggers();
          const clicked = await page.evaluate((idx) => {
            const el = document.querySelector('[data-hs-tab="' + idx + '"]');
            if (!el) return false;
            try { el.scrollIntoView(); } catch (_) {}
            el.click();
            return true;
          }, i);
          if (!clicked) continue;
          await sleep(Math.max(opt.delay, 400));
          await shoot(page, path.join(dir, stem + '__' + names[i] + ext));
          shots++;
        } catch (e) {
          emit('@@WARN\t' + base + '\t' + oneLine(e.message));
        }
      }
    }
    return shots;
  }

  // Optional form login: fill username/password on the login page and submit,
  // once, so the session cookie is shared by every page captured afterward.
  async function doLogin() {
    const loginUrl = E.HS_LOGIN_URL;
    const user = E.HS_USER || '';
    const pass = E.HS_PASS || '';
    const passSel = E.HS_PASS_SEL || 'input[type="password"]';
    const submitSel = E.HS_SUBMIT_SEL || '';
    const wait = parseInt(E.HS_LOGIN_WAIT || '2500', 10);
    const userSelectors = E.HS_USER_SEL ? [E.HS_USER_SEL]
      : ['input[type="email"]', 'input[name*="user" i]', 'input[name*="email" i]',
         'input[id*="user" i]', 'input[id*="email" i]', 'input[type="text"]'];
    const page = await browser.newPage();
    page.on('dialog', (d) => { d.dismiss().catch(() => {}); });
    try {
      await gotoResilient(page, loginUrl);
      if (opt.delay > 0) await sleep(opt.delay);
      const pEl = await page.$(passSel);
      if (!pEl) { emit('@@WARN\tlogin\tpassword field not found: ' + passSel); await page.close(); return; }
      if (user) {
        let uEl = null;
        for (const s of userSelectors) { uEl = await page.$(s); if (uEl) break; }
        if (uEl) { await uEl.click({ clickCount: 3 }).catch(() => {}); await uEl.type(user, { delay: 15 }); }
        else emit('@@WARN\tlogin\tusername field not found');
      }
      await pEl.click({ clickCount: 3 }).catch(() => {});
      await pEl.type(pass, { delay: 15 });
      const nav = page.waitForNavigation({ waitUntil: opt.waitUntil, timeout: opt.timeout }).catch(() => {});
      let sEl = submitSel ? await page.$(submitSel) : null;
      if (!sEl) sEl = await page.$('button[type="submit"], input[type="submit"]');
      if (sEl) await sEl.click(); else await pEl.press('Enter');
      await nav;
      await sleep(wait);
      emit('@@NOTE\tlogged in — now at ' + page.url().slice(0, 90));
    } catch (e) {
      emit('@@WARN\tlogin\t' + oneLine(e.message));
    } finally {
      try { await page.close(); } catch (_) {}
    }
  }

  // Follow mode: screenshot a seed URL, then walk its links (same-domain by
  // default) breadth-first, capturing each page (base + states) up to caps.
  async function runFollow(seed) {
    const targetDir = E.HS_TARGETDIR || '.';
    const ext = E.HS_EXT || 'png';
    const sameDomain = E.HS_SAME_DOMAIN !== '0';
    const maxPages = parseInt(E.HS_MAX_PAGES || '50', 10);
    const maxDepth = parseInt(E.HS_FOLLOW_DEPTH || '2', 10);
    const overwrite = E.HS_OVERWRITE === '1';

    const slug = (u) => {
      try {
        const x = new URL(u);
        const s = (x.host + x.pathname).replace(/[^A-Za-z0-9]+/g, '-')
          .replace(/^-+|-+$/g, '').slice(0, 80);
        return s || 'page';
      } catch (e) { return 'page'; }
    };
    const norm = (u) => { try { const x = new URL(u); x.hash = ''; return x.href; } catch (e) { return u; } };

    let seedHost;
    try { seedHost = new URL(seed).host; } catch (e) { emit('@@FATAL\tbad seed URL: ' + seed); return; }

    const queue = [{ url: seed, depth: 0 }];
    const seen = new Set([norm(seed)]);
    const usedNames = new Set();
    let count = 0;

    const anyState = opt.crawl || opt.states || opt.autoTabs;

    while (queue.length && count < maxPages) {
      const { url, depth } = queue.shift();
      let page;
      try {
        page = await newPageReady();
        await gotoResilient(page, url);
        if (opt.delay > 0) await sleep(opt.delay);
        if (opt.fullPage) await autoScroll(page);

        // Gather onward links NOW — a deep crawl navigates the page away.
        let links = [];
        if (depth < maxDepth) {
          links = await page.$$eval('a[href]', (els) => els.map((a) => a.href)).catch(() => []);
        }

        let name = slug(url), uniq = name, k = 1;
        while (usedNames.has(uniq)) { k += 1; uniq = name + '-' + k; }
        usedNames.add(uniq);
        const outPath = path.join(targetDir, uniq + '.' + ext);

        if (!overwrite && !anyState && fs.existsSync(outPath)) {
          emit('@@OK\t' + uniq + ' (exists)\t0');
        } else {
          const shots = await captureStates(page, url, outPath);
          count += 1;
          emit('@@OK\t' + uniq + '\t' + shots);
        }

        for (const l of links) {
          if (!/^https?:\/\//i.test(l)) continue;
          let host; try { host = new URL(l).host; } catch (e) { continue; }
          if (sameDomain && host !== seedHost) continue;
          const n = norm(l);
          if (seen.has(n)) continue;
          seen.add(n);
          queue.push({ url: l, depth: depth + 1 });
        }
      } catch (e) {
        emit('@@FAIL\t' + url.slice(0, 60) + '\t' + oneLine(e.message));
      } finally {
        if (page) { try { await page.close(); } catch (_) {} }
      }
    }
    emit('@@DONE\t' + count);
  }

  // Log in first (if configured) so the session cookie is shared everywhere.
  if (E.HS_LOGIN === '1') { await doLogin(); }

  if (E.HS_FOLLOW === '1') {
    const seedLine = lines[0] || '';
    const t = seedLine.indexOf('\t');
    const seed = t >= 0 ? seedLine.slice(0, t) : seedLine;
    await runFollow(seed);
    try { await browser.close(); } catch (_) {}
    return;
  }

  let totalShots = 0;
  for (const line of lines) {
    const tab = line.indexOf('\t');
    const input = line.slice(0, tab);
    const output = line.slice(tab + 1);
    const base = path.basename(output);
    let page;
    try {
      page = await newPageReady();
      const url = /^https?:\/\//i.test(input) ? input : pathToFileURL(input).href;
      await gotoResilient(page, url);
      if (opt.delay > 0) await sleep(opt.delay);
      if (opt.fullPage) await autoScroll(page);
      const shots = await captureStates(page, url, output);
      totalShots += shots;
      emit('@@OK\t' + base + '\t' + shots);
    } catch (e) {
      emit('@@FAIL\t' + base + '\t' + oneLine(e.message));
    } finally {
      if (page) { try { await page.close(); } catch (_) {} }
    }
  }
  try { await browser.close(); } catch (_) {}
  emit('@@DONE\t' + totalShots);
})();
NODE_EOF
}

if [ "$DRYRUN" != "1" ]; then
  ensure_node
  ensure_puppeteer
  write_runner
fi

# ---------------------------------------------------------------------------
# Discover HTML files + build job list
# ---------------------------------------------------------------------------
TARGET_ABS="$TARGET"
mkdir -p "$TARGET_ABS" || die "Cannot create target folder: $TARGET"
TARGET_ABS="$(abspath "$TARGET_ABS")"

JOBFILE="$(mktemp -t htmlshot.XXXXXX)"
SKIPPED=0
QUEUED=0

if [ "$URLMODE" = "1" ]; then
  # Single seed URL. In follow mode the runner discovers & names further pages.
  name="$(url_slug "$SOURCE")"
  outpath="${TARGET_ABS}/${name}.${EXT}"
  if [ -e "$outpath" ] && [ "$OVERWRITE" != "1" ] && [ "$FOLLOW" != "1" ]; then
    SKIPPED=1
  else
    printf '%s\t%s\n' "$SOURCE" "$outpath" >> "$JOBFILE"
    QUEUED=1
  fi
else
  FILES=()
  if [ -f "$SOURCE" ]; then
    case "$(printf '%s' "$SOURCE" | tr '[:upper:]' '[:lower:]')" in
      *.html|*.htm) FILES+=("$(abspath "$SOURCE")") ;;
      *) die "Source file is not .html/.htm: $SOURCE" ;;
    esac
  elif [ -d "$SOURCE" ]; then
    SRC_ABS="$(abspath "$SOURCE")"
    if [ "$RECURSIVE" = "1" ]; then
      FIND_DEPTH=""
    else
      FIND_DEPTH="-maxdepth 1"
    fi
    while IFS= read -r f; do
      [ -n "$f" ] && FILES+=("$f")
    done < <(find "$SRC_ABS" $FIND_DEPTH -type f \( -iname '*.html' -o -iname '*.htm' \) 2>/dev/null | LC_ALL=C sort)
  else
    die "Source is neither a file nor a folder: $SOURCE"
  fi

  [ ${#FILES[@]} -eq 0 ] && die "No HTML files found in: $SOURCE"

  # Build job lines (input<TAB>output), accounting for skip/overwrite
  for f in "${FILES[@]}"; do
    base="$(basename "$f")"
    name="${base%.*}"
    outpath="${TARGET_ABS}/${name}.${EXT}"
    if [ -e "$outpath" ] && [ "$OVERWRITE" != "1" ]; then
      SKIPPED=$((SKIPPED+1))
      continue
    fi
    printf '%s\t%s\n' "$f" "$outpath" >> "$JOBFILE"
    QUEUED=$((QUEUED+1))
  done
fi

# ---------------------------------------------------------------------------
# Dry run
# ---------------------------------------------------------------------------
if [ "$DRYRUN" = "1" ]; then
  info "Dry run — ${#FILES[@]} HTML file(s) found, ${QUEUED} queued, ${SKIPPED} skipped."
  printf "\n"
  while IFS=$'\t' read -r in out; do
    printf "    ${C_GREY}%s${C_RESET}  ${C_DIM}→${C_RESET}  ${C_CYAN}%s${C_RESET}\n" \
      "$(basename "$in")" "$(basename "$out")"
  done < "$JOBFILE"
  printf "\n"
  ok "Nothing written (dry run)."
  exit 0
fi

if [ "$QUEUED" -eq 0 ]; then
  warn "All ${SKIPPED} target image(s) already exist. Use --overwrite to replace them."
  exit 0
fi

# ---------------------------------------------------------------------------
# Run capture
# ---------------------------------------------------------------------------
info "Source : ${SOURCE}"
info "Target : ${TARGET_ABS}"
info "Render : ${WIDTH}x${HEIGHT} @${SCALE}x  ${EXT}$( [ "$FULLPAGE" = "1" ] && printf '  full-page')$( [ "$DARK" = "1" ] && printf '  dark')"
printf "\n"

# Prefer local Chrome over Puppeteer's bundled Chromium (avoids Rosetta issues on Apple Silicon)
HS_CHROME_PATH=""
for _cp in \
  "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" \
  "/Applications/Chromium.app/Contents/MacOS/Chromium" \
  "/Applications/Google Chrome Canary.app/Contents/MacOS/Google Chrome Canary"; do
  if [ -x "$_cp" ]; then HS_CHROME_PATH="$_cp"; break; fi
done
[ -n "$HS_CHROME_PATH" ] && info "Browser: ${HS_CHROME_PATH}"

export HS_WIDTH="$WIDTH" HS_HEIGHT="$HEIGHT" HS_SCALE="$SCALE"
export HS_FULLPAGE="$FULLPAGE" HS_FORMAT="$FORMAT" HS_QUALITY="$QUALITY"
export HS_DELAY="$DELAY" HS_WAITUNTIL="$WAITUNTIL" HS_SELECTOR="$SELECTOR"
export HS_TIMEOUT="$TIMEOUT" HS_DARK="$DARK" HS_CHROME_PATH
export HS_STATES="$STATES" HS_STATE_SELECTOR="$STATE_SELECTOR" HS_NOBASE="$NOBASE"
export HS_AUTOTABS="$AUTOTABS" HS_TABMIN="$TABMIN"
export HS_CRAWL="$CRAWL" HS_CRAWLDEPTH="$CRAWLDEPTH" HS_MAXSHOTS="$MAXSHOTS" HS_STITCH="$STITCH"
export HS_FOLLOW="$FOLLOW" HS_SAME_DOMAIN="$SAMEDOMAIN" HS_MAX_PAGES="$MAXPAGES"
export HS_FOLLOW_DEPTH="$FOLLOWDEPTH" HS_TARGETDIR="$TARGET_ABS" HS_EXT="$EXT" HS_OVERWRITE="$OVERWRITE"
export HS_LOGIN="$LOGIN" HS_LOGIN_URL="$LOGIN_URL" HS_USER="$LOGIN_USER" HS_PASS="$LOGIN_PASS"
export HS_USER_SEL="$USER_SEL" HS_PASS_SEL="$PASS_SEL" HS_SUBMIT_SEL="$SUBMIT_SEL" HS_LOGIN_WAIT="$LOGIN_WAIT"

TOTAL=0; DONE=0; OKN=0; FAILN=0; SHOTN=0; WARNN=0; FATAL=""; FAILS=""; WARNS=""
while IFS=$'\t' read -r tag a b c; do
  case "$tag" in
    @@TOTAL) TOTAL="$a"; draw_bar 0 "$TOTAL" "starting…" ;;
    @@OK)    OKN=$((OKN+1)); DONE=$((DONE+1)); SHOTN=$((SHOTN + ${b:-1})); draw_bar "$DONE" "$TOTAL" "$a ${C_DIM}(${b:-1} shot(s))${C_RESET}" ;;
    @@FAIL)  FAILN=$((FAILN+1)); DONE=$((DONE+1)); FAILS="${FAILS}\n    ${C_RED}✘${C_RESET} ${a} ${C_DIM}— ${b}${C_RESET}"; draw_bar "$DONE" "$TOTAL" "$a" ;;
    @@WARN)  WARNN=$((WARNN+1)); WARNS="${WARNS}\n    ${C_YELLOW}!${C_RESET} ${a} ${C_DIM}— ${b}${C_RESET}" ;;
    @@NOTE)  printf "\r\033[K"; info "$a" ;;
    @@FATAL) FATAL="$a $b" ;;
    @@DONE)  : ;;
  esac
done < <(node "$RUNNER" "$JOBFILE")

printf "\r\033[K"

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
if [ -n "$FATAL" ]; then
  die "Chromium error: $FATAL"
fi

printf "\n"
printf "  ${C_GREEN}✔ %s page(s) → %s image(s)${C_RESET}" "$OKN" "$SHOTN"
[ "$FAILN" -gt 0 ] && printf "   ${C_RED}✘ %s failed${C_RESET}" "$FAILN"
[ "$WARNN" -gt 0 ] && printf "   ${C_YELLOW}! %s state(s) skipped${C_RESET}" "$WARNN"
[ "$SKIPPED" -gt 0 ] && printf "   ${C_YELLOW}↷ %s skipped${C_RESET}" "$SKIPPED"
printf "\n"

if [ -n "$FAILS" ]; then
  printf "${FAILS}\n"
fi

if [ -n "$WARNS" ]; then
  printf "${WARNS}\n"
fi

printf "  ${C_GREY}Saved to ${TARGET_ABS}${C_RESET}\n\n"

[ "$FAILN" -gt 0 ] && exit 1
exit 0

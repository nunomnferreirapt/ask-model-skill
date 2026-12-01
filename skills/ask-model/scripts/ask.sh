#!/usr/bin/env bash
# ask-model: one prompt to one or several model CLIs in headless, read-only mode.
#
#   ask-model init                                     create your state folder (~/.ask-model) from the templates; never overwrites
#   ask-model status                                   check tools, versions, logins and models; writes available.md
#   ask-model models [provider]                        list the models each provider offers
#   ask-model ask <provider> <prompt|@file> [options]  one prompt, prints the answer
#   ask-model compare <prompt|@file> <provider[:model]> [provider[:model] ...]
#   ask-model keep <transcript>                        move a transcript to transcripts/kept/, out of reach of the pruning
#
# Providers: codex (OpenAI Codex CLI) | vibe (Mistral Vibe) | agy (Google Antigravity CLI) | local (Ollama)
# Options for ask:  -m <model>  -e <effort: low|medium|high|xhigh|max>  -t <seconds, default 300>  -n <max turns, default 3>
#
# Guards, always on: Codex read-only sandbox and ephemeral session; Vibe "ask" agent (no unattended tool calls),
# turn and price caps; Antigravity plan mode; a time limit on every call. No auto-approve flag anywhere.
# The cloud CLIs read the folder they run in, so they run from an empty sandbox folder unless you start them
# in a folder you listed as trusted in ~/.ask-model/config. The sandbox sets where they start, not what they can
# open: they can still read other files by full path, so private questions belong with the local provider.
# Every call appends one line to usage.log and writes the full prompt and reply to transcripts/ (local only,
# deleted after 30 days unless kept). Set ASK_MODEL_HOME to keep the state somewhere other than ~/.ask-model.
set -euo pipefail
umask 077   # transcripts and the usage log hold your prompts: readable by your account only

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEMPLATES="$SCRIPT_DIR/../templates"
STATE="${ASK_MODEL_HOME:-$HOME/.ask-model}"
CONFIG="$STATE/config"
LOG="$STATE/usage.log"
OLLAMA_URL="${ASK_MODEL_OLLAMA_URL:-http://localhost:11434}"   # overridable for tests, but only on this Mac
[[ "$OLLAMA_URL" =~ ^http://(localhost|127\.0\.0\.1)(:[0-9]+)?/?$ ]] || { echo "ask-model: ASK_MODEL_OLLAMA_URL must point at this Mac (localhost), got $OLLAMA_URL" >&2; exit 2; }

die() { echo "ask-model: $*" >&2; exit 2; }
note() { echo "ask-model: $*" >&2; }
have() { command -v "$1" >/dev/null 2>&1; }

# ---------- state and config ----------

ensure_state() { # create the state folder from the templates on first use; never overwrite a file that exists
  mkdir -p "$STATE/transcripts"
  local f
  for f in config registry.md; do
    if [[ ! -e "$STATE/$f" ]]; then
      cp "$TEMPLATES/$f" "$STATE/$f"
      note "created $STATE/$f from the template"
    fi
  done
}

conf_all() { # every value of a key in the config, one per line, with ~ expanded and comments stripped
  [[ -f "$CONFIG" ]] || return 0
  sed -n "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*//p" "$CONFIG" \
    | sed -e 's/[[:space:]]#.*$//' -e 's/[[:space:]]*$//' \
    | while IFS= read -r v; do [[ "$v" == "~"* ]] && v="$HOME${v#\~}"; [[ -n "$v" ]] && printf '%s\n' "$v"; done
  return 0
}
conf_get() { local v; v="$(conf_all "$1" | tail -1)"; printf '%s' "${v:-$2}"; }

# the cloud CLIs read the folder they run in: the current folder if it is listed as trusted, else the sandbox
run_dir_for() {
  local d
  while IFS= read -r d; do
    d="${d%/}"
    if [[ "$PWD" == "$d" || "$PWD" == "$d"/* ]]; then printf '%s' "$PWD"; return 0; fi
  done < <(conf_all trusted)
  local sandbox; sandbox="$(conf_get sandbox "$STATE/sandbox")"
  mkdir -p "$sandbox"
  note "$1 runs from $sandbox, because $PWD is not listed as trusted in $CONFIG"
  printf '%s' "$sandbox"
}

read_prompt() {
  local input="$1"
  if [[ "$input" == @* ]]; then
    [[ -f "${input#@}" ]] || die "prompt file not found: ${input#@}"
    cat "${input#@}"
  else
    printf '%s' "$input"
  fi
}

# a wall-clock limit (macOS has no `timeout`); 0 or junk would disable the alarm, so refuse it
check_limit() { [[ "$1" =~ ^[1-9][0-9]*$ ]] || die "time limit must be a positive whole number of seconds, got '$1'"; }
with_limit() { local secs="$1"; shift; check_limit "$secs"; perl -e 'alarm shift; exec @ARGV' "$secs" "$@"; }

log_use() { # provider model effort seconds tokens prompt
  local head; head="$(printf '%s' "$6" | tr '\n' ' ' | cut -c1-60)"
  printf '%s|%s|%s|%s|%s|%s|%s\n' "$(date '+%Y-%m-%d %H:%M')" "$1" "$2" "$3" "$4" "$5" "$head" >> "$LOG"
}

ensure_ollama() {
  if curl -s --max-time 2 -o /dev/null "$OLLAMA_URL"; then return 0; fi
  have ollama || die "ollama is not installed (brew install ollama)"
  mkdir -p "$HOME/.ollama"
  note "starting the Ollama server in the background (log: ~/.ollama/serve.log; stop it with: pkill -f 'ollama serve')"
  nohup ollama serve > "$HOME/.ollama/serve.log" 2>&1 &
  local i; for i in $(seq 1 20); do curl -s --max-time 2 -o /dev/null "$OLLAMA_URL" && return 0; sleep 1; done
  die "the Ollama server did not come up; see ~/.ollama/serve.log"
}

# ---------- providers: each prints the answer on stdout and sets MODEL_USED / TOKENS_USED ----------

run_codex() { # prompt model effort limit turns
  have codex || die "codex is not installed (brew install --cask codex)"
  local prompt="$1" model="$2" effort="$3" limit="$4"
  local last full; last="$(mktemp)"; full="$(mktemp)"
  local args=(exec --sandbox read-only --ephemeral --skip-git-repo-check --color never -o "$last")
  [[ -n "$model" ]] && args+=(-m "$model")
  [[ -n "$effort" ]] && args+=(-c "model_reasoning_effort=\"$effort\"")
  local rundir; rundir="$(run_dir_for codex)"
  (cd "$rundir" && with_limit "$limit" codex "${args[@]}" "$prompt") > "$full" 2>&1 || { cat "$full" >&2; rm -f "$last" "$full"; return 1; }
  MODEL_USED="$(grep -m1 '^model:' "$full" | sed 's/^model: *//' || true)"
  TOKENS_USED="$( (grep -A1 '^tokens used' "$full" || true) | tail -1 | tr -d ', ')"
  cat "$last"; echo
  rm -f "$last" "$full"
}

run_vibe() { # prompt model effort limit turns
  have vibe || die "vibe is not installed (uv tool install mistral-vibe)"
  local prompt="$1" model="$2" limit="$4" turns="$5"
  local dir; dir="$(mktemp -d)"
  local price; price="$(conf_get vibe_max_price 0.50)"
  local args=(-p "$prompt" --agent ask --max-turns "$turns" --max-price "$price" --time-limit "$limit" --output-dir "$dir")
  [[ -n "$model" ]] && args+=(--model "$model")
  local rundir; rundir="$(run_dir_for vibe)"
  (cd "$rundir" && with_limit $((limit + 30)) vibe "${args[@]}") 2> "$dir/stderr" || { cat "$dir/stderr" >&2; rm -rf "$dir"; return 1; }
  MODEL_USED="$(python3 - "$dir" <<'EOF'
import glob, json, sys
fs = glob.glob(sys.argv[1] + '/**/export.json', recursive=True)
if not fs:
    print('default'); sys.exit()
c = json.load(open(fs[0])).get('config', {})
print(c.get('active_model') or c.get('routed_default_model') or ','.join(c.get('models', {}).keys()) or 'default')
EOF
)"
  TOKENS_USED="$(python3 - "$dir" <<'EOF'
import glob, json, sys
fs = glob.glob(sys.argv[1] + '/**/export.json', recursive=True)
print(json.load(open(fs[0])).get('usage', {}).get('total_tokens', '') if fs else '')
EOF
)"
  rm -rf "$dir"
}

run_agy() { # prompt model effort limit turns
  have agy || die "agy is not installed (brew install --cask antigravity-cli)"
  local prompt="$1" model="$2" effort="$3" limit="$4"
  local out; out="$(mktemp)"
  local args=(-p "$prompt" --mode plan --output-format json --print-timeout "${limit}s")
  [[ -n "$model" ]] && args+=(--model "$model")
  [[ -n "$effort" ]] && args+=(--effort "$effort")
  local rundir; rundir="$(run_dir_for agy)"
  (cd "$rundir" && with_limit $((limit + 30)) agy "${args[@]}") > "$out" 2>&1 || { cat "$out" >&2; rm -f "$out"; return 1; }
  python3 - "$out" <<'EOF'
import json, sys
raw = open(sys.argv[1]).read()
try:
    d = json.loads(raw[raw.find('{'):])
except Exception:
    print(raw); sys.exit()
print(d.get('response', '').rstrip())
EOF
  MODEL_USED="${model:-default}"
  TOKENS_USED="$(python3 -c "import json,sys;raw=open(sys.argv[1]).read();print(json.loads(raw[raw.find('{'):]).get('usage',{}).get('total_tokens',''))" "$out" 2>/dev/null || true)"
  rm -f "$out"
}

run_local() { # prompt model effort limit turns
  ensure_ollama
  local prompt="$1" model="${2:-$(conf_get local_model qwen2.5-coder:7b)}" limit="$4"
  local out; out="$(mktemp)"
  printf '%s' "$prompt" \
    | python3 -c 'import json,sys; print(json.dumps({"model": sys.argv[1], "prompt": sys.stdin.read(), "stream": False}))' "$model" \
    | with_limit "$limit" curl -s "$OLLAMA_URL/api/generate" -d @- > "$out" || { cat "$out" >&2; rm -f "$out"; return 1; }
  python3 - "$out" <<'EOF' || { rm -f "$out"; return 1; }
import json, sys
try:
    d = json.load(open(sys.argv[1]))
except Exception:
    sys.stderr.write(open(sys.argv[1]).read()); sys.exit(1)
if 'error' in d:
    sys.stderr.write(str(d['error']) + '\n'); sys.exit(1)
print(d.get('response', ''))
EOF
  MODEL_USED="$model"
  TOKENS_USED="$(python3 -c "import json,sys;d=json.load(open(sys.argv[1]));print(d.get('prompt_eval_count',0)+d.get('eval_count',0))" "$out")"
  rm -f "$out"
}

run_one() { # provider prompt model effort limit turns
  local provider="$1"; shift
  local prompt="$1" model="$2" effort="$3" limit="$4" turns="$5"
  MODEL_USED=""; TOKENS_USED=""
  case "$provider" in codex|vibe|agy|local) ;; *) die "unknown provider '$provider' (codex|vibe|agy|local)" ;; esac
  local t0 ans rc=0; t0="$(date +%s)"; ans="$(mktemp)"
  "run_$provider" "$prompt" "$model" "$effort" "$limit" "$turns" > "$ans" || rc=$?
  cat "$ans"
  SECONDS_USED=$(( $(date +%s) - t0 ))
  log_use "$provider" "${MODEL_USED:-default}" "${effort:--}" "$SECONDS_USED" "${TOKENS_USED:--}" "$prompt"
  save_transcript "$provider" "$prompt" "$ans" "$effort" "$rc"
  rm -f "$ans"
  return $rc
}

# full prompt and reply, one markdown file per call, kept on this Mac only
save_transcript() { # provider prompt answer-file effort rc
  local dir="$STATE/transcripts"; mkdir -p "$dir"
  TRANSCRIPT="$dir/$(date '+%Y-%m-%d-%H%M%S')-$1.md"
  {
    echo "# ask-model: $1, $(date '+%Y-%m-%d %H:%M')"
    echo
    echo "- model: ${MODEL_USED:-default}; effort: ${4:--}; ${SECONDS_USED}s; tokens: ${TOKENS_USED:-?}"
    echo "- run from: $PWD"
    [[ "$5" -ne 0 ]] && echo "- result: failed (exit $5); the tool's error went to stderr"
    echo; echo "## Prompt sent"; echo; echo '~~~~~~'; printf '%s\n' "$2"; echo '~~~~~~'
    echo; echo "## Reply"; echo; echo '~~~~~~'; cat "$3"; echo '~~~~~~'
  } > "$TRANSCRIPT"
  find "$dir" -maxdepth 1 -type f -name '*.md' -mtime +"$(conf_get transcript_days 30)" -delete
}

# ---------- subcommands ----------

cmd_init() {
  ensure_state
  echo "State folder: $STATE"
  echo "  config       which folders the cloud CLIs may read, the local model, the Vibe price cap"
  echo "  registry.md  your providers, routing and data rules; the skill reads it before every call"
  echo "Next: ask-model status"
}

cmd_keep() {
  local f="${1:?usage: ask-model keep <transcript file>}"
  [[ -f "$f" ]] || f="$STATE/transcripts/$f"
  [[ -f "$f" ]] || die "no such transcript: $1"
  mkdir -p "$STATE/transcripts/kept" && mv "$f" "$STATE/transcripts/kept/" && echo "kept: $STATE/transcripts/kept/$(basename "$f")"
}

cmd_ask() {
  local provider="${1:?usage: ask-model ask <provider> <prompt|@file> [-m model] [-e effort] [-t seconds] [-n turns]}"
  local input="${2:?missing prompt}"; shift 2
  local model="" effort="" limit=300 turns=3 opt OPTIND=1
  while getopts "m:e:t:n:" opt; do
    case "$opt" in m) model="$OPTARG";; e) effort="$OPTARG";; t) limit="$OPTARG";; n) turns="$OPTARG";; *) die "bad option";; esac
  done
  check_limit "$limit"
  [[ "$turns" =~ ^[1-9][0-9]*$ ]] || die "turns must be a positive whole number, got '$turns'"
  [[ -z "$effort" || "$effort" =~ ^(low|medium|high|xhigh|max)$ ]] || die "effort must be low, medium, high, xhigh or max"
  local prompt; prompt="$(read_prompt "$input")"
  run_one "$provider" "$prompt" "$model" "$effort" "$limit" "$turns"
  echo "— $provider, model ${MODEL_USED:-default}, ${SECONDS_USED}s, tokens ${TOKENS_USED:-?}" >&2
  echo "— transcript: $TRANSCRIPT" >&2
}

cmd_compare() {
  local input="${1:?usage: ask-model compare <prompt|@file> <provider[:model]> ...}"; shift
  [[ $# -ge 1 ]] || die "name at least one provider"
  local prompt; prompt="$(read_prompt "$input")"
  local spec provider model
  for spec in "$@"; do
    provider="${spec%%:*}"; model=""; [[ "$spec" == *:* ]] && model="${spec#*:}"
    echo; echo "## $spec"
    if run_one "$provider" "$prompt" "$model" "" 300 3; then
      echo; echo "_(${MODEL_USED:-default}, ${SECONDS_USED}s, tokens ${TOKENS_USED:-?}; transcript: ${TRANSCRIPT})_"
    else
      echo "_(failed, see the error above)_"
    fi
  done
}

cmd_models() {
  local p="${1:-all}"
  if [[ "$p" == all || "$p" == codex ]]; then
    echo "## codex (from ~/.codex/models_cache.json; which ones your login may use depends on your plan)"
    python3 - <<'EOF' 2>/dev/null || echo "    (no model cache yet; run one codex call first)"
import json, os
d = json.load(open(os.path.expanduser('~/.codex/models_cache.json')))
for m in (d.get('models') if isinstance(d, dict) else d) or []:
    levels = ','.join(x.get('effort', '') for x in m.get('supported_reasoning_levels', []))
    print(f"    {m.get('slug') or m.get('id')}  efforts: {levels}")
EOF
  fi
  if [[ "$p" == all || "$p" == vibe ]]; then
    echo "## vibe (aliases in ~/.vibe/config.toml)"
    grep -oE 'alias = "[^"]+"' "$HOME/.vibe/config.toml" 2>/dev/null | sed 's/alias = "\(.*\)"/    \1/' || echo "    (no config yet; run vibe once)"
  fi
  if [[ "$p" == all || "$p" == agy ]]; then
    echo "## agy"
    { have agy && agy models 2>/dev/null | sed 's/^/    /'; } || echo "    (agy not installed)"
  fi
  if [[ "$p" == all || "$p" == local ]]; then
    echo "## local (ollama)"
    if curl -s --max-time 2 -o /dev/null "$OLLAMA_URL"; then ollama list | sed 's/^/    /'
    else ls "$HOME/.ollama/models/manifests/registry.ollama.ai/library/" 2>/dev/null | sed 's/^/    /'; echo "    (server not running; names read from disk)"; fi
  fi
}

cmd_status() {
  ensure_state
  local f="$STATE/available.md"
  {
    echo "# Available model tools (written by ask-model status, $(date '+%Y-%m-%d %H:%M'))"
    echo
    echo "| provider | installed | version | login / state |"
    echo "|---|---|---|---|"
    printf '| codex | %s | %s | %s |\n' "$(have codex && echo yes || echo no)" "$(codex --version 2>/dev/null | awk '{print $NF}' | tail -1)" \
      "$( [[ -f $HOME/.codex/auth.json ]] && echo 'logged in' || echo 'not logged in: run codex once')"
    printf '| vibe | %s | %s | %s |\n' "$(have vibe && echo yes || echo no)" "$(vibe --version 2>/dev/null | awk '{print $NF}' | tail -1)" \
      "$( [[ -d $HOME/.vibe ]] && echo 'set up' || echo 'not set up: run vibe once')"
    printf '| agy | %s | %s | %s |\n' "$(have agy && echo yes || echo no)" "$(agy --version 2>/dev/null | tail -1)" \
      "$( [[ -d $HOME/.gemini ]] && echo 'set up' || echo 'not set up: run agy once')"
    printf '| local | %s | %s | %s |\n' "$(have ollama && echo yes || echo no)" "$(ollama --version 2>/dev/null | awk '{print $NF}' | tail -1)" \
      "$(curl -s --max-time 2 -o /dev/null "$OLLAMA_URL" && echo 'server running' || echo 'server stopped (started on demand)')"
    echo
    echo "Helpers: python3 $(have python3 && echo yes || echo MISSING), perl $(have perl && echo yes || echo MISSING), curl $(have curl && echo yes || echo MISSING)"
    echo "Trusted folders (the cloud CLIs read these when started inside them):"
    conf_all trusted | sed 's/^/    /' | grep . || echo "    none: every cloud call runs from $(conf_get sandbox "$STATE/sandbox")"
    echo
    cmd_models all
    echo
    echo "## Usage so far (usage.log)"
    if [[ -f "$LOG" ]]; then
      echo '```'; awk -F'|' '{n[$2]++; t[$2]+=($6+0)} END {for (p in n) printf "%-6s %4d calls  %8d tokens\n", p, n[p], t[p]}' "$LOG"; echo '```'
    else echo "none yet"; fi
  } | tee "$f"
  echo >&2; echo "written: $f" >&2
}

cmd="${1:-}"; shift || true
case "$cmd" in
  ask|compare|keep) ensure_state; "cmd_$cmd" "$@" ;;
  init|status|models) "cmd_$cmd" "$@" ;;
  ""|-h|--help|help) sed -n '2,/^set -euo/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//' ;;
  *) die "unknown command '$cmd' (init|status|models|ask|compare|keep)" ;;
esac

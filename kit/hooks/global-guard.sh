#!/bin/bash
# Global PreToolUse guard (all projects). Agentic OS Kit. Generic safety rules for every project.
# Prints nothing and exits 0 to allow. Prints a hookSpecificOutput JSON with deny/ask otherwise.
# DENY: the vault (~/.vault and the folder in ../guard-vault.txt, written by the installer), any tool;
#       .env* files (not .env.example); recursive rm on / ~ $HOME; force push to main/master;
#       env|printenv piped into curl|wget, cat piped into an upload (localhost is fine).
# ASK:  git reset --hard, git push to main; searching a folder that contains the vault; tools that spend credits or
#       money (MCP tools by name, curl/wget to paid AI APIs). Add your own to re_paid_tool / re_paid_host.
# If the input cannot be read or jq is missing it ASKS: allowing would be a silent hole, denying would lock the user out
#       of the very steps that repair it (for example "brew install jq").
# It reads command text, it does not run it: scripts, SDK calls, encoded or split names and symlinks get past it.
# Tests: bash tests/test-global-guard.sh
set -f

ask_plain() { printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"ask","permissionDecisionReason":"Global guard: %s"}}\n' "$1"; exit 0; }

# apps started from the Dock do not get Homebrew's folder in PATH
PATH="$PATH:/opt/homebrew/bin:/usr/local/bin:/home/linuxbrew/.linuxbrew/bin"
JQ=${AOS_JQ:-jq}
INPUT=$(cat)
command -v "$JQ" >/dev/null 2>&1 || ask_plain "jq is not installed, so nothing can be checked. Install it (macOS: brew install jq, Linux: sudo apt install jq). Until then every step asks."

# line 1 tool, 2 cwd, 3 glob, 4 number of paths, then the paths, then the command
FIELDS=$(printf '%s' "$INPUT" | "$JQ" -r '
  def line: tostring | gsub("[\n\r]"; " ");
  if (type != "object") or ((.tool_name | type) != "string") or (.tool_name == "") then error("shape") else . end
  | (.tool_input // {}) as $in
  | [ $in | paths(type == "string") as $p
      | select(($p | map(select(type == "string")) | last // "")
          | test("(path|paths|file|files|filename|dir|directory|folder|uri|url|source|src|destination|dest|root|cwd)$"; "i"))
      | $in | getpath($p) | line | select(. != "") ] as $paths
  | (.tool_name | line), (.cwd // "" | line),
    ((if .tool_name == "Glob" then $in.pattern else $in.glob end) // "" | line),
    ($paths | length), $paths[], ($in.command // $in.cmd // "" | tostring)' 2>/dev/null)
[ -n "$FIELDS" ] || ask_plain "this step could not be read, so it was not checked. Look at it before you allow it."

PATHS=()
{
  IFS= read -r TOOL; IFS= read -r CWD; IFS= read -r GLOBP; IFS= read -r np
  for ((k = 0; k < np; k++)); do IFS= read -r p; PATHS+=("$p"); done
  CMD=$(cat)
} <<<"$FIELDS"

emit() { "$JQ" -nc --arg d "$1" --arg r "$2" '{hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:$d,permissionDecisionReason:$r}}'; }
# One metadata line per deny (time, tool, reason; never the command text) for the weekly guard-log read (weekly review).
GUARD_LOG="${GUARD_LOG:-$HOME/.claude/logs/guard-denials.log}"
glog() { { mkdir -p "$(dirname "$GUARD_LOG")" && printf '%s\t%s\t%s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "${TOOL:-?}" "$1" >> "$GUARD_LOG"; } 2>/dev/null || true; }
deny() { glog "$1"; emit deny "Global guard: $1"; exit 0; }
ASK_REASON=""
want_ask() { [ -z "$ASK_REASON" ] && ASK_REASON="$1"; }
finish() { [ -n "$ASK_REASON" ] && emit ask "Global guard: $ASK_REASON"; exit 0; }

# --- vault and .env paths ---
VAULTS=("$HOME/.vault")
conf="${BASH_SOURCE[0]%/*}/../guard-vault.txt"
if [ -f "$conf" ]; then IFS= read -r v < "$conf"; [ -n "$v" ] && VAULTS+=("$v"); fi
vault_msg="access to the vault folder is blocked (secrets live there; the owner opens it himself)."
env_msg="reading or writing .env files is blocked (real secrets). Use .env.example."
re_envfile='^\.env(\..+)?$'

norm() { # <path> [base dir] -> NP: absolute path without . .. //
  local p=$1 c out="" IFS=/
  p=${p#file://}
  case "$p" in "~") p=$HOME ;; "~/"*) p=$HOME/${p#"~/"} ;; esac
  p=${p//'${HOME}'/$HOME}; p=${p//'$HOME'/$HOME}
  [[ $p == /* ]] || p="${2:-$CWD}/$p"
  for c in $p; do
    case "$c" in ''|.) ;; ..) out=${out%/*} ;; *) out="$out/$c" ;; esac
  done
  NP=${out:-/}
}
for k in "${!VAULTS[@]}"; do
  norm "${VAULTS[$k]}" /; v=$NP; VAULTS[$k]=$v
  r=$(cd -P "$v" 2>/dev/null && pwd); [ -n "$r" ] && [ "$r" != "$v" ] && VAULTS+=("$r")  # macOS: /var is /private/var
done
in_vault() { # <absolute path>; case does not matter on macOS disks
  local v hit=1
  shopt -s nocasematch
  for v in "${VAULTS[@]}"; do [[ $1 == "$v" || $1 == "$v"/* ]] && hit=0; done
  [[ $1 == */.vault || $1 == */.vault/* ]] && hit=0
  shopt -u nocasematch
  return $hit
}
check_path() {
  [ -z "$1" ] && return
  [[ $1 =~ ^[A-Za-z][A-Za-z0-9+.-]*:// && $1 != file://* ]] && return  # web address
  norm "$1"
  in_vault "$NP" && deny "$vault_msg"
  local base=${NP##*/}
  [[ $base =~ $re_envfile && $base != ".env.example" ]] && deny "$env_msg"
}
check_glob() { # <pattern> <folder>: a pattern that names the vault folder
  local v base
  [ -z "$1" ] && return
  norm "$1" "$2"; in_vault "$NP" && deny "$vault_msg"
  norm "$2"; base=$NP
  for v in "${VAULTS[@]}"; do
    [[ $v == "${base%/}"/* && "/$1/" == *"/${v##*/}/"* ]] && deny "$vault_msg"
  done
}

for p in "${PATHS[@]}"; do check_path "$p"; done

# --- paid tools ---
paid_msg="this may spend credits or money. Show what, how many, the cost and the remaining balance first, then confirm."
# matched against the tool's own name (after mcp__<server>__), lower case; balance, list_*, get_* pass
media='(image|images|video|videos|audio|music|speech|voice|sound|avatar|3d)'
re_paid_tool="^(generate|create|make|render)[_-]?$media|^(text|image|video|speech)[_-]to[_-](image|video|speech|audio|music|3d)|^(txt|text|img|image)2(img|image|vid|video|speech|audio|music|3d)|^$media[_-]?(generate|generation|gen|create|synthesis)\$|^(generate|generation|tts|inpaint|outpaint)\$|^(create|start|run|submit)[_-]?generation|^tts[_-]|^upscale"
re_paid_host='^(https?://)?([a-z0-9-]+\.)?(openrouter\.ai/api|(api\.openai|api\.anthropic|api\.replicate|api\.deepseek|api\.cohere|api\.heygen|api\.apify)\.com|api\.elevenlabs\.io|api\.stability\.ai|api\.mistral\.ai|api\.perplexity\.ai|api\.groq\.com|api\.together\.xyz|api\.x\.ai|api\.firecrawl\.dev|(api\.|api\.dev\.)runwayml\.com|fal\.run|(generativelanguage|texttospeech|([a-z0-9-]+-)?aiplatform)\.googleapis\.com)([:/?]|$)'
is_paid_host() { local hit=1; shopt -s nocasematch; [[ $1 =~ $re_paid_host ]] && hit=0; shopt -u nocasematch; return $hit; }

case "$TOOL" in
  mcp__*)
    rest=${TOOL#mcp__}
    for name in "${rest#*__}" "${rest##*__}"; do
      name=$(printf '%s' "$name" | tr '[:upper:]' '[:lower:]')
      [[ $name =~ $re_paid_tool ]] && want_ask "$paid_msg"
    done ;;  # an MCP tool with a "command" field is checked like Bash below
  Glob) check_glob "$GLOBP" "${PATHS[0]:-$CWD}"; exit 0 ;;
  Grep)
    check_glob "$GLOBP" "${PATHS[0]:-$CWD}"
    gb=${GLOBP##*/}
    [[ $gb == .env* && $gb != ".env.example" && $gb != ".envrc" ]] && deny "searching .env files is blocked (real secrets)."
    norm "${PATHS[0]:-$CWD}"
    for v in "${VAULTS[@]}"; do [[ $v == "${NP%/}"/* && -d $v ]] && want_ask "this search would also read the vault folder. Search a smaller folder instead."; done
    finish ;;
  Bash) ;;
  *) exit 0 ;;
esac
[ -z "$CMD" ] && finish

# --- shell commands: whole text ---
re_vault='(^|[^A-Za-z0-9_])\.vault([^A-Za-z0-9_.-]|$)'
[[ $CMD =~ $re_vault ]] && deny "$vault_msg"
# the chosen vault, written with ~, $HOME, quotes or backslashes
# (awk, not ${x//a/b}: that takes minutes on long commands in macOS bash 3.2)
FLAT=$(printf '%s\n' "$CMD" | LC_ALL=C awk 'BEGIN { h = ENVIRON["HOME"]; gsub(/[\\&]/, "\\\\&", h) }
  { gsub(/[\\"\047]/, ""); gsub(/[$][{]HOME[}]|[$]HOME/, h); gsub(/~\//, h "/"); gsub(/\/\/+/, "/"); print }')
shopt -s nocasematch
for v in "${VAULTS[@]}"; do [[ "$FLAT/" == *"$v"[/[:space:]\;\|\&\<\>\)\`]* ]] && { shopt -u nocasematch; deny "$vault_msg"; }; done
shopt -u nocasematch

# commit messages are text: drop -m strings and heredoc bodies before the .env rule
CMD_SCAN=$CMD
re_commit='^[[:space:]]*(cd[[:space:]]+[^;&|]+[[:space:]]*&&[[:space:]]*)?git([[:space:]]+-C[[:space:]]+[^[:space:]]+)?[[:space:]]+commit([[:space:]]|$)'
if [[ $CMD =~ $re_commit ]] && command -v perl >/dev/null 2>&1; then
  CMD_SCAN=$(printf '%s' "$CMD" | perl -0pe 's/<<-?\s*["\x27]?(\w+)["\x27]?[^\n]*\n.*?\n\1[ \t]*(\n|\z)/<<MSG\n/sg; s/(-m|--message)(=|\s+)"(\\.|[^"\\])*"/-m MSG/g; s/(-m|--message)(=|\s+)\x27[^\x27]*\x27/-m MSG/g')
fi
CMD_NOEX=$(printf '%s\n' "$CMD_SCAN" | LC_ALL=C sed 's/\.env\.example//g')
re_env='(^|[[:space:]/="<>(@])\.env(\.[A-Za-z0-9_.-]+)?([[:space:]";|&)<>'"'"']|$)'
[[ $CMD_NOEX =~ $re_env ]] && deny "touching .env files from a shell is blocked (real secrets). Use .env.example."

# --- shell commands: one simple command at a time ---
PIPE=$'\002'; TAIL=$'\003'; OPEN=$'\004'
# Splits at ; | & newline ( ) ` $( but not inside quotes. PIPE marks "reads from a pipe", TAIL the rest of a quoted
# text after $(...), OPEN a quote that never closed.
split_quoted() {
  LC_ALL=C awk 'BEGIN { RS = "\001" } { s = s $0 } END {
    n = length(s); top = 0; st[0] = "n"; prev = " "
    for (i = 1; i <= n; i++) {
      c = substr(s, i, 1); nx = substr(s, i + 1, 1); m = st[top]
      if (m == "s") { if (c == "\047") top--; printf "%s", (c == "\n" ? " " : c); prev = c; continue }
      if (c == "\\") { if (nx != "\n") printf "%s", nx; i++; prev = "x"; continue }
      if (c == "$" && nx == "(") { st[++top] = "p"; printf "\n"; i++; prev = " "; continue }
      if (c == "`") { if (m == "b") { top--; printf "\n%s", (st[top] == "d" ? "\003 " : "") } else { st[++top] = "b"; printf "\n" }; prev = " "; continue }
      if (m == "d") { if (c == "\"") top--; printf "%s", (c == "\n" ? " " : c); prev = c; continue }
      if (c == "#" && prev ~ /[ \t\n;|&(]/) { while (i < n && substr(s, i + 1, 1) != "\n") i++; continue }
      if (c == "\047") { st[++top] = "s"; printf "%s", c }
      else if (c == "\"") { st[++top] = "d"; printf "%s", c }
      else if (c == "(") { st[++top] = "p"; printf "\n" }
      else if (c == ")") { if (m == "p") top--; printf "\n%s", (st[top] == "d" ? "\003 " : "") }
      else if (c == "|") { if (nx == "|") { i++; printf "\n" } else { if (nx == "&") i++; printf "\n\002" } }
      else if (c == "&") { if (prev == ">" || prev == "<" || nx == ">") printf "%s", c; else { if (nx == "&") i++; printf "\n" } }
      else if (c == ";" || c == "\n") printf "\n"
      else printf "%s", c
      prev = c
    }
    if (top > 0) printf "\n\004"
  }'
}
split_plain() { # ignores quotes: for heredocs and unclosed quotes, where hiding a command would be worse than a false alarm
  SEGS=$(printf '%s\n' "$1" | LC_ALL=C awk '{ gsub(/&&|[|][|]|[;&()`]|[$][(]/, "\n"); gsub(/[|]/, "\n\002"); print }')
}

is_main_ref() { local r=${1#+}; r=${r##*:}; r=${r#refs/heads/}; [ "$r" = main ] || [ "$r" = master ]; }
danger_rm_target() {
  local t=$1
  case "$t" in
    "/"|"/*"|"~"|"~/"|"~/*"|'$HOME'|'$HOME/'|'$HOME/*'|'${HOME}'|'${HOME}/'|'${HOME}/*') return 0 ;;
  esac
  local s=${t%/}; s=${s%/\*}; s=${s%/}
  [ "$s" = "$HOME" ] && return 0
  return 1
}
PAID_VAR=0
note_assign() { is_paid_host "${1#*=}" && PAID_VAR=1; }

check_web() { # curl|wget words...; SRC = what is piped in
  local a u loc=0 far=0 up=0 data=0 head=0 paid=0
  for a in "$@"; do
    u=${a#--url=}
    is_paid_host "$u" && paid=1
    [[ $u == *'$'* && $PAID_VAR = 1 ]] && paid=1
    if [[ $u =~ ^(https?://)?(localhost|127\.0\.0\.1|\[::1\])([:/]|$) ]]; then loc=1; elif [[ $u == *://* ]]; then far=1; fi
    case "$a" in *@-|*@/dev/stdin|*=\<-|-T|-T-|--upload-file*|--post-file=-|--post-file=/dev/stdin|--body-file=-) up=1 ;; esac
    case "$a" in -d*|--data*|--json*|-F*|--form*|-T*|--upload-file*|-X*|--request*|--post-*) data=1 ;; -I|--head|--spider) head=1 ;; esac
    [[ $a =~ ^-[a-zA-Z]*I$ ]] && head=1
  done
  if [ -n "$SRC" ] && ! { [ $loc = 1 ] && [ $far = 0 ]; }; then
    { [ "$SRC" = env ] || [ $up = 1 ]; } && deny "piping cat, printenv or env into curl or wget could leak secrets."
  fi
  [ $paid = 1 ] && ! { [ $head = 1 ] && [ $data = 0 ]; } && want_ask "$paid_msg"
}

check_git() {
  local gdir="" sub a k b force=0 tomain=0 pos=()
  while [ $# -gt 0 ]; do
    case "$1" in
      -C) gdir=${2:-}; shift; [ $# -gt 0 ] && shift ;;
      -c|--git-dir|--work-tree|--namespace) shift; [ $# -gt 0 ] && shift ;;
      -*) shift ;;
      *) break ;;
    esac
  done
  [ $# -eq 0 ] && return
  sub=$1; shift
  case "$sub" in
    push)
      for a in "$@"; do
        case "$a" in
          --force|--force-with-lease|--force-with-lease=*|--force-if-includes|--mirror) force=1 ;;
          --*) ;;
          -*) [[ $a =~ ^-[a-zA-Z]*f[a-zA-Z]*$ ]] && force=1 ;;
          *) pos+=("$a"); [[ $a == +* ]] && force=1 ;;
        esac
      done
      if [ ${#pos[@]} -ge 2 ]; then
        for ((k = 1; k < ${#pos[@]}; k++)); do is_main_ref "${pos[$k]}" && tomain=1; done
      else
        b=$(git -C "${gdir:-$CDIR}" branch --show-current 2>/dev/null)
        { [ "$b" = main ] || [ "$b" = master ]; } && tomain=1
      fi
      [ $force = 1 ] && [ $tomain = 1 ] && deny "force push to main or master is blocked."
      [ $force = 0 ] && [ ${#pos[@]} -ge 2 ] && [ $tomain = 1 ] && want_ask "Pushing to main may deploy production. Confirm." ;;
    reset)
      for a in "$@"; do [ "$a" = "--hard" ] && want_ask "git reset --hard discards uncommitted work. Confirm."; done ;;
  esac
}

check_rm() {
  local a rec=0 endopts=0 targets=()
  for a in "$@"; do
    if [ $endopts = 0 ] && [ "$a" = "--" ]; then endopts=1; continue; fi
    if [ $endopts = 0 ] && [[ $a == -* ]]; then
      [[ $a == --recursive || $a =~ ^-[a-zA-Z]*[rR][a-zA-Z]*$ ]] && rec=1
      continue
    fi
    targets+=("$a")
  done
  [ $rec = 1 ] || return
  for a in "${targets[@]}"; do
    danger_rm_target "$a" && deny "recursive rm on / or ~ or HOME is blocked. Delete a specific subfolder instead."
  done
}

check_relative() { # words that reach the vault from the current folder (cd ~ && cat Vault/x)
  local v w rel flat=" $* "
  for v in "${VAULTS[@]}"; do
    if [[ $v == "${CDIR%/}"/* ]]; then
      rel=${v#"${CDIR%/}/"}
      [[ $flat == *[[:space:]/=\<\>]"$rel"[/[:space:]]* ]] && deny "$vault_msg"
    fi
  done
  for w in "$@"; do [[ $w == *..* ]] && { norm "$w" "$CDIR"; in_vault "$NP" && deny "$vault_msg"; }; done
}

scan() { # <command text> <depth>
  local SEGS seg w cmd sep RAW W depth=${2:-0} SRC=""
  SEGS=$(printf '%s' "$1" | split_quoted)
  [[ $1 == *'<<'* || $SEGS == *"$OPEN"* ]] && split_plain "$1"
  while IFS= read -r seg; do
    if [[ $seg == "$PIPE"* ]]; then seg=${seg#"$PIPE"}; else SRC=""; fi
    [[ $seg == "$TAIL"* || -z ${seg//[[:space:]]/} ]] && continue
    read -ra RAW <<<"$seg"
    W=(); for w in "${RAW[@]}"; do w=${w//\"/}; w=${w//\'/}; W+=("$w"); done
    cmd=""
    while [ ${#W[@]} -gt 0 ]; do  # skip what only wraps the real command
      w=${W[0]}
      case "$w" in
        sudo|command|nohup|time|exec|env|builtin|nice|xargs|stdbuf|timeout|gtimeout)
          cmd=$w; W=("${W[@]:1}")
          while [ ${#W[@]} -gt 0 ] && [[ ${W[0]} == -* || ${W[0]} =~ ^[0-9.]+[smhd]?$ ]]; do
            sep=1; [[ $w == sudo && ${W[0]} =~ ^-[ug]$ ]] && sep=2
            W=("${W[@]:$sep}")
          done ;;
        '{'|'!'|if|then|elif|else|while|until|do) W=("${W[@]:1}") ;;
        [A-Za-z_]*=*) note_assign "$w"; W=("${W[@]:1}") ;;
        *) cmd=${w##*/}; break ;;
      esac
    done
    if [ ${#W[@]} -eq 0 ]; then [ "$cmd" = env ] && SRC=env; continue; fi
    case "$cmd" in
      echo|printf) ;;
      git) check_git "${W[@]:1}"; [[ " ${W[*]} " == *" commit "* ]] || check_relative "${W[@]:1}" ;;
      cd|pushd) check_relative "${W[@]:1}"; norm "${W[1]:-$HOME}" "$CDIR"; CDIR=$NP ;;
      *) check_relative "${W[@]:1}" ;;
    esac
    case "$cmd" in
      cat) [ -z "$SRC" ] && SRC=cat ;;
      printenv) SRC=env ;;
      export|declare|local|readonly|typeset) for w in "${W[@]:1}"; do note_assign "$w"; done ;;
      rm) check_rm "${W[@]:1}" ;;
      curl|wget) check_web "${W[@]:1}" ;;
      eval) [ "$depth" -lt 3 ] && scan "${W[*]:1}" $((depth + 1)) ;;
      bash|sh|zsh|dash)
        W=("${W[@]:1}")
        while [ ${#W[@]} -gt 0 ] && [[ ${W[0]} == -* ]]; do
          w=${W[0]}; W=("${W[@]:1}")
          [[ $w =~ ^-[a-zA-Z]*c$ ]] && { [ "$depth" -lt 3 ] && scan "${W[*]}" $((depth + 1)); break; }
        done ;;
    esac
  done <<<"$SEGS"
}
CDIR=$CWD
scan "$CMD_SCAN" 0
finish

#!/bin/bash
# Global PreToolUse guard (all projects). Agentic OS Kit. Generic safety rules for every project.
# Prints nothing and exits 0 to allow. Prints a hookSpecificOutput JSON with deny/ask otherwise.
# DENY: ~/.vault (any tool); .env* files (not .env.example); recursive rm on / ~ $HOME; force push to main/master;
#       cat|env|printenv piped into curl|wget.
# ASK:  git reset --hard, git push to main; tools that spend credits or money (image, video, audio generation:
#       MCP tools by name, curl/wget to paid AI APIs). Add your own paid tools to re_paid_tool / re_paid_host.
# Needs jq; without jq it exits 0 (project hooks and permissions.deny still apply).
# Tests: bash tests/test-global-guard.sh

INPUT=$(cat)
[ -z "$INPUT" ] && exit 0
command -v jq >/dev/null 2>&1 || exit 0

emit() { jq -nc --arg d "$1" --arg r "$2" '{hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:$d,permissionDecisionReason:$r}}'; }
# One metadata line per deny (time, tool, reason; never the command text) for the weekly guard-log read (weekly review).
GUARD_LOG="${GUARD_LOG:-$HOME/.claude/logs/guard-denials.log}"
glog() { { mkdir -p "$(dirname "$GUARD_LOG")" && printf '%s\t%s\t%s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "${TOOL:-?}" "$1" >> "$GUARD_LOG"; } 2>/dev/null || true; }
deny() { glog "$1"; emit deny "Global guard: $1"; exit 0; }

{
  IFS= read -r TOOL; IFS= read -r CWD; IFS= read -r FPATH; IFS= read -r GLOBP
  CMD=$(cat)
} < <(printf '%s' "$INPUT" | jq -r '(.tool_name // ""), (.cwd // ""), (.tool_input.file_path // .tool_input.path // ""), (.tool_input.glob // ""), (.tool_input.command // "")' 2>/dev/null)

re_envfile='^\.env(\..+)?$'
check_path() {
  local p=$1
  [ -z "$p" ] && return
  p=${p/#\~/$HOME}
  if [[ $p == "$HOME/.vault" || $p == "$HOME/.vault/"* || $p == */.vault || $p == */.vault/* || $p == .vault || $p == .vault/* ]]; then
    deny "access to ~/.vault is blocked (secrets live there; the owner opens it himself or lifts the rule for one job)."
  fi
  local base=${p##*/}
  if [[ $base =~ $re_envfile && $base != ".env.example" ]]; then
    deny "reading or writing .env files is blocked (real secrets). Use .env.example."
  fi
}

# paid MCP tools: the tool's own name (after mcp__<server>__) starts with a generating verb. balance, list_*, get_* pass.
re_paid_tool='^(generate|create|make|render)[_-]?(image|video|audio|music|speech|voice|sound|avatar|3d)|^(text|image|video|speech)[_-]to[_-](image|video|speech|audio|music|3d)|^upscale'
re_paid_host='^(https?://)?(api\.openai\.com|api\.anthropic\.com|api\.elevenlabs\.io|api\.replicate\.com|api\.stability\.ai|(queue\.)?fal\.run)([:/?]|$)'
paid_msg="this may spend credits or money. Show what, how many, the cost and the remaining balance first, then confirm."

case "$TOOL" in
  mcp__*)
    name=$(printf '%s' "${TOOL##*__}" | tr '[:upper:]' '[:lower:]')
    [[ $name =~ $re_paid_tool ]] && emit ask "Global guard: $paid_msg"
    exit 0 ;;
  Read|Edit|Write|NotebookEdit|Glob) check_path "$FPATH"; exit 0 ;;
  Grep)
    check_path "$FPATH"
    gb=${GLOBP##*/}
    [[ $gb == .env* && $gb != ".env.example" && $gb != ".envrc" ]] && deny "searching .env files is blocked (real secrets)."
    exit 0 ;;
  Bash) ;;
  *) exit 0 ;;
esac
[ -z "$CMD" ] && exit 0

re_vault='(^|[^A-Za-z0-9_])\.vault([/[:space:]"'"'"')]|$)'
[[ $CMD =~ $re_vault ]] && deny "access to ~/.vault is blocked (secrets live there)."

# commit messages are text: drop -m strings and heredoc bodies before the .env rule
CMD_SCAN=$CMD
re_commit='^[[:space:]]*(cd[[:space:]]+[^;&|]+[[:space:]]*&&[[:space:]]*)?git([[:space:]]+-C[[:space:]]+[^[:space:]]+)?[[:space:]]+commit([[:space:]]|$)'
if [[ $CMD =~ $re_commit ]] && command -v perl >/dev/null 2>&1; then
  CMD_SCAN=$(printf '%s' "$CMD" | perl -0pe 's/<<-?\s*["\x27]?(\w+)["\x27]?[^\n]*\n.*?\n\1[ \t]*(\n|\z)/<<MSG\n/sg; s/(-m|--message)(=|\s+)"(\\.|[^"\\])*"/-m MSG/g; s/(-m|--message)(=|\s+)\x27[^\x27]*\x27/-m MSG/g')
fi
CMD_NOEX=${CMD_SCAN//.env.example/}
re_env='(^|[[:space:]/="<>(@])\.env(\.[A-Za-z0-9_.-]+)?([[:space:]";|&)<>'"'"']|$)'
[[ $CMD_NOEX =~ $re_env ]] && deny "touching .env files from a shell is blocked (real secrets). Use .env.example."

re_exfil='(^|[;&|(])[[:space:]]*(cat|printenv|env)([[:space:]][^;&|]*)?(\|[^;&|]*)*\|[[:space:]]*(sudo[[:space:]]+)?(curl|wget)([[:space:]]|$)'
[[ $CMD =~ $re_exfil ]] && deny "piping cat, printenv or env into curl or wget could leak secrets."

ASK_REASON=""
want_ask() { [ -z "$ASK_REASON" ] && ASK_REASON="$1"; }

is_main_ref() { local r=${1#+}; r=${r##*:}; r=${r#refs/heads/}; [ "$r" = main ] || [ "$r" = master ]; }
danger_rm_target() {
  local t=$1; t=${t//\"/}; t=${t//\'/}
  case "$t" in
    "/"|"/*"|"~"|"~/"|"~/*"|'$HOME'|'$HOME/'|'$HOME/*'|'${HOME}'|'${HOME}/'|'${HOME}/*') return 0 ;;
  esac
  local s=${t%/}; s=${s%/\*}; s=${s%/}
  [ "$s" = "$HOME" ] && return 0
  return 1
}

SEGS=${CMD_SCAN//&&/$'\n'}; SEGS=${SEGS//||/$'\n'}; SEGS=${SEGS//;/$'\n'}; SEGS=${SEGS//&/$'\n'}; SEGS=${SEGS//|/$'\n'}
while IFS= read -r seg; do
  [ -z "${seg//[[:space:]]/}" ] && continue
  read -ra RAW <<<"$seg"
  W=(); for w in "${RAW[@]}"; do w=${w//\"/}; w=${w//\'/}; W+=("$w"); done
  n=${#W[@]}; i=0
  while [ $i -lt $n ]; do
    case "${W[$i]}" in
      sudo|command|nohup|time|exec|env|builtin|'('|'{'|'$('|'!') i=$((i+1)) ;;
      [A-Za-z_]*=*) i=$((i+1)) ;;
      *) break ;;
    esac
  done
  [ $i -ge $n ] && continue
  case "${W[$i]##*/}" in
    rm)
      rec=0; targets=(); endopts=0
      for ((j=i+1;j<n;j++)); do
        a=${W[$j]}
        if [ $endopts = 0 ] && [ "$a" = "--" ]; then endopts=1; continue; fi
        if [ $endopts = 0 ] && [[ $a == -* ]]; then
          [[ $a == --recursive || $a =~ ^-[a-zA-Z]*[rR][a-zA-Z]*$ ]] && rec=1
          continue
        fi
        targets+=("$a")
      done
      if [ $rec = 1 ]; then
        for t in "${targets[@]}"; do
          danger_rm_target "$t" && deny "recursive rm on / or ~ or HOME is blocked. Delete a specific subfolder instead."
        done
      fi ;;
    curl|wget)
      for ((j=i+1;j<n;j++)); do [[ ${W[$j]} =~ $re_paid_host ]] && want_ask "$paid_msg"; done ;;
    git)
      j=$((i+1)); gdir=""
      while [ $j -lt $n ]; do
        case "${W[$j]}" in
          -C) gdir=${W[$((j+1))]:-}; j=$((j+2)) ;;
          -c|--git-dir|--work-tree|--namespace) j=$((j+2)) ;;
          -*) j=$((j+1)) ;;
          *) break ;;
        esac
      done
      [ $j -ge $n ] && continue
      sub=${W[$j]}; args=("${W[@]:$((j+1))}")
      case "$sub" in
        push)
          force=0; pos=()
          for a in "${args[@]}"; do
            case "$a" in
              --force|--force-with-lease|--force-with-lease=*|--force-if-includes|--mirror) force=1 ;;
              --*) ;;
              -*) [[ $a =~ ^-[a-zA-Z]*f[a-zA-Z]*$ ]] && force=1 ;;
              *) pos+=("$a"); [[ $a == +* ]] && force=1 ;;
            esac
          done
          tomain=0
          if [ ${#pos[@]} -ge 2 ]; then
            for ((k=1;k<${#pos[@]};k++)); do is_main_ref "${pos[$k]}" && tomain=1; done
          else
            dirx=${gdir:-$CWD}
            if [ -n "$dirx" ]; then
              b=$(git -C "$dirx" branch --show-current 2>/dev/null)
              { [ "$b" = main ] || [ "$b" = master ]; } && tomain=1
            fi
          fi
          [ $force = 1 ] && [ $tomain = 1 ] && deny "force push to main or master is blocked."
          [ $force = 0 ] && [ ${#pos[@]} -ge 2 ] && [ $tomain = 1 ] && want_ask "Pushing to main may deploy production. Confirm." ;;
        reset)
          for a in "${args[@]}"; do [ "$a" = "--hard" ] && want_ask "git reset --hard discards uncommitted work. Confirm."; done ;;
      esac ;;
  esac
done <<<"$SEGS"

[ -n "$ASK_REASON" ] && emit ask "Global guard: $ASK_REASON"
exit 0

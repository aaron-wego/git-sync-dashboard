#!/bin/bash

# Ensure Homebrew and system tools are on PATH (LaunchAgents run with minimal env)
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"

# Prevent git from hanging waiting for credentials in non-interactive context
export GIT_TERMINAL_PROMPT=0
export GIT_SSH_COMMAND="ssh -o BatchMode=yes -o ConnectTimeout=10"

# Wrapper: runs a git command with a 30s timeout, fails silently if it hangs
git_safe() { timeout 30 git "$@"; }

# Workspaces are listed in workspaces.txt next to this script — one absolute
# path per line, `#` comments allowed, ~ and $HOME expanded.
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
WORKSPACES_FILE="$SCRIPT_DIR/workspaces.txt"

declare -a WORKSPACES
if [ -f "$WORKSPACES_FILE" ]; then
  while IFS= read -r line || [ -n "$line" ]; do
    # strip comments and surrounding whitespace
    line="${line%%#*}"
    line="${line#"${line%%[![:space:]]*}"}"
    line="${line%"${line##*[![:space:]]}"}"
    [ -z "$line" ] && continue
    # expand ~ and $HOME
    line="${line/#\~/$HOME}"
    eval "expanded=\"$line\""
    WORKSPACES+=("$expanded")
  done < "$WORKSPACES_FILE"
fi

declare -a RESULTS

if [ ${#WORKSPACES[@]} -eq 0 ]; then
  RESULTS+=("ERROR       | no workspaces configured (edit $WORKSPACES_FILE)")
fi

for WORKSPACE in "${WORKSPACES[@]}"; do
  if [ ! -d "$WORKSPACE" ]; then
    RESULTS+=("UNREACHABLE | $WORKSPACE (path missing or not readable — likely TCC/Full Disk Access)")
    continue
  fi
  if [ ! -r "$WORKSPACE" ]; then
    RESULTS+=("UNREACHABLE | $WORKSPACE (not readable — likely TCC/Full Disk Access)")
    continue
  fi

  for dir in "$WORKSPACE"/*/; do
    [ -d "$dir/.git" ] || continue

    repo=$(basename "$dir")
    cd "$dir" || continue

    current=$(git_safe rev-parse --abbrev-ref HEAD 2>/dev/null)
    [ -z "$current" ] && continue

    # detect default branch
    default="main"
    git_safe show-ref --verify --quiet refs/heads/master && default="master"

    # Detect dirty working tree. We no longer skip outright — instead we attempt
    # the sync and let git refuse if the operation would clobber uncommitted work.
    dirty=false
    if ! git_safe diff --quiet 2>/dev/null || ! git_safe diff --cached --quiet 2>/dev/null; then
      dirty=true
    fi

    if [[ "$current" == "master" || "$current" == "main" ]]; then
      result=$(git_safe pull 2>&1)
      pull_status=$?
      if [ $pull_status -ne 0 ]; then
        if $dirty && echo "$result" | grep -qiE "would be overwritten|local changes"; then
          RESULTS+=("SKIPPED     | $repo (dirty on $current, pull would overwrite)")
        else
          RESULTS+=("SKIPPED     | $repo (pull failed on $current)")
        fi
      elif echo "$result" | grep -q "Already up to date"; then
        RESULTS+=("UNCHANGED   | $repo ($current)")
      else
        RESULTS+=("UPDATED     | $repo ($current pulled)")
      fi

    elif [[ "$current" == "staging" ]]; then
      # Switching branches off staging requires a clean tree — checkout is destructive.
      if $dirty; then
        RESULTS+=("SKIPPED     | $repo (dirty on staging)")
      else
        git_safe checkout "$default" -q 2>/dev/null && git_safe pull -q 2>/dev/null
        RESULTS+=("TO-DEFAULT  | $repo (was staging → now on $default)")
      fi

    else
      tracked="$current"
      # Fetch the default branch without checking it out so uncommitted work
      # on the feature branch is left alone.
      git_safe fetch origin "$default" -q 2>/dev/null

      merge_out=$(git_safe merge "origin/$default" 2>&1)
      merge_status=$?

      if [ $merge_status -ne 0 ]; then
        git_safe merge --abort 2>/dev/null
        if echo "$merge_out" | grep -q "CONFLICT"; then
          RESULTS+=("CONFLICT    | $repo (aborted merge on $tracked)")
        elif echo "$merge_out" | grep -qiE "would be overwritten|local changes"; then
          RESULTS+=("SKIPPED     | $repo (dirty on $tracked, merge would overwrite)")
        else
          RESULTS+=("SKIPPED     | $repo (merge blocked on $tracked)")
        fi
      elif echo "$merge_out" | grep -q "Already up to date"; then
        RESULTS+=("UNCHANGED   | $repo ($tracked already up to date with $default)")
      else
        # Successful merge — push if upstream is set
        if git_safe rev-parse --abbrev-ref --symbolic-full-name '@{u}' >/dev/null 2>&1; then
          push_out=$(git_safe push 2>&1)
          if [ $? -eq 0 ]; then
            if $dirty; then
              RESULTS+=("MERGED+PUSH | $repo ($default → $tracked, pushed; uncommitted changes preserved)")
            else
              RESULTS+=("MERGED+PUSH | $repo ($default → $tracked, pushed)")
            fi
          else
            RESULTS+=("MERGED      | $repo ($default → $tracked, push failed)")
          fi
        else
          RESULTS+=("MERGED      | $repo ($default → $tracked, no upstream)")
        fi
      fi
    fi
  done
done

REPORT=""
REPORT+="=== Git Sync Report ===\n"
REPORT+="Run at: $(date '+%Y-%m-%d %H:%M:%S')\n\n"

for r in "${RESULTS[@]}"; do
  REPORT+="  $r\n"
done

REPORT+="\nTotal repos processed: ${#RESULTS[@]}"

printf "%b" "$REPORT"

# Write clean latest snapshot for /git-sync-status
LATEST_LOG="$SCRIPT_DIR/git-sync-latest.log"
HISTORY_LOG="$SCRIPT_DIR/git-sync.log"
printf "%b" "$REPORT" > "$LATEST_LOG"

# Append the report to the rolling history log, separated by a blank line.
{
  printf "%b" "$REPORT"
  printf "\n\n"
} >> "$HISTORY_LOG"

# Prune history to keep only report blocks from the last 7 days.
# BSD date (macOS) supports `-v-7d`; GNU date uses `-d '7 days ago'`.
CUTOFF=$(date -v-7d '+%Y-%m-%d' 2>/dev/null || date -d '7 days ago' '+%Y-%m-%d' 2>/dev/null)
if [ -n "$CUTOFF" ] && [ -s "$HISTORY_LOG" ]; then
  awk -v cutoff="$CUTOFF" '
    function flush() { if (have_date && date >= cutoff) printf "%s", block }
    /^=== Git Sync Report ===/ {
      flush()
      block = $0 ORS; have_date = 0; date = ""; next
    }
    /^Run at:/ {
      if (match($0, /[0-9]{4}-[0-9]{2}-[0-9]{2}/)) {
        date = substr($0, RSTART, RLENGTH); have_date = 1
      }
      block = block $0 ORS; next
    }
    { block = block $0 ORS }
    END { flush() }
  ' "$HISTORY_LOG" > "$HISTORY_LOG.tmp" && mv "$HISTORY_LOG.tmp" "$HISTORY_LOG"
fi

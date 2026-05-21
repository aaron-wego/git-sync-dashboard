#!/usr/bin/env bash
# Install the LaunchAgent that runs git-sync daily, then start the dashboard.
#
# Prerequisite: the git-sync skill must already be installed at
#   ~/.claude/skills/git-sync/git-sync.sh
# Get it from: <REPLACE-WITH-SKILL-REPO-URL>

set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")" && pwd)"
SKILL_DIR="$HOME/.claude/skills/git-sync"
SKILL_SCRIPT="$SKILL_DIR/git-sync.sh"
LAUNCHD_DIR="$HOME/Library/LaunchAgents"
PLIST_LABEL="com.user.git-sync"
PLIST_PATH="$LAUNCHD_DIR/$PLIST_LABEL.plist"

if [ ! -x "$SKILL_SCRIPT" ]; then
  echo "ERROR: git-sync skill not found at $SKILL_SCRIPT" >&2
  echo "       Install the skill first, then re-run this script." >&2
  echo "       Skill source: <REPLACE-WITH-SKILL-REPO-URL>" >&2
  exit 1
fi

echo "==> Installing LaunchAgent at $PLIST_PATH (runs daily at 8:00 AM)"
mkdir -p "$LAUNCHD_DIR"
sed "s|__HOME__|$HOME|g" "$REPO_DIR/launchd/$PLIST_LABEL.plist.template" > "$PLIST_PATH"

if launchctl list | grep -q "$PLIST_LABEL"; then
  echo "    Reloading existing LaunchAgent"
  launchctl unload "$PLIST_PATH" 2>/dev/null || true
fi
launchctl load "$PLIST_PATH"

echo "==> Starting dashboard via docker compose"
if ! command -v docker >/dev/null; then
  echo "    docker not found — skipping. Install Docker Desktop and run:"
  echo "      docker compose -f $REPO_DIR/docker-compose.yml up -d --build"
else
  docker compose -f "$REPO_DIR/docker-compose.yml" up -d --build
fi

echo
echo "Done."
echo "  - Edit workspaces:    $SKILL_DIR/workspaces.txt"
echo "  - Run sync manually:  bash $SKILL_SCRIPT"
echo "  - Dashboard:          http://localhost:3333"
echo "  - Uninstall:          $REPO_DIR/uninstall.sh"

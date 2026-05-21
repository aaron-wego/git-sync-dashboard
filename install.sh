#!/usr/bin/env bash
# Install the git-sync skill, its daily LaunchAgent, and start the dashboard.
# Idempotent — safe to re-run; existing files are overwritten only with confirmation.

set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")" && pwd)"
SKILL_DIR="$HOME/.claude/skills/git-sync"
LAUNCHD_DIR="$HOME/Library/LaunchAgents"
PLIST_LABEL="com.user.git-sync"
PLIST_PATH="$LAUNCHD_DIR/$PLIST_LABEL.plist"

echo "==> Installing git-sync skill to $SKILL_DIR"
mkdir -p "$SKILL_DIR"
cp "$REPO_DIR/skill/git-sync.sh" "$SKILL_DIR/git-sync.sh"
cp "$REPO_DIR/skill/SKILL.md"    "$SKILL_DIR/SKILL.md"
chmod +x "$SKILL_DIR/git-sync.sh"

if [ ! -f "$SKILL_DIR/workspaces.txt" ]; then
  cp "$REPO_DIR/skill/workspaces.txt.example" "$SKILL_DIR/workspaces.txt"
  echo "    Created $SKILL_DIR/workspaces.txt — edit it to list your workspace folders."
else
  echo "    Kept existing $SKILL_DIR/workspaces.txt (delete it to regenerate from template)."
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
echo "  - Run sync manually:  bash $SKILL_DIR/git-sync.sh"
echo "  - Dashboard:          http://localhost:3333"
echo "  - Uninstall:          $REPO_DIR/uninstall.sh"

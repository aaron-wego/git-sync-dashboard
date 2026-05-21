#!/usr/bin/env bash
# Remove the LaunchAgent and stop the dashboard container.
# Leaves the skill files and logs in place; remove ~/.claude/skills/git-sync manually if desired.

set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")" && pwd)"
PLIST_PATH="$HOME/Library/LaunchAgents/com.user.git-sync.plist"

if [ -f "$PLIST_PATH" ]; then
  echo "==> Unloading and removing $PLIST_PATH"
  launchctl unload "$PLIST_PATH" 2>/dev/null || true
  rm -f "$PLIST_PATH"
else
  echo "==> No LaunchAgent installed at $PLIST_PATH"
fi

if command -v docker >/dev/null && [ -f "$REPO_DIR/docker-compose.yml" ]; then
  echo "==> Stopping dashboard"
  docker compose -f "$REPO_DIR/docker-compose.yml" down || true
fi

echo
echo "Done. Skill files and logs at ~/.claude/skills/git-sync/ were left in place."

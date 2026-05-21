---
name: git-sync
description: Syncs all git repos across go-workspace, js-workspace, and IdeaProjects. Pulls master/main and merges into feature branches; attempts the merge even when there are uncommitted changes and only skips if git itself reports the operation would overwrite local work. Use when the user says "sync repos", "git sync", "update all repos", "sync my branches".
model: haiku
---

# Git Sync

Run the sync script and present the results as a clean grouped summary.

## How It Works

- **Daily at 8 AM** — macOS LaunchAgent (`~/Library/LaunchAgents/com.user.git-sync.plist`) runs the script automatically
- **Manual run** — invoke `/git-sync` anytime in Claude Code
- **View results** — open **http://localhost:3333** (requires Docker container to be running)
- **Log files** — `~/.claude/skills/git-sync/git-sync-latest.log` (latest run), `git-sync.log` (history)

## Dashboard Setup

The web dashboard lives at `~/js-workspace/git-sync-dashboard/`.

```bash
# Start
docker compose -f ~/js-workspace/git-sync-dashboard/docker-compose.yml up -d

# Stop
docker compose -f ~/js-workspace/git-sync-dashboard/docker-compose.yml down

# Rebuild after changes
docker compose -f ~/js-workspace/git-sync-dashboard/docker-compose.yml up -d --build
```

## Repos Scanned

Workspace paths are read from `workspaces.txt` next to the script (one absolute path per line; `#` comments allowed; `~` and `$HOME` expanded). Edit that file to match your local layout — no script change needed.

Default contents:

```
~/go-workspace
~/js-workspace
~/IdeaProjects
```

## Steps

1. Run `~/.claude/skills/git-sync/git-sync.sh` via Bash.
2. Parse the output and present results grouped by status:
   - **CONFLICT** and **SKIPPED** repos at the top as warnings (if any)
   - Then: UPDATED, MERGED+PUSH, MERGED, TO-DEFAULT, UNCHANGED
3. Show total repos processed at the end.

## Status Reference

| Status | Meaning |
|---|---|
| UPDATED | master/main was pulled and had new commits |
| MERGED+PUSH | master/main merged into feature branch and pushed to upstream |
| MERGED | master/main was merged into a feature branch (no upstream, or push failed) |
| UNCHANGED | already up to date |
| SKIPPED | git refused the operation (e.g. uncommitted changes would be overwritten, or dirty staging branch) |
| CONFLICT | merge attempted but aborted due to conflicts |
| TO-DEFAULT | was on staging branch, switched to master/main |
| UNREACHABLE | workspace path is missing or not readable by the current process — usually a macOS TCC / Full Disk Access issue when invoked from a LaunchAgent |

# git-sync-dashboard

A small web dashboard that visualizes the results of a daily `git-sync` job: which of your local repos are up to date, which were merged, which had conflicts, which were skipped due to uncommitted changes.

The repo ships three things in one bundle:

1. **`skill/`** — the `git-sync.sh` script that walks your workspaces, pulls `master`/`main`, and merges it into feature branches.
2. **`launchd/`** — a macOS LaunchAgent template that runs the script daily at 8:00 AM.
3. **The dashboard itself** — an Express app served via Docker on `http://localhost:3333`, reading the script's log files.

## What it shows

- **Current snapshot** — counts (Conflicts / Skipped / Updated / Merged) and per-repo status from the most recent run.
- **History · last 7 days** — collapsible cards for every earlier run in the rolling 7-day log.

Status legend:

| Status | Meaning |
|---|---|
| `UPDATED` | `master`/`main` was pulled and had new commits |
| `MERGED+PUSH` | `master`/`main` merged into a feature branch and pushed to upstream |
| `MERGED` | merged into a feature branch (no upstream, or push failed) |
| `UNCHANGED` | already up to date |
| `SKIPPED` | git refused (e.g. uncommitted changes would be overwritten, dirty staging branch) |
| `CONFLICT` | merge attempted but aborted due to conflicts |
| `TO-DEFAULT` | was on a `staging` branch, switched to `master`/`main` |
| `UNREACHABLE` | workspace path missing or unreadable (often a macOS Full Disk Access issue) |

## Quick start (macOS)

```bash
git clone https://github.com/<your-account>/git-sync-dashboard.git
cd git-sync-dashboard
./install.sh
```

`install.sh` will:

1. Copy `skill/git-sync.sh` and `skill/SKILL.md` to `~/.claude/skills/git-sync/`.
2. Seed `~/.claude/skills/git-sync/workspaces.txt` from the example (existing files are left alone).
3. Render the LaunchAgent plist with your `$HOME` and `launchctl load` it.
4. Run `docker compose up -d --build` for the dashboard.

Then open **<http://localhost:3333>**.

## Configure which folders are scanned

Edit `~/.claude/skills/git-sync/workspaces.txt` — one absolute path per line, `#` comments allowed, `~` and `$HOME` are expanded.

```text
~/go-workspace
~/js-workspace
~/IdeaProjects
```

> **macOS gotcha:** if you keep workspaces under `~/Desktop`, `~/Documents`, or `~/Downloads`, the LaunchAgent will silently fail to read them because of macOS TCC (Privacy & Security). Either grant `/bin/bash` Full Disk Access, or move the workspaces to your home directory. The script logs `UNREACHABLE` for any path it can't see.

## Run a sync manually

```bash
bash ~/.claude/skills/git-sync/git-sync.sh
```

This appends a fresh entry to `~/.claude/skills/git-sync/git-sync.log` and refreshes `git-sync-latest.log`. The dashboard re-reads these on every page load.

## How the history retention works

The script keeps a rolling 7 days of report blocks in `git-sync.log`. Each run appends its block; older blocks are pruned in place based on the `Run at:` date. The history endpoint (`/api/history`) parses the file into structured runs for the UI.

## Uninstall

```bash
./uninstall.sh
```

Unloads and removes the LaunchAgent, and stops the dashboard container. Skill files and logs at `~/.claude/skills/git-sync/` are left in place — delete that directory manually if you want a clean wipe.

## Layout

```
.
├── docker-compose.yml          # mounts ~/.claude/skills/git-sync as /app/data:ro
├── Dockerfile                  # node:20-alpine + express
├── server.js                   # parses log files, serves /api/status + /api/history
├── public/index.html           # single-page dashboard UI
├── skill/
│   ├── git-sync.sh             # the sync script
│   ├── SKILL.md                # Claude Code skill metadata
│   └── workspaces.txt.example  # template for workspace paths
├── launchd/
│   └── com.user.git-sync.plist.template  # __HOME__ substituted at install time
├── install.sh
└── uninstall.sh
```

## Requirements

- macOS (LaunchAgent is macOS-specific; the dashboard itself runs anywhere Docker does)
- Docker Desktop or equivalent (for the dashboard)
- `bash`, `git`, and BSD `date` (already on macOS)
- Optional: `timeout` via `brew install coreutils` is not required — the script uses `timeout` from coreutils if available, otherwise BSD's `timeout` (macOS Sequoia+ ships it). On older macOS, `brew install coreutils` and link `gtimeout` as `timeout`.

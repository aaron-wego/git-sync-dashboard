const express = require('express');
const fs = require('fs');
const path = require('path');

const app = express();
const PORT = 3333;
const LOG_PATH = '/app/data/git-sync-latest.log';
const HISTORY_PATH = '/app/data/git-sync.log';

app.use(express.static(path.join(__dirname, 'public')));

const REPO_LINE_RE =
  /^\s+(UNCHANGED|UPDATED|MERGED\+PUSH|MERGED|SKIPPED|CONFLICT|TO-DEFAULT|UNREACHABLE|ERROR)\s+\|\s+(.+)$/;

function parseLog(content) {
  const lines = content.split('\n');
  const result = { runAt: null, total: 0, repos: [] };

  for (const line of lines) {
    const runAtMatch = line.match(/^Run at: (.+)$/);
    if (runAtMatch) { result.runAt = runAtMatch[1].trim(); continue; }

    const totalMatch = line.match(/^Total repos processed: (\d+)/);
    if (totalMatch) { result.total = parseInt(totalMatch[1]); continue; }

    const repoMatch = line.match(REPO_LINE_RE);
    if (repoMatch) {
      result.repos.push({ status: repoMatch[1].trim(), details: repoMatch[2].trim() });
    }
  }

  return result;
}

function parseHistory(content) {
  // Split on the literal marker — pre-existing log entries from launchd's
  // stdout-append don't have a newline before the marker, so a line-anchored
  // regex misses them.
  const chunks = content.split('=== Git Sync Report ===')
    .map(c => c.trim())
    .filter(Boolean);
  const runs = chunks.map(parseLog).filter(r => r.runAt);
  runs.sort((a, b) => (b.runAt || '').localeCompare(a.runAt || ''));
  return runs;
}

app.get('/api/status', (req, res) => {
  if (!fs.existsSync(LOG_PATH)) {
    return res.json({ error: 'No sync has run yet. The scheduler runs daily at 8 AM.' });
  }
  const content = fs.readFileSync(LOG_PATH, 'utf8');
  res.json(parseLog(content));
});

app.get('/api/history', (req, res) => {
  if (!fs.existsSync(HISTORY_PATH)) {
    return res.json({ runs: [] });
  }
  const content = fs.readFileSync(HISTORY_PATH, 'utf8');
  res.json({ runs: parseHistory(content) });
});

app.listen(PORT, '0.0.0.0', () => {
  console.log(`Git Sync Dashboard → http://localhost:${PORT}`);
});

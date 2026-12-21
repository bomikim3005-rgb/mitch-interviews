#!/bin/zsh
# Job on a Mac, run four times a day by launchd (~/Library/LaunchAgents/com.mitch-interviews.transcripts.plist): fetch any
# missing transcripts for the word cloud, refresh all_interviews.csv (every solo
# interview on YouTube), and push them. GitHub Actions can't do either (YouTube's bot
# check), but a home connection usually can.
#
# Commits only transcripts/ and all_interviews.csv, so other work in progress is never
# committed.
set -euo pipefail
cd "${0:A:h}/.."
echo "=== $(date '+%Y-%m-%d %H:%M:%S') ==="

git pull --rebase --autostash --quiet origin main     # the scheduled job's data commits
.venv/bin/python all_interviews.py || echo "All interviews: failed; trying again next run."
# While this file exists, skip captions: repeated refusals (HTTP 429) may prolong YouTube's block.
PAUSE_FILE=~/.config/mitch-interviews/pause-transcripts
if [[ -e $PAUSE_FILE ]]; then
  echo "Transcripts: paused ($PAUSE_FILE exists); skipping."
else
  .venv/bin/python update.py --transcripts-only
fi

DATA=(transcripts all_interviews.csv)
git add $DATA
if git diff --cached --quiet -- $DATA; then
  echo "Nothing new to commit."
else
  git commit --quiet -m "Add transcripts and interviews (from Mac)" -- $DATA
fi

# Push whatever is waiting, including commits from an earlier run whose push failed.
# Pushes go over SSH with a repo deploy key (~/.ssh/mitch_interviews_deploy, set in this
# repo's core.sshCommand), which works while the Mac is locked, unlike the keychain login.
if [[ -n "$(git log --oneline origin/main..HEAD)" ]]; then
  git pull --rebase --autostash --quiet origin main   # in case the scheduled job pushed meanwhile
  git push --quiet origin main
  echo "Pushed: $(git log --oneline -1 --format=%s)."
fi

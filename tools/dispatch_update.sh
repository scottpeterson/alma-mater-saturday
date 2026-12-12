#!/bin/bash
# Start the site's update runs on GitHub Actions from the Mac. launchd runs this every 10 minutes
# (com.scottpeterson.alma-mater-saturday-update). GitHub's own cron skips runs on busy days. On Saturday
# 2026-12-12 none of the Saturday runs started, and Wheaton's quarterfinal result never reached the page.
# A dispatched run starts within seconds.
#
# A run is due in two cases. Inside the workflow's game-day window, Saturday 15:00 UTC through Sunday 06:59 UTC,
# it is due when the newest run started more than 20 minutes ago. At any other time it is due after
# 23 hours 50 minutes (the daily cron). The workflow takes one run at a time, so the script skips when a run is
# already queued or running.
set -u
GH=/opt/homebrew/bin/gh
REPO=scottpeterson/alma-mater-saturday
hour=$((10#$(date -u +%H)))
dow=$(date -u +%u)
window=0
if { [ "$dow" = 6 ] && [ "$hour" -ge 15 ]; } || { [ "$dow" = 7 ] && [ "$hour" -le 6 ]; }; then window=1; fi
[ $window = 1 ] && gap=1200 || gap=85800

runs=$("$GH" run list -R "$REPO" --workflow update.yml --limit 5 --json status,createdAt) || exit 1
due=$(/usr/bin/python3 - "$runs" "$gap" <<'PY'
import datetime, json, sys
runs, gap = json.loads(sys.argv[1]), int(sys.argv[2])
if any(r["status"] in ("queued", "in_progress", "pending") for r in runs):
    print("busy")
elif not runs:
    print("due")
else:
    newest = max(datetime.datetime.fromisoformat(r["createdAt"].replace("Z", "+00:00")) for r in runs)
    age = (datetime.datetime.now(datetime.timezone.utc) - newest).total_seconds()
    print("due" if age > gap else f"fresh {int(age // 60)}m")
PY
)
case $due in
  busy) echo "$(date -u '+%F %T') skipped: a run is already queued or running"; exit 0 ;;
  due) ;;
  *) exit 0 ;;
esac

"$GH" workflow run update.yml -R "$REPO" && echo "$(date -u '+%F %T') dispatched an update run (window=$window)"
exit 0

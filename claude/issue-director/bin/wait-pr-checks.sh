#!/usr/bin/env bash
# wait-pr-checks.sh OWNER/REPO#N [OWNER/REPO#N ...]
#
# Wait for each PR's CI to finish, then print EVERY check row and a verdict
# line, and exit 0 only if every PR passed. One command, no pipe after
# `gh pr checks`: the pr-checks-pipe-guard hook stays quiet, and no failing
# row can be cut off (vt350#156).
#
# For each PR (all PRs are watched at the same time, printed in the order given):
#   1. wait until its checks have registered (a fresh push shows none for a
#      while, and `gh pr checks --watch` gives up at once when there are none)
#   2. block on `gh pr checks --watch` (no output, no polling turns)
#   3. checks still pending, or gone because of a new push? Pause, then go back.
#      `--watch` can return early, so "pending" is not an answer. If the head
#      commit changed, say so and judge the new head only.
#   4. print `gh pr checks` in full, then `== OWNER/REPO#N rc=<code> <WORD>`
#      (PASS for 0, FAIL for 1, TIMEOUT for 8, ERROR otherwise)
#
# Exit: 0 all passed, 1 any failed / never registered, 2 bad usage,
#       8 none failed, but one was unfinished at the time limit (TIMEOUT).
# Env: WAIT_PR_CHECKS_LIMIT     seconds to wait for a PR overall (3600)
#      WAIT_PR_CHECKS_REGISTER  seconds to wait for checks to appear (300)
#      WAIT_PR_CHECKS_POLL      pause in seconds between looks / rounds (10)
#
# Run it in a background shell; you are notified when it exits.
set -uo pipefail

if [ $# -eq 0 ]; then
  echo "usage: $(basename "$0") OWNER/REPO#N [OWNER/REPO#N ...]" >&2
  exit 2
fi
for a in "$@"; do
  [[ "$a" =~ ^[^/#[:space:]]+/[^/#[:space:]]+#[0-9]+$ ]] || { echo "bad PR '$a': want OWNER/REPO#N" >&2; exit 2; }
done

limit=${WAIT_PR_CHECKS_LIMIT:-3600}
register=${WAIT_PR_CHECKS_REGISTER:-300}
poll=${WAIT_PR_CHECKS_POLL:-10}

# Set $head and $count for PR $n. If the call fails, keep them and return 1.
look() {
  local got
  got="$(gh pr view "$n" -R "$repo" --json headRefOid,statusCheckRollup \
    -q '"\(.headRefOid) \(.statusCheckRollup | length)"' 2>/dev/null)" || return 1
  [[ "$got" =~ ^[^[:space:]]+\ [0-9]+$ ]] || return 1
  head="${got% *}" count="${got#* }"
}

# Wait for one PR and print its result. Returns 0 passed, 1 failed, 8 timeout.
wait_one() {
  local a="$1" repo="${1%#*}" n="${1##*#}" head="" count=0
  local start=$SECONDS since=$SECONDS left old rows="" rc word looked
  look
  while :; do
    left=$((limit - (SECONDS - start)))
    if [ "$count" -eq 0 ]; then
      if [ $((SECONDS - since)) -ge "$register" ]; then
        echo "== $a: no checks registered after ${register}s"
        return 1
      fi
      [ "$left" -gt 0 ] || break
      sleep "$poll"; look
      continue
    fi

    # 30 s, not gh's default 10: each refresh is an API call per PR.
    [ "$left" -gt 0 ] && timeout "$left" gh pr checks "$n" -R "$repo" --watch --interval 30 >/dev/null 2>&1
    rows="$(gh pr checks "$n" -R "$repo" 2>&1)"; rc=$?
    old="$head"; look; looked=$?
    since=$SECONDS
    if [ -n "$old" ] && [ "$head" != "$old" ]; then
      # The rows may belong to either head: drop them and watch the new one.
      echo "== $a: head changed ${old:0:7} -> ${head:0:7}, judging the new head"
      rows=""
    elif [ "$looked" -eq 0 ] && [ "$rc" -ne 8 ] && [[ "$rows" != "no checks reported"* ]]; then
      # One word, not a legend: "(0 passed, 1 failed, 8 pending)" read as counts.
      case "$rc" in 0) word=PASS ;; 1) word=FAIL ;; *) word=ERROR ;; esac
      echo "== $a"
      echo "$rows"
      echo "== $a rc=$rc $word"
      [ "$rc" -eq 0 ]; return
    fi
    [ $((SECONDS - start)) -lt "$limit" ] || break
    sleep "$poll"
  done
  echo "== $a"
  [ -z "$rows" ] || echo "$rows"
  echo "not finished after ${limit}s (WAIT_PR_CHECKS_LIMIT)"
  echo "== $a rc=8 TIMEOUT"
  return 8
}

tmp="$(mktemp -d)" || exit 1
pids=()
trap 'kill "${pids[@]}" 2>/dev/null; rm -rf "$tmp"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

for a in "$@"; do
  wait_one "$a" >"$tmp/${#pids[@]}" 2>&1 &
  pids+=($!)
done
failed=0 timed_out=0
for i in "${!pids[@]}"; do
  wait "${pids[$i]}"
  case $? in 0) ;; 8) timed_out=1 ;; *) failed=1 ;; esac
  cat "$tmp/$i"
done
[ "$failed" -eq 0 ] || exit 1
[ "$timed_out" -eq 0 ] || exit 8

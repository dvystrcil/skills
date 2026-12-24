#!/usr/bin/env bash
# Hermetic tests for claude/issue-director/bin/wait-pr-checks.sh.
#
# The script exists so a director can wait on CI with ONE command and no pipe:
# `gh pr checks | wc -l` (to wait for checks to register) trips the
# pr-checks-pipe-guard hook, and a pipe after `gh pr checks` can hide failing
# rows (vt350#156). It must print every row and judge by the exit code.
#
# Run: bash tests/test_wait_pr_checks.sh
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$HERE/../claude/issue-director/bin/wait-pr-checks.sh"
STUB_DIR="$(mktemp -d)"
trap 'rm -rf "$STUB_DIR"' EXIT
fail=0
ok()  { echo "  ok   $1"; }
bad() { echo "  FAIL $1"; [ -n "${out:-}" ] && echo "$out" | sed 's/^/    | /'; fail=1; }

# Stub gh. Per-PR knobs via env, keyed by the PR number N:
#   RC_<N>       exit code of `gh pr checks N` (0 pass, 1 fail, 8 pending)
#   LATE_<N>     number of `gh pr view` calls that report 0 checks before rows appear
#   NEVER_<N>    set: checks never register
#   SEQ_<N>      what each successive `gh pr checks N` (no --watch) returns, e.g.
#                "8 0"; "none" = gh's "no checks reported" (exit 1, no rows). The
#                last entry repeats. Overrides RC_<N>.
#   HEADS_<N>    head commit seen by each successive `gh pr view N`; last repeats
#   HANG_<N>     seconds `--watch` blocks for
#   MEET         set: `--watch` for 11 and 12 each wait (briefly) for the other
cat >"$STUB_DIR/gh" <<'STUB'
#!/usr/bin/env bash
# gh pr view N -R repo --json statusCheckRollup -q '...'
# gh pr checks N -R repo [--watch]
sub="$1 $2"; n="$3"
state="$STUB_STATE/$n"
bump() { local c=$(( $(cat "$1" 2>/dev/null || echo 0) + 1 )); echo "$c" >"$1"; echo "$c"; }
nth() { local i="$1"; shift; [ "$i" -gt $# ] && i=$#; echo "${!i}"; }
case "$sub" in
  "pr view")
    # Print the head only when the query asks for it, like the real -q.
    say() { case "$*" in *headRefOid*) echo "$head $c" ;; *) echo "$c" ;; esac; }
    head=aaaaaaa111 c=2
    v="NEVER_$n"; [ -n "${!v:-}" ] && { c=0; say "$@"; exit 0; }
    calls="$(bump "$state.view")"
    h="HEADS_$n"; head="$(nth "$calls" ${!h:-aaaaaaa111})"
    l="LATE_$n"; [ "$calls" -le "${!l:-0}" ] && c=0; say "$@" ;;
  "pr checks")
    r="RC_$n"; rc="${!r:-0}"
    case " $* " in *" --watch "*)
      bump "$state.watch" >/dev/null
      if [ -n "${MEET:-}" ]; then
        for _ in 1 2 3 4 5 6 7 8; do
          [ -e "$STUB_STATE/11.watch" ] && [ -e "$STUB_STATE/12.watch" ] && exit 0
          sleep 0.1
        done
        touch "$STUB_STATE/alone"
      fi
      h="HANG_$n"; [ -n "${!h:-}" ] && exec sleep "${!h}"
      exit "$rc" ;;
    esac
    q="SEQ_$n"; [ -n "${!q:-}" ] && rc="$(nth "$(bump "$state.checks")" ${!q})"
    [ "$rc" = none ] && { echo "no checks reported on the 'x' branch" >&2; exit 1; }
    echo "build	pass	10s	https://example/$n/1"
    [ "$rc" = 1 ] && echo "lint	fail	5s	https://example/$n/2"
    exit "$rc" ;;
  *) echo "unexpected gh call: $*" >&2; exit 99 ;;
esac
STUB
chmod +x "$STUB_DIR/gh"
export PATH="$STUB_DIR:$PATH" STUB_STATE="$STUB_DIR/state" WAIT_PR_CHECKS_POLL=0 WAIT_PR_CHECKS_LIMIT=5
mkdir -p "$STUB_STATE"
run() { rm -f "$STUB_STATE"/*; out="$(env "$@" "$SCRIPT" o/r#11 o/s#12 2>&1)"; rc=$?; }

echo "wait-pr-checks.sh"

set +e
run RC_11=0 RC_12=0
[ "$rc" = 0 ] && ok "all passed -> exit 0" || bad "all passed -> exit 0 (got $rc)"
grep -q "== o/r#11 rc=0" <<<"$out" && grep -q "== o/s#12 rc=0" <<<"$out" \
  && ok "a verdict line per PR" || bad "a verdict line per PR"

run RC_11=0 RC_12=1
[ "$rc" = 1 ] && ok "one failed -> exit 1" || bad "one failed -> exit 1 (got $rc)"
grep -q "lint	fail" <<<"$out" && ok "failing row is printed" || bad "failing row is printed"

# The verdict names the outcome in one word. It used to end in a fixed legend,
# "(0 passed, 1 failed, 8 pending)", which two readers on 2026-11-18 took for
# counts on an all-green PR. Nothing on a passing PR's verdict may say "failed".
grep -qx "== o/r#11 rc=0 PASS" <<<"$out" && grep -qx "== o/s#12 rc=1 FAIL" <<<"$out" \
  && ! grep "^== o/r#11 rc=" <<<"$out" | grep -qi "fail" \
  && ok "verdict word: PASS / FAIL, no legend" || bad "verdict word: PASS / FAIL, no legend"

# PENDING is not an answer while checks still run: `--watch` can return early.
run SEQ_11="8 8 0" RC_12=0
[ "$rc" = 0 ] && grep -qx "== o/r#11 rc=0 PASS" <<<"$out" && ! grep -q PENDING <<<"$out" \
  && [ "$(cat "$STUB_STATE/11.watch")" = 3 ] \
  && ok "still pending after --watch -> watches again" || bad "still pending after --watch -> watches again (got $rc)"

run SEQ_11="8 1" RC_12=0
[ "$rc" = 1 ] && grep -qx "== o/r#11 rc=1 FAIL" <<<"$out" \
  && ok "pending, then failed -> FAIL, exit 1" || bad "pending, then failed -> FAIL, exit 1 (got $rc)"

# Right after a push gh says "no checks reported" and exits 1. Not a failure.
run SEQ_11="none 0" RC_12=0
[ "$rc" = 0 ] && grep -qx "== o/r#11 rc=0 PASS" <<<"$out" \
  && ok "checks vanish mid-wait -> keeps waiting" || bad "checks vanish mid-wait -> keeps waiting (got $rc)"

# The old head failed, then a push replaced it: only the new head counts.
run SEQ_11="1 0" HEADS_11="aaaaaaa111 bbbbbbb222" RC_12=0
[ "$rc" = 0 ] && grep -q "o/r#11: head changed aaaaaaa -> bbbbbbb" <<<"$out" \
  && grep -qx "== o/r#11 rc=0 PASS" <<<"$out" && ! grep -q "lint	fail" <<<"$out" \
  && ok "new push -> says so, judges the new head only" || bad "new push -> says so, judges the new head only (got $rc)"

run RC_11=8 RC_12=0 WAIT_PR_CHECKS_LIMIT=0
[ "$rc" = 8 ] && grep -qx "== o/r#11 rc=8 TIMEOUT" <<<"$out" && grep -qx "== o/s#12 rc=0 PASS" <<<"$out" \
  && ok "limit reached -> TIMEOUT, exit 8" || bad "limit reached -> TIMEOUT, exit 8 (got $rc)"

run RC_11=8 RC_12=1 WAIT_PR_CHECKS_LIMIT=0
[ "$rc" = 1 ] && ok "a failure outranks a timeout -> exit 1" || bad "a failure outranks a timeout -> exit 1 (got $rc)"

t0=$SECONDS
run RC_11=8 HANG_11=4 RC_12=0 WAIT_PR_CHECKS_LIMIT=1
[ "$rc" = 8 ] && [ $((SECONDS - t0)) -lt 4 ] \
  && ok "the limit cuts off a blocked --watch" || bad "the limit cuts off a blocked --watch (got $rc)"

run MEET=1 RC_11=0 RC_12=0
[ "$rc" = 0 ] && [ ! -e "$STUB_STATE/alone" ] \
  && [ "$(grep -o "^== o/[rs]#1[12]" <<<"$out" | uniq | tr '\n' ' ')" = "== o/r#11 == o/s#12 " ] \
  && ok "PRs are watched together, output grouped in order" || bad "PRs are watched together, output grouped in order (got $rc)"

run RC_11=0 RC_12=0 LATE_11=3
[ "$rc" = 0 ] && grep -q "== o/r#11 rc=0" <<<"$out" \
  && ok "waits for checks that register late" || bad "waits for checks that register late (got $rc)"

run RC_11=0 RC_12=0 NEVER_11=1 WAIT_PR_CHECKS_REGISTER=0
[ "$rc" = 1 ] && grep -q "o/r#11: no checks registered" <<<"$out" && grep -q "== o/s#12 rc=0" <<<"$out" \
  && ok "no checks -> reported, others still watched, exit 1" \
  || bad "no checks -> reported, others still watched, exit 1 (got $rc)"

out="$("$SCRIPT" 2>&1)"; rc=$?
[ "$rc" = 2 ] && ok "no args -> usage, exit 2" || bad "no args -> usage, exit 2 (got $rc)"
out="$("$SCRIPT" not-a-pr 2>&1)"; rc=$?
[ "$rc" = 2 ] && ok "bad arg -> exit 2" || bad "bad arg -> exit 2 (got $rc)"
set -e

exit "$fail"

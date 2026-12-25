#!/usr/bin/env bash
# Hermetic tests: CodeQL is on for every public, non-fork repo it can scan.
#
# fc-print-preflight (2026-12-25) was created public with every other
# protection applied and no code scanning, because nothing here checked it.
#
# Run: bash tests/test_repo_protections_codeql.sh
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN="$HERE/../repo-protections/bin"
STUB_DIR="$(mktemp -d)"
trap 'rm -rf "$STUB_DIR"' EXIT
fail=0
ok()  { echo "  ok   $1"; }
bad() { echo "  FAIL $1"; [ -n "${out:-}" ] && echo "$out" | sed 's/^/    | /'; fail=1; }

# Stub gh. SETUP: on | off | empty (no language to scan) | error.
# SCANS: default | own (the repo's own workflow) | none | error.
# VIS, FORK, TOPICS shape the repo. PATCH=error refuses to turn it on.
cat > "$STUB_DIR/gh" <<'STUB'
#!/usr/bin/env bash
args="$*"
case "$args" in
  "api repos/o/r")
    printf '{"default_branch":"main","visibility":"%s","fork":%s,"topics":%s,"has_issues":true}\n' \
      "${VIS:-public}" "${FORK:-false}" "${TOPICS:-[]}" ;;
  "api repos/o/r/code-scanning/default-setup")
    case "${SETUP:-off}" in
      on)    echo '{"state":"configured","languages":["python"]}' ;;
      off)   echo '{"state":"not-configured","languages":["python"]}' ;;
      empty) echo '{"state":"not-configured","languages":[]}' ;;
      *)     echo '{"message":"Forbidden","status":"403"}'; exit 1 ;;
    esac ;;
  "api repos/o/r/code-scanning/analyses?per_page=1")
    case "${SCANS:-none}" in
      default) echo '[{"analysis_key":"dynamic/github-code-scanning/codeql:analyze"}]' ;;
      own)     echo '[{"analysis_key":".github/workflows/codeql.yml:analyze"}]' ;;
      none)    echo '{"message":"no analysis found","status":"404"}'; exit 1 ;;
      *)       echo '{"message":"Forbidden","status":"403"}'; exit 1 ;;
    esac ;;
  "api -X PATCH repos/o/r/code-scanning/default-setup"*)
    echo "$args" >> "$CALLS"
    [ "${PATCH:-ok}" = ok ] || { echo '{"message":"Forbidden"}'; exit 1; }
    echo '{"run_id":1}' ;;
  "api -X PATCH repos/o/r "*) echo '{}' ;;
  "api repos/o/r/rulesets"*) [[ "$args" == *--jq* ]] && echo '' || echo '[]' ;;
  "api repos/o/r/pulls?"*) echo '' ;;
  *"-X POST"*"repos/o/r/rulesets"*) cat >/dev/null; echo '{"id":99}' ;;
  *"-X PUT"*"repos/o/r/branches/main/protection"*) cat >/dev/null; echo '{}' ;;
  "api repos/o/r/collaborators"*|"api repos/o/r/invitations"*) echo '[]' ;;
  "api repos/o/r/branches/main/protection"*|"api repos/o/r/contents/"*|"api repos/o/r/license"*)
    echo '{"message":"Not Found"}'; exit 1 ;;
  *) echo "stub gh: unexpected call: $args" >&2; exit 98 ;;
esac
STUB
chmod +x "$STUB_DIR/gh"
export PATH="$STUB_DIR:$PATH" CALLS="$STUB_DIR/calls"

run() { : > "$CALLS"; set +e; out=$(env "$@" 2>&1); rc=$?; set -e; }
line() { grep -a 'CodeQL' <<<"$out" || true; }

echo "audit.sh"
want() {  # <name> <✓|✗|·|-> env...
  local name="$1" mark="$2"; shift 2
  run "$@" bash "$BIN/audit.sh" o/r
  if [ "$mark" = - ]; then
    { [ -z "$(line)" ] && grep -q 'Result:' <<<"$out"; } && ok "$name" || bad "$name"
  else
    grep -q "$mark" <<<"$(line)" && ok "$name" || bad "$name (want $mark)"
  fi
}
want "on and scanned passes"                  ✓ SETUP=on SCANS=default
want "off with code to scan is drift"         ✗ SETUP=off SCANS=none
want "off, old default scans only: drift"     ✗ SETUP=off SCANS=default
want "on but never scanned is drift"          ✗ SETUP=on SCANS=none
want "the repo's own CodeQL workflow passes"  ✓ SETUP=off SCANS=own
want "no language to scan is a note"          · SETUP=empty SCANS=none
want "unreadable setup fails, never passes"   ✗ SETUP=error SCANS=default
want "unreadable scans fail, never pass"      ✗ SETUP=on SCANS=error
want "machine-managed repo is a note"         · SETUP=off SCANS=none 'TOPICS=["machine-managed"]'
want "private repo is not checked"            - VIS=private SETUP=off
want "fork is not checked"                    - FORK=true SETUP=off

echo "apply.sh"
apply() {  # <name> <on|untouched> <rc: 0|1> [--dry-run] env...
  local name="$1" expect="$2" want_rc="$3" flag=; shift 3
  [ "$1" = --dry-run ] && { flag=--dry-run; shift; }
  # shellcheck disable=SC2086
  run "$@" bash "$BIN/apply.sh" o/r $flag
  local did=untouched; grep -q 'state=configured' "$CALLS" && did=on
  [ "$did" = "$expect" ] && [ "$rc" = "$want_rc" ] && ok "$name" || bad "$name (did=$did rc=$rc)"
}
apply "turns it on where it is off"          on        0 SETUP=off SCANS=none
apply "leaves it alone when on"              untouched 0 SETUP=on SCANS=default
apply "on but not scanned yet: left alone"   untouched 0 SETUP=on SCANS=none
apply "leaves the repo's own workflow alone" untouched 0 SETUP=off SCANS=own
apply "nothing to scan: left alone"          untouched 0 SETUP=empty SCANS=none
apply "dry run writes nothing"               untouched 0 --dry-run SETUP=off SCANS=none
apply "private repo untouched"               untouched 0 VIS=private SETUP=off
apply "fork untouched"                       untouched 0 FORK=true SETUP=off
apply "machine-managed untouched"            untouched 0 SETUP=off 'TOPICS=["machine-managed"]'
apply "unreadable state exits non-zero"      untouched 1 SETUP=error
apply "unreadable scans: not turned on blindly" untouched 1 SETUP=off SCANS=error
apply "a refused change exits non-zero"      on        1 SETUP=off SCANS=none PATCH=error
grep -q 'Ruleset created' <<<"$out" && ok "a refused change still gets the Ruleset" || bad "a refused change skipped the Ruleset"

[ "$fail" -eq 0 ] && echo "PASS" || { echo "FAILED"; exit 1; }

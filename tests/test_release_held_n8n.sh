#!/usr/bin/env bash
# Hermetic tests for claude/issue-director/bin/release-held-n8n.sh.
#
# After an n8n-workflow merge, the on-merge sync HOLDS a workflow whose nodes
# changed. The director releases it with an `allow_node_changes` dispatch, but
# only when live n8n still equals git at the merge's PARENT (otherwise a live
# UI edit would be overwritten) and no new node needs a credential binding (the
# sync never pushes those). The script must refuse to dispatch in those cases,
# and must verify live == git at the merge after the dispatch.
#
# Stubs: gh and kubectl. git is real, on a throwaway repo.
# Run: bash tests/test_release_held_n8n.sh
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$HERE/../claude/issue-director/bin/release-held-n8n.sh"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
fail=0
ok()  { echo "  ok   $1"; }
bad() { echo "  FAIL $1"; [ -n "${out:-}" ] && echo "$out" | sed 's/^/    | /'; fail=1; }

wf() {  # wf <code-of-node-B> [credentials-json-for-new-node-C]
  local c=""
  [ -n "${2:-}" ] && c=", {\"name\":\"C\",\"parameters\":{},\"credentials\":$2}"
  printf '{"name":"W","active":true,"settings":{},"nodes":[{"name":"A","parameters":{"x":1}},{"name":"B","parameters":{"code":"%s"}}%s]}\n' "$1" "$c"
}

# Throwaway clone: parent commit has B=old, merge commit has B=new.
CLONE="$T/clone"; mkdir -p "$CLONE/workflows"
git -C "$CLONE" init -q
wf old > "$CLONE/workflows/w.json"; git -C "$CLONE" add workflows/w.json
git -C "$CLONE" -c user.name=t -c user.email=t@t commit -qm parent
mk_merge() { wf "$@" > "$CLONE/workflows/w.json"; git -C "$CLONE" add workflows/w.json
  git -C "$CLONE" -c user.name=t -c user.email=t@t commit -qm merge; git -C "$CLONE" rev-parse HEAD; }

mkdir -p "$T/bin" "$T/state"
cat >"$T/bin/gh" <<'STUB'
#!/usr/bin/env bash
case "$1 $2" in
  "run watch") exit 0 ;;
  "run view")  echo "HELD W: differs on nodes"; echo "N8N-SYNC-COMPLETE updated=1 held=0" ;;
  "workflow run") echo "$*" >> "$STUB_STATE/dispatched"; exit 0 ;;
  "run list")  # latest dispatch id: 100 before a dispatch, 101 after
    [ -f "$STUB_STATE/dispatched" ] && echo 101 || echo 100 ;;
  *) echo "unexpected gh: $*" >&2; exit 99 ;;
esac
STUB
cat >"$T/bin/kubectl" <<'STUB'
#!/usr/bin/env bash
case "$1" in
  get)  echo "n8n-5c9fd8d9d8-abcde" ;;
  exec) if [ -f "$STUB_STATE/dispatched" ]; then cat "$LIVE_AFTER"; else cat "$LIVE_BEFORE"; fi ;;
  *) echo "unexpected kubectl: $*" >&2; exit 99 ;;
esac
STUB
chmod +x "$T/bin/gh" "$T/bin/kubectl"
export PATH="$T/bin:$PATH" STUB_STATE="$T/state" N8N_CLONE="$CLONE" RELEASE_POLL=0

run() {  # run <merge-sha> <live-before-file> <live-after-file>
  rm -f "$T/state/dispatched"
  out="$(LIVE_BEFORE="$2" LIVE_AFTER="$3" "$SCRIPT" 7 "$1" wfid W workflows/w.json 2>&1)"; rc=$?
}

echo "release-held-n8n.sh"
wf old > "$T/live-old.json"; wf new > "$T/live-new.json"; wf edited > "$T/live-edited.json"

M=$(mk_merge new)
run "$M" "$T/live-old.json" "$T/live-new.json"
[ "$rc" = 0 ] && [ -f "$T/state/dispatched" ] && grep -q "VERIFIED" <<<"$out" \
  && ok "live == parent -> dispatches and verifies" || bad "live == parent -> dispatches and verifies (rc=$rc)"
grep -q -- "-f allow_node_changes=true" "$T/state/dispatched" 2>/dev/null && grep -q -- "-f only=W" "$T/state/dispatched" \
  && ok "dispatch carries allow_node_changes and only=<name>" || bad "dispatch carries allow_node_changes and only=<name>"

run "$M" "$T/live-edited.json" "$T/live-new.json"
[ "$rc" = 2 ] && [ ! -f "$T/state/dispatched" ] \
  && ok "live edited in the UI -> refuses, no dispatch" || bad "live edited in the UI -> refuses, no dispatch (rc=$rc)"

run "$M" "$T/live-old.json" "$T/live-edited.json"
[ "$rc" = 3 ] && grep -q "MISMATCH" <<<"$out" \
  && ok "live != merge after dispatch -> exit 3" || bad "live != merge after dispatch -> exit 3 (rc=$rc)"

M2=$(mk_merge new2 '{"githubApi":{"id":"1"}}')
wf new > "$T/live-new.json"   # live == parent of M2 (B=new, no C)
run "$M2" "$T/live-new.json" "$T/live-new.json"
[ "$rc" = 2 ] && [ ! -f "$T/state/dispatched" ] && grep -q "CREDENTIALS" <<<"$out" \
  && ok "new node with credentials -> refuses, no dispatch" || bad "new node with credentials -> refuses, no dispatch (rc=$rc)"

out="$("$SCRIPT" 2>&1)"; rc=$?
[ "$rc" = 64 ] && ok "no args -> usage, exit 64" || bad "no args -> usage, exit 64 (rc=$rc)"

exit $fail

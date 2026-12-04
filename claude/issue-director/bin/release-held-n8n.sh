#!/usr/bin/env bash
# release-held-n8n.sh <sync-run-id> <merge-sha> <workflow-id> "<workflow name>" <json path in repo>
#
# Release ONE n8n workflow that the on-merge n8n-sync HELD (node drift), with
# the safety checks done in code so none can be skipped:
#   1. wait for the on-merge sync run, print its HELD / N8N-SYNC-COMPLETE lines
#   2. GATE: live node parameters == git at <merge-sha>^ (else a live UI edit
#      would be overwritten), and no node new in the merge has `credentials`
#      (the sync never pushes credential bindings). On failure: exit 2, NO dispatch.
#   3. dispatch n8n-sync.yaml with allow_node_changes=true only="<name>", wait
#   4. VERIFY: live node parameters == git at <merge-sha>. Mismatch: exit 3.
# Prints `active`, node count and settings before and after, for the evidence comment.
# One workflow per call; run them one at a time (a third concurrent dispatch
# cancelled the second on 2026-11-18).
#
# Env: N8N_REPO (dvystrcil/n8n-workflow), N8N_CLONE (~/Code/n8n-workflow),
#      N8N_NS (n8n-workflow), RELEASE_POLL (seconds between dispatch-id polls, 5)
set -uo pipefail
[ $# -eq 5 ] || { sed -n '2,3p' "$0" | sed 's/^# /usage: /'; exit 64; }
RUN=$1 SHA=$2 WFID=$3 NAME=$4 JPATH=$5
R=${N8N_REPO:-dvystrcil/n8n-workflow} CLONE=${N8N_CLONE:-$HOME/Code/n8n-workflow} NS=${N8N_NS:-n8n-workflow}
POLL=${RELEASE_POLL:-5}
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT

gh run watch "$RUN" -R "$R" --exit-status >/dev/null 2>&1; echo "on-merge sync rc=$?"
gh run view "$RUN" -R "$R" --log 2>/dev/null | grep -oE '(HELD .*|N8N-SYNC-COMPLETE.*)' | grep -v "grep" | head -5

POD=$(kubectl get pods -n "$NS" --no-headers -o custom-columns=:metadata.name | grep -E '^n8n-[0-9a-f]+-' | head -1)
[ -n "$POD" ] || { echo "GATE FAILED: no n8n pod in $NS"; exit 2; }
export_live() { kubectl exec -n "$NS" "$POD" -c n8n -- sh -c \
  "n8n export:workflow --id=$WFID --output=/tmp/rh.json >/dev/null 2>&1; cat /tmp/rh.json; rm -f /tmp/rh.json" > "$1"; }
git -C "$CLONE" fetch -q origin 2>/dev/null || true
git -C "$CLONE" show "$SHA^:$JPATH" > "$D/pre.json" && git -C "$CLONE" show "$SHA:$JPATH" > "$D/merge.json" \
  || { echo "GATE FAILED: can't read $JPATH at $SHA^ / $SHA in $CLONE"; exit 2; }

# cmp <live> <ref>: live params == ref params; flags new-in-merge nodes with credentials
CMP='const fs=require("fs");const L=JSON.parse(fs.readFileSync(process.argv[1]));const live=Array.isArray(L)?L[0]:L;
const ref=JSON.parse(fs.readFileSync(process.argv[2]));const pre=JSON.parse(fs.readFileSync(process.argv[3]));const mg=JSON.parse(fs.readFileSync(process.argv[4]));
const by=w=>Object.fromEntries(w.nodes.map(n=>[n.name,n]));const Lv=by(live),F=by(ref),P=by(pre),M=by(mg);let bad=0;
for(const n of new Set([...Object.keys(Lv),...Object.keys(F)])) if(JSON.stringify(Lv[n]?.parameters)!==JSON.stringify(F[n]?.parameters)){bad++;console.log("DIFF",n)}
for(const n of Object.keys(M)) if(!P[n]||JSON.stringify(M[n].parameters)!==JSON.stringify(P[n].parameters)){
  console.log("changed by merge:",n,"credentials:",JSON.stringify(M[n].credentials||null));
  if(!P[n]&&M[n].credentials){bad++;console.log("NEW NODE WITH CREDENTIALS:",n)}}
console.log("active:",live.active,"nodes:",live.nodes.length,"settings:",JSON.stringify(live.settings));process.exit(bad?1:0)'

export_live "$D/before.json"
if ! node -e "$CMP" "$D/before.json" "$D/pre.json" "$D/pre.json" "$D/merge.json"; then
  echo "GATE FAILED: live != git at $SHA^, or a new node needs credentials. NOT dispatching."; exit 2; fi
echo "GATE OK: live == git at $SHA^"

last=$(gh run list -R "$R" --workflow n8n-sync.yaml --event workflow_dispatch --limit 1 --json databaseId --jq '.[0].databaseId' 2>/dev/null)
gh workflow run n8n-sync.yaml -R "$R" --ref main -f allow_node_changes=true -f only="$NAME" || { echo "dispatch failed"; exit 4; }
DRUN=$last
for _ in $(seq 1 24); do   # wait for the NEW run id, not the previous dispatch
  DRUN=$(gh run list -R "$R" --workflow n8n-sync.yaml --event workflow_dispatch --limit 1 --json databaseId --jq '.[0].databaseId' 2>/dev/null)
  [ -n "$DRUN" ] && [ "$DRUN" != "$last" ] && break; sleep "$POLL"
done
[ "$DRUN" != "$last" ] || { echo "dispatch run never appeared"; exit 4; }
echo "dispatch run: https://github.com/$R/actions/runs/$DRUN"
gh run watch "$DRUN" -R "$R" --exit-status >/dev/null 2>&1; echo "dispatch rc=$?"
gh run view "$DRUN" -R "$R" --log 2>/dev/null | grep -oE '(updated .*|HELD .*|N8N-SYNC-COMPLETE.*)' | grep -v "grep" | head -5

export_live "$D/after.json"
if node -e "$CMP" "$D/after.json" "$D/merge.json" "$D/merge.json" "$D/merge.json"; then
  echo "VERIFIED: live == git at $SHA"
else echo "MISMATCH: live != git at $SHA after the release"; exit 3; fi

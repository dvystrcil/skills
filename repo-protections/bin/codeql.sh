#!/usr/bin/env bash
# Sourced by apply.sh and audit.sh: is CodeQL (free on public repos) scanning
# this repo? Uses GitHub's default setup, which adds no workflow file.

# codeql_applies <repo-metadata-json>: public, and not a fork (upstream's code
# is upstream's to scan). Private repos would need a paid licence.
codeql_applies() {
  echo "$1" | jq -e '.visibility == "public" and (.fork | not)' >/dev/null
}

# codeql_exempt <repo-metadata-json>: a machine writes the contents, so there
# is nobody to fix a finding, and a scan fails once the last code file is gone
# (neptune-4pro-klipper-backup, 2026-12-25).
codeql_exempt() {
  echo "$1" | jq -e '.topics // [] | index("machine-managed") != null' >/dev/null
}

# codeql_state <owner/repo>: on | on (own workflow) | on, never scanned | off |
# nothing to scan | error. A failed call is always "error", never "off" or "on".
codeql_state() {
  local setup scans key
  setup=$(gh api "repos/$1/code-scanning/default-setup" 2>/dev/null) || { echo error; return; }
  if scans=$(gh api "repos/$1/code-scanning/analyses?per_page=1" 2>/dev/null); then
    key=$(echo "$scans" | jq -r '.[0].analysis_key // ""')
  elif echo "$scans" | grep -q 'no analysis found'; then
    key=""   # GitHub answers 404 for a repo that was never scanned
  else
    echo error; return
  fi
  case "$(echo "$setup" | jq -r '.state // ""')" in
    configured) if [ -n "$key" ]; then echo "on"; else echo "on, never scanned"; fi ;;
    not-configured)
      if [[ "$key" == .github/workflows/* ]]; then echo "on (own workflow)"
      elif [ "$(echo "$setup" | jq '.languages | length')" = 0 ]; then echo "nothing to scan"
      else echo "off"; fi ;;
    *) echo error ;;
  esac
}

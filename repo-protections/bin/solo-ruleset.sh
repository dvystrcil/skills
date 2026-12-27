#!/usr/bin/env bash
# Shared by apply.sh and audit.sh: the solo Ruleset for plain (non-CD,
# non-fork) repos, private and public -- the homelab `main-protection` pattern. Source it; it only defines.
#
# Owner decision 2026-11-10, after GitHub Pro made private-repo protection
# real: classic Branch Protection with 1 approval and enforce_admins:false lets
# any admin credential -- every agent session -- push straight to main, and a
# solo owner can't approve their own PR anyway. The solo Ruleset requires a PR
# with 0 approvals, has NO bypass actors, and requires only the checks that
# run on every PR.

SOLO_RULESET_NAME="main-protection"
GHA_INTEGRATION_ID=15368          # GitHub Actions App: required checks come from it
SOLO_CHECKS_SAMPLE="${SOLO_CHECKS_SAMPLE:-30}"   # merged PRs looked at
SOLO_CHECKS_MIN_PRS="${SOLO_CHECKS_MIN_PRS:-5}"  # fewer -> no required checks

# Automation that pushes straight to main BY DESIGN. Each listed App becomes a
# bypass actor (`always`, the only mode that can push) in that repo's solo
# Ruleset; any other bypass is drift. A repo missing from this list whose bot
# pushes to main breaks the moment the Ruleset lands -- before adding a repo
# to the rollout, list its main commits that came from no PR.
#
# Every id here was read from an authoritative source (the App's credential or
# a rule-suite log), never copied from "a bypass that works elsewhere":
#   3693085 dvystrcil-ci-cd (CICD App)  skills rule-suites: dvystrcil-ci-cd[bot] => bypass via 16666429
#   5715971 dvystrcil-homelab-weather   owner, from the App's settings page (2026-11-11);
#           client Iv23liIw1wD3KJsoUUwr; installed on homelab-weather only, Contents r/w
#   4054155 GITSYNC_APP                 owner, from the App's settings page (2026-11-11);
#           installation 140314699; installed on llm-wiki (+ quartz-viewer reads)
#   5732919 dvystrcil-neptune-backup    owner, from the App's settings page; GitHub's
#           GET /app with a JWT signed by its key returned this id (2026-11-12);
#           installed on neptune-4pro-klipper-backup only
#
# NEVER the GitHub Actions App (15368). On a user-owned repo GitHub rejects it:
#   422 "Actor GitHub Actions integration must be part of the ruleset source
#        or owner organization"   (homelab-weather, 2026-11-11)
# so a workflow pushing with GITHUB_TOKEN can't be exempted at all. It has to
# push as one of the owner's Apps instead. apply.sh refuses 15368 up front.
declare -A DIRECT_PUSH_APPS=(
  # The in-cluster collector commits samples/ via the Contents API (every
  # 15 min, CICD App). The off-cluster deriver (derive.yml, ubuntu-latest)
  # pushes derived/ every 3 h as its own App -- homelab-weather#13; its key is
  # a repo Actions secret so it keeps working with the cluster down.
  [dvystrcil/homelab-weather]="3693085 5715971"
  # wiki-mcp's git-sync sidecar pushes autosync commits; wiki-import and
  # wiki-lint push as the same App (llm-wiki#44), so one bypass covers all.
  [dvystrcil/llm-wiki]="4054155"
  # writing-desk commits the author's saves (Save / close in Collabora) to
  # main through the Contents API as the GITSYNC App, one commit per save, by
  # the author's decision (homelab#2329). Its first save was refused (409:
  # "Changes must be made through a pull request"). story-mcp holds the same
  # key but only fetches.
  [dvystrcil/standing-patrol]="4054155"
  # writing-desk-docker's release job deploys each tag by pushing the bump to
  # main as the CICD App (release-action, homelab#2320). Not a CD repo: no
  # ImageUpdater writes to it, and the CD Ruleset exempts only the IU App, so
  # v0.0.2's deploy was refused with GH013 (homelab#2329).
  [dvystrcil/writing-desk]="3693085"
  # release-action deploy targets (homelab#2320): each <app>-docker release
  # pushes its tag bump to the deploy repo's main as the CICD App, authored
  # homelab-bump-bot. They left IU_WRITEBACK_REPOS when their ImageUpdaters
  # were retired; their live Rulesets already exempted 3693085 by hand
  # (checked 2026-11-16), so apply.sh would otherwise have put the IU App back
  # and broken the next deploy with GH013, as it did writing-desk v0.0.2.
  [dvystrcil/argocd-mcp]="3693085"
  [dvystrcil/cluster-ops]="3693085"
  [dvystrcil/deco-exporter]="3693085"
  [dvystrcil/kroger-mcp]="3693085"
  [dvystrcil/mcp-server]="3693085"
  [dvystrcil/mealie-mcp]="3693085"
  [dvystrcil/nscale-calc]="3693085"
  [dvystrcil/ollama]="3693085"
  [dvystrcil/open-terminal]="3693085"
  [dvystrcil/quartz-viewer]="3693085"
  [dvystrcil/rpg-dice-mcp]="3693085"
  [dvystrcil/story-mcp]="3693085"
  [dvystrcil/string-tools]="3693085"
  [dvystrcil/sweep-mcp]="3693085"
  [dvystrcil/tinyworkbench-mcp]="3693085"
  [dvystrcil/tor-character-mcp]="3693085"
  [dvystrcil/tor-campaign-mcp]="3693085"
  [dvystrcil/tor-dice]="3693085"
  [dvystrcil/tor-lore-mcp]="3693085"
  [dvystrcil/wiki-mcp]="3693085"
  # Deploy targets that are ALSO in IU_WRITEBACK_REPOS (homelab#2320): IU
  # still writes the third-party image (ghcr.io/open-webui/open-webui,
  # docker.n8n.io/n8nio/n8n) and release-action commits our own
  # (owui-pipelines, owui-playwright; n8n-nodes-k8s). apply.sh's CD path adds
  # these beside the IU App, and audit.sh expects both.
  [dvystrcil/n8n-workflow]="3693085"
  [dvystrcil/open-webui]="3693085"
  # IU writes stock marcellm01/tinysearch to overlays/; release-action from
  # tinysearch-fork-docker commits fork/'s tag (tinysearch-mcp#35).
  [dvystrcil/tinysearch-mcp]="3693085"
  # rebuild-configmap.yml pushes the regenerated ConfigMap to main as the CICD
  # App (6 rule-suite bypasses in Oct-Nov 2026, under the hand-made Ruleset).
  [dvystrcil/skills]="3693085"
  # n8n's heartbeat workflow commits every few minutes as the homelab n8n App
  # (99 rule-suite bypasses by homelab-n8n-workflow[bot] in a month).
  [dvystrcil/homelab-heartbeat]="3592257"
  # The printer's klipper-backup job pushes config backups as this App, with a
  # one-hour token from utilities' klipper-backup-app-token
  # (neptune-4pro-klipper-backup#10).
  [dvystrcil/neptune-4pro-klipper-backup]="5732919"
)

# Repos that keep a hand-made Ruleset instead of main-protection, and why.
# Anywhere else, audit.sh flags a hand-made Ruleset and
# `apply.sh --replace-hand-made` folds it into main-protection. Each entry
# names what has to happen before it can move.
# Empty from 2026-11-12 (gateway-services: PINNED_CHECKS; klipper-backup: its
# own App in DIRECT_PUSH_APPS) until diary below.
declare -A HAND_MADE_RULESETS=(
  # Claude's working diary. Owner decision 2026-11-15: entries are committed
  # and pushed to main directly by the agent session, with no PR. It holds no
  # code, nothing deploys from it, and nothing reads it automatically. Its
  # `diary-history` Ruleset keeps the history safe (deletion + non_fast_forward,
  # no bypass actors) and requires no PR. The matching Claude Code side is a
  # repo-scoped autoMode.allow rule in ~/.claude/settings.json. To move it to
  # main-protection: stop direct pushes, then apply.sh --replace-hand-made.
  [dvystrcil/diary]="direct push of diary entries by design; diary-history blocks force-push and deletion"
)
# Required checks that main-protection keeps whatever recent PR history shows,
# ';'-separated. derive_required_checks only requires what ran on EVERY one of
# the last merged PRs, so a gate younger than that history is dropped.
declare -A PINNED_CHECKS=(
  # verify-acs gate (homelab#2111), required since gateway-services#16; it
  # replaced that hand-made Ruleset, which required this check and nothing else.
  [dvystrcil/gateway-services]="verify-acs / verify-acs"
  # argocd-webhooks `hooks` (argocd-projects#381), required by owner decision
  # 2026-11-17: a new Application must not sync from a repo without the ArgoCD
  # push webhook. Younger than the last 30 merged PRs, so derivation drops it.
  # `rollout-gate` (argocd-projects#521, homelab#3199 AC9/AC10): an operator
  # bump must not merge without its approval, or, for redis-operator, its lab
  # run. It has no path filter and no job-level `if:`, so it reports on every PR.
  [dvystrcil/argocd-projects]="gitleaks;manifests;hooks;rollout-gate"
  # preset-guard `no-automerge` (2026-11-17): the shared Renovate preset never
  # turns on automerge for the repos that extend it. Younger than the last 30
  # merged PRs (renovate-config has ~6), so derivation would drop it.
  [dvystrcil/renovate-config]="gitleaks;no-automerge"
  # gitleaks has run on every PR since #10; #5-#9 predate it, so derivation
  # over the last 30 merged PRs drops it (it did, 2026-11-16).
  [dvystrcil/standing-patrol]="gitleaks"
  # The release-action deploy repos' checks, as required live on 2026-11-16,
  # when they moved to DIRECT_PUSH_APPS. Derivation over their last 30 merged
  # PRs would have dropped them on 15 of 17 (dry-run), since most of those
  # PRs are older than the checks or skipped one by path.
  [dvystrcil/argocd-mcp]="gitleaks;manifests"
  [dvystrcil/cluster-ops]="gitleaks;manifests"
  [dvystrcil/deco-exporter]="gitleaks"
  [dvystrcil/kroger-mcp]="gitleaks;manifests"
  [dvystrcil/mcp-server]="gitleaks;manifests"
  [dvystrcil/mealie-mcp]="gitleaks"
  [dvystrcil/nscale-calc]="gitleaks;manifests"
  [dvystrcil/ollama]="gitleaks;manifests"
  [dvystrcil/open-terminal]="gitleaks;manifests"
  [dvystrcil/quartz-viewer]="gitleaks;manifests"
  [dvystrcil/rpg-dice-mcp]="gitleaks;manifests"
  [dvystrcil/story-mcp]="gitleaks;manifests;scripts"
  [dvystrcil/string-tools]="gitleaks;manifests"
  [dvystrcil/sweep-mcp]="gitleaks;manifests"
  [dvystrcil/tor-character-mcp]="gitleaks;manifests"
  [dvystrcil/tor-campaign-mcp]="gitleaks;manifests"
  [dvystrcil/tor-dice]="gitleaks;manifests"
  [dvystrcil/tor-lore-mcp]="gitleaks;manifests"
  [dvystrcil/wiki-mcp]="gitleaks;manifests;scripts"
)
# Checks with a `paths:` filter, ';'-separated. They are never required, also when
# every recent merged PR happened to match the filter: a PR that does not match
# never gets the check, and would wait for it for ever.
declare -A PATH_FILTERED_CHECKS=(
  # validate-chart-bump.yaml: YAML files only (2026-12-25, homelab#3199).
  [dvystrcil/argocd-projects]="validate"
)
# Tests: PATH_FILTERED_CHECKS_OVERRIDE='owner/repo=check;check'
if [ -n "${PATH_FILTERED_CHECKS_OVERRIDE:-}" ]; then
  PATH_FILTERED_CHECKS[${PATH_FILTERED_CHECKS_OVERRIDE%%=*}]="${PATH_FILTERED_CHECKS_OVERRIDE#*=}"
fi
# Tests: PINNED_CHECKS_OVERRIDE='owner/repo=check;check'
if [ -n "${PINNED_CHECKS_OVERRIDE:-}" ]; then
  PINNED_CHECKS[${PINNED_CHECKS_OVERRIDE%%=*}]="${PINNED_CHECKS_OVERRIDE#*=}"
fi
# Tests: HAND_MADE_RULESETS_OVERRIDE='owner/repo=reason'
if [ -n "${HAND_MADE_RULESETS_OVERRIDE:-}" ]; then
  HAND_MADE_RULESETS[${HAND_MADE_RULESETS_OVERRIDE%%=*}]="${HAND_MADE_RULESETS_OVERRIDE#*=}"
fi
# Tests: DIRECT_PUSH_APPS_OVERRIDE='owner/repo=id,id'
if [ -n "${DIRECT_PUSH_APPS_OVERRIDE:-}" ]; then
  DIRECT_PUSH_APPS[${DIRECT_PUSH_APPS_OVERRIDE%%=*}]="$(tr ',' ' ' <<<"${DIRECT_PUSH_APPS_OVERRIDE#*=}")"
fi

# CD repos: every repo argocd-image-updater pushes to (git write-back). These
# get the IU-bypass Ruleset instead of the solo one. apply.sh and audit.sh
# decide CD-ness from THIS list only.
#
# It used to be "has an image-updater/ directory", which was wrong both ways
# (audit --all, 2026-11-11): kroger-mcp-docker and syncthing hold their IU CR
# but IU writes to kroger-mcp and syncthing-chart, so they were audited as CD,
# got neither Ruleset and sat unprotected; cloudflare, syncthing-chart and
# trilium-notes are targets with no directory, so apply.sh would have dropped
# their IU bypass. The source of truth is the live CRs: each
# writeBackConfig.gitConfig.repository with method git. `iu-targets.sh` diffs
# this list against them -- run it after adding or removing an ImageUpdater.
# Read from the cluster 2026-11-11 (37 CRs, 37 repos); 23 after the homelab#2320
# release-action repos moved to DIRECT_PUSH_APPS (2026-11-16).
# 22 since Syncthing was retired and its repos archived (homelab#3247, 2026-12-27).
IU_WRITEBACK_REPOS=(
  dvystrcil/bentopdf dvystrcil/cloudflare dvystrcil/coder dvystrcil/filebrowser-quantum
  dvystrcil/glance dvystrcil/homepage dvystrcil/immich dvystrcil/infisical
  dvystrcil/invidious dvystrcil/jellyfin dvystrcil/language-tool dvystrcil/mealie
  dvystrcil/n8n-workflow dvystrcil/open-webui dvystrcil/searxng dvystrcil/searxng-mcp
  dvystrcil/tailscale dvystrcil/tinysearch-mcp
  dvystrcil/trilium-notes dvystrcil/tuber dvystrcil/wallos dvystrcil/collabora
)
# Tests: IU_WRITEBACK_REPOS_OVERRIDE='o/r o/s' replaces the list (set but empty = no CD repos).
if [ -n "${IU_WRITEBACK_REPOS_OVERRIDE+set}" ]; then
  read -ra IU_WRITEBACK_REPOS <<<"$IU_WRITEBACK_REPOS_OVERRIDE"
fi

# is_iu_writeback_repo <owner/repo>: exact match against IU_WRITEBACK_REPOS.
is_iu_writeback_repo() {
  local r
  for r in "${IU_WRITEBACK_REPOS[@]}"; do [ "$r" = "$1" ] && return 0; done
  return 1
}

# unexemptable_apps <owner/repo>: listed ids GitHub won't take as a bypass.
unexemptable_apps() {
  direct_push_apps "$1" | jq -r --argjson gha "$GHA_INTEGRATION_ID" '[.[] | select(. == $gha)] | join(" ")'
}

# direct_push_apps <owner/repo>: JSON array of App ids, sorted.
direct_push_apps() {
  # shellcheck disable=SC2086
  printf '%s\n' ${DIRECT_PUSH_APPS[$1]:-} | jq -sc 'map(tonumber) | sort'
}

# derive_required_checks <owner/repo>: JSON array of check names the GitHub
# Actions App reported on EVERY one of the last $SOLO_CHECKS_SAMPLE merged PRs.
# A path-filtered workflow that skipped some PR is NOT in it: requiring it
# would leave every PR that doesn't touch its paths waiting forever. With fewer
# than $SOLO_CHECKS_MIN_PRS merged PRs there is no evidence of what always
# runs, so: []. Fails (non-zero) if the API does.
derive_required_checks() {
  local repo="$1" shas sha names acc="" n=0
  shas=$(gh api "repos/$repo/pulls?state=closed&per_page=100" \
           --jq "[.[] | select(.merged_at)][:$SOLO_CHECKS_SAMPLE] | .[].head.sha") || return 1
  for sha in $shas; do
    names=$(gh api "repos/$repo/commits/$sha/check-runs?per_page=100" \
              --jq "[.check_runs[] | select(.app.id==$GHA_INTEGRATION_ID) | .name] | unique") || return 1
    if [ -z "$acc" ]; then acc="$names"
    else acc=$(jq -nc --argjson a "$acc" --argjson b "$names" '$a - ($a - $b)'); fi
    n=$((n + 1))
  done
  if [ "$n" -lt "$SOLO_CHECKS_MIN_PRS" ] || [ -z "$acc" ]; then echo '[]'; return 0; fi
  echo "$acc" | jq -c 'sort'
}

# pinned_checks <owner/repo>: JSON array of its PINNED_CHECKS, sorted.
pinned_checks() {
  jq -nc --arg s "${PINNED_CHECKS[$1]:-}" '$s | split(";") | map(select(length > 0)) | sort'
}

# required_checks <owner/repo>: derived checks minus the
# path-filtered ones, plus the pinned ones; sorted, unique.
required_checks() {
  local derived
  derived=$(derive_required_checks "$1") || return 1
  jq -nc --argjson a "$derived" --argjson b "$(pinned_checks "$1")" \
    --arg f "${PATH_FILTERED_CHECKS[$1]:-}" '$a - ($f | split(";")) + $b | unique'
}

# solo_ruleset_payload <bypass-app-ids-json> <required-check-names-json>
solo_ruleset_payload() {
  jq -nc --arg name "$SOLO_RULESET_NAME" --argjson apps "$1" --argjson checks "$2" \
    --argjson gha "$GHA_INTEGRATION_ID" '{
      name: $name,
      target: "branch",
      enforcement: "active",
      bypass_actors: [$apps[] | {actor_id: ., actor_type: "Integration", bypass_mode: "always"}],
      conditions: {ref_name: {include: ["~DEFAULT_BRANCH"], exclude: []}},
      rules: ([
        {type: "deletion"},
        {type: "non_fast_forward"},
        {type: "pull_request", parameters: {
          required_approving_review_count: 0,
          dismiss_stale_reviews_on_push: false,
          require_code_owner_review: false,
          require_last_push_approval: false,
          required_review_thread_resolution: false,
          allowed_merge_methods: ["squash", "rebase"]
        }}
      ] + (if ($checks | length) > 0 then [
        {type: "required_status_checks", parameters: {
          strict_required_status_checks_policy: false,
          do_not_enforce_on_create: false,
          required_status_checks: [$checks[] | {context: ., integration_id: $gha}]
        }}
      ] else [] end))
    }'
}

---
name: "Repo Protections"
description: "Standard repo hygiene for new GitHub repos — MIT license, branch protection on main, squash/rebase only, CODEOWNERS only where a rule requires code-owner review."
tags: ["github", "gitops", "repo-hygiene", "license", "branch-protection"]
scope: "complex"
---

# Repo Protections

Apply the canonical settings whenever a new public repo is created or any
public repo is found lacking them. **Not optional once a repo is public.**

## The convention

### License
- **MIT** for original repos, copyright `Copyright (c) <YEAR> Daniel Vystrcil`
- File at repo root, named `LICENSE` (no extension)
- In README, link the word "MIT" to `LICENSE` (`[MIT](LICENSE)`)
- **Forks of a third-party upstream keep upstream's license + default
  branch, and get no `CODEOWNERS`** — skip those three; apply the rest
  (merge mode, branch protection) as normal, since those govern review in
  our fork. CODEOWNERS is our governance written into someone else's
  tree, and a non-upstream file is friction on every merge from upstream.
  With no CODEOWNERS present, `require_code_owner_reviews` is vacuous and
  the 1-approval rule still holds. "Third-party" = the parent's owner is
  not us; a fork of one of our own repos is not exempt.
- **Dual license for prose-heavy repos:** MIT for code + CC-BY-4.0 for
  docs. Either as umbrella `LICENSE` + sibling `LICENSE-docs.md`
  (e.g. `model-testing`), or as separate `LICENSE-CODE.md` + `LICENSE-DOCS.md`
  (e.g. `claude-personal-config`). `audit.sh` accepts NOASSERTION when a
  sibling `LICENSE-{docs,DOCS,CODE,prose}.md` is present — intentional, not drift.
- **Deliberately non-MIT** (a recorded owner decision): listed in
  `LICENSE_EXCEPTIONS` in `bin/audit.sh`, which then wants exactly that
  license. Today: `vt350` = GPL-3.0 (vt350#130); `fc-convert` = GPL-3.0 (fc-viewer#44); `fc-print-preflight` = GPL-3.0 (homelab#3150); `quality-first-slicer` =
  NONE (deliberately no license yet: LICENSE must be absent until its
  licensing review picks one).
- **Private repos:** a missing or non-MIT LICENSE, or a missing README, is
  printed as a `·` note, not a ✗ (owner decision 2026-11-11). Public repos
  must have both.

### Required files
| File | Location | Reason |
|---|---|---|
| `LICENSE` | repo root | MIT, public repos must have one |
| `README.md` | repo root | Intent + install/use (required on public repos) |
| `.github/CODEOWNERS` | `.github/` | Only where a rule requires code-owner review (classic protection). Elsewhere it must be absent: since GitHub Pro it auto-requests the owner's review on every PR, bot PRs included, while gating nothing |

### Default branch — always `main`, never `master`.

### Repo-level settings
| Setting | Value |
|---|---|
| `allow_merge_commit` | **false** |
| `allow_squash_merge` | true |
| `allow_rebase_merge` | true |
| `allow_auto_merge` | false |
| `delete_branch_on_merge` | true |
| `has_issues` | true |

### Writers: the owner only
Every Ruleset here requires **0 approvals**, so anyone with write access can
merge their own PR -- on `homelab` or `argocd-projects`, straight to
production. The owner removed every outside collaborator on 2026-11-11
(4 accounts across 5 repos). `audit.sh` keeps it that way: `writers` must read
`owner only`. It flags any non-owner collaborator with push and any pending
invite for write or above; read/triage access passes, and an API error is a
✗, not a pass. To give someone access again, they need a review rule that
binds them (approvals > 0 with an owner bypass), not just a collaborator
seat.

### Branch protection on `main` (FORKS only)
| Rule | Value |
|---|---|
| `required_approving_review_count` | 1 |
| `dismiss_stale_reviews` | true |
| `require_code_owner_reviews` | true |
| `allow_force_pushes` | false |
| `allow_deletions` | false |
| `enforce_admins` | false |

> Private repos are in scope: the account is on **GitHub Pro since
> 2026-11-10**. A `403 Upgrade to GitHub Pro` used to be reported as "n/a";
> `apply.sh` and `audit.sh` now fail on it (it means Pro lapsed), and
> `audit.sh --all` covers private repos too.
>
> `enforce_admins: false` exempts admins — and every agent using the owner's
> credential — from all rules, direct pushes included.

### Non-CD repos (private and public, not forks) use the solo Ruleset
Forks keep classic protection: a no-bypass Ruleset blocks "Sync fork".
`apply.sh` gives every other non-CD repo a Ruleset named
`main-protection` (the `homelab` pattern): PR required, 0 approvals, squash +
rebase, no deletion/force-push, **no bypass actors**, and required checks =
the GitHub Actions checks present on **every** one of the last 30 merged PRs
(none if fewer than 5 merged PRs or no CI). It strips any classic protection.
`--dry-run` prints the plan and writes nothing.

A bot that pushes straight to `main` (a collector, an autosync) would be
rejected with `GH013`: its App id goes in `DIRECT_PUSH_APPS` in
`bin/solo-ruleset.sh` and becomes the repo's only bypass (on a repo IU also
writes to, it sits beside the IU App: open-webui, n8n-workflow). Never the GitHub
Actions App (15368): GitHub rejects it as a bypass on a user-owned repo, so a
workflow pushing with `GITHUB_TOKEN` must push as an App instead. `audit.sh` checks
the Ruleset is active, 0 approvals, no admin bypass, bypass Apps exactly as
listed, no classic protection. Hand-made Rulesets under another name are left
alone, but classic protection beside one is still flagged.

### CD repos use Rulesets with IU bypass

Repos that argocd-image-updater pushes to (listed in `IU_WRITEBACK_REPOS` in `repo-protections/bin/solo-ruleset.sh`; NOT detected by an `image-updater/` directory, which was wrong both ways — `repo-protections/bin/iu-targets.sh` diffs the list against the live ImageUpdater CRs, run it after adding or removing one) use a GitHub **Ruleset** named `main-protection-with-iu-bypass` instead of classic Branch Protection. The Ruleset requires a PR (0 approvals) + no-force-push + no-deletion, and has **exactly one** bypass actor: the IU GitHub App, so it can `git push origin main` directly. No admin bypass and no CICD bypass (owner decision 2026-11-10): with 0 approvals the owner merges normally, and an admin bypass would let the owner's credential — every agent session — push straight to `main`.

`apply.sh` creates/updates the Ruleset on CD repos (default IU app id `378815`; override with `IU_APP_ID` env var). `audit.sh` checks the Ruleset (canonical name or any Ruleset listing the IU App) is active, has the IU App, requires 0 approvals, has no admin/CICD bypass, and that classic Branch Protection is absent.

**Conversion case:** if a non-CD repo later becomes a CD repo (it is added to `IU_WRITEBACK_REPOS` after `apply.sh` had already installed classic Branch Protection), the next `apply.sh` run also strips the stale classic protection. Without that, classic + Ruleset enforce in parallel and IU's push fails with `GH006` even though the bypass is correct. Burned 2026-05-29 on tor-character-mcp and tor-dice.

Convention established 2026-05-26 (homelab#238). Conversion handling added 2026-05-29.

## Tooling

Canonical scripts live in `~/Code/skills/repo-protections/bin/`:

```bash
# Check drift for one repo or every non-archived repo (public + private):
~/Code/skills/repo-protections/bin/audit.sh dvystrcil/<repo>
~/Code/skills/repo-protections/bin/audit.sh --all

# Apply canonical settings + branch protection:
~/Code/skills/repo-protections/bin/apply.sh dvystrcil/<repo>

# If this repo's CI uses Infisical (Infisical/secrets-action), onboard it
# to keyless (OIDC) CI before the first merge to main:
gh workflow run onboard-ci-repo.yaml --repo dvystrcil/homelab -f repo=<repo>
```

The audit script flags drift without changing anything. The apply script
and the onboard-ci-repo workflow are idempotent — safe to re-run.

Onboarding closes a recurring gap: a new repo's CI silently failed for
days because its Infisical auth wasn't set up at creation time. Since
homelab#427, CI reaches Infisical by OIDC with no stored GitHub secret.
homelab's `onboard-ci-repo` workflow creates the repo's `ci-<repo>`
identity, sets the repo variable `INFISICAL_IDENTITY_ID`, and opens a PR
converting its Infisical steps to `method: oidc`; merge that PR. Do not
set `INFISICAL_CLIENT_ID`/`INFISICAL_CLIENT_SECRET` repo secrets: that
path, and the bootstrap script that set it, are retired
(skills#143).

## When to apply

- Immediately after `gh repo create` with `--public`
- When a public repo is noticed without protections
- Before flipping a repo private → public
- During a periodic `--all` audit

## CodeQL

`apply.sh` turns on CodeQL for public, non-fork repos, and `audit.sh` checks
that it is on and has scanned at least once.

## What it does NOT do

- Does not commit `LICENSE` / `CODEOWNERS` for you — those are local file
  decisions; the audit flags missing ones and the operator commits them.
- Does not enable Dependabot, secret scanning, or required CI status checks.
  Add those when the repo has CI worth gating on.

## Provenance

Conventions extracted from the two best-protected public repos in the org
(`dvystrcil/model-testing`, `dvystrcil/open-terminal-docker`) on 2026-05-18.
Skill created because `dvystrcil/dp-wake` was pushed without protections.

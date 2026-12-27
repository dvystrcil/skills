---
name: git-workflow
description: "Strict GitOps workflow for every repo change. Use whenever you're asked to fix something in a repo and commit it, even a one-line fix to a README, doc or config: fetch origin first (the fix may already be upstream), branch, rebase, test, push branch, open a PR. NEVER commit or push to main directly; never merge your own PR unless the user explicitly tells you to. Load it BEFORE editing a file you will commit, and before any git commit, push, or PR operation."
---

# Git Workflow

## Strict rules — no exceptions

0. **Before reading or editing ANYTHING in a repo, run `git fetch && git branch --show-current && git status --short`.** Not just before committing — before the *first* file read that will inform an edit. A stale local checkout produces confidently-wrong edits: reading a file before pulling shows you what used to be missing, not what's actually missing now (2026-08-09, a batch of 8 "fix" PRs turned into 7 no-ops because 7 of the 8 repos already had the fix and stale reads didn't show it). If you're resuming work on a branch whose PR already merged, don't keep committing to it — `git log --oneline -1 HEAD` vs `-1 origin/main` after a fetch tells you immediately; a squash-merge means your branch's own commit hash is never an ancestor of what actually landed, so build the next change from a fresh branch off `origin/main`, not on top of the old one.
1. **Never commit to or push `main` directly.** Always create a descriptive branch (`feature/...` or `fix/...`) first. Check `git branch --show-current` before committing — if it says `main`, branch NOW. **After creating a branch with `git branch <name>`, you are still on the old branch** — that command doesn't switch. Always follow it with `git checkout <name>` and confirm via `git branch --show-current` before your next commit or `gh pr create`; `gh pr create` silently uses whatever branch you're actually standing on, not the one you meant to.
2. **Rebase before committing**: sync with `origin/main` to avoid conflicts.
3. **Test before committing**: verify the change works. Include test files where applicable.
4. **Commit with a clear message**, then push the **branch** (never `git push origin main`).
5. **Always create a PR, and open it as a draft** (`gh pr create --draft`). It stays a draft while you are still pushing to it. A draft can't be merged by mistake: on 2026-11-16 (vt350#199) the user merged a PR whose checks were green while a follow-up commit was still being written, and that commit had to move to a new branch. The PR body covers:
   - What was built/changed and why
   - How to test it
   - Dependencies/configuration notes
   - Known limitations or follow-up work
6. **Wait for PR checks after creating any PR**: `gh pr checks <url> --watch --fail-fast`. A red check gets fixed on the same branch before you report done. **Judge by the exit code** (0 all passed, 1 a check failed, 8 still pending), and **never pipe the output into `tail`/`head`/`grep`**: the rows aren't in status order, so a filter can cut off the failing ones (vt350#156, 2026-11-14: `| tail -5` showed five passes and hid two failures, and "all green" was reported). To read the list: `gh pr checks <url> --watch >/dev/null; gh pr checks <url>`, and read every row. A `pr-checks-pipe-guard.sh` hook asks before the piped form (homelab#2247). "No checks reported" passes — **but check first whether that's a real gap or just miswired coverage**, in this order:
   - **First, look for an existing check that's close but not covering this path/file type**, and widen or fix *that one* rather than bolting on a new, possibly-redundant workflow. `.github/workflows/*.yml` may already run the exact validation needed (a test suite via `unittest`/`pytest discover`, a schema linter, a build check) but simply not be path-triggered for what you just touched — this is a more common gap than "no CI exists at all" (`dvystrcil/skills#39`: `test_skill_schema.py` already linted every `claude/*/SKILL.md`, the workflow just never triggered on that path).
   - **Only if nothing adjacent exists**, add a new one. For a kustomize-based deploy repo with no manifest validation at all, that's `.github/workflows/validate.yaml` using the shared `dvystrcil/kustomize-validate-action@v1` (the pattern on `mealie`/`reloader`/`home-assistant`/etc.).
   - Either way, do it in the *same* PR — don't leave the gap for a follow-up. Test locally with `act` first; a self-hosted runner label (not `ubuntu-latest`) needs `-P <label>=ghcr.io/catthehacker/ubuntu:act-latest` or `act` just skips with "unsupported platform" instead of testing anything.
7. **Never merge your own PR unless the user explicitly tells you to.** When the work is finished (nothing more to push, every check green per rule 6), mark it ready with `gh pr ready <url>` and tell the user it's ready for review. Then await their review and approval. Need to change a PR after marking it ready? Put it back first: `gh pr ready <url> --undo`.
   - **Permission** means the user names the PR or says "merge" about PRs you have already shown them. It covers only those PRs, and it never covers a PR created after it: report the new one and wait.
   - **Pointing at a list is not permission.** If the user answers your to-do list with "do 2 and 3" and an item involves a merge, do what does not depend on it, then ask, naming each PR. On 2026-12-27 a session took that reply as approval and merged five PRs, one of them created after the reply. In your own lists, say who does each merge ("you merge X").
   - **When you do merge**, check that every check is green, and pin the commit you reviewed: `gh pr merge <url> --squash --match-head-commit <sha>`. Then follow rule 9.
8. **Never `git push --force`** on any shared branch.
9. **After a merge, verify what actually landed** — `gh pr view <n> --json files,commits` (or diff against `main`) — before treating the PR as fully done, especially if you pushed follow-up commits after the PR was first opened. A squash-merge clicked from a stale, already-open browser tab can silently pin to an old `headRefOid` and merge only the first commit, dropping everything pushed afterward even though it's still visible on the branch (home-assistant#4, 2026-07-23 — the "CI check never registered" mystery was actually this: the check was never in what merged).

## Why this is absolute here

Most deploy repos in this homelab are watched by ArgoCD **auto-sync**: a push to `main` IS a production deployment, usually within ~3 minutes. There is no staging buffer. A direct-to-main push on 2026-07-15 deployed a mangled `values.yaml` to the monitoring stack and silently deleted live Grafana config (homelab#460).

## Editing YAML files (the incident's second half)

- **Never round-trip a YAML file through a parser** (`python yaml.load/dump`, `yq -i`) to make a small edit — it destroys comments, quoting, and anchors across the whole file. Make targeted text edits to the specific lines only.
- Before committing, check your diff: **if it deletes more lines than you intended to change, STOP** — do not commit it.

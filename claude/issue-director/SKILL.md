---
name: issue-director
description: "Pick several open GitHub issues and see them through to ready PRs by sending each to its own background agent (one worktree per issue, made in the target repo) while you act as director: triage, brief, review, send fixes back, report. Use when the user asks to work through a batch of issues in parallel, to 'farm out' or 'fan out' issues to agents, or to direct several Claudes at once. Start it from ~/Code so every repo is in reach."
---

# Issue director

You stay the director. Background agents do the work, one issue each. The owner
approves the shortlist, you review every result, and the owner merges.

## Scope

- Every repo the owner has on GitHub, unless they name a narrower set ("only X and
  Y", "everything except Z"). Find issues on GitHub, not by walking `~/Code`. Some
  folders there are clones of other people's projects (FreeCAD, TinySearch), so
  they would pull in upstream issues. Others are extra worktrees of the same repo
  (`homelab-wt-*`, `vt350-*`). And some repos that have issues aren't cloned at
  all.
- **Leave out work that can't run side by side.** Example: vt350 model passes form
  a chain (`lite-N` → `lite-(N+1)`) stored outside git, so worktrees can't isolate
  them.
- **Leave out issues that are waiting** on a date, a measurement window, a
  scheduled maintenance, or the owner's input. Check memory and the issue's last
  comments for this. If you're unsure about one, ask.

## Phase 1: triage (no agents yet)

1. List the open issues with one search across the owner's repos:
   `gh search issues --owner <owner> --state open --archived=false --limit 500 --json repository,number,title,labels,author,updatedAt`.
   Leave out bot-authored issues (`author.is_bot`, or the `automated`,
   `dashboard` or `dependency-dashboard` labels) before you count or
   shortlist. **Get counts from homelab's `bin/open-issues.py`**, which splits
   work, bot, renovate and archived issues and checks each count against the
   search API's total. On 2026-11-27 the raw search said 481 open issues; 298
   were work. 15 were in archived repos, which can't be closed and stay in
   every count, and 119 were Renovate Dependency Dashboards.
   Then filter it down to the repos in scope. Check first how many there are per
   repo: homelab alone can hold 100+, so read titles and labels to shortlist
   before you open any issue in full.
   **Check each candidate isn't already done.** A merged PR that said
   `For #N` or `Refs #N` leaves its issue open. On 2026-11-18, 2 of 11 approved
   issues (homelab#2062, #2074) had already been fixed that way, and their
   agents spent a slot finding out. Search
   `gh pr list -R <owner>/<repo> --state merged --search "<N> in:body"` and read
   the last comments. A done one is yours to verify and close, not an agent's.
   **That search covers one repo; the fix may have landed in another.** On
   2026-11-29, homelab#2406 slice A was already done by n8n-workflow#394, and
   open-webui#285 by #288, whose search hit sat in a result file the director
   never read because its digest was truncated. Also run
   `gh search prs --owner <owner> "<repo>#<N>"` and
   `gh search prs --owner <owner> "<repo>/issues/<N>"`, and read every hit.
   **Run each AC's Verify command, or at least check it exists, at triage.**
   Drafted Verify lines name things that don't exist, or check the wrong
   thing. In the 2026-11-29 run, 3 of 10 did: a `--dry-run` CLI the module
   never had (n8n-workflow#429), a homelab unit-test path cited in
   n8n-workflow (#428), and `/proc/self` plus a root `cat` standing in for
   the server's groups and the file API (open-terminal-docker#129). Edit
   the body before you brief (keep the goal, replace the check), so the
   agent isn't graded against a command that can't run.
   **When an AC sets a field to a value, grep the repo's tests for that field
   before you brief.** A guard may forbid the value on purpose. On
   2026-12-04 n8n-workflow#440 asked for `saveDataSuccessExecution: "all"`.
   The director rewrote its Verify lines at triage but never searched
   `tests/`, where `test_no_token_in_execution_data.js` forbids exactly that
   (a GitHub token would land unencrypted in Postgres, homelab#1227). The
   agent hit the red test, and the issue went back to the owner, who chose a
   different fix. A grep such as `git grep -n saveDataSuccessExecution tests/`
   at triage would have caught it before an agent slot was spent.
   **When a change makes serial work run concurrently, ask in the brief what
   relied on the serial order.** Examples are a cap, a counter, dedupe, or
   load on a shared backend. n8n-workflow#444 turned off waiting on a
   sub-workflow, so per-finding runs overlapped. Whether the #432
   new-issue cap could race only came up at review and needed a second
   round with the agent. (It couldn't: the cap is decided by rank.)
   **Read the body for start conditions, not only the last comments.** Grep it
   for `not start before`, `after 20`, `once`, `wait`. On 2026-11-19
   homelab#2255 said "Do not start before 2026-11-21" in its second paragraph.
   The director checked only comments, briefed it, and got a provisional PR
   that has to sit as a draft until the date.
   **Check where the work belongs, not just where the issue is filed.** A
   model comparison, replay or eval (models × inputs → scores) goes in
   `dvystrcil/model-testing` as a payload group run by `run_benchmark.py`.
   Grep its `benchmarks/payloads/` for the role before you brief. On
   2026-11-19, n8n-workflow#348 was briefed into n8n-workflow and built a
   second harness (n8n-workflow#398, closed unmerged). model-testing already had
   a payload for that node. Before moving data from a private repo or issue into
   another repo, check `gh repo view --json visibility`. model-testing is
   public, so the re-homed fixtures had to be redacted first (model-testing#174).
2. Propose up to 10 candidates. Give each one:
   - `repo#num` and a one-line goal
   - a size (S, M or L)
   - what "done" means (its acceptance criteria)
   - **parallel** or **collides with X** (same files, same service, or a merge
     order that matters)
3. **Size every candidate so one agent can finish it in one session.** An agent
   that runs long gets its context summarized, and after that it loses earlier
   decisions and redoes work. So:
   - S and M issues each go to one agent, in one PR.
   - Split every L issue, and every issue that would need more than one PR, into
     slices before you brief anyone. Each slice gets its own agent and PR, and
     the slices run one after another in merge order. Show the slices in the
     shortlist.
   - If an issue can't be split cleanly (it's unclear, design-heavy, or needs the
     owner throughout), leave it out of the run and say why. It suits a dedicated
     session better.
4. Flag every candidate that touches live infrastructure (cluster, ArgoCD,
   secrets, DNS). Its brief needs a `change-validation` plan, not just a PR. If the
   owner asked for code and docs only, leave those issues out instead.
5. **Stop and show the shortlist.** Nothing launches until the owner approves or
   trims it.

## Phase 2: fan out

- Run **3 to 5 agents at a time**, in the background, one issue each. When one
  finishes, start the next issue in the queue.
- **Don't use `isolation: "worktree"` when the session starts in `~/Code`.** It
  makes the worktree from the session's own repo, and `~/Code` isn't a repo. Each
  agent makes its own worktree in the target repo instead. Put these steps in
  every brief:
  1. If `~/Code/<repo>` doesn't exist, clone it there
     (`gh repo clone <owner>/<repo> ~/Code/<repo>`).
  2. `git -C ~/Code/<repo> fetch origin`, then
     `git -C ~/Code/<repo> worktree add ~/Code/<repo>-wt-<issue> -b <branch> origin/<default-branch>`.
  3. Work only inside `~/Code/<repo>-wt-<issue>`. Never change the main checkout,
     which may hold the owner's uncommitted work.
- **Base the branch on the branch that ships, which may not be the default.**
  Before you brief, find what the deploy builds from. For `tinywebui-fork` it is
  `FORK_BRANCH` in `dvystrcil/tinywebui-fork-docker`'s `fork.env`
  (`feat/model-mcp-servers`), not `main`. Put that branch in step 2 and in
  `gh pr create --base`. On 2026-12-13 two PRs (tinywebui-fork#52, #55) were
  briefed off `main`, merged green, and shipped nothing. #52 needed a port PR
  (#56) with conflict resolution before it could be released.
- Remove each worktree yourself, as director, once its PR is merged or closed
  (`git -C ~/Code/<repo> worktree remove …`, then delete the local branch).
- Two agents must never share a repo's worktree. Agents in the same repo each get
  their own.
- Run colliding issues one after another, in merge order.
- Every brief must stand on its own. Agents start cold and know nothing from this
  conversation. Each brief contains:
  - the issue URL and its acceptance criteria. **When the issue defines the
    slice (items C1…Cn), copy every item from the body; don't summarize from a
    `grep -A` excerpt.** On 2026-11-19 a truncated grep dropped C4 and D4 from
    quality-first-slicer#55's briefs, which cost one send-back and one extra
    agent. Also tell the agent "the issue's item list is authoritative".
  - on a **public** repo (`gh repo view --json visibility`): never paste the
    owner's memory, transcripts or private-repo content into a PR body or
    commit. Use a synthetic sample. On 2026-11-19 skills#179's body showed
    three real memory-index lines. They were edited out, but GitHub keeps the
    edit history.
  - which files and areas are in scope, and which are off limits
  - the files you expect it to change. This is its scope limit (see the rules).
  - the rules below, copied in, not referenced
  - **the target repo's required PR gates**, read from its
    `.github/workflows/` before you brief, not discovered by red CI. On
    2026-11-18 five of eight homelab PRs failed checks no brief mentioned:
    `reproduced-on-main.yaml` (the PR body needs a `## Reproduced on main`
    section, or `n/a: <reason>`; it re-runs on a body edit), and for a new
    `bin/` audit, `audit check denominators` (a `checked=N` completion marker),
    `Self-Test Audit` (a `self_test()` called from `main()`) and
    `lint-pr-test-coverage` (a workflow that runs the new test). Each cost a
    send-back round trip. On 2026-11-19 the director skipped this step, and the
    same two gates failed again on three PRs.
  - **for a new homelab `bin/*.py`: its tests must call `main()` in-process**,
    not only through `subprocess`. `Mutation Score Ratchet / sweep` finds covered
    lines with an in-process trace. A subprocess-only test covers nothing, and the
    check fails with `could not run (1): bin/<script>.py`. Have the agent run
    `python3 bin/mutate.py --script bin/<script>.py --testmod bin.tests.test_<script>`
    before it pushes. On 2026-12-27 this failed three PRs (homelab#3259, #3260,
    #3269). `sweep` is the last check to run, so each failure took hours to show.
  - for a body-only fix: after `gh pr edit`, **don't `gh run rerun` the failed
    body check.** The edit already fires a fresh `edited` run. A re-run replays
    the old event with the old body, and the workflow's concurrency group
    cancels the fresh run in its favour. On 2026-11-19 that kept three homelab
    PRs red after their bodies were fixed.
  - when the work is an audit or a "does X happen?" question, that "no
    finding" is a full answer: comment the evidence and stop, no PR. Three of
    eleven issues in that run (n8n-workflow#361, homelab#2241, and #2327's
    zero removal candidates) ended that way
  - **its own scratch directory** (`<scratchpad>/<repo>-<issue>/`) for PR bodies
    and temp files, never the shared scratchpad root. Agents spawned from one
    session share that scratchpad. On 2026-11-19 one agent's `pr-body.md` was
    overwritten by another agent's text, and n8n-workflow#393 briefly carried
    the wrong description. Generic names like `pr-body.md` collide; a per-agent
    folder can't.
  - any new endpoint reachable from the internet needs auth, named in the
    brief. On 2026-11-19 an agent added an unauthenticated n8n webhook (its
    path skips Cloudflare Access), and it had to be sent back for header auth.
  - any workflow that reads Infisical fetches **one named secret per step**
    (`secret-name:`, homelab#2552). Without it, `Infisical/secrets-action`
    exports the whole prod store into the job's environment. On 2026-11-27
    both agents that added a workflow (homelab#2606, llm-wiki#70) left it out
    and were sent back. Copying a sibling workflow doesn't protect against
    this, because most homelab workflows still fetch the whole store
    (homelab#2608).
  - what to report at the end

### Rules every agent follows

- Load `git-workflow`. Work on a branch, open a **draft** PR, never push to main,
  never merge.
- Follow the repo's `AGENTS.md` / `CLAUDE.md` and the skills that apply
  (`homelab-secrets` / `secrets-hygiene`, `change-validation`, `tdd`, …).
- Change the live cluster only through GitOps. Take no destructive actions.
- When a judgment call blocks the work, stop and report the question. Don't guess.
- **Stay within the scope limit.** If the work grows well beyond the files the
  brief expects, or your context has been summarized once, stop: commit what you
  have, push it to the draft PR, and report what's left. Don't push on. Work
  that's pushed survives a lost context.
- Commit and push at each working step, not only at the end.
- Run the checks you can run locally (tests, linters, `act`) **before** you push.
  That includes the repo's own gates, which the director copies into the brief.
  Two that failed agents' first push on 2026-11-18: homelab's PR-body check needs
  a `## Reproduced on main` section (the command and its output, or
  `n/a: <reason>`), and n8n-workflow's coverage gate has a 99% line floor that
  counts only tests that import the lib directly. A test that runs the copy
  inlined in a workflow node doesn't count.
- **Don't wait on CI.** Your job ends when the work is pushed and the draft PR is
  open. Report and finish. Never poll `gh pr checks` or watch a run: the
  director watches CI, and if a check fails it sends the failure back to you to
  fix.
- Keep the final report to five lines or fewer: PR URL, what changed, tests and
  their results, open questions. Put the details in the PR description, not the
  report.

## Phase 3: direct

- As each result arrives, review the diff (`/code-review`).
- **Before you roll a proven pattern out to more repos, check what the artifact
  carries out of the build**, not just whether the build did the right thing.
  On 2026-11-19 (homelab#1981) the apt snapshot pin was proven in-cluster and
  copied to 5 image repos. Every image shipped the CI-only cache URL in its apt
  sources, so runtime `apt-get` would have used the CI cache, and outside the
  cluster it wouldn't resolve. Every test checked the build's fetches, none
  checked the final image. The open-terminal agent caught it only because its
  image runs apt at runtime and the template's (mealie) never did. Two rules
  follow:
  - A build-time setting needs a **final-artifact assertion** in its test
    (here: the shipped image's sources have no cache or snapshot line).
  - A "copy this template exactly" brief also asks the agent to report how this
    repo's *use* differs from the template's. That difference is where the
    template's own flaw shows up.
  When one agent's report exposes a flaw shared by the others, send the fix to
  every agent still running, put already-ready PRs back to draft
  (`gh pr ready --undo`), and open a follow-up for anything already merged.
- **Watch CI yourself, without polling.** Run the bundled script in a background
  shell. Pass it one PR or several:

  ```
  ~/.claude/skills/issue-director/bin/wait-pr-checks.sh OWNER/REPO#N [OWNER/REPO#N ...]
  ```

  It waits for each PR's checks to register, then blocks until they finish. Then
  it prints every row and a `== OWNER/REPO#N rc=<code> PASS|FAIL|TIMEOUT`
  verdict line, and exits 0
  only if every PR passed. It costs nothing while it waits, and you're notified
  when it exits. You don't need to re-run it after a push: it keeps waiting
  while checks are pending or not yet created, and judges the newest head. Exit
  1 is a failed check, or "no checks registered". Exit 8 (`TIMEOUT`) is not a
  failure: the checks were unfinished after `WAIT_PR_CHECKS_LIMIT` seconds
  (default 3600). **For homelab, set it to 14000**: each PR starts about 30 checks
  on at most 4 runners, so several PRs at once queue for hours. On 2026-12-27
  the default ran out on five of the six homelab PRs.
- Don't write your own wait loop around `gh pr checks`. Piping it into
  `wc`/`tail`/`grep` trips the pr-checks-pipe-guard hook, which costs the owner a
  prompt, and can hide failing rows. Don't leave CI to the agents either: an
  agent that waits on CI spends tokens on every check and stays open the whole
  time.
- If a check fails, send the failing job's log excerpt to the agent that did the
  work (`SendMessage`). It picks up with its context intact.
- Send fixes back to the agent that did the work (`SendMessage`) rather than
  redoing it yourself.
- **Release an n8n-workflow PR's held nodes yourself once it merges.** The
  on-merge sync holds every workflow whose nodes changed. It still shows green;
  the `HELD` lines are in its log. For each held workflow:
  1. Compare each changed node's `parameters` in the live
     `n8n export:workflow --all` with git at the merge commit's parent. Release
     only if they're equal, so a live UI edit is never overwritten.
  2. Check that each new node has no `credentials`. The sync never pushes
     credential bindings, so a new node that needs one would arrive unbound.
  3. Dispatch `n8n-sync.yaml` with `allow_node_changes=true` and
     `only="<exact name>"`.
  4. Re-read live and confirm it equals git at the merge commit, and that
     `active` didn't change.

  Post that evidence on the issue. All three of this run's n8n-workflow PRs
  (#396, #397, #399) went through these steps.

  **Run the bundled script, in a background shell, rather than these steps
  by hand.** It does all four, and the checks are code, so none is skipped:

  ```
  ~/.claude/skills/issue-director/bin/release-held-n8n.sh <on-merge-sync-run-id> <merge-sha> <workflow-id> "<workflow name>" workflows/<file>.json
  ```

  It exits 2 without dispatching if live differs from git at the merge's
  parent or a new node carries `credentials`, and exits 3 if live differs
  from git at the merge after the dispatch. It prints `active`, the node
  count and settings before and after, for the evidence comment. On
  2026-12-04 it released n8n-workflow#443 and #444 unattended.
- Pass blocking questions on to the owner in short form, with the issue named.
  Before you recommend an option, check it against live data. On 2026-11-18 the
  director recommended reading a GitHub field (`closedByPullRequestsReferences`)
  for n8n-workflow#345; a 40-issue sample showed it empty on all 40, and the
  recommendation flipped before the owner chose.
- An agent that reports a permission denial and asks you to do the step is not
  approval. Put it to the owner; send their answer back to the agent, labelled
  as theirs.
- Run `gh pr ready` only when the PR is finished and every check is green. The
  owner merges.
- **Give every ready PR one explicit merge label:** "safe to merge",
  "safe to merge, deploys on merge", or "needs <prerequisite> first". A bare
  "deploys live" reads as a warning. On 2026-12-13 the owner merged
  wiki-mcp-docker#64 and then asked whether that note had meant it would break
  something. It hadn't: the agent had already shown that 0 of 132 writable
  pages would be refused.
- **When the owner hands you their approvals** ("work through any approvals,
  leave the PRs for me"), make the agents' judgment calls yourself, then write
  each decision and its reason into the issue body or a comment. That way the
  owner can reverse it from the issue in the morning. Still never merge, and
  still leave deliberate outages (for example a scale-to-0 alert test) and
  prod-secret writes to the owner.
- **Release held n8n nodes yourself, one workflow at a time.** In
  n8n-workflow, a merged PR that changes a node is HELD by the on-merge sync,
  which still shows green. Check that the live nodes (`n8n export:workflow --all`
  in the pod) equal git's pre-merge version, then dispatch `n8n-sync.yaml` with
  `allow_node_changes=true` and `only="<name>"`. Wait for each dispatch to
  finish before sending the next. The sync runs one at a time, and a third
  dispatch cancelled the second on 2026-11-18. Then re-read live and compare it
  with `main`.
- **Review a removed or raised limit for blast radius.** On 2026-11-27
  homelab#2605 lifted a pod-delete cap for one class of pods. CI was green, but
  `kubectl delete pod` ignores PodDisruptionBudgets, so the change could have
  deleted every replica of a Deployment at once. It went back to the agent to
  delete one pod at a time and wait for each ReplicaSet to recover. Green tests
  check the logic, not the blast radius.
- **Close recovered bot issues yourself after a live check.** n8n Self-Watch
  reopens an issue when its finding comes back but never closes one when it
  clears. On 2026-11-27, n8n-workflow#325 and #311 were both stale until a
  manual self-watch run (`findings=0`) proved them recovered.
- Close superseded PRs yourself (`gh pr close` with a comment giving the reason).
- Keep one status table (issue, agent, PR, CI, state). Show it when something
  changes, not on every notification.
- When an agent stops at its scope limit, treat what's left as a new slice: brief
  a fresh agent from the PR and its report. Don't keep extending the old one.
- **Keep your own context lean.** Read PR diffs on demand rather than pasting
  them whole. If your session gets long, or has already been summarized, write a
  handoff to memory: the status table, the queue, the open questions, and the
  worktrees that still need removing. A fresh director session can then take over
  from it.

- **After the owner merges, check the target repo's build on `main`.** Steps
  gated on `push` to `main` (publish, post-push image asserts, release) never
  run on the PR, so a green PR can still break `main`. On 2026-11-19
  gpu-batch-docker#41 (Blender 5.2 → 5.3) was green, then the post-push assert's
  literal `^Blender 5\.2\.` failed `build` and skipped the release; fixed in #42.
  `gh run list -R <repo> --branch main --limit 3` after each merge.
- **A PR that needs an owner prerequisite stays a draft until the owner says it's
  done.** Examples: an Infisical key or folder, an n8n credential, a token. Green CI
  doesn't prove the prerequisite exists, and auto-sync deploys on merge. On
  2026-12-01, wiki-mcp#37 was marked ready and merged before the Infisical
  `/wiki-mcp` folder existed. The pod sat in `CreateContainerConfigError` under a
  Recreate strategy, and wiki-mcp was down 3:31–3:53 PM PST. Put the prerequisite
  at the top of the PR body. Ask the owner to confirm it, then run `gh pr ready`.
- **When the owner moves something live by hand, test before the delete.** For
  example, moving secrets between Infisical folders. Order the steps add → you
  prove the new path → then the owner deletes the old one. Get a "done" for each
  numbered step, because a summary like "done and copied" doesn't say which
  steps ran. On 2026-12-02 (homelab#2608) the CICD App pair was copied to
  `/ci/cicd-app` and the root originals deleted, but the import into `/` had
  been skipped. Every workflow reading the pair from `/` failed from 3:00 to
  3:15 PM PST, and the director's test, planned for after the delete, only
  found the outage. Afterwards, search every repo for runs that failed in the
  gap (`gh run list --status failure --created '>=<start>'`) and re-run them.
- **An InfisicalSecret doesn't retry after a 404.** Once the operator gets "not
  found" for a missing folder or key, it stops requeuing. Creating the secret
  later doesn't fix the pod. Force a reconcile with
  `kubectl annotate infisicalsecret <name> -n <ns> reconcile-at="$(date +%s)" --overwrite`,
  then check the Secret exists before you expect the pod to start.
- **A new repo needs its ArgoCD push webhook before its Application PR.**
  argocd-projects' `hooks` check fails for any repo without one (kubernetes-mcp,
  2026-12-01). The owner runs `~/Code/homelab/bin/argocd-webhook.py ensure
  <owner>/<repo>`, because it needs admin on the repo. Ask for that when the repo is
  created, not after CI goes red.
- **Merge the lessons PR promptly.** The installed skill reads `main`. On
  2026-11-19 the second run re-hit two lessons (the `Reproduced on main` gate,
  and re-running a body check) that sat in this file's unmerged draft.

## Wrap-up

- Give a final table: each issue, its PRs, its state, what closes it, and what
  needs the owner's decision.
- **Put the outcome on every issue, not only in this chat.** The chat ends; the
  issue is what you or a future session will read. For each issue in the run:
  - If every acceptance criterion is met, close it (`gh issue close -c …`) with
    links to its PRs.
  - If it stays open (waiting on a live event, a later run, or the owner), post a
    comment: the merged PRs with their merge commits, and a **Left open until:**
    line naming exactly what closes it.
  - A PR that says `Refs #N` or `For #N` doesn't close anything, so this step is
    the only thing that will.
- **Run each PR's after-merge checks yourself, as soon as it merges.** Green CI
  proves what CI tests, not that the thing works live. On 2026-11-19 both
  monitors from homelab#2044 merged green and were broken: the PodMonitor
  scraped zero targets (promtool tests only rule expressions), and the
  external probe got Cloudflare's bot challenge from GitHub-hosted runners.
  Each needed a fix PR (cloudflare#33, homelab#2413).
- **Before you run a merged play or script live, fetch, then prove the merge is
  in your checkout.** Make the run worktree in the same command as a fresh
  `git fetch`. Then run
  `git merge-base --is-ancestor <merge-sha> HEAD && echo INCLUDED || echo MISSING`.
  A bare `&& echo` prints nothing when the merge is missing, and silence is easy
  to misread as success. On 2026-12-13 (ansible#165 AC3) the director built the
  run worktree from an `origin/main` fetched before the merge. The play it ran was the
  old one, `changed=0` on every host. Only the zero gave it away. It was
  harmless because the old play was idempotent, but a non-idempotent play would
  have re-applied old state. Check the play's RECAP against what the PR
  should change before you post evidence.
- **A new MCP tool doesn't reach twui chats until the twui pod restarts.**
  twui re-reads the hints of tools it already knows, but it hands the model a
  new tool only after a reconnect. The homelab deployment sets its MCP servers
  in code (`mcp: (in code)`, `/config` read-only), so the MCP panel can't save
  them, and the "reconnect from the MCP panel" its warning suggests never
  happens. On 2026-12-13 tinyworkbench-mcp-docker#2's live check prompted
  twice: the model, which had never seen the new `grep` tool, called `run` with
  a shell grep instead. Before a chat-based AC check for a new tool:
  1. Get the owner's OK to run
     `kubectl -n tinywebui-fork rollout restart deploy/tinywebui`, then check
     that the startup line `tools: N from M MCP server(s)` shows no errors.
  2. Have the owner test in a **new** chat.
  3. If an approval card appears, read its first word (the tool name) before
     you conclude that the hint failed.
- **Check that each merged PR's description matches its diff.** Compare the
  description with `gh pr diff <n> --name-only`. An agent can give a PR the wrong
  description (in the first run, homelab#2383 carried #2384's text). If one is
  wrong, fix it from the squash commit message.
- Add a short note on how the run went: collisions, what to change next time,
  and **cost**. Put a rough token figure on cost, taken from the agent list (for
  example, "4 agents at ~120–130k tokens each"). If something surprising
  happened, record it in this skill, in the same branch.
- Give times in Pacific (PST/PDT).
- **An AC that needs days of live data gets a scheduled check, not a
  handoff note.** A memory note is passive: nothing reads it on the due date.
  Write a deterministic one-shot script in `~/.claude/scheduled/` (no model,
  `DRY=1` mode, removes its own crontab line), dry-run it on today's data, and
  install it with a `# claude-scheduler:<name>` crontab marker. It ticks only
  what it can prove, posts one comment either way, and leaves judgment ACs to
  the owner. Note the job on the issue. Example:
  `n8n-428-ac2-check.sh` (due 2026-12-07). Before the script counts runs, check
  what the system actually records: n8n-workflow saves no successful
  executions (`saveDataSuccessExecution: none`), so that check counts issues
  the pipeline touched instead.

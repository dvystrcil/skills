---
name: batch-lane
description: Hand long-running, read-only work (FreeCAD runs, vt350 refresh/sweeps, clash checks, Blender renders, cad_replay scoring of a part script plus its Orca slice, anything a session would sit and wait on for minutes) to the cluster batch lane with `homelab/bin/gpu-batch-submit.py` — it returns at once and the result arrives as ONE GitHub comment. Use before running or babysitting such work in the session or on the laptop, and before polling a job.
script: null
args: []
---

# batch-lane

Waiting is the expensive part of a session: every minute spent watching a
FreeCAD sweep or a render costs context, and the laptop does work that
max-01 or the GTX 970 should do. The batch lane takes the work, returns at
once, and posts one comment on an issue when it ends. Decision:
`homelab/architecture/ways-of-working.md` D-038. Pattern and recipes:
`homelab/architecture/n8n-job-chains.md`. Lane design:
`homelab/architecture/gpu-batch-lane.md`.

## Use it when

- the work runs for more than a few minutes, or would need watching;
- it only **reads** its inputs (it writes to its own `out/` only);
- a check can judge it (a log line, outputs that exist, a summary);
- nothing later in this turn needs its answer.

Don't use it for work that writes to a repo or a model file (GUI
model-writing lite-N passes stay on the laptop, homelab#1961 AC9), work
needing a human between steps, or anything quick.

## Commands (run from `~/Code/homelab`)

```bash
# CAD chains (vt350)
bin/gpu-batch-submit.py chain vt350-refresh --model ~/Documents/VT350/vt350-lite-26.FCStd \
    --notify dvystrcil/<repo>#<n>          # derive_stls -> sweep -> print_area (max-01)
bin/gpu-batch-submit.py chain vt350-render --model ~/Documents/VT350/vt350-lite-26.FCStd \
    --extra ~/Documents/VT350/vt350-ebox.FCStd --notify dvystrcil/<repo>#<n>   # export -> Blender
# one Blender render of an export
bin/gpu-batch-submit.py blender --input <export dir> --script <render.py> --notify dvystrcil/<repo>#<n> -- <args>
# ONE read-only vt350 FreeCAD script on max-01 (homelab#2012): committed code at --sha (default HEAD),
# sized per job; several run at once. --gui = under xvfb-run. --marker = the line that means success.
bin/gpu-batch-submit.py freecad --script cad/passes/<pass>.py --input <model.FCStd> [--input ...] \
    --memory 12Gi [--cpu 4] [--gui] [--env NAME=VALUE] [--marker 'verify: 0 problems'] --notify dvystrcil/<repo>#<n>
# ONE FreeCAD part script from ANY repo (default --src ~/Code/cyd-media-remote), vt350 mounted read-only
# at --vt350-sha, then an Orca slice of the STLs it writes, in one Job on max-01 (homelab#2815).
# --overlay-file = an edited copy to run in place of the committed script. --report/--stl are bare
# file names in the script's STAND_OUT. --memory sizes FreeCAD only (default 8Gi; the slice has 4Gi).
bin/gpu-batch-submit.py cad-replay --payload-script cad/kbmount_fc.py [--overlay-file edited.py] \
    --report kbmount-report.txt --stl kbmount-leg.stl --stl kbmount-plate.stl \
    [--src ~/Code/cyd-media-remote --src-sha 19247f1 --vt350-sha 3bb060f --memory 10Gi] --notify dvystrcil/<repo>#<n>

# add --dry-run to see the job dirs and request without starting anything
bin/gpu-batch-submit.py status <chain id or job-id> # read ONCE, later. exit 0 ok, 1 failed, 2 running, 3 refused, 4 none
# status <chain id> takes the id `chain` prints: every step in order, exit = worst step's
```

## Which command

Use `cad-replay` instead of `freecad` when the script is a standalone part
script outside vt350, or an edited copy of one, and you need its STLs
sliced. Use `freecad` for a vt350 pass over a model file.

| The work | Command | Why not the others |
|---|---|---|
| a vt350 pass over a model (`cad/passes/*.py`, `--input *.FCStd`) | `freecad` | — |
| a standalone part script (cyd-media-remote's `cad/*_fc.py`, or an LLM-edited copy of one) that must also **slice** | `cad-replay` | `freecad` points `VT350_REPO` at the script's own repo, has no `--overlay-file`, and never slices |
| render an export | `blender`, or `chain vt350-render` | — |
| refresh/sweep/print-area of a vt350 model | `chain vt350-refresh` | — |

`cad-replay` stages `--payload-script`'s top-level directory of `--src` at
`--src-sha` (siblings such as `cyd_plate.py` come along) and vt350's
`platform/`, `cad/`, `parts/` at `--vt350-sha`. FreeCAD runs as the Job's
init container and always exits 0: a script whose checks fail is a result,
and the slice still runs. The verdict step reads `--report` (FreeCAD
swallows `print()`), prints one `CAD-REPLAY {json}` line, and fails unless
`RESULT OK` and the slice is OK. Template: dvystrcil/gpu-batch#69;
submitter: dvystrcil/homelab#2818.

## Scoring a sweep: model-testing's `cad_replay_score.py`

To score a sweep's cad_replay scripts, don't loop over `cad-replay` by
hand. `benchmarks/cad_replay_score.py` in `~/Code/model-testing` does it
(dvystrcil/model-testing#195), using the same images, parsers and
`scores.jsonl`/`summary.md` as the laptop docker run:

```bash
cd ~/Code/model-testing
python3 benchmarks/cad_replay_score.py sweep_*.jsonl --out /tmp/cadscore --lane submit    # returns at once
python3 benchmarks/cad_replay_score.py sweep_*.jsonl --out /tmp/cadscore --lane collect   # later
```

- `--lane submit` runs `gpu-batch-submit.py cad-replay` once for each distinct
  unscored script, with the script as `--overlay-file` and the payload's
  pinned cyd and vt350 commits. It records the job ids in
  `<out>/lane-jobs.json`, so running submit again doesn't resubmit. It passes
  no `--notify`, so **no comment comes back**. The results are in the job
  dirs on the work share.
- `--lane collect` scores the jobs that have finished. It **exits 2, with
  no summary, while any job is still running**. Run it again in a later
  turn; don't loop on it. A job that died without a `status.json` (for
  example an OOM in the init container) shows as "still running" forever,
  so run `gpu-batch-submit.py status <job>` once to find out why.
- `--lane` scores sweep JSONL only. A `--reference` goes through a one-row
  JSONL or a direct `cad-replay`. `--lane-memory` (default 10Gi) sizes
  FreeCAD.

On the 2026-12-05 printed-part sweep, the lane matched all 24 laptop rows
on `result`, `checks_ok`, `checks_fail` and `slice_ok`.

Prerequisites: the TrueNAS media share mounted at `/mnt/nfs/media`, prod
kubectl rights (they mint the per-run token), and the Infisical login (the
webhook secret). `--help` on each subcommand lists deadlines and options.

An open gpu-batch `deploy:` image PR is no reason to hold work back; the
`gpu-batch-image-merge` skill says when it's OK to merge. Ask for the merge
first only if this work needs the new image.

## After submitting

1. Tell the user the chain/job id and where the comment will land
   (`--notify`), then **end the turn**. Don't loop on `status`, `kubectl get
   jobs`, or `sleep`.
2. The result is the comment on `--notify`. A webhook 202 only means
   "started". The comment says succeeded with outputs, or which step failed
   with its log tail.
3. Read the comment (or `status` once) in a later turn or session.

## When no chain fits

Extend the lane rather than run the work in the session, cheapest first
(recipes in `n8n-job-chains.md`):
1. a new **step** in an existing image (a step builder in
   `bin/gpu-batch-submit.py`);
2. a new **chain** over existing templates (a workflow in `n8n-workflow`,
   imported, not synced; a `CHAINS` entry; a case in the kind e2e test);
3. a new **image + template** (`gpu-batch-docker` stage named
   `gpu-batch-<tool>`, a suspended CronJob in `gpu-batch` sized from a
   measured peak, the template name in the step sub-workflow's allowlist,
   which is a held node edit).

If extending is bigger than the task, say so and let the user choose
between running it once in the session and building the step.

## Traps

- Comparing lane output with a laptop run: compare geometry or summaries,
  not bytes. FreeCAD's tessellation differs by CPU (homelab#1961 AC8).
- Inside a pod `os.cpu_count()` is the node's (max-01: 32). Pin workers
  (`freecad` sets `VT350_WORKERS` from `--cpu`).
- `freecad --memory` is the request AND the limit: size it from the job's
  measured peak (`heavy-run.sh` reports one), not a guess. Too low is
  OOM-killed; too high keeps other runs off max-01.
- `freecad` runs the script as committed at `--sha`, so commit the edit
  first; an uncommitted change never reaches the pod.
- `cad-replay` stages the vt350 tree once per commit, in
  `<share>/cad-replay-trees/vt350-<sha>`. The first submit on a new
  `--vt350-sha` takes ~3 min; later ones take ~2 s. Nothing prunes these
  trees (~130 MB each).
- `cad-replay` also runs only committed code (`--src-sha`, `--vt350-sha`,
  default HEAD). An edit to score goes in `--overlay-file`, not the
  working tree.
- The report's `image` field is empty for chain jobs until
  dvystrcil/gpu-batch#16 is fixed.

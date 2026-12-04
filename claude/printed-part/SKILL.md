---
name: printed-part
description: Design, model or remix a 3D-printed part in FreeCAD (a stand, enclosure, bracket, mount, case for a board such as an ESP32 display) and get it to a sliced, checked STL with renders and a drawing. Use BEFORE searching for CAD tools, installing CadQuery/OpenSCAD, or writing a FreeCAD script from scratch. The toolkit (headless FreeCAD runner, cast-style rounds, print chamfers, bore teardrops, floating/hanging checks, an Orca slice check, Blender renders) already exists in ~/Code/vt350/platform; this skill says where and in what order.
script: null
args: []
---

# printed-part

The owner prints on an Elegoo Neptune (Orca presets), mostly PETG/PET-GF, and has a FreeCAD toolkit in
`~/Code/vt350`. It grew up for the VT350 printer, but everything under `platform/` is generic. Use it rather than
starting from scratch, and don't install another CAD stack. A part for another project lives in that project's repo
(or a new one); it **imports** vt350's `platform/` by path and never edits vt350 for it.

## 0. Before modelling

- **Measure the thing it holds.** Board outline, hole positions, connector and cable exits, the screen's active area,
  the screws and nuts the owner named. Get them from the maker's drawing or the owner, and state where each number came
  from. Ask for a photo or a calliper reading instead of guessing.
- **Read `~/Code/vt350/platform/freecad/LESSONS.md`** (the FreeCAD and OCC traps: chamfers refused next to blends, booleans
  that lie silently, GUI scripts named `build.py` that never run).
- Agree the print orientation first: it decides which bores need teardrops and which edges get which chamfer.

## 1. Run FreeCAD

```bash
APP=/home/dan/FreeCAD/FreeCAD_26.3rc2-Linux-x86_64.AppImage
~/.claude/scripts/heavy-run.sh $APP freecadcmd $PWD/my_part_fc.py               # headless: build, check, export
~/.claude/scripts/heavy-run.sh xvfb-run -a $APP $PWD/my_part_fc.py              # GUI only when colours/views matter
```

Every FreeCAD and Blender run goes through `heavy-run.sh`, which runs heavy jobs one at a time, and a hook blocks them
outside it. Use `xvfb-run` so no window opens on the owner's screen. Give a script a distinctive name ending `_fc.py`.

**Template:** `~/Code/vt350/cad/studies/dancer_wear_rig_fc.py`, a standalone part study. It builds the solid, checks
it (`check(ok, msg)` lines into a log), print-chamfers it, writes one STL per part in its print orientation, slices
it, and ends `OK` or fails. Copy its shape: a header saying what the part is, how to run it and where the output goes;
then build, checks, STL, slice.

## 2. Style the owner wants (standing preferences)

| Rule | Value | Helper |
| --- | --- | --- |
| Cast look, like an old machine tool | R3–R4 outside corners, blended inside corners, faces that mate milled flat | `cad/passes/lite86_dock_cast.py`: `cast(sh, up, nbrs, ...)` |
| Print chamfers | 0.5 mm on the first layer (squish), 1.0 mm on top edges in 0.2 steps, never on bores | `platform/freecad/printchamfer.py` `chamfer(shape, up, bottom, top, step)`; values in `cad/data/print-profile.json` |
| Bores lying flat in print | never assume they print round: a slight teardrop or point on every bridged apex | `platform/freecad/teardrop.py` `teardrop(...)`, and `missing(...)` as the check |
| Screws | measure each on the solid: grip, depth, head and nut clearance, tool access | by hand, logged |
| Real curves | a round the owner sketched is a real round, not a box step | |

## 3. Checks before showing anything

- One valid solid; volume sane; nothing below the bed.
- `platform/freecad/floating.py`: `floating_starts(points, triangles, bed_z)` finds regions that start in mid-air;
  `hanging_edges(shape, bed_z)` finds edges held only at their ends (the slicer prints them in air; the floating
  check misses them).
- The slice: `python3 ~/Code/vt350/platform/parts/slice-check.py part.stl --out DIR --max-bridge 5` (Orca, Neptune
  presets; the STL must live where the Orca flatpak can read it, e.g. under `~/Documents`, not `/tmp`). It reports
  time, grams, support and warnings, plus every bridge in the STL's own coordinates. A 45° roof's peak closes with a
  ~1.6 mm bridge: normal.

## 4. Show the owner

- **Renders:** `platform/render/render.py` (Blender: `blender -b -P render.py -- <export dir> <out dir> <samples>`, with a
  scene.json of buckets and views). A part alone, and in place with what it holds.
- **3D in the browser:** `platform/fcviewer/fcvpush.py <name> <file>` pushes to the self-hosted viewer.
- **A drawing:** the owner reads drafting drawings. Offer a dimensioned third-angle sheet, with the print-bed face
  marked by a heavy line with ticks ("0.5 chamfer only"); example: `notes/reference/dock-end-bracket.html`.
- The owner judges from the renders before the part is final. Changes go back into the script, never into a hand-edited file.

## 5. Where things go

- The script and its log in the project's repo. STLs, renders and the slice report under `~/Documents/<project>/`, not
  in git.
- Learned something about FreeCAD? Add it to `~/Code/vt350/platform/freecad/LESSONS.md` the same day.

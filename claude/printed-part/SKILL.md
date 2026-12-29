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

**The print chain is not in vt350.** Rules, chamfers, bore points, break-off supports, editable histories and the print
check are [Print Preflight](https://github.com/dvystrcil/fc-print-preflight), at `~/Code/fc-print-preflight`. Fix them there. A
script finds it like this:

```python
sys.path.insert(0, os.environ.get("PRINT_PREFLIGHT", os.path.expanduser("~/Code/fc-print-preflight")))
from print_preflight.chain import paramdoc as pd, printchamfer, teardrop
```

## 0. Before modelling

- **Measure the thing it holds.** Board outline, hole positions, connector and cable exits, the screen's active area,
  the screws and nuts the owner named. Get them from the maker's drawing or the owner, and state where each number came
  from. Ask for a photo or a calliper reading instead of guessing.
- **Read `~/Code/vt350/platform/freecad/LESSONS.md`** (the FreeCAD and OCC traps: chamfers refused next to blends, booleans
  that lie silently, GUI scripts named `build.py` that never run).
- **Read `~/Code/fc-print-preflight/PRINT-RULES.md`, every time, for every project.** It is the one place the print
  rules live, for people and for any AI. Don't rely on knowing them, and don't restate them elsewhere: if a rule is
  missing or the owner corrects you, change that file in the same session (a memory note alone reaches nobody else).
- **Write the About Your Part file before the geometry** (`<part>.print.json`, PRINT-RULES.md section 8): the print
  direction and why; each load and the direction it stretches the plastic; each fit, its clearance and its reason. Agree
  it with the owner. If they're away, write your assumption down and say so in the report. Layers are weakest pulled
  apart, so the loads choose the direction, not the other way round.
  In a README, gallery page or script message, call it "the About Your Part file" and say what it does (which side goes on
  the bed, what pulls on the part, what goes in it). Its old name, "print note", means nothing to the people who get the part.

- **Consider FEM for every part you model in FreeCAD** (owner 2026-12-22: "this should be considered for any model I ask
  AI to build using FreeCAD since the tooling is there"). PRINT-RULES.md, rule 1, says when to run it and what it can't
  tell. **Report the decision either way:** the result, or one line on why the part doesn't need it. Run it before the
  shape is final, so it can still change the print direction. Never say "it holds" from FEM alone: without a measured
  layer strength (vt350#448) it only ranks directions.

- **Build up to an overhang first; a break-off support is the last choice** (owner 2026-12-22). In this order:
  1. Turn the part, if the loads allow it.
  2. **Build up:** add permanent material under the overhang, sloping from the part's own wall out to the overhang's edge.
     Example: `chins()` in `~/Code/cyd-media-remote/cad/cyd_plate.py`, under each board standoff, as wide as the standoff,
     its underside 60° from horizontal (45° is the slicer's limit). That stand prints with no supports.
  3. **Only where the build-up would interfere with how the part works** (a mating face, a moving part, a screw or a tool,
     airflow, a clearance): draw a break-off support. Say in the report which function it would have interfered with.
     Don't model it by hand: `print_preflight/chain/builtin_support.py` in Print Preflight draws the three shapes on the part's
     parameter sheet, and its `check()` measures the gap, the room at the sides and the way out. PRINT-RULES.md, "Overhangs",
     says which shape goes where. Slice the part together with its supports, automatic supports off, with
     `slice-check.py --max-air 5`. Until one has been printed and snapped off, call its sizes unproven in the report.

  Never leave an overhang to the slicer's automatic supports without asking.

### The rules that get missed

Each of these was read and still broken, by more than one model. Check yourself against them before showing a part.

| Rule | What went wrong |
| --- | --- |
| **Never draw a bore's point by hand.** Model a round bore; `teardrop.py` adds the profile's shallow point (tip 0.2 over the circle) | 50° to 55° points drawn to silence Orca's support warning, turned down by the owner on 2026-12-11 and again on 12-21. `flank_deg: 50` in the profile is for cones over blind roofs only |
| **0.5 chamfer on every first-layer edge**, study and test pieces too | A test piece's script had no chamfer step. `printchamfer` also skips an edge beside a narrow face: read `info["skipped"]` and `info["failed"]`, and name them in the report |
| **Say how each load runs against the layers** | Two whole design sessions never mentioned it |
| **Walls in whole lines, heights in whole layers**, measured after the clearances are cut | "Trying to add in clearance and tolerances, which is the correct path, [but] not applying the understanding of how the 3d printer will work with them" (owner, 2026-12-22); fins of 0.3 to 0.5 mm |
| **Relieve inside corners** with a small cylinder, then measure the wall behind it | Same review |

## 1. Run FreeCAD

```bash
APP=/home/dan/FreeCAD/FreeCAD_26.3-Linux-x86_64.AppImage
~/.claude/scripts/heavy-run.sh $APP freecadcmd $PWD/my_part_fc.py               # headless: build, check, export
~/.claude/scripts/heavy-run.sh xvfb-run -a $APP $PWD/my_part_fc.py              # GUI only when colours/views matter
```

Every FreeCAD and Blender run goes through `heavy-run.sh`, which runs heavy jobs one at a time, and a hook blocks them
outside it. Use `xvfb-run` so no window opens on the owner's screen. Give a script a distinctive name ending `_fc.py`.

**Template:** `~/Code/vt350/cad/studies/dancer_wear_rig_fc.py`, a standalone part study (its solid is built directly; build a new part's geometry as a history instead, 1b). It builds the solid, checks
it (`check(ok, msg)` lines into a log), print-chamfers it, writes one STL per part in its print orientation, slices
it, and ends `OK` or fails. Copy its shape: a header saying what the part is, how to run it and where the output goes;
then build, checks, STL, slice.

## 1b. Build it as a history, not a finished solid (owner 2026-12-04)

Every new part is built with Print Preflight's `print_preflight/chain/paramdoc.py`, so the saved `.FCStd` opens with a feature
tree the owner can edit by hand:

- **Parameters** in a spreadsheet: `P = pd.params(doc, {"LEG_W": (50.0, "width across the keyboard"), ...})`. Each
  `P.NAME` is a `Ref` (value + expression); arithmetic on Refs keeps both, so derived sizes stay bound to the sheet.
  Names must not be unit symbols or look like cells (`W`, `L`, `A`, `R1` are refused): use `LEG_W`, `RAD_A`.
- **Sketches**, fully constrained, driven by the sheet: `pd.outline(body, name, pd.frame(origin, u, v), corners)` for an
  orthogonal outline with rounded corners (leave a straight between two rounds on one edge), `pd.circles(...)` for holes.
- **Features**: `pd.pad(body, sketch, P.X, symmetric=...)`, `pd.pocket(body, sketch)` (through all) or `depth=`.
- **Print preparation stays out of the tree**: teardrops/steep points on flat holes, print chamfers and the cast rounds
  are baked onto the body's result in the script and saved beside the history as `Baked_*` objects. They depend on the
  print orientation and the printer profile, and OCC refuses some of them; a feature failing mid-tree would break
  every edit after it.
- **Edits come back through the script**: a `<PART>_FROM=<edited .FCStd>` variable makes the script read the file's
  sheet (its own numbers follow), recompute the body, check that every sketch is still fully constrained and every
  feature recomputes, then bake, check, write STL/STEP and slice as usual. The script stays the source of the checks;
  the file is the source of the geometry once the owner has edited it.
- Write the part's files: `<part>.FCStd` (history + baked), `<part>.step` and `<part>.stl` (as printed), plus an
  `-inplace` STEP in the assembly frame.
- Example: `~/Code/cyd-media-remote/cad/kbmount_fc.py` (`leg_body()`, `leg_print_points()`, `check_history()`,
  `KBMOUNT_LEG_FROM`). An older part built as plain solids (`stand_fc.py`, the plate) is converted when it is next changed.

## 2. Style the owner wants (standing preferences)

| Rule | Value | Helper |
| --- | --- | --- |
| Cast look, like an old machine tool | R3–R4 outside corners, blended inside corners, faces that mate milled flat | `cad/passes/lite86_dock_cast.py`: `cast(sh, up, nbrs, ...)` |
| Print chamfers | 0.5 mm on every first-layer edge (squish), 1.0 mm on top edges in 0.2 steps, never on bores | `print_preflight/chain/printchamfer.py` `chamfer(shape, up, bottom, top, step)`; values in vt350's `cad/data/print-profile.json` |
| Bores lying flat in print | never assume they print round: the profile's **shallow** point (0.2 over the circle, no flat) on every bridged apex, never steeper | `print_preflight/chain/teardrop.py` `teardrop(...)`, and `missing(...)` as the check |
| Screws | measure each on the solid: grip, depth, head and nut clearance, tool access | by hand, logged |
| Real curves | a round the owner sketched is a real round, not a box step | |

## 3. Checks before showing anything

- **`~/Code/fc-print-preflight/printcheck.sh <part.step> --profile ~/Code/vt350/cad/data/print-profile.json` ends
  `printcheck: OK`.** It checks the About Your Part file, bed
  chamfers, bore points (missing and too steep), thin walls and floors. Fix what fails; write an `exceptions` entry only
  for a real reason, and tell the owner each one. List its warnings in the report. OK doesn't mean the loads and fits in
  that file are right: say what they are, so the owner can judge them. (No such file: clone or pull fc-print-preflight.)
- One valid solid; volume sane; nothing below the bed.
- `print_preflight/chain/floating.py`: `floating_starts(points, triangles, bed_z)` finds regions that start in mid-air;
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
- **The assembly is a build guide** (owner 2026-12-05: someone making it from the gallery needs the parts list and to
  see how it goes together with the explode slider). In the assembly `.FCStd` the script pushes:
  - **Fasteners are the Fasteners workbench's parts** (`FastenersCmd.FSScrewObject`: ISO 7380-1, ISO 4762, ISO 4032...),
    never drawn cylinders, and every screw that holds the part has its nut. Fasteners rewrites `Label` on recompute:
    the role goes in `Label2`/a property, and a group per screw + nut names it. Check each is clear of the printed
    parts and on its screw's axis.
  - **The tree is the sub-assemblies** (what gets put together first), with stand-ins (desk, keyboard, cables) in
    their own group.
  - **`BOM`** (`App::PropertyString`) on every part to buy or print: fc-viewer's parts list counts them (fc-viewer#24).
  - **`ExplodeDirection`** (`App::PropertyVector`, mm at the full slider): screws back out along their axes, boards off
    standoffs, parts off what they sit on; `0,0,0` pins groups and stand-ins. Check at the full slider that every
    screw backs out along its axis and no two parts overlap, then look at it in the viewer itself.
  - Example: `~/Code/cyd-media-remote/cad/kbmount_fc.py` (`make_fastener`, `annotate_build`, `check_explode`).
- **Licence** (owner 2026-12-05, "especially important for gallery where its public facing"): models, and the
  scripts that build them, are **CC BY-NC 4.0** (the owner's Printables licence), so running the script can't sidestep
  the NC; other code stays MIT; vt350 stays GPL-3.0-or-later. Every saved `.FCStd` gets FreeCAD's own
  `doc.License = "CC-BY-NC-4.0"`, `doc.LicenseURL`, `doc.CreatedBy = "dvystrcil"` (the default is "All rights
  reserved"): check the saved file's `Document.xml`, not the doc in memory. A vendor's model inside keeps its own
  terms as `License`/`LicenseURL` strings on its object (kept, labelled). The repo declares it in `REUSE.toml`
  (`cad/**` override) with `LICENSES/`. fc-viewer shows all of it (fc-viewer#25). Example: `cyd_plate.py`
  `licence()` / `vendor_licence()`.
- **A drawing:** the owner reads drafting drawings. Offer a dimensioned third-angle sheet, with the print-bed face
  marked by a heavy line with ticks ("0.5 chamfer only"); example: `notes/reference/dock-end-bracket.html`.
- The owner judges from the renders before the part is final. A change goes into the script or into the part's
  history file (its sheet, a sketch), and the script re-runs its checks on it (1b); never into a baked solid or an STL.

## 5. Where things go

- The script and its log in the project's repo. STLs, renders and the slice report under `~/Documents/<project>/`, not
  in git.
- Learned something about FreeCAD? Add it to `~/Code/vt350/platform/freecad/LESSONS.md` the same day. About how a part
  should be shaped or printed? `PRINT-RULES.md`, so someone with no AI gets it too.

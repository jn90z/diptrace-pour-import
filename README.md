# DipTrace Copper Pour Importer

**Version 1.5.1 | DipTrace 5.3 | Windows PowerShell 5.1**

[Latest stable release: v1.5.0](https://github.com/jn90z/diptrace-pour-import/releases/tag/v1.5.0) · December 11, 2026.

Development branch: v1.5.1 release candidate; not yet published. See [candidate CI](https://github.com/jn90z/diptrace-pour-import/actions/workflows/geometry-regression.yml?query=branch%3Afeature%2Fcode-quality-and-architecture-audit) and the changelog. Real-board performance improvements remain unverified.

[![Geometry and XML regression](https://github.com/jn90z/diptrace-pour-import/actions/workflows/geometry-regression.yml/badge.svg?branch=main)](https://github.com/jn90z/diptrace-pour-import/actions/workflows/geometry-regression.yml?query=branch%3Amain)

[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

Import DXF-derived copper shapes or existing copper pour outlines into a DipTrace PCB Layout XML file without moving or modifying the original PCB objects. The importer provides a graphical interface and a command-line engine, with conservative automatic net assignment, configurable alignment and copper pour priorities.

[Downloads and releases](https://github.com/jn90z/diptrace-pour-import/releases) · [GUI options](#gui-options) · [Changelog](CHANGELOG.md)

## Pour Priority Inspector

The Pour Priority Inspector is integrated into the standard v1.5.0 import and update workflow. Verify the SHA-256 checksum accompanying any runtime ZIP before extracting.

### Workflow

The inspector is a read-only preview of the destination PCB and proposed copper pour sequence. Enable or hide board outlines, pours, component origins, pads, reference designators, priorities and guides using the toolbar. Select Top, Bottom or Both to focus on a copper side. The table at the right compares the original and proposed priority values; the canvas and table support coordinated selection.

![Pour Priority Inspector, linear detail and original versus proposed priority table](docs/screenshots/priority-inspector-linear.png)

*Linear ordering example.* Use **Fit board** to return to the full view, drag to pan and scroll to zoom. Right-click a pour to select its corresponding row; use **Move up** or **Move down** to adjust the proposed sequence before approving.

![Pour Priority Inspector, radial detail and arrangement table](docs/screenshots/priority-inspector-radial.png)

*Radial ordering detail.* The same inspector supports circular and radial arrangements. Priority labels correspond to the proposed values; **Pick radial center** selects a custom reference point. The inspection examples omit complete production layouts and show only limited geometry details.

1. Select an existing PCB update or import operation and a new output filename.
2. Enable **Assign sequential pour priorities** and click **Start**. The Priority Inspector opens automatically.
3. Inspect the board, pour outlines, component origins and eligible pad surfaces. Use layer controls, zoom and pan. Right-click a candidate pour to select its arrangement row.
4. Open **Ordering settings** to change the reference center, angle convention, sweep direction, ring grouping, priority start or increment. Use **Pick radial center** to select a custom center on the canvas.
5. Confirm recalculation to replace the automatic arrangement. Recalculation reopens the viewer; it does not currently retain zoom/pan or manual edits.
6. Move selected rows up/down, reset the order, or save the arrangement JSON.
7. Choose **Approve and export** to replay the approved order against matching candidate geometry. If Analyze only is enabled, export is unavailable. Closing without approval does not export a PCB.
8. Open the exported XML in DipTrace, repour and run DRC.

### Coordinates and angular conventions

All distances use destination PCB XML units. The ordering center is a pour's bounding-box center, not its centroid. Outline center uses stored outline-point bounds; verify arc extrema. Clock angles start at positive Y and increase clockwise; Cartesian angles start at positive X and increase counterclockwise. Both accept signed degrees and normalize full revolutions. Sweep direction is independently selected. XML component rotation remains in native radians. No placement or rotation is performed.

### Radial grouping and selection

![Priority arrangement settings dialog](docs/screenshots/priority-ordering-settings.png)

*Priority arrangement settings.* Choose the ordering method and reference center, configure angular and radial grouping, then enter the starting priority and increment. Select **Recalculate** to replace the automatically proposed order; **Cancel** leaves the current arrangement unchanged. Range filtering applies only to existing-pour updates in polar ordering modes.

| Option | Behavior |
|---|---|
| Radial bands | Legacy equal-width groups |
| Detect rings / ring tolerance | Groups observed radii by maximum spread from the smallest radius in each ring |
| Fixed spacing | Groups radii into fixed-width bands; mutually exclusive with detected rings |
| Angular step | Groups angular sectors for CW/CCW ordering |
| Directed sweep | Inclusive directed distance from start angle, 360 degrees means all |
| Reference radius | Select radii within the specified tolerance; -1 disables filtering |

Filtering is available only for existing-pour updates in polar ordering modes. Excluded pours retain their priorities. Collisions with existing priorities are reported; review the log. The viewer shows guide boundaries but is not a DRC simulator.

### CLI examples

```powershell
.\Merge-DipTracePours.ps1 -UpdateExistingPours -TargetPath board.dipxml -OutputPath reordered.dipxml -DisableAutoAssignNet -PriorityDirection OutsideIn -StartAngle 45 -RadialRotation Clockwise -RadialRingTolerance 0.05

.\Merge-DipTracePours.ps1 -UpdateExistingPours -TargetPath board.dipxml -OutputPath reordered.dipxml -DisableAutoAssignNet -PriorityDirection Clockwise -CircularCenter Custom -PriorityCenterX 5 -PriorityCenterY 5 -StartAngle 315 -PrioritySweep 90 -ReferenceRadius 2 -ReferenceRadiusTolerance 0.05 -AnalyzeOnly -PriorityPreviewPath preview.json
```

Manual arrangement JSON schema 2 contains the ordered selected pour IDs and the SHA-256 candidate geometry fingerprint. Replay with the same inputs and settings using `-PriorityArrangementPath`. A stale fingerprint or mismatched ID set is rejected. The preview JSON is not an arrangement file.

### Validation and limitations

Synthetic angular and filtered arrangement regressions passed in builds #289 and #298. The Windows CI workflow includes embedded C# compilation and a rendering smoke test; representative real-board exports have been tested; the released revision passed production build #317; not every GUI interaction and older drawing has been manually retested. Pad coverage is limited to GENA-eligible pads; unsupported surfaces are approximate markers and component markers are placement origins, not body outlines. Explicit end-angle input is not yet implemented; use directed sweep instead.

## What's new in v1.5.0

Native ASCII DXF import, interactive geometry repair, automatic worker allocation, and the integrated Pour Priority Inspector are included in one release.

Automated regression covers geometry, scheduling, input immutability, XML preservation, ordering and package integrity. Real-board testing has confirmed successful export on representative designs; always inspect flagged nets, repour and run DRC/connectivity checks in DipTrace. No runtime speedup over v1.4.0 is claimed.

### Native DXF workflow

![Native DXF settings: drawing layer, destination side, units and repair](docs/screenshots/native-dxf-settings.png)

*Native DXF import settings.* The source drawing layer identifies the copper outline entities to inspect; the destination copper side is selected independently. Check the drawing units before continuing. Automatic repair handles supported minor defects, but validation remains enabled regardless of the repair choice.

1. Select the complete destination PCB XML and a native DXF source drawing.
2. Select a model-space drawing layer in the DXF settings dialog. A unique recognized copper-pour layer is suggested automatically (POUR, POURS, COPPER, COPPERPOUR or COPPERPOURS, ignoring case, spaces, hyphens and underscores).
3. Select Top or Bottom independently of the drawing layer name.
4. Use declared drawing units or explicitly select units if unspecified.
5. Inspect the contours in Original, Repaired or Overlay mode. Use Fix Selected or Fix All to repair supported defects, or Reset to restore the initial geometry.
6. Review diagnostics and layer conflicts. Allow intersecting outlines is checked by default in the GUI; clear it when overlaps are not intended. This setting does not waive invalid-ring or nesting checks.
7. Export repaired DXF to a new file, or Continue to the PCB merge. Preview before exporting the PCB XML, then repour and run DRC and connectivity checks in DipTrace.

![DXF Geometry Inspector, linear contour detail and repair controls](docs/screenshots/geometry-inspector-linear.png)

*DXF Geometry Inspector — linear contour detail.* Use **Original**, **Repaired** or **Overlay** to compare the outlines. Select a contour in the right-hand list to inspect its status and diagnostic findings. **Fix Selected** and **Fix All** apply supported repairs; **Reset** restores the initial geometry. The status bar reports the validation result, including blocking pairs. Select **Export repaired DXF** to save a separate drawing, or **Continue** to advance the import.

![DXF Geometry Inspector, radial contour detail and validation controls](docs/screenshots/geometry-inspector-radial.png)

*DXF Geometry Inspector — radial contour detail.* Circular and irregular contour sets follow the same validation workflow. **Allow intersecting outlines** controls boundary-intersection policy; it is not a substitute for checking copper clearance in DipTrace. The screenshots retain the real controls while omitting full production geometry and drawing-specific diagnostic values.

The initial importer accepts planar LWPOLYLINE contours including bulges. Known annotations (dimensions, text and leaders) are ignored. Unsupported geometric entities, unresolved invalid rings and nested contours block export. Intersecting boundaries are allowed by default in the GUI; the CLI retains its strict default unless invoked with `-AllowDxfBoundaryIntersections`. This does not establish final copper clearance. Near-clearance findings are advisory outline distances, not final copper clearance measurements. Native DXF supports Preserve and Manual alignment without additional geometry scaling at this stage.

```powershell
.\Merge-DipTracePours.ps1 -TargetPath board.dipxml -SourcePath copper.dxf -OutputPath merged.dipxml -DxfLayer POURS -DxfSide Top -AnalyzeOnly
```

### Automatic resource management

DXF contour analysis uses a bounded concurrent job queue. The default worker limit is 75% of detected logical processors (rounded down, minimum one, maximum 16), further limited by contour count. This is a scheduling limit, not a CPU affinity or utilization guarantee. The GUI does not expose a thread selector. Advanced CLI users can use `-MaxThreads 1` for sequential scheduling or `-MaxThreads 2` through `16` for a manual limit; `0` restores automatic allocation. GENA also supports bounded concurrent evidence evaluation and ordered pour scheduling. PCB XML mutation and scoring remain sequential. No additional concurrency optimization is planned for this release.

See [DXF import design](docs/DXF-IMPORT-DESIGN.md) for architecture and planned regression coverage. No additional runtime dependencies are introduced. Only synthetic regression fixtures are distributed.

## Features

Automatic net assignment and sequential priorities are enabled by default in both interfaces. Explicit opt-out switches remain available.

- Top and Bottom copper pour imports and updates to existing pour priorities and nets.
- GENA v2 automatic net assignment with optional per-part pad preferences on import.
- Coordinate alignment preflight, additional geometry scaling and manual offsets.
- Faster geometry preparation, cached pad templates, spatial indexing and streaming XML fingerprints.
- Optional CSV reports for unresolved and competing net assignments.
- Verified sequential priorities in six spatial ordering modes.
- Staged export, input immutability and existing PCB object preservation checks.
- Improved GUI lifecycle, diagnostic logging, formal code documentation and synthetic regression coverage.

See [GitHub Actions](https://github.com/jn90z/diptrace-pour-import/actions) for regression results and [CHANGELOG.md](CHANGELOG.md) for version history. Production designs and private validation results are not distributed.

## Installation

1. Download a runtime package or the source archive from [Releases](https://github.com/jn90z/diptrace-pour-import/releases).
2. Keep `Start-PourImporter.ps1` and `Merge-DipTracePours.ps1` in the same directory.
3. Open Windows PowerShell 5.1 in that directory and launch:

```powershell
powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File .\Start-PourImporter.ps1
```

For a trusted downloaded archive, unblock the ZIP in Windows Properties before extraction, or run `Get-ChildItem -Recurse -File | Unblock-File` from the extracted application directory. Start a fresh PowerShell process after updating the embedded C# code.

No separate compiler, Python installation or PSScriptAnalyzer installation is required for normal operation. GENA includes a PowerShell geometry fallback; native DXF parsing and the Geometry Inspector require the embedded C# helpers to compile successfully.

## Typical workflow

![DipTrace Copper Pour Importer main window](docs/screenshots/main-window.png)

*Main application window.* Choose **Import new pours** or **Update existing pours**, select the destination and source files as applicable, and specify a fresh output XML filename. Configure alignment, copper settings, automatic net assignment and sequential priorities. **Start** begins processing; the progress bar and log show its status.


1. Export the complete destination PCB as DipTrace PCB Layout XML.
2. For an import, select a native ASCII DXF drawing or export a separate source XML with native pours or supported copper shapes. Native DXF opens the layer, units and Geometry Inspector workflow described above. The legacy DXF-to-DipTrace-XML workflow also remains supported: import into a separate board with correct units, **Add** mode, **Fill closed areas** and **Embedded Polygons**, then export the copper shapes as PCB XML.
3. Choose **Import new pours** or **Update existing pours**. Select the PCB files and a fresh output filename.
4. Enable **Analyze only (no PCB output)** and click **Start** to preview alignment, nets and priorities. Check the log and inspector. Clear Analyze only and run again to approve and export through the Priority Inspector.
5. Open the result in DipTrace, inspect flagged pours, repour the affected layers, run DRC and connectivity checks, and save as a native PCB file.

The original files are not overwritten. Choose a fresh output filename for each export.

The importer shows completion, warnings and errors beside the progress bar and in the log. File selection and pad preferences still open their own windows.

## GUI options

Hover over a control for a short explanation. The guides below use the labels shown in the importer.

### Action and files

| Control | How to use it |
|---|---|
| **Action** | **Import new pours** is the default. It imports a separate source XML or native DXF into a complete destination PCB. **Update existing pours** changes selected priorities or nets on the pours already in one complete PCB and uses only the destination file. |
| **Complete PCB layout XML (.dipxml)** | Select the complete destination export, including its components, traces, layers and nets. |
| **Source pours, shapes or native DXF drawing** | In import mode, select a source PCB XML or native ASCII DXF. DXF opens layer, units, destination side and geometry inspection settings. |
| **New PCB XML output (.dipxml)** | Select a fresh filename. The preview uses it to name the log. The original files and existing outputs are protected. |

### Import Top and Bottom pours

These controls apply to **Import new pours**.

| Control | Default | How to use it |
|---|---|---|
| **Source type** | **Auto** | **Auto** uses native pours when the source contains them and uses shapes otherwise. Choose **Pours** for native DipTrace copper pours. Choose **Shapes** for supported signal-plane polygons, including DXF geometry already imported into DipTrace and exported as PCB XML. |
| **Override shape layer** | Off | With the box off, converted shapes follow their declared copper layer and untagged shapes go to Top. Enable it and enter a destination copper layer ID to put every converted shape on one layer. This is required for shapes marked for all layers. Find the ID under `<CopperLayers>` in the destination XML. Native pours map their source layer to the corresponding destination layer, even when the numeric IDs differ. |
| **Skip existing matching pour outlines** | On | Skip identical outlines already present on the same destination layer or already accepted in this import. The same outline on Top and Bottom can be imported once per layer. Clear the box to allow duplicate outlines. |

### Coordinate alignment

These controls transform incoming copper in **Import new pours**. The destination PCB provides the reference geometry.


| Control | Default | How to use it |
|---|---|---|
| **Convert source units to target units when different** | Off | Enable when the two XML files declare different units. The importer converts the source to the destination's units before alignment. For a source in inches and a destination in millimeters, enable conversion and leave **Additional geometry scale** at `1` for unit conversion alone. |
| **Coordinate alignment** | **Preserve coordinates** | Start with **Preserve coordinates** when the exports already share a coordinate frame. **Align XML origins** translates incoming copper so the stored origins coincide and requires an origin in both files. **Manual offset** uses the X and Y values you enter for a measured shift. |
| **X** and **Y** additional offsets | `0` and `0` | Add a translation in destination XML units after unit conversion, additional scaling and any origin translation. The offsets apply in all three alignment modes. |
| **Additional geometry scale** | `1` | Resize incoming geometry around its source XML origin after declared-unit conversion. A scale other than `1` requires a source origin. Use `25.4` or `0.0393700787401575` only after confirming a separate size error in the geometry. |
| **Allow unsafe alignment (review required)** | Off | Allows export past alignment blocks caused by reduced pad containment after origin translation, very low pad containment or extensive off-board geometry. Use **Analyze only (no PCB output)** to inspect alignment and check the copper against the board and pads before enabling this. The override leaves the selected geometry in place and reports the preflight concerns. |

### Copper settings

Enter the four displayed dimensions in inches, regardless of the destination XML unit. They apply to converted shapes on either side and to imported Top native pours. Imported Bottom native pours retain their source dimensions, scaled into the destination units and by any additional geometry scale. Update mode preserves existing copper settings.

| Control | Default | What it sets |
|---|---:|---|
| **Clearance (in)** | `0.020` | Gap between the pour and other copper. |
| **LineWidth (in)** | `0.013` | Width of lines used by the pour. |
| **LineSpacing (in)** | `0.030` | Spacing used for line-based fills. |
| **SpokeWidth (in)** | `0.013` | Width of thermal relief spokes for through-hole and surface pads. |

### Net assignment

| Control | Default | How to use it |
|---|---|---|
| **Auto Net Assignment** | On | Uses the destination PCB's same-layer pad, trace and ratline evidence. Import first carries over a native pour's assigned net when its unique name and placed component-pad membership agree. It evaluates remaining outer-layer pours against the destination. Update fills missing or invalid assignments and preserves valid existing ones. Turn it off to import unassigned pours or update priorities alone. |
| **Replace existing nets** | Off | Available in **Update existing pours** with **Auto Net Assignment** enabled. It evaluates already assigned pours and applies clear assignments. Competing or unresolved decisions keep their stored nets and appear in the review output. |

#### Favor a pad during import

![Pad preferences dialog with identifying values redacted](docs/screenshots/pad-preferences.png)

*Pad preferences dialog (identifying values redacted).* Filter the placed-pad catalog and choose a preference in the rightmost column. The **None**, **Favor (+10pts)** and **Strong (+20pts)** choices affect GENA evidence-based ranking; they do not force a net assignment without qualifying evidence.

1. Leave **Auto Net Assignment** enabled and click **Start**. The **Pad preferences** window opens when the PCB provides pad choices.
2. Use **Filter pads** to find a part, value, footprint, pad number, pin note or example reference. The table shows the displayed pad number or a labeled internal ID when the source omits that number.
3. Select **None** for standard scoring, **Favor (+10pts)** for up to 10 additional points, or **Strong (+20pts)** for up to 20. Choices apply to matching parts, values and footprints for that run.
4. Click **Continue** to run with your choices or **Cancel** to return to the main window. Use the preview to review preference-assisted assignments before exporting.

For example, an LED footprint may identify its cathode or thermal pad using a pin note. Check the displayed pad number and note against your own board's export; do not assume the same pad mapping across footprints. For a hand-drawn pour that misses the pad center, at least 25% pad coverage and an attached trace inside the polygon can qualify the net. Verified source net assignments carry over directly.

### Sequential priorities

The main window has one checkbox, **Assign sequential pour priorities** (on by default). Click **Start** to analyze and open the Priority Inspector automatically. Turning it off skips the inspector and retains existing/native priorities; converted shapes receive priority 0.

Use **Ordering settings** inside the inspector, not the main window.

| Setting | Initial value | Purpose |
|---|---|---|
| Ordering method | LeftToRight | Six linear, circular and radial modes |
| Reference center | Outline | Outline bounds, Origin or Custom X/Y in PCB units |
| Angle convention | Clock | Clock: positive Y, increasing CW; Cartesian: positive X, increasing CCW |
| Start angle | 0° | Starting ray |
| Angular step | 0 | Optional angular sectors for circular modes |
| Radial sweep | Clockwise | Direction within radial groups |
| Legacy band count | 5 | Equal-width radial bands |
| Ring tolerance | 0 (off) | Observed radius grouping |
| Fixed spacing | 0 (off) | Fixed-width rings; mutually exclusive with ring tolerance |
| Directed sweep | 360° | Existing-pour polar selection |
| Reference radius | -1 (all) | Existing-pour radial selection |
| Reference radius tolerance | 0.01 | Distance tolerance in PCB units |
| Starting priority | 100 | First assigned priority |
| Priority increment | 1 | Increase between assigned priorities |

Inspect the geometry, move rows up/down or reset, and select **Approve and export** on the dedicated navigation row. **Close** discards the preview. Analyze-only mode does not offer export. Recalculate discards manual order edits and reopens the preview.

See [Priority Inspector guide](docs/PRIORITY-INSPECTOR.md) and [User guide](docs/USER-GUIDE.md).

### Preview and logging

| Control | Default | How to use it |
|---|---|---|
| **Analyze only (no PCB output)** | Off | Run either action to inspect planned layers, priorities, assignments and warnings in the log. The GUI preview writes the log only. |
| **Verbose logging** | Off | Include more geometry and pad and route evidence details in the log, including details for pours without review flags. |

## Command-line usage

```powershell
.\Merge-DipTracePours.ps1 `
  -TargetPath '.\target.dipxml' `
  -SourcePath '.\source.dipxml' `
  -OutputPath '.\merged.dipxml'
```

```powershell
.\Merge-DipTracePours.ps1 -UpdateExistingPours -TargetPath '.\board.dipxml' `
  -OutputPath '.\reordered.dipxml' -PriorityStart 100 -PriorityDirection Clockwise
```

Automatic net assignment and sequential priorities start on. Use `-DisableAutoAssignNet` or `-DisableSequentialPriority` to turn them off, `-ReplaceExistingNets` to allow updates to valid nets, `-AnalyzeOnly` to preview or `-WriteReviewCsv` for a review report. Run `Get-Help .\Merge-DipTracePours.ps1 -Full` for the full parameter reference.

CLI dimensions use inches by default. `-SettingsUnits` also accepts `mm`, `mil` or `target`. Converted shapes default to `0.33` board clearance in the destination XML unit and zero minimum area when those arguments are omitted. Explicit `-BoardClearance` and `-MinimumArea` values use the selected settings units.

`-ListPadOptions -TargetPath board.dipxml` lists pad choices as JSON. Pass `-PadPreferencesPath` during import with a JSON array containing the selected `Key` strings and a numeric `Weight` of `10` or `20` for each choice.

## GENA v2 — automatic net assignment


Geometric Evidence Net Assignment ranks existing destination nets using electrical connectivity and geometric evidence. Legacy v1 comparison is diagnostic only.

| Evidence | Weight |
|---|---:|
| Ratline connectivity | 35 |
| Qualifying pad surface coverage | 25 |
| Enclosed pad centers | 20 |
| Direct trace connectivity | 10 |
| Routed copper containment | 7 |
| Boundary depth | 3 |

The minimum assignment score is 20 and minimum winning margin is 5, subject to eligibility rules and a boundary-depth exception. GENA uses pads, trace segments and ratlines on the pour's outer copper layer. Through pads can contribute on both faces. A mixed-layer trace contributes local copper evidence along each face, with direct pad-to-pad credit limited to a continuous same-layer trace.

Assigned new pours are marked poured; unresolved or assignment-disabled new pours remain unpoured. Existing pour states are preserved. Review assignments before manufacturing.

See [NET-ASSIGNMENT.md](NET-ASSIGNMENT.md) for algorithm background.

### Review CSV


Use `-WriteReviewCsv` with automatic net assignment enabled (the default) to produce `<OutputPath>.review.csv`. The GUI requests this automatically for exports with automatic assignment enabled. Analyze Only in the GUI does not reserve the report filename.

The report records planned decisions, net IDs, locations, reasons and evidence, including HIGH (unresolved) and REVIEW (competing) flags. It is not a DRC certificate. Existing reports are not overwritten.

## PCB preservation and export safety

The engine treats components, pads, traces, vias, ratlines, footprints, nets, layers, board outline and origin as read-only evidence. Import mode adds copper pours. Update mode adjusts the selected assignment fields on existing pours and invalidates affected cached fills.

Repour the affected layers after changing priorities or nets. When the board uses a single compressed fill cache, Update clears that cache so DipTrace can repour all copper layers.

Exports are staged in the destination directory, reparsed and verified before being moved to the requested new output path. Existing pour snapshots, new pour states and a normalized non-pour SHA-256 fingerprint are checked. Neither input nor an existing output file is overwritten.

## Development and testing

| Path | Purpose |
|---|---|
| Merge-DipTracePours.ps1 | CLI engine and embedded C# helpers |
| Start-PourImporter.ps1 | Windows Forms GUI |
| tests/ | Synthetic regression and local benchmark utilities |
| docs/ARCHITECTURE.md | Subsystem contracts and maintenance rules |
| docs/DXF-IMPORT-DESIGN.md | Native DXF geometry and scheduling architecture |
| docs/GEOMETRY-INSPECTOR.md | Geometry Inspector design and repair workflow |
| docs/XML-COMPLIANCE.md | XML implementation notes |
| docs/PRODUCTION-VALIDATION.md | Private validation guidance |
| NET-ASSIGNMENT.md | Algorithm background |

Run the synthetic tests from a full source checkout using Windows PowerShell 5.1:

```powershell
.\tests\Test-Geometry.ps1
.\tests\Test-XmlHelpers.ps1
.\tests\Test-MergeIntegration.ps1
.\tests\Test-ExistingPourUpdate.ps1
.\tests\Test-TwoLayerPours.ps1
.\tests\Test-PadPreferences.ps1
```

The Windows workflow also checks function documentation, PowerShell syntax, PSScriptAnalyzer errors and unreviewed warnings, and release archive integrity. The analyzer module is pinned and cached in CI. The local benchmark utility can compare versions using private inputs; production fixtures, logs and benchmark results must remain outside the repository.

## Known limitations

- Native DXF supports planar LWPOLYLINE contours including bulges; known annotation entities are ignored and unsupported geometric entities are rejected. Curved native XML pour boundaries are not silently approximated.
- Nested DXF contours are not supported as holes; invalid rings and detected nesting block export. The GUI allows intersecting outlines by default; uncheck the option to enforce separation. The CLI requires the explicit intersection override.
- Custom and compound pad coverage uses deterministic sampling, not exact area integration.
- Imported overlapping pours remain separate; exact Boolean union is not implemented.
- GENA uses outer-layer evidence. It omits pads with blind or blocked layers and uses only center evidence for unsupported pad surfaces.
- Absolute geometric tolerances remain document-unit dependent.
- GENA v3 and native plugin integration are separate development efforts.
- Automated checks do not certify every DipTrace XML representation or electrical design.

**Always inspect imported geometry and net assignments, repour and run DRC in DipTrace before manufacturing.**

## License

MIT — see [LICENSE](LICENSE) and [NOTICE.md](NOTICE.md).

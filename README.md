# DipTrace Copper Pour Importer

**Stable version 1.4.0 | DipTrace 5.3 | Windows PowerShell 5.1**

![Development status: Testing](https://img.shields.io/badge/v1.5.0-currently%20testing-orange)

[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

Import DXF-derived copper shapes or existing copper pour outlines into a DipTrace PCB Layout XML file without moving or modifying the original PCB objects. The importer provides a graphical interface and a command-line engine, with conservative automatic net assignment, configurable alignment and copper pour priorities.

[Downloads and releases](https://github.com/jn90z/diptrace-pour-import/releases) · [GUI options](#gui-options) · [Changelog](CHANGELOG.md)

## v1.5.0 development preview

**Currently testing — pre-release development build, not a published release candidate.**

The next version focuses on a shorter CAD-to-PCB workflow, safer geometry handling and automatic use of available CPU resources without additional runtime dependencies.

| Highlight | Status |
|---|---|
| Direct ASCII DXF import, layer discovery and independent copper-side selection | Implemented; CLI regression passed |
| Adaptive bulge tessellation and conservative minor contour repair | Implemented; synthetic regression passed |
| Boundary intersection, nesting and near-clearance checks | Implemented; expanded coverage pending |
| Automatic bounded concurrent DXF analysis | Implemented; initial CI passed |
| Windows Forms DXF configuration and interactive Geometry Inspector | Implemented; initial hands-on test completed |
| Selected and bulk repair, overlay, zoom, pan and repaired DXF export | Implemented; synthetic session regression passed |
| Explicit intersecting-outline override | Implemented; synthetic regression passed |
| Concurrent GENA evidence evaluation | In development |
| End-to-end performance and memory comparison | Pending measurement |
| Release candidate package | Pending final verification |

The stable release remains v1.4.0. No measured v1.5.0 speedup is claimed.

### Try the development build

[Download the development branch ZIP](https://github.com/jn90z/diptrace-pour-import/archive/refs/heads/feature/geometry-inspector.zip) or [browse its source](https://github.com/jn90z/diptrace-pour-import/tree/feature/geometry-inspector). Extract the archive and launch `Start-PourImporter.ps1` using Windows PowerShell 5.1 as described below. Keep the stable installation separate.

Test on copies, preview first, export to a fresh filename, inspect flagged contours and net assignments, then repour and run DRC/connectivity checks in DipTrace. Start with a known XML import to establish a baseline before testing native DXF. Check [branch CI](https://github.com/jn90z/diptrace-pour-import/actions?query=branch%3Afeature%2Fgeometry-inspector) before downloading. Do not attach confidential boards or raw logs to public issues; use synthetic reproductions or sanitized diagnostics.

### Code quality and release gates

The development branch retains documented PowerShell functions, embedded C# geometry, deterministic ordered results, input immutability and staged export verification. Synthetic CI covers geometry, scheduling, XML preservation and legacy workflows. Release requires passing regression and static-analysis checks, manual GUI verification, expanded safety tests and measured performance comparisons. Production files, identifiers and raw production logs are excluded from release documentation and fixtures.

### Native DXF workflow

1. Select the complete destination PCB XML and a native DXF source drawing.
2. Select a model-space drawing layer in the DXF settings dialog. A unique recognized copper-pour layer is suggested automatically.
3. Select Top or Bottom independently of the drawing layer name.
4. Use declared drawing units or explicitly select units if unspecified.
5. Inspect the contours in Original, Repaired or Overlay mode. Use Fix Selected or Fix All to repair supported defects, or Reset to restore the initial geometry.
6. Review diagnostics and layer conflicts. Allow intersecting outlines only when intentional; this does not waive invalid-ring or nesting checks.
7. Export repaired DXF to a new file, or Continue to the PCB merge. Preview before exporting the PCB XML, then repour and run DRC and connectivity checks in DipTrace.

The initial importer accepts planar LWPOLYLINE contours including bulges. Unsupported selected-layer entities, unresolved invalid rings and nested contours block export. Intersecting boundaries block by default but can be explicitly acknowledged in the inspector or with `-AllowDxfBoundaryIntersections`. This does not establish final copper clearance. Near-clearance findings are advisory outline distances, not final copper clearance measurements. Native DXF supports Preserve and Manual alignment without additional geometry scaling at this stage.

```powershell
.\Merge-DipTracePours.ps1 -TargetPath board.dipxml -SourcePath copper.dxf -OutputPath merged.dipxml -DxfLayer POURS -DxfSide Top -AnalyzeOnly
```

### Automatic resource management

DXF contour analysis uses a bounded concurrent job queue. The default worker limit is 75% of detected logical processors (rounded down, minimum one, maximum 16), further limited by contour count. This is a scheduling limit, not a CPU affinity or utilization guarantee. The GUI does not expose a thread selector. Advanced CLI users can use `-MaxThreads 1` for sequential scheduling or `-MaxThreads 2` through `16` for a manual limit; `0` restores automatic allocation. Concurrent GENA and performance benchmarking remain in development.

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

No separate compiler, Python installation or PSScriptAnalyzer installation is required for normal operation. The embedded C# geometry helper has a PowerShell fallback.

## Typical workflow

<!-- Illustration: ![Copper geometry conversion](docs/images/01_geometry.jpg) — uncomment after uploading the JPEG. -->

1. Export the complete destination PCB as DipTrace PCB Layout XML.
2. For an import, export a separate source XML with native pours or supported copper shapes. If starting from DXF, import it into a separate DipTrace board with the correct units, **Add** mode, **Fill closed areas** and **Embedded Polygons**. Put the shapes on the copper layer where they belong before exporting.
3. Choose **Import new pours** or **Update existing pours**. Select the PCB files and a fresh output filename.
4. Enable **Analyze only (no PCB output)** and click **Merge copper pours** or **Update existing pours** to preview alignment, nets and priorities. Check the log, then clear **Analyze only (no PCB output)** and run the action again to export.
5. Open the result in DipTrace, inspect flagged pours, repour the affected layers, run DRC and connectivity checks, and save as a native PCB file.

The original files are not overwritten. Choose a fresh output filename for each export.

The importer shows completion, warnings and errors beside the progress bar and in the log. File selection and pad preferences still open their own windows.

## GUI options

Hover over a control for a short explanation. The guides below use the labels shown in the importer.

### Action and files

| Control | How to use it |
|---|---|
| **Action** | **Import new pours** is the default. It merges a separate source XML into a complete destination PCB. **Update existing pours** changes selected priorities or nets on the pours already in one complete PCB and uses only the destination file. |
| **Complete PCB layout XML (.dipxml)** | Select the complete destination export, including its components, traces, layers and nets. |
| **Source pours or DXF-converted shapes (.dipxml)** | In import mode, select a second DipTrace PCB Layout XML containing the incoming copper. |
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

<!-- Illustration: ![Coordinate alignment modes](docs/images/04_alignment.jpg) — uncomment after uploading the JPEG. -->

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

1. Leave **Auto Net Assignment** enabled and click **Merge copper pours**. The **Pad preferences** window opens when the PCB provides pad choices.
2. Use **Filter pads** to find a part, value, footprint, pad number, pin note or example reference. The table shows the displayed pad number or a labeled internal ID when the source omits that number.
3. Select **None** for standard scoring, **Favor** for up to 10 additional points, or **Strong** for up to 20. Choices apply to matching parts, values and footprints for that run.
4. Click **Continue** to run with your choices or **Cancel** to return to the main window. Use the preview to review preference-assisted assignments before exporting.

On the documented LED footprints, `J2835` pad `1` with note `K` is the thermal cathode. `NSSM573AT` displayed pad `2` with note `CATHODE_(RED)` is the red cathode. Check the labels in your board's export. For a hand-drawn pour that misses the pad center, at least 25% pad coverage and an attached trace inside the polygon can qualify the net. Verified source net assignments carry over directly.

### Sequential priorities

<!-- Illustration: ![Six sequential priority modes](docs/images/05_priorities.jpg) — uncomment after uploading the JPEG. -->

| Control | Default | How to use it |
|---|---|---|
| **Assign sequential pour priorities** | On | Assign consecutive priorities to the imported pours or to the existing pours in Update mode, including both sides of a two-layer PCB. In Import mode, collisions with existing priorities are reported. Turning it off keeps native pour priorities and gives converted shapes priority `0`. In Update mode, turning it off keeps existing priorities. |
| **Start** | `100` | First priority in the sequence. Each subsequent pour receives one higher value. |
| Priority order | **Left to right** | **Left to right** and **Right to left** sort by the pour centers' X coordinates. **Clockwise** and **Counterclockwise** sweep around a center. **Outside to center** and **Center to outside** order by radial bands and sweep within each band. |
| Center | **Auto center from board outline** | Available for circular and radial orders. Use the midpoint of the destination outline bounds or choose **DipTrace origin is board center** to use the destination's stored origin. |
| Start angle | **12 o'clock** | Available for circular and radial orders. Set the starting direction to **12 o'clock**, **3 o'clock**, **6 o'clock** or **9 o'clock**. |
| Radial sweep direction | **Clockwise** | Available for the two radial orders. Choose **Clockwise** or **Counterclockwise** within each band. |
| **Radial bands** | `5` | Available for the two radial orders. Choose how many equal-width bands to use, from 1 to 100. |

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

<!-- Illustration: ![Pad surface coverage](docs/images/02_coverage.jpg) — uncomment after uploading the JPEG. -->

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

<!-- Illustration: ![Net assignment and pour states](docs/images/03_assignment.jpg) — uncomment after uploading the JPEG. -->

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

The Windows workflow also checks function documentation, PowerShell syntax, PSScriptAnalyzer errors and release archive integrity. The local benchmark utility can compare versions using private inputs; production fixtures, logs and benchmark results must remain outside the repository.

## Known limitations

- Unsupported curved incoming pour boundaries are rejected rather than approximated silently.
- Custom and compound pad coverage uses deterministic sampling, not exact area integration.
- Imported overlapping pours remain separate; exact Boolean union is not implemented.
- GENA uses outer-layer evidence. It omits pads with blind or blocked layers and uses only center evidence for unsupported pad surfaces.
- Absolute geometric tolerances remain document-unit dependent.
- GENA v3 and native plugin integration are separate development efforts.
- Automated checks do not certify every DipTrace XML representation or electrical design.

**Always inspect imported geometry and net assignments, repour and run DRC in DipTrace before manufacturing.**

## License

MIT — see [LICENSE](LICENSE) and [NOTICE.md](NOTICE.md).

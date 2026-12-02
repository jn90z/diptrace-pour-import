# DipTrace Copper Pour Importer

A Windows PowerShell 5.1 GUI for merging DXF-derived copper shapes or already-created copper pours into an existing DipTrace PCB Layout **XML** (`.dipxml`) design. It replaces the former copy-and-paste step of the [DipTrace forum DXF-to-pour workaround](https://diptrace.com/forum/viewtopic.php?t=13968).

**Status: v1.0.0 — first production release (December 2, 2026).** Tested on Windows PowerShell 5.1 with a DipTrace 5.3 board containing 60 imported top pours and one existing isolated bottom pour. Always verify electrical correctness in DipTrace before manufacturing.

[Download the current release source (ZIP)](https://github.com/jn90z/diptrace-pour-import/archive/refs/heads/main.zip)

## Features

- Windows GUI and command-line interface; no additional software dependencies beyond Windows PowerShell and DipTrace for PCB preparation and verification.
- Automatic net assignment using pad centers, ratlines, routed traces and boundary depth.
- Configurable copper settings, sequential priorities in either horizontal direction, duplicate detection and Analyze Only mode.
- Color-coded live diagnostics, targeted DRC review, buffered logging, performance profiling and XML integrity verification.

## Manual DipTrace steps (still required)

1. Prepare **closed outlines** in AutoCAD/DXF. Check drawing units and clean overlapping segments before exporting DXF.
2. Launch a **new blank PCB Layout window** in DipTrace 5.3. Do not import into your production board.
3. Choose **File > Import > DXF**, select correct DXF units, **Import Mode: Add**, **Convert to: Top**, and enable **Fill closed areas** and **Embedded Polygons**. Inspect the Top copper results. This recreates the workflow in the forum discussion.
4. Choose **File > Export > DipTrace XML** (or File > Save As > DipTrace XML depending on your version) and save the temporary shapes-only project as `source_shapes.dipxml`. The GUI can convert supported XML `Polygon` and `FillRect` shapes directly into pours, so the intermediate ASCII export is not needed.
5. Export or save your **actual production board** separately as `original_board.dipxml`. Do not export only selected objects; use a complete board file.
6. Launch `Start-PourImporter.ps1`, select the production board, source shapes XML, and a **new** output path. Keep Source Type `Auto` (pours preferred if present, otherwise shapes). Use target layer ID **0** for typical top copper; verify the numeric layer in your board.
7. Enable **Auto Net Assignment** if desired, configure copper dimensions and optional sequential priorities, and select **Analyze Only** for a dry run if needed. Disable Analyze Only to export. Click **Merge copper pours**. Open the resulting `.dipxml` in DipTrace, verify the count and alignment of new pours, verify assigned **nets and thermal/fill parameters**, **pour/re-pour** the copper, and run DRC. Save as a native `.dip` when satisfied.

### If your source already contains copper pours

You can also select a separate `.dipxml` with existing pours. Set Source Type `Pours` or `Auto`. The tool appends source pour outlines, resets them to *unpoured and unconnected*, and preserves most of their fill settings. It does not copy source net IDs because those IDs may refer to unrelated destination nets.

## Launch

Use Windows PowerShell 5.1 on a Windows desktop:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File .\Start-PourImporter.ps1
```

Optional command-line use:

```powershell
.\Merge-DipTracePours.ps1 -TargetPath .\original_board.dipxml `
  -SourcePath .\source_shapes.dipxml -OutputPath .\merged_board.dipxml `
  -SourceMode Shapes -TargetLayer 0
```

The command-line script also provides `-Clearance`, `-BoardClearance`, `-LineWidth`, `-LineSpacing`, `-MinimumArea`, `-SpokeWidth`, `-Priority`, `-DuplicateMode Allow` and `-AllowUnitConversion` switches. Default top-pour clearance, line width, spacing and spoke width are in inches; use -SettingsUnits to override.

## Safety and scope

- Only `/Source/Board/CopperPours` is modified. All other PCB design contents are retained by XML DOM processing (whitespace formatting can change).
- New pours receive sequential IDs. Existing pours are **not** renumbered. An existing nonsequential pour ID list causes an error.
- Matching outlines are skipped by default using normalized vertex sequences (rotation/reversal invariant, 6-decimal coordinate rounding). This is not a complete geometric-equivalence test: overlapping or geometrically equivalent polygons with different vertices may still both be added.
- XML input must be a full `Source Type="DipTrace-PCB"` board; DTDs are prohibited. Source and target units must match unless explicit conversion is allowed.
- Source shapes are limited to `Polygon` and `FillRect` with signal-plane layer designation. Lines, arcs, polylines and complex compound shapes are not automatically converted, because open or self-intersecting geometry may generate invalid pours.
- The source and target must be **aligned in their coordinate systems**. This tool can scale units but does not estimate or correct translation, rotation or mirroring.
- New pours default to `NetId=-1` unless automatic net assignment identifies a candidate. Do not assume they are electrically connected until nets and repouring are checked inside DipTrace.
- Existing output files are never overwritten, and neither input is modified.

## Related work and documentation

- [Original forum method and bulk ASCII script](https://diptrace.com/forum/viewtopic.php?t=13968)
- [DipTrace PCB XML format specification](https://www.diptrace.com/support/tutorials/xml_specs_PCB_html/), especially `<CopperPours>` and `<Shapes>`.
- `legacy/Export-CopperPours.ps1` is retained as a reference, not used by the XML GUI.

## Future improvements

Broader regression testing on fully unrouted, partially routed, multilayer and larger boards; exact pad and trace surface intersection; support for additional geometry and pad types; further profiling if larger designs warrant it. Current heuristics are not a substitute for DRC.

## Conversion reporting

Both interfaces report detected shapes by type, source pours, original destination pours, prepared/converted items, duplicates, invalid items with reasons, planned merges, actual merged/exported counts, elapsed time and verification results. A unique timestamped log is written alongside the selected output path once input/output path checks pass. The GUI streams progress and offers Analyze only and Verbose logging checkboxes. CLI equivalents: `-AnalyzeOnly` (no PCB output) and `-Verbose`. Analysis still requires a new output path for the log. Verification compares existing pour nodes and non-pour XML after whitespace normalization; it is not DipTrace DRC or schema validation. Windows conversion has been exercised; DipTrace DRC is still required.

## Auto Net Assignment

Enable the **Auto Net Assignment** GUI checkbox or `-AutoAssignNet` (optional; disabled by default). Only newly imported top-layer pours are analyzed. Existing pours, including isolated bottom copper, are preserved. Top-pour defaults are 0.020 inch clearance, 0.013 line width, 0.030 spacing and 0.013 spoke width, converted to destination units. Local clearance replaces net clearance.

### Evidence and decision order

1. Reconstruct top-side footprint pad centers using component position and rotation in radians, footprint offsets and destination pad NetId. Strict point-in-polygon testing excludes boundary centers. Group enclosed pads by net.
2. Collect top-layer routed trace segments from each net and ratlines whose endpoints resolve to same-net eligible pads. Split centerlines at polygon boundaries to measure contained length. Count segments with both endpoints inside. Estimated trace strip area is contained length times width, not exact copper area.
3. Assign a net with at least two enclosed pad centers and at least a 2:1 lead over the next candidate (or no competitor).
4. Otherwise assign a unique enclosed-pad candidate supported by an internal ratline.
5. Otherwise assign a single candidate net when it is the only overlapping route net and has positive routed trace length.
6. For exactly two candidates with one enclosed pad each, compute shortest Euclidean distance from each pad center to any polygon edge. Assign the deeper candidate only if its depth is at least 1.8 times the other and its advantage is at least 5% of the smaller polygon bounding-box dimension.
7. Otherwise leave the pour unassigned (NetId=-1).

Rules 4–6 always trigger review. Rule 3 triggers review if another net has an enclosed pad. Crossing rails and larger estimated trace area alone do not override pad evidence. No net names or reference designators are hardcoded. Routing is optional; missing evidence may leave a pour unresolved. These are heuristics, not proof of intent. Exact pad and trace surface intersection, bottom-side and through-hole handling, arcs and broader regression testing remain limitations.

### DRC inspection and logging

HIGH means unresolved; REVIEW means competing pad evidence or fallback assignment. Inspection lists pour ID, source item, layer, bounds, net names/IDs, reference designators, internal pad IDs, pad coordinates, boundary depths, trace and ratline lengths, estimated strip area and route IDs. Verbose includes all analyzed pours. Internal pad IDs may differ from displayed pin numbers. GUI log uses black background, red errors/high priority, yellow warnings, green successful assignments, blue progress and gray details; disk log is plain text. Repour and run DRC and connectivity checks.

### Sequential copper pour priorities

Optional GUI checkbox **Assign sequential pour priorities** or CLI:

```powershell
.\Merge-DipTracePours.ps1 -TargetPath .\original_board.dipxml -SourcePath .\source_shapes.dipxml -OutputPath .\merged_board.dipxml -AutoAssignNet -SequentialPriority -PriorityStart 100 -PriorityDirection LeftToRight -Verbose
```

Default start is 100; choose LeftToRight (ascending X) or RightToLeft (descending X). Sorting uses each successfully imported outline's bounding-box center in destination coordinates, with ascending Y then pour ID as deterministic ties. All newly imported layers participate; skipped duplicates do not consume numbers. Existing pours and IDs are unchanged. Disabled mode retains previous priority behavior. Existing priority collisions are logged as warnings, not silently renumbered. Analyze Only reports the planned assignments without exporting. Numeric order is not a guarantee of DipTrace fill precedence; verify the resulting priority values and repour in DipTrace.

## Performance and profiling

The importer keeps one buffered UTF-8 log stream open, flushes periodically and on warnings/completion, and disposes it even on failure. GUI scrolling and event pumping are throttled to approximately 100 ms while preserving every colored line. Pad and route bounding-box rejection skips only candidates that cannot intersect the pour; exact existing geometry tests and decision thresholds remain unchanged. PERF lines report initialization, conversion, net detection, priority, summary, export/verification and cumulative reporting milliseconds. Reporting time overlaps phase times; it is not additive. Benchmark with identical input files, options, output location and logging verbosity. Compare all new pour NetId and Priority values and DRC review decisions against the release baseline.

## v1.0.0 release validation

Measured December 2, 2026 on the PCL555A test design, with 128 pad evidence records and 134 route records. The optimized run used normal logging (not full verbose logging) and a network-drive path. Earlier production run: 49.66 s; optimized run: 6.936 s (86.0% lower elapsed time, approximately 7.16x speedup). These are observed runs, not controlled repeated benchmarks; timings vary with hardware, inputs, verbosity and storage.

| Check | Observed result |
|---|---|
| Imported top pours | 60/60 |
| Net assignments | 60 assigned, 0 unresolved; five previously ambiguous Net 10 assignments retained |
| DRC review flags | 12, expected |
| Invalid / duplicate items | 0 / 0 |
| Sequential priorities | 100–159, left to right |
| Exported pours | 61, including unchanged existing bottom pour |
| XML integrity verification | Passed |
| Initialization | 1.357 s |
| Conversion (including net detection) | 3.577 s |
| Net detection (subset of conversion) | 0.984 s |
| Priority assignment | 0.238 s |
| Export and verification | 1.678 s |

The release is validated on this test design, not every possible PCB. Review flagged pours, repour and run DipTrace DRC and connectivity checks before manufacturing. The final GUI label change does not alter the algorithms.

## v1.1 development: circular priority ordering

Six priority modes: LeftToRight, RightToLeft, Clockwise, Counterclockwise, OutsideIn, InsideOut. Circular center defaults to destination outline point extents; alternatively select the actual DipTrace origin from Settings/Origin. Source outline is not required. Displayed origin differences warn but never translate polygons. For arcs whose extrema are not stored as points, verify the calculated center. Angular start defaults to 12 o'clock; choose 3, 6 or 9 o'clock. Radial modes complete equal-width radial bands in the selected rotation direction before moving to the next band. Default five bands, adjustable 1–100; these are geometric bands, not automatic physical ring detection. CLI: -CircularCenter Outline|Origin, -StartAngle 0|90|180|270, -RadialRotation Clockwise|Counterclockwise, -RadialBands 5. Existing pours and net detection unchanged. Review logs and verify in DipTrace.

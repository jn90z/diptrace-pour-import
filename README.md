# DipTrace Copper Pour Importer

A Windows PowerShell 5.1 GUI and command-line tool for converting DXF-derived shapes into copper pours and merging them into an existing DipTrace PCB Layout XML (.dipxml) design. It replaces the manual ASCII copy-and-paste step of the [original forum workaround](https://diptrace.com/forum/viewtopic.php?t=13968).

**Version: v1.2.0** — tested with DipTrace 5.3 and Windows PowerShell 5.1.

## Disclaimer and Trademark Notice

DipTrace Copper Pour Importer is an independently developed, third-party open-source utility. It is not affiliated with, endorsed by, sponsored by, or officially supported by DipTrace or its developers.

The DipTrace name and associated trademarks are the property of their respective owners. References to DipTrace are used solely to identify software compatibility and interoperability.

Users are responsible for verifying generated PCB designs, copper pour assignments, electrical connectivity and design rule compliance before manufacturing.

See [NOTICE.md](NOTICE.md) for attribution and licensing information.

## Features

- Convert closed polygon and filled rectangle shapes into copper pours, or import existing pour outlines.
- Automatically suggest destination nets using pad locations, ratlines, routed traces and polygon boundary depth.
- Configure copper clearance, line width, spacing and spoke width.
- Assign sequential priorities horizontally, clockwise, counterclockwise or in radial sweeps.
- Skip duplicate outlines, optionally convert units, and preview changes without exporting.
- View color-coded progress, detailed net decisions, targeted DRC review flags and performance logs.
- Verify that existing pours and all non-pour XML remain unchanged, apart from formatting.

## Quick start

1. Prepare closed, aligned copper outlines in your CAD drawing and export DXF.
2. In a **new blank DipTrace PCB Layout**, choose **File > Import > DXF**. Select the correct units, **Import Mode: Add**, **Convert to: Top**, **Fill closed areas** and **Embedded Polygons**.
3. Inspect the imported shapes and export the temporary layout as DipTrace XML (for example, `source_shapes.dipxml`).
4. Separately export your complete destination PCB as DipTrace XML (for example, `original_board.dipxml`).
5. Extract the ZIP from a tagged GitHub release and launch the GUI from Windows PowerShell:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File .\Start-PourImporter.ps1
```

6. Select the destination board, source XML and a new output filename. Leave Source Type on Auto unless you need to override it. Layer ID 0 normally represents top copper; verify it for your board.
7. Auto Net Assignment and sequential priorities are enabled by default in the GUI; disable either if desired. Configure settings, then click **Merge copper pours**. Analyze Only previews the merge without writing a PCB.
8. Open the merged XML in DipTrace. Check alignment, nets, priorities and thermal settings, repour the copper, run DRC and connectivity checks, then save as a native .dip file.

Source and destination geometry must share a coordinate system. Unit conversion does not correct translation, rotation or mirroring.

## Copper settings

Default dimensions for converted shapes:

| Setting | Inches |
|---|---:|
| Clearance | 0.020 |
| Line width | 0.013 |
| Line spacing | 0.030 |
| Spoke width | 0.013 |

These dimensions are converted to destination units. Local clearance is used instead of net clearance. Source files containing existing copper pours can also be imported using Auto or Pours mode; their outlines and most fill settings are retained, but source net IDs and generated fill regions are not reused.

## How automatic net assignment works

The **Geometric Evidence Net Assignment** algorithm (v1.0.0) implements the decision hierarchy below. See [the algorithm specification](NET-ASSIGNMENT.md) for its interface, methodology and attribution.

Auto Net Assignment is enabled by default in the GUI, optional in the CLI, and analyzes newly imported top-layer pours only. Existing pours are not reassigned.

### Evidence collection

The importer reconstructs destination footprint pad centers from component positions, rotations and pad offsets. It groups centers strictly inside each polygon by destination net, excluding points on the boundary. It also measures routed trace and same-net ratline centerline containment, counts internal endpoints and estimates trace strip area from contained length multiplied by width.

### Decision order

The first applicable rule wins:

| Step | Decision |
|---|---|
| 1 | Assign a net with at least two enclosed pad centers and a 2:1 lead over the next candidate, or no competitor. |
| 2 | Otherwise, assign the unique enclosed-pad candidate supported by a ratline with both endpoints inside the polygon. |
| 3 | Otherwise, assign a single enclosed-pad candidate if it is the only overlapping route net and has positive contained trace length. |
| 4 | Otherwise, when exactly one pad center is enclosed, assign its net if its positive contained trace length and estimated strip area both strictly exceed every competing route net. |
| 5 | Otherwise, for exactly two candidates with one enclosed pad each, assign the deeper pad only if its nearest-edge distance is at least 1.8 times the other and its advantage is at least 5% of the smaller polygon bounding-box dimension. |
| 6 | Otherwise, leave the pour unassigned. |

Step 1 requires review if another net has an enclosed pad. Steps 2–5 always require review. Crossing traces or larger estimated copper area alone do not determine the winner. No net names or component designators are hardcoded.

These are conservative heuristics, not proof of electrical or thermal intent. The designer must review ambiguous assignments and may override them in DipTrace.

### Review and diagnostics

- **HIGH:** unresolved net assignment.
- **REVIEW:** competing pad evidence or a fallback assignment.
- Verbose logging includes all analyzed pours, pad references and internal IDs, coordinates, bounds, boundary depths, trace and ratline measurements, and decision reasons.

Internal pad IDs may differ from displayed pin numbers. Trace strip area is an estimate, not exact copper surface intersection.

## Sequential priorities

Enable **Assign sequential pour priorities** to number newly imported pours starting at 100 (configurable).

Horizontal ordering uses polygon bounding-box center X, with ascending Y and pour ID as deterministic tie breakers. Circular ordering supports clockwise and counterclockwise sweeps, and outside-to-center or center-to-outside radial bands (default five). Select automatic center from destination outline points or the displayed DipTrace origin, and start at 12, 3, 6 or 9 o'clock. Radial modes sweep each band in the selected rotation direction. Coordinates are never translated; outline points may not capture non-cardinal arc extrema. Existing pours are unchanged, skipped duplicates do not consume numbers, and collisions with existing priorities are reported. Verify actual fill precedence in DipTrace.

## Command-line usage

```powershell
.\Merge-DipTracePours.ps1 -TargetPath .\original_board.dipxml `
  -SourcePath .\source_shapes.dipxml -OutputPath .\merged_board.dipxml `
  -AutoAssignNet -SequentialPriority -PriorityStart 100 `
  -PriorityDirection LeftToRight -Verbose
```

Use `-AnalyzeOnly` for a preview, `-AllowUnitConversion` to explicitly permit differing units, and `-DuplicateMode Allow` to permit matching outlines. Run `Get-Help .\Merge-DipTracePours.ps1 -Full` for parameter syntax. Copper dimensions default to inches; use `-SettingsUnits` to override.

## Safety and limitations

- Neither input is modified, and existing output files are never overwritten.
- Only the destination CopperPours section is changed. Existing pours and IDs are preserved; nonsequential existing IDs are rejected.
- Duplicate detection normalizes vertex order and direction with six-decimal coordinate rounding; it is not a full geometric-equivalence or overlap test.
- Inputs must be complete DipTrace PCB XML documents. DTDs are prohibited.
- Shape conversion supports Polygon and FillRect shapes on signal/plane layers, not open lines, arcs or arbitrary compound geometry.
- Automatic assignment currently uses eligible top-side pad centers and route centerlines, not exact pad or trace surfaces. Bottom-side and through-hole evidence and curved geometry have limited support.
- XML verification is not schema validation, electrical validation or DipTrace DRC.

## Logging and performance

Each run writes a unique timestamped log alongside the selected output path, including Analyze Only runs. Logs report conversion counts, duplicates, invalid items, net decisions, review flags, priorities, elapsed time and XML verification. The GUI streams color-coded diagnostics; disk logs are plain text.

Buffered logging and geometry bounding-box rejection reduce processing overhead without changing the net decision rules. PERF entries report initialization, conversion, net detection, priority assignment and export verification. Reporting and net detection timings overlap other phases and should not be added together.

## Validation and development

The stable release has been exercised on production-style PCB XML, including a 60-pour top-layer import with an existing bottom pour preserved. The optimized run completed in approximately 7 seconds versus approximately 50 seconds in an earlier run on the same design. These are observed timings, not controlled benchmarks or guarantees.

v1.1.0 adds circular ordering, bounded GUI log history, resource cleanup and priority range guards. All six ordering modes were exercised.

Always verify the imported design in DipTrace before manufacturing.

## References

- [Original DXF-to-pour forum method](https://diptrace.com/forum/viewtopic.php?t=13968)
- [DipTrace PCB XML specification](https://www.diptrace.com/support/tutorials/xml_specs_PCB_html/)
- `legacy/Export-CopperPours.ps1` — original ASCII workflow reference.

## Coordinate alignment (development)

Preserve is the default. Preflight compares top-pad containment for unchanged coordinates and XML-origin translation, and reports polygons outside stored outline bounds. Select Align XML origins only after checking the evidence. Manual offsets are in destination XML units. Coordinates are transformed as source × unit factor + offset before duplicate detection, net assignment and priority ordering. Origin translation that reduces pad containment is rejected. Analyze Only can preview the result. Outline bounds are based on stored points, not exact arc extrema. Different displayed origins do not necessarily indicate misalignment.

## v1.2.0 — second release

Adds explicit coordinate alignment (preserve by default, XML origins or manual offset), partial pad coverage, weighted Geometric Evidence Net Assignment with legacy comparison, compiled geometry and conservative spatial indexing. Latest Windows regression runs assigned 60/60 and 240/240 imported pours with zero algorithm disagreements and 12 and 4 review flags respectively. Combined runtime fell from 236.30 s to 54.75 s relative to the initial weighted engine (76.8% reduction). Timings are observed, not controlled guarantees. Circular and offset-board regression testing on the final build remains outstanding. Always repour and run electrical DRC in DipTrace. Independent project; not affiliated with or endorsed by DipTrace or Novarm.

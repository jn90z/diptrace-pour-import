# DipTrace Copper Pour Importer

[![Latest release](https://img.shields.io/github/v/release/jn90z/diptrace-pour-import)](https://github.com/jn90z/diptrace-pour-import/releases/latest) [![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE) [![PowerShell 5.1](https://img.shields.io/badge/PowerShell-5.1-blue)](https://learn.microsoft.com/powershell/)

A Windows PowerShell GUI and command-line utility that converts DXF-derived shapes into copper pours and merges them into existing DipTrace PCB Layout XML (.dipxml) designs. It replaces the manual ASCII copy-and-paste step of the [original forum workaround](https://diptrace.com/forum/viewtopic.php?t=13968).

**Source version: v1.2.1** — prepared for release. See [latest published release](https://github.com/jn90z/diptrace-pour-import/releases/latest). Compatibility: DipTrace 5.3 and Windows PowerShell 5.1.

## Features

- Import closed polygons, filled rectangles or existing copper pour outlines.
- Weighted Geometric Evidence Net Assignment v2.0 using pad centers, sampled pad coverage, ratlines, traces and boundary depth.
- Explicit coordinate alignment: preserve coordinates, align XML origins or apply manual offsets.
- Configurable copper dimensions and horizontal, angular or radial priority ordering.
- Duplicate detection, optional unit conversion and Analyze Only preview.
- Color-coded GUI diagnostics, targeted review flags and timestamped logs.
- Compiled C# geometry, cached pad samples and spatial indexing with PowerShell fallback.
- Automatic selective pouring: assigned new pours open filled; unassigned new pours remain outlines.
- Output verification preserving existing pours and non-pour XML apart from formatting, and checking new pour states.

## Download and installation

Download the [latest published release](https://github.com/jn90z/diptrace-pour-import/releases/latest) or the [current main branch ZIP](https://github.com/jn90z/diptrace-pour-import/archive/refs/heads/main.zip) for v1.2.1 testing. Extract the source ZIP and keep both PowerShell scripts together. Windows PowerShell 5.1 and DipTrace PCB Layout are required; no separate geometry library is needed.

## Quick start

1. Prepare closed, aligned copper outlines in your CAD drawing and export DXF.
2. In a **new blank DipTrace PCB Layout**, choose **File > Import > DXF**. Select the correct units, **Import Mode: Add**, **Convert to: Top**, **Fill closed areas** and **Embedded Polygons**.
3. Inspect the imported shapes and export the temporary layout as DipTrace XML (for example, `source_shapes.dipxml`).
4. Separately export your complete destination PCB as DipTrace XML (for example, `original_board.dipxml`).
5. In File Explorer, open the extracted release folder, right-click `Start-PourImporter.ps1`, and select **Run with PowerShell**. On Windows 11, you may need to select **Show more options** first. Keep both PowerShell scripts in the same folder. If Windows blocks the downloaded script, check its Properties for an **Unblock** option and use it only if you trust the downloaded release. Follow any applicable organizational execution-policy restrictions.
6. Select the destination board, source XML and a new output filename. Leave Source Type on Auto unless you need to override it. Layer ID 0 normally represents top copper; verify it for your board.
7. Auto Net Assignment and sequential priorities are enabled by default in the GUI; disable either if desired. Configure settings, then click **Merge copper pours**. Analyze Only previews the merge without writing a PCB.
8. Open the merged XML in DipTrace. Assigned new pours should open filled and unassigned new pours should remain outlines. Check alignment, nets, priorities and thermal settings, repour as needed, run DRC and connectivity checks, then save as a native .dip file.

Check coordinate alignment before merging. Translation can be corrected explicitly using the alignment options below; rotation and mirroring are not corrected.


## Import process flow

![Import process flowchart](docs/diagrams/import-process-flow.svg)

[Open full-size SVG](docs/diagrams/import-process-flow.svg) · [Editable Graphviz source](docs/diagrams/import-process-flow.dot)

## Geometric Evidence Net Assignment v2.0

The Geometric Evidence Net Assignment (GENA) algorithm is independently versioned: weighted v2.0 is authoritative, while legacy v1.0.0 runs alongside it for comparison. Application releases and algorithm versions are separate.

Decision workflow:

1. Collect geometric evidence from eligible pads, ratlines and traces within each pour.
2. Group evidence by candidate net and normalize each scoring factor.
3. Calculate weighted scores and evaluate eligibility, minimum score and winning margin.
4. Apply the documented boundary-depth exception where applicable.
5. Assign the selected net or leave the pour unresolved; flag uncertain assignments and legacy disagreements for review.

| Evidence | Weight |
|---|---:|
| Ratline connectivity | 35 |
| Qualifying pad surface coverage | 25 |
| Enclosed pad centers | 20 |
| Direct trace connectivity | 10 |
| Routed copper containment | 7 |
| Boundary depth | 3 |

### Net assignment decision flow

![Weighted net assignment decision flowchart](docs/diagrams/net-assignment-flow.svg)

[Open full-size SVG](docs/diagrams/net-assignment-flow.svg) · [Editable Graphviz source](docs/diagrams/net-assignment-flow.dot)

### Scoring scale and normalization

Each evidence factor is scaled from 0 to 1 and multiplied by its weight. The sum produces a theoretical score from 0 to 100 points per candidate net, not a probability or percentage confidence.

- Ratline and direct trace connectivity are binary (0 or 1) when qualifying connectivity is present.
- Pad center counts and summed qualifying pad coverage are divided by the highest candidate value, with a denominator of at least 1. Only pads with at least 40% sampled coverage contribute to the coverage score.
- Routed containment averages the normalized contained trace length and estimated strip area; boundary depth is normalized against the deepest candidate's mean pad depth.
- Pad coverage uses a 16 × 16 sampling grid for supported shapes. Direct endpoint connectivity based on coverage requires at least two qualifying pads on the same net, at least one pad with 70% coverage in that group, and positive contained route length. Internal ratlines can also qualify when at least two pad centers are enclosed.

### Assignment and review conditions

A candidate is eligible if it has at least two enclosed pad centers, qualifying ratline or direct trace connectivity, or one enclosed pad center with positive contained trace length on its own net.

Normally, the highest-scoring candidate must be eligible, score at least **20 points**, and lead the next candidate by at least **5 points**. Otherwise the pour remains unassigned, subject to the boundary-depth exception below.

Review is required when the accepted score is below 45, the lead is below 15 points, another candidate has meaningful pad or endpoint connectivity evidence, or the weighted and legacy decisions disagree.

For exactly two enclosed single-pad nets without qualifying endpoint connectivity, an eligible deeper-pad candidate may override the normal scoring decision if its depth is at least 1.8 times the competing depth and the difference is at least 5% of the smaller polygon bounding-box dimension. This exception always requires review.

These are geometric heuristics, not proof of electrical or thermal intent.

Auto Net Assignment is enabled by default in the GUI and optional in the CLI. It analyzes newly imported top-layer pours only; existing pours are not reassigned. No net names or component designators are hardcoded.

See [NET-ASSIGNMENT.md](NET-ASSIGNMENT.md) for the detailed methodology, legacy rules, thresholds, limitations and attribution.

## Selective copper pouring (v1.2.1)

| Newly imported pour | Initial state in DipTrace |
|---|---|
| Assigned to a net (including review-flagged assignments) | Poured |
| Unassigned or automatic assignment disabled | Unpoured |

Existing destination pours retain their original state. The exporter sets and verifies both `Poured` and `RegionsDone` attributes. This provides a visual check on first open, not a substitute for electrical verification.

## Coordinate alignment

| Mode | Behavior |
|---|---|
| Preserve (default) | Retain source coordinates after unit conversion. |
| Align XML origins | Apply destination origin minus scaled source origin. |
| Manual offset | Apply user-entered X/Y offsets in destination XML units. |

Preflight compares eligible pad containment and stored outline bounds. Origin translation that reduces pad containment is rejected. Different displayed origins do not necessarily mean geometry is misaligned. Analyze Only can preview the result. Translation occurs before duplicate detection, net assignment and priority ordering. Stored outline bounds may not capture exact arc extrema.

## Copper settings

Default dimensions for converted shapes:

| Setting | Inches |
|---|---:|
| Clearance | 0.020 |
| Line width | 0.013 |
| Line spacing | 0.030 |
| Spoke width | 0.013 |

These dimensions are converted to destination units. Local clearance is used instead of net clearance. Source files containing existing copper pours can also be imported using Auto or Pours mode; their outlines and most fill settings are retained, but source net IDs and generated fill regions are not reused.

## Sequential priorities

Enable **Assign sequential pour priorities** to number newly imported pours starting at 100 (configurable).

Horizontal ordering uses polygon bounding-box center X, with ascending Y and pour ID as deterministic tie breakers. Circular ordering supports clockwise and counterclockwise sweeps, and outside-to-center or center-to-outside radial bands (default five). Select automatic center from destination outline points or the displayed DipTrace origin, and start at 12, 3, 6 or 9 o'clock. Radial modes sweep each band in the selected rotation direction. Priority ordering itself does not translate coordinates; outline points may not capture non-cardinal arc extrema. Existing pours are unchanged, skipped duplicates do not consume numbers, and collisions with existing priorities are reported. Verify actual fill precedence in DipTrace.

## Command-line usage

```powershell
.\Merge-DipTracePours.ps1 -TargetPath .\original_board.dipxml `
  -SourcePath .\source_shapes.dipxml -OutputPath .\merged_board.dipxml `
  -AutoAssignNet -SequentialPriority -PriorityStart 100 `
  -PriorityDirection LeftToRight -Verbose
```

Use `-AnalyzeOnly` for a preview, `-AllowUnitConversion` to explicitly permit differing units, and `-DuplicateMode Allow` to permit matching outlines. Run `Get-Help .\Merge-DipTracePours.ps1 -Full` for parameter syntax. Copper dimensions default to inches; use `-SettingsUnits` to override.


## Performance and validation

Observed Windows regression timings relative to the initial weighted development engine (not the previous published release):

| Board | Imported pours | Initial weighted | v1.2.0 engine | Reduction |
|---|---:|---:|---:|---:|
| Sample 1 | 60 | 27.48 s | 10.08 s | 63.3% |
| Sample 2 | 240 | 208.83 s | 44.66 s | 78.6% |
| Combined | 300 | 236.30 s | 54.75 s | 76.8% |

Both latest linear-board tests assigned all 300 imported pours with zero legacy/weighted disagreements; review flags were 12 and 4 respectively. These are observed timings, not controlled benchmarks or guarantees. A separate circular-board test with 388 imported pours confirmed selective pour-state rendering in DipTrace using a modified XML export. The v1.2.1 circular-board engine regression subsequently exported all 388 pours (378 assigned/poured, 10 unresolved/unpoured; 97.42% assignment rate), with zero invalid shapes or duplicates and successful XML and pour-state verification. Origin alignment improved eligible pad containment from 0/388 to 388/388. Runtime was 188.84 seconds; 385 pours were flagged for review and 11 legacy/weighted decisions differed. Electrical correctness and DRC are not established by this test. Additional offset-board and existing-pour regression coverage remains outstanding. The timing table above describes v1.2.0, not a new benchmark.

## Logging and diagnostics

Each run writes a unique timestamped log, including Analyze Only runs. Logs include conversion counts, duplicates, invalid items, net decisions, review flags, priorities, planned and exported poured/unpoured counts, elapsed time and XML verification. HIGH indicates unresolved assignment; REVIEW identifies assignments needing inspection. Verbose mode adds geometric evidence details. Internal pad IDs may differ from displayed pin numbers.

PERF entries report initialization, conversion, net detection, priority assignment, export verification and process resource telemetry. Reporting and net detection timings overlap other phases and should not be added together. Compiled geometry and spatial indexing reduce overhead without intentionally changing assignment rules.

## Safety and limitations

- Neither input is modified, and existing output files are never overwritten.
- Only the destination CopperPours section is changed. Existing pours and IDs are preserved; nonsequential existing IDs are rejected.
- Duplicate detection normalizes vertex order and direction with six-decimal coordinate rounding; it is not a full geometric-equivalence or overlap test.
- Inputs must be complete DipTrace PCB XML documents. DTDs are prohibited.
- Shape conversion supports Polygon and FillRect shapes on signal/plane layers, not open lines, arcs or arbitrary compound geometry.
- Automatic assignment currently uses eligible top-side pad centers, sampled supported pad surfaces and route centerlines, not exact copper surface intersections. Bottom-side and through-hole evidence and curved geometry have limited support.
- XML verification is not schema validation, electrical validation or DipTrace DRC.

## Disclaimer and Trademark Notice

DipTrace Copper Pour Importer is an independently developed, third-party open-source utility. It is not affiliated with, endorsed by, sponsored by, or officially supported by DipTrace or its developers.

The DipTrace name and associated trademarks are the property of their respective owners. References to DipTrace are used solely to identify software compatibility and interoperability.

Users are responsible for verifying generated PCB designs, copper pour assignments, electrical connectivity and design rule compliance before manufacturing.

See [NOTICE.md](NOTICE.md) for attribution and licensing information.

## References

- [Original DXF-to-pour forum method](https://diptrace.com/forum/viewtopic.php?t=13968)
- [DipTrace PCB XML specification](https://www.diptrace.com/support/tutorials/xml_specs_PCB_html/)
- `legacy/Export-CopperPours.ps1` — original ASCII workflow reference.


## License

[MIT License](LICENSE). See [NOTICE.md](NOTICE.md) for attribution and third-party notices.

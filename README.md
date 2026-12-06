# DipTrace Copper Pour Importer — XML compatibility and engineering improvements

**Development branch:** `feature/coordinates`  
**Comparison baseline:** [v1.2.1](https://github.com/jn90z/diptrace-pour-import/releases/tag/v1.2.1), commit `0b96c240` (main)  
**Release candidate:** v1.3.0 (unpublished; full production verification pending).

[![Regression workflow](https://github.com/jn90z/diptrace-pour-import/actions/workflows/geometry-regression.yml/badge.svg?branch=feature%2Fcoordinates)](https://github.com/jn90z/diptrace-pour-import/actions/workflows/geometry-regression.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

This branch extends the Windows PowerShell 5.1 importer for DipTrace PCB Layout XML. Its goals are more faithful geometric evidence, safer handling of unsupported XML, lower computational and memory overhead, stronger destination preservation, and reproducible validation. It is a development candidate, not a new published release.

**Status:** Synthetic Windows regression tests pass. Production DipTrace 5.3 export compatibility, assignment accuracy, GUI behavior and performance gains remain to be validated. No production designs or logs are included.

## v1.3.0 release-candidate verification status

The initialization stage is instrumented with per-stage timings (fingerprint
compilation, destination load, baseline hash/snapshots, source load, pad
evidence, route evidence, spatial index and alignment preflight).
The private benchmark utility records those stage values alongside the
process peak working set, private memory, assignments and planned pour states.
Its CSV output includes per-version medians and a required PCB preservation
verification status. Export and verification duration is also captured. Older stable builds may leave new metrics empty; missing values are not zero.

The [Windows regression workflow](https://github.com/jn90z/diptrace-pour-import/actions/runs/47603220788) passed at coordinate refactoring commit `29839a7`. Full production GUI testing, actual 5.3 import/repour, net-by-net validation, comparative performance measurements and DRC sign-off remain release gates.
See [production release checklist](docs/PRODUCTION-VALIDATION.md).

## 1. Summary compared with v1.2.1

| Area | v1.2.1 baseline | Development branch |
|---|---|---|
| Input geometry | Existing polygon/rectangle/pour import | Additional coordinate spelling, ring validation, conservative curved-outline rejection |
| Trace evidence | Straight-segment evidence | Ending-point attributes, jumper filtering, supported three-point arc reconstruction |
| Ratlines | Pad-based endpoints | Stored coordinates when present, validated fallback to pad anchors |
| Pad evidence | Basic supported surface shapes | Offset copper, custom polygon and compound terminal sampling; conservative layer filtering |
| GENA | Weighted v2 plus legacy comparison | Same decision policy, expanded evidence and reduced repeated aggregation |
| Memory | Existing compiled geometry, spatial index and sample caches | Shared style/footprint templates, local samples, streaming fingerprints, fewer transformed arrays |
| Preservation | Existing pour and non-pour verification | SHA-256 streaming non-pour fingerprint, existing pour snapshots, explicit immutable-object contract |
| GUI | Color-coded log and child process | Frozen inputs during execution, captured analysis mode, restored control state, clearer event handlers |
| Testing | Release regression results | Automated synthetic geometry, XML, scoring, merge, safety and benchmark tests |
| Performance measurement | Manual timing/log review | Local repeatable stable/development benchmark and CSV reports |

## Coordinate correction and export safety

The CLI and GUI support additional scaling about the source XML origin, manual offsets in destination units, and Preserve, Origins or Manual alignment. Use Analyze Only before exporting when coordinate systems differ. Suspected 25.4x scale mismatches are advisory; unsafe alignment blocks export unless explicitly overridden.

New exports are staged in the destination directory and verified before publication. Existing files are never overwritten. Optional review CSVs describe planned assignment decisions, including unresolved pours. Sequential priorities are verified for uniqueness and range; synthetic integration tests exercise all six ordering directions.

Private production fixtures and results are intentionally excluded from the repository.

## 2. XML parsing and geometry validation

- Accept source shape coordinates in Point or Item elements.
- Validate requested destination copper layer against the parsed layer IDs.
- Scale imported linear pour settings during unit conversion, including clearance, board clearance, line width, line spacing and spoke widths; scale minimum island area quadratically. Existing top-layer setting overrides remain in effect.
- Validate finite polygon coordinates, minimum vertex count, nonzero area, zero-length edges, adjacent backtracking and nonadjacent intersections. Handle repeated closing vertices in validation.
- Reject unsupported curved incoming pour boundaries rather than silently replacing them with straight lines.
- Provide compiled ring validation with a PowerShell fallback.
- Improve invalid setting, layer, polygon and output-count diagnostics.

These changes implement specific XML interpretations. Synthetic fixtures demonstrate behavior for the supported representations; they do not establish exhaustive compliance with every DipTrace serializer revision.

## 3. Electrical and geometric evidence

### Trace and ratline handling

- Read segment layer and width from the ending point rather than the starting point.
- Filter non-top and unsupported jumper segments.
- Reconstruct supported three-point trace arcs through their middle point with bounded chord subdivision (nominal tolerance 0.001 mm converted to document units). Reject inconsistent segment metadata and unsupported arcs conservatively.
- Preserve original trace identity and avoid counting artificial subdivision endpoints as independent internal trace endpoints.
- Validate direct trace endpoint references against existing pads and owning net; accept supported textual and numeric endpoint representations.
- Use stored ratline endpoint coordinates when available. Fall back to the corresponding pad only when both coordinates are absent; reject incomplete or nonfinite coordinates.
- Reuse positively clipped routes for direct connectivity instead of clipping them twice.

All of this is temporary evidence processing, not PCB routing or repair.

### Pad coverage

- Normalize supported numeric and textual pad shape representations.
- Reuse footprint pad lookup and local coordinate templates.
- Account for supported through-pad and layer restrictions conservatively; top-side evidence remains the focus.
- Separate electrical pad anchor from shifted copper surface center. Apply supported offsets in the pad's local rotated coordinate frame.
- Add sampled coverage for supported straight custom polygon pads.
- Generate primitive rings for rectangles, ellipses, obrounds and rounded rectangles.
- Estimate compound pad coverage by sampling the union of supported main and secondary terminal shapes in a shared local frame. Overlapping terminal areas are counted once.
- Include shifted and custom/compound geometry in conservative spatial bounds.
- Report unsupported nearby pad geometry and retain center-only evidence where appropriate rather than inventing a surface.

Custom and compound coverage uses deterministic sampling, not exact area integration. **Union sampling is not a Boolean union of imported copper pours.** Imported overlapping pours remain separate.

## 4. GENA decision policy

The weighted Geometric Evidence Net Assignment v2.0 remains authoritative. Legacy v1.0 comparison remains diagnostic. No new trained model or GENA v3 classifier is introduced.

| Evidence | Weight |
|---|---:|
| Ratline connectivity | 35 |
| Qualifying pad surface coverage | 25 |
| Enclosed pad centers | 20 |
| Direct trace connectivity | 10 |
| Routed copper containment | 7 |
| Boundary depth | 3 |

The existing eligibility rules, minimum score of 20, minimum winning margin of 5, boundary-depth exception and review criteria remain in place. Coverage qualification and direct connectivity thresholds remain unchanged. Improved evidence extraction can nevertheless change assignments and review flags.

Per-net coverage totals, first coverage records, pad groups, connectivity and depth records are indexed once instead of repeatedly filtering collections. Route IDs use a hash set to avoid repeated array growth and membership scans. Shared evidence is collected once for the weighted and legacy classifiers.

See [NET-ASSIGNMENT.md](NET-ASSIGNMENT.md) for the algorithm background. Its baseline descriptions should be read together with this branch's evidence changes.

## 5. Performance and memory engineering

| Improvement | Intended effect |
|---|---|
| Lazy per-pattern pad dictionaries | Avoid repeated XML pad lookup |
| Cached local pad templates and style geometry | Reduce repeated parsing and coordinate preparation |
| Shared local primitive samples | Avoid regenerating identical sample grids |
| Direct transformed coverage for custom/compound pads | Avoid materializing a transformed sample array for each pad |
| Conservative spatial bounds | Retain candidate discovery for shifted and extended copper |
| Generic route lists and route ID hash sets | Reduce array copying and repeated membership scans |
| Reuse clipped route results | Reduce redundant geometric intersection work |
| Per-net evidence indexes | Reduce repeated PowerShell pipeline filtering |
| Compiled ring validation | Reduce interpreted geometry overhead |
| Streaming non-pour fingerprint | Avoid retaining a complete baseline XML clone and large serialized strings |
| Consolidated existing-pour traversal | Collect canonical snapshots and priorities in one pass |
| Outline bounds and origin reuse | Avoid repeated coordinate arrays and circular-priority lookups |
| Early source XML reference cleanup | Allow garbage collection before export verification, without forcing collection |
| Reused verification node list | Avoid duplicate XPath queries and array allocation while retaining integrity checks |

The compiled geometry engine and fallback approach from the baseline are retained. Standard pad transformed samples remain cached; custom and compound coverage trades repeated coordinate transformation for lower retained memory. Existing diagnostic telemetry includes process memory and garbage collection information.

These are implemented optimizations, not measured production speedup claims. Compare elapsed time and peak working set against v1.2.1 using identical boards and settings before publishing performance figures.

## 6. Mandatory PCB preservation contract

The destination PCB is read-only evidence except for the addition of new copper pours.

- Never move or modify existing components, pads, traces, vias, ratlines, nets, footprints, layer definitions, board outline or origin.
- Never create or edit destination nets. Assign only an existing destination net ID to an incoming pour.
- Apply alignment exclusively to incoming geometry.
- Preserve existing pours and their original properties and fill states.
- Never overwrite either input or an existing output file.
- Export a separate XML file and verify existing pour snapshots and non-pour content.

The new fingerprint implementation temporarily excludes the copper-pour container, streams normalized XML into SHA-256, and restores the container in its original location. Compiled and PowerShell implementations are tested for parity. Formatting-only differences are not treated as electrical changes.

Selective pouring from v1.2.1 remains: assigned new pours are marked poured, unresolved or assignment-disabled new pours remain outlines. Assigned pours may still require manual review. Existing pour state is preserved.

## 7. GUI and maintainability

- Freeze input controls during a merge while retaining diagnostic and progress display.
- Restore each control's previous enabled state on completion or failure.
- Capture Analyze Only mode before execution to avoid inconsistent completion messages.
- Retain child-process isolation and reentry/form-closing protection.
- Recognize unresolved assignments and DRC review summaries in warning status.
- Extract alignment control updates and standardize internal helper names.
- Improve comments for geometry conventions, scoring, XML fingerprinting and event lifecycle.
- Name numerical constants without changing their values; remove redundant locals and repeated lookups.
- Retain public CLI options, defaults and the existing two-script deployment model.

Interactive GUI behavior still needs Windows desktop validation.

## 8. Repository structure and change inventory

The runtime remains `Merge-DipTracePours.ps1` (CLI engine) and `Start-PourImporter.ps1` (GUI). The branch adds Windows CI, XML implementation notes, production validation guidance, geometry and XML helper tests, integration tests and a local benchmark utility. See the live comparison below for current file and line counts rather than a historical snapshot.

Existing baseline documentation, license and legacy implementation remain in the repository. The new test and documentation directories supplement rather than replace the runtime scripts.

[Full release-to-branch comparison](https://github.com/jn90z/diptrace-pour-import/compare/v1.2.1...feature/coordinates)

## 9. Automated validation

The Windows GitHub Actions workflow runs:

1. Embedded C# compilation and geometry regression: ring validity, arc subdivision, primitive bounds/area, union sampling and transformed coverage equivalence.
2. XML helpers: unit conversions, ratline endpoint handling, fingerprint parity and mutation detection, weighted scoring and ambiguity.
3. Synthetic end-to-end merges: automatic assignment, selective pour state, offsets, custom polygons, compound and rotated terminals, layer filtering, numeric trace endpoints, independent ratline evidence, existing PCB preservation, protected paths and Analyze Only.
4. Release candidate packaging: an explicit runtime/documentation allowlist, archive extraction and SHA-256 verification. The local benchmark utility is available separately; it is not run by this branch's CI.
5. PowerShell parser and PSScriptAnalyzer 1.24.0 checks for engine and GUI. Syntax and analyzer errors fail CI; warnings and informational findings are reported.

[Verified Windows regression including benchmark enhancements](https://github.com/jn90z/diptrace-pour-import/actions/runs/47412643990) · [Current branch workflow runs](https://github.com/jn90z/diptrace-pour-import/actions/workflows/geometry-regression.yml)

The engine cleanup reduced analyzer findings from 36 to 27 (zero errors, seven warnings, twenty informational findings at the verified cleanup checkpoint). Remaining warnings include internal state-changing helpers, intentional diagnostic output and a public Priority parameter used indirectly. They are not suppressed wholesale.

## 10. Installation and production validation

For a runtime-only candidate, open a successful [GitHub Actions run](https://github.com/jn90z/diptrace-pour-import/actions/workflows/geometry-regression.yml) and download the `DipTrace-PourImporter-v1.3.0-rc` artifact. It contains the runtime ZIP and its SHA-256 checksum. The full development checkout is required for tests and linked development documentation.

Download the [development ZIP](https://github.com/jn90z/diptrace-pour-import/archive/refs/heads/feature/coordinates.zip) and extract separately from the [stable release](https://github.com/jn90z/diptrace-pour-import/releases/tag/v1.2.1). Keep the two runtime scripts together. Windows PowerShell 5.1 and DipTrace PCB Layout are required; PSScriptAnalyzer is a CI dependency, not a runtime requirement.

Import the DXF into a blank DipTrace PCB Layout with correct units, Add mode, Top conversion, Fill closed areas and Embedded Polygons. Export source XML and separately export the original destination PCB. Run Start-PourImporter.ps1, choose both inputs and a new output path, confirm alignment and settings, and use Analyze Only if desired. Open the result in DipTrace, review assignments and clearances, repour as needed, run DRC/connectivity checks and save as native DIP only after verification.

For repeatable comparison, use the new benchmark utility from the development checkout:

```powershell
.\tests\Measure-PourImporter.ps1 -StableEngine 'C:\PourImporter\stable\Merge-DipTracePours.ps1' -DevelopmentEngine '.\Merge-DipTracePours.ps1' -TargetPath 'C:\Private\target.dipxml' -SourcePath 'C:\Private\source.dipxml' -ResultsDirectory 'C:\Private\Benchmarks' -Runs 3 -MergeOptions @('-AutoAssignNet','-SequentialPriority','-SourceMode','Shapes')
```

Adjust options to match the design. Use an existing private results directory or a suitable writable location. The utility alternates execution order, uses fresh child processes and unique output paths, verifies input hashes, records engine/output hashes, elapsed times and exit codes, and writes runs.csv, summary.csv and local logs. Timing includes process startup and console capture. The utility extracts available memory, assignment and phase timing metrics from engine logs. Output hashes identify files; differing hashes do not by themselves indicate incorrect geometry.

### Manual comparison (recommended when batch testing is too slow)

Run the stable and development GUI independently on the same original target/source pair. Use separate output filenames and retain both engine logs. Match the source mode, target layer, clearance settings, net assignment, priority ordering and alignment mode. Use Origins alignment when source and destination origins differ and confirm the preflight pad-hit evidence; do not reuse a board-specific offset on unrelated designs. Use Preserve when the coordinates already agree. Start with one complete merge per version and repeat only as needed for reliable timing. Record actual runtime, net detection time, peak working set, end-of-run private memory, merged/assigned/unresolved counts and review flags. Inspect the resulting XML in DipTrace 5.3 and run DRC after repouring. Do not infer a speedup from synthetic smoke tests or incomplete runs.

See [production validation protocol](docs/PRODUCTION-VALIDATION.md). Keep production XML, logs, board identifiers and benchmark results private.

## 11. Known limitations and deferred work

- Real DipTrace exports must confirm layer container/ID representation, numeric shape/type and endpoint enums, jumper flags, arc grouping, offset/terminal coordinates and angles, corner rounding and blind/block layer semantics. The implementation notes in [XML-COMPLIANCE.md](docs/XML-COMPLIANCE.md) are historical checkpoints, not independent certification of serializer compliance.
- Mirrored and bottom-side placement transformations, complete layer-specific pad stack handling, D-shaped pads and unsupported compound geometry require further validation or implementation.
- Indirect connectivity traversal is not newly implemented.
- Absolute numerical tolerances remain document-unit dependent. A future unit-normalized tolerance policy must be tested across inch, mm and mil before changing decisions.
- Exact Boolean union of compatible overlapping incoming pours is deferred. Different-net and unresolved overlaps must remain separate; holes and disconnected regions must be preserved in any future implementation.
- Legacy comparison remains enabled; GENA v3 learning and external plugin integration are separate development efforts, not included here.
- No production performance improvement or assignment accuracy claim is made for this branch until controlled real-board tests are complete.

**Release gate:** validate known and unseen boards against v1.2.1, review every changed or unresolved assignment, confirm existing PCB integrity and GUI behavior, and pass DipTrace DRC/connectivity checks. Do not merge into main or approve manufacturing based solely on synthetic CI success.


## Coordinate correction (development)

`-GeometryScale` (default 1) applies additional scaling about the source XML origin after declared-unit normalization. `-OffsetX` and `-OffsetY` are additive in destination units in every alignment mode. Use `-AnalyzeOnly` to inspect dimensions and pad containment before exporting. Potential 25.4x mismatches are advisory; scaling is never automatic. Severe alignment warnings block export unless `-AllowUnsafeAlignment` is explicitly supplied. The GUI exposes the same settings. Production validation is pending.


## v1.3.0 release candidate validation

The development branch retains exact coordinate transformations, caches prepared shape XML and parsed vertices, and uses compiled geometry where available. Existing target PCB objects are preserved by export verification.

### Net review report

Use `-WriteReviewCsv` with `-AutoAssignNet` to generate `<OutputPath>.review.csv`. The GUI requests this automatically for exports when automatic assignment is enabled; Analyze Only does not reserve the CSV filename. The CSV records planned decisions, including unresolved (HIGH) and competing (REVIEW) assignments, and is not a DRC certificate. Existing report files are not overwritten; choose a fresh output path for each run.

### Production release gate

- Run Windows PowerShell 5.1 regression tests, including CSV checks.
- Compare representative boards against stable v1.2.1 with identical inputs and equivalent settings; record runtime and assignment differences.
- Import, inspect, repour and run DRC in DipTrace 5.3.
- Leave ambiguous nets unassigned until reviewed by an engineer.
- Do not publish a stable release until outstanding validation is recorded.


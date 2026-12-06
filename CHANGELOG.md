# Changelog

## v1.3.0 (release candidate; not published)
- Improve XML geometry, pad and routing evidence while retaining GENA v2 weights and existing-board preservation checks.
- Add Windows geometry, XML helper and synthetic merge regressions.
- Profile arc subdivision, route evaluation and initialization stages.
- Capture initialization, resource and assignment telemetry in private stable/development CSV benchmarks.
- Require production DipTrace 5.3 net, repour, GUI and DRC validation before merging or publishing.
- Add explicit coordinate scaling about the source origin, destination-unit offsets, alignment preflight and unsafe-export protection.
- Cache transformed geometry and accelerate bounds calculations.
- Add optional review CSV reports and verify unique sequential priorities on export.
- Exercise all six priority directions in synthetic integration tests.
- Keep production fixtures and results private; release remains subject to final validation.

## v1.2.1
- Export newly imported net-assigned copper pours with `Poured="Y"` and `RegionsDone="Y"`; leave unassigned pours unpoured.
- Preserve existing destination pour states and verify new pour states after export.
- Report planned and exported pour-state counts in the shared GUI/CLI log.
- Selective pour-state XML behavior manually confirmed in DipTrace on a circular board (388 pours); updated-engine circular regression passed: 388 exported, 378 poured, 10 unpoured, zero invalid shapes or duplicates, XML and pour-state verification passed. 385 review flags and 11 algorithm disagreements remain for inspection.

## v1.2.0
- Weighted Geometric Evidence Net Assignment v2.0, compiled geometry acceleration, spatial indexing and coordinate alignment preflight.

## v1.1.2
- Document and independently version the Geometric Evidence Net Assignment algorithm (1.0.0); rename its internal entry point and log the algorithm version. Decision rules unchanged.

## v1.1.1
- Add review-required single-pad fallback when its routed length and estimated strip area both exceed every competing route.
- Developer documentation, script help, algorithm comments and expanded statements.
- Cache component rotation calculations.
- Remove internal test utility from stable distribution.

## v1.1.0
- Circular and radial priority ordering, center and start-angle controls.
- GUI defaults enable automatic net assignment and sequential priorities.
- Bounded GUI log, resource cleanup, priority bounds.
- Anonymous validation examples and simplified README.

## v1.0.0
- XML pour import, conservative automatic net assignment, horizontal priorities, diagnostics and integrity verification.


## Coordinate correction (development)

`-GeometryScale` (default 1) applies additional scaling about the source XML origin after declared-unit normalization. `-OffsetX` and `-OffsetY` are additive in destination units in every alignment mode. Use `-AnalyzeOnly` to inspect dimensions and pad containment before exporting. Potential 25.4x mismatches are advisory; scaling is never automatic. Severe alignment warnings block export unless `-AllowUnsafeAlignment` is explicitly supplied. The GUI exposes the same settings. Final DipTrace repour and DRC validation remains a release gate.

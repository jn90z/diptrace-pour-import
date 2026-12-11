# Changelog

## Unreleased - v1.5.0 development

### Added
- Native ASCII DXF import with model-space layer selection, explicit units and independent destination copper side.
- Interactive Geometry Inspector with original/repaired overlay, zoom, pan, contour selection, diagnostics, selected repair, bulk repair and reset.
- Bounded concurrent DXF contour processing and cooperative cancellation for repair operations.
- Staged repaired DXF export with round-trip coordinate verification and no overwrite.
- Explicit opt-in for intersecting outline warnings; invalid rings and detected nesting remain blocking.

### Improved
- Adaptive bulge tessellation, bounded endpoint normalization and redundant terminal boundary repair.
- Layer-wide conflict reporting and modal cancellation handling.
- Synthetic regression coverage for repair, export, intersection consent and worker determinism.

- Bounded concurrent GENA evidence evaluation and ordered pour scheduling for import and update operations.

### Pending release gates
- Final regression, release candidate packaging and DipTrace repour/DRC verification. Additional concurrency optimization is outside the v1.5.0 release scope.
- Initial inspector hands-on testing completed; expanded synthetic regression passed. Production fixtures and raw logs are not distributed.

## v1.4.0

- Document GUI options, defaults and mode-specific behavior in the README. Add hover help for the operator controls.
- Show completion, warnings and errors in the main window so they no longer trigger Windows message-box sounds.
- Choose optional per-part pad preferences for geometric net assignment from the import dialog.
- Import Top and Bottom copper pours and signal-plane shapes into their corresponding destination layers.
- Update pour priorities on both sides of a two-layer PCB. Preserve valid existing net assignments by default and provide an explicit option to replace them.
- Verify that existing board data survives import and update. Invalidate stale fill data when an update changes priorities or nets.

## v1.3.1
- Enable automatic net assignment and sequential priorities by default in the CLI, matching the GUI.
- Preserve explicit opt-outs in both interfaces.
- Add synthetic regression checks for default settings and opt-outs.
- Run regression checks on main and the maintenance branch.

## v1.3.0 — 2026-12-06

### Added
- Coordinate alignment modes, additional geometry scaling about the source origin, destination-unit offsets and alignment preflight safety checks.
- Optional CSV reports for planned net assignments and review flags.
- Synthetic regression coverage for all six sequential priority directions, coordinate helper contracts, geometry, XML and net assignment.
- Developer architecture documentation and automated function documentation checks.
- Verified runtime ZIP packaging with SHA-256 checksums.

### Improved
- GENA v2 evidence extraction for supported trace arcs, ratline endpoints, shifted copper and custom or compound pads; scoring weights and decision thresholds remain unchanged.
- Geometry preparation, spatial evidence indexing, cached pad templates and compiled bounds calculations.
- Streaming XML fingerprints, resource management and diagnostic timing.
- GUI control lifecycle, analysis mode handling and warning reporting.
- Formal PowerShell and C# documentation, named scoring policy values and explicit coordinate helper parameter validation.

### Safety and compatibility
- Stage and verify exports before moving them to a new output path.
- Preserve existing destination pours, non-pour objects and both input files.
- Verify sequential priorities and new pour states; leave unresolved pours unpoured.
- Reject unsafe alignment unless explicitly overridden and reject unsupported curved incoming boundaries.
- Support Windows PowerShell 5.1 and DipTrace 5.3. Review assignments, repour and run DRC before manufacturing.

### Validation
- Windows regression and packaging checks passed at [67ed234](https://github.com/jn90z/diptrace-pour-import/actions/runs/47685464473).
- Maintainer accepted the tested code for promotion to main.
- Production fixtures, logs and private benchmark results are excluded from distribution.

## v1.2.1
- Export newly imported net-assigned copper pours with `Poured="Y"` and `RegionsDone="Y"`; leave unassigned pours unpoured.
- Preserve existing destination pour states and verify new pour states after export.
- Report planned and exported pour-state counts in the shared GUI/CLI log.
- Selective pour-state behavior manually verified in DipTrace; ambiguous assignments remain subject to review.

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

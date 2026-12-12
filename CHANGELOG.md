# Changelog

## v1.5.1 — maintenance and architecture audit (candidate)

- Consolidate shared DXF geometry into one canonical source, synchronize the self-contained runtime scripts, and enforce parity in CI.
- Test canonical geometry and production inspector code directly; remove 18 obsolete test source copies.
- Batch GUI log updates and retain detailed disk diagnostics; report disk-write, flush and host-write timings separately.
- Reuse computed pad evidence during import priority preview, stream review CSV rows and priority geometry hashes to reduce temporary allocations.
- Expand benchmark telemetry and refresh user, developer, XML and validation documentation; include linked documentation in verified candidate packages.
- Preserve existing GENA scoring, priority replay schema, XML integrity safeguards and two-script runtime distribution.

Validation: earlier audit candidates passed Windows regression and package verification. Final-head CI and real-board testing remain required. Cross-process reuse of analyzed PCB state, broader UI refactoring and numerical tolerance changes are deferred to separate work; v1.5.1 is prepared as a candidate, not published.

## v1.5.0

### Added
- Native ASCII DXF import with automatic layer suggestions, explicit unit selection for unitless drawings and independent destination copper side.
- Interactive DXF Geometry Inspector with overlay, zoom, pan, contour diagnostics, selected/bulk repair, reset and repaired DXF export.
- Integrated Pour Priority Inspector with board, pours, eligible pads, component origins, layer filtering, manual ordering and approved export.
- Custom radial center, Clock and Cartesian angle conventions, arbitrary start angles, directed sweeps, angular sectors, observed rings, fixed radial spacing and configurable priority increments.
- Existing-pour angular/radius filters and geometry-fingerprint-protected arrangement replay.
- Bounded concurrent DXF and GENA evidence analysis with ordered XML mutation.

### Improved
- Legacy DXF compatibility: recognize copper-layer aliases, require explicit units when unspecified, and ignore known drawing annotations without accepting unsupported copper geometry.
- Simplified main Start workflow; sequential priorities automatically open the Priority Inspector.
- Dedicated navigation rows, default GUI allowance for intersecting outlines, and visible +10/+20 point preference labels.
- Conservative contour repair, adaptive bulge tessellation and verified export, with unchanged invalid-ring and nesting safeguards.
- Regression coverage for priority ordering, filtering, stale arrangements, canvas compilation/rendering and packaging.

### Validation
- Representative real-board exports tested; final release requires successful CI at the promoted revision.
- Inspect flagged nets, repour and run DipTrace DRC before manufacturing. Proprietary test files are not distributed.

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

# Native DXF import and geometry repair

Development specification; not implemented runtime functionality.

## Compatibility
Windows PowerShell 5.1, embedded C# using Add-Type, no additional runtime dependencies. Preserve the existing DipXML workflow. Use synthetic fixtures only.

## Pipeline
Read ASCII DXF group-code pairs, enumerate ENTITIES layers, select source layer and destination copper side, resolve units explicitly, normalize planar geometry, reconstruct unambiguous contours, repair local defects, validate, detect duplicates and neighboring clearance, then pass accepted immutable polygons to the existing net assignment/export pipeline. Never mutate source files. Binary DXF and unsupported entities must be reported explicitly.

## Initial support
LWPOLYLINE including signed bulges and closing segment; planar POLYLINE/VERTEX; LINE, ARC and CIRCLE. Respect OCS/extrusion and elevation or reject unsupported transforms. Do not silently flatten 3D geometry. Reject unsupported block, spline, hatch or hole semantics rather than fill unintended copper.

## Repair policy
Defaults proposed for testing: endpoint and vertex tolerance 0.00005 inch, arc sagitta 0.00005 inch, maximum automatic area change 0.01%. Convert physical tolerances to document units. Clearance is independent of repair tolerance.
- Normalize duplicate closing vertices, consecutive duplicates, zero-length edges, tiny backtracks and redundant collinear vertices.
- Close only unambiguous small gaps. Assemble separate entities using endpoint spatial indexing; ambiguous branching or multiple matches require review.
- Repair microscopic crossings only with a unique bounded local edit. Check boundary displacement, topology, area, and neighboring clearance after repair. Signed area alone is not a reliable baseline for invalid rings.
- Repeated traversals, bow ties, nested contours, slivers, large crossings and significant gaps require review unless a unique safe reconstruction is established.
- Never silently shrink, union, split, bridge or fill holes in intended copper regions.
- Detect duplicate contours independent of start vertex and winding, within the same destination layer. Report overlap, touching and minimum outline distance separately from final copper clearance.
- Keep original entity handles, original and normalized geometry metrics, repair reason, and disposition. Block export on unresolved invalid contours by default; explicit partial export must report omissions.

## Concurrency
Parse and reconstruct connected contours deterministically; run independent contour normalization and validation through the concurrent scheduler with immutable inputs and indexed results. Perform cross-contour checks with a spatial index. Keep XML mutation sequential. Fail safely on worker errors.

## Synthetic regression matrix
Closed/open polylines; positive/negative bulges including closing edge; duplicate endpoints; tiny backtracking and crossings; repeated traversal; large bow tie; ambiguous endpoint joins; line/arc loop; circle; nested holes; touching and overlapping separate contours; near-clearance pairs; opposite layers; reversed winding; inch/mm equivalence; unspecified units; unsupported extrusion and nonfinite coordinates; malformed group codes; deterministic single/multi-worker output. Verify source immutability and no export on unresolved errors. No production drawings, identifiers or results in fixtures.

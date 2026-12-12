# Native DXF import and geometry repair — v1.5.0

## Runtime support
Windows PowerShell 5.1 and embedded C# via Add-Type. Accepts ASCII DXF planar LWPOLYLINE contours with signed bulges. Model-space layer discovery excludes block definitions and paper-space objects. A unique normalized copper/pour alias is suggested. Explicit units are required when INSUNITS is missing or zero; declared units take precedence. Unsupported geometry such as separate LINE/ARC/CIRCLE, legacy POLYLINE, blocks, splines, hatches and non-default extrusion/elevation is not silently converted. Known annotation entities (DIMENSION, TEXT, MTEXT, LEADER, MLEADER, TOLERANCE) are skipped.

## Pipeline
Read group-code pairs, select source layer and independent destination copper side, resolve units, tessellate bulges, normalize and validate contours, attempt supported local repairs, evaluate layer relationships, and pass accepted polygons to the GENA/export pipeline. The GUI may export a temporary repaired DXF with explicit units and verified round-trip geometry. Original inputs are never overwritten.

## Repair and relationships
Conservative local repair handles supported duplicate endpoints, near vertices, small gaps, spikes and redundant terminal geometry. Inspector endpoint tolerance and arc sagitta are 0.00005 inch, converted to drawing units. Unresolved invalid rings and detected nesting block export. The GUI allows intersections between separate outlines by default; the CLI requires an explicit override. Near-clearance distances are advisory, not electrical DRC. Do not infer hole semantics or invent copper.

## Concurrency
Independent contour analysis uses bounded worker scheduling with indexed results; the default is 75% of logical processors, bounded to 1–16 and the job count. Geometry relationship checking and ordered XML mutation preserve deterministic processing. Worker errors fail safely.

## Maintenance
The released GUI and CLI embed separate copies of geometry helpers. Tests also contain helper copies. Consolidation into authoritative shared source is a future audit task, not a feature of v1.5.0. Test on synthetic fixtures and keep private production files out of the repository.

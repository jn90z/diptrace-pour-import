# Pour Priority Inspector — v1.5.0

The main GUI opens this inspector automatically when sequential priorities are enabled. The engine produces a read-only preview snapshot; the inspector edits the proposed order, not copper boundaries or component positions.

## Operator workflow
- Select input/output files and click Start.
- Review the outline, pours, component placement origins, eligible pad markers and old/proposed priorities. Toggle layers, labels and guides; fit, drag to pan, wheel to zoom, and right-click a pour to select its row.
- Open Ordering settings or pick a custom radial center. Recalculation replaces manual edits and reopens the preview.
- Move rows up/down, reset, or save an arrangement. Approve and export to replay the reviewed order. Close cancels without writing the PCB; Analyze only disables export.

## Ordering contract
LeftToRight and RightToLeft sort bounding-box centers horizontally. Clockwise and Counterclockwise use directed angular distance from the start ray, optionally grouped into angular sectors. OutsideIn and InsideOut group radii into equal-width bands, fixed spacing, or observed rings; within each group use the chosen radial sweep. Observed rings anchor to the smallest radius and limit group spread. Radius and ID resolve angular ties. All geometry stays unchanged. Distances use destination XML units; Clock convention starts on +Y and increases clockwise, Cartesian starts on +X and increases counterclockwise. The exact reference center has zero sweep distance. Existing-pour updates may select an inclusive directed sweep and radius tolerance; omitted pours keep their priorities.

## Engine boundary
The engine generates preview JSON with geometry, settings and candidate IDs. The approved arrangement uses schema 2 with an ordered candidate ID list and SHA-256 geometry fingerprint. Replay validates geometry and exact selected ID set before writing a new PCB XML. The engine retains authority over export verification. The preview file is not a replay arrangement. The current fingerprint is a geometry consistency check, not authentication or a guarantee of electrical intent.

## Limitations
Component crosses are origins, not bodies. Pad evidence is limited to eligible pads and some shapes are approximate; arcs may be represented approximately. Recalculation resets zoom/pan. No direct end-angle entry; use directed sweep. Repour and run DRC in DipTrace.

# Geometry inspector — development design

Status: planned; not part of the stable release. Windows PowerShell 5.1 and built-in Windows Forms only.

## Workflow

Select DXF layer, units and destination copper side. Analyze without repair first. Show original outlines, handle, disposition, diagnostics and physical units. Select a contour to inspect its defects. Fix Selected or Fix All runs the existing conservative repair policy on selected or all contours respectively. Fix All is not permission to invent copper, merge contours or ignore validation. Keep original geometry immutable; show repaired geometry separately and support Reset.

## Controls

- Analyze: read-only geometry inspection.
- Fix Selected: attempt supported repairs on the selected contour.
- Fix All: attempt supported repairs on all contours; report accepted, repaired and unresolved counts.
- Original / Repaired / Overlay: compare outlines at identical scale and origin.
- Fit, zoom and pan: navigate the drawing; highlight selected handle.
- Export repaired DXF: write a fresh ASCII DXF with explicit units and selected layer, never overwrite the input. Initially export only when every selected contour passes validation.
- Continue to merge: enabled only when all selected contours and cross-contour checks pass.

## Safety and architecture

Reuse the production DXF parser, contour analysis and relationship validator; do not create a divergent repair engine. Run independent repairs through the bounded worker scheduler, then recheck relationships across the entire resulting layer. Preserve deterministic order. Keep Windows Forms controls on the UI thread. No silent partial export, arbitrary shrinking, union, splitting, hole filling or net changes. Near-clearance warnings are outline distances, not final electrical clearance. GENA remains a separate downstream stage.

## Acceptance tests

Synthetic fixtures only: valid rings unchanged; small gap and retrace repaired; ambiguous crossings rejected; neighboring intersections block export; Fix All idempotent; Reset restores original; deterministic worker results; explicit units preserved; repaired DXF round trip; source hashes unchanged; GUI cancellation and error recovery. No production drawings, project identifiers or raw logs.

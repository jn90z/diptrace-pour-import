# Geometry Inspector — v1.5.0

Included in the stable v1.5.0 release. Windows PowerShell 5.1 and built-in Windows Forms only.

## Workflow

Select DXF layer, units and destination copper side. Analyze without repair first. Show original outlines, handle, disposition, diagnostics and physical units. Select a contour to inspect its defects. Fix Selected or Fix All runs the existing conservative repair policy on selected or all contours respectively. Fix All is not permission to invent copper, merge contours or ignore validation. Keep original geometry immutable; show repaired geometry separately and support Reset.

## Controls

- Initial preview: read-only geometry inspection.
- Fix Selected: attempt supported repairs on the selected contour.
- Fix All: attempt supported repairs on all contours; report accepted, repaired and unresolved counts.
- Original / Repaired / Overlay: compare outlines at identical scale and origin.
- Fit, zoom and pan: navigate the drawing; highlight selected handle.
- Export repaired DXF: write a fresh ASCII DXF with explicit units and selected layer, never overwrite the input. Export only when every selected contour passes validation.
- Continue: proceed when contours and blocking relationship checks pass.
- Allow intersecting outlines: checked by default in the GUI; uncheck to block separate-outline intersections. Invalid rings and nesting remain blocking.
- Close: cancel import (or cancel active repair before closing).
- Cancel repair: enabled only during an active repair.

## Safety and architecture

The inspector embeds copies of the engine's DXF helpers; consolidating these copies into shared authoritative source is an audit goal. Run independent repairs through the bounded worker scheduler, then recheck relationships across the entire resulting layer. Preserve deterministic order. Keep Windows Forms controls on the UI thread. No silent partial export, arbitrary shrinking, union, splitting, hole filling or net changes. Near-clearance warnings are outline distances, not final electrical clearance. GENA remains a separate downstream stage.

## Acceptance tests

Synthetic fixtures only: valid rings unchanged; small gap and retrace repaired; ambiguous crossings rejected; neighboring intersections block export with the session override disabled; Fix All idempotent; Reset restores original; deterministic worker results; explicit units preserved; repaired DXF round trip; source hashes unchanged; GUI cancellation and error recovery. No production drawings, project identifiers or raw logs.

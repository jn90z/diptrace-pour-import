# XML specification compliance

References: [PCB XML PDF (2023)](https://diptrace.com/books/DipTraceXML_Pcb_En.pdf), [current PCB serializer](https://diptrace.com/support/tutorials/xml_specs_PCB_html/), [Pattern Editor serializer](https://diptrace.com/support/tutorials/xml_specs_PattEdit_html/).

## Implemented
- PCB §4.20.1.6.1.2.1: segment layer and width belong to the ending point; ignore first-point segment attributes. Exclude nonzero Jumper values (missing treated as legacy ordinary trace).
- PCB §4.23.1.1: scale imported linear dimensions and minimum island area by factor and factor squared respectively, before applicable imported-pour setting overrides.
- Shape coordinate compatibility: accept Point or Item elements with X/Y attributes. Older representation must be tested; mixed lists not yet rejected.
- Resolve native pour `Lay` and signal-plane shape `LayId` through the source and destination copper-layer tables. A known outer face needs a matching destination face.
- Translate an imported native pour's net ID when its unique net name and nonempty placed component-pad membership agree. Otherwise GENA uses same-layer destination evidence for outer pours.
- Reflect bottom-side footprint coordinates before applying component rotation. Surface pad evidence uses the resolved physical side, and through pads can contribute to both outer layers.

## Remaining validation and engineering work
- Validate the implemented ratline X1/Y1/X2/Y2 handling against additional actual exports. Pad identity is preserved separately from geometric endpoints; incomplete or nonfinite coordinate pairs are rejected.
- Validate supported three-point arc reconstruction and unsupported arc cases against additional real exports.
- Validate through-hole and blind layer restrictions, hidden rings and thermal overrides against both serializers. Do not infer copper presence from thermal settings alone.
- Audit indirect trace connectivity, sparse IDs and net class clearance handling.
- Shared DXF parsing, repair, geometry and unit conversion now have a canonical source under `src/Dxf/DxfGeometry.cs`. Further consolidation of PCB XML helpers remains separate work. Preserve existing scoring weights and output integrity checks.

## Regression gates
Synthetic cases: first point with absent width/layer, varying widths, layer transitions, jumper segments, mm/inch/mil imported pours (including minimum area and non-top settings), older shape point spelling, malformed input. Then rerun previously validated boards and compare assignments, review flags, fill state, non-pour XML preservation, runtime and memory. Review changed assignments with designer; run DipTrace repour and DRC. No production merge until verified. No proprietary board data in repository.

Windows PowerShell regression exercises layer mapping, same-layer evidence, preservation and packed-fill invalidation. These checks verify the exported XML. Opening the new output in DipTrace, repouring and running DRC are separate validation steps.


## Historical implementation checkpoints
- 6d4a986: stored ratline endpoint coordinates with fallback only when both attributes absent; destination layer ID membership check (CopperLayers/Lay, must verify against real exports); finite polygon coordinates, signed area, zero-length edges and curved outline rejection.
- 622b8e0: nonadjacent edge crossing/touch detection, default board clearance and minimum area scaling, curved source shape rejection. Intersection check is quadratic and does not fully validate adjacent overlapping edges.
- f44e0b0: generic route list rather than array concatenation; the historical implementation excluded traces containing arc markers. Current code reconstructs supported arc geometry and omits unsupported arc evidence with a warning; unsupported evidence may reduce confidence or change decisions.

## Additional regression requirements
Use additional DipTrace 5.3 boards to extend coverage of layer definitions, segment attributes, jumper enums and ratline coordinates. Compare straight trace records and scores against baseline, including arc warnings, malformed polygons, repeated closing vertices, collinear overlaps and valid concave polygons. Check both shape and native pour imports.


## Historical performance checkpoint

Windows regression workflow [run 47260792932](https://github.com/jn90z/diptrace-pour-import/actions/runs/47260792932) completed successfully at commit `797e4d3`. Shared footprint and pad-style caches, local sample reuse, route clipping reuse, and streaming fingerprint verification are implemented. The GUI and separate output XML workflow remain unchanged. Helper tests do not establish full import/export compatibility or production performance. Before expanding geometry support, add synthetic end-to-end import fixtures and validate layer definitions and trace attributes against actual DipTrace exports. Production designs and logs must remain private.


## Mandatory read-only evidence contract

Destination components, placements, footprint definitions, pad stacks, pad positions, traces, vias, ratlines, nets, layer definitions, board outline and origin are read-only. Geometry transformations, arc subdivision, pad offsets and mirroring are used only for evidence. Coordinate alignment applies exclusively to incoming pour geometry.

**Import new pours** verifies that existing pours and their fill data are preserved. **Update existing pours** verifies the planned priorities, net assignments and fill invalidation while preserving other pour settings and outlines. If one compressed fill cache covers the whole board, update mode clears it after a priority or net change and schedules all cached pours for repour.

Both operations export to a fresh XML path and verify the non-pour fingerprint. They assign references to existing destination nets and preserve the net definitions. Unsupported geometry is reported for review.

### Future feature: overlapping imported pours

`UnionSamples` estimates compound pad surface coverage; it does not perform polygon Boolean union or merge imported pours. Investigate optional exact polygon union for incoming pours on the same layer with independently confirmed matching net assignments and compatible settings. Keep different-net or unresolved overlaps separate and report them for review. Preserve holes, disconnected regions, and existing destination objects. Do not use sampled points as exported boundaries. Default behavior remains separate pours; no automatic consolidation is authorized by this note.

### Serializer documentation checkpoint
Reviewed the official PCB and Pattern Editor HTML specifications (serializer revision 7276) on 2026-12-04:
- https://diptrace.com/support/tutorials/xml_specs_PCB_html/ sections 29.1–29.2: numeric Pad endpoint 0, entering-point segment attributes, integer Jumper flag.
- https://diptrace.com/support/tutorials/xml_specs_PattEdit_html/ sections 9–9.2: numeric pad type and shape enums, through-pad offsets, center-relative polygon points and secondary terminal coordinates/angles.
- Remaining validation: exact Corner conversion, arc point grouping, mirrored placement and layer restrictions. Do not treat synthetic fixtures as proof of these conventions. Production export validation remains required.
- Pad NetId is authoritative; preserve all existing net membership and routing.

### Deferred fix: unit-normalized numerical tolerances
The geometry engine currently uses absolute document-unit tolerances: squared boundary distance 1e-14, parallel cross-product magnitude 1e-15, and coincident vertex coordinate distance 1e-12. Their physical meaning changes with inch/mm/mil units. Preserve current behavior until production validation is complete. Future work: define physical length tolerances, scale squared quantities quadratically, evaluate a scale-aware parallelism predicate, and keep compiled and PowerShell fallback behavior consistent. Add equivalent inch/mm/mil fixtures for boundary containment, near-parallel clipping, duplicate vertices, arcs and GENA decisions. Compare against existing production baselines before enabling changes.


## Current implementation safeguards

- The XML loader prohibits DTD processing, disables external resolution, preserves whitespace and requires a DipTrace PCB root and board node.
- Trace segment layer and jumper eligibility are evaluated using entering-point attributes. Direct pad-to-pad connectivity requires endpoint identities that agree with the owning net and the relevant physical copper layer.
- Ratline geometry uses stored endpoint coordinates when present, with a pad-anchor fallback when both coordinate attributes are absent. Incomplete or nonfinite endpoint coordinates are errors.
- Supported trace arcs contribute subdivided centerline evidence; unsupported attributes or unavailable compiled geometry can cause arc evidence to be omitted. This does not alter the destination trace XML.
- The shared DXF C# geometry source is synchronized into both runtime scripts. Windows CI verifies source parity and executes canonical-source geometry tests and production-runtime integration tests.

These are implementation observations, not an independent certification against every DipTrace serializer revision. Keep real-board exports and logs private and follow [production validation](PRODUCTION-VALIDATION.md) for electrical and visual acceptance. The current audit intentionally preserves numerical tolerances and scoring behavior until equivalent-unit and production tests justify a change.

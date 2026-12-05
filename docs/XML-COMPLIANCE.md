# XML specification compliance

References: [PCB XML PDF (2023)](https://diptrace.com/books/DipTraceXML_Pcb_En.pdf), [current PCB serializer](https://diptrace.com/support/tutorials/xml_specs_PCB_html/), [Pattern Editor serializer](https://diptrace.com/support/tutorials/xml_specs_PattEdit_html/).

## Implemented, pending Windows regression
- PCB §4.20.1.6.1.2.1: segment layer and width belong to the ending point; ignore first-point segment attributes. Exclude nonzero Jumper values (missing treated as legacy ordinary trace).
- PCB §4.23.1.1: scale imported linear dimensions and minimum island area by factor and factor squared respectively, before existing top-layer overrides.
- Shape coordinate compatibility: accept Point or Item elements with X/Y attributes. Older representation must be tested; mixed lists not yet rejected.

## Remaining work
- Verify ratline X1/Y1/X2/Y2 against actual exports; preserve pad identity separately from geometric endpoints.
- Resolve copper layer IDs and source/destination layer mapping; reject invalid layers.
- Reconstruct three-point arcs and validate arc ownership, jumper and layer transitions; distinguish actual trace endpoints from subdivision endpoints.
- Resolve pad stack geometry, mirror/rotation/origin, through-hole and blind layer restrictions, hidden rings and thermal overrides against both serializers. Do not infer copper presence from thermal settings alone.
- Validate polygons (finite coordinates, nonzero area, self-intersections); handle closed repeated vertex.
- Audit net membership and indirect trace connectivity, sparse IDs, net class clearance option and source net mapping.
- Centralize parsing, unit conversion and geometry functions; preserve existing scoring weights and output integrity checks.

## Regression gates
Synthetic cases: first point with absent width/layer, varying widths, layer transitions, jumper segments, mm/inch/mil imported pours (including minimum area and non-top settings), older shape point spelling, malformed input. Then rerun previously validated boards and compare assignments, review flags, fill state, non-pour XML preservation, runtime and memory. Review changed assignments with designer; run DipTrace repour and DRC. No production merge until verified. No proprietary board data in repository.

Current status: initial static fixes only; no Windows runtime or host tests performed.


## Subsequent implementation
- 6d4a986: stored ratline endpoint coordinates with fallback only when both attributes absent; destination layer ID membership check (CopperLayers/Lay, must verify against real exports); finite polygon coordinates, signed area, zero-length edges and curved outline rejection.
- 622b8e0: nonadjacent edge crossing/touch detection, default board clearance and minimum area scaling, curved source shape rejection. Intersection check is quadratic and does not fully validate adjacent overlapping edges.
- f44e0b0: generic route list rather than array concatenation; exclude entire traces containing arc markers with warning until correct reconstruction is available. This may reduce evidence and change decisions.

## Additional regression requirements
Verify layer container and ID representation in actual 5.3 files before enabling production use; test missing/default segment attributes and jumper enums against current serializer. Verify ratline coordinate attribute names. Compare straight trace records and scores against baseline, test arc exclusion and warning, malformed polygons, repeated closing vertex, collinear overlaps and valid concave polygons. Check both shape and pour import paths. No changes to score weights. No runtime tests yet.


## Performance checkpoint

Windows regression workflow [run 47260792932](https://github.com/jn90z/diptrace-pour-import/actions/runs/47260792932) completed successfully at commit `797e4d3`. Shared footprint and pad-style caches, local sample reuse, route clipping reuse, and streaming fingerprint verification are implemented. The GUI and separate output XML workflow remain unchanged. Helper tests do not establish full import/export compatibility or production performance. Before expanding geometry support, add synthetic end-to-end import fixtures and validate layer definitions and trace attributes against actual DipTrace exports. Production designs and logs must remain private.


## Mandatory read-only evidence contract

Destination components, placements, footprint definitions, pad stacks, pad positions, traces, vias, ratlines, nets, layer definitions, board outline, origin and all other existing non-pour data are immutable in the exported result. Existing pours must also retain their original content and state. Geometry transformations, arc subdivision, pad offsets, mirroring and connectivity traversal are temporary in-memory evidence calculations only; never write their results back to existing PCB objects. Coordinate alignment applies exclusively to incoming pour geometry. GENA may assign a destination net ID only to a newly imported pour; it must never create or edit destination nets. Neither input file may be overwritten. Export a separate XML file and verify non-pour fingerprint and existing pour snapshots before reporting success. Unsupported geometry must be reported conservatively rather than repaired in the destination. These requirements apply to all future geometry and connectivity work.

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

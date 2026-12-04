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

# Path-first copper generation

Status: design direction, not implemented. Preserve the existing raster/DFM engine as a reference and fallback; do not change the stable importer.

## Objective
Generate simple complementary copper territories directly rather than tracing a noisy nearest-net raster and trimming its notches. Prefer long orthogonal edges, then 45-degree edges, with board arcs retained where supported. Copper coverage is secondary to electrical correctness and shape quality.

## Pipeline
1. Inventory physical copper, nets, board boundary, holes and keepouts using the native geometry modules. Reject unsupported geometry.
2. Identify adjacent net pairs and free-space corridors. Use the raster allocation only as adjacency and corridor evidence, not final polygon geometry.
3. Build a visibility graph from obstacle envelopes, projected pad/trace extrema, board intersections and candidate shared junctions. Candidate edges are horizontal, vertical or 45 degrees. Test the entire swept clearance corridor against obstacles, not just endpoints.
4. Find a separator path with directional state and a cost for length, bends, short segments and deviation from the intended territory. Favor fewer bends over marginal area gains. Use deterministic tie-breaking.
5. Resolve multiple-net junctions jointly. Shared separators must not cross, create ambiguous ownership or strand mandatory anchors. Construct planar faces, assign explicit net IDs, and offset both faces from a shared separator by the required half-gap. Check foreign physical copper independently.
6. Verify every resulting face: topology, net identity, copper-to-copper and board clearance, exclusions, minimum neck, electrical anchors and connectivity. Reject or fall back with an explicit diagnostic; do not silently accept an invalid result.
7. Export DXF preview and eventually native DipTrace XML. Verify actual filled copper with DipTrace DRC before production.

## Initial engineering targets (inch; convert for metric documents)
- Clearance 0.020; board clearance 0.040; minimum neck 0.030; preferred minimum edge 0.040.
- Typical 4–12 vertices per polygon, preferably <=20 for complex polygons, not a hard cap when geometry requires more.
- No isolated copper, point-only connections or unnecessary acute protrusions.
- Report area, vertices, concave corners, short edges, clearance, anchor retention, fallback count and runtime by net.

## Implementation sequence
A. Two-net synthetic corridor with obstacles: direction-aware path solver and full-segment validation.
B. Shared separator to paired offset contours; three-net junction fixture.
C. Compare against raster and manually drawn round board on matching nets; preserve proprietary fixtures locally.
D. Independent DFM validation and native export, then GUI integration.

PowerShell 5.1 and embedded C# only. No new runtime dependencies. No production claim until real board and native DRC validation.

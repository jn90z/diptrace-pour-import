# Experimental copper allocation

The prototype consumes a reconstructed inch-unit top-layer DXF containing BOARD_OUTLINE, MOUNT_EXCLUSION, PAD_ENVELOPE_NET{id}, and TRACE_L0_NET{id} layers. It is not an importer-ready format.

1. Buffer trace centerlines by physical half-width plus arc approximation allowance.
2. Union pad envelopes and trace surfaces per net.
3. Rasterize seeds on a 10 mil grid and use a Euclidean distance transform to assign all cells simultaneously to nearest seeds.
4. Polygonize labels, shrink each territory by half the requested clearance plus tolerance, clip to the inset board and mounting exclusions, then subtract buffered foreign copper.
5. Reject disconnected candidate regions that have no area overlap with their own seed.
6. Export preview exteriors and internal exclusion rings on distinct layers.
7. Measure minimum pairwise polygon clearance, foreign seed clearance, board-edge clearance, polygon validity and DXF structural errors.

Dependencies for experimental implementation: Python, ezdxf, shapely 2, numpy, scipy, rasterio. Keep the stable Windows runtime unchanged.

## Open requirements

- Resolve whether closed route keepout linework denotes an interior or exterior restriction; do not silently treat it as a filled exclusion.
- Verify exact pad surfaces, trace arc semantics, connectivity and minimum copper neck width.
- Reject ambiguous seed overlap or unsupported objects rather than silently dropping geometry.
- Simplify stair-step boundaries while revalidating clearance.
- Preserve interior holes without importing them as copper.
- Explicitly assign net IDs when merging, and validate the final native DipTrace refill and DRC.
- Use synthetic fixtures only in the repository. Private PCB inputs and generated previews remain local.

Preview output must not be merged into a production PCB before these requirements are addressed.

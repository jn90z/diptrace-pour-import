# Developer architecture

## Runtime boundary

Windows PowerShell 5.1 is the supported runtime. Start-PourImporter.ps1 owns UI state and invokes Merge-DipTracePours.ps1 in a fresh process. The engine owns validation, geometry, electrical inference and output. Keep both scripts together; embedded C# avoids additional runtime dependencies.

## Execution and ownership

| Stage | Entry points | Contract |
|---|---|---|
| XML ingestion | Read-DipXml, Get-DocumentUnit, Get-Factor | Read independent documents; reject unsupported units and DTDs. |
| Copper layers | Get-CopperLayers, Get-CopperLayerMap, Resolve-PourLayer | Map declared source copper to the destination stack before alignment, evidence lookup and duplicate filtering. |
| Alignment | Get-CoordinateTransform, Convert-CoordinateValue | Resolve one affine transform in destination units; never move destination objects. |
| Geometry | Convert-Shape, Assert-PourPolygon, Get-PolygonSignature | Prepare incoming outlines; reject invalid rings; signatures are not Boolean equivalence. |
| Evidence | Get-PadEvidence, Get-RouteEvidence, New-LayerEvidenceIndexes | Read destination evidence in layer-local indexes, including reflected bottom-side pad geometry. |
| Pad preferences | Get-PadOptionCatalog, Read-PadPreferenceWeights, New-PadPreferenceDialog | Display the footprint's pad number and note for matching parts. Resolve selections to placed pad IDs in the engine and weight same-layer geometry. |
| Classification | Get-SharedPourEvidence, Invoke-WeightedNetAssignment | Collect once; rank existing net IDs; unresolved remains -1. Legacy comparison is diagnostic. |
| Priority | Set-SequentialPourPriority | Assign priorities to the supplied candidates using a stable pour ID to break ties. |
| Existing-pour updates | Update-BoardCopperPours | Use one complete PCB document. Preserve known net assignments by default and invalidate fills after an assignment changes. Clear the whole cache when DipTrace stores all fills together. |
| Export | Get-NonPourFingerprint, Export-VerifiedBoard | Verify the operation's expected pour state and the non-pour fingerprint before moving a staged file to a new output path. |

The engine uses script-scoped indexes, profiling counters and a single-polygon cache. These are per-invocation state, not reusable across boards. Do not mutate a cached vertex array in place. The compiled geometry class operates on managed arrays; the XML fingerprint helper disposes its streams and readers. The GUI restores controls in finally and disposes explicitly owned fonts.

## Maintenance rules

- Document function purpose, input units, output shape, mutation, failure and fallback behavior.
- Use named local policy values for GENA scoring and review thresholds; do not change them without dedicated regression cases.
- Preserve invariant numeric parsing and serialization.
- Keep diagnostic messages out of the success pipeline; Report writes to the host and log.
- Keep exceptions terminating for unsafe geometry and failed preservation checks.
- Test helper contracts through AST-extracted functions and synthetic fixtures. Run integration tests for changes crossing subsystem boundaries.
- Never commit production XML, board identifiers, logs or benchmark results.
- Synthetic CI cannot certify electrical correctness. Inspect, repour and run DRC in DipTrace before manufacturing.

# DipTrace Copper Pour Importer

**Version 1.3.1 | DipTrace 5.3 | Windows PowerShell 5.1**

[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

Import DXF-derived copper shapes or existing copper pour outlines into a DipTrace PCB Layout XML file without moving or modifying the original PCB objects. The importer provides a graphical interface and a command-line engine, with conservative automatic net assignment, configurable alignment and copper pour priorities.

[Downloads and releases](https://github.com/jn90z/diptrace-pour-import/releases) · [Source ZIP](https://github.com/jn90z/diptrace-pour-import/archive/refs/heads/main.zip) · [Changelog](CHANGELOG.md)

Use the PCB Layout plugin to import pours into the active DipTrace project. It runs under your regular Windows account after installation. Setup may require administrator access if DipTrace is installed under `Program Files`. [Plugin installation guide](plugin/README.md#install)

## Features

Automatic net assignment and sequential priorities are enabled by default in both interfaces. Explicit opt-out switches remain available.

- Improved GENA v2 electrical and geometric evidence while retaining the existing scoring policy.
- Coordinate alignment preflight, additional geometry scaling and manual offsets.
- Faster geometry preparation, cached pad templates, spatial indexing and streaming XML fingerprints.
- Optional CSV reports for unresolved and competing net assignments.
- Verified sequential priorities in six spatial ordering modes.
- Staged export, input immutability and existing PCB object preservation checks.
- Improved GUI lifecycle, diagnostic logging, formal code documentation and synthetic regression coverage.

See [GitHub Actions](https://github.com/jn90z/diptrace-pour-import/actions) for regression results and [CHANGELOG.md](CHANGELOG.md) for version history. Production designs and private validation results are not distributed.

## Installation

1. Download a runtime package from [Releases](https://github.com/jn90z/diptrace-pour-import/releases), or extract the source ZIP.
2. Keep `Start-PourImporter.ps1` and `Merge-DipTracePours.ps1` in the same directory.
3. Open Windows PowerShell 5.1 in that directory and launch:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Start-PourImporter.ps1
```

No separate compiler, Python installation or PSScriptAnalyzer installation is required for normal operation. The embedded C# geometry helper has a PowerShell fallback.

## Typical workflow

<!-- Illustration: ![Copper geometry conversion](docs/images/01_geometry.jpg) — uncomment after uploading the JPEG. -->

1. In a blank DipTrace PCB Layout document, import the DXF with the correct units, Add mode, Top conversion, Fill closed areas and Embedded Polygons.
2. Export that source document as DipTrace PCB XML.
3. Separately export the original destination PCB as DipTrace PCB XML.
4. Launch the importer and select the target, source and a new output filename.
5. Click Export using the preconfigured defaults, or adjust settings if the design requires it.
6. Use Analyze Only before exporting when alignment or planned assignments need investigation.
7. Import the resulting XML into DipTrace, review net assignments and warnings, repour, run DRC/connectivity checks and save as a native PCB file.

The original files are not overwritten. Choose a fresh output filename for each export.

## Command-line usage

```powershell
.\Merge-DipTracePours.ps1 `
  -TargetPath '.\target.dipxml' `
  -SourcePath '.\source.dipxml' `
  -OutputPath '.\merged.dipxml'
```

Use `-AnalyzeOnly` to evaluate a planned import without writing PCB XML. Omit `-WriteReviewCsv` for a preview without a CSV sidecar.

### Default settings — GUI and CLI

| Option | Default | Purpose |
|---|---|---|
| SourceMode | Auto | Auto, Shapes or Pours |
| TargetLayer | 0 | Destination copper layer ID |
| DuplicateMode | Skip | Skip or Allow duplicate outlines |
| CoordinateAlignment | Preserve | Preserve, Origins or Manual |
| GeometryScale | 1 | Additional scale about the source XML origin |
| OffsetX / OffsetY | 0 | Additive offsets in destination units |
| AllowUnitConversion | Off | Permit differing declared XML units |
| AutoAssignNet | On | Enable conservative net inference; use -DisableAutoAssignNet to opt out |
| SequentialPriority | On | Assign sequential priorities; use -DisableSequentialPriority to opt out |
| PriorityStart | 100 | First sequential priority |
| PriorityDirection | LeftToRight | Spatial ordering |
| AnalyzeOnly | Off | Preview without PCB export |
| CircularCenter | Outline | Center of destination outline bounds |
| StartAngle | 0° | Starting angle for circular/radial ordering |
| RadialRotation | Clockwise | Angular order within radial bands |
| RadialBands | 5 | Number of radial bands |
| Priority | 0 | Fixed priority only when sequential ordering is disabled |
| AllowUnsafeAlignment | Off | Explicit override of alignment safety checks |
| WriteReviewCsv | On (GUI export with auto assignment); Off (CLI) | Write planned assignment review CSV |

Both GUI and CLI enable automatic net assignment and sequential priorities by default. See script help for additional options.

### Copper settings

| Setting | Default |
|---|---:|
| Clearance | 0.020 in |
| Board clearance | 0.330 in |
| Line width | 0.013 in |
| Line spacing | 0.030 in |
| Spoke width | 0.013 in |
| Minimum area | 0 in² |

CLI settings use inches by default; `-SettingsUnits` supports inch, mm, mil or target. Verify settings against your design rules.

## Coordinate alignment

<!-- Illustration: ![Coordinate alignment modes](docs/images/04_alignment.jpg) — uncomment after uploading the JPEG. -->

- **Preserve:** retain the normalized source coordinates.
- **Origins:** translate incoming geometry using the difference between source and destination XML origins.
- **Manual:** use explicit destination-unit offsets without automatic origin translation.

Additional scaling is applied about the source origin after declared-unit normalization. Nonunity scaling requires a source origin. Offsets are additive in all modes. Potential 25.4x mismatches are advisory, never automatically corrected. Unsafe alignment can block export; use `-AllowUnsafeAlignment` only after independent verification.

## GENA v2 — automatic net assignment

<!-- Illustration: ![Pad surface coverage](docs/images/02_coverage.jpg) — uncomment after uploading the JPEG. -->

Geometric Evidence Net Assignment ranks existing destination nets using electrical connectivity and geometric evidence. Legacy v1 comparison is diagnostic only.

| Evidence | Weight |
|---|---:|
| Ratline connectivity | 35 |
| Qualifying pad surface coverage | 25 |
| Enclosed pad centers | 20 |
| Direct trace connectivity | 10 |
| Routed copper containment | 7 |
| Boundary depth | 3 |

The minimum assignment score is 20 and minimum winning margin is 5, subject to eligibility rules and a boundary-depth exception. Improved evidence extraction includes supported trace arcs, stored ratline endpoints, shifted pad copper and sampled custom/compound terminal geometry. Automatic inference is primarily focused on top-layer evidence.

Assigned new pours are marked poured; unresolved or assignment-disabled new pours remain unpoured. Existing pour states are preserved. Review assignments before manufacturing.

See [NET-ASSIGNMENT.md](NET-ASSIGNMENT.md) for algorithm background.

### Review CSV

<!-- Illustration: ![Net assignment and pour states](docs/images/03_assignment.jpg) — uncomment after uploading the JPEG. -->

Use `-WriteReviewCsv` with automatic net assignment enabled (the default) to produce `<OutputPath>.review.csv`. The GUI requests this automatically for exports with automatic assignment enabled. Analyze Only in the GUI does not reserve the report filename.

The report records planned decisions, net IDs, locations, reasons and evidence, including HIGH (unresolved) and REVIEW (competing) flags. It is not a DRC certificate. Existing reports are not overwritten.

## Sequential priorities

<!-- Illustration: ![Six sequential priority modes](docs/images/05_priorities.jpg) — uncomment after uploading the JPEG. -->

New pours can be ordered LeftToRight, RightToLeft, Clockwise, Counterclockwise, OutsideIn or InsideOut. Circular/radial ordering supports outline or origin center, start angle, radial rotation and band count. Existing priorities are preserved; collisions with existing priorities are reported. New sequential priorities are verified for uniqueness and range.

## PCB preservation and export safety

The destination PCB is read-only evidence except for the addition of new copper pours. The engine does not create nets or modify existing components, pads, traces, vias, ratlines, footprints, layers, board outline or origin.

Exports are staged in the destination directory, reparsed and verified before being moved to the requested new output path. Existing pour snapshots, new pour states and a normalized non-pour SHA-256 fingerprint are checked. Neither input nor an existing output file is overwritten.

## Development and testing

| Path | Purpose |
|---|---|
| Merge-DipTracePours.ps1 | CLI engine and embedded C# helpers |
| Start-PourImporter.ps1 | Windows Forms GUI |
| tests/ | Synthetic regression and local benchmark utilities |
| docs/ARCHITECTURE.md | Subsystem contracts and maintenance rules |
| docs/XML-COMPLIANCE.md | XML implementation notes |
| docs/PRODUCTION-VALIDATION.md | Private validation guidance |
| NET-ASSIGNMENT.md | Algorithm background |

Run the synthetic tests from a full source checkout using Windows PowerShell 5.1:

```powershell
.\tests\Test-Geometry.ps1
.\tests\Test-XmlHelpers.ps1
.\tests\Test-MergeIntegration.ps1
```

The Windows workflow also checks function documentation, PowerShell syntax, PSScriptAnalyzer errors and release archive integrity. The local benchmark utility can compare versions using private inputs; production fixtures, logs and benchmark results must remain outside the repository.

## Known limitations

- Unsupported curved incoming pour boundaries are rejected rather than approximated silently.
- Custom and compound pad coverage uses deterministic sampling, not exact area integration.
- Imported overlapping pours remain separate; exact Boolean union is not implemented.
- Some mirrored/bottom-side placements, layer-specific pad stacks and unsupported pad shapes require further work.
- Absolute geometric tolerances remain document-unit dependent.
- GENA v3 is a separate development effort. The PCB Layout plugin uses the weighted v2 engine.
- Automated checks do not certify every DipTrace XML representation or electrical design.

**Always inspect imported geometry and net assignments, repour and run DRC in DipTrace before manufacturing.**

## License

MIT — see [LICENSE](LICENSE) and [NOTICE.md](NOTICE.md).

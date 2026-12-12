# User guide — v1.5.0

## Install
Download the [stable ZIP](https://github.com/jn90z/diptrace-pour-import/releases/tag/v1.5.0), verify its SHA-256 checksum, extract and launch in Windows PowerShell 5.1.

```powershell
powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File .\Start-PourImporter.ps1
```

## Import a DXF
1. Select Import new pours, a complete destination PCB Layout XML, source DXF and a fresh output filename. Preserve coordinates unless a measured correction is needed. Set copper dimensions and click Start.
2. Choose a source layer, destination Top/Bottom and actual drawing units. A unique recognized copper layer is suggested; declared units are locked. Unitless files require explicit selection.
3. Review the DXF Geometry Inspector. Use original/repaired/overlay, Fit, selected/all repair, or Reset. Allow intersecting outlines defaults on in the GUI; turn off for non-overlapping designs. Invalid contours and nesting remain blocking. Continue accepts geometry; Close cancels the import. Cancel repair is enabled only while repair runs.
4. If automatic net assignment offers pad preferences, select None, Favor (+10pts) or Strong (+20pts). These are evidence-dependent bonuses, not unconditional net overrides.
5. If sequential priorities are enabled, the Priority Inspector opens automatically. Review the proposed sequence, configure ordering and approve/export. See [Priority Inspector](PRIORITY-INSPECTOR.md).
6. Open exported XML in DipTrace, inspect warnings, repour, verify intended nets and run DRC/connectivity checks.

## Update an existing PCB
Select Update existing pours and choose input and fresh output XML paths. Enable priority assignment and/or net assignment as needed. Existing valid nets are retained unless replacement is explicitly enabled. Polar ordering supports range filtering in this mode.

## Analyze only
Use this option to inspect the proposed operation without exporting PCB XML. Close the preview or rerun with Analyze only unchecked to approve export. Never overwrite the source.

## Screenshot plan
The supplied v1.5.0 captures cover the main window, DXF settings, linear and radial geometry, pad preferences, priority settings and both priority previews. Only sanitized, publication-approved screenshots should be added to this guide; do not include production geometry, private paths or part identifiers.

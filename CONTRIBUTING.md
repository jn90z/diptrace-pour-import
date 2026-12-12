# Contributing

Use Windows PowerShell 5.1 and DipTrace 5.3 for regression testing. Keep GUI and processing engine responsibilities separate. Prefer descriptive names, readable statements and comment-based help. Document coordinate conventions, numerical tolerances and decision rationale. Do not commit production PCB files or identifying logs.

## Validation

Run PSScriptAnalyzer if installed: `Invoke-ScriptAnalyzer -Path . -Recurse`. Parse scripts using the Windows PowerShell parser before running them. Compare exported net IDs, priorities, polygon coordinates, existing pours and non-pour XML against a known baseline. Exercise all six ordering modes, cardinal angles, both radial directions, origin choices, duplicates, malformed inputs and Analyze Only. Inspect execution logs; output existence alone is not success. Measure persistent GUI resources separately. Repour and run DRC in DipTrace.

Keep behavior changes separate from formatting and documentation changes. Describe tests actually performed and remaining limitations in pull requests.

## Shared DXF geometry development

`src/Dxf/DxfGeometry.cs` is the authoritative source for the 13 shared DXF geometry and scheduling classes. Edit that file, then run `powershell.exe -NoProfile -File .\tools\Sync-DxfGeometry.ps1 -Write` from the repository root. Commit the canonical source and both regenerated runtime scripts together. Run the same utility without `-Write` to verify exact parity. CI rejects drift before functional regression. Geometry unit tests compile the canonical file; GUI-specific tests extract production source using the PowerShell AST. The runtime remains two self-contained scripts: no `src` directory or compiler installation is needed by end users. Do not manually patch only one embedded shared class.

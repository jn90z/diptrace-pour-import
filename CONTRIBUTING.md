# Contributing

Use Windows PowerShell 5.1 and DipTrace 5.3 for regression testing. Keep GUI, engine and stress harness responsibilities separate. Prefer descriptive names, readable statements and comment-based help. Document coordinate conventions, numerical tolerances and decision rationale. Do not commit production PCB files or identifying logs.

## Validation

Run PSScriptAnalyzer if installed: `Invoke-ScriptAnalyzer -Path . -Recurse`. Parse scripts using the Windows PowerShell parser before running them. Compare exported net IDs, priorities, polygon coordinates, existing pours and non-pour XML against a known baseline. Exercise all six ordering modes, cardinal angles, both radial directions, origin choices, duplicates, malformed inputs and Analyze Only. Run the stress harness and inspect logs; output existence alone is not success. Measure persistent GUI resources separately. Repour and run DRC in DipTrace.

Keep behavior changes separate from formatting and documentation changes. Describe tests actually performed and remaining limitations in pull requests.

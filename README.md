# DipTrace PCB Layout plugin — development starting point

Status: research and design, December 2026. Target DipTrace 5.3 on Windows. Independent third-party plugin, not endorsed by Novarm.

## Official references

- [Plugin specification, pp. 3–4](https://www.diptrace.com/books/DipTrace_Plugins.pdf)
- [PCB XML specification, section 7: exchange and import merge](https://diptrace.com/support/tutorials/xml_specs_PCB_html/)
- [Tutorials and SDK context pack](https://www.diptrace.com/support/tutorials/)
- [DipTrace 5.3 help, section 3.14](https://www.diptrace.com/support/tutorials/help_html/)

The documented contract is an external EXE, launched with an exchange-file path. The host reads settings.xml at module startup. The EXE returns edited XML at the supplied path. The official sample sources and AI context archive should be inspected before finalizing the settings file; neither archive has been inspected in this research pass.

## Architecture and scope

Start with a small C# WinForms executable (candidate target .NET Framework 4.8, verify installed runtime) that invokes the existing PowerShell merge engine in a separate process. Keep one authoritative GENA implementation. Later migrate shared engine functions into typed C# only after parity testing. No injected DLL or proprietary API is required.

Proposed installed folder:
    <DipTrace installation>/Plugins/PCB/CopperPourImporter/
        settings.xml
        CopperPourImporter.exe
        Merge-DipTracePours.ps1
        LICENSE
        NOTICE.md

Proposed settings contract (not an installable settings.xml yet):
- Source Type: DipTrace_Pcb_Plugin
- Name: Copper Pour Importer
- ExeFile: CopperPourImporter.exe
- ExpMode: All, initially, to retain complete geometry, library and net evidence.
- ImpMode: Edit; Plane: All; Comp, Net, Shape, Table, Dim, Diff, Board, Trace: None; Stamp: No.
- Confirm actual export/import section nesting and flags against installed sample settings.xml and SDK. Never use whole-board import mode All for the production adapter.

## Exchange adapter

1. Validate single host-supplied exchange path and parse XML with DTD disabled. Never trust a file solely because its name is plugin_exchange.xml.
2. Use a private temporary workspace; preserve the original exchange until explicit Apply.
3. Present source XML picker, alignment, copper settings, priorities, auto assignment, Analyze and Apply/Cancel. Destination is supplied by host, not selected by user.
4. Run existing engine against original exchange and separate output path. Wait for child process; capture diagnostics and exit status. No shell command concatenation.
5. Verify full merged output using existing integrity checks. Extract only newly added pours using verified baseline identity/count. Do not use arbitrary XML differences as authorization.
6. Construct an Edit-mode payload with only approved new pours; omit their top-level Id attributes so DipTrace allocates IDs. Retain destination NetId references and verify host interpretation. Preserve required XML envelope and metadata per SDK. Do not include existing pours or unrelated object lists in the returned patch. Do not strip nested IDs indiscriminately.
7. Validate patch, then replace exchange file using a same-volume staged file and atomic replacement where supported. No mutation on failure, Analyze or Cancel before commit. Verify host behavior on unchanged exchange and exit codes; do not assume nonzero exit suppresses import. Establish safe no-op payload if necessary before enabling Apply.
8. DipTrace imports the result; inspect new pours, repour and run DRC/connectivity. Test undo and save behavior; do not assume host supports transactional rollback.

The current standalone engine generates sequential pour IDs and full XML. It must not be pointed directly at the host exchange as output. The adapter must implement the documented Edit-mode identity contract and avoid whole-list replacement. Net and trace lists must not be imported accidentally.

## Milestones

- P0: inspect installed sample settings and SDK; implement read-only diagnostic EXE with import disabled; verify menu discovery, argument quoting, Unicode paths, export completeness and process lifetime.
- P1: synthetic sacrificial board, single new pour, Edit-mode patch; verify allocated ID, net references, existing objects, cancellation, errors, fill state and undo.
- P2: integrate unchanged GENA v2 engine; add preview, Apply, logs and explicit review; compare standalone vs plugin geometry/net/settings/priority results.
- P3: support multiple pours, existing pours, alignment, circular priorities, duplicate handling, large boards and repeated invocation. Test 5.3 variants and supported Windows architectures.
- P4: optional selected-shape conversion directly in active board; retain original shapes initially. Any deletion must be explicitly authorized and tested separately using documented Enabled flag semantics.
- P5: reproducible Windows CI build, synthetic integration fixtures, install/uninstall instructions and ZIP packaging. No proprietary production board fixtures or vendor sample redistribution without license review.

## Acceptance gates

No production use until host round-trip tests confirm preservation of components, nets, traces, shapes, existing pours and settings; new IDs do not collide; cancel/error does not change active board; intended assignments and fill states match standalone baseline; DRC and connectivity are reviewed. Compare XML semantics, not just successful process exit. No statistical model changes on this branch.

## Next inputs

Obtain the installed PCB plugin sample settings.xml and source, plus the official SDK context pack. Record exact DipTrace version and test on a disposable PCB. This branch currently contains a plan, not a compiled or installable plugin.


## Proposed user experience

Launch Copper Pour Importer from Tools > Plugins in PCB Layout. The active PCB becomes the destination automatically. Select source geometry, configure alignment and copper settings (clearance 0.020 in, line width 0.013 in, line spacing 0.030 in, spoke width 0.013 in), enable automatic net assignment and sequential priorities as desired, then Analyze, Apply or Cancel. Optional legacy comparison is proposed, not implemented.

```mermaid
flowchart TD
 A[Active DipTrace PCB] --> B[Host XML exchange]
 B --> C[Plugin executable and source selection]
 C --> D[Existing GENA engine]
 D --> E[Validate merged output and construct pour-only patch]
 E --> F{Explicit Apply?}
 F -->|Yes| G[Return approved XML patch]
 F -->|No| H[Verified no-op or cancel]
 G --> I[DipTrace imports new pours]
 I --> J[Review connectivity and DRC]
```

## Standalone versus plugin

| Standalone | Proposed plugin |
|---|---|
| User exports destination XML | Host supplies active PCB XML |
| Engine generates sequential IDs | Host allocates IDs for new objects |
| Full merged board output | Restricted Edit-mode pour patch |
| User reopens merged XML | Host imports into active design |
| PowerShell GUI launcher | External C# WinForms executable |
| Separate PCB file | Active project integration |

The plugin is a potential long-term alternative to the standalone application, which remains useful for batch processing and regression testing. The existing engine remains the single authoritative implementation. See [plugin development notes](plugin/README.md) for the same integration contract. No executable plugin has been built or tested yet.

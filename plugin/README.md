# DipTrace PCB Layout plugin

Copper Pour Importer adds pours from a native ASCII DXF drawing or DipTrace PCB XML source to the active PCB. The plugin uses the stable v1.5.0 importer engine (plugin development build 1.5.0.3), including the shared geometry and priority inspectors, two-sided net assignment and native DXF import, weighted GENA v2, coordinate alignment, duplicate handling and sequential priorities. GENA and priority ordering start enabled.

## Install

1. Close DipTrace PCB Layout. Extract the plugin ZIP.
2. Copy the extracted `CopperPourImporter` folder into your DipTrace installation's `Plugins\PCB` directory. For example, use `C:\Program Files\DipTrace\Plugins\PCB\CopperPourImporter` when DipTrace is installed in its default location.
3. Restart PCB Layout. Open a copy of a board and choose **Tools → Plugins → Copper Pour Importer**.

The folder must contain `settings.xml`, `CopperPourImporter.exe`, `Start-PourImporter.ps1` and `Merge-DipTracePours.ps1` together. The plugin targets DipTrace 5.3 on Windows with .NET Framework 4.8 and Windows PowerShell 5.1. The .NET SDK is needed only to build the package. Use a short installation path if the host has trouble launching the EXE.

### Windows permissions

You need write access to the DipTrace installation's `Plugins\PCB` folder to install the plugin. If Windows protects that folder under `Program Files`, ask IT or an administrator to copy the plugin folder once. Then start DipTrace under your regular Windows account and launch the plugin from **Tools → Plugins**. [DipTrace plugin specification](https://www.diptrace.com/books/DipTrace_Plugins.pdf)

If you cannot install the plugin, extract the standalone importer to a folder you own. It merges exported PCB XML files into a separate output file that you can open in DipTrace. This workflow is subject to your PC's PowerShell policy. [Standalone v1.5.0 release](https://github.com/jn90z/diptrace-pour-import/releases/tag/v1.5.0)

## Import

1. Select a native DXF drawing or source PCB XML containing existing pours or filled shapes. The active project supplies the destination. There are no target or output file selectors in plugin mode; no separate PCB XML export or import is required.
2. Adjust alignment, dimensions, priorities, and automatic assignment as needed.
3. Choose **Prepare import**. For DXF, confirm the drawing layer, units and copper side, then inspect or repair the contours. When sequential priorities are enabled, choose **Continue to review** in the Priority Inspector. **Preview only (no board changes)** is read-only.
4. Inspect the final proposed assignments, then choose **Apply to active PCB** or **Cancel**. Only Apply returns that batch of outlines to DipTrace.
5. Check the additions and their intended connections, repour, run DRC and the connectivity check, and save the board normally in DipTrace. The plugin never writes the native PCB file directly.

Cancel or close before Apply to leave the live board as it was. Reopen the plugin to revise options after reviewing a batch. Detailed engine logs are local under `%LOCALAPPDATA%\DipTrace\PluginLogs`, with a temporary-folder fallback. Logs can contain design identifiers and coordinates. Existing XML import settings and geometry limitations are described in the [standalone README](https://github.com/jn90z/diptrace-pour-import/blob/main/README.md).

## Update existing pours (development)

Choose **Update existing pours** in the active PCB action selector. No source file is required. Select sequential priority assignment and/or automatic net assignment. By default, existing valid net assignments are retained; enable Replace existing nets only when intended. Preview ordering and confirm the final review before Apply. The review shows old → new priorities and nets and any additional records requiring repour.

The adapter independently verifies every original pour ID, unchanged outlines and layers, and unchanged non-pour board data. It returns only affected existing pours with their original IDs and Selected flags. An unchanged plan does not write the host exchange. The update fails closed if it would modify a locked/disabled pour, clear a net, change another object, or require removing an undocumented PCB-wide compressed fill cache. For the latter, unpour the copper in DipTrace and reopen the plugin. Repour affected layers and run DRC before saving.

These are development capabilities: actual DipTrace host acceptance, including Undo and selection/fill behavior, remains unverified. Experimental automatic copper generation is not included. Test on a disposable board first.

## Build and verify

Run from the repository root with the .NET 8 SDK on Windows:

```powershell
.\plugin\Build-Plugin.ps1
dotnet run --configuration Release --project .\plugin\tests\ExchangeTests.csproj -- "$PWD"
```

The build verifies the archive contents and writes the ZIP and SHA-256 file to `plugin\dist`. The Windows plugin workflow builds and uploads the installable archive after running the exchange tests.

DipTrace creates its exchange automatically; the launcher uses the SDK's complete-export and Edit-import contract. All intermediate PCB XML, repaired contours, pad preferences, and priority plans are kept in a private temporary workspace and removed when the launcher exits normally. The user can still explicitly save a repaired source DXF or a reusable arrangement if desired. It reads a private snapshot, reuses the standalone engine and checks both the existing pours and the rest of the merged board. The return payload contains only selected new pours with no IDs, or verified affected existing pours with original IDs. The [PCB XML specification](https://www.diptrace.com/support/tutorials/xml_specs_PCB_html/) documents Edit and Selected semantics. Apply verifies a staged sibling XML file before replacing the host exchange, and a no-op leaves the original content and timestamp intact. [DipTrace plugin specification](https://www.diptrace.com/books/DipTrace_Plugins.pdf) · [Official SDK context pack](https://www.diptrace.com/docs/plugin_sdk.zip)

## DipTrace host acceptance

Use a disposable copy of a DipTrace 5.3 project with an existing filled pour and routed nets. Confirm menu registration, window visibility, successful Analyze and Cancel, and repeated launch. Apply a batch with a net-assigned outline and an unresolved outline. Check new IDs, layer and net identity, and preservation of board routing and existing pours. Repour, run DRC/connectivity, then verify Undo and reopen. For existing-pour updates, test a known priority change, valid-net preservation, no-op, protected locked pours, and an unpoured board; check unchanged outline, net and route data, then repour and Undo. Repeat with a path containing spaces, a native DXF on Top and Bottom, deliberately unitless DXF, and cancel from both inspectors. Verify the engine's staged export does not write to the exchange before the final Apply. The automated exchange tests cover the adapter and engine. The host acceptance check verifies DipTrace's actual Edit import behavior.

To uninstall, close PCB Layout, remove the `CopperPourImporter` directory from `Plugins\PCB`, and restart PCB Layout.

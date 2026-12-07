# DipTrace PCB Layout plugin

Copper Pour Importer adds pours from a DipTrace PCB XML source to the active PCB. The plugin uses the v1.3.1 importer engine, including weighted GENA v2, coordinate alignment, duplicate handling and sequential priorities. GENA and priority ordering start enabled.

## Install

1. Close DipTrace PCB Layout. Extract the plugin ZIP.
2. Copy the extracted `CopperPourImporter` folder into your DipTrace installation's `Plugins\PCB` directory. For example, use `C:\Program Files\DipTrace\Plugins\PCB\CopperPourImporter` when DipTrace is installed in its default location.
3. Restart PCB Layout. Open a copy of a board and choose **Tools → Plugins → Copper Pour Importer**.

The folder must contain `settings.xml`, `CopperPourImporter.exe`, `Start-PourImporter.ps1` and `Merge-DipTracePours.ps1` together. The plugin targets DipTrace 5.3 on Windows with .NET Framework 4.8 and Windows PowerShell 5.1. The .NET SDK is needed only to build the package. Use a short installation path if the host has trouble launching the EXE.

### Windows permissions

You need write access to the DipTrace installation's `Plugins\PCB` folder to install the plugin. If Windows protects that folder under `Program Files`, ask IT or an administrator to copy the plugin folder once. Then start DipTrace under your regular Windows account and launch the plugin from **Tools → Plugins**. [DipTrace plugin specification](https://www.diptrace.com/books/DipTrace_Plugins.pdf)

If you cannot install the plugin, extract the standalone importer to a folder you own. It merges exported PCB XML files into a separate output file that you can open in DipTrace. This workflow is subject to your PC's PowerShell policy. [Standalone v1.3.1 release](https://github.com/jn90z/diptrace-pour-import/releases/tag/v1.3.1)

## Import

1. Create a source XML by exporting either existing source pours or filled shapes converted from DXF. The active project supplies the destination.
2. Select the source. Adjust alignment, dimensions, priorities, and automatic assignment as needed.
3. Use **Analyze only** to inspect diagnostics, or choose **Prepare import** to see the proposed net, layer, priority and review status for each new pour.
4. Inspect the proposed assignments, then choose **Apply** or **Cancel**. Apply returns that batch of outlines to DipTrace.
5. Check the additions and their intended connections, repour, run DRC and the connectivity check, and save the board.

Cancel or close before Apply to leave the live board as it was. Reopen the plugin to revise options after reviewing a batch. Detailed engine logs are local under `%LOCALAPPDATA%\DipTrace\PluginLogs`, with a temporary-folder fallback. Logs can contain design identifiers and coordinates. Existing XML import settings and geometry limitations are described in the [standalone README](https://github.com/jn90z/diptrace-pour-import/blob/main/README.md).

## Build and verify

Run from the repository root with the .NET 8 SDK on Windows:

```powershell
.\plugin\Build-Plugin.ps1
dotnet run --configuration Release --project .\plugin\tests\ExchangeTests.csproj -- "$PWD"
```

The build verifies the archive contents and writes the ZIP and SHA-256 file to `plugin\dist`. The Windows plugin workflow builds and uploads the installable archive after running the exchange tests.

The launcher uses the official SDK's complete-export and Edit-import contract. It reads a private snapshot, reuses the standalone engine and checks both the existing pours and the rest of the merged board. The return payload contains only the new selected pours with host-allocated IDs. Apply verifies a staged sibling XML file before replacing the host exchange, and a no-op leaves the original content and timestamp intact. [DipTrace plugin specification](https://www.diptrace.com/books/DipTrace_Plugins.pdf) · [Official SDK context pack](https://www.diptrace.com/docs/plugin_sdk.zip)

## DipTrace host acceptance

Use a disposable copy of a DipTrace 5.3 project with an existing filled pour and routed nets. Confirm menu registration, window visibility, successful Analyze and Cancel, and repeated launch. Apply a batch with a net-assigned outline and an unresolved outline. Check new IDs, layer and net identity, and preservation of board routing and existing pours. Repour, run DRC/connectivity, then verify Undo and reopen. Repeat with a path containing spaces. The automated exchange tests cover the adapter and engine. The host acceptance check verifies DipTrace's actual Edit import behavior.

To uninstall, close PCB Layout, remove the `CopperPourImporter` directory from `Plugins\PCB`, and restart PCB Layout.

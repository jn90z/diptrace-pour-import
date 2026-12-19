#requires -Version 5.1
<#
.SYNOPSIS
    Verify the compiled plugin's final review buttons without a DipTrace host.
#>
[CmdletBinding()]
param([Parameter(Mandatory)][string]$PluginExe)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Windows.Forms,System.Drawing
Add-Type -ReferencedAssemblies @('System.dll','System.Core.dll','System.Windows.Forms.dll','System.Drawing.dll') -TypeDefinition @'
using System;
using System.Collections;
using System.Collections.Generic;
using System.IO;
using System.Reflection;
using System.Windows.Forms;

public static class PluginReviewSmoke
{
    public static void Run(string executable)
    {
        Application.EnableVisualStyles();
        var assembly = Assembly.LoadFrom(executable);
        var planType = assembly.GetType("CopperPourImporter.ImportPlan", true);
        var pourType = assembly.GetType("CopperPourImporter.NewPour", true);
        var reviewType = assembly.GetType("CopperPourImporter.ReviewForm", true);
        var plan = Activator.CreateInstance(planType, true);
        var pour = Activator.CreateInstance(pourType, true);
        pourType.GetProperty("Id").SetValue(pour, 1, null);
        pourType.GetProperty("Net").SetValue(pour, "TEST_NET", null);
        pourType.GetProperty("Layer").SetValue(pour, "Top", null);
        pourType.GetProperty("Priority").SetValue(pour, "100", null);
        pourType.GetProperty("HasNet").SetValue(pour, true, null);
        var rows = (IList)Activator.CreateInstance(typeof(List<>).MakeGenericType(pourType));
        rows.Add(pour);
        planType.GetProperty("Pours").SetValue(plan, rows, null);
        var constructor = reviewType.GetConstructor(
            BindingFlags.Public | BindingFlags.NonPublic | BindingFlags.Instance,
            null, new[] { planType, typeof(Dictionary<int, string>), typeof(string), typeof(Action) }, null);
        if (constructor == null) throw new InvalidOperationException("Review constructor not found.");
        int applied = 0;
        Action apply = () => { applied++; };
        foreach (bool accept in new[] { false, true })
        {
            using (var dialog = (Form)constructor.Invoke(new object[] {
                plan, new Dictionary<int, string>(), Path.Combine(Path.GetTempPath(), "plugin-review-smoke.log"), apply
            }))
            {
                var commit = (Button)dialog.Controls.Find("ApplyToBoard", true)[0];
                var cancel = (Button)dialog.Controls.Find("CancelImport", true)[0];
                if (commit.Text != "Apply to active PCB" || dialog.CancelButton != cancel ||
                    cancel.DialogResult != DialogResult.Cancel || applied != 0)
                    throw new InvalidOperationException("Final review action controls are incorrect.");
                Exception clickError = null;
                dialog.Shown += delegate {
                    dialog.BeginInvoke(new Action(delegate {
                        try {
                            if (applied != 0) throw new InvalidOperationException("Review changed the PCB before Apply.");
                            (accept ? commit : cancel).PerformClick();
                        } catch (Exception error) {
                            clickError = error;
                        } finally {
                            if (dialog.DialogResult == DialogResult.None) dialog.Close();
                        }
                    }));
                };
                DialogResult result = dialog.ShowDialog();
                if (clickError != null) throw clickError;
                if (accept ? (applied != 1 || result != DialogResult.OK) :
                             (applied != 0 || result != DialogResult.Cancel))
                    throw new InvalidOperationException("Unexpected final review callback or dialog result.");
            }
        }
    }
}
'@
[PluginReviewSmoke]::Run((Resolve-Path -LiteralPath $PluginExe).ProviderPath)
Write-Output 'PASS: final review is non-mutating until explicit Apply to active PCB'

#requires -Version 5.1
<#
.SYNOPSIS
    Verify the compiled plugin's final review buttons without a DipTrace host.
#>
[CmdletBinding()]
param([Parameter(Mandatory)][string]$PluginExe)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Windows.Forms
[void][Windows.Forms.Application]::EnableVisualStyles()
$assembly=[Reflection.Assembly]::LoadFrom((Resolve-Path -LiteralPath $PluginExe).ProviderPath)
$planType=$assembly.GetType('CopperPourImporter.ImportPlan',$true)
$pourType=$assembly.GetType('CopperPourImporter.NewPour',$true)
$reviewType=$assembly.GetType('CopperPourImporter.ReviewForm',$true)
$plan=[Activator]::CreateInstance($planType,$true)
$listType=[System.Collections.Generic.List[object]].GetGenericTypeDefinition().MakeGenericType([type[]]@($pourType))
$rows=[Activator]::CreateInstance($listType)
$pour=[Activator]::CreateInstance($pourType,$true)
$pour.Id=1
$pour.Net='TEST_NET'
$pour.Layer='Top'
$pour.Priority='100'
$pour.HasNet=$true
$rows.Add($pour)
$plan.Pours=$rows
$reviews=New-Object 'System.Collections.Generic.Dictionary[int,string]'
$script:applied=0
$apply=[Action]{$script:applied++}
foreach ($decision in @('CancelImport','ApplyToBoard')) {
  $dialog=[Activator]::CreateInstance($reviewType,[object[]]@($plan,$reviews,(Join-Path ([IO.Path]::GetTempPath()) 'plugin-review-smoke.log'),$apply))
  try {
    $commit=$dialog.Controls.Find('ApplyToBoard',$true)
    $cancel=$dialog.Controls.Find('CancelImport',$true)
    if ($commit.Count -ne 1 -or $cancel.Count -ne 1 -or $commit[0].Text -ne 'Apply to active PCB' -or $dialog.CancelButton -ne $cancel[0]) {
      throw 'Final review action controls are incorrect.'
    }
    $dialog.Show()
    [Windows.Forms.Application]::DoEvents()
    if ($script:applied -ne 0) {throw 'Review changed the PCB before explicit Apply.'}
    $clicked=$dialog.Controls.Find($decision,$true)
    $clicked[0].PerformClick()
    if ($decision -eq 'CancelImport' -and $script:applied -ne 0) {throw 'Cancel invoked the apply callback.'}
    if ($decision -eq 'ApplyToBoard' -and ($script:applied -ne 1 -or $dialog.DialogResult -ne [Windows.Forms.DialogResult]::OK)) {
      throw 'Apply did not invoke the callback exactly once.'
    }
  } finally {$dialog.Dispose()}
}
Write-Output 'PASS: final review is non-mutating until explicit Apply to active PCB'

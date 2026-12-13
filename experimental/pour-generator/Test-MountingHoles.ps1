#requires -Version 5.1
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. (Join-Path $PSScriptRoot 'Invoke-NativePourPreview.ps1')
. (Join-Path $PSScriptRoot 'Convert-PadEvidence.ps1')
. (Join-Path $PSScriptRoot 'Convert-MountingHoles.ps1')
Initialize-NativePourEngine
[xml]$doc='<Source><Library><Pattern PatternStyle="P1"><Holes><Hole Id="1" X="2" Y="1" Diam="2" HoleDiam="1"/></Holes></Pattern></Library><Board><Components><Component Id="1" PatternStyle="P1" Side="Top" X="10" Y="10" Angle="1.5707963267948966"/><Component Id="2" PatternStyle="P1" Side="Bottom" X="20" Y="20" Angle="1.5707963267948966"/></Components><Holes><Hole Id="3" X="5" Y="5" Diam="3" HoleDiam="2"/></Holes></Board></Source>'
$holes=Convert-MountingHolesToSeed -Document $doc
if($holes.Length -ne 3){throw 'Incorrect hole count'}
if([Math]::Abs($holes[0].X-9) -gt 1e-9 -or [Math]::Abs($holes[0].Y-12) -gt 1e-9){throw 'Rotated top hole failed'}
if([Math]::Abs($holes[1].X-19) -gt 1e-9 -or [Math]::Abs($holes[1].Y-18) -gt 1e-9){throw 'Mirrored bottom hole failed'}
if($holes[2].Radius -ne 1.5){throw 'Outer exclusion diameter not preserved'}
if($holes[2].Distance(6.4,5) -ne 0){throw 'Mounting envelope not excluded'}
$doc.SelectSingleNode('/Source/Board/Holes/Hole').SetAttribute('HoleDiam','4')
$rejected=$false
try{[void](Convert-MountingHolesToSeed -Document $doc)}catch{$rejected=$true}
if(-not $rejected){throw 'Invalid drill diameter accepted'}
Write-Host 'Mounting hole regression passed'

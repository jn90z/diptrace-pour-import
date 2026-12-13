#requires -Version 5.1
$ErrorActionPreference='Stop'
if (-not ('CopperPourGeneration.PadSeed' -as [type])) {
    $src=(Get-Content (Join-Path $PSScriptRoot 'Territory.cs') -Raw)+"`n"+((Get-Content (Join-Path $PSScriptRoot 'PadSeed.cs') -Raw) -replace '(?m)^using .*;\r?\n','')
    Add-Type -TypeDefinition ("using System.Collections.Generic;`n"+$src)
}
$p=[CopperPourGeneration.PadSeed]::new('A','1:1',0,0,4,2,([Math]::PI/2))
$t=[CopperPourGeneration.TraceSeed]::new('B',5,-5,5,5,2)
if ([Math]::Abs($p.Distance(3,0)-2) -gt 1e-9) {throw 'Rotated rectangle distance failed'}
if ($p.Distance(0,1.5) -gt 1e-9) {throw 'Interior distance failed'}
$traces=[CopperPourGeneration.TraceSeed[]]@($t)
$pads=[CopperPourGeneration.PadSeed[]]@($p)
if ([CopperPourGeneration.CopperTerritory]::Nearest($traces,$pads,0,0,1e-9) -ne 'A') {throw 'Pad ownership failed'}
if ([CopperPourGeneration.CopperTerritory]::Nearest($traces,$pads,5,0,1e-9) -ne 'B') {throw 'Trace ownership failed'}
if ($null -ne [CopperPourGeneration.CopperTerritory]::Nearest($traces,$pads,2.5,0,1e-9)) {throw 'Tie rejection failed'}
Write-Host 'Pad seed smoke tests passed'

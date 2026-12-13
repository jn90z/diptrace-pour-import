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
$circle=[CopperPourGeneration.PadSeed]::new('A','circle',0,0,4,4,0,2)
$capsule=[CopperPourGeneration.PadSeed]::new('A','capsule',0,0,6,2,0,1)
$round=[CopperPourGeneration.PadSeed]::new('A','rounded',0,0,4,4,0,1)
if ([Math]::Abs($circle.Distance(3,4)-3) -gt 1e-9) {throw 'Circle distance failed'}
if ([Math]::Abs($capsule.Distance(4,0)-1) -gt 1e-9) {throw 'Capsule end distance failed'}
if ([Math]::Abs($capsule.Distance(0,2)-1) -gt 1e-9) {throw 'Capsule side distance failed'}
if ([Math]::Abs($round.Distance(2,2)-([Math]::Sqrt(2)-1)) -gt 1e-9) {throw 'Rounded corner distance failed'}
$rejected=$false
try { [void][CopperPourGeneration.PadSeed]::new('A','invalid',0,0,4,2,0,2) } catch {$rejected=$true}
if (-not $rejected) {throw 'Invalid radius accepted'}
Write-Host 'Pad seed smoke tests passed'

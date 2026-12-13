#requires -Version 5.1
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. (Join-Path $PSScriptRoot 'Invoke-NativePourPreview.ps1')
Initialize-NativePourEngine
$rects=[CopperPourGeneration.CopperRectangle[]]@(
    [CopperPourGeneration.CopperRectangle]::new('1',0,0,2,2)
    [CopperPourGeneration.CopperRectangle]::new('1',2,0,4,2)
    [CopperPourGeneration.CopperRectangle]::new('1',4,2,6,4)
    [CopperPourGeneration.CopperRectangle]::new('1',7,0,9,2)
    [CopperPourGeneration.CopperRectangle]::new('2',0,4,2,6))
$traces=[CopperPourGeneration.TraceSeed[]]@([CopperPourGeneration.TraceSeed]::new('1',0.5,0.5,1.5,0.5,0.4))
$pads=[CopperPourGeneration.PadSeed[]]@([CopperPourGeneration.PadSeed]::new('2','p',1,5,2,2,0))
$clean=[CopperPourGeneration.ConnectedCopper]::KeepAnchored($rects,$traces,$pads,0,0,10,8,1)
if($clean.Length -ne 3){throw 'Unexpected retained component count'}
if(@($clean | Where-Object {$_.Net -eq '1' -and $_.Right -gt 4}).Count){throw 'Unanchored or diagonal-only island retained'}
if(@($clean | Where-Object Net -eq '2').Count -ne 1){throw 'Pad-anchored copper removed'}
if(@($clean | Where-Object Net -eq '1').Count -ne 2){throw 'Edge-connected copper removed'}
Write-Host 'Copper connectivity regression passed'

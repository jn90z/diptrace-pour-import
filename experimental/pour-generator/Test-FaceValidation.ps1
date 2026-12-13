#requires -Version 5.1
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. (Join-Path $PSScriptRoot 'Invoke-NativePourPreview.ps1')
Initialize-NativePourEngine
$outline=[double[]]@(0,0,10,0,10,10,0,10)
$empty=[CopperPourGeneration.PadSeed[]]@()
$board=[CopperPourGeneration.BoardDomain]::new($outline,$empty,0)
$face=[CopperPourGeneration.CopperContour]::new('1',[double[]]@(2,2,8,2,8,8,2,8),$false)
$anchor=[CopperPourGeneration.TraceSeed]::new('1',3,3,7,3,0.5)
$own=[CopperPourGeneration.TraceSeed[]]@($anchor)
function Test-Face($domain,$traces,$pads){
    [CopperPourGeneration.FaceValidation]::Validate($face,$domain,$traces,$pads,0.5,0.5,0.5,0.2)
}
if(-not (Test-Face $board $own $empty)){throw 'Safe anchored polygon rejected'}
$foreign=[CopperPourGeneration.TraceSeed[]]@($anchor,[CopperPourGeneration.TraceSeed]::new('2',4,5,6,5,0.2))
if(Test-Face $board $foreign $empty){throw 'Interior foreign trace accepted'}
$pad=[CopperPourGeneration.PadSeed[]]@([CopperPourGeneration.PadSeed]::new('2','pad',5,5,1,1,0))
if(Test-Face $board $own $pad){throw 'Interior foreign pad accepted'}
$hole=[CopperPourGeneration.PadSeed[]]@([CopperPourGeneration.PadSeed]::new('excluded','hole',5,5,1,1,0,0.5))
$obstructed=[CopperPourGeneration.BoardDomain]::new($outline,$hole,0)
if(Test-Face $obstructed $own $empty){throw 'Interior mounting hole accepted'}
$nearEdge=[CopperPourGeneration.BoardDomain]::new([double[]]@(1.8,1.8,10,1.8,10,10,1.8,10),$empty,0)
if(Test-Face $nearEdge $own $empty){throw 'Board edge clearance violation accepted'}
if(Test-Face $board ([CopperPourGeneration.TraceSeed[]]@()) $empty){throw 'Unanchored copper accepted'}
Write-Host 'Physical face regression passed: interior trace, pad, hole, edge and missing anchor rejected'

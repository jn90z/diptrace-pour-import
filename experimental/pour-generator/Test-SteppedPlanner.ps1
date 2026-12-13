#requires -Version 5.1
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. (Join-Path $PSScriptRoot 'Invoke-NativePourPreview.ps1')
Initialize-NativePourEngine
$empty=[CopperPourGeneration.PadSeed[]]@()
$board=[CopperPourGeneration.BoardDomain]::new([double[]]@(0,0,13,0,13,12,0,12),$empty,0)
$traces=[CopperPourGeneration.TraceSeed[]]@(
    [CopperPourGeneration.TraceSeed]::new('1',2,2,2,10,0.3)
    [CopperPourGeneration.TraceSeed]::new('1',2,10,8,10,0.3)
    [CopperPourGeneration.TraceSeed]::new('2',11,2,11,10,0.3)
    [CopperPourGeneration.TraceSeed]::new('2',5,2,11,2,0.3))
$faces=[CopperPourGeneration.SteppedPlanner]::Build(1,1,12,11,$board,$traces,$empty,0.5,0.5,0.5,0.2,0.5,0.5)
if($null -eq $faces -or $faces.Length -ne 2){throw 'Automatic stepped separator not found'}
$q=[CopperPourGeneration.BoundaryQuality]::Measure($faces,0.5)
if($q.VertexCount -ne 12 -or $q.ConcaveCorners -ne 2){throw 'Expected intentional nonconvex pair'}
$straight=[CopperPourGeneration.TraceSeed[]]@($traces[0],$traces[2])
$s=[CopperPourGeneration.SteppedPlanner]::Build(1,1,12,11,$board,$straight,$empty,0.5,0.5,0.5,0.2,0.5,0.5)
if($null -eq $s -or ([CopperPourGeneration.BoundaryQuality]::Measure($s,0.5)).VertexCount -ne 8){throw 'Straight separator was not preferred'}
if($env:POUR_PREVIEW_ARTIFACT_DIR){
    [void](New-Item -ItemType Directory -Force -Path $env:POUR_PREVIEW_ARTIFACT_DIR)
    [CopperPourGeneration.PreviewDxf]::WritePathFirstPreview((Join-Path $env:POUR_PREVIEW_ARTIFACT_DIR 'path-first-stepped-auto.dxf'),$faces,4,'TOP')
}
Write-Host ("Automatic stepped planner: {0} vertices, {1} concave corners" -f $q.VertexCount,$q.ConcaveCorners)

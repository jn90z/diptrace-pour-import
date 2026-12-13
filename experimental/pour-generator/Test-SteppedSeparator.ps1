#requires -Version 5.1
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. (Join-Path $PSScriptRoot 'Invoke-NativePourPreview.ps1')
Initialize-NativePourEngine
$path=[CopperPourGeneration.SeparatorPoint[]]@(
    [CopperPourGeneration.SeparatorPoint]::new(4,1)
    [CopperPourGeneration.SeparatorPoint]::new(4,5)
    [CopperPourGeneration.SeparatorPoint]::new(7,5)
    [CopperPourGeneration.SeparatorPoint]::new(7,9))
$faces=[CopperPourGeneration.SharedSeparator]::Build($path,'1','2',1,1,10,9,0.5)
$q=[CopperPourGeneration.BoundaryQuality]::Measure($faces,0.5)
if($faces.Length -ne 2 -or $q.VertexCount -ne 12 -or $q.ConcaveCorners -ne 2){throw 'Expected two intentional stepped faces'}
$empty=[CopperPourGeneration.PadSeed[]]@()
$board=[CopperPourGeneration.BoardDomain]::new([double[]]@(0,0,11,0,11,10,0,10),$empty,0)
$traces=[CopperPourGeneration.TraceSeed[]]@(
    [CopperPourGeneration.TraceSeed]::new('1',2,2,2,8,0.3)
    [CopperPourGeneration.TraceSeed]::new('1',2,8,5,8,0.3)
    [CopperPourGeneration.TraceSeed]::new('2',9,2,9,8,0.3)
    [CopperPourGeneration.TraceSeed]::new('2',6,2,9,2,0.3))
foreach($face in $faces){
    if(-not [CopperPourGeneration.FaceValidation]::Validate($face,$board,$traces,$empty,0.5,0.5,0.5,0.1)){throw 'Stepped face physical validation failed'}
}
if($env:POUR_PREVIEW_ARTIFACT_DIR){
    [void](New-Item -ItemType Directory -Force -Path $env:POUR_PREVIEW_ARTIFACT_DIR)
    [CopperPourGeneration.PreviewDxf]::WritePathFirstPreview((Join-Path $env:POUR_PREVIEW_ARTIFACT_DIR 'path-first-stepped.dxf'),$faces,4,'TOP')
}
Write-Host ("Stepped separator: {0} vertices, {1} concave corners, {2} area" -f $q.VertexCount,$q.ConcaveCorners,$q.Area)

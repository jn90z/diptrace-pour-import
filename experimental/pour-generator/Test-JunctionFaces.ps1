#requires -Version 5.1
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. (Join-Path $PSScriptRoot 'Invoke-NativePourPreview.ps1')
Initialize-NativePourEngine
$regions=[CopperPourGeneration.CopperRectangle[]]@(
    [CopperPourGeneration.CopperRectangle]::new('1',0,0,4,10)
    [CopperPourGeneration.CopperRectangle]::new('2',5,0,10,4)
    [CopperPourGeneration.CopperRectangle]::new('3',5,5,10,10))
$n=[CopperPourGeneration.NetAdjacency]::Discover($regions,0,0,10,10,1,1)
$p=[CopperPourGeneration.ThreeNetJunction]::Plan($n,'1',0,0,10,10,0.01)
$f=[CopperPourGeneration.JunctionFaces]::Build($p,0,0,10,10,1,2)
$q=[CopperPourGeneration.BoundaryQuality]::Measure($f,0.5)
if($f.Length -ne 3 -or $q.VertexCount -ne 12 -or [Math]::Abs($q.Area-85) -gt 1e-8){throw 'Unexpected junction geometry'}
for($i=0;$i -lt $f.Length;$i++){
    $a=[CopperPourGeneration.PolygonPadSeed]::new($f[$i].Net,'test',$f[$i].XY)
    for($j=0;$j -lt $f.Length;$j++){
        if($i -eq $j){continue}
        for($k=0;$k -lt $f[$j].XY.Length;$k+=2){
            if($a.Distance($f[$j].XY[$k],$f[$j].XY[$k+1]) -lt 1-1e-9){throw 'Junction clearance violation'}
        }
    }
}
$rejected=$false
try{[void][CopperPourGeneration.JunctionFaces]::Build($p,0,0,10,10,1,5)}catch{$rejected=$true}
if(-not $rejected){throw 'Minimum width not enforced'}
if($env:POUR_PREVIEW_ARTIFACT_DIR){
    [void](New-Item -ItemType Directory -Force -Path $env:POUR_PREVIEW_ARTIFACT_DIR)
    [CopperPourGeneration.PreviewDxf]::WriteVectorPreview((Join-Path $env:POUR_PREVIEW_ARTIFACT_DIR 'path-first-three-net.dxf'),$f,4,'TOP')
}
Write-Host ("Three-net junction faces: {0} vertices, {1} square units, clearance verified" -f $q.VertexCount,$q.Area)

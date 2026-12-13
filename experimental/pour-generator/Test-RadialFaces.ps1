#requires -Version 5.1
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. (Join-Path $PSScriptRoot 'Invoke-NativePourPreview.ps1')
Initialize-NativePourEngine
$nets=[string[]]@('1','2','3')
$angles=[double[]]@(0,(2*[Math]::PI/3),(4*[Math]::PI/3))
$faces=[CopperPourGeneration.RadialFaces]::Build(0,0,10,1,0.5,0.05,$nets,$angles)
if($faces.Length -ne 3){throw 'Incorrect sector count'}
$outline=New-Object 'System.Collections.Generic.List[double]'
for($i=0;$i -lt 180;$i++){
    $a=2*[Math]::PI*$i/180
    $outline.Add(10*[Math]::Cos($a));$outline.Add(10*[Math]::Sin($a))
}
$empty=[CopperPourGeneration.PadSeed[]]@()
$board=[CopperPourGeneration.BoardDomain]::new($outline.ToArray(),$empty,0)
$traces=New-Object 'System.Collections.Generic.List[CopperPourGeneration.TraceSeed]'
for($i=0;$i -lt 3;$i++){
    $a=$angles[$i]+[Math]::PI/3
    $traces.Add([CopperPourGeneration.TraceSeed]::new($nets[$i],3*[Math]::Cos($a),3*[Math]::Sin($a),6*[Math]::Cos($a),6*[Math]::Sin($a),0.5))
}
foreach($f in $faces){
    if(-not [CopperPourGeneration.FaceValidation]::Validate($f,$board,$traces.ToArray(),$empty,0.5,0.5,0.5,0.1)){throw 'Radial face failed physical clearance'}
    $p=[CopperPourGeneration.PolygonPadSeed]::new($f.Net,'face',$f.XY)
    foreach($other in $faces){
        if($other.Net -eq $f.Net){continue}
        for($k=0;$k -lt $other.XY.Length;$k+=2){
            if($p.Distance($other.XY[$k],$other.XY[$k+1]) -lt 0.5-1e-8){throw 'Radial clearance violation'}
        }
    }
}
$q=[CopperPourGeneration.BoundaryQuality]::Measure($faces,0.05)
if($q.Area -le 200 -or $q.Area -ge [Math]::PI*81){throw 'Unexpected radial area'}
if($env:POUR_PREVIEW_ARTIFACT_DIR){
    [void](New-Item -ItemType Directory -Force -Path $env:POUR_PREVIEW_ARTIFACT_DIR)
    [CopperPourGeneration.PreviewDxf]::WritePathFirstPreview((Join-Path $env:POUR_PREVIEW_ARTIFACT_DIR 'path-first-round.dxf'),$faces,4,'TOP')
}
Write-Host ("Radial faces: {0} vertices; area {1}" -f $q.VertexCount,$q.Area)

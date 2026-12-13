#requires -Version 5.1
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. (Join-Path $PSScriptRoot 'Invoke-NativePourPreview.ps1')
Initialize-NativePourEngine
$traces=New-Object 'System.Collections.Generic.List[CopperPourGeneration.TraceSeed]'
for($i=0;$i -lt 3;$i++){
    $a=0.15+2*[Math]::PI*$i/3
    $traces.Add([CopperPourGeneration.TraceSeed]::new([string]($i+1),3*[Math]::Cos($a),3*[Math]::Sin($a),6*[Math]::Cos($a),6*[Math]::Sin($a),0.5))
}
$pads=[CopperPourGeneration.PadSeed[]]@()
$plan=[CopperPourGeneration.RadialPlanner]::Plan(0,0,$traces.ToArray(),$pads,0.5)
if($null -eq $plan -or $plan.Nets.Length -ne 3){throw 'Automatic radial planning failed'}
$faces=[CopperPourGeneration.RadialFaces]::Build(0,0,10,1,0.5,0.05,$plan.Nets,$plan.Angles)
$outline=New-Object 'System.Collections.Generic.List[double]'
for($i=0;$i -lt 180;$i++){
    $a=2*[Math]::PI*$i/180
    $outline.Add(10*[Math]::Cos($a));$outline.Add(10*[Math]::Sin($a))
}
$board=[CopperPourGeneration.BoardDomain]::new($outline.ToArray(),$pads,0)
foreach($face in $faces){
    if(-not [CopperPourGeneration.FaceValidation]::Validate($face,$board,$traces.ToArray(),$pads,0.5,0.5,0.5,0.1)){throw 'Automatically planned face violates physical geometry'}
}
$traces.Add([CopperPourGeneration.TraceSeed]::new('4',3,0,5,0,0.5))
if($null -ne [CopperPourGeneration.RadialPlanner]::Plan(0,0,$traces.ToArray(),$pads,0.5)){throw 'Interleaved net accepted'}
$traces.RemoveAt($traces.Count-1)
$central=[CopperPourGeneration.PadSeed[]]@([CopperPourGeneration.PadSeed]::new('1','center',0,0,0.5,0.5,0))
if($null -ne [CopperPourGeneration.RadialPlanner]::Plan(0,0,$traces.ToArray(),$central,0.5)){throw 'Central copper accepted'}
if($env:POUR_PREVIEW_ARTIFACT_DIR){
    [void](New-Item -ItemType Directory -Force -Path $env:POUR_PREVIEW_ARTIFACT_DIR)
    [CopperPourGeneration.PreviewDxf]::WritePathFirstPreview((Join-Path $env:POUR_PREVIEW_ARTIFACT_DIR 'path-first-round-auto.dxf'),$faces,4,'TOP')
}
Write-Host ('Automatic radial planning passed; boundaries in degrees: '+(($plan.Angles | ForEach-Object {$_*180/[Math]::PI}) -join ', '))

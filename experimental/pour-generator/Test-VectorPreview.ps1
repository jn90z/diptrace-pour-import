#requires -Version 5.1
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. (Join-Path $PSScriptRoot 'Invoke-NativePourPreview.ps1')
Initialize-NativePourEngine
$outline=New-Object 'System.Collections.Generic.List[double]'
for($i=0;$i -lt 180;$i++){
    $a=2*[Math]::PI*$i/180
    $outline.Add(10*[Math]::Cos($a));$outline.Add(10*[Math]::Sin($a))
}
$traces=@(
    [CopperPourGeneration.TraceSeed]::new('1',-5,-3,-2,3,0.6)
    [CopperPourGeneration.TraceSeed]::new('2',2,-3,5,3,0.6))
$holes=@([CopperPourGeneration.PadSeed]::new('excluded','hole',0,0,2,2,0,1))
$dir=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
[void](New-Item -ItemType Directory -Path $dir)
try{
    $argsMap=@{Outline=$outline.ToArray();TraceSeeds=$traces;PadSeeds=@();Exclusions=$holes;Side='TOP';Units='Millimeter';GridPitch=0.2;Clearance=0.5;BoardClearance=0.5;ExclusionClearance=0.5;OutlineApproximationError=0.002;MinimumCopperWidth=0.75;PreferredBoundaryStep=0.8}
    $a=Invoke-NativePourPreview @argsMap -OutputPath (Join-Path $dir 'orthogonal.dxf')
    $b=Invoke-NativePourPreview @argsMap -OutputPath (Join-Path $dir 'vector.dxf') -VectorPreview
    if($a.NetCount -ne 2 -or $b.NetCount -ne $a.NetCount -or $b.VertexCount -gt $a.VertexCount -or $b.CopperArea -gt $a.CopperArea+1e-8 -or $b.BaselineVertexCount -ne $a.VertexCount){throw 'Vector comparison invariant failed'}
    if(-not $b.VectorPreview -or $a.VectorPreview){throw 'Preview mode mismatch'}
    Write-Host ($a | ConvertTo-Json -Compress)
    Write-Host ($b | ConvertTo-Json -Compress)
}finally{Remove-Item -LiteralPath $dir -Recurse -Force}

#requires -Version 5.1
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'Invoke-NativePourPreview.ps1')
Initialize-NativePourEngine
$rects=[CopperPourGeneration.CopperRectangle[]]@(
    [CopperPourGeneration.CopperRectangle]::new('1',0,0,6,6)
    [CopperPourGeneration.CopperRectangle]::new('1',6,2,9,3)
    [CopperPourGeneration.CopperRectangle]::new('2',10,0,16,6))
$clean=[CopperPourGeneration.DfmCleanup]::Clean($rects,0,0,16,8,1,2,2)
if($clean.Length -ne 2){throw 'Expected two clean rectangles'}
foreach($r in $clean){
    if($r.Net -eq '1' -and $r.Right -gt 6){throw 'Narrow protrusion retained'}
}
$outline=New-Object 'System.Collections.Generic.List[double]'
for($i=0;$i -lt 180;$i++){
    $a=2*[Math]::PI*$i/180
    $outline.Add(5*[Math]::Cos($a));$outline.Add(5*[Math]::Sin($a))
}
$traces=@(
    [CopperPourGeneration.TraceSeed]::new('1',-2,-2,-2,2,0.2)
    [CopperPourGeneration.TraceSeed]::new('2',2,-2,2,2,0.2))
$holes=@([CopperPourGeneration.PadSeed]::new('excluded','hole',0,0,1,1,0,0.5))
$path=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString()+'.dxf')
try{
    $r=Invoke-NativePourPreview -Outline $outline.ToArray() -TraceSeeds $traces -PadSeeds @() -Exclusions $holes -OutputPath $path -Side TOP -Units Millimeter -GridPitch 0.1 -Clearance 0.5 -BoardClearance 0.5 -ExclusionClearance 0.5 -OutlineApproximationError 0.001 -MinimumCopperWidth 0.75 -PreferredBoundaryStep 0.4
    if($r.NetCount -ne 2 -or $r.CopperArea -le 0 -or $r.DfmRemovedArea -le 0 -or -not (Test-Path -LiteralPath $path)){throw 'Round DFM preview regression failed'}
    Write-Host ($r | ConvertTo-Json -Compress)
}finally{if(Test-Path -LiteralPath $path){Remove-Item -LiteralPath $path -Force}}

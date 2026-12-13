#requires -Version 5.1
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. (Join-Path $PSScriptRoot 'Invoke-NativePourPreview.ps1')
Initialize-NativePourEngine
$traces=@([CopperPourGeneration.TraceSeed]::new('1',2,2,2,6,0.4),[CopperPourGeneration.TraceSeed]::new('2',8,2,8,6,0.4))
$pads=@([CopperPourGeneration.PadSeed]::new('1','p1',2,2,1,1,0),[CopperPourGeneration.PadSeed]::new('2','p2',8,2,1,1,0))
$holes=@([CopperPourGeneration.PadSeed]::new('excluded','hole',5,4,2,2,0,1))
$path=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString()+'.dxf')
try {
    $r=Invoke-NativePourPreview -Outline @(0,0,10,0,10,8,0,8) -TraceSeeds $traces -PadSeeds $pads -Exclusions $holes -OutputPath $path -Side TOP -Units Millimeter -GridPitch 0.25 -Clearance 0.5 -BoardClearance 0.2 -ExclusionClearance 0.2 -OutlineApproximationError 0
    if(-not $r.PreviewOnly -or $r.NetCount -ne 2 -or $r.GridCells -ne 1280 -or $r.CopperArea -le 0 -or $r.Contours -le 0 -or $r.Exclusions -ne 1){throw 'Unexpected generation statistics'}
    if(-not (Test-Path -LiteralPath $path)){throw 'Missing DXF'}
    Write-Host ($r | ConvertTo-Json -Compress)
} finally {if(Test-Path -LiteralPath $path){Remove-Item -LiteralPath $path -Force}}

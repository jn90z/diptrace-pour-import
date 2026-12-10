<#
.SYNOPSIS
Tests valid and invalid synthetic rings and source immutability.
#>
$ErrorActionPreference = 'Stop'
Add-Type -Path @('DxfArcGeometry.cs','DxfRingValidator.cs','DxfRingRepair.cs' | ForEach-Object { Join-Path $PSScriptRoot $_ })
function New-Ring([double[]]$xy) {
    $points = New-Object 'DxfArcGeometry+Point[]' ($xy.Length / 2)
    for ($i=0; $i -lt $points.Length; $i++) {
        $points[$i] = New-Object 'DxfArcGeometry+Point' -ArgumentList $xy[2*$i],$xy[2*$i+1]
    }
    return ,$points
}
$valid = New-Ring @(0,0,1,0,2,0,2,2,0,2)
if ([DxfRingValidator]::Validate($valid).Length -ne 0) { throw 'Valid ring rejected' }
$removed = 0
$result = [DxfRingRepair]::Simplify($valid,[ref]$removed)
if ($removed -ne 1 -or $result.Length -ne 4 -or $valid.Length -ne 5 -or $valid[1].X -ne 1) { throw 'Simplification or immutability failed' }
foreach ($xy in @(@(0,0,2,2,0,2,2,0),@(0,0,2,0,1,0,2,2,0,2),@(0,0,2,0,2,0,2,2,0,2),@(0,0,1,0,2,0))) {
    $ring = New-Ring $xy
    if ([DxfRingValidator]::Validate($ring).Length -eq 0) { throw 'Invalid ring accepted' }
    $removed = 0
    $result = [DxfRingRepair]::Simplify($ring,[ref]$removed)
    if ($removed -ne 0 -or $result.Length -ne $ring.Length) { throw 'Invalid topology silently modified' }
}
Write-Host 'DXF topology and simplification regression passed.'

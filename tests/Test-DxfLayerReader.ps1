<#
.SYNOPSIS
Tests ASCII DXF layer discovery and conservative layer suggestions.
.DESCRIPTION
Uses synthetic drawings only. Runs in Windows PowerShell 5.1 without external modules.
#>
$ErrorActionPreference = 'Stop'
Add-Type -Path (Join-Path $PSScriptRoot 'DxfLayerReader.cs')
$path = [IO.Path]::GetTempFileName()
try {
    $pairs = @('0','SECTION','2','ENTITIES','0','LWPOLYLINE','8','COPPER POURS','0','LINE','8','SMD','0','POLYLINE','8','COPPER POURS','0','VERTEX','8','COPPER POURS','0','SEQEND','0','LINE','8','PAPER','67','1','0','ENDSEC','0','EOF')
    [IO.File]::WriteAllLines($path,[string[]]$pairs)
    $layers = [DxfLayerReader]::Read($path)
    if ($layers.Count -ne 2) { throw 'Unexpected layer count' }
    if (($layers | Where-Object Name -eq 'COPPER POURS').Count -ne 2) { throw 'Incorrect entity count' }
    if ([DxfLayerReader]::Suggest($layers) -ne 'COPPER POURS') { throw 'Preferred layer not selected' }
    $pairs = @('0','SECTION','2','ENTITIES','0','LINE','8','pours','0','LINE','8','copper_pours','0','ENDSEC','0','EOF')
    [IO.File]::WriteAllLines($path,[string[]]$pairs)
    if ($null -ne [DxfLayerReader]::Suggest([DxfLayerReader]::Read($path))) { throw 'Ambiguous selection must not be automatic' }
    [IO.File]::WriteAllLines($path,[string[]]@('0','SECTION','2','ENTITIES'))
    $rejected = $false
    try { [void][DxfLayerReader]::Read($path) } catch { $rejected = $true }
    if (!$rejected) { throw 'Incomplete DXF accepted' }
    Write-Host 'DXF layer discovery regression passed.'
} finally {
    Remove-Item -LiteralPath $path -Force
}

<#
.SYNOPSIS
Tests ASCII DXF layer discovery and conservative layer suggestions.
.DESCRIPTION
Uses synthetic drawings only. Runs in Windows PowerShell 5.1 without external modules.
#>
$ErrorActionPreference = 'Stop'
# Compile the actual shipping GUI metadata reader, not a separate copy.
$guiPath=Join-Path (Split-Path $PSScriptRoot -Parent) 'Start-PourImporter.ps1'
$tokens=$null; $errors=$null
$ast=[System.Management.Automation.Language.Parser]::ParseFile($guiPath,[ref]$tokens,[ref]$errors)
if ($errors.Count) {throw ($errors | Out-String)}
$source=@($ast.FindAll({param($n) $n -is [System.Management.Automation.Language.StringConstantExpressionAst] -and $n.Value -match 'public static class DxfLayerReader\s*\{'},$true))
if ($source.Count -ne 1) {throw 'Expected exactly one production DXF layer reader source'}
Add-Type -TypeDefinition $source[0].Value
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
    foreach ($alias in @('POURS','POUR','COPPERPOURS','COPPERPOUR','COPPER_POURS','COPPER_POUR','Copper Pours','copper-pour','COPPER',' copper ')) {
        [IO.File]::WriteAllLines($path,[string[]]@('0','SECTION','2','ENTITIES','0','LWPOLYLINE','8',$alias,'0','LINE','8','ANNOTATIONS','0','ENDSEC','0','EOF'))
        $actual=[DxfLayerReader]::Suggest([DxfLayerReader]::Read($path))
        if ($actual -cne $alias.Trim()) {throw "Layer alias not recognized: $alias"}
    }
    [IO.File]::WriteAllLines($path,[string[]]@('0','SECTION','2','ENTITIES','0','LINE','8','COPPER','0','LINE','8','POUR','0','ENDSEC','0','EOF'))
    if ($null -ne [DxfLayerReader]::Suggest([DxfLayerReader]::Read($path))) {throw 'Multiple aliases must require manual selection'}
    [IO.File]::WriteAllLines($path,[string[]]@('0','SECTION','2','ENTITIES','0','LINE','8','COPPERNOTES','0','LINE','8','POUR_GUIDES','0','ENDSEC','0','EOF'))
    if ($null -ne [DxfLayerReader]::Suggest([DxfLayerReader]::Read($path))) {throw 'Unrecognized prefix matches must not be selected'}
    [IO.File]::WriteAllLines($path,[string[]]@('0','SECTION','2','ENTITIES'))
    $rejected = $false
    try { [void][DxfLayerReader]::Read($path) } catch { $rejected = $true }
    if (!$rejected) { throw 'Incomplete DXF accepted' }
    # Unit metadata is compiled from the same actual GUI source.
    foreach ($code in @(0,1,4,9)) {
        [IO.File]::WriteAllLines($path,[string[]]@('0','SECTION','2','HEADER','9','$INSUNITS','70',[string]$code,'0','ENDSEC','0','EOF'))
        if ([DxfImportUnitMetadata]::Read($path) -ne $code) {throw "Incorrect declared unit: $code"}
    }
    [IO.File]::WriteAllLines($path,[string[]]@('0','SECTION','2','HEADER','0','ENDSEC','0','EOF'))
    if ([DxfImportUnitMetadata]::Read($path) -ne 0) {throw 'Missing units must remain unspecified'}
    Write-Host 'Production DXF layer and unit metadata regression passed.'
} finally {
    Remove-Item -LiteralPath $path -Force
}

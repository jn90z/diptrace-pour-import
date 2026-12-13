#requires -Version 5.1
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
if (-not ('CopperPourGeneration.PolygonPadSeed' -as [type])) {
    $src=(Get-Content (Join-Path $PSScriptRoot 'Territory.cs') -Raw)+"`n"+((Get-Content (Join-Path $PSScriptRoot 'PadSeed.cs') -Raw) -replace '(?m)^using .*;\r?\n','')
    Add-Type -TypeDefinition ("using System.Collections.Generic;`n"+$src)
}
. (Join-Path $PSScriptRoot 'Convert-PadEvidence.ps1')
[xml]$style='<PadStyle><MainStack Shape="Rectangle" Width="2" Height="2" XOff="1" YOff="0"/><Terminals><Terminal Shape="Polygon" X="3" Y="0" Angle="0"><Points><Point X="0" Y="0"/><Point X="1" Y="0"/><Point X="1" Y="1"/><Point X="0" Y="1"/><Point X="0" Y="0"/></Points></Terminal></Terminals></PadStyle>'
$surface=[pscustomobject]@{MirrorX=$true;Angle=0.0;Stack=$style.DocumentElement.SelectSingleNode('MainStack');CoverageTemplate=[pscustomobject]@{HasTerminals=$true;StyleNode=$style.DocumentElement}}
$pad=[pscustomobject]@{X=10.0;Y=5.0;Net='7';Layers=@('0');Surface=$surface}
$evidence=@{'1:1'=$pad}
$seeds=Convert-PadEvidenceToSeed -Evidence $evidence -Layer '0' -ExpectedPadKeys @('1:1')
if ($seeds.Count -ne 2) {throw 'Compound surface count failed'}
if ($seeds[0].X -ne 9 -or $seeds[0].Y -ne 5) {throw 'Mirrored main offset failed'}
if ($seeds[1].Distance(6.5,5.5) -gt 1e-9) {throw 'Mirrored polygon interior failed'}
if ([Math]::Abs($seeds[1].Distance(8,5.5)-1) -gt 1e-9) {throw 'Mirrored polygon distance failed'}
foreach($seed in $seeds) {if ($seed.Net -ne '7') {throw 'Net preservation failed'}}
$surface.Angle=[Math]::PI/2
$seeds=Convert-PadEvidenceToSeed -Evidence $evidence -Layer '0' -ExpectedPadKeys @('1:1')
if ($seeds[1].Distance(9.5,1.5) -gt 1e-9) {throw 'Rotated mirrored polygon failed'}
$style.DocumentElement.SelectSingleNode('Terminals/Terminal/Points/Point').SetAttribute('Arc','Y')
$rejected=$false
try {[void](Convert-PadEvidenceToSeed -Evidence $evidence -Layer '0' -ExpectedPadKeys @('1:1'))} catch {$rejected=$true}
if (-not $rejected) {throw 'Unsupported curved polygon accepted'}
Write-Host 'Pad evidence regression passed'

#requires -Version 5.1
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$dir=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
[void](New-Item -ItemType Directory -Path $dir)
try {
    $source=Join-Path $dir 'round.dipxml'
    $output=Join-Path $dir 'comparison'
    @'
<Source Type="DipTrace-PCB" Units="mm"><Board>
<CopperLayers><Lay Id="0"><Name>Top</Name></Lay><Lay Id="1"><Name>Bottom</Name></Lay></CopperLayers>
<BoardOutline><Points><Point X="0" Y="10"/><Point X="10" Y="0" Arc="Y"/><Point X="20" Y="10"/><Point X="10" Y="20" Arc="Y"/></Points></BoardOutline>
<Nets>
<Net Id="1"><Name>A</Name><Traces><Trace><Points><Point X="5" Y="6"/><Point X="7" Y="10" Lay="0" Width="0.6"/><Point X="5" Y="14" Lay="0" Width="0.6"/></Points></Trace></Traces></Net>
<Net Id="2"><Name>B</Name><Traces><Trace><Points><Point X="15" Y="6"/><Point X="13" Y="10" Lay="0" Width="0.6"/><Point X="15" Y="14" Lay="0" Width="0.6"/></Points></Trace></Traces></Net>
</Nets>
<Holes><Hole Id="1" X="10" Y="10" Diam="2" HoleDiam="1"/></Holes>
<Shapes>
<Shape Id="1" Type="Polyline" AllLayers="N" Layer="Route Keepout" LayId="0" LineWidth="0"><Points><Point X="8" Y="4"/><Point X="12" Y="4"/></Points></Shape>
<Shape Id="2" Type="Arc" AllLayers="N" Layer="Route Keepout" LayId="0" LineWidth="0"><Points><Point X="8" Y="16"/><Point X="10" Y="17"/><Point X="12" Y="16"/></Points></Shape>
<Shape Id="3" Type="Polyline" AllLayers="N" Layer="Route Keepout" LayId="0" LineWidth="0"><Points><Point X="10" Y="2"/></Points></Shape>
<Shape Id="4" Type="Polyline" AllLayers="N" Layer="Route Keepout" LayId="1" LineWidth="0"><Points><Point X="1" Y="10"/><Point X="19" Y="10"/></Points></Shape>
</Shapes>
</Board></Source>
'@ | Set-Content -LiteralPath $source -Encoding UTF8
    $hash=(Get-FileHash -LiteralPath $source).Hash
    & (Join-Path $PSScriptRoot 'Compare-PourPreviews.ps1') -TargetPath $source -OutputDirectory $output -GridPitch 0.2 -Clearance 0.5 -BoardClearance 0.5 -ArcTolerance 0.01 -MinimumCopperWidth 0.75 -PreferredBoundaryStep 0.8 -RouteKeepoutsAsStrokes -ConfirmNoUnmodeledCopperOrExclusions
    foreach($name in @('orthogonal.dxf','vector.dxf','orthogonal.json','vector.json','comparison.csv','comparison.svg','generation.log')){
        $file=Get-Item -LiteralPath (Join-Path $output $name)
        if($file.Length -eq 0){throw "Empty comparison artifact: $name"}
    }
    [xml]$svg=Get-Content -LiteralPath (Join-Path $output 'comparison.svg') -Raw
    $a=Get-Content -LiteralPath (Join-Path $output 'orthogonal.json') -Raw | ConvertFrom-Json
    $b=Get-Content -LiteralPath (Join-Path $output 'vector.json') -Raw | ConvertFrom-Json
    if($a.NetCount -ne 2 -or $b.NetCount -ne 2 -or $a.Exclusions -lt 4){throw 'Unexpected keepout or net inventory'}
    if($svg.SelectNodes('//*[local-name()="polygon"]').Count -ne ($a.Contours+$b.Contours)){throw 'SVG polygon count mismatch'}
    if((Get-FileHash -LiteralPath $source).Hash -ne $hash){throw 'Source modified'}
    Write-Host 'Full comparison workflow passed'
    if($env:POUR_PREVIEW_ARTIFACT_DIR){
        [void](New-Item -ItemType Directory -Force -Path $env:POUR_PREVIEW_ARTIFACT_DIR)
        Copy-Item -LiteralPath $output -Destination $env:POUR_PREVIEW_ARTIFACT_DIR -Recurse
    }
} finally {Remove-Item -LiteralPath $dir -Recurse -Force}

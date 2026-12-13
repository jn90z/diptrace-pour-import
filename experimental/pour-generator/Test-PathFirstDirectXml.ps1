#requires -Version 5.1
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$dir=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
[void](New-Item -ItemType Directory -Path $dir)
try{
    $source=Join-Path $dir 'radial.dipxml'
    $output=Join-Path $dir 'radial.dxf'
    @'
<Source Type="DipTrace-PCB" Units="mm"><Board>
<CopperLayers><Lay Id="0"><Name>Top</Name></Lay><Lay Id="1"><Name>Bottom</Name></Lay></CopperLayers>
<BoardOutline><Points><Point X="-10" Y="0"/><Point X="0" Y="-10" Arc="Y"/><Point X="10" Y="0"/><Point X="0" Y="10" Arc="Y"/></Points></BoardOutline>
<Nets>
<Net Id="1"><Name>A</Name><Traces><Trace><Points><Point X="3" Y="0"/><Point X="6" Y="0" Lay="0" Width="0.5"/></Points></Trace></Traces></Net>
<Net Id="2"><Name>B</Name><Traces><Trace><Points><Point X="-1.5" Y="2.598076211"/><Point X="-3" Y="5.196152423" Lay="0" Width="0.5"/></Points></Trace></Traces></Net>
<Net Id="3"><Name>C</Name><Traces><Trace><Points><Point X="-1.5" Y="-2.598076211"/><Point X="-3" Y="-5.196152423" Lay="0" Width="0.5"/></Points></Trace></Traces></Net>
</Nets></Board></Source>
'@ | Set-Content -LiteralPath $source -Encoding UTF8
    $hash=(Get-FileHash -LiteralPath $source).Hash
    $result=& (Join-Path $PSScriptRoot 'Generate-DipTracePours.ps1') -TargetPath $source -OutputPath $output -GridPitch 0.1 -Clearance 0.5 -BoardClearance 0.5 -ArcTolerance 0.05 -PathFirstRadial -ConfirmNoUnmodeledCopperOrExclusions
    if($result.Strategy -ne 'PathFirstRadial' -or $result.NetCount -ne 3 -or $result.Contours -ne 3 -or -not (Test-Path -LiteralPath $output)){throw 'Path-first direct XML failed'}
    if((Get-FileHash -LiteralPath $source).Hash -ne $hash){throw 'Source changed'}
    if($env:POUR_PREVIEW_ARTIFACT_DIR){
        [void](New-Item -ItemType Directory -Force -Path $env:POUR_PREVIEW_ARTIFACT_DIR)
        Copy-Item -LiteralPath $output -Destination (Join-Path $env:POUR_PREVIEW_ARTIFACT_DIR 'path-first-direct-xml.dxf')
        $result | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $env:POUR_PREVIEW_ARTIFACT_DIR 'path-first-direct-xml.json') -Encoding UTF8
    }
    $result | ConvertTo-Json -Compress
}finally{Remove-Item -LiteralPath $dir -Recurse -Force}

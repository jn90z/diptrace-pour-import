#requires -Version 5.1
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$dir=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
[void](New-Item -ItemType Directory -Path $dir)
try{
    $source=Join-Path $dir 'convex.dipxml'
    $output=Join-Path $dir 'convex.dxf'
    @'
<Source Type="DipTrace-PCB" Units="mm"><Board>
<CopperLayers><Lay Id="0"><Name>Top</Name></Lay><Lay Id="1"><Name>Bottom</Name></Lay></CopperLayers>
<BoardOutline><Points><Point X="0" Y="0"/><Point X="20" Y="0"/><Point X="20" Y="10"/><Point X="0" Y="10"/></Points></BoardOutline>
<Nets>
<Net Id="1"><Name>A</Name><Traces><Trace><Points><Point X="3" Y="3"/><Point X="3" Y="7" Lay="0" Width="0.5"/></Points></Trace></Traces></Net>
<Net Id="2"><Name>B</Name><Traces><Trace><Points><Point X="10" Y="3"/><Point X="10" Y="7" Lay="0" Width="0.5"/></Points></Trace></Traces></Net>
<Net Id="3"><Name>C</Name><Traces><Trace><Points><Point X="17" Y="3"/><Point X="17" Y="7" Lay="0" Width="0.5"/></Points></Trace></Traces></Net>
</Nets></Board></Source>
'@ | Set-Content -LiteralPath $source -Encoding UTF8
    $hash=(Get-FileHash -LiteralPath $source).Hash
    $result=& (Join-Path $PSScriptRoot 'Generate-DipTracePours.ps1') -TargetPath $source -OutputPath $output -GridPitch 0.1 -Clearance 0.5 -BoardClearance 0.5 -ArcTolerance 0.05 -PathFirstConvex -ConfirmNoUnmodeledCopperOrExclusions
    if($result.Strategy -ne 'PathFirstConvex' -or $result.NetCount -ne 3 -or $result.VertexCount -gt 18 -or -not (Test-Path -LiteralPath $output)){throw 'Convex XML preview failed'}
    if((Get-FileHash -LiteralPath $source).Hash -ne $hash){throw 'Source changed'}
    $bad=Join-Path $dir 'inseparable.dipxml'
    (Get-Content -LiteralPath $source -Raw).Replace('X="10"','X="3"') | Set-Content -LiteralPath $bad -Encoding UTF8
    $badout=Join-Path $dir 'bad.dxf'
    $rejected=$false
    try{& (Join-Path $PSScriptRoot 'Generate-DipTracePours.ps1') -TargetPath $bad -OutputPath $badout -GridPitch 0.1 -Clearance 0.5 -BoardClearance 0.5 -ArcTolerance 0.05 -PathFirstConvex -ConfirmNoUnmodeledCopperOrExclusions}catch{$rejected=$true}
    if(-not $rejected -or (Test-Path -LiteralPath $badout)){throw 'Inseparable nets not rejected'}
    if($env:POUR_PREVIEW_ARTIFACT_DIR){
        [void](New-Item -ItemType Directory -Force -Path $env:POUR_PREVIEW_ARTIFACT_DIR)
        Copy-Item -LiteralPath $output -Destination (Join-Path $env:POUR_PREVIEW_ARTIFACT_DIR 'path-first-convex.dxf')
        $result | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $env:POUR_PREVIEW_ARTIFACT_DIR 'path-first-convex.json') -Encoding UTF8
    }
    $result | ConvertTo-Json -Compress
}finally{Remove-Item -LiteralPath $dir -Recurse -Force}

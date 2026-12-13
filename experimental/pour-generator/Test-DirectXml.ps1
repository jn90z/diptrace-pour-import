#requires -Version 5.1
$ErrorActionPreference='Stop'
$dir=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
[void](New-Item -ItemType Directory -Path $dir)
try {
    $inputPath=Join-Path $dir 'board.dipxml'
    $outputPath=Join-Path $dir 'preview.dxf'
    @'
<Source Type="DipTrace-PCB" Units="mm"><Board>
<CopperLayers><Lay Id="0"><Name>Top</Name></Lay><Lay Id="1"><Name>Bottom</Name></Lay></CopperLayers>
<BoardOutline><Points><Point X="0" Y="5"/><Point X="5" Y="0" Arc="Y"/><Point X="10" Y="5"/><Point X="5" Y="10" Arc="Y"/></Points></BoardOutline>
<Nets>
<Net Id="1"><Name>A</Name><Traces><Trace><Points><Point X="2" Y="4"/><Point X="3" Y="5" Lay="0" Width="0.3" Arc="Y"/><Point X="2" Y="6" Lay="0" Width="0.3"/></Points></Trace></Traces></Net>
<Net Id="2"><Name>B</Name><Traces><Trace><Points><Point X="8" Y="4"/><Point X="8" Y="6" Lay="0" Width="0.3"/></Points></Trace></Traces></Net>
</Nets></Board></Source>
'@ | Set-Content -LiteralPath $inputPath -Encoding UTF8
    $hash=(Get-FileHash -LiteralPath $inputPath).Hash
    $result=& (Join-Path $PSScriptRoot 'Generate-DipTracePours.ps1') -TargetPath $inputPath -OutputPath $outputPath -GridPitch 0.25 -Clearance 0.5 -BoardClearance 0.2 -ArcTolerance 0.01 -ConfirmNoUnmodeledCopperOrExclusions
    if(-not $result.PreviewOnly -or $result.NetCount -ne 2 -or $result.TraceSeeds -le 2 -or -not (Test-Path -LiteralPath $outputPath)){throw 'Direct XML regression failed'}
    if((Get-FileHash -LiteralPath $inputPath).Hash -ne $hash){throw 'Source modified'}
    Write-Host 'Direct XML regression passed'
} finally {Remove-Item -LiteralPath $dir -Recurse -Force}

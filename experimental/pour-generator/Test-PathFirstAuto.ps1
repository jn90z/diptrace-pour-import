#requires -Version 5.1
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$dir=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
[void](New-Item -ItemType Directory -Path $dir)
try{
    $source=Join-Path $dir 'local.dipxml'
    $output=Join-Path $dir 'local.dxf'
    $xml='<Source Type="DipTrace-PCB" Units="mm"><Board><CopperLayers><Lay Id="0"><Name>Top</Name></Lay><Lay Id="1"><Name>Bottom</Name></Lay></CopperLayers><BoardOutline><Points><Point X="0" Y="0"/><Point X="30" Y="0"/><Point X="30" Y="30"/><Point X="0" Y="30"/></Points></BoardOutline><Nets>'
    $id=0
    foreach($x in @(5,25)){
        foreach($y in @(5,15,25)){
            $id++
            $xml+=('<Net Id="{0}"><Name>N{0}</Name><Traces><Trace><Points><Point X="{1}" Y="{2}"/><Point X="{1}" Y="{3}" Lay="0" Width="0.5"/></Points></Trace></Traces></Net>' -f $id,$x,($y-1),($y+1))
        }
    }
    $xml+='</Nets></Board></Source>'
    $xml | Set-Content -LiteralPath $source -Encoding UTF8
    $hash=(Get-FileHash -LiteralPath $source).Hash
    $argsCommon=@{GridPitch=0.15;Clearance=0.5;BoardClearance=0.5;ArcTolerance=0.05;PathFirstAuto=$true;ConfirmNoUnmodeledCopperOrExclusions=$true}
    $r=& (Join-Path $PSScriptRoot 'Generate-DipTracePours.ps1') -TargetPath $source -OutputPath $output @argsCommon
    if($r.NetCount -ne 6 -or $r.Contours -ne 6 -or $r.VertexCount -gt 36 -or -not (Test-Path -LiteralPath $output)){throw 'Automatic strategy XML regression failed'}
    $report=Get-Content -LiteralPath ($output+'.strategies.json') -Raw | ConvertFrom-Json
    if($report.Attempts.Count -ne 4 -or $report.Selected -ne $r.Strategy -or $report.ExpectedNets -ne 6){throw 'Invalid automatic strategy report'}
    if((Get-FileHash -LiteralPath $source).Hash -ne $hash){throw 'Source changed'}
    $bad=Join-Path $dir 'overlap.dipxml'
    $xml.Replace('X="25"','X="5"') | Set-Content -LiteralPath $bad -Encoding UTF8
    $badout=Join-Path $dir 'bad.dxf'
    $rejected=$false
    try{& (Join-Path $PSScriptRoot 'Generate-DipTracePours.ps1') -TargetPath $bad -OutputPath $badout @argsCommon}catch{$rejected=$true}
    if(-not $rejected -or (Test-Path -LiteralPath $badout)){throw 'Overlapping nets were not rejected'}
    $failure=Get-Content -LiteralPath ($badout+'.strategies.json') -Raw | ConvertFrom-Json
    if($null -ne $failure.Selected -or @($failure.Attempts | Where-Object {$_.Success}).Count -ne 0){throw 'Failed strategy report incorrect'}
    if($env:POUR_PREVIEW_ARTIFACT_DIR){
        [void](New-Item -ItemType Directory -Force -Path $env:POUR_PREVIEW_ARTIFACT_DIR)
        Copy-Item -LiteralPath $output -Destination (Join-Path $env:POUR_PREVIEW_ARTIFACT_DIR 'path-first-auto.dxf')
        Copy-Item -LiteralPath ($output+'.strategies.json') -Destination (Join-Path $env:POUR_PREVIEW_ARTIFACT_DIR 'path-first-auto.strategies.json')
        $r | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $env:POUR_PREVIEW_ARTIFACT_DIR 'path-first-auto.json') -Encoding UTF8
    }
    $r | ConvertTo-Json -Compress
}finally{Remove-Item -LiteralPath $dir -Recurse -Force}

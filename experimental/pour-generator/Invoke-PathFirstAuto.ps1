#requires -Version 5.1
function Invoke-PathFirstAuto {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][double[]]$Outline,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$TraceSeeds,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$PadSeeds,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Exclusions,
        [Parameter(Mandatory)][string]$OutputPath,
        [Parameter(Mandatory)][ValidateSet('TOP','BOTTOM')][string]$Side,
        [Parameter(Mandatory)][ValidateSet('Inch','Millimeter')][string]$Units,
        [Parameter(Mandatory)][double]$GridPitch,
        [Parameter(Mandatory)][double]$Clearance,
        [Parameter(Mandatory)][double]$BoardClearance,
        [Parameter(Mandatory)][double]$ArcTolerance,
        [double]$MinimumCopperWidth=0,
        [double]$PreferredBoundaryStep=0
    )
    $ErrorActionPreference='Stop'
    $full=[IO.Path]::GetFullPath($OutputPath)
    $report=$full+'.strategies.json'
    if([IO.File]::Exists($full) -or [IO.File]::Exists($report)){throw 'Output or strategy report already exists'}
    $dir=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
    [void](New-Item -ItemType Directory -Path $dir)
    $expected=@(@($TraceSeeds)+@($PadSeeds) | Select-Object -ExpandProperty Net -Unique).Count
    $results=New-Object System.Collections.ArrayList
    $candidates=New-Object System.Collections.ArrayList
    $common=@{Outline=$Outline;TraceSeeds=$TraceSeeds;PadSeeds=$PadSeeds;Exclusions=$Exclusions;Side=$Side;Units=$Units;GridPitch=$GridPitch;Clearance=$Clearance;BoardClearance=$BoardClearance;ArcTolerance=$ArcTolerance}
    try{
        foreach($strategy in @('Local','Convex','Radial','Stepped')){
            $tmp=Join-Path $dir ($strategy+'.dxf')
            try{
                $cmd='Invoke-PathFirst'+$strategy
                if($strategy -eq 'Stepped'){$r=& $cmd @common -OutputPath $tmp -MinimumCopperWidth $MinimumCopperWidth -PreferredBoundaryStep $PreferredBoundaryStep}
                else{$r=& $cmd @common -OutputPath $tmp}
                if($r.NetCount -ne $expected -or -not [IO.File]::Exists($tmp)){throw 'Incomplete net coverage'}
                [void]$candidates.Add($r)
                [void]$results.Add([pscustomobject]@{Strategy=$strategy;Success=$true;Vertices=$r.VertexCount;Area=$r.CopperArea;ConcaveCorners=$r.ConcaveCorners;Reason=$null})
            }catch{
                [void]$results.Add([pscustomobject]@{Strategy=$strategy;Success=$false;Vertices=$null;Area=$null;ConcaveCorners=$null;Reason=$_.Exception.Message})
            }
        }
        $winner=$null
        if($candidates.Count){
            # Exclude candidates sacrificing more than 10 percent of the
            # largest validated preview, then prioritize simple geometry.
            $max=($candidates | Measure-Object -Property CopperArea -Maximum).Maximum
            $winner=$candidates | Where-Object {$_.CopperArea -ge 0.9*$max} |
                Sort-Object VertexCount,ConcaveCorners,@{Expression='CopperArea';Descending=$true},Strategy | Select-Object -First 1
        }
        $summary=[pscustomobject]@{Selected=if($null -eq $winner){$null}else{$winner.Strategy};ExpectedNets=$expected;MinimumNeckVerified=$false;AllAnchorsVerified=$false;Attempts=@($results)}
        $stream=[IO.File]::Open($report,[IO.FileMode]::CreateNew)
        try{$writer=New-Object IO.StreamWriter($stream);try{$writer.Write(($summary | ConvertTo-Json -Depth 5))}finally{$writer.Dispose()}}finally{$stream.Dispose()}
        if($null -eq $winner){throw "No complete path-first candidate; inspect $report"}
        [IO.File]::Copy($winner.OutputPath,$full,$false)
        $winner.OutputPath=$full
        $winner | Add-Member -NotePropertyName StrategyReport -NotePropertyValue $report
        $winner
    }finally{Remove-Item -LiteralPath $dir -Recurse -Force}
}

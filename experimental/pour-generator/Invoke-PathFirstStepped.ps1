#requires -Version 5.1
function Invoke-PathFirstStepped {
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
        [double]$MinimumCopperWidth=0,
        [double]$PreferredBoundaryStep=0,
        [Parameter(Mandatory)][double]$ArcTolerance
    )
    $ErrorActionPreference='Stop'
    Initialize-NativePourEngine
    if($Outline.Length -lt 6 -or $Outline.Length%2 -or $GridPitch -le 0 -or $Clearance -le 0 -or $BoardClearance -lt 0 -or $ArcTolerance -le 0){throw 'Invalid stepped preview parameters'}
    $timer=[Diagnostics.Stopwatch]::StartNew()
    $inset=$BoardClearance+$ArcTolerance+2*$GridPitch
    if($Outline.Length -ne 8){throw 'Stepped preview currently requires a rectangular outline'}
    $xs=@($Outline[0],$Outline[2],$Outline[4],$Outline[6])
    $ys=@($Outline[1],$Outline[3],$Outline[5],$Outline[7])
    $xb=$xs | Measure-Object -Minimum -Maximum
    $yb=$ys | Measure-Object -Minimum -Maximum
    for($i=0;$i -lt 8;$i+=2){
        if($Outline[$i] -notin @($xb.Minimum,$xb.Maximum) -or $Outline[$i+1] -notin @($yb.Minimum,$yb.Maximum)){throw 'Not an axis-aligned rectangle'}
    }
    $scale=if($Units -eq 'Inch'){1}else{25.4}
    if($MinimumCopperWidth -eq 0){$MinimumCopperWidth=0.030*$scale}
    if($PreferredBoundaryStep -eq 0){$PreferredBoundaryStep=0.040*$scale}
    $traces=[CopperPourGeneration.TraceSeed[]]$TraceSeeds
    $pads=[CopperPourGeneration.PadSeed[]]$PadSeeds
    $board=[CopperPourGeneration.BoardDomain]::new($Outline,[CopperPourGeneration.PadSeed[]]$Exclusions,$ArcTolerance)
    $faces=[CopperPourGeneration.SteppedPlanner]::Build(($xb.Minimum+$inset),($yb.Minimum+$inset),($xb.Maximum-$inset),($yb.Maximum-$inset),$board,$traces,$pads,$Clearance,$BoardClearance,$Clearance,$GridPitch,$MinimumCopperWidth,$PreferredBoundaryStep)
    if($null -eq $faces -or $faces.Length -eq 0){throw 'No supported stepped separator found; no preview written'}
    foreach($face in $faces){
        if(-not [CopperPourGeneration.FaceValidation]::Validate($face,$board,$traces,$pads,$Clearance,$BoardClearance,$Clearance,$GridPitch)){
            throw "Stepped face failed physical validation for net $($face.Net); no preview written"
        }
    }
    $quality=[CopperPourGeneration.BoundaryQuality]::Measure($faces,$GridPitch)
    $full=[IO.Path]::GetFullPath($OutputPath)
    $unitCode=if($Units -eq 'Inch'){1}else{4}
    [CopperPourGeneration.PreviewDxf]::WritePathFirstPreview($full,$faces,$unitCode,$Side)
    $timer.Stop()
    [pscustomobject]@{
        PreviewOnly=$true;Strategy='PathFirstStepped';OutputPath=$full;NetCount=$faces.Length
        Contours=$faces.Length;CopperArea=$quality.Area;VertexCount=$quality.VertexCount
        ConcaveCorners=$quality.ConcaveCorners;BoundaryLength=$quality.Perimeter
        TraceSeeds=$traces.Length;PadSeeds=$pads.Length;Exclusions=$Exclusions.Count
        ElapsedMilliseconds=$timer.ElapsedMilliseconds;Units=$Units;Side=$Side
        MinimumNeckVerified=$false;AllAnchorsVerified=$false
    }
}

#requires -Version 5.1
function Invoke-PathFirstConvex {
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
        [Parameter(Mandatory)][double]$ArcTolerance
    )
    $ErrorActionPreference='Stop'
    Initialize-NativePourEngine
    if($Outline.Length -lt 6 -or $Outline.Length%2 -or $GridPitch -le 0 -or $Clearance -le 0 -or $BoardClearance -lt 0 -or $ArcTolerance -le 0){throw 'Invalid convex preview parameters'}
    $timer=[Diagnostics.Stopwatch]::StartNew()
    $inset=$BoardClearance+$ArcTolerance+2*$GridPitch
    $domain=[CopperPourGeneration.ConvexInset]::Build($Outline,$inset)
    if($null -eq $domain -or $domain.Length -lt 6){throw 'Unsupported convex outline or empty inset; no preview written'}
    $traces=[CopperPourGeneration.TraceSeed[]]$TraceSeeds
    $pads=[CopperPourGeneration.PadSeed[]]$PadSeeds
    $board=[CopperPourGeneration.BoardDomain]::new($Outline,[CopperPourGeneration.PadSeed[]]$Exclusions,$ArcTolerance)
    $faces=[CopperPourGeneration.ConvexPartition]::Build($domain,$traces,$pads,$Clearance)
    if($null -eq $faces -or $faces.Length -eq 0){throw 'Nets are not separable by supported straight boundaries; no preview written'}
    foreach($face in $faces){
        if(-not [CopperPourGeneration.FaceValidation]::Validate($face,$board,$traces,$pads,$Clearance,$BoardClearance,$Clearance,$GridPitch)){
            throw "Convex face failed physical validation for net $($face.Net); no preview written"
        }
    }
    $quality=[CopperPourGeneration.BoundaryQuality]::Measure($faces,$GridPitch)
    $full=[IO.Path]::GetFullPath($OutputPath)
    $unitCode=if($Units -eq 'Inch'){1}else{4}
    [CopperPourGeneration.PreviewDxf]::WritePathFirstPreview($full,$faces,$unitCode,$Side)
    $timer.Stop()
    [pscustomobject]@{
        PreviewOnly=$true;Strategy='PathFirstConvex';OutputPath=$full;NetCount=$faces.Length
        Contours=$faces.Length;CopperArea=$quality.Area;VertexCount=$quality.VertexCount
        ConcaveCorners=$quality.ConcaveCorners;BoundaryLength=$quality.Perimeter
        TraceSeeds=$traces.Length;PadSeeds=$pads.Length;Exclusions=$Exclusions.Count
        ElapsedMilliseconds=$timer.ElapsedMilliseconds;Units=$Units;Side=$Side
        MinimumNeckVerified=$false;AllAnchorsVerified=$false
    }
}

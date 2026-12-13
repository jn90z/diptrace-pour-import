#requires -Version 5.1
function Invoke-PathFirstRadial {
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
    if($Outline.Length -lt 24 -or $Outline.Length%2 -or $GridPitch -le 0 -or $Clearance -le 0 -or $BoardClearance -lt 0 -or $ArcTolerance -le 0){throw 'Invalid radial preview parameters'}
    $timer=[Diagnostics.Stopwatch]::StartNew()
    $xs=@();$ys=@()
    for($i=0;$i -lt $Outline.Length;$i+=2){$xs+=$Outline[$i];$ys+=$Outline[$i+1]}
    $xb=$xs | Measure-Object -Minimum -Maximum
    $yb=$ys | Measure-Object -Minimum -Maximum
    $cx=($xb.Minimum+$xb.Maximum)/2;$cy=($yb.Minimum+$yb.Maximum)/2
    $radius=($xb.Maximum-$xb.Minimum+$yb.Maximum-$yb.Minimum)/4
    if($radius -le 0){throw 'Invalid circle radius'}
    # This is a candidate circle fit, not proof of the board domain.
    # The independent full-area validator still checks the actual outline.
    for($i=0;$i -lt $Outline.Length;$i+=2){
        $dx=$Outline[$i]-$cx;$dy=$Outline[$i+1]-$cy
        if([Math]::Abs([Math]::Sqrt($dx*$dx+$dy*$dy)-$radius) -gt 4*$ArcTolerance){throw 'Unsupported noncircular outline for radial preview'}
    }
    $traces=[CopperPourGeneration.TraceSeed[]]$TraceSeeds
    $pads=[CopperPourGeneration.PadSeed[]]$PadSeeds
    $board=[CopperPourGeneration.BoardDomain]::new($Outline,[CopperPourGeneration.PadSeed[]]$Exclusions,$ArcTolerance)
    $plan=[CopperPourGeneration.RadialPlanner]::Plan($cx,$cy,$traces,$pads,$Clearance)
    if($null -eq $plan){throw 'Radial topology unsupported; no preview written'}
    # Leave extra margin for conservative tile validation and arc approximation.
    $inset=$BoardClearance+2*$ArcTolerance+2*$GridPitch
    $faces=[CopperPourGeneration.RadialFaces]::Build($cx,$cy,$radius,$inset,$Clearance,$ArcTolerance,$plan.Nets,$plan.Angles)
    foreach($face in $faces){
        if(-not [CopperPourGeneration.FaceValidation]::Validate($face,$board,$traces,$pads,$Clearance,$BoardClearance,$Clearance,$GridPitch)){
            throw "Radial face failed physical validation for net $($face.Net); no preview written"
        }
    }
    $quality=[CopperPourGeneration.BoundaryQuality]::Measure($faces,$GridPitch)
    $full=[IO.Path]::GetFullPath($OutputPath)
    $unitCode=if($Units -eq 'Inch'){1}else{4}
    [CopperPourGeneration.PreviewDxf]::WritePathFirstPreview($full,$faces,$unitCode,$Side)
    $timer.Stop()
    [pscustomobject]@{
        PreviewOnly=$true;Strategy='PathFirstRadial';OutputPath=$full;NetCount=$plan.Nets.Length
        Contours=$faces.Length;CopperArea=$quality.Area;VertexCount=$quality.VertexCount
        ConcaveCorners=$quality.ConcaveCorners;BoundaryLength=$quality.Perimeter
        TraceSeeds=$traces.Length;PadSeeds=$pads.Length;Exclusions=$Exclusions.Count
        ElapsedMilliseconds=$timer.ElapsedMilliseconds;Units=$Units;Side=$Side
        MinimumNeckVerified=$false;AllAnchorsVerified=$false
    }
}

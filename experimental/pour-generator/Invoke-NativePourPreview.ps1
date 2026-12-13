#requires -Version 5.1
function Initialize-NativePourEngine {
    if ('CopperPourGeneration.PreviewDxf' -as [type]) {return}
    $code=foreach($file in @('Territory.cs','SeparatorPath.cs','SeparatorClearance.cs','SeparatorCorridor.cs','SharedSeparator.cs','NetAdjacency.cs','ThreeNetJunction.cs','JunctionFaces.cs','FaceValidation.cs','RadialFaces.cs','RadialPlanner.cs','ConvexPartition.cs','ConvexInset.cs','LocalPartition.cs','SteppedPlanner.cs','ArcGeometry.cs','TraceInventory.cs','PadSeed.cs','BoardDomain.cs','CellAllocation.cs','DfmCleanup.cs','ConnectedCopper.cs','OrthogonalUnion.cs','HoleSafeContours.cs','BoundaryQuality.cs','DiagonalSimplifier.cs','VectorPreviewGate.cs','PreviewDxf.cs')) {
        (Get-Content -LiteralPath (Join-Path $PSScriptRoot $file) -Raw) -replace '(?m)^using .*;\r?\n',''
    }
    Add-Type -TypeDefinition ("using System; using System.Collections.Generic; using System.Linq; using System.IO; using System.Text; using System.Globalization; using System.Xml;`n"+($code -join "`n")) -ReferencedAssemblies @('System.dll','System.Core.dll','System.Xml.dll') -ErrorAction Stop
}
function Invoke-NativePourPreview {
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
        [Parameter(Mandatory)][double]$ExclusionClearance,
        [Parameter(Mandatory)][double]$OutlineApproximationError,
        [double]$MinimumCopperWidth=0,
        [double]$PreferredBoundaryStep=0,
        [switch]$VectorPreview
    )
    $ErrorActionPreference='Stop'
    Initialize-NativePourEngine
    if ([double]::IsNaN($GridPitch) -or [double]::IsInfinity($GridPitch) -or $GridPitch -le 0) {throw 'Invalid grid pitch'}
    if ($Outline.Length -lt 6 -or $Outline.Length % 2) {throw 'Invalid outline'}
    $board=[CopperPourGeneration.BoardDomain]::new($Outline,[CopperPourGeneration.PadSeed[]]$Exclusions,$OutlineApproximationError)
    $xs=@();$ys=@()
    for($i=0;$i -lt $Outline.Length;$i+=2){$xs+=$Outline[$i];$ys+=$Outline[$i+1]}
    $xb=$xs | Measure-Object -Minimum -Maximum
    $yb=$ys | Measure-Object -Minimum -Maximum
    $ox=$xb.Minimum;$oy=$yb.Minimum
    $cols=[Math]::Ceiling(($xb.Maximum-$ox)/$GridPitch)
    $rows=[Math]::Ceiling(($yb.Maximum-$oy)/$GridPitch)
    if($cols -lt 1 -or $rows -lt 1 -or $cols*$rows -gt 2000000){throw 'Grid exceeds native preview limits'}
    $traces=[CopperPourGeneration.TraceSeed[]]$TraceSeeds
    $pads=[CopperPourGeneration.PadSeed[]]$PadSeeds
    $timer=[Diagnostics.Stopwatch]::StartNew()
    $rects=[CopperPourGeneration.CellAllocation]::Generate($board,$traces,$pads,$ox,$oy,[int]$cols,[int]$rows,$GridPitch,$Clearance,$BoardClearance,$ExclusionClearance)
    if($rects.Length -eq 0){throw 'No eligible copper regions'}
    $rawArea=0.0
    foreach($r in $rects){$rawArea+=($r.Right-$r.Left)*($r.Top-$r.Bottom)}
    $unitScale=if($Units -eq 'Inch'){1.0}else{25.4}
    if($MinimumCopperWidth -eq 0){$MinimumCopperWidth=0.030*$unitScale}
    if($PreferredBoundaryStep -eq 0){$PreferredBoundaryStep=0.040*$unitScale}
    $rects=[CopperPourGeneration.DfmCleanup]::Clean($rects,$ox,$oy,[int]$cols,[int]$rows,$GridPitch,$MinimumCopperWidth,$PreferredBoundaryStep)
    if($rects.Length -eq 0){throw 'DFM removed all eligible copper; review settings'}
    $dfmArea=0.0
    foreach($r in $rects){$dfmArea+=($r.Right-$r.Left)*($r.Top-$r.Bottom)}
    $rects=[CopperPourGeneration.ConnectedCopper]::KeepAnchored($rects,$traces,$pads,$ox,$oy,[int]$cols,[int]$rows,$GridPitch)
    if($rects.Length -eq 0){throw 'No anchored copper remains after DFM cleanup'}
    $contours=[CopperPourGeneration.HoleSafeContours]::Build($rects,$ox,$oy,$GridPitch)
    $baseline=[CopperPourGeneration.BoundaryQuality]::Measure($contours,$PreferredBoundaryStep)
    $accepted=0
    if($VectorPreview){
        $contours=[CopperPourGeneration.CopperContour[]]@(foreach($c in $contours){
            $candidate=[CopperPourGeneration.VectorPreviewGate]::Choose($c,$traces,$pads,$ox,$oy,$GridPitch,$MinimumCopperWidth,$PreferredBoundaryStep,$PreferredBoundaryStep)
            if($candidate.XY.Length -lt $c.XY.Length){$accepted++}
            $candidate
        })
    }
    $quality=[CopperPourGeneration.BoundaryQuality]::Measure($contours,$PreferredBoundaryStep)
    $unitCode=if($Units -eq 'Inch'){1}else{4}
    $full=[IO.Path]::GetFullPath($OutputPath)
    if($VectorPreview){[CopperPourGeneration.PreviewDxf]::WriteVectorPreview($full,$contours,$unitCode,$Side.ToUpperInvariant())}
    else{[CopperPourGeneration.PreviewDxf]::WriteContours($full,$contours,$unitCode,$Side.ToUpperInvariant())}
    $timer.Stop()
    $area=0.0
    foreach($r in $rects){$area+=($r.Right-$r.Left)*($r.Top-$r.Bottom)}
    [pscustomobject]@{
        PreviewOnly=$true;OutputPath=$full;GridCells=$cols*$rows
        TraceSeeds=$traces.Length;PadSeeds=$pads.Length;Exclusions=$Exclusions.Count
        Rectangles=$rects.Length;Contours=$contours.Length;CopperArea=$quality.Area;RawCopperArea=$rawArea;DfmRemovedArea=($rawArea-$dfmArea);IslandRemovedArea=($dfmArea-$area);TotalRemovedArea=($rawArea-$quality.Area);VectorRemovedArea=($baseline.Area-$quality.Area)
        MinimumCopperWidth=$MinimumCopperWidth;PreferredBoundaryStep=$PreferredBoundaryStep
        VectorPreview=[bool]$VectorPreview;AcceptedVectorContours=$accepted;BaselineVertexCount=$baseline.VertexCount;BaselineBoundaryLength=$baseline.Perimeter
        VertexCount=$quality.VertexCount;ShortEdges=$quality.ShortEdges;ConcaveCorners=$quality.ConcaveCorners
        BoundaryLength=$quality.Perimeter;MinimumEdge=$quality.MinimumEdge
        NetCount=@($contours | Select-Object -ExpandProperty Net -Unique).Count
        ElapsedMilliseconds=$timer.ElapsedMilliseconds;Units=$Units;Side=$Side
    }
}

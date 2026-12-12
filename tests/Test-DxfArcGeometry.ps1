<#
.SYNOPSIS
Checks adaptive DXF bulge approximation against analytical circular geometry.
#>
$ErrorActionPreference = 'Stop'
Add-Type -Path (Join-Path (Split-Path $PSScriptRoot -Parent) 'src/Dxf/DxfGeometry.cs')
$a = New-Object 'DxfArcGeometry+Point' -ArgumentList 0.0,0.0
$b = New-Object 'DxfArcGeometry+Point' -ArgumentList 2.0,0.0
$tolerance = 0.00005
foreach ($bulge in @(0.1,-0.1,1.0,-1.0,2.0,-2.0)) {
    $points = [DxfArcGeometry]::Tessellate($a,$b,$bulge,$tolerance,100000)
    $radius = ([Math]::Abs($bulge)+1/[Math]::Abs($bulge))/2
    $cy = (1/$bulge-$bulge)/2
    if ($points[0].X -ne 0 -or $points[0].Y -ne 0 -or $points[-1].X -ne 2 -or $points[-1].Y -ne 0) { throw 'Endpoints changed' }
    if ($points[1].Y * $bulge -ge 0) { throw 'Incorrect bulge direction' }
    for ($i=1; $i -lt $points.Count; $i++) {
        $x = ($points[$i].X+$points[$i-1].X)/2-1
        $y = ($points[$i].Y+$points[$i-1].Y)/2-$cy
        $sagitta = $radius-[Math]::Sqrt($x*$x+$y*$y)
        if ($sagitta -gt $tolerance+1e-10) { throw 'Sagitta tolerance exceeded' }
    }
}
if ([DxfArcGeometry]::Tessellate($a,$b,0,$tolerance,1).Count -ne 2) { throw 'Straight segment subdivided' }
foreach ($case in @('budget','coincident','tolerance')) {
    $rejected = $false
    try {
        switch ($case) {
            'budget' { [void][DxfArcGeometry]::Tessellate($a,$b,1,$tolerance,1) }
            'coincident' { [void][DxfArcGeometry]::Tessellate($a,$a,1,$tolerance,100) }
            'tolerance' { [void][DxfArcGeometry]::Tessellate($a,$b,1,0,100) }
        }
    } catch { $rejected = $true }
    if (!$rejected) { throw "Invalid case accepted: $case" }
}
Write-Host 'DXF arc regression passed.'

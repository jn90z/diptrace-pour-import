<#
.SYNOPSIS
Exercises selected-layer extraction, closing bulges and duplicate endpoint cleanup.
#>
$ErrorActionPreference = 'Stop'
$source = @('DxfPolylineReader.cs','DxfArcGeometry.cs','DxfContourBuilder.cs') | ForEach-Object { Join-Path $PSScriptRoot $_ }
Add-Type -Path $source
$path = [IO.Path]::GetTempFileName()
try {
    $pairs = @('0','SECTION','2','ENTITIES',
        '0','LWPOLYLINE','5','A1','8','POURS','90','4','70','1',
        '10','0','20','0','10','2','20','0','10','2','20','2','10','0','20','2','42','1',
        '0','LWPOLYLINE','5','A2','8','POURS','90','5','70','0',
        '10','0','20','0','10','1','20','0','10','1','20','0','10','0','20','1','10','0','20','0',
        '0','LWPOLYLINE','8','OTHER','90','2','70','0','10','0','20','0','10','1','20','1',
        '0','ENDSEC','0','EOF')
    [IO.File]::WriteAllLines($path,[string[]]$pairs)
    $contours = [DxfPolylineReader]::Read($path,'pours')
    if ($contours.Count -ne 2) { throw 'Incorrect selected-layer extraction' }
    $curved = [DxfContourBuilder]::Build($contours[0],0.00005,100000)
    if (!$curved.Closed -or $curved.Points.Count -le 4 -or $curved.Handle -ne 'A1') { throw 'Closing bulge lost' }
    if (!(($curved.Points | Where-Object X -lt 0))) { throw 'Closing arc direction incorrect' }
    $clean = [DxfContourBuilder]::Build($contours[1],0.00005,100000)
    if (!$clean.Closed -or $clean.Points.Count -ne 3 -or $clean.RemovedDuplicates -ne 2) { throw 'Duplicate cleanup failed' }
    Write-Host 'DXF contour builder regression passed.'
} finally {
    Remove-Item -LiteralPath $path -Force
}

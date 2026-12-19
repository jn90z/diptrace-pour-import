<#
.SYNOPSIS
Tests local DXF analysis with synthetic contours and concurrent scheduling.
#>
$ErrorActionPreference = 'Stop'
$names = @('DxfPolylineReader','DxfArcGeometry','DxfContourBuilder','DxfRingValidator','DxfRingRepair','DxfGapRepair','DxfNearVertexRepair','DxfSpikeRepair','DxfContourAnalysis','ConcurrentPourScheduler','DxfBatchAnalysis')
$source = ($names | ForEach-Object { [IO.File]::ReadAllText((Join-Path $PSScriptRoot ($_+'.cs'))) })
# Compile source files together so all interdependent types are available.
$paths = $names | ForEach-Object { Join-Path $PSScriptRoot ($_+'.cs') }
Add-Type -Path $paths
$path = [IO.Path]::GetTempFileName()
try {
    $pairs = @('0','SECTION','2','ENTITIES',
        '0','LWPOLYLINE','5','A1','8','POURS','90','4','70','1','10','0','20','0','10','2','20','0','10','2','20','2','10','0','20','2',
        '0','LWPOLYLINE','5','A2','8','POURS','90','5','70','0','10','0','20','0','10','2','20','0','10','2','20','2','10','0','20','2','10','0','20','0.00001',
        '0','LWPOLYLINE','5','A3','8','POURS','90','4','70','1','10','0','20','0','10','2','20','2','10','0','20','2','10','2','20','0',
        '0','ENDSEC','0','EOF')
    [IO.File]::WriteAllLines($path,[string[]]$pairs)
    $jobs = [DxfPolylineReader]::Read($path,'POURS')
    $expected = @('Accepted','Repaired','Rejected')
    for($i=0;$i -lt $jobs.Length;$i++) {
        $r = [DxfContourAnalysis]::Analyze($jobs[$i],0.00005,0.00005,10000,$true)
        if($r.Disposition -ne $expected[$i]) { throw "Unexpected disposition: $($r.Handle) $($r.Disposition)" }
    }
    if ([DxfContourAnalysis]::Analyze($jobs[1],0.00005,0.00005,10000,$false).Disposition -ne 'Rejected') { throw 'Repair disabled but gap closed' }
    $baseline = [DxfBatchAnalysis]::Run($jobs,0.00005,0.00005,10000,$true,1,[Threading.CancellationToken]::None)
    foreach ($workers in @(2,4,8)) {
        $actual = [DxfBatchAnalysis]::Run($jobs,0.00005,0.00005,10000,$true,$workers,[Threading.CancellationToken]::None)
        if ($actual.Length -ne $baseline.Length) { throw 'Batch count changed' }
        for ($i=0;$i -lt $actual.Length;$i++) {
            if (($actual[$i] | ConvertTo-Json -Depth 8 -Compress) -cne ($baseline[$i] | ConvertTo-Json -Depth 8 -Compress)) { throw 'Concurrent result differs' }
        }
    }
    Write-Host 'DXF contour analysis regression passed.'
} finally { Remove-Item -LiteralPath $path -Force }

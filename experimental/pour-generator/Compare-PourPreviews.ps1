#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$TargetPath,
    [Parameter(Mandatory)][string]$OutputDirectory,
    [double]$GridPitch=0.010,
    [double]$Clearance=0.020,
    [double]$BoardClearance=0.040,
    [double]$ArcTolerance=0.001,
    [double]$MinimumCopperWidth=0.030,
    [double]$PreferredBoundaryStep=0.040,
    [ValidateSet('Top','Bottom')][string]$Side='Top',
    [switch]$RouteKeepoutsAsStrokes,
    [switch]$ConfirmNoUnmodeledCopperOrExclusions
)
$ErrorActionPreference='Stop'
if(-not $ConfirmNoUnmodeledCopperOrExclusions){throw 'Explicit geometry review required for experimental preview'}
$source=(Resolve-Path -LiteralPath $TargetPath).ProviderPath
$hash=(Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash
$dir=[IO.Path]::GetFullPath($OutputDirectory)
if(Test-Path -LiteralPath $dir){throw 'Use a new output directory'}
[void](New-Item -ItemType Directory -Path $dir)
. (Join-Path $PSScriptRoot 'Export-PourComparisonSvg.ps1')
$generator=Join-Path $PSScriptRoot 'Generate-DipTracePours.ps1'
$argsMap=@{TargetPath=$source;GridPitch=$GridPitch;Clearance=$Clearance;BoardClearance=$BoardClearance;ArcTolerance=$ArcTolerance;MinimumCopperWidth=$MinimumCopperWidth;PreferredBoundaryStep=$PreferredBoundaryStep;Side=$Side;RouteKeepoutsAsStrokes=$RouteKeepoutsAsStrokes;ConfirmNoUnmodeledCopperOrExclusions=$true}
Start-Transcript -Path (Join-Path $dir 'generation.log') | Out-Null
try {
    $a=& $generator @argsMap -OutputPath (Join-Path $dir 'orthogonal.dxf')
    $a | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $dir 'orthogonal.json') -Encoding UTF8
    $b=& $generator @argsMap -OutputPath (Join-Path $dir 'vector.dxf') -VectorPreview
    $b | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $dir 'vector.json') -Encoding UTF8
    if($a.NetCount -ne $b.NetCount -or $b.VertexCount -gt $a.VertexCount -or $b.CopperArea -gt $a.CopperArea+1e-8){throw 'Comparison invariant failed'}
    Export-PourComparisonSvg -OrthogonalPath (Join-Path $dir 'orthogonal.dxf') -VectorPath (Join-Path $dir 'vector.dxf') -OutputPath (Join-Path $dir 'comparison.svg')
    @($a,$b) | Export-Csv -LiteralPath (Join-Path $dir 'comparison.csv') -NoTypeInformation
    @($a,$b) | Format-Table VectorPreview,NetCount,Contours,VertexCount,CopperArea,ShortEdges,ConcaveCorners,ElapsedMilliseconds -AutoSize | Out-Host
    Write-Host "Preview only; inspect in DipTrace and run native DRC. Settings use source document units."
} finally {
    Stop-Transcript | Out-Null
    if((Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash -ne $hash){throw 'Source PCB changed during comparison'}
}

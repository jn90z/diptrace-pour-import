#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$TargetPath,
    [Parameter(Mandatory)][string]$OutputDirectory,
    [Parameter(Mandatory)][double]$GridPitch,
    [Parameter(Mandatory)][double]$Clearance,
    [Parameter(Mandatory)][double]$BoardClearance,
    [Parameter(Mandatory)][double]$ArcTolerance,
    [double]$MinimumCopperWidth=0,
    [double]$PreferredBoundaryStep=0,
    [ValidateSet('Top','Bottom')][string]$Side='Top',
    [switch]$RouteKeepoutsAsStrokes,
    [Parameter(Mandatory)][switch]$ConfirmNoUnmodeledCopperOrExclusions
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
if(-not $ConfirmNoUnmodeledCopperOrExclusions){throw 'Explicit geometry verification required'}
$source=[IO.Path]::GetFullPath($TargetPath)
$dir=[IO.Path]::GetFullPath($OutputDirectory)
if(Test-Path -LiteralPath $dir){throw 'Choose a new output directory'}
[void](New-Item -ItemType Directory -Path $dir)
$hash=(Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash
$common=@{TargetPath=$source;GridPitch=$GridPitch;Clearance=$Clearance;BoardClearance=$BoardClearance;ArcTolerance=$ArcTolerance;MinimumCopperWidth=$MinimumCopperWidth;PreferredBoundaryStep=$PreferredBoundaryStep;Side=$Side;RouteKeepoutsAsStrokes=[bool]$RouteKeepoutsAsStrokes;ConfirmNoUnmodeledCopperOrExclusions=$true}
$results=New-Object System.Collections.ArrayList
Start-Transcript -LiteralPath (Join-Path $dir 'benchmark.log') | Out-Null
try{
    foreach($mode in @('PathFirstAuto','Orthogonal','VectorPreview')){
        $output=Join-Path $dir ($mode+'.dxf')
        $options=@{};if($mode -ne 'Orthogonal'){$options[$mode]=$true}
        $timer=[Diagnostics.Stopwatch]::StartNew()
        try{
            $r=& (Join-Path $PSScriptRoot 'Generate-DipTracePours.ps1') @common @options -OutputPath $output
            $r | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $dir ($mode+'.json')) -Encoding UTF8
            [void]$results.Add([pscustomobject]@{Mode=$mode;Success=$true;NetCount=$r.NetCount;Contours=$r.Contours;Vertices=$r.VertexCount;Area=$r.CopperArea;ConcaveCorners=$r.ConcaveCorners;WallMilliseconds=$timer.ElapsedMilliseconds;Reason=$null})
        }catch{
            [void]$results.Add([pscustomobject]@{Mode=$mode;Success=$false;NetCount=$null;Contours=$null;Vertices=$null;Area=$null;ConcaveCorners=$null;WallMilliseconds=$timer.ElapsedMilliseconds;Reason=$_.Exception.Message})
        }
    }
    $results | Export-Csv -LiteralPath (Join-Path $dir 'benchmark.csv') -NoTypeInformation
    . (Join-Path $PSScriptRoot 'Export-PourComparisonSvg.ps1')
    if((Test-Path -LiteralPath (Join-Path $dir 'Orthogonal.dxf')) -and (Test-Path -LiteralPath (Join-Path $dir 'PathFirstAuto.dxf'))){
        Export-PourComparisonSvg -OrthogonalPath (Join-Path $dir 'Orthogonal.dxf') -VectorPath (Join-Path $dir 'PathFirstAuto.dxf') -OutputPath (Join-Path $dir 'path-first-comparison.svg')
    }
    $results
}finally{
    Stop-Transcript | Out-Null
    if((Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash -ne $hash){throw 'Source file changed'}
}

<#
.SYNOPSIS
Compare two importer versions locally using identical inputs and options.
.DESCRIPTION
Creates a unique results directory. Never uploads files. Timing includes process startup.
Review generated boards in DipTrace; timing and matching hashes do not establish electrical correctness.
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory)][string]$StableEngine,
  [Parameter(Mandatory)][string]$DevelopmentEngine,
  [Parameter(Mandatory)][string]$TargetPath,
  [Parameter(Mandatory)][string]$SourcePath,
  [Parameter(Mandatory)][string]$ResultsDirectory,
  [ValidateRange(1,20)][int]$Runs=3,
  [string[]]$MergeOptions=@('-AutoAssignNet','-SequentialPriority')
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
foreach ($option in $MergeOptions) {
  if ($option -match '^(?i)-(TargetPath|SourcePath|OutputPath|AnalyzeOnly)(:|$)') {
    throw "Benchmark controls this option: $option"
  }
}
$target=(Resolve-Path -LiteralPath $TargetPath).ProviderPath
$source=(Resolve-Path -LiteralPath $SourcePath).ProviderPath
$engines=[ordered]@{
  Stable=(Resolve-Path -LiteralPath $StableEngine).ProviderPath
  Development=(Resolve-Path -LiteralPath $DevelopmentEngine).ProviderPath
}
$targetHash=(Get-FileHash -LiteralPath $target).Hash
$sourceHash=(Get-FileHash -LiteralPath $source).Hash
$root=Join-Path $ResultsDirectory ('benchmark-'+[guid]::NewGuid().ToString('N'))
[void](New-Item -ItemType Directory -Path $root)
$records=New-Object 'System.Collections.Generic.List[object]'
foreach ($run in 1..$Runs) {
  # Alternate execution order to reduce systematic warm-cache bias.
  $order=if ($run % 2) {@('Stable','Development')} else {@('Development','Stable')}
  foreach ($version in $order) {
    $output=Join-Path $root "$version-$run.dipxml"
    $console="$output.console.log"
    $timer=[Diagnostics.Stopwatch]::StartNew()
    $previousPreference=$ErrorActionPreference
    try {
      $ErrorActionPreference='Continue'
      & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $engines[$version] -TargetPath $target -SourcePath $source -OutputPath $output @MergeOptions 2>&1 | Out-File -LiteralPath $console -Encoding utf8
      $code=$LASTEXITCODE
    } finally {
      $timer.Stop()
      $ErrorActionPreference=$previousPreference
    }
    if ((Get-FileHash -LiteralPath $target).Hash -ne $targetHash -or (Get-FileHash -LiteralPath $source).Hash -ne $sourceHash) {throw 'Input integrity check failed'}
    $exists=Test-Path -LiteralPath $output -PathType Leaf
    $records.Add([pscustomobject]@{
      Version=$version; Run=$run; Seconds=[Math]::Round($timer.Elapsed.TotalSeconds,3)
      ExitCode=$code; OutputExists=$exists; InputIntegrity='PASS'
      EngineSHA256=(Get-FileHash -LiteralPath $engines[$version]).Hash
      OutputSHA256=if ($exists) {(Get-FileHash -LiteralPath $output).Hash} else {''}
      ConsoleLog=$console
    })
    $records | Export-Csv -LiteralPath (Join-Path $root 'runs.csv') -NoTypeInformation
    if ($code -ne 0 -or -not $exists) {throw "Benchmark failed; inspect $console"}
  }
}
$summary=foreach ($version in $engines.Keys) {
  $times=@($records | Where-Object Version -eq $version | ForEach-Object Seconds | Sort-Object)
  $mid=[int][Math]::Floor($times.Count/2)
  $median=if ($times.Count % 2) {$times[$mid]} else {($times[$mid-1]+$times[$mid])/2}
  [pscustomobject]@{Version=$version; Runs=$times.Count; MedianSeconds=$median; MinSeconds=$times[0]; MaxSeconds=$times[-1]}
}
$summary | Export-Csv -LiteralPath (Join-Path $root 'summary.csv') -NoTypeInformation
$summary | Format-Table -AutoSize
Write-Host "Local results: $root"

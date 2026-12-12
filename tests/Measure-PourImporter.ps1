<#
.SYNOPSIS
Compare two importer versions locally using identical inputs and options.
.DESCRIPTION
Creates a private results directory with per-run performance, initialization,
resource and assignment telemetry. Never uploads board files or logs.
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

function Read-EngineMetric([string]$Content,[string]$Name) {
  $match=[regex]::Match($Content,'(?m)(?:^|[;\s])'+[regex]::Escape($Name)+'=(?<value>-?[0-9]+(?:\.[0-9]+)?)')
  if ($match.Success) {
    return [double]::Parse($match.Groups['value'].Value,[Globalization.CultureInfo]::InvariantCulture)
  }
  return $null
}
function Get-EngineLogText([string]$Output) {
  $logs=@(Get-ChildItem -LiteralPath ([IO.Path]::GetDirectoryName($Output)) -Filter ([IO.Path]::GetFileName($Output)+'.*.log') -File |
    Where-Object { $_.Name -ne ([IO.Path]::GetFileName($Output)+'.console.log') })
  if ($logs.Count -ne 1) {throw "Expected exactly one engine log for $Output; found $($logs.Count)"}
  return [IO.File]::ReadAllText($logs[0].FullName)
}
function Get-Median([object[]]$Values) {
  $numbers=@($Values | Where-Object {$null -ne $_ -and $_ -ne ''} | ForEach-Object {[double]$_} | Sort-Object)
  if (-not $numbers.Count) {return $null}
  $mid=[int][Math]::Floor($numbers.Count/2)
  if ($numbers.Count % 2) {return $numbers[$mid]}
  return ($numbers[$mid-1]+$numbers[$mid])/2
}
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
$numericMetrics=@('initialization','conversion','priority','summary','export and verification','fingerprintCompileMs','targetLoadMs','baselineMs','sourceLoadMs','padBuildMs','routeBuildMs','indexBuildMs','preflightMs','peakWorkingMB','privateMB','assigned','unresolved','plannedPoured','plannedUnpoured','existingPreserved','reportMessages','diskWriteMs','diskFlushMs','hostWriteMs','flushCount','reportTotalMs')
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
    $metrics=[ordered]@{}
    foreach ($metric in $numericMetrics) {$metrics[$metric]=$null}
    if ($exists) {
      $log=Get-EngineLogText $output
      foreach ($metric in $numericMetrics) {
        # PERF phases contain a unit after their names; other fields use key=value.
        if ($metric -in @('initialization','conversion','priority','summary','export and verification')) {
          $match=[regex]::Match($log,'PERF '+$metric+' ms=(?<value>[0-9]+(?:\.[0-9]+)?)')
          if ($match.Success) {$metrics[$metric]=[double]::Parse($match.Groups['value'].Value,[Globalization.CultureInfo]::InvariantCulture)}
        } elseif ($metric -in @('reportMessages','diskWriteMs','diskFlushMs','hostWriteMs','flushCount','reportTotalMs')) {
          $profile=[regex]::Match($log,'(?m)^.*?PERF reporting:[^\r\n]*')
          if ($profile.Success) {
            $key=switch ($metric) {'reportMessages' {'messages'} 'reportTotalMs' {'totalMs'} default {$metric}}
            $metrics[$metric]=Read-EngineMetric $profile.Value $key
          } elseif ($metric -eq 'reportTotalMs') {
            $legacy=[regex]::Matches($log,'reporting cumulative ms=(?<value>[0-9]+(?:\.[0-9]+)?)')
            if ($legacy.Count) {$metrics[$metric]=[double]::Parse($legacy[$legacy.Count-1].Groups['value'].Value,[Globalization.CultureInfo]::InvariantCulture)}
          }
        } else {$metrics[$metric]=Read-EngineMetric $log $metric}
      }
      $preservationPassed=($log -match 'Verification passed: XML readable, existing pours and non-pour XML retained')
      if ($code -eq 0 -and -not $preservationPassed) {throw "Missing PCB preservation verification: $output"}
    } else {$preservationPassed=$false}
    $row=[ordered]@{
      Version=$version; Run=$run; Seconds=[Math]::Round($timer.Elapsed.TotalSeconds,3)
      ExitCode=$code; OutputExists=$exists; InputIntegrity='PASS'
      PreservationVerified=$preservationPassed
      EngineSHA256=(Get-FileHash -LiteralPath $engines[$version]).Hash
      OutputSHA256=if ($exists) {(Get-FileHash -LiteralPath $output).Hash} else {''}
      ConsoleLog=$console
    }
    foreach ($metric in $numericMetrics) {$row[$metric]=$metrics[$metric]}
    $records.Add([pscustomobject]$row)
    $records | Export-Csv -LiteralPath (Join-Path $root 'runs.csv') -NoTypeInformation
    if ($code -ne 0 -or -not $exists) {throw "Benchmark failed; inspect $console"}
  }
}
$summary=foreach ($version in $engines.Keys) {
  $versionRows=@($records | Where-Object Version -eq $version)
  $times=@($versionRows | ForEach-Object Seconds | Sort-Object)
  $result=[ordered]@{
    Version=$version; Runs=$times.Count; MedianSeconds=(Get-Median $times)
    MinSeconds=$times[0]; MaxSeconds=$times[-1]
  }
  foreach ($metric in $numericMetrics) {
    $result['Median_'+$metric]=Get-Median @($versionRows | ForEach-Object {$_.$metric})
  }
  [pscustomobject]$result
}
$summary | Export-Csv -LiteralPath (Join-Path $root 'summary.csv') -NoTypeInformation
$summary | Select-Object Version,Runs,MedianSeconds,Median_initialization,Median_peakWorkingMB,Median_privateMB | Format-Table -AutoSize
Write-Host "Local results: $root"

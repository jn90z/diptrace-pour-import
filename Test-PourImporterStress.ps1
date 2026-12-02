#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)][string]$TargetPath,[Parameter(Mandatory)][string]$SourcePath,[ValidateRange(1,1000)][int]$Iterations=50,[string]$OutputDirectory=(Join-Path $env:TEMP ('PourStress-'+[guid]::NewGuid().ToString('N'))))
$ErrorActionPreference='Stop'
$engine=Join-Path $PSScriptRoot 'Merge-DipTracePours.ps1'
$target=(Resolve-Path -LiteralPath $TargetPath).ProviderPath
$source=(Resolve-Path -LiteralPath $SourcePath).ProviderPath
[void](New-Item -ItemType Directory -Path $OutputDirectory -Force)
$dir=(Resolve-Path -LiteralPath $OutputDirectory).ProviderPath
$modes=@('LeftToRight','RightToLeft','Clockwise','Counterclockwise','OutsideIn','InsideOut')
$csv=Join-Path $dir 'metrics.csv'
for($i=0;$i -lt $Iterations;$i++){
  $mode=$modes[$i%6];$angle=90*([int][Math]::Floor($i/6)%4)
  $rotation=if ([int][Math]::Floor($i/24)%2 -eq 0) {'Clockwise'} else {'Counterclockwise'}
  $output=Join-Path $dir "run-$i.dipxml"
  $stdout=Join-Path $dir "run-$i.stdout.txt";$stderr=Join-Path $dir "run-$i.stderr.txt"
  $argsList=@('-NoProfile','-ExecutionPolicy','Bypass','-File',('"{0}"' -f $engine),'-TargetPath',('"{0}"' -f $target),'-SourcePath',('"{0}"' -f $source),'-OutputPath',('"{0}"' -f $output),'-AutoAssignNet','-SequentialPriority','-PriorityDirection',$mode,'-StartAngle',$angle,'-RadialRotation',$rotation)
  $timer=[Diagnostics.Stopwatch]::StartNew()
  $p=Start-Process powershell.exe -ArgumentList $argsList -PassThru -RedirectStandardOutput $stdout -RedirectStandardError $stderr -WindowStyle Hidden
  $private=0L;$working=0L;$handles=0
  try {
    while (!$p.HasExited) {
      try {$p.Refresh();$private=[Math]::Max($private,$p.PrivateMemorySize64);$working=[Math]::Max($working,$p.WorkingSet64);$handles=[Math]::Max($handles,$p.HandleCount)} catch {}
      Start-Sleep -Milliseconds 100
    }
    $p.WaitForExit()
    $row=[pscustomobject]@{Run=$i;Mode=$mode;Angle=$angle;Rotation=$rotation;ExitCode=$p.ExitCode;OutputExists=(Test-Path -LiteralPath $output);Seconds=$timer.Elapsed.TotalSeconds;SampledPeakPrivateMB=[Math]::Round($private/1MB,2);SampledPeakWorkingMB=[Math]::Round($working/1MB,2);SampledPeakHandles=$handles}
    $row | Export-Csv -LiteralPath $csv -Append -NoTypeInformation
    $row | Out-Host
  } finally {$p.Dispose()}
}
Write-Host "Metrics and logs: $dir"

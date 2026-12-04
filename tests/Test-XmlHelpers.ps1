# Synthetic XML helper regression tests; no production board data.
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$culture=[System.Globalization.CultureInfo]::InvariantCulture
$path=Join-Path (Split-Path $PSScriptRoot -Parent) 'Merge-DipTracePours.ps1'
$tokens=$null; $errors=$null
$ast=[System.Management.Automation.Language.Parser]::ParseFile($path,[ref]$tokens,[ref]$errors)
if ($errors.Count) {throw ($errors | Out-String)}
foreach ($name in @('Get-Units','Get-Factor','Get-RatlineEndpoint')) {
  $nodes=@($ast.FindAll({param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $name},$true))
  if ($nodes.Count -ne 1) {throw "Expected exactly one function: $name"}
  . ([scriptblock]::Create($nodes[0].Extent.Text))
}
function Assert-True($condition,[string]$name) {
  if (-not $condition) {throw "FAIL: $name"}
  Write-Host "PASS: $name"
}
function Assert-Throws([scriptblock]$action,[string]$name) {
  $threw=$false
  try {& $action | Out-Null} catch {$threw=$true}
  Assert-True $threw $name
}
foreach ($unit in @('mm','inch','mil','in','MM')) {
  $doc=[xml]("<Source Units='"+$unit+"'/>")
  $expected=if ($unit -eq 'in') {'inch'} else {$unit.ToLowerInvariant()}
  Assert-True ((Get-Units $doc) -eq $expected) "Units: $unit"
}
Assert-Throws {Get-Units ([xml]'<Source/>')} 'Missing units rejected'
Assert-Throws {Get-Units ([xml]'<Source Units="cm"/>')} 'Unsupported units rejected'
Assert-True ([Math]::Abs((Get-Factor 'inch' 'mm')-25.4) -lt 1e-12) 'Inches to mm'
Assert-True ([Math]::Abs((Get-Factor 'mil' 'inch')-0.001) -lt 1e-12) 'Mils to inches'
Assert-True ([Math]::Abs((Get-Factor 'mm' 'inch')*(Get-Factor 'inch' 'mm')-1) -lt 1e-12) 'Round trip'
$pad=[pscustomobject]@{X=3.0;Y=4.0}
$rl=([xml]'<Ratline X1="1.25" Y1="-2.5" X2="6" Y2="7"/>').DocumentElement
$a=Get-RatlineEndpoint $rl 1 $pad
$b=Get-RatlineEndpoint $rl 2 $pad
Assert-True ($a.X -eq 1.25 -and $a.Y -eq -2.5 -and $b.X -eq 6 -and $b.Y -eq 7) 'Stored endpoint coordinates'
$a=Get-RatlineEndpoint (([xml]'<Ratline/>').DocumentElement) 1 $pad
Assert-True ([object]::ReferenceEquals($a,$pad)) 'Missing coordinates reuse pad reference'
Assert-Throws {Get-RatlineEndpoint (([xml]'<Ratline X1="1"/>').DocumentElement) 1 $pad} 'Incomplete endpoint rejected'
Assert-Throws {Get-RatlineEndpoint (([xml]'<Ratline X1="NaN" Y1="1"/>').DocumentElement) 1 $pad} 'Nonfinite endpoint rejected'
Write-Host 'All XML helper regression checks passed.'

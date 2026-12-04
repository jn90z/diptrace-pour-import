# Synthetic geometry regression tests. Run with Windows PowerShell 5.1.
# Extract the production C# here-string via the PowerShell AST; never execute the merge script.
$ErrorActionPreference='Stop'
$path=Join-Path (Split-Path $PSScriptRoot -Parent) 'Merge-DipTracePours.ps1'
$tokens=$null; $errors=$null
$ast=[System.Management.Automation.Language.Parser]::ParseFile($path,[ref]$tokens,[ref]$errors)
if ($errors.Count) {throw ($errors | Out-String)}
$source=@($ast.FindAll({param($node) $node -is [System.Management.Automation.Language.StringConstantExpressionAst] -and $node.Value -match 'public static class PourGeometryV2'},$true))
if ($source.Count -ne 1) {throw 'Expected exactly one production geometry source block'}
Add-Type -TypeDefinition $source[0].Value -ErrorAction Stop
function Assert-True($condition,[string]$name) {
  if (-not $condition) {throw "FAIL: $name"}
  Write-Host "PASS: $name"
}
Assert-True ($null -eq [PourGeometryV2]::ValidateRing([double[]]@(0,0,2,0,2,2,0,2))) 'Simple square'
Assert-True ($null -eq [PourGeometryV2]::ValidateRing([double[]]@(0,0,2,0,2,2,0,2,0,0))) 'Closed square'
Assert-True ($null -ne [PourGeometryV2]::ValidateRing([double[]]@(0,0,2,0,1,0,2,2,0,2))) 'Adjacent backtracking rejected'
Assert-True ($null -ne [PourGeometryV2]::ValidateRing([double[]]@(0,0,3,3,0,3,2,0))) 'Self intersection rejected'
Assert-True ($null -ne [PourGeometryV2]::ValidateRing([double[]]@(0,0,1,0,1,0,0,1))) 'Duplicate edge rejected'
Assert-True ($null -ne [PourGeometryV2]::ValidateRing([double[]]@(0,0,1,0,2,0))) 'Collinear ring rejected'
foreach ($middle in @(1.0,-1.0)) {
  $arc=[PourGeometryV2]::SubdivideArc(1,0,0,$middle,-1,0,0.001)
  Assert-True ($arc[0] -eq 1 -and $arc[$arc.Length-2] -eq -1) 'Arc endpoints preserved'
  for ($i=2;$i -lt $arc.Length;$i+=2) {
    $x=($arc[$i-2]+$arc[$i])/2
    $y=($arc[$i-1]+$arc[$i+1])/2
    if (1-[Math]::Sqrt($x*$x+$y*$y) -gt 0.001000001) {throw 'Arc sagitta exceeded tolerance'}
    if ($y*$middle -lt 0) {throw 'Arc direction incorrect'}
  }
  Write-Host 'PASS: Arc direction and sagitta'
}
Write-Host 'All geometry regression checks passed.'

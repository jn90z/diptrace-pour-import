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
# Independent expected sample counts and coordinate checks.
foreach ($shape in @('Rectangle','Ellipse','Obround')) {
  $local=[PourGeometryV2]::LocalSamples(2,1,$shape,0)
  $snapshot=[double[]]$local.Clone()
  Assert-True ($local.Length -gt 0 -and $local.Length -le 512 -and $local.Length%2 -eq 0) "Valid sample count: $shape"
  if ($shape -eq 'Rectangle') {Assert-True ($local.Length -eq 512) 'Rectangle has 256 samples'}
  foreach ($angle in @(0.0,([Math]::PI/2),(-[Math]::PI/4))) {
    $world=[PourGeometryV2]::TransformSamples($local,3,4,$angle)
    Assert-True ($world.Length -eq $local.Length) "Transform preserves sample count: $shape"
    for ($i=0;$i -lt $local.Length;$i+=2) {
      $ex=3+$snapshot[$i]*[Math]::Cos($angle)-$snapshot[$i+1]*[Math]::Sin($angle)
      $ey=4+$snapshot[$i]*[Math]::Sin($angle)+$snapshot[$i+1]*[Math]::Cos($angle)
      if ([Math]::Abs($world[$i]-$ex) -gt 1e-12 -or [Math]::Abs($world[$i+1]-$ey) -gt 1e-12) {throw 'Incorrect sample transformation'}
      if ($local[$i] -ne $snapshot[$i] -or $local[$i+1] -ne $snapshot[$i+1]) {throw 'Shared sample template mutated'}
    }
    $full=[double[]]@(0,0,8,0,8,8,0,8)
    $empty=[double[]]@(10,10,12,10,12,12,10,12)
    Assert-True ([PourGeometryV2]::Coverage($full,$world) -eq 1) 'Full coverage'
    Assert-True ([PourGeometryV2]::Coverage($empty,$world) -eq 0) 'Zero coverage'
  }
}
$rect=[PourGeometryV2]::LocalSamples(2,2,'Rectangle',0)
$half=[double[]]@(-2,-2,0,-2,0,2,-2,2)
Assert-True ([PourGeometryV2]::Coverage($half,$rect) -eq 0.5) 'Half coverage'
# Exact cell counts on aligned grids independently verify union area.
$a=[double[]]@(0,0,2,0,2,2,0,2)
$b=[double[]]@(1,0,3,0,3,2,1,2)
$c=[double[]]@(4,0,6,0,6,2,4,2)
$rings=[double[][]]@($a,$b)
$union=[PourGeometryV2]::UnionSamples($rings,12)
Assert-True ($union.Length -eq 288) 'Overlapping rectangles fill union bounds once'
$left=[double[]]@(0,0,1,0,1,2,0,2)
Assert-True ([Math]::Abs([PourGeometryV2]::Coverage($left,$union)-1.0/3) -lt 1e-12) 'Overlap union coverage fraction'
$duplicate=[PourGeometryV2]::UnionSamples([double[][]]@($a,$a),12)
Assert-True ($duplicate.Length -eq 288) 'Duplicate ring does not duplicate samples'
$disjoint=[PourGeometryV2]::UnionSamples([double[][]]@($a,$c),12)
Assert-True ($disjoint.Length -eq 192) 'Disjoint terminals exclude gap'
$concave=[double[]]@(0,0,2,0,2,1,1,1,1,2,0,2)
$l=[PourGeometryV2]::UnionSamples([double[][]]@(,$concave),12)
Assert-True ($l.Length -eq 216) 'Concave polygon excludes missing quadrant'
Write-Host 'All geometry regression checks passed.'

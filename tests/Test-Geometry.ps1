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
# Compare primitive outlines with independently calculated analytic areas.
function Get-RingArea([double[]]$ring) {
  $area=0.0
  for ($i=0;$i -lt $ring.Length;$i+=2) {
    $j=($i+2)%$ring.Length
    $area+=$ring[$i]*$ring[$j+1]-$ring[$j]*$ring[$i+1]
  }
  return [Math]::Abs($area)/2
}
$cases=@(
  @{W=4.0;H=2.0;Shape='Rectangle';Corner=0.0;Area=8.0},
  @{W=4.0;H=2.0;Shape='Ellipse';Corner=0.0;Area=2*[Math]::PI},
  @{W=2.0;H=2.0;Shape='Ellipse';Corner=0.0;Area=[Math]::PI},
  @{W=4.0;H=2.0;Shape='Obround';Corner=0.0;Area=4+[Math]::PI},
  @{W=2.0;H=4.0;Shape='Obround';Corner=0.0;Area=4+[Math]::PI},
  @{W=2.0;H=2.0;Shape='Obround';Corner=0.0;Area=[Math]::PI},
  @{W=4.0;H=2.0;Shape='Rectangle';Corner=0.5;Area=7+[Math]::PI/4}
)
foreach ($case in $cases) {
  $ring=[PourGeometryV2]::PrimitiveRing($case.W,$case.H,$case.Shape,$case.Corner)
  $name="$($case.Shape) $($case.W)x$($case.H) corner=$($case.Corner)"
  Assert-True ($null -eq [PourGeometryV2]::ValidateRing($ring)) "Valid primitive: $name"
  $area=Get-RingArea $ring
  Assert-True ([Math]::Abs($area-$case.Area)/$case.Area -lt 0.002) "Primitive area within 0.2 percent: $name"
  $xx=@(for ($i=0;$i -lt $ring.Length;$i+=2) {$ring[$i]})
  $yy=@(for ($i=1;$i -lt $ring.Length;$i+=2) {$ring[$i]})
  $xb=$xx | Measure-Object -Minimum -Maximum
  $yb=$yy | Measure-Object -Minimum -Maximum
  Assert-True ([Math]::Abs($xb.Maximum-$case.W/2) -lt 1e-10 -and [Math]::Abs($xb.Minimum+$case.W/2) -lt 1e-10 -and [Math]::Abs($yb.Maximum-$case.H/2) -lt 1e-10 -and [Math]::Abs($yb.Minimum+$case.H/2) -lt 1e-10) "Primitive bounds: $name"
}
# Allocation-free coverage must exactly match the materialized transform.
$clip=[double[]]@(0,0,2,0,2,2,0,2)
foreach ($shape in @('Rectangle','Ellipse','Obround')) {
  $local=[PourGeometryV2]::LocalSamples(2.0,1.0,$shape,0.0)
  foreach ($angle in @(0.0,0.7853981633974483,-1.5707963267948966)) {
    foreach ($x in @(-3.0,0.0,1.0,2.0,5.0)) {
      $materialized=[PourGeometryV2]::TransformSamples($local,$x,1.0,$angle)
      $expected=[PourGeometryV2]::Coverage($clip,$materialized)
      $actual=[PourGeometryV2]::CoverageTransformed($clip,$local,$x,1.0,$angle)
      Assert-True ($expected -eq $actual) "Transformed coverage parity: $shape angle=$angle x=$x"
    }
  }
}
$empty=[double[]]@()
Assert-True ([PourGeometryV2]::CoverageTransformed($clip,$empty,0,0,0) -eq -1) 'Empty transformed coverage'
# Independent analytic clipping cases, including the allocation-free path.
$uRing=[double[]]@(0,0,4,0,4,4,3,4,3,1,1,1,1,4,0,4)
$lengthCases=@(
  @{Name='Fully inside';Ring=$clip;A=@(0.5,1);B=@(1.5,1);Length=1.0},
  @{Name='Fully outside';Ring=$clip;A=@(-2,1);B=@(-1,1);Length=0.0},
  @{Name='Crossing both edges';Ring=$clip;A=@(-1,1);B=@(3,1);Length=2.0},
  @{Name='One crossing';Ring=$clip;A=@(1,1);B=@(3,1);Length=1.0},
  @{Name='Boundary aligned';Ring=$clip;A=@(0,0);B=@(2,0);Length=0.0},
  @{Name='Vertex tangent';Ring=$clip;A=@(-1,1);B=@(1,-1);Length=0.0},
  @{Name='Diagonal through vertices';Ring=$clip;A=@(-1,-1);B=@(3,3);Length=[Math]::Sqrt(8)},
  @{Name='Zero length';Ring=$clip;A=@(1,1);B=@(1,1);Length=0.0},
  @{Name='Concave multiple crossings';Ring=$uRing;A=@(-1,2);B=@(5,2);Length=2.0}
)
foreach ($case in $lengthCases) {
  $actual=[PourGeometryV2]::Length($case.Ring,$case.A[0],$case.A[1],$case.B[0],$case.B[1])
  $reverse=[PourGeometryV2]::Length($case.Ring,$case.B[0],$case.B[1],$case.A[0],$case.A[1])
  Assert-True ([Math]::Abs($actual-$case.Length) -lt 1e-12 -and [Math]::Abs($reverse-$case.Length) -lt 1e-12) "Clipping: $($case.Name) both directions"
}
# A semicircle clipped at x=0 has exactly half its chord-chain length inside.
$arc=[PourGeometryV2]::SubdivideArc(1,0,0,1,-1,0,0.001)
$right=[double[]]@(0,-2,2,-2,2,2,0,2)
$total=0.0; $contained=0.0
for ($i=2;$i -lt $arc.Length;$i+=2) {
  $dx=$arc[$i]-$arc[$i-2]; $dy=$arc[$i+1]-$arc[$i-1]
  $total+=[Math]::Sqrt($dx*$dx+$dy*$dy)
  $contained+=[PourGeometryV2]::Length($right,$arc[$i-2],$arc[$i-1],$arc[$i],$arc[$i+1])
}
Assert-True ([Math]::Abs($contained-$total/2) -lt 1e-12) 'Semicircle half-chain clipping'
Write-Host 'All geometry regression checks passed.'

# Route batch results must match individual production calls exactly, including
# artificial arc endpoints, outside segments and zero-length segments.
$polygon=[double[]]@(0,0,4,0,4,4,0,4)
$cases=@(
  @(1,1,3,3), @(-1,2,5,2), @(5,5,6,6), @(0,0,4,0),
  @(2,2,2,2), @(1,1,2,2), @(-1,-1,0,0)
)
foreach($count in @(0,1,63,64,65,257)) {
  $segments=New-Object 'System.Collections.Generic.List[double]'
  $eligible=New-Object 'System.Collections.Generic.List[bool]'
  for($i=0;$i -lt $count;$i++){
    foreach($v in $cases[$i%$cases.Count]) {$segments.Add([double]$v)}
    $eligible.Add(($i%3 -ne 0))
  }
  $coords=$segments.ToArray()
  $flags=$eligible.ToArray()
  foreach($workers in @(1,2,4,16)){
    $actual=[PourGeometryV2]::RouteBatch($polygon,$coords,$flags,$workers)
    Assert-True ($actual.Length -eq 2*$count) "Route batch size $count workers $workers"
    for($i=0;$i -lt $count;$i++){
      $k=4*$i
      $length=[PourGeometryV2]::Length($polygon,$coords[$k],$coords[$k+1],$coords[$k+2],$coords[$k+3])
      $both=$length -gt 0 -and $flags[$i] -and [PourGeometryV2]::Inside($polygon,$coords[$k],$coords[$k+1]) -and [PourGeometryV2]::Inside($polygon,$coords[$k+2],$coords[$k+3])
      if($actual[2*$i] -ne $length -or $actual[2*$i+1] -ne [int]$both){throw "Route batch mismatch at $i workers $workers"}
    }
  }
}
Write-Host 'PASS: Route batch exact scalar equivalence'

# Compare pad kernels with the original scalar functions, including unsupported
# and disjoint sentinel results and mirrored/rotated local samples.
$poly=[double[]]@(0,0,4,0,4,4,0,4)
$local=[PourGeometryV2]::LocalSamples(2,1,'Rectangle',0.1)
$world=[PourGeometryV2]::TransformSamples($local,1,2,0.3)
foreach($count in @(0,1,63,64,65,257)){
  $centers=New-Object 'double[]' (2*$count)
  $jobs=New-Object 'PourGeometryV2+CoverageJob[]' $count
  $expected=New-Object 'double[]' $count
  for($i=0;$i -lt $count;$i++){
    $centers[2*$i]=($i%11)-3
    $centers[2*$i+1]=($i%7)-1
    switch($i%4){
      0 {$jobs[$i]=[PourGeometryV2+CoverageJob]::new([double]-1);$expected[$i]=-1}
      1 {$jobs[$i]=[PourGeometryV2+CoverageJob]::new([double]0);$expected[$i]=0}
      2 {$jobs[$i]=[PourGeometryV2+CoverageJob]::new($world);$expected[$i]=[PourGeometryV2]::Coverage($poly,$world)}
      3 {$jobs[$i]=[PourGeometryV2+CoverageJob]::new($local,$centers[2*$i],$centers[2*$i+1],0.7,$true);$expected[$i]=[PourGeometryV2]::CoverageTransformed($poly,$local,$centers[2*$i],$centers[2*$i+1],0.7,$true)}
    }
  }
  foreach($workers in @(1,2,4,16)){
    $depth=[PourGeometryV2]::DepthBatch($poly,$centers,$workers)
    $coverage=[PourGeometryV2]::CoverageBatch($poly,$jobs,$workers)
    if($depth.Length -ne $count -or $coverage.Length -ne $count){throw 'Pad batch size mismatch'}
    for($i=0;$i -lt $count;$i++){
      if($depth[$i] -ne [PourGeometryV2]::Depth($poly,$centers[2*$i],$centers[2*$i+1]) -or $coverage[$i] -ne $expected[$i]){throw "Pad batch mismatch at $i workers $workers"}
    }
  }
}
Write-Host 'PASS: Pad depth and coverage batch exact scalar equivalence'

# Multiple independent pours share read-only sample arrays but have distinct
# polygon coordinates. Compare every indexed result to scalar evaluation.
$sample=[PourGeometryV2]::LocalSamples(2,1,'Ellipse',0)
foreach($count in @(0,1,17,128)){
  $jobs=New-Object 'PourGeometryV2+PourEvidenceJob[]' $count
  for($i=0;$i -lt $count;$i++){
    $x=[double]($i%13)
    $polygon=[double[]]@($x,0,($x+4),0,($x+4),4,$x,4)
    $segments=[double[]]@(0,1,20,1,1,1,2,2)
    $flags=[bool[]]@($true,$false)
    $centers=[double[]]@(1,1,2,2)
    $pads=[PourGeometryV2+CoverageJob[]]@([PourGeometryV2+CoverageJob]::new($sample,1,1,0.3,$false))
    $jobs[$i]=[PourGeometryV2+PourEvidenceJob]::new($polygon,$segments,$flags,$centers,$pads)
  }
  $reference=[PourGeometryV2]::EvaluatePours($jobs,1)
  foreach($workers in @(2,4,16)){
    $actual=[PourGeometryV2]::EvaluatePours($jobs,$workers)
    if($actual.Length -ne $count){throw 'Pour scheduler count mismatch'}
    for($i=0;$i -lt $count;$i++){
      foreach($field in @('Routes','Depths','Coverages')){
        $a=$actual[$i].$field; $b=$reference[$i].$field
        if($a.Length -ne $b.Length){throw 'Pour evidence length mismatch'}
        for($j=0;$j -lt $a.Length;$j++){
          if($a[$j] -ne $b[$j]){throw "Pour scheduler mismatch: $i $field $j workers $workers"}
        }
      }
    }
  }
}
Write-Host 'PASS: Concurrent pour scheduler preserves indexed evidence'

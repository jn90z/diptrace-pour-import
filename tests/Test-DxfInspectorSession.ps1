<#
.SYNOPSIS
Exercise inspector transactions using synthetic, separated contours.
#>
$ErrorActionPreference='Stop'
# Compile the real embedded inspector and geometry helpers.
$guiPath=Join-Path (Split-Path $PSScriptRoot -Parent) 'Start-PourImporter.ps1'
$tokens=$null; $errors=$null
$ast=[System.Management.Automation.Language.Parser]::ParseFile($guiPath,[ref]$tokens,[ref]$errors)
if ($errors.Count) {throw ($errors | Out-String)}
$source=@($ast.FindAll({param($n) $n -is [System.Management.Automation.Language.StringConstantExpressionAst] -and $n.Value -match 'public sealed class DxfInspectorSession\s*\{'},$true))
if ($source.Count -ne 1) {throw 'Expected exactly one production DXF inspector source'}
Add-Type -ReferencedAssemblies @('System.dll','System.Core.dll','System.Drawing.dll','System.Windows.Forms.dll') -TypeDefinition $source[0].Value
$p=[IO.Path]::GetTempFileName()
$t=[Threading.CancellationToken]::None
$out=$p+'.dxf'
try {
  [IO.File]::WriteAllLines($p,[string[]]@('0','SECTION','2','ENTITIES',
    '0','LWPOLYLINE','5','A1','8','POURS','90','4','70','1','10','0','20','0','10','1','20','0','10','1','20','1','10','0','20','1',
    '0','LWPOLYLINE','5','A2','8','POURS','90','5','70','0','10','3','20','0','10','4','20','0','10','4','20','1','10','3','20','1','10','3','20','0.00001',
    '0','ENDSEC','0','EOF'))
  $hash=(Get-FileHash $p).Hash
  $s=New-Object DxfInspectorSession -ArgumentList $p,'POURS',1,0.00005,0.00005,0.02,10000,2,$t
  if($s.Count -ne 2 -or $s.CanExport -or $s.GetContour(1).Disposition -ne 'Rejected'){throw 'Unexpected original state'}
  $s.FixSelected(1,$t)
  if(!$s.CanExport -or $s.GetContour(1).Disposition -ne 'Repaired'){throw 'Selected repair failed'}
  $expected=$s.GetContour(1)|ConvertTo-Json -Depth 8 -Compress
  $s.Reset($t)
  if($s.CanExport){throw 'Reset failed'}
  $s.FixAll($t)
  if(!$s.CanExport){throw 'Bulk repair failed'}
  if(($s.GetContour(1)|ConvertTo-Json -Depth 8 -Compress) -cne $expected){throw 'Bulk and selected repair differ'}
  $s.FixAll($t)
  if(($s.GetContour(1)|ConvertTo-Json -Depth 8 -Compress) -cne $expected){throw 'Bulk repair is not idempotent'}
  $cancel=New-Object Threading.CancellationTokenSource
  try {
    $cancel.Cancel()
    $caught=$false
    try {$s.Reset($cancel.Token)} catch {$caught=$true}
    if(!$caught -or !$s.CanExport){throw 'Cancellation changed session'}
  } finally {$cancel.Dispose()}
  if((Get-FileHash $p).Hash -ne $hash){throw 'Source changed'}
  $s.Export($out)
  $round=New-Object DxfInspectorSession -ArgumentList $out,'POURS',0,0.00005,0.00005,0.02,10000,1,$t
  if(!$round.CanExport -or $round.Count -ne $s.Count -or $round.InchesPerUnit -ne $s.InchesPerUnit){throw 'Export round trip failed'}
  for($i=0;$i -lt $s.Count;$i++){
    if(($round.GetContour($i).Points|ConvertTo-Json -Depth 5 -Compress) -cne ($s.GetContour($i).Points|ConvertTo-Json -Depth 5 -Compress)){throw 'Export geometry changed'}
  }
  $exportHash=(Get-FileHash $out).Hash
  $caught=$false
  try {$s.Export($out)} catch {$caught=$true}
  if(!$caught -or (Get-FileHash $out).Hash -ne $exportHash){throw 'Existing export overwritten'}
  # Independent synthetic overlapping squares and a completed ring with a redundant tail.
  [IO.File]::WriteAllLines($p,[string[]]@('0','SECTION','2','ENTITIES',
    '0','LWPOLYLINE','5','B1','8','POURS','90','6','70','0','10','0','20','0','10','2','20','0','10','2','20','2','10','0','20','2','10','0','20','0','10','0','20','0.1',
    '0','LWPOLYLINE','5','B2','8','POURS','90','4','70','1','10','1','20','1','10','3','20','1','10','3','20','3','10','1','20','3',
    '0','ENDSEC','0','EOF'))
  $baseline=$null
  foreach($workers in @(1,2,8)){
    $q=New-Object DxfInspectorSession -ArgumentList $p,'POURS',1,0.00005,0.00005,0.02,10000,$workers,$t
    $q.FixAll($t)
    if($q.GetContour(0).Disposition -ne 'Repaired'){throw 'Redundant incoming tail not repaired'}
    if($q.CanExport){throw 'Intersection must block by default'}
    $q.AllowBoundaryIntersections=$true
    if(!$q.CanExport){throw 'Explicit intersection override failed'}
    $snapshot=@($q.GetContour(0),$q.GetContour(1))|ConvertTo-Json -Depth 8 -Compress
    if($null -eq $baseline){$baseline=$snapshot} elseif($snapshot -cne $baseline){throw 'Worker results differ'}
  }
  Remove-Item -LiteralPath $out -Force
  $q.Export($out)
  Write-Host 'Inspector session regression passed.'
} finally {Remove-Item -LiteralPath $p,$out -Force -ErrorAction SilentlyContinue}

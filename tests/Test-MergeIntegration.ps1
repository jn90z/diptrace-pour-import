# Synthetic integration fixture; no production data.
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$engine=Join-Path (Split-Path $PSScriptRoot -Parent) 'Merge-DipTracePours.ps1'
$dir=Join-Path ([IO.Path]::GetTempPath()) ('pour-test-'+[guid]::NewGuid())
[void](New-Item -ItemType Directory -Path $dir)
try {
  $target=Join-Path $dir 'target.dipxml'
  $source=Join-Path $dir 'source.dipxml'
  $output=Join-Path $dir 'merged.dipxml'
  $targetXml='<Source Type="DipTrace-PCB" Units="inch"><Library/><Board><CopperLayers><Lay Id="0"/><Lay Id="1"/></CopperLayers><Components/><Nets/><Ratlines/><BoardOutline><Points><Point X="0" Y="0"/><Point X="10" Y="0"/><Point X="10" Y="10"/><Point X="0" Y="10"/></Points></BoardOutline><CopperPours><CopperPour Id="0" Lay="1" NetId="-1" Priority="7" Poured="N" RegionsDone="N"><Points><Point X="5" Y="5"/><Point X="6" Y="5"/><Point X="6" Y="6"/><Point X="5" Y="6"/></Points></CopperPour></CopperPours></Board></Source>'
  $sourceXml='<Source Type="DipTrace-PCB" Units="inch"><Board><Shapes><Shape Type="Polygon" Layer="Signal/Plane"><Points><Point X="1" Y="1"/><Point X="2" Y="1"/><Point X="2" Y="2"/><Point X="1" Y="2"/></Points></Shape></Shapes></Board></Source>'
  [IO.File]::WriteAllText($target,$targetXml)
  [IO.File]::WriteAllText($source,$sourceXml)
  $targetHash=(Get-FileHash $target).Hash
  $sourceHash=(Get-FileHash $source).Hash
  & $engine -TargetPath $target -SourcePath $source -OutputPath $output -SourceMode Shapes -SequentialPriority -PriorityStart 100
  if (!(Test-Path $output)) {throw 'Missing merged output'}
  if ((Get-FileHash $target).Hash -ne $targetHash -or (Get-FileHash $source).Hash -ne $sourceHash) {throw 'Input file changed'}
  [xml]$before=$targetXml
  [xml]$after=Get-Content -LiteralPath $output -Raw
  $old=$before.SelectSingleNode('/Source/Board/CopperPours')
  $new=$after.SelectSingleNode('/Source/Board/CopperPours')
  $pours=@($new.SelectNodes('CopperPour'))
  if ($pours.Count -ne 2) {throw 'Unexpected pour count'}
  if ($old.SelectSingleNode('CopperPour').OuterXml -cne $pours[0].OuterXml) {throw 'Existing pour changed'}
  if ($pours[1].GetAttribute('NetId') -ne '-1' -or $pours[1].GetAttribute('Poured') -ne 'N' -or $pours[1].GetAttribute('Priority') -ne '100') {throw 'Unexpected new pour settings'}
  [void]$old.ParentNode.RemoveChild($old)
  [void]$new.ParentNode.RemoveChild($new)
  if ($before.DocumentElement.OuterXml -cne $after.DocumentElement.OuterXml) {throw 'Non-pour XML changed'}
  Write-Host 'PASS: full synthetic merge and input immutability'
  # Native DXF: physically identical inch and millimeter fixtures, both faces.
  foreach ($case in @(@{Unit=1;Lo='1';Hi='2';Side='Top';Lay='0'},@{Unit=4;Lo='25.4';Hi='50.8';Side='Bottom';Lay='1'})) {
    $dxf=Join-Path $dir ('native-'+$case.Unit+'.dxf')
    $dest=Join-Path $dir ('native-'+$case.Unit+'.dipxml')
    $lo=$case.Lo; $hi=$case.Hi
    [IO.File]::WriteAllLines($dxf,[string[]]@('0','SECTION','2','HEADER','9','$INSUNITS','70',[string]$case.Unit,'0','ENDSEC','0','SECTION','2','ENTITIES','0','LWPOLYLINE','5','A1','8','POURS','90','4','70','1','10',$lo,'20',$lo,'10',$hi,'20',$lo,'10',$hi,'20',$hi,'10',$lo,'20',$hi,'0','ENDSEC','0','EOF'))
    $hash=(Get-FileHash $dxf).Hash
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $engine -TargetPath $target -SourcePath $dxf -OutputPath $dest -DxfLayer POURS -DxfSide $case.Side -DxfWorkers 2
    if ($LASTEXITCODE -ne 0) {throw 'Native DXF import failed'}
    [xml]$result=Get-Content -LiteralPath $dest -Raw
    $p=$result.SelectSingleNode('/Source/Board/CopperPours/CopperPour[@Id="1"]')
    if (!$p -or $p.GetAttribute('Lay') -ne $case.Lay) {throw 'Incorrect DXF destination side'}
    $pts=@($p.SelectNodes('Points/Point'))
    if ($pts.Count -ne 4 -or [Math]::Abs([double]$pts[0].GetAttribute('X')-1) -gt 1e-8 -or [Math]::Abs([double]$pts[2].GetAttribute('X')-2) -gt 1e-8) {throw 'Incorrect DXF coordinates'}
    if ((Get-FileHash $dxf).Hash -ne $hash -or (Get-FileHash $target).Hash -ne $targetHash) {throw 'DXF import changed input'}
  }
  # Compare the automatic policy with the sequential reference on identical input.
  $dxf=Join-Path $dir 'native-1.dxf'
  $reference=Join-Path $dir 'native-1.dipxml'
  foreach ($limit in @(0,1,16)) {
    $dest=Join-Path $dir ('native-workers-'+$limit+'.dipxml')
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $engine -TargetPath $target -SourcePath $dxf -OutputPath $dest -DxfLayer POURS -DxfSide Top -MaxThreads $limit
    if ($LASTEXITCODE -ne 0) {throw "DXF worker policy failed: $limit"}
    if ((Get-FileHash $dest).Hash -ne (Get-FileHash $reference).Hash) {throw "DXF worker policy changed exported XML: $limit"}
  }
  Write-Host 'PASS: native DXF worker limits preserve identical exported XML'
  Write-Host 'PASS: native DXF units, destination sides and input immutability'
  # A second export must never overwrite an existing verified PCB.
  $outputHash=(Get-FileHash $output).Hash
  $savedPreference=$ErrorActionPreference
  try {
    $ErrorActionPreference='Continue'
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $engine -TargetPath $target -SourcePath $source -OutputPath $output -SourceMode Shapes 2>&1 | Out-Null
    $overwriteExit=$LASTEXITCODE
  } finally {$ErrorActionPreference=$savedPreference}
  if ($overwriteExit -eq 0 -or (Get-FileHash $output).Hash -ne $outputHash) {throw 'Existing export was not protected'}
  if (@(Get-ChildItem -LiteralPath $dir -Filter '.pour-export-*.tmp' -Force).Count -ne 0) {throw 'Staged export was not cleaned up'}
  Write-Host 'PASS: existing export protected and staging files cleaned'
  # Multiple asymmetric polygons exercise every priority direction.
  $prioritySource=Join-Path $dir 'priority-source.dipxml'
  $shapes=@(foreach ($xy in @(@(4,8),@(8,5),@(5,2),@(2,5),@(5,6),@(6,5))) {
    $x=$xy[0]; $y=$xy[1]; $x2=$x+0.25; $y2=$y+0.25
    '<Shape Type="Polygon" Layer="Signal/Plane"><Points><Point X="{0}" Y="{1}"/><Point X="{2}" Y="{1}"/><Point X="{2}" Y="{3}"/><Point X="{0}" Y="{3}"/></Points></Shape>' -f $x,$y,$x2,$y2
  })
  [IO.File]::WriteAllText($prioritySource,('<Source Type="DipTrace-PCB" Units="inch"><Board><Shapes>'+($shapes -join '')+'</Shapes></Board></Source>'))
  $priorityHash=(Get-FileHash $prioritySource).Hash
  $verifier=Join-Path $PSScriptRoot 'Test-PriorityExport.ps1'
  foreach ($direction in @('LeftToRight','RightToLeft','Clockwise','Counterclockwise','OutsideIn','InsideOut')) {
    $priorityOutput=Join-Path $dir ('priority-'+$direction+'.dipxml')
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $engine -TargetPath $target -SourcePath $prioritySource -OutputPath $priorityOutput -SourceMode Shapes -SequentialPriority -PriorityStart 100 -PriorityDirection $direction -StartAngle 90 -RadialBands 3 -RadialRotation Counterclockwise
    if ($LASTEXITCODE -ne 0) {throw "Priority fixture failed: $direction"}
    & $verifier -OriginalPath $target -MergedPath $priorityOutput -PriorityStart 100 -PriorityDirection $direction -StartAngle 90 -RadialBands 3 -RadialRotation Counterclockwise
    if ((Get-FileHash $target).Hash -ne $targetHash -or (Get-FileHash $prioritySource).Hash -ne $priorityHash) {throw 'Priority fixture changed input'}
    Write-Host "PASS: priority regression $direction"
  }
  # Unevenly spaced observed rings; 45-degree start and clockwise ordering.
  # Centers: outer N,E,S,W and inner N,E,S,W; source order is deliberately mixed.
  $ringSource=Join-Path $dir 'ring-source.dipxml'
  $ringCenters=@(@(5,6),@(8,5),@(5,2),@(4,5),@(5,8),@(6,5),@(2,5),@(5,4))
  $ringShapes=@(foreach($xy in $ringCenters){
    '<Shape Type="Polygon" Layer="Signal/Plane"><Points><Point X="{0}" Y="{1}"/><Point X="{2}" Y="{1}"/><Point X="{2}" Y="{3}"/><Point X="{0}" Y="{3}"/></Points></Shape>' -f ($xy[0]-0.125),($xy[1]-0.125),($xy[0]+0.125),($xy[1]+0.125)
  })
  [IO.File]::WriteAllText($ringSource,('<Source Type="DipTrace-PCB" Units="inch"><Board><Shapes>'+($ringShapes -join '')+'</Shapes></Board></Source>'))
  $ringHash=(Get-FileHash $ringSource).Hash
  foreach($case in @(
    @{Mode='OutsideIn';Rotation='Clockwise';Expected=@(2,3,7,5,6,8,4,1)},
    @{Mode='InsideOut';Rotation='Counterclockwise';Expected=@(1,4,8,6,5,7,3,2)}
  )){
    $ringOutput=Join-Path $dir ('observed-'+$case.Mode+'.dipxml')
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $engine -TargetPath $target -SourcePath $ringSource -OutputPath $ringOutput -SourceMode Shapes -PriorityDirection $case.Mode -RadialRotation $case.Rotation -StartAngle 45 -RadialRingTolerance 0.05 -DisableAutoAssignNet
    if($LASTEXITCODE -ne 0){throw "Observed ring import failed: $($case.Mode)"}
    [xml]$ringResult=Get-Content -LiteralPath $ringOutput -Raw
    $newRings=@($ringResult.SelectNodes('/Source/Board/CopperPours/CopperPour') | Where-Object {$_.GetAttribute('Id') -ne '0'})
    $actual=@($newRings | Sort-Object {[int]$_.GetAttribute('Priority')} | ForEach-Object {[int]$_.GetAttribute('Id')})
    if(($actual -join ',') -cne ($case.Expected -join ',')){throw "Observed ring order incorrect: $($actual -join ',')"}
    foreach($node in $newRings){
      $xy=$ringCenters[[int]$node.GetAttribute('Id')-1]
      $points=$node.SelectNodes('Points/Point')
      if($points.Count -ne 4){throw 'Ring ordering changed point count'}
      for($v=0;$v -lt 4;$v++){
        $ex=$xy[0]+@(-0.125,0.125,0.125,-0.125)[$v]
        $ey=$xy[1]+@(-0.125,-0.125,0.125,0.125)[$v]
        if([Math]::Abs([double]$points[$v].GetAttribute('X')-$ex) -gt 1e-8 -or [Math]::Abs([double]$points[$v].GetAttribute('Y')-$ey) -gt 1e-8){throw 'Ring ordering changed geometry'}
      }
    }
    if((Get-FileHash $ringSource).Hash -ne $ringHash -or (Get-FileHash $target).Hash -ne $targetHash){throw 'Ring ordering modified input'}
  }
  Write-Host 'PASS: observed ring ordering, arbitrary start and geometry preservation'

  # Explicit expected ID sequences for cardinal axes, quadrants, wrapping and center.
  # Source IDs: E, NE, N, NW, W, SW, S, SE, center.
  $angleCenters=@(@(7,5),@(7,7),@(5,7),@(3,7),@(3,5),@(3,3),@(5,3),@(7,3),@(5,5))
  $angleSource=Join-Path $dir 'angle-source.dipxml'
  $angleShapes=@(foreach($xy in $angleCenters){
    '<Shape Type="Polygon" Layer="Signal/Plane"><Points><Point X="{0}" Y="{1}"/><Point X="{2}" Y="{1}"/><Point X="{2}" Y="{3}"/><Point X="{0}" Y="{3}"/></Points></Shape>' -f ($xy[0]-0.125),($xy[1]-0.125),($xy[0]+0.125),($xy[1]+0.125)
  })
  [IO.File]::WriteAllText($angleSource,('<Source Type="DipTrace-PCB" Units="inch"><Board><Shapes>'+($angleShapes -join '')+'</Shapes></Board></Source>'))
  $angleHash=(Get-FileHash $angleSource).Hash
  foreach($case in @(
    @{Name='cart-zero';Convention='Cartesian';Start=0;Direction='Counterclockwise';Expected=@(9,1,2,3,4,5,6,7,8)},
    @{Name='cart-full';Convention='Cartesian';Start=360;Direction='Counterclockwise';Expected=@(9,1,2,3,4,5,6,7,8)},
    @{Name='cart-negative';Convention='Cartesian';Start=-90;Direction='Counterclockwise';Expected=@(9,7,8,1,2,3,4,5,6)},
    @{Name='clock-zero';Convention='Clock';Start=0;Direction='Clockwise';Expected=@(9,3,2,1,8,7,6,5,4)},
    @{Name='clock-negative';Convention='Clock';Start=-90;Direction='Clockwise';Expected=@(9,5,4,3,2,1,8,7,6)},
    @{Name='clock-wrap';Convention='Clock';Start=350;Direction='Clockwise';Expected=@(9,3,2,1,8,7,6,5,4)}
  )){
    $angleOutput=Join-Path $dir ('angles-'+$case.Name+'.dipxml')
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $engine -TargetPath $target -SourcePath $angleSource -OutputPath $angleOutput -SourceMode Shapes -CircularCenter Custom -PriorityCenterX 5 -PriorityCenterY 5 -PriorityDirection $case.Direction -PriorityAngleConvention $case.Convention -StartAngle $case.Start -PriorityIncrement 10 -DisableAutoAssignNet
    if($LASTEXITCODE -ne 0){throw "Angle import failed: $($case.Name)"}
    [xml]$angleResult=Get-Content -LiteralPath $angleOutput -Raw
    $orderedAngles=@($angleResult.SelectNodes('/Source/Board/CopperPours/CopperPour') | Where-Object {$_.GetAttribute('Id') -ne '0'} | Sort-Object {[int]$_.GetAttribute('Priority')})
    $actual=@($orderedAngles | ForEach-Object {[int]$_.GetAttribute('Id')})
    if(($actual -join ',') -cne ($case.Expected -join ',')){throw "Incorrect angle order $($case.Name): $($actual -join ',')"}
    for($j=0;$j -lt $orderedAngles.Count;$j++){
      $node=$orderedAngles[$j]
      if([int]$node.GetAttribute('Priority') -ne (100+10*$j)){throw 'Incorrect priority increment'}
      $xy=$angleCenters[[int]$node.GetAttribute('Id')-1]
      $points=$node.SelectNodes('Points/Point')
      if($points.Count -ne 4){throw 'Angle ordering changed point count'}
      for($v=0;$v -lt 4;$v++){
        $ex=$xy[0]+@(-0.125,0.125,0.125,-0.125)[$v]
        $ey=$xy[1]+@(-0.125,-0.125,0.125,0.125)[$v]
        if([Math]::Abs([double]$points[$v].GetAttribute('X')-$ex) -gt 1e-8 -or [Math]::Abs([double]$points[$v].GetAttribute('Y')-$ey) -gt 1e-8){throw 'Angle ordering changed geometry'}
      }
    }
    if((Get-FileHash $target).Hash -ne $targetHash -or (Get-FileHash $angleSource).Hash -ne $angleHash){throw 'Angle ordering modified input'}
    Write-Host "PASS: angle convention and geometry preservation $($case.Name)"
  }

  # Existing-pour selection and preview/approval replay.
  $filterTarget=Join-Path $dir 'filter-target.dipxml'
  $filterInput=Join-Path $dir 'angles-cart-zero.dipxml'
  [xml]$filterBoard=Get-Content -LiteralPath $filterInput -Raw
  $unrelatedPour=$filterBoard.SelectSingleNode('/Source/Board/CopperPours/CopperPour[@Id="0"]')
  [void]$unrelatedPour.ParentNode.RemoveChild($unrelatedPour)
  $filterBoard.Save($filterTarget)
  $filterHash=(Get-FileHash $filterTarget).Hash
  foreach($case in @(
    @{Name='wrap';Start=315;Sweep=90;Radius=-1;Tolerance=0.01;Direction='Clockwise';Ids=@(9,4,3,2)},
    @{Name='ccw';Start=90;Sweep=90;Radius=-1;Tolerance=0.01;Direction='Counterclockwise';Ids=@(9,1,2,3)},
    @{Name='ring';Start=0;Sweep=360;Radius=2;Tolerance=0;Direction='Clockwise';Ids=@(3,1,7,5)},
    @{Name='combined';Start=0;Sweep=90;Radius=2;Tolerance=0;Direction='Clockwise';Ids=@(3,1)}
  )){
    $filteredOutput=Join-Path $dir ('filtered-'+$case.Name+'.dipxml')
    $snapshotPath=Join-Path $dir ('snapshot-'+$case.Name+'.json')
    $approvedPath=Join-Path $dir ('approved-'+$case.Name+'.json')
    $filterArgs=@('-UpdateExistingPours','-TargetPath',$filterTarget,'-OutputPath',$filteredOutput,'-CircularCenter','Custom','-PriorityCenterX','5','-PriorityCenterY','5','-PriorityDirection',$case.Direction,'-StartAngle',[string]$case.Start,'-PrioritySweep',[string]$case.Sweep,'-ReferenceRadius',[string]$case.Radius,'-ReferenceRadiusTolerance',[string]$case.Tolerance,'-PriorityStart','1000','-PriorityIncrement','5','-DisableAutoAssignNet')
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $engine @filterArgs -AnalyzeOnly -PriorityPreviewPath $snapshotPath
    if($LASTEXITCODE -ne 0 -or (Test-Path $filteredOutput) -or !(Test-Path $snapshotPath)){throw "Filter preview failed: $($case.Name)"}
    $snapshot=Get-Content -LiteralPath $snapshotPath -Raw | ConvertFrom-Json
    $selected=@($snapshot.Pours | Where-Object {$_.Candidate} | Sort-Object {[int]$_.ProposedPriority})
    $selectedIds=@($selected | ForEach-Object {[int]$_.Id})
    if(($selectedIds -join ',') -cne ($case.Ids -join ',')){throw "Filter order incorrect $($case.Name): $($selectedIds -join ',')"}
    if($snapshot.GeometryFingerprint -notmatch '^[a-f0-9]{64}$'){throw 'Missing preview fingerprint'}
    [array]::Reverse($selectedIds)
    $plan=@{SchemaVersion=2;GeometryFingerprint=$snapshot.GeometryFingerprint;PourIds=@($selectedIds | ForEach-Object {[string]$_})}
    [IO.File]::WriteAllText($approvedPath,(ConvertTo-Json -InputObject $plan -Depth 4))
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $engine @filterArgs -PriorityArrangementPath $approvedPath
    if($LASTEXITCODE -ne 0 -or !(Test-Path $filteredOutput)){throw "Approved export failed: $($case.Name)"}
    [xml]$original=Get-Content -LiteralPath $filterTarget -Raw
    [xml]$updated=Get-Content -LiteralPath $filteredOutput -Raw
    foreach($node in $original.SelectNodes('/Source/Board/CopperPours/CopperPour')){
      $id=[int]$node.GetAttribute('Id')
      $actualNode=$updated.SelectSingleNode("/Source/Board/CopperPours/CopperPour[@Id='$id']")
      if($actualNode.SelectSingleNode('Points').OuterXml -cne $node.SelectSingleNode('Points').OuterXml){throw 'Filtered update changed geometry'}
      $idx=[array]::IndexOf($selectedIds,$id)
      $expected=if($idx -ge 0){1000+5*$idx}else{[int]$node.GetAttribute('Priority')}
      if([int]$actualNode.GetAttribute('Priority') -ne $expected){throw "Incorrect filtered priority: $id"}
    }
    if((Get-FileHash $filterTarget).Hash -ne $filterHash){throw 'Filtered update modified input'}
    Write-Host "PASS: filtered preview and approved replay $($case.Name)"
    if($case.Name -eq 'combined'){
      $staleTarget=Join-Path $dir 'stale-filter-target.dipxml'
      $staleOutput=Join-Path $dir 'stale-filter-output.dipxml'
      $original.SelectSingleNode('/Source/Board/CopperPours/CopperPour[@Id="3"]/Points/Point').SetAttribute('X','4.8')
      $original.Save($staleTarget)
      $staleArgs=@($filterArgs)
      $staleArgs[2]=$staleTarget;$staleArgs[4]=$staleOutput
      & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $engine @staleArgs -PriorityArrangementPath $approvedPath
      if($LASTEXITCODE -eq 0 -or (Test-Path $staleOutput)){throw 'Stale arrangement was accepted'}
      Write-Host 'PASS: stale arrangement rejected'
    }
  }

  # Coordinate regression: scale about a nonzero source origin, then align and offset.
  $ct=Join-Path $dir 'coordinate-target.dipxml'
  $cs=Join-Path $dir 'coordinate-source.dipxml'
  [IO.File]::WriteAllText($ct,$targetXml.Replace('<Board>','<Board><Settings><Origin><X>3</X><Y>4</Y></Origin></Settings>'))
  [IO.File]::WriteAllText($cs,$sourceXml.Replace('<Board>','<Board><Settings><Origin><X>1</X><Y>1</Y></Origin></Settings>'))
  $ctHash=(Get-FileHash $ct).Hash
  $csHash=(Get-FileHash $cs).Hash
  foreach ($case in @(
    @{Name='preserve';Mode='Preserve';Scale=1;X=0;Y=0;MinX=1;MinY=1;Width=1},
    @{Name='origins';Mode='Origins';Scale=1;X=0;Y=0;MinX=3;MinY=4;Width=1},
    @{Name='pivot';Mode='Preserve';Scale=2;X=0;Y=0;MinX=1;MinY=1;Width=2},
    @{Name='combined';Mode='Origins';Scale=2;X=0.5;Y=-0.5;MinX=3.5;MinY=3.5;Width=2},
    @{Name='manual';Mode='Manual';Scale=0.5;X=-0.25;Y=0.25;MinX=0.75;MinY=1.25;Width=0.5}
  )) {
    $co=Join-Path $dir ('coordinate-'+$case.Name+'.dipxml')
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $engine -TargetPath $ct -SourcePath $cs -OutputPath $co -SourceMode Shapes -CoordinateAlignment $case.Mode -GeometryScale $case.Scale -OffsetX $case.X -OffsetY $case.Y
    if ($LASTEXITCODE -ne 0) {throw "Coordinate fixture failed: $($case.Name)"}
    [xml]$result=Get-Content -LiteralPath $co -Raw
    $points=$result.SelectNodes('/Source/Board/CopperPours/CopperPour[@Id="1"]/Points/Point')
    $xs=$points | ForEach-Object {[double]::Parse($_.GetAttribute('X'),[Globalization.CultureInfo]::InvariantCulture)} | Measure-Object -Minimum -Maximum
    $ys=$points | ForEach-Object {[double]::Parse($_.GetAttribute('Y'),[Globalization.CultureInfo]::InvariantCulture)} | Measure-Object -Minimum -Maximum
    foreach ($delta in @((($xs.Minimum)-$case.MinX),(($ys.Minimum)-$case.MinY),(($xs.Maximum-$xs.Minimum)-$case.Width),(($ys.Maximum-$ys.Minimum)-$case.Width))) {
      if ([Math]::Abs($delta) -gt 1e-8) {throw "Incorrect transformed geometry: $($case.Name)"}
    }
    if ((Get-FileHash $ct).Hash -ne $ctHash -or (Get-FileHash $cs).Hash -ne $csHash) {throw 'Coordinate fixture changed input'}
    Write-Host "PASS: coordinate transform $($case.Name)"
  }
  # Declared unit conversion plus correction about a nonzero origin.
  $mmSource=Join-Path $dir 'coordinate-mm.dipxml'
  [IO.File]::WriteAllText($mmSource,(Get-Content -LiteralPath $cs -Raw).Replace('Units="inch"','Units="mm"'))
  $mmOutput=Join-Path $dir 'coordinate-mm-result.dipxml'
  & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $engine -TargetPath $ct -SourcePath $mmSource -OutputPath $mmOutput -SourceMode Shapes -AllowUnitConversion -CoordinateAlignment Origins -GeometryScale 25.4
  if ($LASTEXITCODE -ne 0) {throw 'Combined unit conversion failed'}
  [xml]$mmResult=Get-Content -LiteralPath $mmOutput -Raw
  $mmPoints=$mmResult.SelectNodes('/Source/Board/CopperPours/CopperPour[@Id="1"]/Points/Point')
  $mmXs=$mmPoints | ForEach-Object {[double]::Parse($_.GetAttribute('X'),[Globalization.CultureInfo]::InvariantCulture)} | Measure-Object -Minimum -Maximum
  $mmYs=$mmPoints | ForEach-Object {[double]::Parse($_.GetAttribute('Y'),[Globalization.CultureInfo]::InvariantCulture)} | Measure-Object -Minimum -Maximum
  if ([Math]::Abs($mmXs.Minimum-3) -gt 1e-8 -or [Math]::Abs($mmXs.Maximum-4) -gt 1e-8 -or [Math]::Abs($mmYs.Minimum-4) -gt 1e-8 -or [Math]::Abs($mmYs.Maximum-5) -gt 1e-8) {throw 'Incorrect combined unit conversion geometry'}
  Write-Host 'PASS: declared units plus geometry correction'
  $unsafeOutput=Join-Path $dir 'unsafe-coordinate.dipxml'
  $oldPreference=$ErrorActionPreference
  try {
    $ErrorActionPreference='Continue'
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $engine -TargetPath $ct -SourcePath $cs -OutputPath $unsafeOutput -SourceMode Shapes -OffsetX 100 -OffsetY 100 2>&1 | Out-Null
    $unsafeExit=$LASTEXITCODE
  } finally {$ErrorActionPreference=$oldPreference}
  if ($unsafeExit -eq 0 -or (Test-Path -LiteralPath $unsafeOutput)) {throw 'Unsafe alignment was not blocked'}
  & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $engine -TargetPath $ct -SourcePath $cs -OutputPath $unsafeOutput -SourceMode Shapes -OffsetX 100 -OffsetY 100 -AnalyzeOnly
  if ($LASTEXITCODE -ne 0 -or (Test-Path -LiteralPath $unsafeOutput)) {throw 'Unsafe alignment analysis failed or exported'}
  Write-Host 'PASS: unsafe alignment protection and analysis'
  # Legacy default board clearance is in destination units; explicit settings scale.
  foreach ($unitCase in @(@{Unit='inch';Factor=1.0},@{Unit='mm';Factor=25.4},@{Unit='mil';Factor=1000.0})) {
    $unitTarget=Join-Path $dir ("target-"+$unitCase.Unit+".dipxml")
    $unitSource=Join-Path $dir ("source-"+$unitCase.Unit+".dipxml")
    [IO.File]::WriteAllText($unitTarget,$targetXml.Replace('Units="inch"',('Units="'+$unitCase.Unit+'"')))
    [IO.File]::WriteAllText($unitSource,$sourceXml.Replace('Units="inch"',('Units="'+$unitCase.Unit+'"')))
    foreach ($explicit in @($false,$true)) {
      $unitOutput=Join-Path $dir ("units-"+$unitCase.Unit+"-"+$explicit+".dipxml")
      $options=@{}
      if ($explicit) {$options.BoardClearance=0.013; $options.MinimumArea=0.01}
      & $engine -TargetPath $unitTarget -SourcePath $unitSource -OutputPath $unitOutput -SourceMode Shapes -SettingsUnits inch @options
      [xml]$unitResult=Get-Content -LiteralPath $unitOutput -Raw
      $unitPour=$unitResult.SelectSingleNode('/Source/Board/CopperPours/CopperPour[@Id="1"]')
      $expected=if ($explicit) {0.013*$unitCase.Factor} else {0.33}
      $expectedArea=if ($explicit) {0.01*$unitCase.Factor*$unitCase.Factor} else {0}
      foreach ($check in @(@{Name='BoardClearance';Value=$expected},@{Name='MinimumArea';Value=$expectedArea},@{Name='Clearance';Value=0.020*$unitCase.Factor})) {
        $actual=[double]::Parse($unitPour.GetAttribute($check.Name),[Globalization.CultureInfo]::InvariantCulture)
        if ([math]::Abs($actual-$check.Value) -gt 1e-8) {throw "Incorrect $($check.Name) in $($unitCase.Unit): $actual expected $($check.Value)"}
      }
    }
  }
  Write-Host 'PASS: inch/mm/mil default and explicit clearance conversion'
  # Smoke-test the local benchmark using the same engine on both sides.
  $benchmark=Join-Path $PSScriptRoot 'Measure-PourImporter.ps1'
  & $benchmark -StableEngine $engine -DevelopmentEngine $engine -TargetPath $target -SourcePath $source -ResultsDirectory $dir -Runs 1 -MergeOptions @('-SourceMode','Shapes')
  $benchmarkDirs=@(Get-ChildItem -LiteralPath $dir -Directory -Filter 'benchmark-*')
  if ($benchmarkDirs.Count -ne 1) {throw 'Expected one benchmark directory'}
  $benchmarkRoot=$benchmarkDirs[0].FullName
  $rows=@(Import-Csv -LiteralPath (Join-Path $benchmarkRoot 'runs.csv'))
  $summary=@(Import-Csv -LiteralPath (Join-Path $benchmarkRoot 'summary.csv'))
  if ($rows.Count -ne 2 -or $summary.Count -ne 2) {throw 'Unexpected benchmark report size'}
  foreach ($row in $rows) {
    if ($row.ExitCode -ne '0' -or $row.InputIntegrity -ne 'PASS' -or $row.OutputExists -ne 'True' -or !(Test-Path -LiteralPath $row.ConsoleLog)) {throw 'Invalid benchmark run record'}
    if ($row.PreservationVerified -ne 'True') {throw 'Benchmark missing verified PCB preservation'}
    foreach ($metric in @('initialization','fingerprintCompileMs','targetLoadMs','baselineMs','sourceLoadMs','padBuildMs','indexBuildMs','preflightMs','peakWorkingMB','privateMB','plannedUnpoured')) {
      if ($row.$metric -eq '') {throw "Benchmark missing metric: $metric"}
    }
  }
  foreach ($entry in $summary) {
    if ($entry.Median_initialization -eq '' -or $entry.Median_peakWorkingMB -eq '') {throw 'Benchmark summary missing stage or resource medians'}
  }
  if ((Get-FileHash $target).Hash -ne $targetHash -or (Get-FileHash $source).Hash -ne $sourceHash) {throw 'Benchmark changed input'}
  Write-Host 'PASS: local benchmark smoke test'

  # Negative paths must never overwrite inputs or an existing output.
  $outputHash=(Get-FileHash $output).Hash
  foreach ($protectedPath in @($target,$source,$output)) {
    # Windows PowerShell 5.1 wraps expected native stderr as error records.
    $previousPreference=$ErrorActionPreference
    try {
      $ErrorActionPreference='Continue'
      & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $engine -TargetPath $target -SourcePath $source -OutputPath $protectedPath -SourceMode Shapes 2>&1 | Out-Null
      $protectedExitCode=$LASTEXITCODE
    } finally {
      $ErrorActionPreference=$previousPreference
    }
    if ($protectedExitCode -eq 0) {throw 'Protected output path unexpectedly accepted'}
    if ((Get-FileHash $target).Hash -ne $targetHash -or (Get-FileHash $source).Hash -ne $sourceHash -or (Get-FileHash $output).Hash -ne $outputHash) {throw 'Protected file changed'}
  }
  $previewOutput=Join-Path $dir 'preview.dipxml'
  & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $engine -TargetPath $target -SourcePath $source -OutputPath $previewOutput -SourceMode Shapes -AnalyzeOnly
  if ($LASTEXITCODE -ne 0 -or (Test-Path -LiteralPath $previewOutput)) {throw 'AnalyzeOnly exported PCB or failed'}
  if ((Get-FileHash $target).Hash -ne $targetHash -or (Get-FileHash $source).Hash -ne $sourceHash) {throw 'AnalyzeOnly changed input'}
  Write-Host 'PASS: protected output paths and AnalyzeOnly immutability'

  # Two connected pads inside the incoming polygon; a competing net outside.
  $targetXml=$targetXml.Replace('<Library/>','<Library><PadStyle Name="S"><MainStack Shape="Rectangle" Width="0.1" Height="0.1"/></PadStyle><Pattern PatternStyle="P"><Pads><Pad Id="1" Side="Top" Style="S" X="0" Y="0"/></Pads></Pattern></Library>')
  $targetXml=$targetXml.Replace('<Components/>','<Components><Component Id="0" PatternStyle="P" Side="Top" X="1.2" Y="1.5"><RefDes>A1</RefDes><Pads><Pad Id="1" NetId="0"/></Pads></Component><Component Id="1" PatternStyle="P" Side="Top" X="1.8" Y="1.5"><RefDes>A2</RefDes><Pads><Pad Id="1" NetId="0"/></Pads></Component><Component Id="2" PatternStyle="P" Side="Top" X="3" Y="3"><RefDes>B1</RefDes><Pads><Pad Id="1" NetId="1"/></Pads></Component></Components>')
  $targetXml=$targetXml.Replace('<Nets/>','<Nets><Net Id="0"><Name>TEST_A</Name><Traces/></Net><Net Id="1"><Name>TEST_B</Name><Traces/></Net></Nets>')
  $targetXml=$targetXml.Replace('<Name>TEST_A</Name><Traces/>','<Name>TEST_A</Name><Traces><Trace Id="0" Connected1="Pad" Object1="0" SubObject1="1" Connected2="Pad" Object2="1" SubObject2="1"><Points><Point X="1.2" Y="1.5" Lay="0" Width="0.02"/><Point X="1.8" Y="1.5" Lay="0" Width="0.02"/></Points></Trace></Traces>')
  $targetXml=$targetXml.Replace('<Ratlines/>','<Ratlines><Ratline Id="0" Comp1="0" Pad1="1" Comp2="1" Pad2="1" X1="1.2" Y1="1.5" X2="1.8" Y2="1.5"/></Ratlines>')
  [IO.File]::WriteAllText($target,$targetXml)
  $targetHash=(Get-FileHash $target).Hash
  $output2=Join-Path $dir 'assigned.dipxml'
  # A fresh process avoids reusing compiled types and script state.
  & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $engine -TargetPath $target -SourcePath $source -OutputPath $output2 -SourceMode Shapes
  if ($LASTEXITCODE -ne 0) {throw 'Automatic assignment merge failed'}
  $logs=@(Get-ChildItem -LiteralPath $dir -Filter 'assigned.dipxml.*.log')
  if ($logs.Count -ne 1) {throw 'Expected one assignment log'}
  $log=Get-Content -LiteralPath $logs[0].FullName -Raw
  if ($log -notmatch 'Route evidence records: 2\b') {throw 'Expected both trace and ratline evidence records'}
  [xml]$assigned=Get-Content -LiteralPath $output2 -Raw
  $assignedPour=$assigned.SelectSingleNode('/Source/Board/CopperPours/CopperPour[@Id="1"]')
  if ($assignedPour.GetAttribute('NetId') -ne '0' -or $assignedPour.GetAttribute('Poured') -ne 'Y' -or $assignedPour.GetAttribute('RegionsDone') -ne 'Y') {throw 'Expected assigned and poured TEST_A'}
  if ($assignedPour.GetAttribute('Priority') -ne '100') {throw 'Default sequential priority failed'}
  $disabledOutput=Join-Path $dir 'disabled-defaults.dipxml'
  & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $engine -TargetPath $target -SourcePath $source -OutputPath $disabledOutput -SourceMode Shapes -DisableAutoAssignNet -DisableSequentialPriority
  if ($LASTEXITCODE -ne 0) {throw 'Explicit opt-out merge failed'}
  [xml]$disabledResult=Get-Content -LiteralPath $disabledOutput -Raw
  $disabledPour=$disabledResult.SelectSingleNode('/Source/Board/CopperPours/CopperPour[@Id="1"]')
  if ($disabledPour.GetAttribute('NetId') -ne '-1' -or $disabledPour.GetAttribute('Poured') -ne 'N' -or $disabledPour.GetAttribute('Priority') -ne '0') {throw 'Explicit opt-out failed'}
  if ((Get-FileHash $target).Hash -ne $targetHash -or (Get-FileHash $source).Hash -ne $sourceHash) {throw 'Automatic assignment changed input'}
  [xml]$expected=$targetXml
  foreach ($d in @($expected,$assigned)) {
    $container=$d.SelectSingleNode('/Source/Board/CopperPours')
    [void]$container.ParentNode.RemoveChild($container)
  }
  if ($expected.DocumentElement.OuterXml -cne $assigned.DocumentElement.OuterXml) {throw 'Automatic assignment changed non-pour XML'}
  Write-Host 'PASS: automatic assignment and populated PCB immutability'
  # Offset copper enters the pour while one electrical center stays outside.
  # A 90-degree rotation maps local +X offset to global +Y.
  $offsetXml=$targetXml.Replace('Width="0.1" Height="0.1"','Width="0.1" Height="0.1" XOff="0.3" YOff="0"')
  $offsetXml=$offsetXml.Replace('X="1.2" Y="1.5"><RefDes>A1','X="0.9" Y="1.5"><RefDes>A1')
  $offsetXml=$offsetXml.Replace('X="1.8" Y="1.5"><RefDes>A2','X="1.8" Y="1.2" Angle="1.5707963267948966"><RefDes>A2')
  $offsetXml=$offsetXml.Replace('X1="1.2" Y1="1.5" X2="1.8" Y2="1.5"','X1="0.9" Y1="1.5" X2="1.8" Y2="1.2"')
  $offsetXml=$offsetXml.Replace('<Point X="1.2" Y="1.5" Lay="0"','<Point X="0.9" Y="1.5" Lay="0"').Replace('<Point X="1.8" Y="1.5" Lay="0"','<Point X="1.8" Y="1.2" Lay="0"')
  [IO.File]::WriteAllText($target,$offsetXml)
  $targetHash=(Get-FileHash $target).Hash
  $output3=Join-Path $dir 'offset.dipxml'
  & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $engine -TargetPath $target -SourcePath $source -OutputPath $output3 -SourceMode Shapes -AutoAssignNet -Verbose
  if ($LASTEXITCODE -ne 0) {throw 'Offset assignment merge failed'}
  [xml]$offsetResult=Get-Content -LiteralPath $output3 -Raw
  if ($offsetResult.SelectSingleNode('/Source/Board/CopperPours/CopperPour[@Id="1"]').GetAttribute('NetId') -ne '0') {throw 'Offset copper net assignment failed'}
  if ((Get-FileHash $target).Hash -ne $targetHash -or (Get-FileHash $source).Hash -ne $sourceHash) {throw 'Offset merge changed input'}
  [xml]$offsetExpected=$offsetXml
  foreach ($d in @($offsetExpected,$offsetResult)) {
    $container=$d.SelectSingleNode('/Source/Board/CopperPours')
    [void]$container.ParentNode.RemoveChild($container)
  }
  if ($offsetExpected.DocumentElement.OuterXml -cne $offsetResult.DocumentElement.OuterXml) {throw 'Offset merge changed existing geometry'}
  Write-Host 'PASS: offset assignment and original electrical geometry preservation'


  # A concave custom pad with known fully covered copper.
  $polygonXml=$targetXml.Replace('<MainStack Shape="Rectangle" Width="0.1" Height="0.1"/>','<MainStack Shape="Polygon" Width="0.1" Height="0.1"><Points><Point X="-0.05" Y="-0.05"/><Point X="0.05" Y="-0.05"/><Point X="0.05" Y="0"/><Point X="0" Y="0"/><Point X="0" Y="0.05"/><Point X="-0.05" Y="0.05"/></Points></MainStack>')
  [IO.File]::WriteAllText($target,$polygonXml)
  $targetHash=(Get-FileHash $target).Hash
  $output4=Join-Path $dir 'polygon.dipxml'
  & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $engine -TargetPath $target -SourcePath $source -OutputPath $output4 -SourceMode Shapes -AutoAssignNet -Verbose
  if ($LASTEXITCODE -ne 0) {throw 'Custom polygon merge failed'}
  $logs=@(Get-ChildItem -LiteralPath $dir -Filter 'polygon.dipxml.*.log')
  if ($logs.Count -ne 1) {throw 'Expected one polygon log'}
  $log=Get-Content -LiteralPath $logs[0].FullName -Raw
  foreach ($ref in @('A1','A2')) {
    if ($log -notmatch "Estimated pad coverage: $ref padId=1 TEST_A: 100%") {throw "Missing full custom polygon coverage for $ref"}
  }
  [xml]$polygonResult=Get-Content -LiteralPath $output4 -Raw
  if ($polygonResult.SelectSingleNode('/Source/Board/CopperPours/CopperPour[@Id="1"]').GetAttribute('NetId') -ne '0') {throw 'Custom polygon assignment failed'}
  if ((Get-FileHash $target).Hash -ne $targetHash -or (Get-FileHash $source).Hash -ne $sourceHash) {throw 'Polygon merge changed input'}
  [xml]$polygonExpected=$polygonXml
  foreach ($d in @($polygonExpected,$polygonResult)) {
    $container=$d.SelectSingleNode('/Source/Board/CopperPours')
    [void]$container.ParentNode.RemoveChild($container)
  }
  if ($polygonExpected.DocumentElement.OuterXml -cne $polygonResult.DocumentElement.OuterXml) {throw 'Polygon merge changed existing geometry'}
  Write-Host 'PASS: custom polygon coverage and original PCB preservation'
  # Main rectangle and overlapping terminal: union spans x=0.9..1.3
  # for A1, of which 75 percent is inside the source pour (x=1..2).
  $compoundXml=$targetXml.Replace('<MainStack Shape="Rectangle" Width="0.1" Height="0.1"/>','<MainStack Shape="Rectangle" Width="0.2" Height="0.2"/><Terminals><Terminal Shape="Rectangle" X="0.1" Y="0" Angle="0" Width="0.4" Height="0.2"/></Terminals>')
  $compoundXml=$compoundXml.Replace('X="1.2" Y="1.5"><RefDes>A1','X="1" Y="1.5"><RefDes>A1')
  [IO.File]::WriteAllText($target,$compoundXml)
  $targetHash=(Get-FileHash $target).Hash
  $output5=Join-Path $dir 'compound.dipxml'
  & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $engine -TargetPath $target -SourcePath $source -OutputPath $output5 -SourceMode Shapes -AutoAssignNet -Verbose
  if ($LASTEXITCODE -ne 0) {throw 'Compound merge failed'}
  $logs=@(Get-ChildItem -LiteralPath $dir -Filter 'compound.dipxml.*.log')
  if ($logs.Count -ne 1) {throw 'Expected one compound log'}
  $log=Get-Content -LiteralPath $logs[0].FullName -Raw
  if ($log -notmatch 'Estimated pad coverage: A1 padId=1 TEST_A: 75%') {throw 'Expected 75 percent compound union coverage for A1'}
  [xml]$compoundResult=Get-Content -LiteralPath $output5 -Raw
  if ((Get-FileHash $target).Hash -ne $targetHash -or (Get-FileHash $source).Hash -ne $sourceHash) {throw 'Compound merge changed input'}
  [xml]$compoundExpected=$compoundXml
  foreach ($d in @($compoundExpected,$compoundResult)) {
    $container=$d.SelectSingleNode('/Source/Board/CopperPours')
    [void]$container.ParentNode.RemoveChild($container)
  }
  if ($compoundExpected.DocumentElement.OuterXml -cne $compoundResult.DocumentElement.OuterXml) {throw 'Compound merge changed existing geometry'}
  Write-Host 'PASS: compound union coverage and original PCB preservation'
  # A vertical terminal rotated 90 degrees must reproduce the previous union.
  $rotatedXml=$compoundXml.Replace('Angle="0" Width="0.4" Height="0.2"','Angle="1.5707963267948966" Width="0.2" Height="0.4"')
  if ($rotatedXml -ceq $compoundXml) {throw 'Rotated fixture was not modified'}
  [IO.File]::WriteAllText($target,$rotatedXml)
  $targetHash=(Get-FileHash $target).Hash
  $output6=Join-Path $dir 'compound-rotated.dipxml'
  & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $engine -TargetPath $target -SourcePath $source -OutputPath $output6 -SourceMode Shapes -AutoAssignNet -Verbose
  if ($LASTEXITCODE -ne 0) {throw 'Rotated compound merge failed'}
  $logs=@(Get-ChildItem -LiteralPath $dir -Filter 'compound-rotated.dipxml.*.log')
  if ($logs.Count -ne 1) {throw 'Expected one rotated compound log'}
  $log=Get-Content -LiteralPath $logs[0].FullName -Raw
  if ($log -notmatch 'Estimated pad coverage: A1 padId=1 TEST_A: 75%') {throw 'Expected 75 percent rotated compound coverage'}
  [xml]$rotatedResult=Get-Content -LiteralPath $output6 -Raw
  [xml]$rotatedExpected=$rotatedXml
  if ((Get-FileHash $target).Hash -ne $targetHash -or (Get-FileHash $source).Hash -ne $sourceHash) {throw 'Rotated compound merge changed input'}
  foreach ($d in @($rotatedExpected,$rotatedResult)) {
    $container=$d.SelectSingleNode('/Source/Board/CopperPours')
    [void]$container.ParentNode.RemoveChild($container)
  }
  if ($rotatedExpected.DocumentElement.OuterXml -cne $rotatedResult.DocumentElement.OuterXml) {throw 'Rotated compound merge changed existing geometry'}
  Write-Host 'PASS: rotated terminal coverage and original PCB preservation'
  # Exercise layer filtering without relying on trace or ratline assignment.
  $layerBase=$targetXml.Replace('Side="Top" Style="S"','Side="Bottom" Style="S"')
  foreach ($case in @(
    @{Name='bottom-smd';Xml=$layerBase.Replace('Name="S"','Name="S" Type="Surface"');Expected='-1'},
    @{Name='through';Xml=$layerBase.Replace('Name="S"','Name="S" Type="Through"');Expected='0'},
    @{Name='restricted';Xml=$targetXml.Replace('<Pad Id="1" NetId="0"/>','<Pad Id="1" NetId="0"><BlockLayers/></Pad>');Expected='-1'}
  )) {
    [xml]$fixture=$case.Xml
    foreach ($node in @($fixture.SelectNodes('/Source/Board/Nets/Net/Traces/Trace | /Source/Board/Ratlines/Ratline'))) {
      [void]$node.ParentNode.RemoveChild($node)
    }
    [IO.File]::WriteAllText($target,$fixture.OuterXml)
    $targetHash=(Get-FileHash $target).Hash
    $layerOutput=Join-Path $dir ($case.Name+'.dipxml')
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $engine -TargetPath $target -SourcePath $source -OutputPath $layerOutput -SourceMode Shapes -AutoAssignNet -WriteReviewCsv
    if ($LASTEXITCODE -ne 0) {throw "Layer fixture failed: $($case.Name)"}
    [xml]$layerResult=Get-Content -LiteralPath $layerOutput -Raw
    $actual=$layerResult.SelectSingleNode('/Source/Board/CopperPours/CopperPour[@Id="1"]').GetAttribute('NetId')
    if ($actual -ne $case.Expected) {throw "Layer fixture $($case.Name): expected $($case.Expected), got $actual"}
    $reviewPath=$layerOutput+'.review.csv'
    if (!(Test-Path -LiteralPath $reviewPath)) {throw 'Missing review CSV'}
    $rows=@(Import-Csv -LiteralPath $reviewPath)
    if ($case.Expected -eq '-1') {
      if ($rows.Count -ne 1 -or $rows[0].PourId -ne '1' -or $rows[0].NetId -ne '-1' -or $rows[0].Severity -ne 'HIGH' -or [string]::IsNullOrWhiteSpace($rows[0].Reason)) {throw 'Incorrect unresolved review CSV'}
    } else {
      if (@($rows | Where-Object {$_.Severity -eq 'HIGH'}).Count -ne 0) {throw 'Unexpected unresolved CSV row'}
    }
    Write-Host "PASS: review CSV $($case.Name)"
    if ((Get-FileHash $target).Hash -ne $targetHash -or (Get-FileHash $source).Hash -ne $sourceHash) {throw 'Layer merge changed input'}
    foreach ($d in @($fixture,$layerResult)) {
      $container=$d.SelectSingleNode('/Source/Board/CopperPours')
      [void]$container.ParentNode.RemoveChild($container)
    }
    if ($fixture.DocumentElement.OuterXml -cne $layerResult.DocumentElement.OuterXml) {throw 'Layer merge changed existing geometry'}
    Write-Host "PASS: layer filtering $($case.Name)"
  }
  # Numeric endpoint encoding must preserve direct trace evidence.
  $numericXml=$targetXml.Replace('Connected1="Pad"','Connected1="0"').Replace('Connected2="Pad"','Connected2="0"')
  if ($numericXml -ceq $targetXml) {throw 'Numeric fixture not modified'}
  [xml]$numericFixture=$numericXml
  foreach ($node in @($numericFixture.SelectNodes('/Source/Board/Ratlines/Ratline'))) {[void]$node.ParentNode.RemoveChild($node)}
  [IO.File]::WriteAllText($target,$numericFixture.OuterXml)
  $targetHash=(Get-FileHash $target).Hash
  $numericOutput=Join-Path $dir 'numeric-endpoints.dipxml'
  & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $engine -TargetPath $target -SourcePath $source -OutputPath $numericOutput -SourceMode Shapes -AutoAssignNet -Verbose
  if ($LASTEXITCODE -ne 0) {throw 'Numeric endpoint merge failed'}
  $logs=@(Get-ChildItem -LiteralPath $dir -Filter 'numeric-endpoints.dipxml.*.log')
  if ($logs.Count -ne 1) {throw 'Expected one numeric endpoint log'}
  $log=Get-Content -LiteralPath $logs[0].FullName -Raw
  if ($log -notmatch 'directTrace=10(?:[;\s]|$)') {throw 'Numeric endpoints lost direct trace evidence'}
  [xml]$numericResult=Get-Content -LiteralPath $numericOutput -Raw
  if ($numericResult.SelectSingleNode('/Source/Board/CopperPours/CopperPour[@Id="1"]').GetAttribute('NetId') -ne '0') {throw 'Numeric endpoint assignment failed'}
  if ((Get-FileHash $target).Hash -ne $targetHash -or (Get-FileHash $source).Hash -ne $sourceHash) {throw 'Numeric merge changed input'}
  foreach ($d in @($numericFixture,$numericResult)) {
    $container=$d.SelectSingleNode('/Source/Board/CopperPours')
    [void]$container.ParentNode.RemoveChild($container)
  }
  if ($numericFixture.DocumentElement.OuterXml -cne $numericResult.DocumentElement.OuterXml) {throw 'Numeric merge changed existing geometry'}
  Write-Host 'PASS: numeric trace endpoints and PCB preservation'
  # Unrouted PCB: ratlines must independently contribute their full weight.
  [xml]$ratFixture=$targetXml
  foreach ($node in @($ratFixture.SelectNodes('/Source/Board/Nets/Net/Traces/Trace'))) {[void]$node.ParentNode.RemoveChild($node)}
  [IO.File]::WriteAllText($target,$ratFixture.OuterXml)
  $targetHash=(Get-FileHash $target).Hash
  $ratOutput=Join-Path $dir 'ratline-only.dipxml'
  & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $engine -TargetPath $target -SourcePath $source -OutputPath $ratOutput -SourceMode Shapes -AutoAssignNet -Verbose
  if ($LASTEXITCODE -ne 0) {throw 'Ratline-only merge failed'}
  $logs=@(Get-ChildItem -LiteralPath $dir -Filter 'ratline-only.dipxml.*.log')
  if ($logs.Count -ne 1) {throw 'Expected one ratline-only log'}
  $log=Get-Content -LiteralPath $logs[0].FullName -Raw
  if ($log -notmatch 'Route evidence records: 1\b' -or $log -notmatch 'Weighted evidence: TEST_A[^\r\n]*rat=35;' -or $log -notmatch 'Weighted evidence: TEST_A[^\r\n]*directTrace=0;') {throw 'Ratline-only evidence incorrect'}
  [xml]$ratResult=Get-Content -LiteralPath $ratOutput -Raw
  if ($ratResult.SelectSingleNode('/Source/Board/CopperPours/CopperPour[@Id="1"]').GetAttribute('NetId') -ne '0') {throw 'Ratline-only assignment failed'}
  if ((Get-FileHash $target).Hash -ne $targetHash -or (Get-FileHash $source).Hash -ne $sourceHash) {throw 'Ratline merge changed input'}
  foreach ($d in @($ratFixture,$ratResult)) {
    $container=$d.SelectSingleNode('/Source/Board/CopperPours')
    [void]$container.ParentNode.RemoveChild($container)
  }
  if ($ratFixture.DocumentElement.OuterXml -cne $ratResult.DocumentElement.OuterXml) {throw 'Ratline merge changed existing geometry'}
  Write-Host 'PASS: ratline-only connectivity and PCB preservation'
  # Regression: coordinate translation must never overwrite the source cursor.
  [IO.File]::WriteAllText($target,$targetXml)
  [xml]$cursorSource=$sourceXml
  $shapeParent=$cursorSource.SelectSingleNode('/Source/Board/Shapes')
  $shape=$shapeParent.SelectSingleNode('Shape')
  [void]$shapeParent.AppendChild($shape.CloneNode($true))
  $distinct=$shape.CloneNode($true)
  foreach($point in $distinct.SelectNodes('Points/Point')){
    $point.SetAttribute('X',([double]::Parse($point.GetAttribute('X'),[Globalization.CultureInfo]::InvariantCulture)+2).ToString([Globalization.CultureInfo]::InvariantCulture))
  }
  [void]$shapeParent.AppendChild($distinct)
  $cursorPath=Join-Path $dir 'cursor-source.dipxml'
  $cursorSource.Save($cursorPath)
  $cursorTargetHash=(Get-FileHash $target).Hash
  $cursorSourceHash=(Get-FileHash $cursorPath).Hash
  foreach($workers in @(1,4)){
    foreach($translation in @(-1,0,1)){
      $dest=Join-Path $dir "cursor-$workers-$translation.dipxml"
      & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $engine -TargetPath $target -SourcePath $cursorPath -OutputPath $dest -SourceMode Shapes -CoordinateAlignment Manual -OffsetX 0.25 -OffsetY $translation -MaxThreads $workers
      if($LASTEXITCODE -ne 0){throw "Cursor regression failed: workers=$workers, Y=$translation"}
      [xml]$cursorResult=Get-Content -LiteralPath $dest -Raw
      if($cursorResult.SelectNodes('/Source/Board/CopperPours/CopperPour').Count -ne 3){throw 'Expected two unique imports plus one existing pour'}
      $cursorLog=Get-ChildItem -LiteralPath $dir -Filter ([IO.Path]::GetFileName($dest)+'.*.log') | Get-Content -Raw
      if($cursorLog -notmatch 'PROGRESS 3/3' -or $cursorLog -notmatch 'SUMMARY detected=3;[^\r\n]*duplicates=1; invalid=0; plannedMerge=2'){throw 'Incorrect traversal or duplicate count'}
      if((Get-FileHash $target).Hash -ne $cursorTargetHash -or (Get-FileHash $cursorPath).Hash -ne $cursorSourceHash){throw 'Cursor regression modified inputs'}
    }
  }
  Write-Host 'PASS: transformed import cursor, duplicate handling and exact source traversal'

} finally {Remove-Item -LiteralPath $dir -Recurse -Force}

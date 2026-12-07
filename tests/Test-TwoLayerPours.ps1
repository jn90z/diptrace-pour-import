#requires -Version 5.1
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest

$engine=Join-Path (Split-Path $PSScriptRoot -Parent) 'Merge-DipTracePours.ps1'
$engineHost=if ($PSVersionTable.PSEdition -eq 'Desktop') {'powershell.exe'} else {(Get-Process -Id $PID).Path}
$directory=Join-Path ([IO.Path]::GetTempPath()) ('two-layer-pours-'+[guid]::NewGuid().ToString('N'))
[void](New-Item -ItemType Directory -Path $directory)
$xpath='/Source/Board/CopperPours/CopperPour'

function Invoke-TestBoard([string]$Output,[string[]]$Options) {
  & $engineHost -NoProfile -ExecutionPolicy Bypass -File $engine -OutputPath $Output @Options
  if ($LASTEXITCODE -ne 0) {throw "Two-layer run failed: $Output"}
}

function Assert-LayerAndNet([xml]$Xml,[string]$Expected) {
  $actual=@(foreach ($pour in $Xml.SelectNodes($xpath)) {
    $pour.GetAttribute('Lay')+':'+$pour.GetAttribute('NetId')
  }) -join ','
  if ($actual -cne $Expected) {throw "Expected layer:net assignments $Expected, got $actual"}
}

try {
  $target=Join-Path $directory 'target.dipxml'
  $sourceShapes=Join-Path $directory 'both faces shapes.dipxml'
  $sourcePours=Join-Path $directory 'both faces pours.dipxml'
  $outline='<Points><Point X="1" Y="1"/><Point X="2" Y="1"/><Point X="2" Y="2"/><Point X="1" Y="2"/></Points>'
  $board=@'
<Source Type="DipTrace-PCB" Units="mm">
  <Library>
    <PadStyle Name="S" Type="Surface"><MainStack Shape="Rectangle" Width="0.2" Height="0.2"/></PadStyle>
    <Pattern PatternStyle="P"><Pads><Pad Id="1" Side="Top" Style="S" X="0.8" Y="0"/></Pads></Pattern>
  </Library>
  <Board>
    <CopperLayers><Lay Id="7" Type="Signal"><Name>Top</Name></Lay><Lay Id="3" Type="Signal"><Name>Bottom</Name></Lay></CopperLayers>
    <Components>
      <Component Id="0" PatternStyle="P" Side="Top" X="0.5" Y="1.5"><RefDes>T1</RefDes><Pads><Pad Id="1" NetId="30"/></Pads></Component>
      <Component Id="1" PatternStyle="P" Side="Top" X="0.9" Y="1.5"><RefDes>T2</RefDes><Pads><Pad Id="1" NetId="30"/></Pads></Component>
      <Component Id="2" PatternStyle="P" Side="Bottom" X="2.1" Y="1.5"><RefDes>B1</RefDes><Pads><Pad Id="1" NetId="40"/></Pads></Component>
      <Component Id="3" PatternStyle="P" Side="Bottom" X="2.5" Y="1.5"><RefDes>B2</RefDes><Pads><Pad Id="1" NetId="40"/></Pads></Component>
    </Components>
    <Nets>
      <Net Id="30"><Name>TOP_TEST</Name><Traces><Trace Id="0" Connected1="Pad" Object1="0" SubObject1="1" Connected2="Pad" Object2="1" SubObject2="1"><Points><Point X="1.3" Y="1.5"/><Point X="1.7" Y="1.5" Lay="7" Width="0.1"/></Points></Trace></Traces></Net>
      <Net Id="40"><Name>BOTTOM_TEST</Name><Traces><Trace Id="0" Connected1="Pad" Object1="2" SubObject1="1" Connected2="Pad" Object2="3" SubObject2="1"><Points><Point X="1.3" Y="1.5"/><Point X="1.7" Y="1.5" Lay="3" Width="0.1"/></Points></Trace></Traces></Net>
    </Nets>
    <Ratlines><Ratline Id="0" Comp1="2" Pad1="1" Comp2="3" Pad2="1" X1="1.3" Y1="1.5" X2="1.7" Y2="1.5"/></Ratlines>
  </Board>
</Source>
'@
  [IO.File]::WriteAllText($target,$board)
  $targetHash=(Get-FileHash -LiteralPath $target).Hash
  $sourceLayers='<CopperLayers><Lay Id="20" Type="Signal"><Name>Top</Name></Lay><Lay Id="10" Type="Signal"><Name>Bottom</Name></Lay></CopperLayers>'
  $shapeXml='<Source Type="DipTrace-PCB" Units="mm"><Board>'+$sourceLayers+'<Shapes>'+
    '<Shape Type="Polygon" Layer="Signal/Plane" LayId="20">'+$outline+'</Shape>'+
    '<Shape Type="Polygon" Layer="3" LayId="10">'+$outline+'</Shape>'+
    '<Shape Type="Polygon" Layer="Bottom Assy" LayId="10">'+$outline+'</Shape>'+
    '</Shapes></Board></Source>'
  [IO.File]::WriteAllText($sourceShapes,$shapeXml)
  $shapeHash=(Get-FileHash -LiteralPath $sourceShapes).Hash
  $shapeOutput=Join-Path $directory 'imported shapes.dipxml'
  Invoke-TestBoard $shapeOutput @('-TargetPath',$target,'-SourcePath',$sourceShapes,'-Verbose')
  [xml]$shapes=Get-Content -LiteralPath $shapeOutput -Raw
  Assert-LayerAndNet $shapes '7:30,3:40'
  $engineLog=Get-ChildItem -LiteralPath $directory -Filter 'imported shapes.dipxml.*.log' | Get-Content -Raw
  if ($engineLog -notmatch 'Weighted evidence: BOTTOM_TEST[^\r\n]*rat=35;[^\r\n]*directTrace=10;' -or
      $engineLog -match 'WARNING weighted and legacy decisions differ') {throw 'Bottom-layer ratline and trace evidence was not applied.'}
  [xml]$noPours=$shapes.OuterXml
  $container=$noPours.SelectSingleNode('/Source/Board/CopperPours')
  [void]$container.ParentNode.RemoveChild($container)
  [xml]$original=$board
  if ($noPours.DocumentElement.OuterXml -cne $original.DocumentElement.OuterXml) {throw 'Import changed the destination PCB.'}

  $override=Join-Path $directory 'override.dipxml'
  Invoke-TestBoard $override @('-TargetPath',$target,'-SourcePath',$sourceShapes,'-TargetLayer','3')
  Assert-LayerAndNet ([xml](Get-Content -LiteralPath $override -Raw)) '3:40'

  [xml]$mixed=$board
  $mixed.SelectSingleNode('/Source/Board/Ratlines').RemoveAll()
  $mixed.SelectSingleNode('/Source/Board/Nets/Net[@Id="40"]/Traces/Trace/Points').InnerXml=(
    '<Point X="1.3" Y="1.5"/><Point X="1.4" Y="1.5" Lay="7" Width="0.1"/>'+
    '<Point X="1.6" Y="1.5" Lay="3" Width="0.1"/><Point X="1.7" Y="1.5" Lay="7" Width="0.1"/>'
  )
  $mixedTarget=Join-Path $directory 'mixed-layer route.dipxml'
  $mixed.Save($mixedTarget)
  $mixedOutput=Join-Path $directory 'mixed-layer result.dipxml'
  Invoke-TestBoard $mixedOutput @('-TargetPath',$mixedTarget,'-SourcePath',$sourceShapes,'-TargetLayer','3','-Verbose')
  Assert-LayerAndNet ([xml](Get-Content -LiteralPath $mixedOutput -Raw)) '3:40'
  $engineLog=Get-ChildItem -LiteralPath $directory -Filter 'mixed-layer result.dipxml.*.log' | Get-Content -Raw
  if ($engineLog -notmatch 'Weighted evidence: BOTTOM_TEST[^\r\n]*directTrace=0; copper=7;') {
    throw 'A mixed-layer trace received direct connectivity credit for its bottom fragment.'
  }

  $poursXml=$board.Replace('<CopperLayers><Lay Id="7" Type="Signal"><Name>Top</Name></Lay><Lay Id="3" Type="Signal"><Name>Bottom</Name></Lay></CopperLayers>',$sourceLayers)
  $poursXml=$poursXml.Replace('NetId="30"','NetId="0"').Replace('NetId="40"','NetId="1"').Replace('<Net Id="30"','<Net Id="0"').Replace('<Net Id="40"','<Net Id="1"')
  $poursXml=$poursXml.Replace('Lay="7"','Lay="20"').Replace('Lay="3"','Lay="10"')
  $poursXml=$poursXml.Replace('</Board>','<CopperPours><CopperPour Id="0" NetId="1" Lay="10" Priority="8">'+$outline+
    '</CopperPour><CopperPour Id="1" NetId="0" Lay="20" Priority="9">'+$outline+'</CopperPour></CopperPours></Board>')
  [IO.File]::WriteAllText($sourcePours,$poursXml)
  $poursHash=(Get-FileHash -LiteralPath $sourcePours).Hash
  $poursOutput=Join-Path $directory 'imported pours.dipxml'
  Invoke-TestBoard $poursOutput @('-TargetPath',$target,'-SourcePath',$sourcePours)
  Assert-LayerAndNet ([xml](Get-Content -LiteralPath $poursOutput -Raw)) '3:40,7:30'
  $engineLog=Get-ChildItem -LiteralPath $directory -Filter 'imported pours.dipxml.*.log' | Get-Content -Raw
  if ([regex]::Matches($engineLog,'verified source net membership').Count -ne 2) {throw 'Verified source net links were not carried across IDs.'}
  if ($engineLog -match 'Route evidence profile:') {throw 'Verified source assignments should not require route evidence.'}

  $unknownPadSide=Join-Path $directory 'unknown pad side.dipxml'
  [IO.File]::WriteAllText($unknownPadSide,$board.Replace('Side="Top" Style="S"','Side="Unknown" Style="S"'))
  $unknownPadSideOutput=Join-Path $directory 'unknown pad side result.dipxml'
  Invoke-TestBoard $unknownPadSideOutput @('-TargetPath',$unknownPadSide,'-SourcePath',$sourceShapes)
  Assert-LayerAndNet ([xml](Get-Content -LiteralPath $unknownPadSideOutput -Raw)) '7:-1,3:-1'

  $complete=Join-Path $directory 'complete.dipxml'
  $shapes.SelectSingleNode("${xpath}[@Lay='3']").SetAttribute('NetId','-1')
  $shapes.SelectSingleNode("${xpath}[@Lay='7']").SetAttribute('NetId','40')
  $packed=$shapes.CreateElement('CopperPourFillsZ')
  $packed.InnerText='synthetic-cache'
  [void]$shapes.SelectSingleNode('/Source/Board').AppendChild($packed)
  $shapes.Save($complete)
  $completeHash=(Get-FileHash -LiteralPath $complete).Hash
  $updatedPath=Join-Path $directory 'updated.dipxml'
  Invoke-TestBoard $updatedPath @('-UpdateExistingPours','-TargetPath',$complete,'-PriorityStart','200','-WriteReviewCsv')
  [xml]$updated=Get-Content -LiteralPath $updatedPath -Raw
  Assert-LayerAndNet $updated '7:40,3:40'
  if (@(Import-Csv -LiteralPath "$updatedPath.review.csv").Count -ne 0) {throw 'A pour with a valid stored net was flagged in the default update.'}
  if ($updated.SelectSingleNode('/Source/Board/CopperPourFillsZ')) {throw 'A stale packed fill cache survived.'}
  if ($updated.SelectNodes("${xpath}[@RegionsDone='N']").Count -ne 2) {throw 'Both faces must be scheduled for repour.'}
  $priorities=@($updated.SelectNodes($xpath) | ForEach-Object {$_.GetAttribute('Priority')})
  if (($priorities -join ',') -ne '200,201') {throw 'Both faces must receive sequential priorities.'}

  if ((Get-FileHash -LiteralPath $target).Hash -ne $targetHash -or (Get-FileHash -LiteralPath $sourceShapes).Hash -ne $shapeHash -or
      (Get-FileHash -LiteralPath $sourcePours).Hash -ne $poursHash -or (Get-FileHash -LiteralPath $complete).Hash -ne $completeHash) {
    throw 'A source PCB changed.'
  }
  Write-Host 'PASS: layer remapping, mirrored bottom pads, original net protection, two-layer update and cache invalidation'
} finally {
  Remove-Item -LiteralPath $directory -Recurse -Force
}

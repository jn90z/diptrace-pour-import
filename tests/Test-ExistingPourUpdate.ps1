#requires -Version 5.1
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest

$engine=Join-Path (Split-Path $PSScriptRoot -Parent) 'Merge-DipTracePours.ps1'
$verifier=Join-Path $PSScriptRoot 'Test-PriorityExport.ps1'
$engineHost=if ($PSVersionTable.PSEdition -eq 'Desktop') {'powershell.exe'} else {(Get-Process -Id $PID).Path}
$directory=Join-Path ([IO.Path]::GetTempPath()) ('pour-update-test-'+[guid]::NewGuid().ToString('N'))
[void](New-Item -ItemType Directory -Path $directory)
$xpath='/Source/Board/CopperPours/CopperPour'

function Invoke-ExistingUpdate([string]$Target,[string]$Output,[string[]]$Options) {
  & $engineHost -NoProfile -ExecutionPolicy Bypass -File $engine -UpdateExistingPours -TargetPath $Target -OutputPath $Output @Options
  if ($LASTEXITCODE -ne 0) {throw "Existing pour update failed: $Output"}
}

function Assert-OnlyPourSettingsChanged([xml]$Before,[xml]$After) {
  $beforeCopy=[xml]$Before.OuterXml
  $afterCopy=[xml]$After.OuterXml
  $previous=$beforeCopy.SelectNodes($xpath)
  $updated=$afterCopy.SelectNodes($xpath)
  if ($previous.Count -ne $updated.Count) {throw 'Copper pour count changed.'}
  foreach ($doc in @($beforeCopy,$afterCopy)) {
    foreach ($pour in $doc.SelectNodes($xpath)) {
      foreach ($attribute in @('Priority','NetId','Poured','RegionsDone')) {$pour.RemoveAttribute($attribute)}
      foreach ($fill in @($pour.SelectNodes('./Lines|./Polygons|./SpokeLine|./Regions'))) {[void]$pour.RemoveChild($fill)}
    }
  }
  if ($beforeCopy.DocumentElement.OuterXml -cne $afterCopy.DocumentElement.OuterXml) {
    throw 'Existing pour identity, geometry, settings or other PCB data was changed.'
  }
}

try {
  $inputPath=Join-Path $directory 'complete pcb.dipxml'
  $xml=@'
<Source Type="DipTrace-PCB" Units="mm">
  <Library>
    <PadStyle Name="S"><MainStack Shape="Rectangle" Width="0.2" Height="0.2"/></PadStyle>
    <Pattern PatternStyle="P"><Pads><Pad Id="1" Side="Top" Style="S" X="0" Y="0"/></Pads></Pattern>
  </Library>
  <Board>
    <Settings><Origin><X>1</X><Y>-2</Y></Origin></Settings>
    <CopperLayers><Lay Id="0"><Name>Top</Name></Lay><Lay Id="1"><Name>Bottom</Name></Lay></CopperLayers>
    <Components>
      <Component Id="0" PatternStyle="P" Side="Top" X="-3.2" Y="2"><RefDes>D1</RefDes><Pads><Pad Id="1" NetId="0"/></Pads></Component>
      <Component Id="1" PatternStyle="P" Side="Top" X="-2.8" Y="2"><RefDes>D2</RefDes><Pads><Pad Id="1" NetId="0"/></Pads></Component>
    </Components>
    <Nets><Net Id="0"><Name>INTENDED</Name></Net><Net Id="1"><Name>KEEP</Name></Net></Nets>
    <Ratlines><Ratline Id="0" Comp1="0" Pad1="1" Comp2="1" Pad2="1" X1="-3.2" Y1="2" X2="-2.8" Y2="2"/></Ratlines>
    <BoardOutline><Points><Point X="-10" Y="-10"/><Point X="10" Y="-10"/><Point X="10" Y="10"/><Point X="-10" Y="10"/></Points></BoardOutline>
    <CopperPours>
      <CopperPour Id="12" Lay="0" NetId="1" Priority="8" Poured="Y" RegionsDone="Y" Clearance="0.4">
        <Points><Point X="-4" Y="1"/><Point X="-2" Y="1"/><Point X="-2" Y="3"/><Point X="-4" Y="3"/></Points>
        <Polygons><Polygon/></Polygons>
      </CopperPour>
      <CopperPour Id="5" Lay="1" NetId="0" Priority="3" Poured="Y" RegionsDone="Y">
        <Points><Point X="3" Y="2"/><Point X="5" Y="2"/><Point X="5" Y="4"/><Point X="3" Y="4"/></Points>
        <Regions><Region/></Regions>
      </CopperPour>
      <CopperPour Id="21" Lay="0" NetId="1" Priority="9" Poured="Y" RegionsDone="Y">
        <Points><Point X="-2" Y="-8"/><Point X="0" Y="-8"/><Point X="0" Y="-6"/><Point X="-2" Y="-6"/></Points>
        <Lines><Line/></Lines>
      </CopperPour>
      <CopperPour Id="3" Lay="0" NetId="0" Priority="17" RegionsDone="N">
        <Points><Point X="1" Y="5"/><Point X="3" Y="5" Arc="Y"/><Point X="3" Y="7"/><Point X="1" Y="7"/></Points>
      </CopperPour>
    </CopperPours>
  </Board>
</Source>
'@
  [IO.File]::WriteAllText($inputPath,$xml)
  [xml]$original=$xml
  $inputHash=(Get-FileHash -LiteralPath $inputPath).Hash
  $referenceDoc=[xml]$xml
  $referencePours=$referenceDoc.SelectSingleNode('/Source/Board/CopperPours')
  [void]$referencePours.ParentNode.RemoveChild($referencePours)
  $referencePath=Join-Path $directory 'order-verifier-reference.dipxml'
  $referenceDoc.Save($referencePath)
  $originalPours=$original.SelectNodes($xpath)
  foreach ($direction in @('LeftToRight','RightToLeft','Clockwise','Counterclockwise','OutsideIn','InsideOut')) {
    $updatedPath=Join-Path $directory "$direction.dipxml"
    $center=if ($direction -eq 'Counterclockwise') {'Origin'} else {'Outline'}
    Invoke-ExistingUpdate $inputPath $updatedPath @('-DisableAutoAssignNet','-PriorityStart','200','-PriorityDirection',$direction,'-CircularCenter',$center,'-StartAngle','90','-RadialBands','3','-RadialRotation','Counterclockwise')
    [xml]$updated=Get-Content -LiteralPath $updatedPath -Raw
    Assert-OnlyPourSettingsChanged $original $updated
    $updatedPours=$updated.SelectNodes($xpath)
    for ($i=0;$i -lt $updatedPours.Count;$i++) {
      if ($updatedPours[$i].GetAttribute('NetId') -cne $originalPours[$i].GetAttribute('NetId')) {
        throw 'The priority-only operation changed an existing net.'
      }
      if ($updatedPours[$i].GetAttribute('Poured') -eq 'Y' -or $updatedPours[$i].SelectSingleNode('./Lines|./Polygons|./Regions')) {
        throw 'Priority changes left cached copper fills in the output.'
      }
    }
    & $verifier -OriginalPath $referencePath -MergedPath $updatedPath -PriorityStart 200 -PriorityDirection $direction -CircularCenter $center -StartAngle 90 -RadialBands 3 -RadialRotation Counterclockwise
  }

  foreach ($mode in @('NetOnly','Defaults')) {
    $updatedPath=Join-Path $directory "$mode.dipxml"
    $options=@('-WriteReviewCsv')
    if ($mode -eq 'NetOnly') {$options+=@('-DisableSequentialPriority','-ReplaceExistingNets')}
    Invoke-ExistingUpdate $inputPath $updatedPath $options
    [xml]$updated=Get-Content -LiteralPath $updatedPath -Raw
    Assert-OnlyPourSettingsChanged $original $updated
    $updatedPours=$updated.SelectNodes($xpath)
    $expectedTopNet=if ($mode -eq 'NetOnly') {'0'} else {'1'}
    if ($updatedPours[0].GetAttribute('NetId') -ne $expectedTopNet -or $updatedPours[1].GetAttribute('NetId') -ne '0' -or
        $updatedPours[2].GetAttribute('NetId') -ne '1' -or $updatedPours[3].GetAttribute('NetId') -ne '0') {
      throw 'Clear, unresolved, unsupported or non-top net handling was incorrect.'
    }
    if ($updatedPours[0].HasAttribute('Poured') -or $updatedPours[0].GetAttribute('RegionsDone') -ne 'N' -or
        $updatedPours[2].GetAttribute('Poured') -eq 'Y') {throw 'Affected top-layer fills were not invalidated.'}
    $review=@(Import-Csv -LiteralPath "$updatedPath.review.csv")
    $expectedReview=if ($mode -eq 'NetOnly') {'5,21,3'} else {''}
    $reviewIds=($review | ForEach-Object {$_.PourId}) -join ','
    if ($reviewIds -ne $expectedReview -or @($review | Where-Object Reason -notmatch 'retained').Count -ne 0) {
      throw 'Review output did not match the pours eligible for net assignment.'
    }
    if ($mode -eq 'NetOnly') {
      if ($updatedPours[1].OuterXml -cne $originalPours[1].OuterXml) {throw 'The untouched bottom pour changed.'}
      if (($updatedPours | ForEach-Object {$_.GetAttribute('Priority')}) -join ',' -ne '8,3,9,17') {throw 'Net-only changed priorities.'}
    } else {
      & $verifier -OriginalPath $referencePath -MergedPath $updatedPath
    }
  }

  $preview=Join-Path $directory 'preview.dipxml'
  Invoke-ExistingUpdate $inputPath $preview @('-AnalyzeOnly','-PriorityStart','300')
  if (Test-Path -LiteralPath $preview) {throw 'Analyze Only published an output.'}
  $diagnostic=Get-ChildItem -LiteralPath $directory -Filter 'preview.dipxml.*.log' | Get-Content -Raw
  if ($diagnostic -notmatch 'prioritiesChanged=4; netsChanged=0' -or $diagnostic -notmatch 'ANALYSIS COMPLETE') {
    throw 'Analyze Only did not report the planned priority and net updates.'
  }

  $invalid=Join-Path $directory 'invalid.dipxml'
  $previousPreference=$ErrorActionPreference
  try {
    $ErrorActionPreference='Continue'
    & $engineHost -NoProfile -ExecutionPolicy Bypass -File $engine -UpdateExistingPours -TargetPath $inputPath -OutputPath $invalid -DisableSequentialPriority -DisableAutoAssignNet 2>&1 | Out-Null
    $invalidExit=$LASTEXITCODE
    & $engineHost -NoProfile -ExecutionPolicy Bypass -File $engine -UpdateExistingPours -TargetPath $inputPath -OutputPath $inputPath 2>&1 | Out-Null
    $overwriteExit=$LASTEXITCODE
  } finally {$ErrorActionPreference=$previousPreference}
  if ($invalidExit -eq 0 -or $overwriteExit -eq 0 -or (Test-Path -LiteralPath $invalid) -or
      (Get-FileHash -LiteralPath $inputPath).Hash -ne $inputHash) {throw 'Update failed to protect the original file.'}
  Write-Host 'PASS: update existing pours, six priority modes, optional nets, preview and preservation'
} finally {
  Remove-Item -LiteralPath $directory -Recurse -Force
}

# The final native calls deliberately fail. Report this test script's own result.
exit 0

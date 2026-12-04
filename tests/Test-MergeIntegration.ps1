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
} finally {Remove-Item -LiteralPath $dir -Recurse -Force}

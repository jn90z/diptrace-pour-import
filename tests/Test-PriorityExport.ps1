#requires -Version 5.1
<#
.SYNOPSIS
    Independently verify exported copper pour priorities and original XML preservation.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$OriginalPath,
    [Parameter(Mandatory=$true)][string]$MergedPath,
    [ValidateRange(0,2147483647)][int]$PriorityStart=100,
    [ValidateSet('LeftToRight','RightToLeft','Clockwise','Counterclockwise','OutsideIn','InsideOut')][string]$PriorityDirection='LeftToRight'
)
$ErrorActionPreference='Stop'
function Read-BoardXml([string]$Path) {
    $settings=New-Object System.Xml.XmlReaderSettings
    $settings.DtdProcessing=[System.Xml.DtdProcessing]::Prohibit
    $reader=[System.Xml.XmlReader]::Create($Path,$settings)
    try {
        $doc=New-Object System.Xml.XmlDocument
        $doc.PreserveWhitespace=$false
        $doc.Load($reader)
        return ,$doc
    } finally {$reader.Dispose()}
}
$original=Read-BoardXml $OriginalPath
$merged=Read-BoardXml $MergedPath
$xpath='/Source/Board/CopperPours/CopperPour'
$old=@($original.SelectNodes($xpath))
$all=@($merged.SelectNodes($xpath))
if ($all.Count -le $old.Count) {throw 'No new pours'}
for ($i=0;$i -lt $old.Count;$i++) {
    if ($old[$i].OuterXml -cne $all[$i].OuterXml) {throw "Existing pour $i changed"}
}
$culture=[Globalization.CultureInfo]::InvariantCulture
$seen=New-Object 'System.Collections.Generic.HashSet[int]'
$records=@(for ($i=$old.Count;$i -lt $all.Count;$i++) {
    $node=$all[$i]
    $value=[int]::Parse($node.GetAttribute('Priority'),$culture)
    if ($value -lt $PriorityStart -or [long]$value -ge ([long]$PriorityStart+$all.Count-$old.Count) -or !$seen.Add($value)) {throw "Invalid priority $value"}
    $points=@($node.SelectNodes('./Points/Point'))
    $x=$points | ForEach-Object {[double]::Parse($_.GetAttribute('X'),$culture)} | Measure-Object -Minimum -Maximum
    $y=$points | ForEach-Object {[double]::Parse($_.GetAttribute('Y'),$culture)} | Measure-Object -Minimum -Maximum
    [pscustomobject]@{Priority=$value;X=($x.Minimum+$x.Maximum)/2;Y=($y.Minimum+$y.Maximum)/2;Index=$i}
})
if ($PriorityDirection -in @('LeftToRight','RightToLeft')) {
    $ordered=@($records | Sort-Object @{Expression='X';Descending=($PriorityDirection -eq 'RightToLeft')},Y,Index)
    for ($i=0;$i -lt $ordered.Count;$i++) {
        if ($ordered[$i].Priority -ne ([long]$PriorityStart+$i)) {throw "Spatial priority order mismatch at index $i"}
    }
}
# Remove only appended nodes before comparing the complete original document.
for ($i=$all.Count-1;$i -ge $old.Count;$i--) {[void]$all[$i].ParentNode.RemoveChild($all[$i])}
if (!$original.SelectSingleNode('/Source/Board/CopperPours')) {
    $container=$merged.SelectSingleNode('/Source/Board/CopperPours')
    if ($container -and !$container.HasChildNodes) {[void]$container.ParentNode.RemoveChild($container)}
}
if ($original.DocumentElement.OuterXml -cne $merged.DocumentElement.OuterXml) {throw 'Original board XML changed'}
Write-Host "PASS: original XML preserved; $($records.Count) unique sequential priorities; direction=$PriorityDirection"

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
    [ValidateSet('LeftToRight','RightToLeft','Clockwise','Counterclockwise','OutsideIn','InsideOut')][string]$PriorityDirection='LeftToRight',
    [ValidateSet('Outline','Origin')][string]$CircularCenter='Outline',
    [double]$StartAngle=0,
    [ValidateSet('Clockwise','Counterclockwise')][string]$RadialRotation='Clockwise',
    [ValidateRange(1,100)][int]$RadialBands=5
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
} else {
    $outline=@($original.SelectNodes('/Source/Board/BoardOutline/Points/Point'))
    $radius=0.0
    if ($outline.Count -gt 2) {
        $bx=$outline | ForEach-Object {[double]::Parse($_.GetAttribute('X'),$culture)} | Measure-Object -Minimum -Maximum
        $by=$outline | ForEach-Object {[double]::Parse($_.GetAttribute('Y'),$culture)} | Measure-Object -Minimum -Maximum
        $cx=($bx.Minimum+$bx.Maximum)/2
        $cy=($by.Minimum+$by.Maximum)/2
        $radius=[Math]::Max($bx.Maximum-$bx.Minimum,$by.Maximum-$by.Minimum)/2
    } elseif ($CircularCenter -eq 'Outline') {throw 'Missing outline for circular priority verification'}
    if ($CircularCenter -eq 'Origin') {
        $origin=$original.SelectSingleNode('/Source/Board/Settings/Origin')
        if (!$origin) {throw 'Missing origin for circular priority verification'}
        $cx=[double]::Parse([string]$origin.X,$culture)
        $cy=[double]::Parse([string]$origin.Y,$culture)
    }
    foreach ($record in $records) {
        $dx=$record.X-$cx
        $dy=$record.Y-$cy
        $angle=([Math]::Atan2($dx,$dy)*180/[Math]::PI+360)%360
        $angle=($angle-$StartAngle+360)%360
        if ($PriorityDirection -eq 'Counterclockwise' -or ($PriorityDirection -in @('OutsideIn','InsideOut') -and $RadialRotation -eq 'Counterclockwise')) {$angle=(360-$angle)%360}
        $record | Add-Member -NotePropertyName Angle -NotePropertyValue $angle
        $record | Add-Member -NotePropertyName Radius -NotePropertyValue ([Math]::Sqrt($dx*$dx+$dy*$dy))
    }
    if ($PriorityDirection -in @('Clockwise','Counterclockwise')) {
        $ordered=@($records | Sort-Object Angle,Radius,Index)
    } else {
        if ($radius -le 0) {$radius=($records | Measure-Object Radius -Maximum).Maximum}
        $width=if ($radius -gt 0) {$radius/$RadialBands} else {1.0}
        foreach ($record in $records) {
            $record | Add-Member -NotePropertyName Band -NotePropertyValue ([int][Math]::Min($RadialBands-1,[Math]::Floor($record.Radius/$width)))
        }
        $ordered=@($records | Sort-Object @{Expression='Band';Descending=($PriorityDirection -eq 'OutsideIn')},Angle,Radius,Index)
    }
}
for ($i=0;$i -lt $ordered.Count;$i++) {
    if ($ordered[$i].Priority -ne ([long]$PriorityStart+$i)) {throw "Spatial priority order mismatch at index $i"}
}
# Remove only appended nodes before comparing the complete original document.
for ($i=$all.Count-1;$i -ge $old.Count;$i--) {[void]$all[$i].ParentNode.RemoveChild($all[$i])}
if (!$original.SelectSingleNode('/Source/Board/CopperPours')) {
    $container=$merged.SelectSingleNode('/Source/Board/CopperPours')
    if ($container -and !$container.HasChildNodes) {[void]$container.ParentNode.RemoveChild($container)}
}
if ($original.DocumentElement.OuterXml -cne $merged.DocumentElement.OuterXml) {throw 'Original board XML changed'}
Write-Host "PASS: original XML preserved; $($records.Count) unique sequential priorities; direction=$PriorityDirection"

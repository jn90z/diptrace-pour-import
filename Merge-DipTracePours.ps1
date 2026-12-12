#requires -Version 5.1
<#
.SYNOPSIS
    Import copper pours or update the pours already present in a PCB XML.
.DESCRIPTION
    Validate inputs, collect destination evidence, append new pours, assign
    optional nets and priorities, and verify exported XML integrity.
.PARAMETER TargetPath
    Complete destination PCB XML.
.PARAMETER SourcePath
    Source PCB XML containing shapes or pours.
.PARAMETER UpdateExistingPours
    Update the existing pours in TargetPath without a separate source. Sequential
    priority and automatic net assignment are enabled by default.
.PARAMETER OutputPath
    New output filename; existing files are rejected.
.PARAMETER AutoAssignNet
    Enable conservative net inference on the outer copper layers (default on).
.PARAMETER ReplaceExistingNets
    In update mode, let clear inference replace a valid existing net.
.PARAMETER ListPadOptions
    Read the destination PCB and list the pad options available for import preferences.
.PARAMETER PadOptionsPath
    Write the pad options as UTF-8 JSON to a new file. Omit to print JSON.
.PARAMETER PadPreferencesPath
    Apply optional pad preferences from a JSON array of Key and Weight entries
    during import. Weights are 10 (Favor) or 20 (Strong).
.PARAMETER TargetLayer
    Override the destination layer for converted source shapes. By default
    the importer uses each shape's declared copper layer, or Top if omitted.
.PARAMETER SequentialPriority
    Assign sequential priorities to the pours in the selected operation (default on).
.PARAMETER CircularCenter
    Use destination outline point bounds or the displayed DipTrace origin.
.PARAMETER AnalyzeOnly
    Report planned changes without exporting PCB XML (default off).
.EXAMPLE
    .\Merge-DipTracePours.ps1 -TargetPath board.dipxml -SourcePath shapes.dipxml -OutputPath merged.dipxml -AutoAssignNet
.EXAMPLE
    .\Merge-DipTracePours.ps1 -UpdateExistingPours -TargetPath board.dipxml -OutputPath reordered.dipxml -PriorityDirection Clockwise
.NOTES
    Windows PowerShell 5.1. Verify nets, thermal settings and DRC in DipTrace.
#>

[CmdletBinding(DefaultParameterSetName='Import')]
param(
  [Parameter(Mandatory)][string]$TargetPath,
  [Parameter(Mandatory,ParameterSetName='Import')][string]$SourcePath,
  [Parameter(ParameterSetName='Import')][string]$DxfLayer,
  [Parameter(ParameterSetName='Import')][ValidateSet(0,1,2,4,5,6,8,9,13)][int]$DxfUnits=0,
  [Parameter(ParameterSetName='Import')][ValidateSet('Top','Bottom')][string]$DxfSide='Top',
  [Parameter(ParameterSetName='Import')][Parameter(ParameterSetName='Update')][Alias('DxfWorkers')][ValidateRange(0,16)][int]$MaxThreads=0,
  [Parameter(ParameterSetName='Import')][switch]$DisableDxfRepair,
  [Parameter(ParameterSetName='Import')][switch]$AllowDxfBoundaryIntersections,
  [Parameter(Mandatory,ParameterSetName='Import')][Parameter(Mandatory,ParameterSetName='Update')][string]$OutputPath,
  [Parameter(Mandatory,ParameterSetName='ListPads')][switch]$ListPadOptions,
  [Parameter(ParameterSetName='ListPads')][string]$PadOptionsPath,
  [Parameter(ParameterSetName='Import')][string]$PadPreferencesPath,
  [Parameter(ParameterSetName='Import')][ValidateSet('Auto','Pours','Shapes')][string]$SourceMode = 'Auto',
  [Parameter(ParameterSetName='Import')][ValidateSet('Skip','Allow')][string]$DuplicateMode = 'Skip',
  [Parameter(ParameterSetName='Import')][int]$TargetLayer = 0,
  [Parameter(ParameterSetName='Import')][double]$Clearance = 0.020,
  [Parameter(ParameterSetName='Import')][double]$BoardClearance = 0.33,
  [Parameter(ParameterSetName='Import')][double]$LineWidth = 0.013,
  [Parameter(ParameterSetName='Import')][double]$LineSpacing = 0.030,
  [Parameter(ParameterSetName='Import')][double]$MinimumArea = 0,
  [Parameter(ParameterSetName='Import')][double]$SpokeWidth = 0.013,
  [Parameter(ParameterSetName='Import')][int]$Priority = 0,
  [switch]$SequentialPriority,
  [switch]$DisableSequentialPriority,
  [ValidateRange(0,2147483647)][int]$PriorityStart = 100,
  [ValidateRange(1,2147483647)][int]$PriorityIncrement=1,
  [ValidateSet('LeftToRight','RightToLeft','Clockwise','Counterclockwise','OutsideIn','InsideOut')][string]$PriorityDirection = 'LeftToRight',
  [ValidateSet('Outline','Origin','Custom')][string]$CircularCenter='Outline',
  [double]$PriorityCenterX=0,
  [double]$PriorityCenterY=0,
  [ValidateRange(0,1e9)][double]$RadialSpacing=0,
  [ValidateRange(0,360)][double]$AngularStep=0,
  [ValidateRange(0,360)][double]$PrioritySweep=360,
  [ValidateRange(-1,1e9)][double]$ReferenceRadius=-1,
  [ValidateRange(0,1e9)][double]$ReferenceRadiusTolerance=0.01,
  [ValidateSet('Clockwise','Counterclockwise')][string]$RadialRotation='Clockwise',
  [ValidateRange(-360,360)][double]$StartAngle=0,
  [ValidateSet('Clock','Cartesian')][string]$PriorityAngleConvention='Clock',
  [ValidateRange(1,100)][int]$RadialBands=5,
  [ValidateRange(0,1e9)][double]$RadialRingTolerance=0,
  [Parameter(ParameterSetName='Import')][ValidateSet('Preserve','Origins','Manual')][string]$CoordinateAlignment='Preserve',
  [Parameter(ParameterSetName='Import')][double]$OffsetX=0,
  [Parameter(ParameterSetName='Import')][double]$OffsetY=0,
  [Parameter(ParameterSetName='Import')][double]$GeometryScale=1,
  [Parameter(ParameterSetName='Import')][switch]$AllowUnsafeAlignment,
  [Parameter(ParameterSetName='Import')][switch]$AllowUnitConversion,
  [switch]$AnalyzeOnly,
  [string]$PriorityPreviewPath,
  [string]$PriorityArrangementPath,
  [switch]$WriteReviewCsv,
  [Parameter(ParameterSetName='Import')][ValidateSet('inch','mm','mil','target')][string]$SettingsUnits='inch',
  [switch]$AutoAssignNet,
  [switch]$DisableAutoAssignNet,
  [Parameter(Mandatory,ParameterSetName='Update')][switch]$UpdateExistingPours,
  [Parameter(ParameterSetName='Update')][switch]$ReplaceExistingNets
)
$updating=$PSCmdlet.ParameterSetName -eq 'Update'
if ($PrioritySweep -lt 360 -or $ReferenceRadius -ge 0) {
  if (-not $updating) {throw 'Priority range filtering is supported only for existing-pour updates.'}
  if ($PriorityDirection -in @('LeftToRight','RightToLeft')) {throw 'Priority range filtering requires a polar ordering mode.'}
}
if ($updating -and -not $UpdateExistingPours) {throw 'Enable UpdateExistingPours to update this PCB.'}
# Preserve default-on behavior, including explicit -AutoAssignNet:$false.
if (-not $PSBoundParameters.ContainsKey('AutoAssignNet')) {$AutoAssignNet = [switch]$true}
if (-not $PSBoundParameters.ContainsKey('SequentialPriority')) {$SequentialPriority = [switch]$true}
if ($DisableAutoAssignNet) {$AutoAssignNet = $false}
if ($DisableSequentialPriority) {$SequentialPriority = $false}
if ($PriorityArrangementPath -and -not $SequentialPriority) {throw 'PriorityArrangementPath requires sequential priorities.'}
if ($PriorityPreviewPath -and (-not $AnalyzeOnly -or -not $SequentialPriority)) {throw 'PriorityPreviewPath requires AnalyzeOnly and sequential priorities.'}
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$culture = [System.Globalization.CultureInfo]::InvariantCulture
<#
.SYNOPSIS
    Load a complete PCB XML document with DTD processing disabled. Dispose the reader even when parsing fails.
#>
function Read-DipXml([string]$Path) {
  if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "File not found: $Path" }
  $settings = New-Object System.Xml.XmlReaderSettings
  $settings.DtdProcessing = [System.Xml.DtdProcessing]::Prohibit
  $settings.XmlResolver = $null
  $reader = [System.Xml.XmlReader]::Create((Resolve-Path -LiteralPath $Path).ProviderPath, $settings)
  try {
    $doc = New-Object System.Xml.XmlDocument
    $doc.XmlResolver = $null
    $doc.PreserveWhitespace = $true
    $doc.Load($reader)
  } finally { $reader.Dispose() }
  if ($doc.DocumentElement.LocalName -ne 'Source' -or $doc.DocumentElement.GetAttribute('Type') -ne 'DipTrace-PCB') { throw "Not a DipTrace PCB XML document: $Path" }
  if ($null -eq $doc.SelectSingleNode('/Source/Board')) { throw "Missing /Source/Board: $Path" }
  return $doc
}
<#
.SYNOPSIS
    Read a trimmed label from an optional XML child element.
#>
function Get-PadOptionText([System.Xml.XmlElement]$Element,[string]$Path) {
  $child=$Element.SelectSingleNode($Path)
  if ($child) {return $child.InnerText.Trim()}
  return ''
}
<#
.SYNOPSIS
    Group connected placed pads by part, value, footprint and displayed pad identity.
.DESCRIPTION
    Resolve placed Pad Id against the footprint, then read the separate Number
    and Note fields. Names, numbers and notes are display data. Only PadKeys use
    internal IDs to join the selected option to geometry evidence.
#>
function Get-PadOptionCatalog([System.Xml.XmlDocument]$Document) {
  $patterns=@{}
  foreach ($pattern in $Document.SelectNodes('/Source/Library//Pattern[@PatternStyle]')) {
    $pads=@{}
    foreach ($pad in $pattern.SelectNodes('./Pads/Pad')) {$pads[$pad.GetAttribute('Id')]=$pad}
    $patterns[$pattern.GetAttribute('PatternStyle')]=[pscustomobject]@{Name=(Get-PadOptionText $pattern './Name');Pads=$pads}
  }
  $netIds=@{}
  foreach ($net in $Document.SelectNodes('/Source/Board/Nets/Net')) {
    $id=$net.GetAttribute('Id')
    if ($id -and $id -ne '-1') {$netIds[$id]=$true}
  }
  $options=New-Object 'System.Collections.Generic.Dictionary[string,object]' ([StringComparer]::Ordinal)
  foreach ($component in $Document.SelectNodes('/Source/Board/Components/Component[@Side="Top" or @Side="Bottom"]')) {
    $style=$component.GetAttribute('PatternStyle')
    if (-not $patterns.ContainsKey($style)) {continue}
    $pattern=$patterns[$style]
    $part=Get-PadOptionText $component './Name'
    $value=Get-PadOptionText $component './Value'
    $refDes=Get-PadOptionText $component './RefDes'
    $footprint=if ($pattern.Name) {$pattern.Name} else {$style}
    foreach ($placed in $component.SelectNodes('./Pads/Pad')) {
      $id=$placed.GetAttribute('Id')
      if (-not $pattern.Pads.ContainsKey($id) -or -not $netIds.ContainsKey($placed.GetAttribute('NetId')) -or
          $placed.SelectSingleNode('./BlockLayers | ./BlindLayers')) {continue}
      $pad=$pattern.Pads[$id]
      $number=Get-PadOptionText $pad './Number'
      $note=Get-PadOptionText $pad './Note'
      if (-not $note) {$note=Get-PadOptionText $pad './Name'}
      # Keep fallback identities distinct from displayed numbers that happen to equal an ID.
      $identity=if ($number) {$number} else {$id}
      $key=ConvertTo-Json -Compress -InputObject @($part,$value,$footprint,[bool]$number,$identity,$note)
      if (-not $options.ContainsKey($key)) {
        $options[$key]=[pscustomobject]@{Key=$key;Part=$part;Value=$value;Footprint=$footprint;
          Pad=$(if ($number) {$number} else {"ID $id"});Label=$note;Example=$refDes;
          PadKeys=(New-Object 'System.Collections.Generic.List[string]')}
      }
      $options[$key].PadKeys.Add($component.GetAttribute('Id')+':'+$id)
    }
  }
  return $options
}
<#
.SYNOPSIS
    Read selected options and map their bounded weights to placed pad identities.
.DESCRIPTION
    Reject unknown or repeated option keys before processing any pour. The keys
    include the part and displayed pad identity so row ordering cannot misapply a selection.
#>
function Read-PadPreferenceWeightMap([string]$Path,[System.Xml.XmlDocument]$Document) {
  $json=[IO.File]::ReadAllText([IO.Path]::GetFullPath($Path)).Trim()
  if (-not $json.StartsWith('[') -or -not $json.EndsWith(']')) {throw 'Pad preferences must be a JSON array.'}
  $selected=ConvertFrom-Json -InputObject $json -ErrorAction Stop
  $catalog=Get-PadOptionCatalog $Document
  $seen=New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::Ordinal)
  $weights=@{}
  foreach ($entry in $selected) {
    if ($null -eq $entry -or -not $entry.PSObject.Properties['Key'] -or -not $entry.PSObject.Properties['Weight'] -or
        $entry.Key -isnot [string] -or $entry.Weight -isnot [ValueType] -or $entry.Weight -is [bool] -or
        $entry.Weight -notin @(10,20) -or -not $catalog.ContainsKey($entry.Key) -or -not $seen.Add($entry.Key)) {
      throw 'Invalid or outdated pad preference. Load the destination PCB and select its pads again.'
    }
    foreach ($padKey in $catalog[$entry.Key].PadKeys) {$weights[$padKey]=[int]$entry.Weight}
  }
  return $weights
}

if ($PSCmdlet.ParameterSetName -eq 'ListPads') {
  if (-not $ListPadOptions) {throw 'Enable ListPadOptions to list the destination pads.'}
  $catalog=Get-PadOptionCatalog (Read-DipXml $TargetPath)
  $rows=@($catalog.Values | Sort-Object Part,Value,Footprint,Pad,Label | Select-Object Key,Part,Value,Footprint,Pad,Label,Example)
  $json=ConvertTo-Json -InputObject $rows -Compress
  if (-not $PadOptionsPath) {Write-Output $json;return}
  $stream=[IO.File]::Open([IO.Path]::GetFullPath($PadOptionsPath),[IO.FileMode]::CreateNew,[IO.FileAccess]::Write)
  try {
    $bytes=[Text.Encoding]::UTF8.GetBytes($json)
    $stream.Write($bytes,0,$bytes.Length)
  } finally {$stream.Dispose()}
  return
}
<#
.SYNOPSIS
    Normalize the document unit identifier; reject unsupported units.
#>
function Get-DocumentUnit([System.Xml.XmlDocument]$Doc) {
  $u = $Doc.DocumentElement.GetAttribute('Units').ToLowerInvariant()
  if ($u -eq 'in') { $u = 'inch' }
  if ($u -notin @('mm','inch','mil')) { throw "Unsupported or missing Units='$u'" }
  return $u
}
<#
.SYNOPSIS
    Return the multiplier for converting coordinates from source units to destination units.
#>
function Get-Factor([string]$From,[string]$To) {
  $mm = @{mm=1.0; inch=25.4; mil=0.0254}
  return $mm[$From] / $mm[$To]
}
<#
.SYNOPSIS
    Read copper layer IDs, names and the two physical outside faces.
.DESCRIPTION
    Prefer explicit face names. For legacy tables, infer Top from ID 0 or the
    first layer other than a named Bottom. Infer Bottom only for a two-layer stack.
.OUTPUTS
    Layer metadata keyed by ID, plus Top, Bottom and the known outer layer IDs.
#>
function Get-CopperLayerTable([System.Xml.XmlDocument]$Doc) {
  $nodes=@($Doc.SelectNodes('/Source/Board/CopperLayers/Lay'))
  $byId=@{}
  $top=$null; $bottom=$null
  foreach ($node in $nodes) {
    $id=$node.GetAttribute('Id')
    $nameNode=$node.SelectSingleNode('./Name')
    $name=if ($nameNode) {$nameNode.InnerText.Trim()} else {''}
    if ($byId.ContainsKey($id)) {throw "Duplicate copper layer ID: $id"}
    $byId[$id]=[pscustomobject]@{Name=$name;Type=$node.GetAttribute('Type')}
    if ($name -eq 'Top') {
      if ($null -ne $top) {throw 'Multiple copper layers are named Top.'}
      $top=$id
    } elseif ($name -eq 'Bottom') {
      if ($null -ne $bottom) {throw 'Multiple copper layers are named Bottom.'}
      $bottom=$id
    }
  }
  if ($null -eq $top) {
    if ($bottom -ne '0' -and $byId.ContainsKey('0')) {$top='0'}
    else {
      foreach ($node in $nodes) {
        $id=$node.GetAttribute('Id')
        if ($id -ne $bottom) {$top=$id;break}
      }
    }
  }
  if ($null -eq $bottom -and $nodes.Count -eq 2) {
    foreach ($id in $byId.Keys) {if ($id -ne $top) {$bottom=$id}}
  }
  $outer=@($top,$bottom | Where-Object {$null -ne $_} | Select-Object -Unique)
  return [pscustomobject]@{ById=$byId;Top=$top;Bottom=$bottom;Outer=$outer}
}
<#
.SYNOPSIS
    Map source copper layers to destination layers by physical face or declared name.
.DESCRIPTION
    A known outer face requires the same destination face. Inner layers match by
    unique name, or by ID when both source and destination layers have no outer
    face and the source has no name. A plane cannot map to a signal layer.
.NOTES
    Tableless sources and legacy sources with one unnamed nonzero layer can use
    matching destination IDs. Unmapped layers are rejected when resolving a pour.
#>
function Get-CopperLayerMap($SourceLayers,$TargetLayers) {
  $map=@{}
  if ($SourceLayers.ById.Count -eq 0) {
    foreach ($id in $TargetLayers.ById.Keys) {$map[$id]=$id}
    return $map
  }
  foreach ($id in $SourceLayers.ById.Keys) {
    $sourceLayer=$SourceLayers.ById[$id]
    $destinationId=$null
    if ($SourceLayers.ById.Count -eq 1 -and -not $sourceLayer.Name -and $id -ne '0' -and $TargetLayers.ById.ContainsKey($id)) {
      $destinationId=$id
    } elseif ($id -eq $SourceLayers.Top) {$destinationId=$TargetLayers.Top}
    elseif ($id -eq $SourceLayers.Bottom) {$destinationId=$TargetLayers.Bottom}
    elseif ($sourceLayer.Name) {
      $matchingLayerIds=@($TargetLayers.ById.Keys | Where-Object {$_ -notin $TargetLayers.Outer -and $TargetLayers.ById[$_].Name -eq $sourceLayer.Name})
      if ($matchingLayerIds.Count -eq 1) {$destinationId=$matchingLayerIds[0]}
    } elseif ($TargetLayers.ById.ContainsKey($id) -and $id -notin $TargetLayers.Outer) {
      $destinationId=$id
    }
    if ($null -ne $destinationId) {
      $sourceIsPlane=$sourceLayer.Type -in @('Plane','1')
      $targetType=$TargetLayers.ById[$destinationId].Type
      $targetIsPlane=$targetType -in @('Plane','1')
      if (-not $sourceLayer.Type -or -not $targetType -or $sourceIsPlane -eq $targetIsPlane) {$map[$id]=$destinationId}
    }
  }
  return $map
}
<#
.SYNOPSIS
    Resolve the destination layer of a source pour or a signal-plane shape.
.DESCRIPTION
    Native pours store Lay. Shapes store LayId and default to destination Top
    when untagged. A shape override is required for an all-layer shape.
#>
function Resolve-PourLayer([System.Xml.XmlElement]$Item,[string]$Mode,$LayerMap,[string]$DefaultLayer,[string]$ShapeOverride) {
  if ($Mode -eq 'Shapes') {
    if ($ShapeOverride -ne '') {return $ShapeOverride}
    if ($Item.GetAttribute('AllLayers') -eq 'Y') {throw 'An all-layer shape needs an explicit destination layer.'}
    $sourceId=$Item.GetAttribute('LayId')
    if ($sourceId -eq '') {return $DefaultLayer}
  } else {$sourceId=$Item.GetAttribute('Lay')}
  if (-not $LayerMap.ContainsKey($sourceId)) {throw "Source copper layer '$sourceId' has no compatible destination layer."}
  return $LayerMap[$sourceId]
}
<#
.SYNOPSIS
    Identify declared net names and their placed component-pad membership.
.NOTES
    Use placed pad NetId as the authority. Exclude unnamed and duplicate net
    names, and reject ambiguous component references for an affected net.
#>
function Get-BoardNetMembership([System.Xml.XmlDocument]$Document) {
  $names=@{}
  $nets=@{}
  foreach ($net in $Document.SelectNodes('/Source/Board/Nets/Net')) {
    $nameNode=$net.SelectSingleNode('./Name')
    if (-not $nameNode -or [string]::IsNullOrWhiteSpace($nameNode.InnerText)) {continue}
    $name=$nameNode.InnerText
    $id=$net.GetAttribute('Id')
    if ($id -eq '' -or $id -eq '-1') {continue}
    $entry=[pscustomobject]@{Id=$id;Valid=$true;Pads=(New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::Ordinal))}
    if ($names.ContainsKey($name)) {$entry.Valid=$false; $names[$name].Valid=$false}
    if ($nets.ContainsKey($id)) {$entry.Valid=$false; $nets[$id].Valid=$false}
    $names[$name]=$entry
    $nets[$id]=$entry
  }
  $components=@($Document.SelectNodes('/Source/Board/Components/Component[@Side="Top" or @Side="Bottom"]'))
  $counts=@{}
  foreach ($component in $components) {
    $ref=$component.SelectSingleNode('./RefDes')
    if ($ref -and $ref.InnerText) {$counts[$ref.InnerText]=1+[int]$counts[$ref.InnerText]}
  }
  foreach ($component in $components) {
    $ref=$component.SelectSingleNode('./RefDes')
    foreach ($pad in $component.SelectNodes('./Pads/Pad')) {
      $id=$pad.GetAttribute('NetId')
      if (-not $nets.ContainsKey($id)) {continue}
      $padId=$pad.GetAttribute('Id')
      if (-not $ref -or -not $ref.InnerText -or $counts[$ref.InnerText] -ne 1 -or -not $padId -or
          -not $nets[$id].Pads.Add($ref.InnerText+[char]31+$padId)) {$nets[$id].Valid=$false}
    }
  }
  return $names
}
<#
.SYNOPSIS
    Translate a source net only when name and placed pad membership agree.
.OUTPUTS
    Hashtable keyed by source net ID, with the destination net ID and name.
    Nets with no placed pad membership are left for geometric inference.
#>
function Get-VerifiedSourceNetMap([System.Xml.XmlDocument]$Source,[System.Xml.XmlDocument]$Target) {
  $sourceNets=Get-BoardNetMembership $Source
  $verified=@{}
  if ($sourceNets.Count -eq 0) {return $verified}
  $targetNets=Get-BoardNetMembership $Target
  foreach ($name in $sourceNets.Keys) {
    if (-not $targetNets.ContainsKey($name)) {continue}
    $from=$sourceNets[$name]
    $to=$targetNets[$name]
    if ($from.Valid -and $to.Valid -and $from.Pads.Count -gt 0 -and $from.Pads.SetEquals($to.Pads)) {
      $verified[$from.Id]=[pscustomobject]@{Id=$to.Id;Name=$name}
    }
  }
  return $verified
}
<#
.SYNOPSIS
    Serialize a double using invariant culture and round-trip precision.
#>
function Num([double]$n) { return $n.ToString('G17',$culture) }

<#
.SYNOPSIS
    Resolve the incoming geometry transform without modifying either XML document.
.DESCRIPTION
    Normalize declared units, scale about the source origin, then add the
    selected origin translation and manual offsets. Preflight and conversion
    must consume the same result to avoid divergent geometry.
.PARAMETER source
    Source PCB XML; supplies the scaling pivot.
.PARAMETER target
    Destination PCB XML; supplies the optional alignment origin.
.PARAMETER factor
    Declared source-to-target unit multiplier.
.PARAMETER GeometryScale
    Additional finite positive multiplier; nonunity requires a source origin.
.PARAMETER OffsetX
    Additive horizontal offset in destination units.
.PARAMETER OffsetY
    Additive vertical offset in destination units.
.PARAMETER CoordinateAlignment
    Preserve, Origins or Manual; only Origins adds the origin difference.
.PARAMETER targetUnit
    Destination unit label for diagnostics.
.PARAMETER culture
    Invariant numeric parsing culture.
.OUTPUTS
    PSCustomObject containing final factor, translation, origin nodes and
    alternative offsets for preflight.
.NOTES
    Throws on missing required origins or nonfinite results. Emits diagnostics
    through Report; does not write PCB files.
#>
function Get-CoordinateTransform {
  param(
    [ValidateNotNull()][System.Xml.XmlDocument]$source,
    [ValidateNotNull()][System.Xml.XmlDocument]$target,
    [double]$factor,
    [double]$GeometryScale,
    [double]$OffsetX,
    [double]$OffsetY,
    [ValidateSet('Preserve','Origins','Manual')][string]$CoordinateAlignment,
    [ValidateSet('inch','mm','mil')][string]$targetUnit,
    [Globalization.CultureInfo]$culture
  )
  $dx=0.0
  $dy=0.0
  $so=$source.SelectSingleNode('/Source/Board/Settings/Origin')
  $to=$target.SelectSingleNode('/Source/Board/Settings/Origin')
  $hasOrigins=$so -and $to -and $so.SelectSingleNode('X') -and $so.SelectSingleNode('Y') -and $to.SelectSingleNode('X') -and $to.SelectSingleNode('Y')
  $originDx=0.0
  $originDy=0.0
  if ($GeometryScale -le 0 -or [double]::IsNaN($GeometryScale) -or [double]::IsInfinity($GeometryScale)) {throw 'GeometryScale must be finite and positive.'}
  $unitFactor=$factor
  $pivotX=0.0; $pivotY=0.0
  if ($so -and $so.SelectSingleNode('X') -and $so.SelectSingleNode('Y')) {
    $pivotX=$unitFactor*[double]::Parse([string]$so.X,$culture)
    $pivotY=$unitFactor*[double]::Parse([string]$so.Y,$culture)
  } elseif ($GeometryScale -ne 1) {throw 'Additional scaling requires a source XML origin.'}
  $scaleDx=(1-$GeometryScale)*$pivotX
  $scaleDy=(1-$GeometryScale)*$pivotY
  $factor=$unitFactor*$GeometryScale
  Report "Geometry scale: declared units=$unitFactor; additional=$GeometryScale; pivot=($pivotX,$pivotY) $targetUnit"
  if ($hasOrigins) {
    $originDx=[double]::Parse([string]$to.X,$culture)-$pivotX
    $originDy=[double]::Parse([string]$to.Y,$culture)-$pivotY
    Report "Origin candidate offset ($targetUnit): X=$(Num $originDx); Y=$(Num $originDy)"
  }
  if ($CoordinateAlignment -eq 'Origins') {
    if (-not $hasOrigins) {throw 'Both XML origin settings are required for origin alignment.'}
    $dx=$originDx; $dy=$originDy
   }
  $dx+=$scaleDx+$OffsetX
  $dy+=$scaleDy+$OffsetY
  foreach ($v in @($dx,$dy,$originDx,$originDy,$factor,$pivotX,$pivotY)) {
    if ([double]::IsNaN($v) -or [double]::IsInfinity($v)) {throw 'Invalid coordinate offset.'}
  }
  Report "Coordinate alignment: $CoordinateAlignment; applied offset ($targetUnit): X=$(Num $dx); Y=$(Num $dy)"
  return [pscustomobject]@{
    Factor=$factor; X=$dx; Y=$dy
    SourceOrigin=$so; TargetOrigin=$to; HasOrigins=$hasOrigins
    OriginX=$originDx; OriginY=$originDy
    ScaleX=$scaleDx; ScaleY=$scaleDy
  }
}

<#
.SYNOPSIS
    Fingerprint the exact candidate IDs, layers and ordered geometry for arrangement replay.
#>
function Get-PriorityGeometryFingerprint {
  param($Candidates)
  # Preserve the existing UTF-8, platform newline and candidate ordering contract.
  # Stream one candidate at a time instead of building a board-wide string.
  $sha=[Security.Cryptography.SHA256]::Create()
  try {
    $stream=New-Object System.Security.Cryptography.CryptoStream([IO.Stream]::Null,$sha,[Security.Cryptography.CryptoStreamMode]::Write)
    try {
      foreach ($candidate in @($Candidates | Sort-Object PourId)) {
        $points=$candidate.Node.SelectSingleNode('./Points')
        if ($null -eq $points) {throw 'Priority candidate has no points.'}
        $chunk=([string]$candidate.PourId)+[Environment]::NewLine+$candidate.Node.GetAttribute('Lay')+[Environment]::NewLine+(Canonical $points)+[Environment]::NewLine
        $bytes=[Text.Encoding]::UTF8.GetBytes($chunk)
        $stream.Write($bytes,0,$bytes.Length)
      }
      $stream.FlushFinalBlock()
      return ([BitConverter]::ToString($sha.Hash)).Replace('-','').ToLowerInvariant()
    } finally {$stream.Dispose()}
  } finally {$sha.Dispose()}
}

<#
.SYNOPSIS
    Assign deterministic sequential priorities to the supplied copper pours.
.DESCRIPTION
    Sort by bounding-box center or polar coordinates. Radial modes group by
    equal-width bands before sweeping by angle. Collisions with priorities
    outside the candidate set are reported for review.
.PARAMETER priorityCandidates
    Pour nodes, bounding-box centers and stable pour IDs.
.PARAMETER PriorityStart
    First new priority; the complete range must fit Int32.
.PARAMETER PriorityDirection
    Linear, circular or radial ordering mode.
.PARAMETER CircularCenter
    Destination outline bounds or displayed origin.
.PARAMETER StartAngle
    Sweep offset in degrees clockwise from positive Y.
.PARAMETER RadialRotation
    Sweep direction within radial bands.
.PARAMETER RadialBands
    Number of equal-width radial bands (legacy mode).
.PARAMETER RadialRingTolerance
    Positive radius spread in destination XML units groups observed rings;
    zero retains legacy equal-width bands.
.PARAMETER origin
    Destination origin XML node.
.PARAMETER sourceOrigin
    Source origin XML node, used for diagnostics.
.PARAMETER outline
    Stored destination outline points.
.PARAMETER bx
    Destination outline X bounds.
.PARAMETER by
    Destination outline Y bounds.
.PARAMETER CoordinateAlignment
    Selected alignment mode for diagnostics.
.PARAMETER existingPriorities
    Lookup of priorities used by pours outside the candidate set.
.PARAMETER culture
    Numeric parsing culture.
.NOTES
    Mutates only candidate nodes and their temporary sorting metadata.
    Throws if the range overflows or a required center is unavailable.
#>
function Set-SequentialPourPriority {
  param(
    $priorityCandidates,
    [int]$PriorityStart,
    [int]$PriorityIncrement=1,
    [string]$PriorityArrangementPath,
    [string]$PriorityDirection,
    [string]$CircularCenter,
    [double]$StartAngle,
    [string]$PriorityAngleConvention='Clock',
    [string]$RadialRotation,
    [int]$RadialBands,
    [double]$RadialRingTolerance=0,
    [double]$PriorityCenterX=0,
    [double]$PriorityCenterY=0,
    [double]$RadialSpacing=0,
    [double]$AngularStep=0,
    [double]$PrioritySweep=360,
    [double]$ReferenceRadius=-1,
    [double]$ReferenceRadiusTolerance=0.01,
    $origin,
    $sourceOrigin,
    $outline,
    $bx,
    $by,
    [string]$CoordinateAlignment,
    $existingPriorities,
    [Globalization.CultureInfo]$culture
  )
  if ([long]$PriorityStart+[long][Math]::Max(0,$priorityCandidates.Count-1)*$PriorityIncrement -gt [int]::MaxValue) {throw 'Sequential priority exceeds integer range.'}
  $descending=($PriorityDirection -eq 'RightToLeft')
  if ($PriorityDirection -in @('LeftToRight','RightToLeft') -or $priorityCandidates.Count -eq 0) {
    $ordered=@($priorityCandidates | Sort-Object @{Expression='X';Descending=$descending},@{Expression='Y';Descending=$false},@{Expression='PourId';Descending=$false})
  } else {
    if ($origin -and $sourceOrigin -and $origin.SelectSingleNode('X') -and $origin.SelectSingleNode('Y') -and $sourceOrigin.SelectSingleNode('X') -and $sourceOrigin.SelectSingleNode('Y')) {
      Report "Origin settings: destination=($($origin.X),$($origin.Y)); source=($($sourceOrigin.X),$($sourceOrigin.Y)); alignment=$CoordinateAlignment"
      if ($origin.X -ne $sourceOrigin.X -or $origin.Y -ne $sourceOrigin.Y) {Report 'WARNING displayed origins differ; verify geometry alignment using preflight results.'}
    }
    $boardRadius=0.0
    if ($outline.Count -gt 2) {
      $cx=($bx.Minimum+$bx.Maximum)/2;
      $cy=($by.Minimum+$by.Maximum)/2
      $boardRadius=[Math]::Max($bx.Maximum-$bx.Minimum,$by.Maximum-$by.Minimum)/2
      if ($outline | Where-Object {$_.GetAttribute('Arc') -eq 'Y'}) {Report 'Outline center uses stored outline points; verify extrema for non-cardinal arcs.'}
    } elseif ($CircularCenter -eq 'Outline') {throw 'Automatic circular center requires a destination board outline. Select DipTrace origin instead.'}
    if ($CircularCenter -eq 'Origin') {
      if (-not $origin -or -not $origin.SelectSingleNode('X') -or -not $origin.SelectSingleNode('Y')) {throw 'Destination DipTrace origin settings missing.'}
      $cx=[double]::Parse([string]$origin.X,$culture);
      $cy=[double]::Parse([string]$origin.Y,$culture)
    }
    if ($CircularCenter -eq 'Custom') {
      $cx=$PriorityCenterX; $cy=$PriorityCenterY
      if ([double]::IsNaN($cx) -or [double]::IsInfinity($cx) -or [double]::IsNaN($cy) -or [double]::IsInfinity($cy)) {throw 'Priority center must be finite.'}
    }
    Report "Circular priority center: X=$(Num $cx), Y=$(Num $cy); method=$CircularCenter; angular start=$StartAngle; radial rotation=$RadialRotation; bands=$RadialBands"
    # Keep native XML coordinates unchanged. Convert only the input angle to
    # our clockwise-from-positive-Y sweep frame; normalize negative/full turns.
    $clockStart=if ($PriorityAngleConvention -eq 'Cartesian') {90-$StartAngle} else {$StartAngle}
    $clockStart=(($clockStart%360)+360)%360
    # Angle is clockwise from positive Y (12 o'clock); offset then reverse for CCW.
    $polar=@(foreach ($candidate in $priorityCandidates) {
      $dx=$candidate.X-$cx;
      $dy=$candidate.Y-$cy
      $angle=([Math]::Atan2($dx,$dy)*180/[Math]::PI+360)%360
      $angle=($angle-$clockStart+360)%360
      # At the reference center no polar direction exists; use the sweep start.
      if ($dx -eq 0 -and $dy -eq 0) {$angle=0}
      if ($PriorityDirection -eq 'Counterclockwise' -or ($PriorityDirection -in @('OutsideIn','InsideOut') -and $RadialRotation -eq 'Counterclockwise')) {$angle=(360-$angle)%360}
      $candidate | Add-Member -NotePropertyName Angle -NotePropertyValue $angle -Force
      $sector=if ($AngularStep -gt 0) {[Math]::Floor($angle/$AngularStep)} else {0}
      $candidate | Add-Member -NotePropertyName Sector -NotePropertyValue $sector -Force
      $candidate | Add-Member -NotePropertyName Radius -NotePropertyValue ([Math]::Sqrt($dx*$dx+$dy*$dy)) -Force
      $candidate | Add-Member -NotePropertyName ReferenceX -NotePropertyValue $cx -Force
      $candidate | Add-Member -NotePropertyName ReferenceY -NotePropertyValue $cy -Force
      $candidate | Add-Member -NotePropertyName ClockStart -NotePropertyValue $clockStart -Force
      $candidate
    })
    if ($PriorityDirection -in @('Clockwise','Counterclockwise')) {
      $ordered=if ($AngularStep -gt 0) {@($polar | Sort-Object Sector,Radius,Angle,PourId)} else {@($polar | Sort-Object Angle,Radius,PourId)}
    } elseif ($RadialSpacing -gt 0) {
      foreach ($candidate in $polar) {$candidate | Add-Member -NotePropertyName Band -NotePropertyValue ([Math]::Floor($candidate.Radius/$RadialSpacing)) -Force}
      Report "Fixed radial spacing=$(Num $RadialSpacing) destination units"
      $ordered=@($polar | Sort-Object @{Expression='Band';Descending=($PriorityDirection -eq 'OutsideIn')},Angle,Radius,PourId)
    } elseif ($RadialRingTolerance -gt 0) {
      # Anchor each observed ring at its smallest radius. Do not chain adjacent
      # gaps: the complete radius spread of a ring must remain within tolerance.
      $ring=-1; $anchorRadius=0.0
      foreach ($candidate in @($polar | Sort-Object Radius,PourId)) {
        if ($ring -lt 0 -or ($candidate.Radius-$anchorRadius) -gt $RadialRingTolerance) {
          $ring++; $anchorRadius=$candidate.Radius
        }
        $candidate | Add-Member -NotePropertyName Band -NotePropertyValue $ring -Force
      }
      Report "Observed radial rings: $($ring+1); maximum radius spread=$(Num $RadialRingTolerance) destination units"
      $ordered=@($polar | Sort-Object @{Expression='Band';Descending=($PriorityDirection -eq 'OutsideIn')},Angle,Radius,PourId)
    } else {
      if ($boardRadius -le 0) {$boardRadius=($polar | Measure-Object Radius -Maximum).Maximum}
      # Equal-width radial bands; sweep by angle within each band.
      $bandWidth=if ($boardRadius -gt 0) {$boardRadius/$RadialBands} else {1.0}
      foreach ($candidate in $polar) {$candidate | Add-Member -NotePropertyName Band -NotePropertyValue ([int][Math]::Min($RadialBands-1,[Math]::Floor($candidate.Radius/$bandWidth))) -Force}
      Report "Radial band width=$(Num $bandWidth)"
      $ordered=@($polar | Sort-Object @{Expression='Band';Descending=($PriorityDirection -eq 'OutsideIn')},Angle,Radius,PourId)
    }
  }

  # Filter only after calculating the original ring/sweep geometry. Excluded
  # pours retain their original priority; their priorities remain reserved.
  $selected=@($ordered | Where-Object {
    ($PrioritySweep -ge 360 -or $_.Angle -le $PrioritySweep+1e-9) -and
    ($ReferenceRadius -lt 0 -or [Math]::Abs($_.Radius-$ReferenceRadius) -le $ReferenceRadiusTolerance+1e-9)
  })
  $selectedIds=@{}
  foreach ($candidate in $selected) {$selectedIds[[string]$candidate.PourId]=$true}
  foreach ($candidate in $priorityCandidates) {
    $included=$selectedIds.ContainsKey([string]$candidate.PourId)
    $candidate | Add-Member -NotePropertyName PrioritySelected -NotePropertyValue $included -Force
    if (-not $included) {$existingPriorities[$candidate.Node.GetAttribute('Priority')]=$true}
  }
  $ordered=$selected
  if ($priorityCandidates.Count -gt 0 -and $ordered.Count -eq 0) {throw 'No pours match the selected priority range.'}
  Report "Priority range selected=$($ordered.Count); excluded=$($priorityCandidates.Count-$ordered.Count)"
  if ($PriorityArrangementPath) {
    # Explicit order must cover every candidate exactly once; never accept a partial or stale list.
    $arrangement=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText([IO.Path]::GetFullPath($PriorityArrangementPath)))
    if ($arrangement.SchemaVersion -ne 2) {throw 'Unsupported priority arrangement schema; generate a fresh preview.'}
    if ($arrangement.GeometryFingerprint -cne (Get-PriorityGeometryFingerprint -Candidates $priorityCandidates)) {throw 'Priority arrangement geometry changed since preview.'}
    $byId=@{}
    foreach ($candidate in $ordered) {
      $key=[string]$candidate.PourId
      if ($byId.ContainsKey($key)) {throw 'Duplicate candidate pour ID.'}
      $byId[$key]=$candidate
    }
    if (@($arrangement.PourIds).Count -ne $byId.Count) {throw 'Priority arrangement candidate count mismatch.'}
    $ordered=@(foreach ($id in $arrangement.PourIds) {
      $key=[string]$id
      if (-not $byId.ContainsKey($key)) {throw "Invalid or repeated arrangement pour ID: $key"}
      $candidate=$byId[$key]
      $byId.Remove($key)
      $candidate
    })
    Report 'Manual priority arrangement validated.'
  }
  Report "Sequential priorities: start=$PriorityStart; increment=$PriorityIncrement; direction=$PriorityDirection; pours=$($ordered.Count)"
  $sequence=[long]$PriorityStart
  foreach ($candidate in $ordered) {
    if ($candidate.PSObject.Properties['Angle']) { $bandDetail=if ($candidate.PSObject.Properties['Band']) {"; band=$($candidate.Band)"} else {''}; Report "Circular detail: pour $($candidate.PourId); radius=$(Num $candidate.Radius); sweep angle=$(Num $candidate.Angle)$bandDetail"}
    $candidate.Node.SetAttribute('Priority',[string]$sequence)
    Report "Priority assignment: pour $($candidate.PourId); priority=$sequence; center X=$(Num $candidate.X), Y=$(Num $candidate.Y)"
    if ($existingPriorities.ContainsKey([string]$sequence)) {Report "WARNING priority $sequence also used by an existing pour; verify fill order in DipTrace."}
    $sequence+=$PriorityIncrement
  }
}

<#
.SYNOPSIS
    Write the exact in-memory priority plan and read-only board geometry for an inspector.
.DESCRIPTION
    Called only during analysis. The JSON contains no library XML or raw source
    paths. Pad markers reuse the existing GENA coordinate transforms; unsupported
    or electrically ineligible pads are not represented in this first snapshot.
    Component markers are placement origins, not physical body outlines.
#>
function Write-PriorityPreview([System.Xml.XmlDocument]$Board,[object[]]$Candidates,[string]$Path,$PadEvidence=$null) {
  $layers=Get-CopperLayerTable $Board
  $candidateMap=@{}
  foreach ($candidate in $Candidates) {$candidateMap[[string]$candidate.PourId]=$candidate}
  $outline=@(foreach ($point in $Board.SelectNodes('/Source/Board/BoardOutline/Points/Point')) {
    @{X=[double]::Parse($point.GetAttribute('X'),$culture);Y=[double]::Parse($point.GetAttribute('Y'),$culture);Arc=($point.GetAttribute('Arc') -eq 'Y')}
  })
  $components=@(foreach ($component in $Board.SelectNodes('/Source/Board/Components/Component')) {
    $ref=$component.SelectSingleNode('./RefDes')
    $angle=if ($component.HasAttribute('Angle')) {[double]::Parse($component.GetAttribute('Angle'),$culture)} else {0}
    @{Id=$component.GetAttribute('Id');RefDes=$(if ($ref) {$ref.InnerText} else {''});Side=$component.GetAttribute('Side');X=[double]::Parse($component.GetAttribute('X'),$culture);Y=[double]::Parse($component.GetAttribute('Y'),$culture);Angle=$angle}
  })
  # Imported pours do not mutate the pad geometry or electrical pad mapping.
  if ($null -eq $PadEvidence) {$PadEvidence=Get-PadEvidence $Board $layers}
  $pads=@(foreach ($key in @($padEvidence.Keys | Sort-Object)) {
    $pad=$padEvidence[$key];$surface=$pad.Surface
    $shape=if ($surface) {$surface.Shape} else {'Unknown'}
    @{Key=$key;RefDes=$pad.RefDes;PadId=$pad.PadId;Net=$pad.Name;Layers=@($pad.Layers);X=$pad.X;Y=$pad.Y;CopperX=$(if ($surface) {$pad.X+$surface.DeltaX} else {$pad.X});CopperY=$(if ($surface) {$pad.Y+$surface.DeltaY} else {$pad.Y});Shape=$shape;Width=$(if ($surface) {$surface.W} else {0});Height=$(if ($surface) {$surface.H} else {0});Angle=$(if ($surface) {$surface.Angle} else {0});Approximate=($shape -notin @('Rectangle','Ellipse','Obround') -or ($surface -and $surface.CoverageTemplate.HasTerminals))}
  })
  $pours=@(foreach ($pour in $Board.SelectNodes('/Source/Board/CopperPours/CopperPour')) {
    $id=$pour.GetAttribute('Id');$candidate=$candidateMap[$id]
    $points=@(foreach ($point in $pour.SelectNodes('./Points/Point')) {
      @{X=[double]::Parse($point.GetAttribute('X'),$culture);Y=[double]::Parse($point.GetAttribute('Y'),$culture);Arc=($point.GetAttribute('Arc') -eq 'Y')}
    })
    @{Id=$id;Layer=$pour.GetAttribute('Lay');NetId=$pour.GetAttribute('NetId');Candidate=($null -ne $candidate -and $candidate.PrioritySelected);OriginalPriority=$(if ($candidate) {$candidate.OldPriority} else {$pour.GetAttribute('Priority')});ProposedPriority=$pour.GetAttribute('Priority');Points=$points;CenterX=$(if ($candidate) {$candidate.X} else {$null});CenterY=$(if ($candidate) {$candidate.Y} else {$null});Ring=$(if ($candidate -and $candidate.PSObject.Properties['Band']) {$candidate.Band} else {$null});SweepAngle=$(if ($candidate -and $candidate.PSObject.Properties['Angle']) {$candidate.Angle} else {$null});Radius=$(if ($candidate -and $candidate.PSObject.Properties['Radius']) {$candidate.Radius} else {$null})}
  })
  $polarCandidate=@($Candidates | Where-Object {$_.PSObject.Properties['ReferenceX']} | Select-Object -First 1)
  $guides=if ($polarCandidate.Count) {@{CenterX=$polarCandidate[0].ReferenceX;CenterY=$polarCandidate[0].ReferenceY;StartAngle=$polarCandidate[0].ClockStart;AngularStep=$AngularStep;Sweep=$PrioritySweep;ReferenceRadius=$ReferenceRadius;ReferenceRadiusTolerance=$ReferenceRadiusTolerance;Direction=$PriorityDirection;Rotation=$RadialRotation}} else {$null}
  $settings=[ordered]@{PriorityStart=$PriorityStart;PriorityIncrement=$PriorityIncrement;PriorityDirection=$PriorityDirection;CircularCenter=$CircularCenter;PriorityCenterX=$PriorityCenterX;PriorityCenterY=$PriorityCenterY;StartAngle=$StartAngle;PriorityAngleConvention=$PriorityAngleConvention;RadialRotation=$RadialRotation;RadialBands=$RadialBands;RadialRingTolerance=$RadialRingTolerance;RadialSpacing=$RadialSpacing;AngularStep=$AngularStep;PrioritySweep=$PrioritySweep;ReferenceRadius=$ReferenceRadius;ReferenceRadiusTolerance=$ReferenceRadiusTolerance}
  $snapshot=[ordered]@{SchemaVersion=1;Settings=$settings;GeometryFingerprint=(Get-PriorityGeometryFingerprint -Candidates $Candidates);Guides=$guides;Units=Get-DocumentUnit $Board;TopLayer=$layers.Top;BottomLayer=$layers.Bottom;Outline=$outline;Components=$components;Pads=$pads;Pours=$pours;PadCoverage='GENA-eligible pads only; unsupported surfaces are approximate markers'}
  $full=[IO.Path]::GetFullPath($Path)
  $json=ConvertTo-Json -InputObject $snapshot -Depth 12 -Compress
  $stream=[IO.File]::Open($full,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write)
  try {
    $writer=New-Object IO.StreamWriter($stream,(New-Object Text.UTF8Encoding($false)))
    try {$writer.Write($json)} finally {$writer.Dispose()}
  } finally {$stream.Dispose()}
  Report "Priority preview JSON: pours=$($pours.Count); components=$($components.Count); pads=$($pads.Count)"
}

<#
.SYNOPSIS
    Reject invalid or unsupported incoming polygon rings.
.PARAMETER Pour
    Candidate CopperPour element containing straight vertices.
.NOTES
    Uses compiled validation when available, otherwise PowerShell. Throws on
    invalid geometry; does not repair or mutate the ring.
#>
function Assert-PourPolygon([System.Xml.XmlElement]$Pour) {
  $points=@($Pour.SelectNodes('./Points/Point'))
  if ($script:compiledGeometry) {
    $coords=New-Object 'double[]' ($points.Count*2)
    for ($i=0;$i -lt $points.Count;$i++) {
      if ($points[$i].GetAttribute('Arc') -eq 'Y') {throw 'Curved pour outlines require explicit arc support.'}
      $coords[2*$i]=[double]::Parse($points[$i].GetAttribute('X'),$culture)
      $coords[2*$i+1]=[double]::Parse($points[$i].GetAttribute('Y'),$culture)
    }
    $problem=[PourGeometryV2]::ValidateRing($coords)
    if ($problem) {throw $problem}
    return
  }
  $xy=New-Object 'System.Collections.Generic.List[object]'
  foreach ($p in $points) {
    if ($p.GetAttribute('Arc') -eq 'Y') {throw 'Curved pour outlines require explicit arc support.'}
    $x=[double]::Parse($p.GetAttribute('X'),$culture)
    $y=[double]::Parse($p.GetAttribute('Y'),$culture)
    if ([double]::IsNaN($x) -or [double]::IsInfinity($x) -or [double]::IsNaN($y) -or [double]::IsInfinity($y)) {throw 'Nonfinite polygon coordinate'}
    $xy.Add([pscustomobject]@{X=$x;Y=$y})
  }
  if ($xy.Count -gt 3 -and $xy[0].X -eq $xy[$xy.Count-1].X -and $xy[0].Y -eq $xy[$xy.Count-1].Y) {$xy.RemoveAt($xy.Count-1)}
  $area=0.0
  for ($i=0;$i -lt $xy.Count;$i++) {
    $a=$xy[$i];$b=$xy[($i+1)%$xy.Count]
    if ($a.X -eq $b.X -and $a.Y -eq $b.Y) {throw 'Zero-length polygon edge'}
    $c=$xy[($i+2)%$xy.Count]
    $cross=($b.X-$a.X)*($c.Y-$a.Y)-($b.Y-$a.Y)*($c.X-$a.X)
    $dot=($a.X-$b.X)*($c.X-$b.X)+($a.Y-$b.Y)*($c.Y-$b.Y)
    if ($cross -eq 0 -and $dot -gt 0) {throw 'Adjacent overlapping polygon edges'}
    $area+=($a.X-$xy[0].X)*($b.Y-$xy[0].Y)-($b.X-$xy[0].X)*($a.Y-$xy[0].Y)
  }
  if ($area -eq 0 -or [double]::IsNaN($area) -or [double]::IsInfinity($area)) {throw 'Invalid polygon signed area'}
  # Nonadjacent edges may not cross or touch, including collinear overlap.
  for ($i=0;$i -lt $xy.Count;$i++) {
    $a=$xy[$i];$b=$xy[($i+1)%$xy.Count]
    for ($j=$i+2;$j -lt $xy.Count;$j++) {
      if ($i -eq 0 -and $j -eq $xy.Count-1) {continue}
      $c=$xy[$j];$d=$xy[($j+1)%$xy.Count]
      if ([Math]::Max($a.X,$b.X) -lt [Math]::Min($c.X,$d.X) -or [Math]::Max($c.X,$d.X) -lt [Math]::Min($a.X,$b.X) -or [Math]::Max($a.Y,$b.Y) -lt [Math]::Min($c.Y,$d.Y) -or [Math]::Max($c.Y,$d.Y) -lt [Math]::Min($a.Y,$b.Y)) {continue}
      $o1=($b.X-$a.X)*($c.Y-$a.Y)-($b.Y-$a.Y)*($c.X-$a.X)
      $o2=($b.X-$a.X)*($d.Y-$a.Y)-($b.Y-$a.Y)*($d.X-$a.X)
      $o3=($d.X-$c.X)*($a.Y-$c.Y)-($d.Y-$c.Y)*($a.X-$c.X)
      $o4=($d.X-$c.X)*($b.Y-$c.Y)-($d.Y-$c.Y)*($b.X-$c.X)
      if ((($o1 -le 0 -and $o2 -ge 0) -or ($o1 -ge 0 -and $o2 -le 0)) -and (($o3 -le 0 -and $o4 -ge 0) -or ($o3 -ge 0 -and $o4 -le 0))) {throw "Intersecting polygon edges $i and $j"}
    }
  }
}
<#
.SYNOPSIS
    Build a layer-specific signature invariant to cyclic order and reversal.
.PARAMETER Pour
    CopperPour element to fingerprint for duplicate detection.
.OUTPUTS
    String signature using coordinates rounded to six decimals.
.NOTES
    This is not geometric equivalence or a Boolean polygon union.
#>
function Get-PolygonSignature([System.Xml.XmlElement]$Pour) {
  $points = @($Pour.SelectNodes('./Points/Point'))
  if ($points.Count -lt 3) { throw 'A pour has fewer than three vertices.' }
  $coords = New-Object 'System.Collections.Generic.List[string]'
  foreach ($p in $points) {
    $x = [double]::Parse($p.GetAttribute('X'),$culture)
    $y = [double]::Parse($p.GetAttribute('Y'),$culture)
    $coords.Add(('{0:F6},{1:F6}' -f $x,$y))
  }
  if ($coords.Count -gt 3 -and $coords[0] -eq $coords[$coords.Count-1]) { $coords.RemoveAt($coords.Count-1) }
  $a = $coords.ToArray()
  $best = $null
  for ($i=0;$i -lt $a.Length;$i++) {
    $cw = for($j=0;$j -lt $a.Length;$j++) { $a[($i+$j)%$a.Length] }
    $ccw = for($j=0;$j -lt $a.Length;$j++) { $a[(($i-$j+$a.Length)%$a.Length)] }
    foreach ($signature in @(($cw -join ';'),($ccw -join ';'))) {
      if ($null -eq $best -or [System.StringComparer]::Ordinal.Compare($signature,$best) -lt 0) {$best=$signature}
    }
  }
  return ($Pour.GetAttribute('Lay') + '|' + $best)
}
<#
.SYNOPSIS
    Validate dense existing pour IDs before appending; never renumber existing pours.
#>
function Test-PourIdSequence([System.Xml.XmlElement]$Pours) {
  $i=0
  foreach ($p in @($Pours.SelectNodes('./CopperPour'))) {
    $id = -1
    if (-not [int]::TryParse($p.GetAttribute('Id'),[ref]$id) -or $id -ne $i) { throw "Existing copper pours do not have dense sequential Ids (expected $i). Refusing to reorder existing pours." }
    $i++
  }
  return $i
}
<#
.SYNOPSIS
    Create an unfilled CopperPour XML element from a polygon or two-corner filled rectangle. Coordinates remain in source units until the caller scales them.
#>
function Convert-Shape([System.Xml.XmlElement]$Shape,[System.Xml.XmlDocument]$Doc,[int]$Lay) {
  $type = $Shape.GetAttribute('Type')
  if ($type -notin @('Polygon','FillRect','9','3')) { throw "Unsupported shape type '$type'. Only Polygon and FillRect are accepted." }
  $pts = @($Shape.SelectNodes('./Points/Point | ./Points/Item'))
  foreach ($pt in $pts) {if ($pt.GetAttribute('Arc') -eq 'Y') {throw 'Curved source shapes require explicit arc support.'}}
  if ($type -in @('FillRect','3')) {
    if ($pts.Count -ne 2) { throw 'FillRect requires exactly 2 points.' }
    $x1=[double]::Parse($pts[0].GetAttribute('X'),$culture);
    $x2=[double]::Parse($pts[1].GetAttribute('X'),$culture)
    $y1=[double]::Parse($pts[0].GetAttribute('Y'),$culture);
    $y2=[double]::Parse($pts[1].GetAttribute('Y'),$culture)
    $coords = @(@($x1,$y1),@($x2,$y1),@($x2,$y2),@($x1,$y2))
  } else {
    if ($pts.Count -lt 3) { throw 'Polygon requires at least three points.' }
    $coords = @($pts | ForEach-Object { ,@([double]::Parse($_.GetAttribute('X'),$culture),[double]::Parse($_.GetAttribute('Y'),$culture)) })
  }
  $p=$Doc.CreateElement('CopperPour')
  $settings=[ordered]@{
    NetId='-1';
    Lay=[string]$Lay;
    # The public Priority parameter supplies the default for converted shapes.
    Priority=[string]$Priority;
    Type='Solid';
    Clearance=(Num $Clearance);
    UseNetClearance='Y';
    BoardClearance=(Num $BoardClearance);
    LineWidth=(Num $LineWidth);
    LineSpacing=(Num $LineSpacing);
    MinimumArea=(Num $MinimumArea);
    Spoke='Direct';
    SpokeWidth=(Num $SpokeWidth);
    ViaDirect='Y';
    SMD_Separate='N';
    SMD_Spoke='4 spoke';
    SMD_SpokeWidth=(Num $SpokeWidth);
    RatlineMode='Automaticaly';
    SnapToBoard='N';
    IslandRegion='N';
    IslandInternal='N';
    IslandConnection='Y';
    RegionsDone='N'
  }
  foreach ($key in $settings.Keys) { $p.SetAttribute($key,$settings[$key]) }
  $list=$Doc.CreateElement('Points')
  foreach ($xy in $coords) { $point=$Doc.CreateElement('Point');$point.SetAttribute('X',(Num $xy[0]));$point.SetAttribute('Y',(Num $xy[1]));[void]$list.AppendChild($point) }
  [void]$p.AppendChild($list)
  return $p
}
<#
.SYNOPSIS
    Index pad centers, surfaces and eligible outer layers by component and pad ID.
.DESCRIPTION
    For a bottom component, reflect footprint-local X before rotation and translation.
    Through pads contribute to both outer copper layers. Surface pads require a
    known footprint-local side. Restricted pads are omitted from evidence.
#>
function Get-PadEvidence($doc,$copperLayers) {
  $styles=@{}
  foreach ($st in $doc.SelectNodes('/Source/Library//PadStyle')) {$styles[$st.GetAttribute('Name')]=$st}
  $patterns=@{}
  foreach ($p in $doc.SelectNodes('/Source/Library//Pattern[@PatternStyle]')) {$patterns[$p.GetAttribute('PatternStyle')]=$p}
  $nets=@{}
  foreach ($n in $doc.SelectNodes('/Source/Board/Nets/Net')) {$nets[$n.GetAttribute('Id')]=$n.SelectSingleNode('./Name').InnerText}
  $result=@{}
  $patternPadIndex=@{}
  $surfaceTemplates=@{}
  $localPadTemplates=@{}
  foreach ($c in $doc.SelectNodes('/Source/Board/Components/Component')) {
    $side=$c.GetAttribute('Side')
    if ($side -notin @('Top','Bottom')) {continue}
    $localXSign=if ($side -eq 'Bottom') {-1} else {1}
    $style=$c.GetAttribute('PatternStyle')
    if (!$patterns.ContainsKey($style)) {throw "Missing pattern $style"}
    $pattern=$patterns[$style]
    if (-not $patternPadIndex.ContainsKey($style)) {
      $byId=New-Object 'System.Collections.Generic.Dictionary[string,System.Xml.XmlElement]' ([System.StringComparer]::Ordinal)
      foreach ($definition in $pattern.SelectNodes('./Pads/Pad')) {
        $definitionId=$definition.GetAttribute('Id')
        if (-not $byId.ContainsKey($definitionId)) {$byId.Add($definitionId,$definition)}
      }
      $patternPadIndex[$style]=$byId
    }
    $footprintPads=$patternPadIndex[$style]
    $a=0.0
    if ($c.HasAttribute('Angle')) {$a=[double]::Parse($c.GetAttribute('Angle'),$culture)}
    # Rotation is constant for all pads on this component.
    $cosAngle = [Math]::Cos($a)
    $sinAngle = [Math]::Sin($a)
    $x=[double]::Parse($c.GetAttribute('X'),$culture);
    $y=[double]::Parse($c.GetAttribute('Y'),$culture)
    $ref=$c.SelectSingleNode('./RefDes')
    $refName=if ($ref -and $ref.InnerText) {$ref.InnerText} else {'ComponentId='+$c.GetAttribute('Id')}
    if (-not $localPadTemplates.ContainsKey($style)) {
      $localPadTemplates[$style]=New-Object 'System.Collections.Generic.Dictionary[string,object]' ([System.StringComparer]::Ordinal)
    }
    $localPads=$localPadTemplates[$style]
    foreach ($p in $c.SelectNodes('./Pads/Pad')) {
      $id=$p.GetAttribute('NetId')
      if (!$nets.ContainsKey($id)) {continue}
      $padId=$p.GetAttribute('Id')
      if (-not $footprintPads.ContainsKey($padId)) {throw "Missing footprint pad $style/$padId"}
      $f=$footprintPads[$padId]
      # Restricted pads are excluded until their layer-list semantics are supported.
      if ($p.SelectSingleNode('./BlockLayers | ./BlindLayers')) {continue}
      $padStyleName=$f.GetAttribute('Style')
      $isThrough=$styles.ContainsKey($padStyleName) -and $styles[$padStyleName].GetAttribute('Type') -in @('Through','1')
      $footprintSide=$f.GetAttribute('Side')
      if (-not $isThrough -and $footprintSide -notin @('Top','Bottom')) {continue}
      $padLayers=@(if ($isThrough) {$copperLayers.Outer}
        elseif ($side -ne $footprintSide) {$copperLayers.Bottom}
        else {$copperLayers.Top})
      if (-not $padLayers) {continue}
      if (-not $localPads.ContainsKey($padId)) {
        $localPads.Add($padId,[pscustomobject]@{X=[double]::Parse($f.GetAttribute('X'),$culture);Y=[double]::Parse($f.GetAttribute('Y'),$culture)})
      }
      $local=$localPads[$padId]
      $u=$local.X*$localXSign
      $v=$local.Y
      $key=$c.GetAttribute('Id')+':'+$padId
      $surface=$null
      $styleKey=$f.GetAttribute('Style')
      if (-not $surfaceTemplates.ContainsKey($styleKey)) {
        $template=$null
        if ($styles.ContainsKey($styleKey)) {
          $stack=$styles[$styleKey].SelectSingleNode('./MainStack')
          if ($stack -and $stack.HasAttribute('Width') -and $stack.HasAttribute('Height')) {
            $shape=$stack.GetAttribute('Shape')
            $shape=switch ($shape) {'0' {'Ellipse'} '1' {'Obround'} '2' {'Rectangle'} '3' {'Polygon'} '4' {'D-shape'} '20' {'Fiducial'} default {$shape}}
            $template=[pscustomobject]@{Shape=$shape;W=[double]::Parse($stack.GetAttribute('Width'),$culture);H=[double]::Parse($stack.GetAttribute('Height'),$culture);Stack=$stack;StyleNode=$styles[$styleKey];HasTerminals=($null -ne $styles[$styleKey].SelectSingleNode('./Terminals/* | ./MainStack/Terminals/*'))}
          }
        }
        $surfaceTemplates[$styleKey]=$template
      }
      $template=$surfaceTemplates[$styleKey]
      if ($template -and $template.HasTerminals -and -not $template.PSObject.Properties['CompoundSamples']) {
        $samples=$null
        if ($script:compiledGeometry) {
          try {
            $nodes=@($template.Stack)+@($template.StyleNode.SelectNodes('./Terminals/Terminal | ./MainStack/Terminals/Terminal'))
            if ($nodes.Count -lt 2 -or $nodes.Count -gt 5) {throw 'Unsupported terminal count'}
            $rings=New-Object 'double[][]' $nodes.Count
            $radius=0.0
            for ($n=0;$n -lt $nodes.Count;$n++) {
              $node=$nodes[$n]
              $shape=switch ($node.GetAttribute('Shape')) {'0' {'Ellipse'} '1' {'Obround'} '2' {'Rectangle'} '3' {'Polygon'} default {$node.GetAttribute('Shape')}}
              $dx=0.0; $dy=0.0; $angle=0.0
              if ($n -eq 0) {$xa='XOff';$ya='YOff'} else {$xa='X';$ya='Y'}
              if ($node.HasAttribute($xa)) {$dx=[double]::Parse($node.GetAttribute($xa),$culture)}
              if ($node.HasAttribute($ya)) {$dy=[double]::Parse($node.GetAttribute($ya),$culture)}
              if ($n -gt 0 -and $node.HasAttribute('Angle')) {$angle=[double]::Parse($node.GetAttribute('Angle'),$culture)}
              if ($shape -eq 'Polygon') {
                $points=New-Object 'System.Collections.Generic.List[double]'
                foreach ($point in $node.SelectNodes('./Points/Point')) {
                  if ($point.GetAttribute('Arc') -eq 'Y') {throw 'Curved terminal polygon unsupported'}
                  $points.Add([double]::Parse($point.GetAttribute('X'),$culture))
                  $points.Add([double]::Parse($point.GetAttribute('Y'),$culture))
                }
                $ring=$points.ToArray()
              } else {
                $w=[double]::Parse($node.GetAttribute('Width'),$culture)
                $h=[double]::Parse($node.GetAttribute('Height'),$culture)
                $corner=0.0
                if ($shape -eq 'Rectangle' -and $node.HasAttribute('Corner')) {
                  $corner=[Math]::Min($w,$h)*[double]::Parse($node.GetAttribute('Corner'),$culture)/100
                }
                $ring=[PourGeometryV2]::PrimitiveRing($w,$h,$shape,$corner)
              }
              $rings[$n]=[PourGeometryV2]::TransformSamples($ring,$dx,$dy,$angle)
              for ($i=0;$i -lt $rings[$n].Length;$i+=2) {
                $radius=[Math]::Max($radius,[Math]::Sqrt($rings[$n][$i]*$rings[$n][$i]+$rings[$n][$i+1]*$rings[$n][$i+1]))
              }
            }
            $samples=[PourGeometryV2]::UnionSamples($rings,32)
            if ($samples.Length -eq 0) {throw 'Empty compound sampling grid'}
            $template | Add-Member -NotePropertyName CompoundRadius -NotePropertyValue $radius
          } catch {
            $samples=$null
            Report "WARNING compound pad style $styleKey coverage unavailable: $($_.Exception.Message)"
          }
        }
        $template | Add-Member -NotePropertyName CompoundSamples -NotePropertyValue $samples
      }
      if ($template -and $template.Shape -eq 'Polygon' -and -not $template.PSObject.Properties['PolygonSamples']) {
        $samples=$null
        if ($script:compiledGeometry -and -not $template.HasTerminals) {
          try {
            $ring=New-Object 'System.Collections.Generic.List[double]'
            foreach ($point in $template.Stack.SelectNodes('./Points/Point')) {
              if ($point.GetAttribute('Arc') -eq 'Y') {throw 'Curved custom pad unsupported'}
              $ring.Add([double]::Parse($point.GetAttribute('X'),$culture))
              $ring.Add([double]::Parse($point.GetAttribute('Y'),$culture))
            }
            $rings=New-Object 'double[][]' 1
            $rings[0]=$ring.ToArray()
            $samples=[PourGeometryV2]::UnionSamples($rings,32)
            if ($samples.Length -eq 0) {throw 'Empty polygon sampling grid'}
            $radius=0.0
            for ($i=0;$i -lt $ring.Count;$i+=2) {
              $radius=[Math]::Max($radius,[Math]::Sqrt($ring[$i]*$ring[$i]+$ring[$i+1]*$ring[$i+1]))
            }
            $template | Add-Member -NotePropertyName PolygonRadius -NotePropertyValue $radius
          } catch {
            $samples=$null
            Report "WARNING custom pad style $styleKey coverage unavailable: $($_.Exception.Message)"
          }
        }
        $template | Add-Member -NotePropertyName PolygonSamples -NotePropertyValue $samples
      }
      if ($null -ne $template) {
        $pa=$a
        if (-not $local.PSObject.Properties['Angle']) {
          $localAngle=0.0
          if ($f.HasAttribute('Angle')) {$localAngle=[double]::Parse($f.GetAttribute('Angle'),$culture)}
          $local | Add-Member -NotePropertyName Angle -NotePropertyValue $localAngle
        }
        $pa+=$local.Angle*$localXSign
        $surface=[pscustomobject]@{Shape=$template.Shape;W=$template.W;H=$template.H;Angle=$pa;MirrorX=($localXSign -lt 0);Stack=$template.Stack;CoverageTemplate=$template}
      }
      # Copper center is derived evidence only; electrical X/Y remain unchanged.
      if ($surface) {
        $offX=0.0; $offY=0.0
        if ($surface.Stack.HasAttribute('XOff')) {$offX=[double]::Parse($surface.Stack.GetAttribute('XOff'),$culture)}
        if ($surface.Stack.HasAttribute('YOff')) {$offY=[double]::Parse($surface.Stack.GetAttribute('YOff'),$culture)}
        foreach ($offset in @($offX,$offY)) {
          if ([double]::IsNaN($offset) -or [double]::IsInfinity($offset)) {throw 'Nonfinite pad offset'}
        }
        $offX*=$localXSign
        $surface | Add-Member -NotePropertyName DeltaX -NotePropertyValue ($offX*[Math]::Cos($pa)-$offY*[Math]::Sin($pa))
        $surface | Add-Member -NotePropertyName DeltaY -NotePropertyValue ($offX*[Math]::Sin($pa)+$offY*[Math]::Cos($pa))
      }
      $result[$key]=[pscustomobject]@{Surface=$surface;RefDes=$refName;PadId=$padId;Key=$key;Net=$id;Name=$nets[$id];Layers=$padLayers;X=$x+$u*$cosAngle-$v*$sinAngle;Y=$y+$u*$sinAngle+$v*$cosAngle}
    }
  }
  return $result
}
<#
.SYNOPSIS
    Use ray crossing to test strict polygon containment. Exclude boundary points using a squared distance tolerance of 1e-14 in coordinate units.
#>
# Compile the hot point-in-polygon loop once per child process; retain a fallback.
$script:compiledGeometry=$false
try {
  Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
// Geometry operates on interleaved X/Y doubles in destination document units.
// Angles are radians. These routines produce evidence, not exported copper boundaries.
/// <summary>Stateless geometry operations; coordinates use the caller's consistent units.</summary>
public static class PourGeometryV2 {
  /// <summary>Prepared numeric evidence for a single pour. Arrays are owned by
  /// the caller and must not be modified during evaluation.</summary>
  public sealed class PourEvidenceJob {
    private readonly double[] polygon,segments,centers;
    private readonly bool[] endpoints;
    private readonly CoverageJob[] pads;
    public PourEvidenceJob(double[] polygon,double[] segments,bool[] endpoints,double[] centers,CoverageJob[] pads) {
      this.polygon=polygon;this.segments=segments;this.endpoints=endpoints;this.centers=centers;this.pads=pads;
    }
    public PourEvidenceResult Evaluate() {
      return new PourEvidenceResult(RouteBatch(polygon,segments,endpoints,1),DepthBatch(polygon,centers,1),CoverageBatch(polygon,pads,1));
    }
  }
  /// <summary>Indexed numeric results; scoring and XML remain on the caller thread.</summary>
  public sealed class PourEvidenceResult {
    public readonly double[] Routes,Depths,Coverages;
    internal PourEvidenceResult(double[] routes,double[] depths,double[] coverages) {
      Routes=routes;Depths=depths;Coverages=coverages;
    }
  }
  /// <summary>Schedule independent pours with one bounded parallel loop.
  /// Inner kernels are sequential to avoid oversubscription.</summary>
  public static PourEvidenceResult[] EvaluatePours(PourEvidenceJob[] jobs,int workers) {
    if(workers<1||workers>16) throw new ArgumentOutOfRangeException("workers");
    var results=new PourEvidenceResult[jobs.Length];
    Action<int> evaluate=i=>results[i]=jobs[i].Evaluate();
    if(workers==1||jobs.Length<2) {for(int i=0;i<jobs.Length;i++) evaluate(i);}
    else System.Threading.Tasks.Parallel.For(0,jobs.Length,new System.Threading.Tasks.ParallelOptions {MaxDegreeOfParallelism=workers},evaluate);
    return results;
  }

  /// <summary>Immutable-by-contract coverage job prepared on the calling thread.</summary>
  public sealed class CoverageJob {
    private readonly double[] samples;
    private readonly double x,y,angle,constant;
    private readonly bool mirror,transformed;
    public CoverageJob(double value) {constant=value;}
    public CoverageJob(double[] points) {samples=points;}
    public CoverageJob(double[] points,double cx,double cy,double rotation,bool mirrored) {
      samples=points;x=cx;y=cy;angle=rotation;mirror=mirrored;transformed=true;
    }
    public double Evaluate(double[] polygon) {
      if(samples==null) return constant;
      return transformed?CoverageTransformed(polygon,samples,x,y,angle,mirror):Coverage(polygon,samples);
    }
  }
  /// <summary>Evaluate prepared coverage jobs without touching PowerShell objects.</summary>
  public static double[] CoverageBatch(double[] polygon,CoverageJob[] jobs,int workers) {
    var result=new double[jobs.Length];
    Action<int> evaluate=i=>result[i]=jobs[i].Evaluate(polygon);
    if(workers<=1||jobs.Length<64) {for(int i=0;i<jobs.Length;i++) evaluate(i);}
    else System.Threading.Tasks.Parallel.For(0,jobs.Length,new System.Threading.Tasks.ParallelOptions {MaxDegreeOfParallelism=workers},evaluate);
    return result;
  }

  /// <summary>Compute independent pad center depths without shared mutable state.</summary>
  public static double[] DepthBatch(double[] xy,double[] centers,int workers) {
    if(centers.Length%2!=0) throw new ArgumentException("Pad center array mismatch");
    var result=new double[centers.Length/2];
    Action<int> evaluate=i=>result[i]=Depth(xy,centers[2*i],centers[2*i+1]);
    if(workers<=1||result.Length<64) {for(int i=0;i<result.Length;i++) evaluate(i);}
    else System.Threading.Tasks.Parallel.For(0,result.Length,new System.Threading.Tasks.ParallelOptions {MaxDegreeOfParallelism=workers},evaluate);
    return result;
  }

  /// <summary>Evaluate independent route segments against one immutable polygon.
  /// Indexed results preserve the original aggregation order and scoring.</summary>
  public static double[] RouteBatch(double[] xy,double[] segments,bool[] endpoints,int workers) {
    if(segments.Length!=endpoints.Length*4) throw new ArgumentException("Route array mismatch");
    var result=new double[endpoints.Length*2];
    Action<int> evaluate=i=>{
      int k=i*4;
      double length=Length(xy,segments[k],segments[k+1],segments[k+2],segments[k+3]);
      result[2*i]=length;
      if(length>0&&endpoints[i]&&Inside(xy,segments[k],segments[k+1])&&Inside(xy,segments[k+2],segments[k+3])) result[2*i+1]=1;
    };
    if(workers<=1||endpoints.Length<64) { for(int i=0;i<endpoints.Length;i++) evaluate(i); }
    else System.Threading.Tasks.Parallel.For(0,endpoints.Length,new System.Threading.Tasks.ParallelOptions {MaxDegreeOfParallelism=workers},evaluate);
    return result;
  }

  /// <summary>Apply the resolved affine transform to one coordinate.</summary>
  public static double TransformCoordinate(double value, double scale, double translation) { return value * scale + translation; }
  /// <summary>Compute axis-aligned bounds from interleaved X/Y coordinates.</summary>
  public static double[] Bounds(double[] xy) {
    double minX=double.PositiveInfinity,minY=double.PositiveInfinity,maxX=double.NegativeInfinity,maxY=double.NegativeInfinity;
    for(int i=0;i<xy.Length;i+=2) {
      minX=Math.Min(minX,xy[i]); maxX=Math.Max(maxX,xy[i]);
      minY=Math.Min(minY,xy[i+1]); maxY=Math.Max(maxY,xy[i+1]);
    }
    return new double[]{minX,maxX,minY,maxY};
  }
  // Preserve historical absolute tolerances; these are not unit-normalized.
  private const double BoundaryDistanceSquared = 1e-14;
  private const double ParallelCrossProductTolerance = 1e-15;
  private const double CoincidentVertexTolerance = 1e-12;
  // Three-point circular arc, traversed from A through M to B.
  // Tolerance is maximum chord sagitta in document units.
  /// <summary>Approximate a supported three-point arc using bounded chord subdivision.</summary>
  public static double[] SubdivideArc(double ax,double ay,double mx,double my,double bx,double by,double tolerance) {
    if(!(tolerance>0) || double.IsInfinity(tolerance)) throw new ArgumentException("Invalid arc tolerance");
    // Solve the circumcenter relative to A to reduce cancellation from large offsets.
    double ux=mx-ax,uy=my-ay,vx=bx-ax,vy=by-ay;
    double det=2*(ux*vy-uy*vx);
    if(det==0 || double.IsNaN(det) || double.IsInfinity(det)) throw new ArgumentException("Degenerate arc");
    double u2=ux*ux+uy*uy,v2=vx*vx+vy*vy;
    double cx=(u2*vy-v2*uy)/det,cy=(ux*v2-vx*u2)/det;
    double radius=Math.Sqrt(cx*cx+cy*cy);
    if(!(radius>0)||double.IsInfinity(radius)) throw new ArgumentException("Invalid arc radius");
    double start=Math.Atan2(-cy,-cx),mid=Math.Atan2(uy-cy,ux-cx),end=Math.Atan2(vy-cy,vx-cx);
    double turn=2*Math.PI;
    double sweep=(end-start+turn)%turn, middle=(mid-start+turn)%turn;
    // Select the signed sweep that actually passes through the middle point.
    if(middle>sweep) sweep-=turn;
    // Invert the chord sagitta formula; cap the angular step independently.
    double step=4*Math.Asin(Math.Sqrt(Math.Min(1,tolerance/(2*radius))));
    step=Math.Min(step,Math.PI/2);
    double count=Math.Ceiling(Math.Abs(sweep)/step);
    if(!(count>=1)||count>65536) throw new ArgumentException("Arc subdivision exceeds safe limit");
    int n=(int)count;
    double[] result=new double[2*(n+1)];
    result[0]=ax;result[1]=ay;
    for(int i=1;i<n;i++) {
      double angle=start+sweep*i/n;
      result[2*i]=ax+cx+radius*Math.Cos(angle);
      result[2*i+1]=ay+cy+radius*Math.Sin(angle);
    }
    result[2*n]=bx;result[2*n+1]=by;
    return result;
  }

  // Validate a simple straight-edged ring; allow one repeated closing vertex.
  /// <summary>Return a validation error for an invalid straight polygon ring.</summary>
  public static string ValidateRing(double[] xy) {
    int n=xy.Length/2;
    if (n<3 || xy.Length%2!=0) return "Too few polygon vertices";
    foreach(double v in xy) if(double.IsNaN(v)||double.IsInfinity(v)) return "Nonfinite polygon coordinate";
    if(n>3 && xy[0]==xy[2*n-2] && xy[1]==xy[2*n-1]) n--;
    double area=0;
    for(int i=0;i<n;i++) {
      int j=(i+1)%n, k=(i+2)%n;
      double ax=xy[2*i], ay=xy[2*i+1], bx=xy[2*j], by=xy[2*j+1];
      double cx=xy[2*k], cy=xy[2*k+1];
      if(ax==bx && ay==by) return "Zero-length polygon edge";
      if(Orient(ax,ay,bx,by,cx,cy)==0 && (ax-bx)*(cx-bx)+(ay-by)*(cy-by)>0) return "Adjacent overlapping polygon edges";
      area+=(ax-xy[0])*(by-xy[1])-(bx-xy[0])*(ay-xy[1]);
    }
    if(area==0 || double.IsNaN(area)||double.IsInfinity(area)) return "Invalid polygon signed area";
    for(int i=0;i<n;i++) {
      int b=(i+1)%n;
      double ax=xy[2*i],ay=xy[2*i+1],bx=xy[2*b],by=xy[2*b+1];
      for(int j=i+2;j<n;j++) {
        if(i==0 && j==n-1) continue;
        int d=(j+1)%n;
        double cx=xy[2*j],cy=xy[2*j+1],dx=xy[2*d],dy=xy[2*d+1];
        if(Math.Max(ax,bx)<Math.Min(cx,dx)||Math.Max(cx,dx)<Math.Min(ax,bx)||Math.Max(ay,by)<Math.Min(cy,dy)||Math.Max(cy,dy)<Math.Min(ay,by)) continue;
        double o1=Orient(ax,ay,bx,by,cx,cy),o2=Orient(ax,ay,bx,by,dx,dy),o3=Orient(cx,cy,dx,dy,ax,ay),o4=Orient(cx,cy,dx,dy,bx,by);
        if(OppositeOrZero(o1,o2)&&OppositeOrZero(o3,o4)) return "Intersecting polygon edges "+i+" and "+j;
      }
    }
    return null;
  }
  /// <summary>Compute the signed orientation of three points.</summary>
  private static double Orient(double ax,double ay,double bx,double by,double cx,double cy) {
    return (bx-ax)*(cy-ay)-(by-ay)*(cx-ax);
  }
  /// <summary>Test whether two orientation values have opposite signs or include zero.</summary>
  private static bool OppositeOrZero(double a,double b) {
    return (a<=0 && b>=0)||(a>=0 && b<=0);
  }

  // Strict interior test: points within the historical boundary tolerance are excluded.
  // The half-open ray crossing rule avoids counting a shared vertex twice.
  /// <summary>Test strict polygon containment, excluding the boundary.</summary>
  public static bool Inside(double[] xy, double x, double y) {
    bool inside=false;
    int n=xy.Length/2;
    for(int i=0;i<n;i++) {
      int j=(i+1)%n;
      double ax=xy[2*i], ay=xy[2*i+1], bx=xy[2*j], by=xy[2*j+1];
      double dx=bx-ax, dy=by-ay, len2=dx*dx+dy*dy;
      if(len2>0) {
        double t=Math.Max(0,Math.Min(1,((x-ax)*dx+(y-ay)*dy)/len2));
        if(Math.Pow(x-ax-t*dx,2)+Math.Pow(y-ay-t*dy,2)<BoundaryDistanceSquared) return false;
      }
      if((ay>y)!=(by>y) && x<(bx-ax)*(y-ay)/(by-ay)+ax) inside=!inside;
    }
    return inside;
  }
  // Sorted bounding-box index; preserve original record order on query.
  public sealed class BoundsIndex {
    private readonly double[] bounds;
    private readonly int[] order;
    public BoundsIndex(double[] values) {
      bounds=values; order=new int[values.Length/4];
      for(int i=0;i<order.Length;i++) order[i]=i;
      Array.Sort(order, delegate(int a,int b) {return bounds[a*4].CompareTo(bounds[b*4]);});
    }
    public int[] Query(double xmin,double xmax,double ymin,double ymax) {
      var hits=new List<int>();
      foreach(int i in order) {
        int k=i*4;
        if(bounds[k]>xmax) break;
        if(bounds[k+1]>=xmin && bounds[k+2]<=ymax && bounds[k+3]>=ymin) hits.Add(i);
      }
      hits.Sort(); return hits.ToArray();
    }
  }
  // Deterministic 16 x 16 cell-center samples in pad-local coordinates.
  /// <summary>Generate deterministic local pad sampling points.</summary>
  public static double[] LocalSamples(double w,double h,string shape,double corner) {
    var samples=new List<double>(512);
    double rr=Math.Min(w,h)/2;
    for(int i=0;i<16;i++) {
      double u=((i+0.5)/16-0.5)*w;
      for(int j=0;j<16;j++) {
        double v=((j+0.5)/16-0.5)*h;
        if(shape=="Ellipse" && (u/(w/2))*(u/(w/2))+(v/(h/2))*(v/(h/2))>1) continue;
        double radius=shape=="Obround"?rr:corner;
        if(radius>0) {
          double ex=Math.Max(0,Math.Abs(u)-(w/2-radius)), ey=Math.Max(0,Math.Abs(v)-(h/2-radius));
          if(ex*ex+ey*ey>radius*radius) continue;
        }
        samples.Add(u); samples.Add(v);
      }
    }
    return samples.ToArray();
  }
  // Polygonal approximation of supported primitive copper shapes.
  // Ellipses use 64 vertices; rounded corners use 16 intervals per quadrant.
  /// <summary>Generate a local polygon approximation of a supported pad primitive.</summary>
  public static double[] PrimitiveRing(double w,double h,string shape,double corner) {
    if(!(w>0)||!(h>0)||double.IsInfinity(w)||double.IsInfinity(h))
      throw new ArgumentException("Invalid primitive dimensions");
    if(shape=="Ellipse") {
      var ellipse=new double[128];
      for(int i=0;i<64;i++) {
        double a=2*Math.PI*i/64;
        ellipse[2*i]=w/2*Math.Cos(a);ellipse[2*i+1]=h/2*Math.Sin(a);
      }
      return ellipse;
    }
    if(shape!="Rectangle" && shape!="Obround") throw new ArgumentException("Unsupported primitive");
    double r=shape=="Obround"?Math.Min(w,h)/2:Math.Max(0,Math.Min(corner,Math.Min(w,h)/2));
    if(r==0) return new double[]{-w/2,-h/2,w/2,-h/2,w/2,h/2,-w/2,h/2};
    var ring=new List<double>();
    for(int q=0;q<4;q++) {
      double cx=(q==0||q==3?1:-1)*(w/2-r),cy=(q<2?1:-1)*(h/2-r);
      for(int i=0;i<=16;i++) {
        double a=(q+i/16.0)*Math.PI/2;
        double x=cx+r*Math.Cos(a),y=cy+r*Math.Sin(a);
        int n=ring.Count;
        if(n>=2 && Math.Abs(x-ring[n-2])<=CoincidentVertexTolerance && Math.Abs(y-ring[n-1])<=CoincidentVertexTolerance) continue;
        ring.Add(x);ring.Add(y);
      }
    }
    int count=ring.Count;
    if(Math.Abs(ring[0]-ring[count-2])<=CoincidentVertexTolerance && Math.Abs(ring[1]-ring[count-1])<=CoincidentVertexTolerance) ring.RemoveRange(count-2,2);
    return ring.ToArray();
  }
  // Sample the union of simple polygon rings on a common, bounded grid.
  // Count each cell once, even where copper surfaces overlap. This is not Boolean polygon union.
  /// <summary>Sample the union of local rings without counting overlap twice.</summary>
  public static double[] UnionSamples(double[][] rings, int resolution) {
    if(rings==null || rings.Length==0 || resolution<1 || resolution>256)
      throw new ArgumentException("Invalid union sampling input");
    double minX=double.PositiveInfinity,minY=minX,maxX=double.NegativeInfinity,maxY=maxX;
    foreach(double[] ring in rings) {
      string problem=ValidateRing(ring);
      if(!String.IsNullOrEmpty(problem)) throw new ArgumentException(problem);
      for(int i=0;i<ring.Length;i+=2) {
        minX=Math.Min(minX,ring[i]);maxX=Math.Max(maxX,ring[i]);
        minY=Math.Min(minY,ring[i+1]);maxY=Math.Max(maxY,ring[i+1]);
      }
    }
    double dx=(maxX-minX)/resolution,dy=(maxY-minY)/resolution;
    if(!(dx>0) || !(dy>0) || double.IsInfinity(dx) || double.IsInfinity(dy))
      throw new ArgumentException("Invalid union bounds");
    var result=new List<double>();
    for(int i=0;i<resolution;i++) for(int j=0;j<resolution;j++) {
      double x=minX+(i+0.5)*dx,y=minY+(j+0.5)*dy;
      foreach(double[] ring in rings) {
        if(Inside(ring,x,y)) {result.Add(x);result.Add(y);break;}
      }
    }
    return result.ToArray();
  }
  /// <summary>Rotate and translate local samples into board coordinates.</summary>
  public static double[] TransformSamples(double[] local,double x,double y,double angle) {
    double[] result=new double[local.Length];
    double c=Math.Cos(angle),sn=Math.Sin(angle);
    for(int i=0;i<local.Length;i+=2) {
      double u=local[i],v=local[i+1];
      result[i]=x+u*c-v*sn;
      result[i+1]=y+u*sn+v*c;
    }
    return result;
  }
  /// <summary>Generate transformed samples for a supported pad primitive.</summary>
  public static double[] Samples(double x,double y,double w,double h,double angle,string shape,double corner) {
    return TransformSamples(LocalSamples(w,h,shape,corner),x,y,angle);
  }
  // Transform shared local samples on demand, without allocating a per-pad array.
  /// <summary>Estimate coverage by transforming local samples during evaluation.</summary>
  public static double CoverageTransformed(double[] xy,double[] local,double x,double y,double angle) {
    return CoverageTransformed(xy,local,x,y,angle,false);
  }
  /// <summary>Reflect local X for bottom-side asymmetric copper before rotating.</summary>
  public static double CoverageTransformed(double[] xy,double[] local,double x,double y,double angle,bool mirrorX) {
    if(local.Length==0) return -1;
    double c=Math.Cos(angle),sn=Math.Sin(angle);
    int inside=0;
    for(int i=0;i<local.Length;i+=2) {
      double u=mirrorX?-local[i]:local[i],v=local[i+1];
      if(Inside(xy,x+u*c-v*sn,y+u*sn+v*c)) inside++;
    }
    return inside/(double)(local.Length/2);
  }
  /// <summary>Estimate the fraction of sample points strictly inside a polygon.</summary>
  public static double Coverage(double[] xy,double[] samples) {
    if(samples.Length==0) return -1;
    int inside=0;
    for(int i=0;i<samples.Length;i+=2) if(Inside(xy,samples[i],samples[i+1])) inside++;
    return inside/(double)(samples.Length/2);
  }
  // Minimum Euclidean distance to a finite polygon edge, using clamped projection.
  /// <summary>Measure minimum distance to a polygon boundary.</summary>
  public static double Depth(double[] xy,double x,double y) {
    double nearest=double.PositiveInfinity;
    for(int i=0;i<xy.Length;i+=2) {
      int j=(i+2)%xy.Length;
      double dx=xy[j]-xy[i],dy=xy[j+1]-xy[i+1],den=dx*dx+dy*dy;
      double t=den>0?Math.Max(0,Math.Min(1,((x-xy[i])*dx+(y-xy[i+1])*dy)/den)):0;
      double ex=x-(xy[i]+t*dx),ey=y-(xy[i+1]+t*dy);
      nearest=Math.Min(nearest,Math.Sqrt(ex*ex+ey*ey));
    }
    return nearest;
  }
  // Clip a segment by splitting at edge intersections and testing interval midpoints.
  // Returned length measures the centerline, not exact copper contact area.
  /// <summary>Measure the portion of a segment centerline inside a polygon.</summary>
  public static double Length(double[] xy,double ax,double ay,double bx,double by) {
    double dx=bx-ax,dy=by-ay,length=Math.Sqrt(dx*dx+dy*dy);
    if(length==0) return 0;
    // Most short chords do not cross a polygon edge. Allocate cuts only on demand.
    List<double> cuts=null;
    for(int i=0;i<xy.Length;i+=2) {
      int j=(i+2)%xy.Length;
      double ex=xy[j]-xy[i],ey=xy[j+1]-xy[i+1],den=dx*ey-dy*ex;
      if(Math.Abs(den)<ParallelCrossProductTolerance) continue;
      double ux=xy[i]-ax,uy=xy[i+1]-ay,t=(ux*ey-uy*ex)/den,s=(ux*dy-uy*dx)/den;
      if(t>0 && t<1 && s>=0 && s<=1) {
        if(cuts==null) {cuts=new List<double>();cuts.Add(0);cuts.Add(1);}
        cuts.Add(t);
      }
    }
    // Same midpoint and full interval length as the original [0,1] cut list.
    if(cuts==null) return Inside(xy,ax+0.5*dx,ay+0.5*dy) ? length : 0;
    cuts.Sort(); double result=0,prev=cuts[0];
    for(int i=1;i<cuts.Count;i++) {
      double next=cuts[i]; if(next==prev) continue;
      double mid=(next+prev)/2;
      if(Inside(xy,ax+mid*dx,ay+mid*dy)) result+=(next-prev)*length;
      prev=next;
    }
    return result;
  }
}
'@ -ErrorAction Stop
  $script:compiledGeometry=$true
} catch { Write-Warning "Compiled geometry unavailable; using PowerShell fallback: $($_.Exception.Message)" }
<#
.SYNOPSIS
    Test strict point containment using the interpreted geometry fallback.
.NOTES
    Boundary points are excluded; vertices are in destination units.
#>
function Test-InsidePowerShell($vertices,[double]$x,[double]$y) {
  $inside=$false
  for ($i=0;$i -lt $vertices.Count;$i++) {
    $j=($i+1)%$vertices.Count
    $a=$vertices[$i];
    $b=$vertices[$j]
    $dx=$b.X-$a.X;
    $dy=$b.Y-$a.Y
    $len2=$dx*$dx+$dy*$dy
    if ($len2 -gt 0) {
      $t=[Math]::Max(0,[Math]::Min(1,(($x-$a.X)*$dx+($y-$a.Y)*$dy)/$len2))
      if ([Math]::Pow($x-$a.X-$t*$dx,2)+[Math]::Pow($y-$a.Y-$t*$dy,2) -lt 1e-14) {return $false}
    }
    if (($a.Y -gt $y) -ne ($b.Y -gt $y)) {
      if ($x -lt ($b.X-$a.X)*($y-$a.Y)/($b.Y-$a.Y)+$a.X) {$inside=-not $inside}
    }
  }
  return $inside
}

<#
.SYNOPSIS
    Cache the current polygon as interleaved doubles for compiled geometry.
.NOTES
    Updates script-scoped cache by reference identity. Callers must not mutate
    the cached vertex collection in place.
#>
function Update-PolygonCache($vertices) {
    # Cache only the current polygon, never a board-wide collection.
    if (-not [object]::ReferenceEquals($script:lastVertices,$vertices)) {
      $script:lastVertices=$vertices
      $script:lastXY=New-Object 'double[]' ($vertices.Count*2)
      for ($i=0;$i -lt $vertices.Count;$i++) {
        $script:lastXY[2*$i]=$vertices[$i].X
        $script:lastXY[2*$i+1]=$vertices[$i].Y
      }
    }
}
<#
.SYNOPSIS
    Dispatch point containment to compiled geometry or the fallback.
.OUTPUTS
    Boolean; boundary points are excluded.
#>
function Test-Inside($vertices,[double]$x,[double]$y) {
  if ($script:compiledGeometry) {
    Update-PolygonCache $vertices
    return [PourGeometryV2]::Inside($script:lastXY,$x,$y)
  }
  return (Test-InsidePowerShell -vertices $vertices -x $x -y $y)
}
$script:lastVertices=$null
$script:lastXY=$null

# Measure exact centerline containment by splitting at polygon edge intersections.
<#
.SYNOPSIS
    Split a segment at polygon-edge intersections and sum intervals whose midpoint is inside. Return centerline length, not copper surface area.
#>
function Get-InsideLength($vertices,$a,$b) {
  if ($script:compiledGeometry) {Update-PolygonCache $vertices; return [PourGeometryV2]::Length($script:lastXY,$a.X,$a.Y,$b.X,$b.Y)}
  $dx=$b.X-$a.X;
  $dy=$b.Y-$a.Y
  $length=[Math]::Sqrt($dx*$dx+$dy*$dy)
  if ($length -eq 0) {return 0.0}
  $cuts=@(0.0,1.0)
  for ($i=0;$i -lt $vertices.Count;$i++) {
    $p=$vertices[$i];
    $q=$vertices[($i+1)%$vertices.Count]
    $ex=$q.X-$p.X;
    $ey=$q.Y-$p.Y;
    $den=$dx*$ey-$dy*$ex
    if ([Math]::Abs($den) -lt 1e-15) {continue}
    $ux=$p.X-$a.X;
    $uy=$p.Y-$a.Y
    $t=($ux*$ey-$uy*$ex)/$den;
    $s=($ux*$dy-$uy*$dx)/$den
    if ($t -gt 0 -and $t -lt 1 -and $s -ge 0 -and $s -le 1) {$cuts+=$t}
  }
  $cuts=@($cuts | Sort-Object -Unique);
  $insideLength=0.0
  for ($i=1;$i -lt $cuts.Count;$i++) {
    $mid=($cuts[$i]+$cuts[$i-1])/2
    if (Test-Inside -vertices $vertices -x ($a.X+$mid*$dx) -y ($a.Y+$mid*$dy)) {$insideLength+=($cuts[$i]-$cuts[$i-1])*$length}
  }
  return $insideLength
}
<#
.SYNOPSIS
    Resolve a ratline endpoint from stored coordinates or its pad anchor.
.PARAMETER ratline
    Ratline XML element.
.PARAMETER endpoint
    Endpoint number used to select X and Y attributes.
.PARAMETER pad
    Fallback pad evidence record when both coordinates are absent.
.OUTPUTS
    Coordinate record; incomplete or nonfinite stored coordinates throw.
#>
function Get-RatlineEndpoint($ratline,[int]$endpoint,$pad) {
  $xa="X$endpoint"
  $ya="Y$endpoint"
  if (-not $ratline.HasAttribute($xa) -and -not $ratline.HasAttribute($ya)) {return $pad}
  if (-not $ratline.HasAttribute($xa) -or -not $ratline.HasAttribute($ya)) {throw "Incomplete ratline endpoint $endpoint"}
  $x=[double]::Parse($ratline.GetAttribute($xa),$culture)
  $y=[double]::Parse($ratline.GetAttribute($ya),$culture)
  if ([double]::IsNaN($x) -or [double]::IsInfinity($x) -or [double]::IsNaN($y) -or [double]::IsInfinity($y)) {throw 'Nonfinite ratline endpoint'}
  return [pscustomobject]@{X=$x;Y=$y}
}
<#
.SYNOPSIS
    Collect supported outer-layer trace segments and layer-local same-net ratlines.
.PARAMETER doc
    Destination PCB XML, read only.
.PARAMETER pads
    Pad evidence lookup used to resolve route endpoints.
.PARAMETER layers
    Eligible outer copper layer IDs.
.OUTPUTS
    Route records containing endpoints, width, net and route identity.
#>
function Get-RouteEvidence($doc,$pads,$layers) {
  $routes=New-Object 'System.Collections.Generic.List[object]'
  $tolerance=0.001*(Get-Factor 'mm' (Get-DocumentUnit $doc))
  $routeTimer=[Diagnostics.Stopwatch]::StartNew()
  $straightCount=0; $arcCount=0; $chordCount=0; $ratCount=0
  $arcTicks=0L
  foreach ($n in $doc.SelectNodes('/Source/Board/Nets/Net')) {
    foreach ($tr in $n.SelectNodes('./Traces/Trace')) {
      $points=@($tr.SelectNodes('./Points/Point'))
      $netId=$n.GetAttribute('Id')
      $netName=$n.SelectSingleNode('./Name').InnerText
      $traceId=$tr.GetAttribute('Id')
      $padA=if ($tr.GetAttribute('Connected1') -in @('Pad','0')) {$tr.GetAttribute('Object1')+':'+$tr.GetAttribute('SubObject1')} else {''}
      $padB=if ($tr.GetAttribute('Connected2') -in @('Pad','0')) {$tr.GetAttribute('Object2')+':'+$tr.GetAttribute('SubObject2')} else {''}
      # Direct connectivity requires both pad references to agree with the owning net.
      if ($padA -and $pads.ContainsKey($padA) -and $pads[$padA].Net -ne $netId) {
        Report "WARNING trace $traceId endpoint 1 conflicts with owning net; direct connectivity disabled"
        $padA=''
      }
      if ($padB -and $pads.ContainsKey($padB) -and $pads[$padB].Net -ne $netId) {
        Report "WARNING trace $traceId endpoint 2 conflicts with owning net; direct connectivity disabled"
        $padB=''
      }
      if ($padA -and -not $pads.ContainsKey($padA)) {$padA=''}
      if ($padB -and -not $pads.ContainsKey($padB)) {$padB=''}
      if ($points.Count -lt 2) {continue}
      $directLayer=$points[1].GetAttribute('Lay')
      $direct=$padA -and $padB -and $directLayer -in $layers -and
        $directLayer -in $pads[$padA].Layers -and $directLayer -in $pads[$padB].Layers
      $firstSegment=$routes.Count
      for ($i=1;$i -lt $points.Count;$i++) {
        $p=$points[$i-1]
        $q=$points[$i]
        $layerId=$q.GetAttribute('Lay')
        $eligible=$layerId -in $layers -and $q.GetAttribute('Jumper') -in @('','0')
        if ($layerId -ne $directLayer -or -not $eligible) {$direct=$false}
        $ax=[double]::Parse($p.GetAttribute('X'),$culture)
        $ay=[double]::Parse($p.GetAttribute('Y'),$culture)
        $bx=[double]::Parse($q.GetAttribute('X'),$culture)
        $by=[double]::Parse($q.GetAttribute('Y'),$culture)
        $isArc=$q.GetAttribute('Arc') -eq 'Y'
        if ($isArc) {
          if ($i+1 -ge $points.Count) {$direct=$false;Report "WARNING trace $traceId has incomplete arc";break}
          $endPoint=$points[$i+1]
          $i++
          # Only reconstruct arcs with consistent segment attributes.
          $consistent=$endPoint.GetAttribute('Arc') -ne 'Y'
          foreach ($attr in @('Lay','Width','Jumper')) {
            if ($q.GetAttribute($attr) -ne $endPoint.GetAttribute($attr)) {$consistent=$false}
          }
          if (-not $eligible) {continue}
          if (-not $consistent -or -not $script:compiledGeometry) {$direct=$false;Report "WARNING trace $traceId arc omitted: unsupported attributes or geometry fallback";continue}
          $arcStart=[Diagnostics.Stopwatch]::GetTimestamp()
          try {
            $coords=[PourGeometryV2]::SubdivideArc($ax,$ay,$bx,$by,[double]::Parse($endPoint.GetAttribute('X'),$culture),[double]::Parse($endPoint.GetAttribute('Y'),$culture),$tolerance)
          } catch {$direct=$false;Report "WARNING trace $traceId arc omitted: $($_.Exception.Message)";continue}
          finally {$arcTicks+=([Diagnostics.Stopwatch]::GetTimestamp()-$arcStart)}
          $arcCount++
          $chordCount+=($coords.Length/2-1)
        } else {
          if (-not $eligible) {continue}
          $coords=[double[]]@($ax,$ay,$bx,$by)
          $straightCount++
        }
        $width=[double]::Parse($q.GetAttribute('Width'),$culture)
        # Adjacent chords share an immutable endpoint instead of allocating it twice.
        $start=[pscustomobject]@{X=$coords[0];Y=$coords[1]}
        for ($j=2;$j -lt $coords.Length;$j+=2) {
          $end=[pscustomobject]@{X=$coords[$j];Y=$coords[$j+1]}
          $routes.Add([pscustomobject]@{Net=$netId;Name=$netName;Kind='Trace';Id=$traceId;Layer=$layerId;PadA='';PadB='';ArcSubdivision=$isArc;A=$start;B=$end;Width=$width})
          $start=$end
        }
      }
      # A fragment clipped from a mixed-layer or interrupted route is not a direct pad connection.
      if ($direct) {
        for ($i=$firstSegment;$i -lt $routes.Count;$i++) {
          $routes[$i].PadA=$padA
          $routes[$i].PadB=$padB
        }
      }
    }
  }
  foreach ($rl in $doc.SelectNodes('/Source/Board/Ratlines/Ratline')) {
    $k1=$rl.GetAttribute('Comp1')+':'+$rl.GetAttribute('Pad1');
    $k2=$rl.GetAttribute('Comp2')+':'+$rl.GetAttribute('Pad2')
    if (!$pads.ContainsKey($k1) -or !$pads.ContainsKey($k2)) {continue}
    $a=$pads[$k1];
    $b=$pads[$k2]
    if ($a.Net -ne $b.Net) {continue}
    foreach ($layerId in $layers) {
      if ($layerId -notin $a.Layers -or $layerId -notin $b.Layers) {continue}
      $ratCount++
      $routes.Add([pscustomobject]@{Net=$a.Net;Name=$a.Name;Kind='Ratline';Id=$rl.GetAttribute('Id');Layer=$layerId;PadA=$k1;PadB=$k2;A=(Get-RatlineEndpoint -ratline $rl -endpoint 1 -pad $a);B=(Get-RatlineEndpoint -ratline $rl -endpoint 2 -pad $b);Width=0.0})
    }
  }
  $routeTimer.Stop()
  $arcMs=1000.0*$arcTicks/[Diagnostics.Stopwatch]::Frequency
  Report ('Route evidence profile: straight={0}; arcs={1}; arcChords={2}; ratlines={3}; buildMs={4:F1}; subdivisionMs={5:F1}' -f $straightCount,$arcCount,$chordCount,$ratCount,$routeTimer.Elapsed.TotalMilliseconds,$arcMs)
  return $routes
}
<#
.SYNOPSIS
    Reject disjoint bounding boxes before clipping centerlines. Aggregate contained length, estimated strip area and internal endpoint counts by net.
#>
function Get-RouteMetric($vertices,$routes,$xs,$ys,$containedRoutes,$preparedBatch=$null) {
  $metrics=@{}
  # All segments in this evaluation use the same immutable polygon.
  $compiled=$script:compiledGeometry
  if ($compiled) {Update-PolygonCache $vertices; $xy=$script:lastXY}
  $batch=$preparedBatch
  if ($null -eq $batch -and $compiled -and $routes.Count -ge 64) {
    $segments=New-Object 'System.Collections.Generic.List[double]'
    $endpoints=New-Object 'System.Collections.Generic.List[bool]'
    $candidates=New-Object 'System.Collections.Generic.List[object]'
    foreach ($route in $routes) {
      if ([Math]::Max($route.A.X,$route.B.X) -lt $xs.Minimum -or [Math]::Min($route.A.X,$route.B.X) -gt $xs.Maximum -or [Math]::Max($route.A.Y,$route.B.Y) -lt $ys.Minimum -or [Math]::Min($route.A.Y,$route.B.Y) -gt $ys.Maximum) {continue}
      $segments.Add([double]$route.A.X); $segments.Add([double]$route.A.Y); $segments.Add([double]$route.B.X); $segments.Add([double]$route.B.Y)
      $endpoints.Add(($route.Kind -ne 'Trace' -or -not $route.ArcSubdivision))
      $candidates.Add($route)
    }
    $workers=if ($MaxThreads -eq 0) {[int][Math]::Max(1,[Math]::Min(16,[Math]::Floor([Environment]::ProcessorCount*0.75)))} else {$MaxThreads}
    $batch=[PourGeometryV2]::RouteBatch($xy,$segments.ToArray(),$endpoints.ToArray(),$workers)
    $routes=$candidates
  }
  $batchIndex=-1
  foreach ($route in $routes) {
    $batchIndex++
    if ([Math]::Max($route.A.X,$route.B.X) -lt $xs.Minimum -or [Math]::Min($route.A.X,$route.B.X) -gt $xs.Maximum -or [Math]::Max($route.A.Y,$route.B.Y) -lt $ys.Minimum -or [Math]::Min($route.A.Y,$route.B.Y) -gt $ys.Maximum) {continue}
    $len=if ($null -ne $batch) {$batch[2*$batchIndex]} elseif ($compiled) {[PourGeometryV2]::Length($xy,$route.A.X,$route.A.Y,$route.B.X,$route.B.Y)} else {Get-InsideLength -vertices $vertices -a $route.A -b $route.B}
    if ($len -le 0) {continue}
    $containedRoutes.Add($route)
    if (!$metrics.ContainsKey($route.Net)) {$metrics[$route.Net]=[pscustomobject]@{Name=$route.Name;Net=$route.Net;TraceLength=0.0;Area=0.0;RatLength=0.0;InternalRat=0;InternalTrace=0;Ids=(New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase))}}
    $entry=$metrics[$route.Net]
    # Subdivision endpoints are artificial and never count as internal trace endpoints.
    # Avoid two point-in-polygon tests per arc segment when their result cannot contribute.
    $both=$false
    if ($route.Kind -ne 'Trace' -or -not $route.ArcSubdivision) {
      $both=if ($null -ne $batch) {$batch[2*$batchIndex+1] -eq 1} elseif ($compiled) {
        [PourGeometryV2]::Inside($xy,$route.A.X,$route.A.Y) -and [PourGeometryV2]::Inside($xy,$route.B.X,$route.B.Y)
      } else {
        (Test-Inside -vertices $vertices -x $route.A.X -y $route.A.Y) -and (Test-Inside -vertices $vertices -x $route.B.X -y $route.B.Y)
      }
    }
    if ($route.Kind -eq 'Trace') {
      $entry.TraceLength+=$len
      $entry.Area+=$len*$route.Width
      if ($both) {$entry.InternalTrace++}
    } else {
      $entry.RatLength+=$len
      if ($both) {$entry.InternalRat++}
    }
    $routeKey=$route.Kind+':'+$route.Id
    [void]$entry.Ids.Add($routeKey)
  }
  return $metrics
}

<#
.SYNOPSIS
    Return the minimum Euclidean distance from a pad center to any polygon edge using a clamped segment projection.
#>
function Get-PadEdgeDepth($vertices,$pad) {
  if ($script:compiledGeometry) {Update-PolygonCache $vertices; return [PourGeometryV2]::Depth($script:lastXY,$pad.X,$pad.Y)}
  $nearest=[double]::PositiveInfinity
  for ($i=0;$i -lt $vertices.Count;$i++) {
    $a=$vertices[$i];
    $b=$vertices[($i+1)%$vertices.Count]
    $dx=$b.X-$a.X;
    $dy=$b.Y-$a.Y;
    $den=$dx*$dx+$dy*$dy
    $t=0.0
    if ($den -gt 0) {$t=[Math]::Max(0.0,[Math]::Min(1.0,(($pad.X-$a.X)*$dx+($pad.Y-$a.Y)*$dy)/$den))}
    $ex=$pad.X-($a.X+$t*$dx);
    $ey=$pad.Y-($a.Y+$t*$dy)
    $nearest=[Math]::Min($nearest,[Math]::Sqrt($ex*$ex+$ey*$ey))
  }
  return $nearest
}
<#
.SYNOPSIS
    Estimate the fraction of a pad copper surface contained by a pour.
.DESCRIPTION
    Deterministic cell-center sampling accounts for supported local offsets
    and compound surfaces. Unsupported geometry retains center-only evidence.
.OUTPUTS
    Double fraction, or -1 when coverage cannot be estimated.
#>
function Get-PadCoverage($vertices,$pad,$xs,$ys,[switch]$Prepare) {
  $p=$pad.Surface
  # Compound coverage is available only when every constituent shape is supported.
  if ($p -and $p.CoverageTemplate.HasTerminals) {
    $ct=$p.CoverageTemplate
    if (-not $script:compiledGeometry -or -not $ct.CompoundSamples) {if ($Prepare) {return (New-Object 'PourGeometryV2+CoverageJob' -ArgumentList ([double]-1))}; return -1.0}
    $radius=$ct.CompoundRadius
    if ($pad.X+$radius -lt $xs.Minimum -or $pad.X-$radius -gt $xs.Maximum -or $pad.Y+$radius -lt $ys.Minimum -or $pad.Y-$radius -gt $ys.Maximum) {if ($Prepare) {return (New-Object 'PourGeometryV2+CoverageJob' -ArgumentList ([double]0))}; return 0.0}
    Update-PolygonCache $vertices
    if ($Prepare) {return [PourGeometryV2+CoverageJob]::new($ct.CompoundSamples,$pad.X,$pad.Y,$p.Angle,$p.MirrorX)}
    return [PourGeometryV2]::CoverageTransformed($script:lastXY,$ct.CompoundSamples,$pad.X,$pad.Y,$p.Angle,$p.MirrorX)
  }
  if ($p -and $p.Shape -eq 'Polygon') {
    $ct=$p.CoverageTemplate
    if (-not $script:compiledGeometry -or -not $ct.PolygonSamples) {if ($Prepare) {return (New-Object 'PourGeometryV2+CoverageJob' -ArgumentList ([double]-1))}; return -1.0}
    $cx=$pad.X+$p.DeltaX; $cy=$pad.Y+$p.DeltaY
    $radius=$ct.PolygonRadius
    if ($cx+$radius -lt $xs.Minimum -or $cx-$radius -gt $xs.Maximum -or $cy+$radius -lt $ys.Minimum -or $cy-$radius -gt $ys.Maximum) {if ($Prepare) {return (New-Object 'PourGeometryV2+CoverageJob' -ArgumentList ([double]0))}; return 0.0}
    Update-PolygonCache $vertices
    if ($Prepare) {return [PourGeometryV2+CoverageJob]::new($ct.PolygonSamples,$cx,$cy,$p.Angle,$p.MirrorX)}
    return [PourGeometryV2]::CoverageTransformed($script:lastXY,$ct.PolygonSamples,$cx,$cy,$p.Angle,$p.MirrorX)
  }
  if (-not $p -or $p.W -le 0 -or $p.H -le 0 -or $p.Shape -notin @('Rectangle','Ellipse','Obround')) {if ($Prepare) {return (New-Object 'PourGeometryV2+CoverageJob' -ArgumentList ([double]-1))}; return -1.0}
  if (-not $p.PSObject.Properties['CoverageTemplate']) {throw 'Missing shared coverage template'}
  $ct=$p.CoverageTemplate
  $cx=$pad.X+$p.DeltaX
  $cy=$pad.Y+$p.DeltaY
  $radius=[Math]::Sqrt($p.W*$p.W+$p.H*$p.H)/2
  if ($cx+$radius -lt $xs.Minimum -or $cx-$radius -gt $xs.Maximum -or $cy+$radius -lt $ys.Minimum -or $cy-$radius -gt $ys.Maximum) {if ($Prepare) {return (New-Object 'PourGeometryV2+CoverageJob' -ArgumentList ([double]0))}; return 0.0}
  $c=[Math]::Cos($p.Angle); $sn=[Math]::Sin($p.Angle)
  if (-not $ct.PSObject.Properties['CornerRadius']) {
    $corner=0.0
    if ($p.Shape -eq 'Rectangle' -and $p.Stack.HasAttribute('Corner')) {
      $corner=[Math]::Min($p.W,$p.H)*[double]::Parse($p.Stack.GetAttribute('Corner'),$culture)/100
      $corner=[Math]::Max(0,[Math]::Min([Math]::Min($p.W,$p.H)/2,$corner))
    }
    $ct | Add-Member -NotePropertyName CornerRadius -NotePropertyValue $corner
  }
  $corner=$ct.CornerRadius
  if ($script:compiledGeometry) {
    Update-PolygonCache $vertices
    if (-not $pad.PSObject.Properties['CompiledSamples']) {
      if (-not $ct.PSObject.Properties['LocalSamples']) {
        $localSamples=[PourGeometryV2]::LocalSamples($p.W,$p.H,$p.Shape,$corner)
        $ct | Add-Member -NotePropertyName LocalSamples -NotePropertyValue $localSamples
      }
      $samples=[PourGeometryV2]::TransformSamples($ct.LocalSamples,$cx,$cy,$p.Angle)
      $pad | Add-Member -NotePropertyName CompiledSamples -NotePropertyValue $samples
    }
    if ($Prepare) {return [PourGeometryV2+CoverageJob]::new([double[]]$pad.CompiledSamples)}
    return [PourGeometryV2]::Coverage($script:lastXY,$pad.CompiledSamples)
  }
  $total=0; $inside=0
  for ($i=0;$i -lt 16;$i++) {
    $u=(($i+0.5)/16-0.5)*$p.W
    for ($j=0;$j -lt 16;$j++) {
      $v=(($j+0.5)/16-0.5)*$p.H
      if ($p.Shape -eq 'Ellipse' -and (($u/($p.W/2))*($u/($p.W/2))+($v/($p.H/2))*($v/($p.H/2))) -gt 1) {continue}
      if ($p.Shape -eq 'Obround') {
        $rr=[Math]::Min($p.W,$p.H)/2
        $ex=[Math]::Max(0,[Math]::Abs($u)-($p.W/2-$rr))
        $ey=[Math]::Max(0,[Math]::Abs($v)-($p.H/2-$rr))
        if ($ex*$ex+$ey*$ey -gt $rr*$rr) {continue}
      }
      if ($corner -gt 0) {
        $ex=[Math]::Max(0,[Math]::Abs($u)-($p.W/2-$corner))
        $ey=[Math]::Max(0,[Math]::Abs($v)-($p.H/2-$corner))
        if ($ex*$ex+$ey*$ey -gt $corner*$corner) {continue}
      }
      $total++
      if (Test-Inside -vertices $vertices -x ($cx+$u*$c-$v*$sn) -y ($cy+$u*$sn+$v*$c)) {$inside++}
    }
  }
  if ($total -eq 0) {if ($Prepare) {return (New-Object 'PourGeometryV2+CoverageJob' -ArgumentList ([double]-1))}; return -1.0}
  return ($inside/[double]$total)
}
# Build conservative bounds once. Unsupported pads retain their center evidence.
<#
.SYNOPSIS
    Build a conservative spatial lookup for pad or route evidence.
.PARAMETER records
    Evidence records in destination coordinates.
.PARAMETER Routes
    Interpret records as routes rather than pads.
.OUTPUTS
    Record collection and optional compiled bounds index.
#>
function New-EvidenceIndex($records,[switch]$Routes) {
  $records=@($records)
  $index=$null
  if ($script:compiledGeometry) {
    $bounds=New-Object 'double[]' ($records.Count*4)
    for ($i=0;$i -lt $records.Count;$i++) {
      $v=$records[$i]; $k=$i*4
      if ($Routes) {
        $bounds[$k]=[Math]::Min($v.A.X,$v.B.X)
        $bounds[$k+1]=[Math]::Max($v.A.X,$v.B.X)
        $bounds[$k+2]=[Math]::Min($v.A.Y,$v.B.Y)
        $bounds[$k+3]=[Math]::Max($v.A.Y,$v.B.Y)
      } else {
        $radius=0.0
        if ($v.Surface -and $v.Surface.W -gt 0 -and $v.Surface.H -gt 0) {
          $radius=[Math]::Sqrt($v.Surface.W*$v.Surface.W+$v.Surface.H*$v.Surface.H)/2
        }
        if ($v.Surface -and $v.Surface.CoverageTemplate.PSObject.Properties['PolygonRadius']) {
          $radius=[Math]::Max($radius,$v.Surface.CoverageTemplate.PolygonRadius)
        }
        $cx=$v.X; $cy=$v.Y
        if ($v.Surface) {$cx+=$v.Surface.DeltaX; $cy+=$v.Surface.DeltaY}
        if ($v.Surface -and $v.Surface.CoverageTemplate.PSObject.Properties['CompoundRadius']) {
          $radius=[Math]::Max($radius,$v.Surface.CoverageTemplate.CompoundRadius)
          $cx=$v.X; $cy=$v.Y
        }
        $bounds[$k]=[Math]::Min($v.X,$cx-$radius); $bounds[$k+1]=[Math]::Max($v.X,$cx+$radius)
        $bounds[$k+2]=[Math]::Min($v.Y,$cy-$radius); $bounds[$k+3]=[Math]::Max($v.Y,$cy+$radius)
      }
    }
    $index=New-Object 'PourGeometryV2+BoundsIndex' -ArgumentList (,$bounds)
  }
  return [pscustomobject]@{Records=$records;Index=$index}
}
<#
.SYNOPSIS
    Retrieve evidence whose conservative bounds overlap a query rectangle.
.NOTES
    Without a compiled index, returns all records; callers still apply exact tests.
#>
function Get-NearbyEvidence($index,$xs,$ys) {
  if ($null -eq $index.Index) {return $index.Records}
  foreach ($i in $index.Index.Query($xs.Minimum,$xs.Maximum,$ys.Minimum,$ys.Maximum)) {$index.Records[$i]}
}
<#
.SYNOPSIS
    Build independent pad and route indexes for each supported copper face.
.PARAMETER IncludeRoutes
    Index routes for geometric net inference. Alignment only needs pad indexes.
#>
function New-LayerEvidenceIndex($Pads,$Routes,$Layers,[switch]$IncludeRoutes) {
  $indexes=@{}
  foreach ($layerId in $Layers) {
    $layerPads=@($Pads.Values | Where-Object {$layerId -in $_.Layers})
    $routeIndex=if ($IncludeRoutes) {New-EvidenceIndex @($Routes | Where-Object {$_.Layer -eq $layerId}) -Routes}
    $indexes[$layerId]=[pscustomobject]@{Pads=(New-EvidenceIndex $layerPads);Routes=$routeIndex}
  }
  return $indexes
}
<#
.SYNOPSIS
    Collect one immutable-by-convention evidence snapshot for both net classifiers.
.DESCRIPTION
    Spatial indexes supply nearby pads and routes. Groups represent enclosed electrical
    anchors; coverage represents sampled copper overlap. Metrics contain clipped route
    lengths and estimated copper area. Connected contains qualifying endpoint evidence.
    Neither classifier may modify destination PCB objects.
#>
$script:routeProfile=@{IndexTicks=0L;MetricTicks=0L;ConnectivityTicks=0L;Candidates=0L;Contained=0L;Pours=0L}
<#
.SYNOPSIS
    Collect evidence once for both GENA classifiers.
.DESCRIPTION
    Enclosed anchors, sampled coverage, clipped routes and connectivity are
    distinct evidence categories. Uses script-scoped indexes and updates
    route profiling counters. Destination PCB objects remain read only.
.OUTPUTS
    Shared evidence record consumed by both classifiers.
#>
function New-PourEvidenceContext($pour) {
  $vertices=@($pour.SelectNodes('./Points/Point') | ForEach-Object { [pscustomobject]@{X=[double]::Parse($_.GetAttribute('X'),$culture);Y=[double]::Parse($_.GetAttribute('Y'),$culture)} })
  $xs=$vertices | Measure-Object X -Minimum -Maximum
  $ys=$vertices | Measure-Object Y -Minimum -Maximum
  $lay=$pour.GetAttribute('Lay')
  $indexes=$script:layerEvidence[$lay]
  $nearPads=@(Get-NearbyEvidence -index $indexes.Pads -xs $xs -ys $ys)
  $profileStart=[Diagnostics.Stopwatch]::GetTimestamp()
  $routes=@(Get-NearbyEvidence -index $indexes.Routes -xs $xs -ys $ys)
  $script:routeProfile.IndexTicks+=([Diagnostics.Stopwatch]::GetTimestamp()-$profileStart)
  $script:routeProfile.Candidates+=$routes.Count
  $script:routeProfile.Pours++
  $hits=@(foreach ($pad in $nearPads) {
    if ($pad.X -ge $xs.Minimum -and $pad.X -le $xs.Maximum -and $pad.Y -ge $ys.Minimum -and $pad.Y -le $ys.Maximum -and (Test-Inside -vertices $vertices -x $pad.X -y $pad.Y)) {$pad}
  })
  $groups=@($hits | Group-Object Net | Sort-Object Count -Descending)
  return [pscustomobject]@{Vertices=$vertices;Xs=$xs;Ys=$ys;Lay=$lay;NearPads=$nearPads;Routes=$routes;Hits=$hits;Groups=$groups}
}

<#
.SYNOPSIS
    Aggregate prepared destination evidence using the existing GENA scoring inputs.
#>
function New-PourNumericJob($context) {
  # Prepare all mutable pad caches on the caller thread before scheduling.
  $vertices=$context.Vertices; $xs=$context.Xs; $ys=$context.Ys
  Update-PolygonCache $vertices
  $polygon=$script:lastXY
  $segments=New-Object 'System.Collections.Generic.List[double]'
  $flags=New-Object 'System.Collections.Generic.List[bool]'
  foreach ($route in $context.Routes) {
    $segments.Add([double]$route.A.X); $segments.Add([double]$route.A.Y)
    $segments.Add([double]$route.B.X); $segments.Add([double]$route.B.Y)
    $flags.Add(($route.Kind -ne 'Trace' -or -not $route.ArcSubdivision))
  }
  $centers=New-Object 'System.Collections.Generic.List[double]'
  foreach ($group in $context.Groups) {
    foreach ($pad in $group.Group) {$centers.Add([double]$pad.X); $centers.Add([double]$pad.Y)}
  }
  $pads=[PourGeometryV2+CoverageJob[]]@(foreach ($pad in $context.NearPads) {Get-PadCoverage -vertices $vertices -pad $pad -xs $xs -ys $ys -Prepare})
  return [PourGeometryV2+PourEvidenceJob]::new($polygon,$segments.ToArray(),$flags.ToArray(),$centers.ToArray(),$pads)
}

<#
.SYNOPSIS
    Aggregate numeric evidence in original route, group and pad order.
#>
function Get-SharedPourEvidence($pour,$context=$null,$numeric=$null) {
  if ($null -eq $context) {$context=New-PourEvidenceContext $pour}
  $vertices=$context.Vertices; $xs=$context.Xs; $ys=$context.Ys; $lay=$context.Lay
  $nearPads=$context.NearPads; $routes=$context.Routes; $hits=$context.Hits; $groups=$context.Groups
  $details=($groups | ForEach-Object {"$($_.Group[0].Name)=$($_.Count)"}) -join ', '
  $location="center=($(Num (($xs.Minimum+$xs.Maximum)/2)), $(Num (($ys.Minimum+$ys.Maximum)/2))); bounds X=$(Num $xs.Minimum)..$(Num $xs.Maximum), Y=$(Num $ys.Minimum)..$(Num $ys.Maximum)"
  $padDetails=@(foreach ($group in $groups) {
    $refs=($group.Group | Sort-Object RefDes,PadId | ForEach-Object {"$($_.RefDes) padId=$($_.PadId) at ($(Num $_.X),$(Num $_.Y))"}) -join '; '
    "$($group.Group[0].Name) (NetId=$($group.Name), centers=$($group.Count)): $refs"
  })
  $depthBatch=$null
  $depthIndex=0
  if ($null -ne $numeric) {$depthBatch=$numeric.Depths}
  elseif ($script:compiledGeometry -and $hits.Count -ge 64) {
    Update-PolygonCache $vertices
    $centers=New-Object 'System.Collections.Generic.List[double]'
    foreach ($group in $groups) {
      foreach ($pad in $group.Group) {$centers.Add([double]$pad.X); $centers.Add([double]$pad.Y)}
    }
    $workers=if ($MaxThreads -eq 0) {[int][Math]::Max(1,[Math]::Min(16,[Math]::Floor([Environment]::ProcessorCount*0.75)))} else {$MaxThreads}
    $depthBatch=[PourGeometryV2]::DepthBatch($script:lastXY,$centers.ToArray(),$workers)
  }
  $depths=@(foreach ($group in $groups) {
    $depth=if ($null -ne $depthBatch) {
      $values=for ($i=0;$i -lt $group.Count;$i++) {$depthBatch[$depthIndex]; $depthIndex++}
      ($values | Measure-Object -Average).Average
    } else {($group.Group | ForEach-Object {Get-PadEdgeDepth $vertices $_} | Measure-Object -Average).Average}
    [pscustomobject]@{Group=$group;Depth=$depth}
  })
  $depths=@($depths | Sort-Object Depth -Descending)
  $padDetails+=@(foreach ($candidate in $depths) {"Boundary depth: $($candidate.Group.Group[0].Name); mean nearest-edge distance=$(Num $candidate.Depth)"})
  $containedRoutes=New-Object 'System.Collections.Generic.List[object]'
  $profileStart=[Diagnostics.Stopwatch]::GetTimestamp()
  $preparedRoutes=if ($null -ne $numeric) {,$numeric.Routes} else {$null}
  $metrics=Get-RouteMetric -vertices $vertices -routes $routes -xs $xs -ys $ys -containedRoutes $containedRoutes -preparedBatch $preparedRoutes
  $script:routeProfile.MetricTicks+=([Diagnostics.Stopwatch]::GetTimestamp()-$profileStart)
  $script:routeProfile.Contained+=$containedRoutes.Count
  $routeDetails=@(foreach ($entry in ($metrics.Values | Sort-Object Net)) {
    "$($entry.Name): trace length=$(Num $entry.TraceLength); estimated strip area=$(Num $entry.Area); ratline length=$(Num $entry.RatLength); internal ratlines=$($entry.InternalRat); internal trace segments=$($entry.InternalTrace); IDs=$(($entry.Ids | Sort-Object -Unique) -join ',')"
  })
  $unsupportedCoverage=New-Object 'System.Collections.Generic.List[string]'
  $coverageBatch=$null
  $coverageIndex=0
  if ($null -ne $numeric) {$coverageBatch=$numeric.Coverages}
  elseif ($script:compiledGeometry -and $nearPads.Count -ge 64) {
    Update-PolygonCache $vertices
    $jobs=[PourGeometryV2+CoverageJob[]]@(foreach ($pad in $nearPads) {Get-PadCoverage -vertices $vertices -pad $pad -xs $xs -ys $ys -Prepare})
    $workers=if ($MaxThreads -eq 0) {[int][Math]::Max(1,[Math]::Min(16,[Math]::Floor([Environment]::ProcessorCount*0.75)))} else {$MaxThreads}
    $coverageBatch=[PourGeometryV2]::CoverageBatch($script:lastXY,$jobs,$workers)
  }
  $coverage=@(foreach ($pad in $nearPads) {
    $fraction=if ($null -ne $coverageBatch) {$coverageBatch[$coverageIndex]; $coverageIndex++} else {Get-PadCoverage -vertices $vertices -pad $pad -xs $xs -ys $ys}
    if ($fraction -lt 0) {
      $shape=if ($pad.Surface) {if ($pad.Surface.CoverageTemplate.HasTerminals) {'compound terminal geometry'} else {$pad.Surface.Shape}} else {'missing stack'}
      $unsupportedCoverage.Add("Coverage unavailable: $($pad.RefDes) padId=$($pad.PadId) $($pad.Name); shape=$shape")
    }
    if ($fraction -ge 0.15) {
      [pscustomobject]@{Pad=$pad;Net=$pad.Net;Fraction=$fraction}
    }
  })
  $padDetails+=@(foreach ($entry in $coverage) {"Estimated pad coverage: $($entry.Pad.RefDes) padId=$($entry.Pad.PadId) $($entry.Pad.Name): $([Math]::Round(100*$entry.Fraction,1))%"})
  if ($unsupportedCoverage.Count -gt 0) {
    $padDetails+= "Coverage unavailable for $($unsupportedCoverage.Count) nearby pads; center evidence retained."
    if ($VerbosePreference -eq 'Continue') {$padDetails+= $unsupportedCoverage.ToArray()}
  }
  $coverageGroups=@($coverage | Where-Object {$_.Fraction -ge 0.40} | Group-Object Net)
  $profileStart=[Diagnostics.Stopwatch]::GetTimestamp()
  $connected=@(foreach ($cg in $coverageGroups) {
    if ($cg.Count -lt 2 -or -not $metrics.ContainsKey($cg.Name)) {continue}
    if (@($cg.Group | Where-Object {$_.Fraction -ge 0.70}).Count -eq 0) {continue}
    $keys=@($cg.Group | ForEach-Object {$_.Pad.Key})
    $direct=@($containedRoutes | Where-Object {
      $_.Net -eq $cg.Name -and $_.PSObject.Properties['PadA'] -and $_.PadA -in $keys -and $_.PadB -in $keys -and $_.PadA -ne $_.PadB
    })
    $rat=@($direct | Where-Object {$_.Kind -eq 'Ratline'})
    $trace=@($direct | Where-Object {$_.Kind -eq 'Trace'})
    if ($rat.Count -gt 0 -or $trace.Count -gt 0) {
      [pscustomobject]@{Group=$cg;Rat=$rat;Trace=$trace}
    }
  })
  $script:routeProfile.ConnectivityTicks+=([Diagnostics.Stopwatch]::GetTimestamp()-$profileStart)
  return [pscustomobject]@{vertices=$vertices;xs=$xs;ys=$ys;lay=$lay;hits=$hits;groups=$groups;details=$details;location=$location;padDetails=$padDetails;depths=$depths;metrics=$metrics;routeDetails=$routeDetails;coverage=$coverage;coverageGroups=$coverageGroups;connected=$connected;containedRoutes=$containedRoutes}
}

<#
.SYNOPSIS
    Evaluate the legacy rule-based GENA classifier for diagnostic comparison.
#>
function Invoke-GeometricEvidenceNetAssignment($shared) {
  $xs=$shared.xs
  $ys=$shared.ys
  $hits=$shared.hits
  $groups=$shared.groups
  $details=$shared.details
  $location=$shared.location
  $padDetails=$shared.padDetails
  $depths=$shared.depths
  $metrics=$shared.metrics
  $routeDetails=$shared.routeDetails
  $connected=$shared.connected
  # Require two distinct pad centers and a 2:1 lead over the next candidate.
  if ($groups.Count -gt 0 -and $groups[0].Count -ge 2 -and ($groups.Count -eq 1 -or $groups[0].Count -ge 2*$groups[1].Count)) {
    return [pscustomobject]@{Id=$groups[0].Name;Name=$groups[0].Group[0].Name;Details=$details;Location=$location;PadDetails=$padDetails;RouteDetails=$routeDetails;Competing=($groups.Count -gt 1);Reason='At least two centers and 2:1 lead'}
  }
  $ratCandidates=@($connected | Where-Object {$_.Rat.Count -gt 0})
  $traceCandidates=@($connected | Where-Object {$_.Trace.Count -gt 0})
  $winner=$null
  $reason=''
  if ($ratCandidates.Count -eq 1) {
    $winner=$ratCandidates[0].Group
    $reason='Unique same-net ratline connects substantially covered pads; review required'
  } elseif ($ratCandidates.Count -eq 0 -and $traceCandidates.Count -eq 1) {
    $winner=$traceCandidates[0].Group
    $reason='Unique direct same-net pad-to-pad trace with substantial estimated pad coverage; review required'
  }
  foreach ($candidate in $connected) {
    $padDetails+= "Coverage connectivity: NetId=$($candidate.Group.Name); ratlines=$(@($candidate.Rat | ForEach-Object {$_.Id}) -join ','); traces=$(@($candidate.Trace | ForEach-Object {$_.Id} | Sort-Object -Unique) -join ',')"
  }
  if ($winner) {
    return [pscustomobject]@{Id=$winner.Name;Name=$winner.Group[0].Pad.Name;Details=$details;Location=$location;PadDetails=$padDetails;RouteDetails=$routeDetails;Competing=$true;Reason=$reason}
  }
  if ($ratCandidates.Count -gt 1 -or $traceCandidates.Count -gt 1) {
    return [pscustomobject]@{Id='-1';Name='Unassigned';Details=$details;Location=$location;PadDetails=$padDetails;RouteDetails=$routeDetails;Competing=$true;Reason='Multiple qualifying coverage connectivity candidates; review required'}
  }
  # Only resolve weak pad evidence when a unique internal ratline supports an enclosed pad.
  $supported=@($groups | Where-Object {$metrics.ContainsKey($_.Name) -and $metrics[$_.Name].InternalRat -gt 0})
  if ($supported.Count -eq 1) {
    $winner=$supported[0]
    return [pscustomobject]@{Id=$winner.Name;Name=$winner.Group[0].Name;Details=$details;Location=$location;PadDetails=$padDetails;RouteDetails=$routeDetails;Competing=$true;Reason='Unique internal ratline supports candidate; review required'}
  }
  # A single enclosed pad with routed copper and no competing pad or route is a conservative fallback.
  if ($groups.Count -eq 1 -and $metrics.Count -eq 1 -and $metrics.ContainsKey($groups[0].Name) -and $metrics[$groups[0].Name].TraceLength -gt 0) {
    return [pscustomobject]@{Id=$groups[0].Name;Name=$groups[0].Group[0].Name;Details=$details;Location=$location;PadDetails=$padDetails;RouteDetails=$routeDetails;Competing=$true;Reason='Single pad with unique overlapping routed net; review required'}
  }
  # A terminal pad can share its pour outline with crossing power rails.
  # Only consider this fallback when exactly one pad center is enclosed.
  # Require its own routed copper to exceed every competing route in both
  # centerline length and estimated strip area. Neither metric proves contact.
  if ($hits.Count -eq 1 -and $groups.Count -eq 1 -and $metrics.Count -gt 1 -and $metrics.ContainsKey($groups[0].Name)) {
    $candidate = $metrics[$groups[0].Name]
    $competitors = @($metrics.Values | Where-Object { [string]$_.Net -ne [string]$groups[0].Name })
    $blocking = @($competitors | Where-Object {
      $_.TraceLength -ge $candidate.TraceLength -or $_.Area -ge $candidate.Area
    })
    if ($candidate.TraceLength -gt 0 -and $candidate.Area -gt 0 -and $competitors.Count -gt 0 -and $blocking.Count -eq 0) {
      return [pscustomobject]@{
        Id = $groups[0].Name
        Name = $groups[0].Group[0].Name
        Details = $details
        Location = $location
        PadDetails = $padDetails
        RouteDetails = $routeDetails
        Competing = $true
        Reason = 'Single enclosed pad with dominant routed length and estimated strip area; review required'
      }
    }
  }
  # Conservative tie breaker: equal single-pad candidates, substantial normalized edge-depth advantage.
  # Never override strong pad or unique ratline evidence; always require DRC review.
  if ($groups.Count -eq 2 -and $groups[0].Count -eq 1 -and $groups[1].Count -eq 1) {
    $span=[Math]::Min($xs.Maximum-$xs.Minimum,$ys.Maximum-$ys.Minimum)
    if ($span -gt 0 -and $depths[0].Depth -ge 1.8*$depths[1].Depth -and ($depths[0].Depth-$depths[1].Depth) -ge 0.05*$span) {
      $winner=$depths[0].Group
      return [pscustomobject]@{Id=$winner.Name;Name=$winner.Group[0].Name;Details=$details;Location=$location;PadDetails=$padDetails;RouteDetails=$routeDetails;Competing=$true;Reason='Experimental boundary-depth tie breaker: at least 1.8x depth and 5% of minimum polygon span advantage; review required'}
    }
  }
  return [pscustomobject]@{Id='-1';Name='Unassigned';Details=$details;Location=$location;PadDetails=$padDetails;RouteDetails=$routeDetails;Competing=($groups.Count -gt 1);Reason='No unique candidate meeting two-center and 2:1 thresholds'}
}
<#
.SYNOPSIS
    Calculate the largest selected-pad bonus supported by this pour for each net.
.DESCRIPTION
    Enclosed pad centers receive the selected weight. Pads reached only by copper
    coverage receive a fraction of it. A second map records the full selected
    weight when at least a quarter of the pad overlaps and a direct trace attached
    to that pad also runs inside the pour. The maximum prevents stacking.
#>
function Get-PadPreferenceBonusMap($Shared,[hashtable]$PadWeights) {
  $bonuses=@{}
  $routedBonuses=@{}
  if ($PadWeights.Count -eq 0) {return [pscustomobject]@{ByNet=$bonuses;RoutedByNet=$routedBonuses}}
  $tracePads=New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::Ordinal)
  foreach ($route in $Shared.containedRoutes) {
    if ($route.Kind -ne 'Trace' -or -not $route.PadA -or -not $route.PadB) {continue}
    [void]$tracePads.Add($route.PadA)
    [void]$tracePads.Add($route.PadB)
  }
  $minimumRoutedCoverage=0.25
  foreach ($entry in $Shared.coverage) {
    if ($PadWeights.ContainsKey($entry.Pad.Key)) {
      $weight=[double]$PadWeights[$entry.Pad.Key]
      $bonus=$weight*$entry.Fraction
      $bonuses[$entry.Net]=[Math]::Max([double]$bonuses[$entry.Net],$bonus)
      if ($entry.Fraction -ge $minimumRoutedCoverage -and $tracePads.Contains($entry.Pad.Key)) {
        $routedBonuses[$entry.Net]=[Math]::Max([double]$routedBonuses[$entry.Net],$weight)
      }
    }
  }
  foreach ($pad in $Shared.hits) {
    if ($PadWeights.ContainsKey($pad.Key)) {
      $bonuses[$pad.Net]=[Math]::Max([double]$bonuses[$pad.Net],[double]$PadWeights[$pad.Key])
    }
  }
  return [pscustomobject]@{ByNet=$bonuses;RoutedByNet=$routedBonuses}
}
<#
.SYNOPSIS
    Rank existing net candidates using GENA v2 weighted evidence.
.DESCRIPTION
    Normalize features within this pour, then apply the fixed 100-point budget.
    Eligibility and margin gates are separate from ranking. Competing indicates
    required review, not necessarily an incorrect assignment. NetId -1 means unresolved.
    Preferences can also qualify a net when a selected pad has measurable overlap
    and an attached trace passes inside the pour. The legacy classifier remains diagnostic.
#>
function Invoke-WeightedNetAssignment($shared,[hashtable]$PadWeights=@{}) {
  # Keep scoring and review policy local to this classifier; diagnostics use
  # the same weights as the ranking calculation.
  $ratWeight=35; $surfaceWeight=25; $centerWeight=20
  $traceWeight=10; $copperWeight=7; $depthWeight=3
  $minimumCoverage=0.40; $minimumScore=20; $minimumMargin=5
  $reviewScore=45; $reviewMargin=15
  $depthRatio=1.8; $depthSpanFraction=0.05
  $xs=$shared.xs
  $ys=$shared.ys
  $groups=$shared.groups
  $details=$shared.details
  $location=$shared.location
  $padDetails=$shared.padDetails
  $depths=$shared.depths
  $metrics=$shared.metrics
  $routeDetails=$shared.routeDetails
  $coverage=$shared.coverage
  $connected=$shared.connected
  $padBonuses=Get-PadPreferenceBonusMap $shared $PadWeights
  # All candidates are evaluated before selecting a winner.
  $ids=@(@($groups | ForEach-Object {$_.Name})+@($coverage | ForEach-Object {$_.Net})+@($metrics.Keys) | Sort-Object -Unique)
  $maxCenters=1.0
  foreach ($padGroup in $groups) {$maxCenters=[Math]::Max($maxCenters,$padGroup.Count)}
  $maxCoverage=1.0
  $coverageSums=@{}
  $coverageFirst=@{}
  foreach ($entry in $coverage) {
    if ($entry.Fraction -lt $minimumCoverage) {continue}
    $netKey=$entry.Net
    if (-not $coverageSums.ContainsKey($netKey)) {
      $coverageSums[$netKey]=0.0
      $coverageFirst[$netKey]=$entry
    }
    $coverageSums[$netKey]+=$entry.Fraction
  }
  foreach ($sum in $coverageSums.Values) {$maxCoverage=[Math]::Max($maxCoverage,$sum)}
  $maxLength=0.0; $maxArea=0.0; $maxDepth=0.0
  foreach ($routeMetric in $metrics.Values) {$maxLength=[Math]::Max($maxLength,$routeMetric.TraceLength);$maxArea=[Math]::Max($maxArea,$routeMetric.Area)}
  foreach ($depthRecord in $depths) {$maxDepth=[Math]::Max($maxDepth,$depthRecord.Depth)}
  # Index each evidence category once; retain the first match as in the original scans.
  $groupByNet=@{}
  $connectionByNet=@{}
  $depthByNet=@{}
  foreach ($padGroup in $groups) {if (-not $groupByNet.ContainsKey($padGroup.Name)) {$groupByNet[$padGroup.Name]=$padGroup}}
  foreach ($connection in $connected) {if (-not $connectionByNet.ContainsKey($connection.Group.Name)) {$connectionByNet[$connection.Group.Name]=$connection}}
  foreach ($depthRecord in $depths) {if (-not $depthByNet.ContainsKey($depthRecord.Group.Name)) {$depthByNet[$depthRecord.Group.Name]=$depthRecord}}
  $ranked=@(foreach ($id in $ids) {
    $padGroup=$groupByNet[$id]
    $firstCoverage=$coverageFirst[$id]
    $connection=$connectionByNet[$id]
    $depthRecord=$depthByNet[$id]
    $routeMetric=$metrics[$id]
    $count=0; $sum=0.0; $rat=0.0; $trace=0.0; $copper=0.0; $depth=0.0
    if ($null -ne $padGroup) {$count=$padGroup.Count}
    if ($coverageSums.ContainsKey($id)) {$sum=$coverageSums[$id]}
    if ($null -ne $connection) {
      if ($connection.Rat.Count) {$rat=1.0}
      if ($connection.Trace.Count) {$trace=1.0}
    }
    if ($routeMetric) {
      if ($routeMetric.InternalRat -gt 0 -and $count -ge 2) {$rat=1.0}
      if ($maxLength -gt 0 -and $maxArea -gt 0) {$copper=0.5*($routeMetric.TraceLength/$maxLength+$routeMetric.Area/$maxArea)}
    }
    if ($null -ne $depthRecord -and $maxDepth -gt 0) {$depth=$depthRecord.Depth/$maxDepth}
    $center=$count/$maxCenters
    $surface=$sum/$maxCoverage
    # Correlated pad features share a fixed 45-point budget.
    $baseScore=$ratWeight*$rat+$surfaceWeight*$surface+$centerWeight*$center+$traceWeight*$trace+$copperWeight*$copper+$depthWeight*$depth
    $geometricallyEligible=($count -ge 2 -or $rat -gt 0 -or $trace -gt 0 -or ($count -eq 1 -and $routeMetric -and $routeMetric.TraceLength -gt 0))
    $routedPreference=[double]$padBonuses.RoutedByNet[$id]
    $usesRoutedPreference=$routedPreference -gt 0 -and (-not $geometricallyEligible -or $baseScore -lt $minimumScore)
    $eligible=$geometricallyEligible -or $usesRoutedPreference
    $bonus=if ($usesRoutedPreference) {$routedPreference}
      elseif ($geometricallyEligible -and $baseScore -ge $minimumScore) {[double]$padBonuses.ByNet[$id]}
      else {0.0}
    $name=if ($null -ne $padGroup) {$padGroup.Group[0].Name} elseif ($null -ne $firstCoverage) {$firstCoverage.Pad.Name} elseif ($routeMetric) {$routeMetric.Name} else {[string]$id}
    [pscustomobject]@{Id=[string]$id;Name=$name;Score=($baseScore+$bonus);BaseScore=$baseScore;PadBonus=$bonus;UsesRoutedPreference=$usesRoutedPreference;Eligible=$eligible;Centers=$count;Rat=$rat;Surface=$surface;Center=$center;Trace=$trace;Copper=$copper;Depth=$depth}
  })
  $ranked=@($ranked | Sort-Object @{Expression='Score';Descending=$true},Id)
  foreach ($candidate in $ranked) {
    $padDetails+="Weighted evidence: $($candidate.Name) (NetId=$($candidate.Id)); score=$(Num $candidate.Score); eligible=$($candidate.Eligible); rat=$(Num ($ratWeight*$candidate.Rat)); coverage=$(Num ($surfaceWeight*$candidate.Surface)); centers=$(Num ($centerWeight*$candidate.Center)); directTrace=$(Num ($traceWeight*$candidate.Trace)); copper=$(Num ($copperWeight*$candidate.Copper)); depth=$(Num ($depthWeight*$candidate.Depth))"
    if ($candidate.PadBonus -gt 0) {$padDetails+="Pad preference: $($candidate.Name) (NetId=$($candidate.Id)); geometry=$(Num $candidate.BaseScore); bonus=$(Num $candidate.PadBonus)"}
  }
  $id='-1';$name='Unassigned';$review=$true;$reason='Weighted evidence insufficient'
  if ($ranked.Count) {
    $best=$ranked[0]
    $runner=0.0
    if ($ranked.Count -gt 1) {$runner=$ranked[1].Score}
    $margin=$best.Score-$runner
    if ($best.Eligible -and $best.Score -ge $minimumScore -and $margin -ge $minimumMargin) {
      $id=$best.Id;$name=$best.Name
      $meaningfulCompetitors=@($ranked | Where-Object {$_.Id -ne $best.Id -and ($_.Centers -gt 0 -or $_.Surface -gt 0 -or $_.Rat -gt 0 -or $_.Trace -gt 0)})
      $review=($best.BaseScore -lt $reviewScore -or $margin -lt $reviewMargin -or $meaningfulCompetitors.Count -gt 0 -or $best.PadBonus -gt 0)
      $reason="Weighted evidence score=$(Num $best.Score); margin=$(Num $margin)"
      if ($best.PadBonus -gt 0) {$reason+="; pad preference +$(Num $best.PadBonus); review required"}
      if ($best.UsesRoutedPreference) {$reason+=' (selected pad overlaps and connects to a trace inside the pour)'}
    } else {$reason="Weighted evidence rejected: best=$($best.Name); score=$(Num $best.Score); margin=$(Num $margin); eligible=$($best.Eligible)"}
  }
  # Validated depth constraint: two single-pad nets, no stronger endpoint connectivity.
  if ($groups.Count -eq 2 -and $groups[0].Count -eq 1 -and $groups[1].Count -eq 1 -and $depths.Count -eq 2 -and @($ranked | Where-Object {$_.Rat -gt 0 -or $_.Trace -gt 0 -or $_.PadBonus -gt 0}).Count -eq 0) {
    $span=[Math]::Min($xs.Maximum-$xs.Minimum,$ys.Maximum-$ys.Minimum)
    if ($span -gt 0 -and $depths[0].Depth -ge $depthRatio*$depths[1].Depth -and ($depths[0].Depth-$depths[1].Depth) -ge $depthSpanFraction*$span) {
      $winner=$depths[0].Group
      $candidate=@($ranked | Where-Object {$_.Id -eq $winner.Name})
      if ($candidate.Count -eq 1 -and $candidate[0].Eligible) {
        $id=$candidate[0].Id; $name=$candidate[0].Name; $review=$true
        $reason="Weighted boundary-depth constraint: score=$(Num $candidate[0].Score); depth=$(Num $depths[0].Depth); competing depth=$(Num $depths[1].Depth); review required"
      }
    }
  }
  return [pscustomobject]@{Id=$id;Name=$name;Details=$details;Location=$location;PadDetails=$padDetails;RouteDetails=$routeDetails;Competing=$review;Reason=$reason}
}

# --- Import orchestration and diagnostic lifetime ---
$timer=[Diagnostics.Stopwatch]::StartNew()
$logPath=$null
$logWriter=$null
$logFlush=[Diagnostics.Stopwatch]::StartNew()
$phase=[Diagnostics.Stopwatch]::StartNew()
$netMilliseconds=0.0
$reportMilliseconds=0.0
$script:reportProfile=@{Messages=0; DiskWriteTicks=0L; DiskFlushTicks=0L; HostWriteTicks=0L; FlushCount=0}

<#
.SYNOPSIS
    Write timestamped diagnostics to the buffered disk stream and host. Flush periodically and on important status messages; reporting time overlaps processing phases.
#>
function Report([string]$Message) {
  $line=('{0:HH:mm:ss} {1}' -f (Get-Date),$Message)
  $reportTimer=[Diagnostics.Stopwatch]::StartNew()
  $script:reportProfile.Messages++
  if ($logWriter) {
    $start=[Diagnostics.Stopwatch]::GetTimestamp()
    $logWriter.WriteLine($line)
    $script:reportProfile.DiskWriteTicks+=([Diagnostics.Stopwatch]::GetTimestamp()-$start)
    if ($logFlush.ElapsedMilliseconds -ge 500 -or $Message -match 'FAILED|WARNING|SUCCESS|ANALYSIS COMPLETE') {
      $start=[Diagnostics.Stopwatch]::GetTimestamp()
      $logWriter.Flush()
      $script:reportProfile.DiskFlushTicks+=([Diagnostics.Stopwatch]::GetTimestamp()-$start)
      $script:reportProfile.FlushCount++
      $logFlush.Restart()
    }
  }
  $start=[Diagnostics.Stopwatch]::GetTimestamp()
  Write-Host $line
  $script:reportProfile.HostWriteTicks+=([Diagnostics.Stopwatch]::GetTimestamp()-$start)
  $script:reportMilliseconds+=$reportTimer.Elapsed.TotalMilliseconds
}
<#
.SYNOPSIS
    Report cumulative diagnostic sink timings without changing the existing PERF phase schema.
#>
function Write-ReportingProfile {
  $p=$script:reportProfile
  $ms=1000.0/[Diagnostics.Stopwatch]::Frequency
  Report ('PERF reporting: messages={0}; diskWriteMs={1:F1}; diskFlushMs={2:F1}; hostWriteMs={3:F1}; flushCount={4}; totalMs={5:F1}' -f $p.Messages,($p.DiskWriteTicks*$ms),($p.DiskFlushTicks*$ms),($p.HostWriteTicks*$ms),$p.FlushCount,$reportMilliseconds)
}
<#
.SYNOPSIS
    Run the shared weighted GENA policy and flag disagreements with the legacy classifier.
#>
function Get-PourNetDecision([System.Xml.XmlElement]$Pour,[hashtable]$PadWeights=@{},$Context=$null,$Numeric=$null) {
  $shared=Get-SharedPourEvidence -pour $Pour -context $Context -numeric $Numeric
  $legacy=Invoke-GeometricEvidenceNetAssignment $shared
  $choice=Invoke-WeightedNetAssignment $shared $PadWeights
  Report "Algorithm comparison: legacy=$($legacy.Name) (NetId=$($legacy.Id)); weighted=$($choice.Name) (NetId=$($choice.Id)); $($choice.Reason)"
  if ($legacy.Id -ne $choice.Id) {
    $choice.Competing=$true
    Report 'WARNING weighted and legacy decisions differ; review required'
  }
  return $choice
}
<#
.SYNOPSIS
    Record an unresolved or competing pour decision in the existing review CSV format.
#>
function Add-PourReviewRow($Rows,$Choice,[int]$PourId,[int]$Item,[string]$Units) {
  $severity=if ($Choice.Id -eq '-1') {'HIGH'} else {'REVIEW'}
  $Rows.Add([pscustomobject][ordered]@{
    PourId=$PourId; SourceItem=$Item; Severity=$severity; NetId=$Choice.Id; NetName=$Choice.Name
    Units=$Units; Location=$Choice.Location; Reason=$Choice.Reason; Evidence=$Choice.Details
    PadDetails=($Choice.PadDetails -join ' | '); RouteDetails=($Choice.RouteDetails -join ' | ')
  })
}
<#
.SYNOPSIS
    Write the existing review CSV schema to a new sidecar without overwriting a previous report.
#>
function Write-PourReviewCsv([string]$OutputPath,$Rows) {
  $reviewPath=$OutputPath+'.review.csv'
  if (Test-Path -LiteralPath $reviewPath) {throw "Review CSV already exists: $reviewPath"}
  $stream=[IO.File]::Open($reviewPath,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write)
  try {
    $csvWriter=New-Object IO.StreamWriter($stream,[Text.UTF8Encoding]::new($true))
    try {
      if ($Rows.Count -gt 0) {
        $Rows | ConvertTo-Csv -NoTypeInformation | ForEach-Object {$csvWriter.WriteLine([string]$_)}
      } else {
        $csvWriter.WriteLine('"PourId","SourceItem","Severity","NetId","NetName","Units","Location","Reason","Evidence","PadDetails","RouteDetails"')
      }
    } finally {$csvWriter.Dispose()}
  } finally {$stream.Dispose()}
  Report "Review CSV: $reviewPath ($($Rows.Count) rows; planned decisions)"
}
<#
.SYNOPSIS
    Stage a full PCB XML, verify its readback, and publish to a fresh output path.
.DESCRIPTION
    The caller provides a validation script block that receives the reparsed board.
    A failing check or racing output file leaves the staged file unpublished.
#>
function Export-VerifiedBoard([System.Xml.XmlDocument]$Document,[string]$OutputPath,[scriptblock]$Verify) {
  $folder=[IO.Path]::GetDirectoryName($OutputPath)
  if (-not (Test-Path -LiteralPath $folder -PathType Container)) {throw "Output folder does not exist: $folder"}
  $writeSettings=New-Object System.Xml.XmlWriterSettings
  $writeSettings.Indent=$true
  $writeSettings.Encoding=New-Object System.Text.UTF8Encoding($false)
  $writeSettings.CloseOutput=$true
  $stagedPath=Join-Path $folder ('.pour-export-'+[guid]::NewGuid().ToString('N')+'.tmp')
  $stream=[IO.File]::Open($stagedPath,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write)
  try {
    $writer=[System.Xml.XmlWriter]::Create($stream,$writeSettings)
    try {$Document.Save($writer)} finally {$writer.Dispose()}
    & $Verify (Read-DipXml $stagedPath)
    [IO.File]::Move($stagedPath,$OutputPath)
  } finally {
    $stream.Dispose()
    if (Test-Path -LiteralPath $stagedPath) {Remove-Item -LiteralPath $stagedPath -Force}
  }
}
try {
$targetFull=[System.IO.Path]::GetFullPath($TargetPath)
$sourceFull=if (-not $updating) {[System.IO.Path]::GetFullPath($SourcePath)}
$outputFull=[System.IO.Path]::GetFullPath($OutputPath)
if ($outputFull -ieq $targetFull -or $outputFull -ieq $sourceFull) { throw 'Output must be a new file and cannot overwrite either input.' }
if (Test-Path -LiteralPath $outputFull) { throw 'Output already exists. Choose a new filename to avoid overwriting prior work.' }
$logPath=Join-Path ([IO.Path]::GetDirectoryName($outputFull)) (([IO.Path]::GetFileName($outputFull))+'.'+(Get-Date -Format 'yyyyMMdd-HHmmss-fff')+'.'+[guid]::NewGuid().ToString('N')+'.log')
 $logWriter=New-Object System.IO.StreamWriter($logPath,$false,(New-Object System.Text.UTF8Encoding($true)),65536)
Report "Target: $targetFull"
if ($updating) {Report 'Operation: update existing copper pours'} else {Report "Source: $sourceFull"}
Report "Output: $outputFull"
Report "Log: $logPath"
# Load independent source and destination documents; preserve a verification baseline.
<#
.SYNOPSIS
    Reparse a node without insignificant whitespace for integrity comparison.
.NOTES
    Formatting normalization only, not full XML canonicalization.
#>
function Canonical([System.Xml.XmlNode]$Node) {
  $copy=New-Object System.Xml.XmlDocument
  $copy.PreserveWhitespace=$false
  $reader=New-Object System.Xml.XmlNodeReader($Node)
  try {
    $copy.Load($reader)
    return $copy.DocumentElement.OuterXml
  } finally {
    $reader.Dispose()
  }
}
<#
.SYNOPSIS
    Compile the streaming XML fingerprint helper if not already loaded.
.NOTES
    The caller controls fallback handling; the helper owns no persistent streams.
#>
function Initialize-XmlFingerprintEngine {
  if ('PourXmlFingerprint' -as [type]) {return}
  Add-Type -ReferencedAssemblies @('System.dll','System.Xml.dll') -TypeDefinition @'
using System;
using System.IO;
using System.Xml;
using System.Text;
using System.Security.Cryptography;
/// <summary>Streaming XML integrity fingerprint with scoped resource ownership.</summary>
public static class PourXmlFingerprint {
  /// <summary>Stream normalized XML into SHA-256 without retaining a serialized copy.</summary>
  public static string Compute(XmlNode root) {
    var settings = new XmlWriterSettings {
      Encoding = new UTF8Encoding(false), OmitXmlDeclaration = true,
      Indent = false, CloseOutput = false
    };
    using (var sha = SHA256.Create())
    using (var stream = new CryptoStream(Stream.Null, sha, CryptoStreamMode.Write)) {
      using (var reader = new XmlNodeReader(root))
      using (var writer = XmlWriter.Create(stream, settings)) {
        reader.Read();
        while (!reader.EOF) {
          switch (reader.NodeType) {
            case XmlNodeType.Whitespace:
              reader.Read(); break;
            case XmlNodeType.Element:
              writer.WriteStartElement(reader.Prefix, reader.LocalName, reader.NamespaceURI);
              writer.WriteAttributes(reader, true);
              if (reader.IsEmptyElement) writer.WriteEndElement();
              reader.Read(); break;
            case XmlNodeType.EndElement:
              writer.WriteEndElement(); reader.Read(); break;
            default:
              writer.WriteNode(reader, true); break;
          }
        }
      }
      stream.FlushFinalBlock();
      return Convert.ToBase64String(sha.Hash);
    }
  }
}
'@
}
<#
.SYNOPSIS
    Hash destination XML excluding the copper-pour container and optionally its packed fill cache.
.DESCRIPTION
    Temporarily detach excluded nodes and restore their sibling positions in
    reverse order. The export caller verifies the pour data and any excluded
    cache separately.
.PARAMETER ExcludePackedPourFill
    Enable only for existing-pour updates, which may invalidate the board-wide cache.
#>
function Get-NonPourFingerprint([System.Xml.XmlDocument]$doc,[switch]$ExcludePackedPourFill) {
  $cache=if ($ExcludePackedPourFill) {$doc.SelectSingleNode('/Source/Board/CopperPourFillsZ')}
  if ($cache) {
    $cacheParent=$cache.ParentNode
    $cacheNext=$cache.NextSibling
    [void]$cacheParent.RemoveChild($cache)
  }
  $node=$doc.SelectSingleNode('/Source/Board/CopperPours')
  $parent=$null
  $next=$null
  if ($node) {
    $parent=$node.ParentNode
    $next=$node.NextSibling
    [void]$parent.RemoveChild($node)
  }
  $sha=$null
  try {
    if ('PourXmlFingerprint' -as [type]) {return [PourXmlFingerprint]::Compute($doc.DocumentElement)}
    $sha=[System.Security.Cryptography.SHA256]::Create()
    $settings=New-Object System.Xml.XmlWriterSettings
    $settings.Encoding=New-Object System.Text.UTF8Encoding($false)
    $settings.OmitXmlDeclaration=$true
    $settings.Indent=$false
    $settings.CloseOutput=$false
    $stream=New-Object System.Security.Cryptography.CryptoStream([System.IO.Stream]::Null,$sha,[System.Security.Cryptography.CryptoStreamMode]::Write)
    try {
      $reader=New-Object System.Xml.XmlNodeReader($doc.DocumentElement)
      try {
        $writer=[System.Xml.XmlWriter]::Create($stream,$settings)
        try {
          while (-not $reader.EOF) {
            if ($reader.ReadState -eq [System.Xml.ReadState]::Initial) {[void]$reader.Read();continue}
            if ($reader.NodeType -eq [System.Xml.XmlNodeType]::Whitespace) {[void]$reader.Read();continue}
            switch ($reader.NodeType) {
              ([System.Xml.XmlNodeType]::Element) {
                $writer.WriteStartElement($reader.Prefix,$reader.LocalName,$reader.NamespaceURI)
                $writer.WriteAttributes($reader,$true)
                if ($reader.IsEmptyElement) {$writer.WriteEndElement()}
                [void]$reader.Read()
              }
              ([System.Xml.XmlNodeType]::EndElement) {$writer.WriteEndElement();[void]$reader.Read()}
              default {$writer.WriteNode($reader,$true)}
            }
          }
        } finally {$writer.Dispose()}
      } finally {$reader.Dispose()}
      $stream.FlushFinalBlock()
      return [Convert]::ToBase64String($sha.Hash)
    } finally {$stream.Dispose()}
  } finally {
    if ($sha) {$sha.Dispose()}
    if ($node) {[void]$parent.InsertBefore($node,$next)}
    if ($cache) {[void]$cacheParent.InsertBefore($cache,$cacheNext)}
  }
}
<#
.SYNOPSIS
    Read a pour's stored outline bounds for priority ordering.
.NOTES
    This does not tessellate arcs. It uses the points already stored by DipTrace.
#>
function New-PourPriorityCandidate([System.Xml.XmlElement]$Pour,[int]$PourId) {
  $points=$Pour.SelectNodes('./Points/Point')
  if ($points.Count -lt 3) {throw "Pour $PourId has fewer than three stored outline points."}
  $minX=[double]::PositiveInfinity; $maxX=[double]::NegativeInfinity
  $minY=$minX; $maxY=$maxX
  foreach ($point in $points) {
    $x=[double]::Parse($point.GetAttribute('X'),$culture)
    $y=[double]::Parse($point.GetAttribute('Y'),$culture)
    if ([double]::IsNaN($x) -or [double]::IsInfinity($x) -or [double]::IsNaN($y) -or [double]::IsInfinity($y)) {
      throw "Pour $PourId has a nonfinite outline coordinate."
    }
    $minX=[Math]::Min($minX,$x); $maxX=[Math]::Max($maxX,$x)
    $minY=[Math]::Min($minY,$y); $maxY=[Math]::Max($maxY,$y)
  }
  return [pscustomobject]@{
    Node=$Pour; PourId=$PourId; X=($minX/2+$maxX/2); Y=($minY/2+$maxY/2)
    OldPriority=$Pour.GetAttribute('Priority')
  }
}
<#
.SYNOPSIS
    Update the priority and optionally the net of pours already in a complete PCB.
.DESCRIPTION
    Keep each pour in place. Apply clear GENA results to unassigned pours.
    Replacing a valid stored net requires explicit selection. Invalidate affected
    fill caches so DipTrace can repour in the new order.
#>
function Update-BoardCopperPourSet {
  param(
    [System.Xml.XmlDocument]$Board,
    [string]$OutputPath,
    [string]$BaselineFingerprint,
    [hashtable]$PriorityOptions,
    [switch]$AssignNets,
    [switch]$ReplaceNets,
    [switch]$Analyze,
    [switch]$ReviewCsv
  )
  if (-not $PriorityOptions -and -not $AssignNets) {throw 'Enable sequential priority or automatic net assignment.'}
  $container=$Board.SelectSingleNode('/Source/Board/CopperPours')
  if (-not $container) {throw 'The PCB XML contains no copper pours to update.'}
  $pours=$container.SelectNodes('./CopperPour')
  if ($pours.Count -eq 0) {throw 'The PCB XML contains no copper pours to update.'}
  $units=Get-DocumentUnit $Board
  $changedLayers=New-Object 'System.Collections.Generic.HashSet[string]'
  $prioritiesChanged=0
  $netsChanged=0
  $netsSkipped=0
  $reviewRows=New-Object 'System.Collections.Generic.List[object]'
  $ids=New-Object 'System.Collections.Generic.HashSet[int]'
  $pourIds=@(foreach ($pour in $pours) {
    $id=0
    if (-not [int]::TryParse($pour.GetAttribute('Id'),[ref]$id) -or $id -lt 0 -or -not $ids.Add($id)) {
      throw "Invalid or duplicate copper pour ID: $($pour.GetAttribute('Id'))"
    }
    $id
  })

  if ($PriorityOptions) {
    $candidates=@(for ($i=0;$i -lt $pours.Count;$i++) {
      New-PourPriorityCandidate $pours[$i] $pourIds[$i]
    })
    $outline=@($Board.SelectNodes('/Source/Board/BoardOutline/Points/Point'))
    $bx=$null; $by=$null
    if ($PriorityOptions.PriorityDirection -notin @('LeftToRight','RightToLeft') -and $outline.Count -gt 2) {
      $bx=$outline | ForEach-Object {[double]::Parse($_.GetAttribute('X'),$culture)} | Measure-Object -Minimum -Maximum
      $by=$outline | ForEach-Object {[double]::Parse($_.GetAttribute('Y'),$culture)} | Measure-Object -Minimum -Maximum
    }
    $origin=$Board.SelectSingleNode('/Source/Board/Settings/Origin')
    Set-SequentialPourPriority @PriorityOptions -priorityCandidates $candidates -origin $origin -sourceOrigin $null `
      -outline $outline -bx $bx -by $by -CoordinateAlignment 'Preserve' -existingPriorities @{} -culture $culture
    foreach ($candidate in $candidates) {
      if ($candidate.Node.GetAttribute('Priority') -cne $candidate.OldPriority) {
        $prioritiesChanged++
        [void]$changedLayers.Add($candidate.Node.GetAttribute('Lay'))
      }
    }
  }

  if ($AssignNets) {
    $copperLayers=Get-CopperLayerTable $Board
    $existingNetIds=New-Object 'System.Collections.Generic.HashSet[string]'
    foreach ($net in $Board.SelectNodes('/Source/Board/Nets/Net')) {
      $netId=$net.GetAttribute('Id')
      if ($netId -and $netId -ne '-1') {[void]$existingNetIds.Add($netId)}
    }
    $preservedAssigned=0
    $activeLayers=New-Object 'System.Collections.Generic.HashSet[string]'
    $pendingIndexes=@(for ($i=0;$i -lt $pours.Count;$i++) {
      $pour=$pours[$i]
      $layerId=$pour.GetAttribute('Lay')
      if (-not $ReplaceNets -and $existingNetIds.Contains($pour.GetAttribute('NetId'))) {$preservedAssigned++;continue}
      if ($layerId -notin $copperLayers.Outer) {$netsSkipped++;continue}
      [void]$activeLayers.Add($layerId)
      $i
    })
    Report "Existing net assignment: $preservedAssigned retained; $($pendingIndexes.Count) to evaluate on outer copper layers"
    if ($pendingIndexes.Count) {
      Report 'Net assignment algorithm: Geometric Evidence Net Assignment v2.0 (outer copper layers)'
      $pads=Get-PadEvidence $Board $copperLayers
      $layers=@($activeLayers | ForEach-Object {$_})
      $script:layerEvidence=New-LayerEvidenceIndex -Pads $pads -Routes @(Get-RouteEvidence -doc $Board -pads $pads -layers $layers) -Layers $layers -IncludeRoutes
    }
    # Bound retained job memory; prepare and evaluate a window before scoring.
    $prepared=@{}
    $workers=if ($MaxThreads -eq 0) {[int][Math]::Max(1,[Math]::Min(16,[Math]::Floor([Environment]::ProcessorCount*0.75)))} else {$MaxThreads}
    $window=[Math]::Max(16,$workers*4)
    $processed=0
    foreach ($i in $pendingIndexes) {
      if ($script:compiledGeometry -and $workers -gt 1 -and $processed % $window -eq 0) {
        $prepared.Clear()
        $jobs=New-Object 'System.Collections.Generic.List[PourGeometryV2+PourEvidenceJob]'
        $keys=New-Object 'System.Collections.Generic.List[int]'
        for ($k=$processed;$k -lt [Math]::Min($processed+$window,$pendingIndexes.Count);$k++) {
          $index=$pendingIndexes[$k]
          try {Assert-PourPolygon $pours[$index]} catch {continue}
          $context=New-PourEvidenceContext $pours[$index]
          $jobs.Add((New-PourNumericJob $context))
          $keys.Add($index)
          $prepared[$index]=[pscustomobject]@{Context=$context;Numeric=$null}
        }
        $results=[PourGeometryV2]::EvaluatePours($jobs.ToArray(),$workers)
        for ($k=0;$k -lt $keys.Count;$k++) {$prepared[$keys[$k]].Numeric=$results[$k]}
      }
      $processed++
      if ($processed -eq 1 -or $processed % 25 -eq 0 -or $processed -eq $pendingIndexes.Count) {Report "PROGRESS $processed/$($pendingIndexes.Count)"}
      $pour=$pours[$i]
      $item=$i+1
      $id=$pourIds[$i]
      $oldNet=$pour.GetAttribute('NetId')
      try {Assert-PourPolygon $pour} catch {
        $netsSkipped++
        $reason="Unsupported outline: $($_.Exception.Message) Existing NetId=$oldNet retained."
        Report "WARNING pour ${id}: $reason"
        $choice=[pscustomobject]@{Id='-1';Name='Unassigned';Reason=$reason;Location=''; Details='';PadDetails=@();RouteDetails=@()}
        Add-PourReviewRow -Rows $reviewRows -Choice $choice -PourId $id -Item $item -Units $units
        continue
      }
      $choice=if ($prepared.ContainsKey($i)) {Get-PourNetDecision $pour -Context $prepared[$i].Context -Numeric $prepared[$i].Numeric} else {Get-PourNetDecision $pour}
      if ($choice.Id -eq '-1' -or $choice.Competing) {
        $choice.Reason+=" Existing NetId=$oldNet retained."
        Report "WARNING pour ${id}: $($choice.Name) (NetId=$($choice.Id)); $($choice.Reason)"
        Add-PourReviewRow -Rows $reviewRows -Choice $choice -PourId $id -Item $item -Units $units
      } elseif ($choice.Id -ne $oldNet) {
        $pour.SetAttribute('NetId',$choice.Id)
        $netsChanged++
        [void]$changedLayers.Add($pour.GetAttribute('Lay'))
        Report "Pour $id assigned $($choice.Name); NetId=$oldNet -> $($choice.Id)"
      } else {Report "Pour $id confirmed $($choice.Name) (NetId=$oldNet)"}
      if ($choice.Id -eq '-1' -or $choice.Competing -or $VerbosePreference -eq 'Continue') {
        Report "  $($choice.Location) $units"
        foreach ($detail in $choice.PadDetails + $choice.RouteDetails) {Report "  $detail"}
      }
    }
  }

  $packedFill=$Board.SelectSingleNode('/Source/Board/CopperPourFillsZ')
  $discardPackedFill=$null -ne $packedFill -and $changedLayers.Count -gt 0
  if ($discardPackedFill) {[void]$packedFill.ParentNode.RemoveChild($packedFill)}
  $fillsInvalidated=0
  foreach ($pour in $pours) {
    if (-not $discardPackedFill -and -not $changedLayers.Contains($pour.GetAttribute('Lay'))) {continue}
    $fill=$pour.SelectNodes('./Lines|./Polygons|./SpokeLine|./Regions')
    if ($fill.Count -eq 0 -and $pour.GetAttribute('Poured') -ne 'Y' -and $pour.GetAttribute('RegionsDone') -ne 'Y') {continue}
    $pour.RemoveAttribute('Poured')
    $pour.SetAttribute('RegionsDone','N')
    foreach ($node in @($fill)) {[void]$pour.RemoveChild($node)}
    $fillsInvalidated++
  }
  Report "SUMMARY existing=$($pours.Count); prioritiesChanged=$prioritiesChanged; netsChanged=$netsChanged; netSkipped=$netsSkipped; fillsInvalidated=$fillsInvalidated"
  if ($netsSkipped -gt 0) {Report "Existing net assignment skipped for $netsSkipped inner-layer or unsupported pours."}
  Report "DRC REVIEW SUMMARY: $($reviewRows.Count) pours require targeted inspection"
  if ($discardPackedFill) {Report 'The PCB-wide compressed fill cache was cleared. Repour all copper layers in DipTrace.'}
  elseif ($fillsInvalidated -gt 0) {Report 'Repour affected copper layers in DipTrace before running DRC.'}
  if ($ReviewCsv) {Write-PourReviewCsv $OutputPath $reviewRows}
  if ($Analyze) {
    if ($PriorityPreviewPath) {Write-PriorityPreview -Board $Board -Candidates $candidates -Path $PriorityPreviewPath}
    Write-ReportingProfile
    Report 'ANALYSIS COMPLETE: no PCB exported';return
  }

  $expectedPours=Canonical $container
  $expectedCache=if ($packedFill -and -not $discardPackedFill) {Canonical $packedFill}
  Export-VerifiedBoard -Document $Board -OutputPath $OutputPath -Verify {
    param($check)
    if ($BaselineFingerprint -cne (Get-NonPourFingerprint $check -ExcludePackedPourFill)) {throw 'Non-pour XML changed.'}
    $exported=$check.SelectSingleNode('/Source/Board/CopperPours')
    if (-not $exported -or $expectedPours -cne (Canonical $exported)) {throw 'Exported copper pours differ from the update plan.'}
    $cache=$check.SelectSingleNode('/Source/Board/CopperPourFillsZ')
    $actualCache=if ($cache) {Canonical $cache}
    if ($expectedCache -cne $actualCache) {throw 'Exported fill cache differs from the update plan.'}
  }
  Report "SUCCESS : Updated PCB exported to $OutputPath"
}
$initStage=[Diagnostics.Stopwatch]::StartNew()
try {Initialize-XmlFingerprintEngine} catch {Report "WARNING compiled XML fingerprint unavailable; using PowerShell fallback: $($_.Exception.Message)"}
$fingerprintCompileMs=$initStage.Elapsed.TotalMilliseconds
$initStage.Restart()
$target=Read-DipXml $targetFull
$targetLoadMs=$initStage.Elapsed.TotalMilliseconds
$padWeights=@{}
if ($AutoAssignNet -and $PadPreferencesPath) {
  $padWeights=Read-PadPreferenceWeightMap $PadPreferencesPath $target
  Report "Pad preferences applied to $($padWeights.Count) placed pads for geometric net assignment."
}
$initStage.Restart()
$baselineFingerprint=Get-NonPourFingerprint $target -ExcludePackedPourFill:$updating
if ($updating) {
  $priorityOptions=if ($SequentialPriority) {
    @{
      PriorityStart=$PriorityStart; PriorityIncrement=$PriorityIncrement; PriorityArrangementPath=$PriorityArrangementPath; PriorityDirection=$PriorityDirection; CircularCenter=$CircularCenter
      StartAngle=$StartAngle; PriorityAngleConvention=$PriorityAngleConvention; RadialRotation=$RadialRotation; RadialBands=$RadialBands; RadialRingTolerance=$RadialRingTolerance; PriorityCenterX=$PriorityCenterX; PriorityCenterY=$PriorityCenterY; RadialSpacing=$RadialSpacing; AngularStep=$AngularStep; PrioritySweep=$PrioritySweep; ReferenceRadius=$ReferenceRadius; ReferenceRadiusTolerance=$ReferenceRadiusTolerance
    }
  }
  Update-BoardCopperPourSet -Board $target -OutputPath $outputFull -BaselineFingerprint $baselineFingerprint `
    -PriorityOptions $priorityOptions -AssignNets:$AutoAssignNet -ReplaceNets:$ReplaceExistingNets -Analyze:$AnalyzeOnly -ReviewCsv:$WriteReviewCsv
  return
}
$existingPriorities=@{}
$oldPours=@(foreach ($old in $target.SelectNodes('/Source/Board/CopperPours/CopperPour')) {
  $existingPriorities[$old.GetAttribute('Priority')]=$true
  Canonical $old
})
$baselineMs=$initStage.Elapsed.TotalMilliseconds
$initStage.Restart()
$nativeDxf=[IO.Path]::GetExtension($sourceFull) -ieq '.dxf'
if ($nativeDxf) {
  if ($SourceMode -eq 'Pours') {throw 'DXF requires Shapes or Auto source mode.'}
  if ($CoordinateAlignment -eq 'Origins' -or $GeometryScale -ne 1) {throw 'Native DXF currently supports Preserve or Manual alignment without additional scaling.'}
  if (-not ('DxfImportAnalysis' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.IO;
using System.Globalization;
using System.Collections.Generic;
using System.Collections.Concurrent;
using System.Threading;
using System.Threading.Tasks;

/// <summary>Reads selected model-space LWPOLYLINE entities from ASCII DXF.
/// Unsupported geometry is not converted by this prototype.</summary>
public static class DxfPolylineReader {
    public sealed class Vertex {
        public readonly double X,Y,Bulge;
        public Vertex(double x,double y,double bulge) { X=x; Y=y; Bulge=bulge; }
    }
    public sealed class Contour {
        public readonly string Handle,Layer;
        public readonly bool Closed;
        public readonly Vertex[] Vertices;
        internal Contour(string handle,string layer,bool closed,Vertex[] vertices) {
            Handle=handle; Layer=layer; Closed=closed; Vertices=vertices;
        }
    }
    private static double Number(string value) {
        double n;
        if (!double.TryParse(value,NumberStyles.Float,CultureInfo.InvariantCulture,out n)
            || double.IsNaN(n)||double.IsInfinity(n)) throw new FormatException("Invalid DXF coordinate.");
        return n;
    }
    /// <summary>Extracts vertices in source order. Bulge belongs to the outgoing edge.
    /// Rejects non-default extrusion, elevation, widths and inconsistent vertex counts.
    /// Does not close, repair or tessellate the original contour.</summary>
    public static Contour[] Read(string path,string selectedLayer) { return Read(path,selectedLayer,new List<string>()); }
    public static Contour[] Read(string path,string selectedLayer,List<string> ignored) {
        if (String.IsNullOrWhiteSpace(selectedLayer)) throw new ArgumentException("Select a DXF layer.");
        var output=new List<Contour>();
        var fields=new List<KeyValuePair<int,string>>();
        bool entities=false,pending=false,eof=false;
        string entity=null;
        Action flush=delegate {
            if (entity==null) return;
            string layer="0",handle=""; bool paper=false,closed=false;
            foreach(var f in fields) {
                if(f.Key==8) layer=f.Value;
                if(f.Key==5) handle=f.Value;
                if(f.Key==67 && f.Value!="0") paper=true;
                if(f.Key==410 && !f.Value.Equals("Model",StringComparison.OrdinalIgnoreCase)) paper=true;
            }
            if(paper || !layer.Equals(selectedLayer,StringComparison.OrdinalIgnoreCase)) return;
            if(entity=="DIMENSION"||entity=="TEXT"||entity=="MTEXT"||entity=="LEADER"||entity=="MLEADER"||entity=="TOLERANCE") { ignored.Add(entity+" ("+handle+")"); return; }
            if(entity!="LWPOLYLINE") throw new NotSupportedException("Unsupported selected-layer entity: "+entity+" ("+handle+")");
            var vertices=new List<Vertex>();
            double x=0,y=0,b=0; bool hasX=false,hasY=false;
            int declared=-1;
            Action vertex=delegate {
                if(!hasX) return;
                if(!hasY) throw new FormatException("Missing Y coordinate: "+handle);
                vertices.Add(new Vertex(x,y,b)); hasX=false; hasY=false; b=0;
            };
            foreach(var f in fields) {
                switch(f.Key) {
                    case 90: declared=int.Parse(f.Value,CultureInfo.InvariantCulture); break;
                    case 70: closed=(int.Parse(f.Value,CultureInfo.InvariantCulture)&1)!=0; break;
                    case 10: vertex(); x=Number(f.Value); hasX=true; break;
                    case 20: if(!hasX||hasY) throw new FormatException("Unexpected Y coordinate: "+handle); y=Number(f.Value); hasY=true; break;
                    case 42: if(!hasX) throw new FormatException("Unexpected bulge: "+handle); b=Number(f.Value); break;
                    case 38: case 39: case 40: case 41: case 43: case 210: case 220:
                        if(Number(f.Value)!=0) throw new NotSupportedException("Unsupported elevation, width or extrusion: "+handle); break;
                    case 230: if(Number(f.Value)!=1) throw new NotSupportedException("Unsupported extrusion: "+handle); break;
                }
            }
            vertex();
            if(declared!=vertices.Count || vertices.Count<2) throw new FormatException("Invalid vertex count: "+handle);
            output.Add(new Contour(handle,layer,closed,vertices.ToArray()));
        };
        using(var reader=new StreamReader(path,true)) {
            string line;
            while((line=reader.ReadLine())!=null) {
                string value=reader.ReadLine(); int code;
                if(value==null||!int.TryParse(line.Trim(),NumberStyles.Integer,CultureInfo.InvariantCulture,out code))
                    throw new FormatException("Invalid DXF group-code pair.");
                value=value.Trim();
                if(code==999) continue;
                if(pending) {
                    if(code!=2) throw new FormatException("Missing section name.");
                    entities=value=="ENTITIES"; pending=false; continue;
                }
                if(code==0) {
                    flush(); fields.Clear(); entity=null;
                    if(value=="SECTION") { pending=true; entities=false; }
                    else if(value=="ENDSEC") entities=false;
                    else if(value=="EOF") { eof=true; break; }
                    else if(entities) entity=value;
                } else if(entity!=null) fields.Add(new KeyValuePair<int,string>(code,value));
            }
        }
        if(!eof||entities||pending) throw new FormatException("Incomplete DXF.");
        return output.ToArray();
    }
}


/// <summary>Dependency-free planar DXF curve approximation.
/// Coordinates and tolerance must use the same drawing units.</summary>
public static class DxfArcGeometry {
    public struct Point {
        public readonly double X, Y;
        public Point(double x, double y) { X = x; Y = y; }
    }

    private static bool Finite(double x) { return !double.IsNaN(x) && !double.IsInfinity(x); }

    /// <summary>Approximates a signed DXF bulge segment, including both exact endpoints.
    /// Bulge = tan(signed included angle / 4); positive is counterclockwise.
    /// Maximum chord sagitta is bounded by tolerance. A segment budget prevents
    /// malformed or extremely large curves from exhausting memory.</summary>
    /// <param name="a">Starting point.</param>
    /// <param name="b">Ending point.</param>
    /// <param name="bulge">Signed DXF group code 42 value.</param>
    /// <param name="tolerance">Maximum permitted chord deviation, in drawing units.</param>
    /// <param name="maxSegments">Maximum allowed subdivision count.</param>
    /// <returns>Ordered vertices, including original endpoints.</returns>
    /// <exception cref="ArgumentException">Invalid coordinates, tolerance or degenerate curved segment.</exception>
    /// <exception cref="InvalidOperationException">Subdivision budget exceeded.</exception>
    public static Point[] Tessellate(Point a, Point b, double bulge, double tolerance, int maxSegments) {
        if (!Finite(a.X) || !Finite(a.Y) || !Finite(b.X) || !Finite(b.Y) ||
            !Finite(bulge) || !Finite(tolerance) || tolerance <= 0 || maxSegments < 1)
            throw new ArgumentException("Invalid curve input.");
        double dx = b.X-a.X, dy = b.Y-a.Y;
        double chord = Math.Sqrt(dx*dx+dy*dy);
        if (!Finite(chord)) throw new ArgumentException("Invalid chord length.");
        if (bulge == 0) return new Point[] { a,b };
        if (chord == 0) throw new ArgumentException("Curved segment has coincident endpoints.");
        double theta = 4*Math.Atan(bulge);
        // A minor arc whose sagitta is already below tolerance needs no subdivision.
        if (Math.Abs(bulge) <= 1 && chord*Math.Abs(bulge)/2 <= tolerance)
            return new Point[] { a,b };
        double radius = chord*(Math.Abs(bulge)+1/Math.Abs(bulge))/4;
        double offset = chord*(1/bulge-bulge)/4;
        double cx = a.X+dx/2-dy/chord*offset;
        double cy = a.Y+dy/2+dx/chord*offset;
        if (!Finite(radius) || !Finite(cx) || !Finite(cy))
            throw new ArgumentException("Unrepresentable arc geometry.");
        // Stable inverse sagitta formula: angle = 4 asin(sqrt(sagitta/(2R))).
        // Cap at pi/2 to avoid coarse major-arc approximations.
        double step = Math.Min(Math.PI/2,4*Math.Asin(Math.Sqrt(Math.Min(1,tolerance/radius/2))));
        double needed = Math.Ceiling(Math.Abs(theta)/step);
        if (!Finite(needed) || needed > maxSegments)
            throw new InvalidOperationException("Arc subdivision budget exceeded.");
        int count = Math.Max(1,(int)needed);
        var points = new Point[count+1];
        points[0]=a; points[count]=b;
        double start = Math.Atan2(a.Y-cy,a.X-cx);
        for (int i=1;i<count;i++) {
            double angle = start+theta*i/count;
            points[i] = new Point(cx+radius*Math.Cos(angle),cy+radius*Math.Sin(angle));
        }
        return points;
    }
}


/// <summary>Converts a selected lightweight polyline into an open or closed
/// linear boundary. No topology-changing repair or implicit gap bridging.</summary>
public static class DxfContourBuilder {
    public sealed class Result {
        public readonly DxfArcGeometry.Point[] Points;
        public readonly bool Closed;
        public readonly int RemovedDuplicates;
        public readonly string Handle;
        internal Result(DxfArcGeometry.Point[] points,bool closed,int removed,string handle) {
            Points=points; Closed=closed; RemovedDuplicates=removed; Handle=handle;
        }
    }
    private static bool Same(DxfArcGeometry.Point a,DxfArcGeometry.Point b) {
        return a.X==b.X && a.Y==b.Y;
    }
    /// <summary>Expands outgoing bulges, including the closing edge of closed
    /// polylines. Removes only exactly coincident consecutive points, preserving
    /// near-coincident vertices for a later topology-aware repair pass.
    /// An explicitly repeated endpoint establishes closure without bridging.
    /// Throws on invalid curves or exhausted vertex budget.</summary>
    /// <param name="contour">Original extracted entity.</param>
    /// <param name="sagitta">Maximum curve deviation in drawing units.</param>
    /// <param name="maxVertices">Maximum generated vertices before cleanup.</param>
    public static Result Build(DxfPolylineReader.Contour contour,double sagitta,int maxVertices) {
        if(contour==null) throw new ArgumentNullException("contour");
        if(double.IsNaN(sagitta)||double.IsInfinity(sagitta)||sagitta<=0||maxVertices<3)
            throw new ArgumentException("Invalid conversion limits.");
        var v=contour.Vertices;
        if(v.Length<2) throw new ArgumentException("Insufficient vertices.");
        var points=new List<DxfArcGeometry.Point>();
        int removed=0, generated=1;
        points.Add(new DxfArcGeometry.Point(v[0].X,v[0].Y));
        int edges=contour.Closed?v.Length:v.Length-1;
        for(int i=0;i<edges;i++) {
            var a=new DxfArcGeometry.Point(v[i].X,v[i].Y);
            var next=v[(i+1)%v.Length];
            var b=new DxfArcGeometry.Point(next.X,next.Y);
            if(Same(a,b)&&v[i].Bulge==0) { removed++; continue; }
            int remaining=maxVertices-generated;
            if(remaining<1) throw new InvalidOperationException("Contour vertex budget exceeded.");
            var segment=DxfArcGeometry.Tessellate(a,b,v[i].Bulge,sagitta,remaining);
            generated+=segment.Length-1;
            for(int j=1;j<segment.Length;j++) {
                if(Same(points[points.Count-1],segment[j])) removed++;
                else points.Add(segment[j]);
            }
        }
        bool closed=contour.Closed;
        if(points.Count>1&&Same(points[0],points[points.Count-1])) {
            closed=true; points.RemoveAt(points.Count-1);
            // A generated closing endpoint is normal representation, not a defect.
            if(!contour.Closed) removed++;
        }
        if(closed&&points.Count<3) throw new FormatException("Degenerate closed contour: "+contour.Handle);
        return new Result(points.ToArray(),closed,removed,contour.Handle);
    }
}


/// <summary>Validates a linear ring before it can be considered for copper export.
/// Uses pairwise edge checks as a correctness baseline; spatial acceleration is pending.
/// Coordinates must be finite and expressed in consistent drawing units.</summary>
public static class DxfRingValidator {
    private static double Cross(DxfArcGeometry.Point a,DxfArcGeometry.Point b,DxfArcGeometry.Point c) {
        return (b.X-a.X)*(c.Y-a.Y)-(b.Y-a.Y)*(c.X-a.X);
    }
    private static bool On(DxfArcGeometry.Point a,DxfArcGeometry.Point b,DxfArcGeometry.Point p) {
        return p.X>=Math.Min(a.X,b.X)&&p.X<=Math.Max(a.X,b.X)&&p.Y>=Math.Min(a.Y,b.Y)&&p.Y<=Math.Max(a.Y,b.Y);
    }
    private static bool Intersects(DxfArcGeometry.Point a,DxfArcGeometry.Point b,DxfArcGeometry.Point c,DxfArcGeometry.Point d) {
        double p=Cross(a,b,c),q=Cross(a,b,d),r=Cross(c,d,a),s=Cross(c,d,b);
        if(p==0&&On(a,b,c)||q==0&&On(a,b,d)||r==0&&On(c,d,a)||s==0&&On(c,d,b)) return true;
        return ((p>0&&q<0)||(p<0&&q>0))&&((r>0&&s<0)||(r<0&&s>0));
    }
    /// <summary>Returns diagnostic messages; an empty array indicates a valid ring
    /// under this baseline predicate. The input must omit the repeated closing vertex.
    /// Adjacent edges may share their common endpoint but must not backtrack.
    /// Nonadjacent edges must not touch or cross. No input mutation occurs.
    /// Floating-point predicates are not exact arithmetic; near-degenerate cases
    /// require additional tolerance-aware review before production use.</summary>
    public static string[] Validate(DxfArcGeometry.Point[] points) {
        if(points==null) throw new ArgumentNullException("points");
        var errors=new List<string>();
        int n=points.Length;
        if(n<3) return new string[]{"Fewer than three vertices."};
        foreach(var p in points)
            if(double.IsNaN(p.X)||double.IsInfinity(p.X)||double.IsNaN(p.Y)||double.IsInfinity(p.Y))
                return new string[]{"Nonfinite coordinate."};
        double area=0;
        for(int i=0;i<n;i++) {
            var a=points[i]; var b=points[(i+1)%n]; var c=points[(i+2)%n];
            if(a.X==b.X&&a.Y==b.Y) errors.Add("Zero-length edge "+i);
            if(Cross(a,b,c)==0 && (b.X-a.X)*(c.X-b.X)+(b.Y-a.Y)*(c.Y-b.Y)<0)
                errors.Add("Adjacent backtracking at edge "+i);
            area+=Cross(points[0],a,b);
        }
        if(area==0||double.IsNaN(area)||double.IsInfinity(area)) errors.Add("Invalid signed area.");
        for(int i=0;i<n;i++) for(int j=i+2;j<n;j++) {
            if(i==0&&j==n-1) continue;
            if(Intersects(points[i],points[(i+1)%n],points[j],points[(j+1)%n])) {
                errors.Add("Nonadjacent edges intersect: "+i+", "+j);
                return errors.ToArray();
            }
        }
        return errors.ToArray();
    }
}


/// <summary>Conservative simplification of already valid closed rings.
/// Invalid topology is deliberately not repaired by this initial implementation.</summary>
public static class DxfRingRepair {
    private static double Area(DxfArcGeometry.Point[] p) {
        double sum=0;
        for(int i=1;i<p.Length-1;i++)
            sum+=(p[i].X-p[0].X)*(p[i+1].Y-p[0].Y)-(p[i].Y-p[0].Y)*(p[i+1].X-p[0].X);
        return sum/2;
    }
    /// <summary>Removes exactly collinear interior vertices only. Restricting edits
    /// to the original straight edge avoids cumulative boundary displacement.
    /// Revalidates the resulting ring and preserves the original on failure.
    /// The caller retains ownership of the input; the returned array is independent.</summary>
    public static DxfArcGeometry.Point[] Simplify(DxfArcGeometry.Point[] input,out int removed) {
        if(input==null) throw new ArgumentNullException("input");
        removed=0;
        var original=(DxfArcGeometry.Point[])input.Clone();
        if(DxfRingValidator.Validate(original).Length!=0) return original;
        var p=new List<DxfArcGeometry.Point>(original);
        bool changed=true;
        while(changed&&p.Count>3) {
            changed=false;
            for(int i=0;i<p.Count;i++) {
                var a=p[(i+p.Count-1)%p.Count]; var b=p[i]; var c=p[(i+1)%p.Count];
                double cross=(b.X-a.X)*(c.Y-a.Y)-(b.Y-a.Y)*(c.X-a.X);
                if(cross!=0||b.X<Math.Min(a.X,c.X)||b.X>Math.Max(a.X,c.X)||
                    b.Y<Math.Min(a.Y,c.Y)||b.Y>Math.Max(a.Y,c.Y)) continue;
                p.RemoveAt(i); changed=true; break;
            }
        }
        var result=p.ToArray();
        double area=Area(original), after=Area(result);
        if(DxfRingValidator.Validate(result).Length!=0||Math.Sign(area)!=Math.Sign(after)||
            Math.Abs(after-area)>Math.Abs(area)*0.0001) return original;
        removed=original.Length-result.Length;
        return result;
    }
}


/// <summary>Conservative endpoint closure for a single linear contour.
/// Does not join separate entities or modify the supplied vertices.</summary>
public static class DxfGapRepair {
    /// <summary>Attempts to close an open contour by adding its implicit closing edge.
    /// The gap must not exceed the supplied physical tolerance, converted by the
    /// caller into drawing units. A valid simple ring is required after closure.
    /// No vertex is moved, and the original array is never modified.
    /// This local check does not establish clearance from neighboring contours.</summary>
    /// <param name="points">Open boundary, without an exact repeated endpoint.</param>
    /// <param name="tolerance">Maximum permitted endpoint gap in drawing units.</param>
    /// <param name="gap">Measured endpoint distance, or NaN for insufficient vertices.</param>
    /// <returns>True only if the proposed implicit closing edge passes validation.</returns>
    public static bool CanClose(DxfArcGeometry.Point[] points,double tolerance,out double gap) {
        if(points==null) throw new ArgumentNullException("points");
        if(double.IsNaN(tolerance)||double.IsInfinity(tolerance)||tolerance<=0)
            throw new ArgumentOutOfRangeException("tolerance");
        gap=double.NaN;
        if(points.Length<3) return false;
        var a=points[0]; var b=points[points.Length-1];
        double dx=a.X-b.X,dy=a.Y-b.Y;
        gap=Math.Sqrt(dx*dx+dy*dy);
        if(double.IsNaN(gap)||double.IsInfinity(gap)||gap==0||gap>tolerance) return false;
        return DxfRingValidator.Validate(points).Length==0;
    }
}


/// <summary>Proposes a single local vertex deletion on an already valid ring.
/// Invalid rings require a separate reconstruction policy. No cumulative edits
/// are performed, and neighboring clearance must be checked by the caller.</summary>
public static class DxfNearVertexRepair {
    private static double Area(DxfArcGeometry.Point[] p) {
        double sum=0;
        for(int i=1;i<p.Length-1;i++)
            sum+=(p[i].X-p[0].X)*(p[i+1].Y-p[0].Y)-(p[i].Y-p[0].Y)*(p[i+1].X-p[0].X);
        return sum/2;
    }
    private static double Distance(DxfArcGeometry.Point a,DxfArcGeometry.Point b) {
        double x=a.X-b.X,y=a.Y-b.Y;
        return Math.Sqrt(x*x+y*y);
    }
    /// <summary>Returns a unique valid deletion candidate, or an unchanged copy.
    /// Deleting a vertex within tolerance of its neighbor bounds the local
    /// boundary displacement by that distance. Both deletion alternatives are
    /// considered; ambiguous repairs are rejected rather than chosen arbitrarily.
    /// Relative area change must not exceed 0.01 percent.</summary>
    public static DxfArcGeometry.Point[] Repair(DxfArcGeometry.Point[] input,double tolerance,out int removedIndex) {
        if(input==null) throw new ArgumentNullException("input");
        if(double.IsNaN(tolerance)||double.IsInfinity(tolerance)||tolerance<=0)
            throw new ArgumentOutOfRangeException("tolerance");
        removedIndex=-1;
        var original=(DxfArcGeometry.Point[])input.Clone();
        if(input.Length<=3||DxfRingValidator.Validate(original).Length!=0) return original;
        double area=Area(original);
        if(area==0||double.IsInfinity(area)||double.IsNaN(area)) return original;
        DxfArcGeometry.Point[] accepted=null;
        int index=-1;
        for(int i=0;i<input.Length;i++) {
            if(Math.Min(Distance(input[i],input[(i+input.Length-1)%input.Length]),
                        Distance(input[i],input[(i+1)%input.Length]))>tolerance) continue;
            var candidate=new List<DxfArcGeometry.Point>(original);
            candidate.RemoveAt(i);
            var ring=candidate.ToArray();
            double after=Area(ring);
            if(double.IsNaN(after)||double.IsInfinity(after)||Math.Sign(area)!=Math.Sign(after)||
                Math.Abs(after-area)>Math.Abs(area)*0.0001||
                DxfRingValidator.Validate(ring).Length!=0) continue;
            if(accepted!=null) return original;
            accepted=ring; index=i;
        }
        if(accepted==null) return original;
        removedIndex=index;
        return accepted;
    }
}


/// <summary>Repairs one exactly retraced, bounded spike in an invalid ring.
/// General self-intersections and approximate retracing are not repaired.
/// Neighboring clearance validation remains the caller's responsibility.</summary>
public static class DxfSpikeRepair {
    private static bool Same(DxfArcGeometry.Point a,DxfArcGeometry.Point b) {
        return a.X==b.X && a.Y==b.Y;
    }
    /// <summary>Recognizes A-B-A where the excursion from A to B is within
    /// tolerance. Removing B and the repeated A preserves the enclosed region
    /// because the two removed edges traverse the same segment in opposite
    /// directions. Accepts only one candidate that yields a valid simple ring.
    /// Returns an independent unchanged copy when no unique repair exists.</summary>
    /// <param name="input">Original ring without repeated closing endpoint.</param>
    /// <param name="tolerance">Maximum spike length in drawing units.</param>
    /// <param name="spikeIndex">Removed spike tip index, or -1 if unchanged.</param>
    public static DxfArcGeometry.Point[] Repair(DxfArcGeometry.Point[] input,double tolerance,out int spikeIndex) {
        if(input==null) throw new ArgumentNullException("input");
        if(double.IsNaN(tolerance)||double.IsInfinity(tolerance)||tolerance<=0)
            throw new ArgumentOutOfRangeException("tolerance");
        spikeIndex=-1;
        var original=(DxfArcGeometry.Point[])input.Clone();
        int n=original.Length;
        if(n<5||DxfRingValidator.Validate(original).Length==0) return original;
        DxfArcGeometry.Point[] accepted=null;
        int index=-1;
        for(int i=0;i<n;i++) {
            int previous=(i+n-1)%n,next=(i+1)%n;
            var a=original[previous]; var b=original[i];
            if(!Same(a,original[next])||Same(a,b)) continue;
            double dx=b.X-a.X,dy=b.Y-a.Y;
            double length=Math.Sqrt(dx*dx+dy*dy);
            if(double.IsNaN(length)||double.IsInfinity(length)||length>tolerance) continue;
            var candidate=new List<DxfArcGeometry.Point>(n-2);
            for(int j=0;j<n;j++) if(j!=i&&j!=next) candidate.Add(original[j]);
            var ring=candidate.ToArray();
            if(DxfRingValidator.Validate(ring).Length!=0) continue;
            if(accepted!=null) return original;
            accepted=ring; index=i;
        }
        if(accepted==null) return original;
        spikeIndex=index;
        return accepted;
    }
}


/// <summary>Local contour analysis. Acceptance here is provisional: cross-contour
/// overlap, nesting, clearance and unsupported entity checks are required before export.</summary>
public static class DxfContourAnalysis {
    public sealed class Result {
        public readonly string Handle,Disposition;
        public readonly DxfArcGeometry.Point[] Points;
        public readonly string[] Diagnostics;
        internal Result(string handle,string disposition,DxfArcGeometry.Point[] points,List<string> diagnostics) {
            Handle=handle; Disposition=disposition; Points=points; Diagnostics=diagnostics.ToArray();
        }
    }
    /// <summary>Converts curves and applies bounded local repairs in a fixed order.
    /// Tolerances are in drawing units. Disabling repair prevents gap closure,
    /// spike removal and optional simplification, but exact endpoint normalization
    /// remains part of representation conversion. No input geometry is mutated.</summary>
    public static Result Analyze(DxfPolylineReader.Contour contour,double sagitta,double tolerance,int maxVertices,bool repair) {
        if(contour==null) throw new ArgumentNullException("contour");
        if(double.IsNaN(tolerance)||double.IsInfinity(tolerance)||tolerance<=0)
            throw new ArgumentOutOfRangeException("tolerance");
        var notes=new List<string>();
        DxfArcGeometry.Point[] points=new DxfArcGeometry.Point[0];
        bool changed=false;
        try {
            var built=DxfContourBuilder.Build(contour,sagitta,maxVertices);
            points=built.Points;
            if(built.RemovedDuplicates>0) {
                notes.Add("Normalized duplicate vertices: "+built.RemovedDuplicates);
                changed=true;
            }
            if(!built.Closed) {
                double gap;
                bool closed=repair&&DxfGapRepair.CanClose(points,tolerance,out gap);
                // A completed ring followed by a single redundant straight tail
                // along its first edge is not an open gap. Never trim off-edge tails.
                if(!closed&&repair&&points.Length>=5) {
                    int n=points.Length;
                    var start=points[0]; var repeat=points[n-2]; var tail=points[n-1]; var next=points[1];
                    double vx=next.X-start.X,vy=next.Y-start.Y;
                    double tx=tail.X-start.X,ty=tail.Y-start.Y;
                    double length=vx*vx+vy*vy;
                    double projection=length>0?(tx*vx+ty*vy)/length:-1;
                    double cross=Math.Abs(vx*ty-vy*tx);
                    bool retraced=projection>0&&projection<=1&&cross<=1e-10*Math.Sqrt(length)*Math.Sqrt(tx*tx+ty*ty);
                    // A terminal tail may follow the incoming tessellated arc.
                    // Require the entire straight tail to remain within a narrow
                    // corridor of the completed boundary, not merely its endpoint.
                    double corridor=3*tolerance;
                    if(!retraced&&start.X==repeat.X&&start.Y==repeat.Y) {
                        double tailLength=Math.Sqrt(tx*tx+ty*ty);
                        double steps=Math.Ceiling(tailLength/corridor);
                        if(steps>=1&&steps<=100000) {
                            int samples=(int)steps;
                            retraced=true;
                            for(int k=1;k<=samples&&retraced;k++) {
                                double x=start.X+tx*k/samples,y=start.Y+ty*k/samples;
                                double best=double.PositiveInfinity;
                                for(int j=n-3;j>=0;j--) {
                                    var a=points[j]; var b=points[j+1];
                                    double dx=b.X-a.X,dy=b.Y-a.Y,l=dx*dx+dy*dy;
                                    double t=l==0?0:Math.Max(0,Math.Min(1,((x-a.X)*dx+(y-a.Y)*dy)/l));
                                    double px=x-a.X-t*dx,py=y-a.Y-t*dy;
                                    best=Math.Min(best,px*px+py*py);
                                    if(best<=corridor*corridor) break;
                                }
                                if(best>corridor*corridor) retraced=false;
                            }
                        }
                    }
                    if(start.X==repeat.X&&start.Y==repeat.Y&&retraced) {
                        var ring=new DxfArcGeometry.Point[n-2];
                        Array.Copy(points,ring,ring.Length);
                        if(DxfRingValidator.Validate(ring).Length==0) {
                            points=ring; closed=true;
                            notes.Add("Removed redundant terminal segment along completed ring.");
                        }
                    }
                }
                if(!closed&&repair&&points.Length>=4) {
                    var first=points[0]; var last=points[points.Length-1];
                    double ex=first.X-last.X,ey=first.Y-last.Y;
                    double distance=Math.Sqrt(ex*ex+ey*ey);
                    if(distance>0&&distance<=tolerance) {
                        // Collapse only the near-coincident terminal pair. Retain
                        // the original first endpoint; all other vertices stay fixed.
                        var candidate=new DxfArcGeometry.Point[points.Length-1];
                        Array.Copy(points,candidate,candidate.Length);
                        if(DxfRingValidator.Validate(candidate).Length==0) {
                            points=candidate; closed=true;
                            notes.Add("Normalized near-coincident terminal vertices.");
                        }
                    }
                }
                if(!closed) {
                    double dx=points.Length>0?points[0].X-points[points.Length-1].X:double.NaN, dy=points.Length>0?points[0].Y-points[points.Length-1].Y:double.NaN;
                    double measured=Math.Sqrt(dx*dx+dy*dy);
                    notes.Add(string.Format(System.Globalization.CultureInfo.InvariantCulture,"Open contour: gap={0:G9}, repair limit={1:G9} (drawing units). {2}",measured,tolerance,!repair?"Repair not attempted.":measured>tolerance?"Gap exceeds safe limit.":"Closing edge would not form a valid ring."));
                    notes.AddRange(DxfRingValidator.Validate(points));
                    return new Result(contour.Handle,"Rejected",points,notes);
                }
                notes.Add("Closed bounded endpoint gap.");
                changed=true;
            }
            if(repair) {
                int index;
                points=DxfSpikeRepair.Repair(points,tolerance,out index);
                if(index>=0) { notes.Add("Removed exactly retraced spike at vertex "+index); changed=true; }
                points=DxfNearVertexRepair.Repair(points,tolerance,out index);
                if(index>=0) { notes.Add("Removed near-duplicate vertex "+index); changed=true; }
                int removed;
                points=DxfRingRepair.Simplify(points,out removed);
                if(removed>0) { notes.Add("Removed collinear vertices: "+removed); changed=true; }
            }
            var errors=DxfRingValidator.Validate(points);
            notes.AddRange(errors);
            return new Result(contour.Handle,errors.Length>0?"Rejected":changed?"Repaired":"Accepted",points,notes);
        } catch(FormatException ex) {
            notes.Add(ex.Message);
        } catch(ArgumentException ex) {
            notes.Add(ex.Message);
        } catch(InvalidOperationException ex) {
            notes.Add(ex.Message);
        }
        return new Result(contour.Handle,"Rejected",points,notes);
    }
}


// Prototype: workers must use immutable input and must never invoke PowerShell.
public static class ConcurrentPourScheduler {
    public static TResult[] Run<TJob, TResult>(TJob[] jobs, int maxWorkers,
        Func<TJob, TResult> analyze, CancellationToken cancellation) {
        if (jobs == null) throw new ArgumentNullException("jobs");
        if (analyze == null) throw new ArgumentNullException("analyze");
        if (maxWorkers < 1) throw new ArgumentOutOfRangeException("maxWorkers");
        cancellation.ThrowIfCancellationRequested();
        var results = new TResult[jobs.Length];
        if (jobs.Length == 0) return results;
        var pending = new ConcurrentQueue<int>();
        for (int i = 0; i < jobs.Length; i++) pending.Enqueue(i);
        using (var stop = CancellationTokenSource.CreateLinkedTokenSource(cancellation)) {
            int count = Math.Min(maxWorkers, jobs.Length);
            var workers = new Task[count];
            for (int w = 0; w < count; w++) {
                workers[w] = Task.Factory.StartNew(delegate {
                    try {
                        int index;
                        while (!stop.IsCancellationRequested && pending.TryDequeue(out index)) {
                            stop.Token.ThrowIfCancellationRequested();
                            results[index] = analyze(jobs[index]);
                        }
                    } catch {
                        stop.Cancel();
                        throw;
                    }
                }, CancellationToken.None, TaskCreationOptions.None, TaskScheduler.Default);
            }
            Task.WaitAll(workers);
            cancellation.ThrowIfCancellationRequested();
        }
        return results;
    }
}


/// <summary>Schedules independent local contour analysis jobs. Results retain
/// input order regardless of worker completion order. Cross-contour checks
/// must run after this batch; workers do not modify XML or call PowerShell.</summary>
public static class DxfBatchAnalysis {
    /// <summary>Runs local geometry analysis using the existing concurrent scheduler.
    /// The caller must not mutate contour vertices while analysis is running.
    /// Cancellation is observed between jobs, not within an individual contour.
    /// Unexpected worker failures abort the batch rather than return partial results.</summary>
    public static DxfContourAnalysis.Result[] Run(DxfPolylineReader.Contour[] contours,
        double sagitta,double tolerance,int maxVertices,bool repair,int workers,
        CancellationToken cancellation) {
        return ConcurrentPourScheduler.Run<DxfPolylineReader.Contour,DxfContourAnalysis.Result>(
            contours,workers,delegate(DxfPolylineReader.Contour contour) {
                return DxfContourAnalysis.Analyze(contour,sagitta,tolerance,maxVertices,repair);
            },cancellation);
    }
}


/// <summary>Reads $INSUNITS from the ASCII DXF HEADER. Missing or zero
/// units require explicit user selection; unsupported units fail closed.</summary>
public static class DxfUnits {
    public static int Read(string path) {
        bool header=false,section=false,pending=false,found=false,eof=false;
        int units=0;
        using(var reader=new StreamReader(path)) {
            string line;
            while((line=reader.ReadLine())!=null) {
                string value=reader.ReadLine();
                int code;
                if(value==null||!int.TryParse(line.Trim(),NumberStyles.Integer,CultureInfo.InvariantCulture,out code))
                    throw new FormatException("Invalid DXF group pair.");
                value=value.Trim();
                if(pending) {
                    if(code!=70||!int.TryParse(value,NumberStyles.Integer,CultureInfo.InvariantCulture,out units)||units<0)
                        throw new FormatException("Invalid DXF INSUNITS.");
                    pending=false; found=true; continue;
                }
                if(section) {
                    if(code!=2) throw new FormatException("Invalid DXF section.");
                    header=value=="HEADER"; section=false; continue;
                }
                if(code==0) {
                    if(value=="SECTION") section=true;
                    if(value=="ENDSEC") header=false;
                    if(value=="EOF") { eof=true; break; }
                }
                if(header&&code==9&&value=="$INSUNITS") {
                    if(found) throw new FormatException("Duplicate DXF INSUNITS.");
                    pending=true;
                }
            }
        }
        if(!eof||pending||section) throw new FormatException("Incomplete DXF.");
        return units;
    }
    /// <summary>Returns physical inches per drawing unit. An explicit override
    /// is permitted only for unitless drawings or when matching declared units.</summary>
    public static double InchesPerUnit(int declared,int selected) {
        if(declared!=0&&selected!=0&&declared!=selected)
            throw new ArgumentException("Selected units conflict with declared DXF units.");
        switch(declared==0?selected:declared) {
            case 1:return 1.0;
            case 2:return 12.0;
            case 4:return 1.0/25.4;
            case 5:return 10.0/25.4;
            case 6:return 1000.0/25.4;
            case 8:return 0.000001;
            case 9:return 0.001;
            case 13:return 0.001/25.4;
            case 0:throw new ArgumentException("Unitless DXF requires explicit units.");
            default:throw new NotSupportedException("Unsupported DXF drawing units.");
        }
    }
}


/// <summary>Checks locally valid contours on one destination copper layer.
/// Bounding-box sweep avoids comparing distant outlines. Distances are in
/// drawing units and describe outlines, not the final filled copper clearance.</summary>
public static class DxfContourRelationships {
    private sealed class Entry {
        public int Index;
        public DxfArcGeometry.Point[] P;
        public double X0,X1,Y0,Y1;
    }
    public sealed class Finding {
        public readonly int First,Second;
        public readonly string Kind;
        public readonly double Distance;
        internal Finding(int a,int b,string kind,double distance) {
            First=Math.Min(a,b); Second=Math.Max(a,b); Kind=kind; Distance=distance;
        }
    }
    public static Finding[] Check(DxfContourAnalysis.Result[] results,double clearance) {
        if(results==null) throw new ArgumentNullException("results");
        if(double.IsNaN(clearance)||double.IsInfinity(clearance)||clearance<0)
            throw new ArgumentOutOfRangeException("clearance");
        var entries=new List<Entry>();
        for(int i=0;i<results.Length;i++) {
            if(results[i].Disposition=="Rejected") continue;
            var p=results[i].Points;
            var e=new Entry {Index=i,P=p,X0=p[0].X,X1=p[0].X,Y0=p[0].Y,Y1=p[0].Y};
            foreach(var v in p) {
                e.X0=Math.Min(e.X0,v.X); e.X1=Math.Max(e.X1,v.X);
                e.Y0=Math.Min(e.Y0,v.Y); e.Y1=Math.Max(e.Y1,v.Y);
            }
            entries.Add(e);
        }
        entries.Sort(delegate(Entry a,Entry b) {
            int c=a.X0.CompareTo(b.X0); return c!=0?c:a.Index.CompareTo(b.Index);
        });
        var findings=new List<Finding>();
        for(int i=0;i<entries.Count;i++) {
            var a=entries[i];
            for(int j=i+1;j<entries.Count;j++) {
                var b=entries[j];
                if(b.X0-a.X1>clearance) break;
                if(b.Y0-a.Y1>clearance||a.Y0-b.Y1>clearance) continue;
                double distance=double.PositiveInfinity;
                bool intersect=false;
                for(int k=0;k<a.P.Length&&!intersect;k++)
                    for(int l=0;l<b.P.Length;l++) {
                        var p=a.P[k]; var q=a.P[(k+1)%a.P.Length];
                        var r=b.P[l]; var s=b.P[(l+1)%b.P.Length];
                        if(Intersects(p,q,r,s)) {intersect=true;break;}
                        distance=Math.Min(distance,Math.Min(Math.Min(Distance(p,r,s),Distance(q,r,s)),Math.Min(Distance(r,p,q),Distance(s,p,q))));
                    }
                if(intersect) findings.Add(new Finding(a.Index,b.Index,"BoundaryIntersection",0));
                else if(Inside(a.P[0],b.P)||Inside(b.P[0],a.P))
                    findings.Add(new Finding(a.Index,b.Index,"Nested",distance));
                else if(distance<clearance)
                    findings.Add(new Finding(a.Index,b.Index,"NearClearance",distance));
            }
        }
        findings.Sort(delegate(Finding a,Finding b) {
            int c=a.First.CompareTo(b.First);return c!=0?c:a.Second.CompareTo(b.Second);
        });
        return findings.ToArray();
    }
    private static double Cross(DxfArcGeometry.Point a,DxfArcGeometry.Point b,DxfArcGeometry.Point p) {
        return (b.X-a.X)*(p.Y-a.Y)-(b.Y-a.Y)*(p.X-a.X);
    }
    private static bool On(DxfArcGeometry.Point a,DxfArcGeometry.Point b,DxfArcGeometry.Point p) {
        return p.X>=Math.Min(a.X,b.X)&&p.X<=Math.Max(a.X,b.X)&&p.Y>=Math.Min(a.Y,b.Y)&&p.Y<=Math.Max(a.Y,b.Y);
    }
    private static bool Intersects(DxfArcGeometry.Point a,DxfArcGeometry.Point b,DxfArcGeometry.Point c,DxfArcGeometry.Point d) {
        double x=Cross(a,b,c),y=Cross(a,b,d),z=Cross(c,d,a),w=Cross(c,d,b);
        return ((x>0&&y<0||x<0&&y>0)&&(z>0&&w<0||z<0&&w>0))||
            (x==0&&On(a,b,c))||(y==0&&On(a,b,d))||(z==0&&On(c,d,a))||(w==0&&On(c,d,b));
    }
    private static bool Inside(DxfArcGeometry.Point p,DxfArcGeometry.Point[] ring) {
        bool inside=false;
        for(int i=0,j=ring.Length-1;i<ring.Length;j=i++) {
            var a=ring[i];var b=ring[j];
            if((a.Y>p.Y)!=(b.Y>p.Y)&&p.X<(b.X-a.X)*(p.Y-a.Y)/(b.Y-a.Y)+a.X) inside=!inside;
        }
        return inside;
    }
    private static double Distance(DxfArcGeometry.Point p,DxfArcGeometry.Point a,DxfArcGeometry.Point b) {
        double x=b.X-a.X,y=b.Y-a.Y;
        double t=Math.Max(0,Math.Min(1,((p.X-a.X)*x+(p.Y-a.Y)*y)/(x*x+y*y)));
        double dx=p.X-a.X-t*x,dy=p.Y-a.Y-t*y;
        return Math.Sqrt(dx*dx+dy*dy);
    }
}


/// <summary>Native DXF preflight for one explicitly selected source layer.
/// Physical tolerances are expressed in inches. Geometry remains in source
/// units until the merge engine applies its coordinate transform.</summary>
public static class DxfImportAnalysis {
    public sealed class Result {
        public readonly double InchesPerUnit;
        public readonly DxfContourAnalysis.Result[] Contours;
        public readonly DxfContourRelationships.Finding[] Relationships;
        public readonly bool CanExport;
        public readonly int WorkerCount;
        internal Result(double scale,DxfContourAnalysis.Result[] contours,DxfContourRelationships.Finding[] relationships,int workerCount) {
            WorkerCount=workerCount;
            InchesPerUnit=scale; Contours=contours; Relationships=relationships;
            bool allowed=contours.Length>0;
            foreach(var c in contours) if(c.Disposition=="Rejected") allowed=false;
            foreach(var r in relationships) if(r.Kind!="NearClearance") allowed=false;
            CanExport=allowed;
        }
    }
    /// <summary>Runs all local and cross-contour checks without writing files.
    /// Near-clearance findings are advisory because DipTrace applies final copper
    /// clearance during repour. Intersections and nesting are blocking.</summary>
    public static Result Run(string path,string layer,int selectedUnits,double sagittaInches,
        double repairInches,double clearanceInches,int maxVertices,bool repair,int workers,
        CancellationToken cancellation) {
        if(string.IsNullOrWhiteSpace(layer)) throw new ArgumentException("Select a source layer.");
        cancellation.ThrowIfCancellationRequested();
        double scale=DxfUnits.InchesPerUnit(DxfUnits.Read(path),selectedUnits);
        var contours=DxfPolylineReader.Read(path,layer);
        // Reserve CPU headroom and avoid scheduling more workers than jobs.
        int limit=workers==0?Math.Max(1,Math.Min(16,(int)Math.Floor(Environment.ProcessorCount*0.75))):workers;
        int actual=Math.Max(1,Math.Min(limit,contours.Length));
        var results=DxfBatchAnalysis.Run(contours,sagittaInches/scale,repairInches/scale,maxVertices,repair,actual,cancellation);
        cancellation.ThrowIfCancellationRequested();
        var relationships=DxfContourRelationships.Check(results,clearanceInches/scale);
        cancellation.ThrowIfCancellationRequested();
        return new Result(scale,results,relationships,actual);
    }
}

'@
  }
  $analysis=[DxfImportAnalysis]::Run($sourceFull,$DxfLayer,$DxfUnits,0.00005,0.00005,0.020,100000,(-not $DisableDxfRepair),$MaxThreads,[Threading.CancellationToken]::None)
  Report "DXF resource policy: logical processors=$([Environment]::ProcessorCount); requested limit=$MaxThreads; scheduled workers=$($analysis.WorkerCount)"
  foreach ($c in $analysis.Contours) {Report "DXF $($c.Handle): $($c.Disposition) $($c.Diagnostics -join '; ')"}
  foreach ($f in $analysis.Relationships) {Report "DXF relationship $($f.First)/$($f.Second): $($f.Kind); distance=$($f.Distance)"}
  if (-not $analysis.CanExport) {
    $allowed=$AllowDxfBoundaryIntersections -and $analysis.Contours.Length -gt 0 -and @($analysis.Contours | Where-Object {$_.Disposition -eq 'Rejected'}).Count -eq 0 -and @($analysis.Relationships | Where-Object {$_.Kind -notin @('NearClearance','BoundaryIntersection')}).Count -eq 0
    if (-not $allowed) {throw 'DXF preflight blocked export. Review diagnostics.'}
    Write-Warning 'Intersecting DXF outlines explicitly allowed. Repour and run DRC in DipTrace.'
  }
  $source=New-Object System.Xml.XmlDocument
  $source.LoadXml('<Source Units="inch"><Board><Shapes/></Board></Source>')
  $shapes=$source.SelectSingleNode('/Source/Board/Shapes')
  foreach ($c in $analysis.Contours) {
    $shape=$source.CreateElement('Shape')
    $shape.SetAttribute('Type','Polygon')
    $shape.SetAttribute('Layer','Signal/Plane')
    $points=$source.CreateElement('Points')
    foreach ($v in $c.Points) {
      $p=$source.CreateElement('Point')
      $p.SetAttribute('X',($v.X*$analysis.InchesPerUnit).ToString('R',$culture))
      $p.SetAttribute('Y',($v.Y*$analysis.InchesPerUnit).ToString('R',$culture))
      [void]$points.AppendChild($p)
    }
    [void]$shape.AppendChild($points)
    [void]$shapes.AppendChild($shape)
  }
  $SourceMode='Shapes'
} else {$source=Read-DipXml $sourceFull}
$sourceLoadMs=$initStage.Elapsed.TotalMilliseconds
$padBuildMs=0.0; $routeBuildMs=0.0
$targetLayers=Get-CopperLayerTable $target
if ($targetLayers.ById.Count -eq 0) {throw 'Destination has no documented copper layer definitions.'}
$layerMap=Get-CopperLayerMap (Get-CopperLayerTable $source) $targetLayers
$shapeOverride=if ($PSBoundParameters.ContainsKey('TargetLayer')) {[string]$TargetLayer} else {''}
if ($nativeDxf) {
  $shapeOverride=if ($DxfSide -eq 'Bottom') {$targetLayers.Bottom} else {$targetLayers.Top}
  if ($null -eq $shapeOverride) {throw 'Requested DXF destination side is unavailable.'}
  $AllowUnitConversion=$true
}
$targetUnit=Get-DocumentUnit $target
$sourceUnit=Get-DocumentUnit $source
$factor=Get-Factor $sourceUnit $targetUnit
$settingFactor=if ($SettingsUnits -eq 'target') {1.0} else {Get-Factor $SettingsUnits $targetUnit}
$Clearance*=$settingFactor;
$LineWidth*=$settingFactor;
$LineSpacing*=$settingFactor;
$SpokeWidth*=$settingFactor
# Preserve v1.2.1 defaults in destination units; explicitly supplied values use SettingsUnits.
if ($PSBoundParameters.ContainsKey('BoardClearance')) {$BoardClearance*=$settingFactor}
if ($PSBoundParameters.ContainsKey('MinimumArea')) {$MinimumArea*=($settingFactor*$settingFactor)}
$dimensions=[ordered]@{Clearance=$Clearance;LineWidth=$LineWidth;LineSpacing=$LineSpacing;SpokeWidth=$SpokeWidth}
foreach ($dimension in $dimensions.GetEnumerator()) {
  $v=$dimension.Value
  if ($v -le 0 -or [double]::IsNaN($v) -or [double]::IsInfinity($v)) {
    throw "Invalid pour dimension $($dimension.Key)=$(Num $v) ($targetUnit): expected a finite positive value."
  }
}
Report "Pour defaults ($targetUnit): clearance=$Clearance; width=$LineWidth; spacing=$LineSpacing; spoke=$SpokeWidth"
$assigned=0;
$pouredCount=0;
$unpouredCount=0;
$unassigned=0;
$reviewCount=0;
$reviewList=New-Object 'System.Collections.Generic.List[string]'
$reviewRows=New-Object 'System.Collections.Generic.List[object]'
if ($factor -ne 1 -and -not $AllowUnitConversion) { throw "Units differ ($sourceUnit -> $targetUnit). Re-run with -AllowUnitConversion after checking coordinate origins." }
# Shared coordinate transform for preflight and exported polygon vertices.
<#
.SYNOPSIS
    Apply a resolved scale and translation to one coordinate.
.OUTPUTS
    Double in destination units.
#>
function Convert-CoordinateValue([double]$Value,[double]$Scale,[double]$Translation) {
  return ($Value*$Scale+$Translation)
}
# Normalize source coordinates in destination units before any geometry decisions.
$transform=Get-CoordinateTransform -source $source -target $target -factor $factor `
  -GeometryScale $GeometryScale -OffsetX $OffsetX -OffsetY $OffsetY `
  -CoordinateAlignment $CoordinateAlignment -targetUnit $targetUnit -culture $culture
$factor=$transform.Factor
$dx=$transform.X; $dy=$transform.Y
$so=$transform.SourceOrigin; $to=$transform.TargetOrigin
$hasOrigins=$transform.HasOrigins
$originDx=$transform.OriginX; $originDy=$transform.OriginY
$scaleDx=$transform.ScaleX; $scaleDy=$transform.ScaleY
$transform=$null
# Prepare destination pour container and duplicate index.
$targetPours=$target.SelectSingleNode('/Source/Board/CopperPours')
if ($null -eq $targetPours) { $targetPours=$target.CreateElement('CopperPours'); [void]$target.SelectSingleNode('/Source/Board').AppendChild($targetPours) }
$nextId=Test-PourIdSequence $targetPours
$existing=New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::Ordinal)
foreach ($p in @($targetPours.SelectNodes('./CopperPour'))) { [void]$existing.Add((Get-PolygonSignature $p)) }
$sourcePours=@($source.SelectNodes('/Source/Board/CopperPours/CopperPour'))
$sourceShapes=@($source.SelectNodes('/Source/Board/Shapes/Shape'))
if ($SourceMode -eq 'Auto') { if ($sourcePours.Count -gt 0) { $SourceMode='Pours' } else { $SourceMode='Shapes' } }
$verifiedSourceNets=if ($AutoAssignNet -and $SourceMode -eq 'Pours') {Get-VerifiedSourceNetMap $source $target} else {@{}}
$items=@(if ($SourceMode -eq 'Pours') { $sourcePours } else {
  $sourceShapes | Where-Object {$_.GetAttribute('Layer') -in @('Signal/Plane','3')}
})
Report "Source mode: $SourceMode; source units: $sourceUnit; target units: $targetUnit; scale: $factor"
Report "Shapes detected: $($sourceShapes.Count); source pours detected: $($sourcePours.Count); existing destination pours: $nextId"
foreach ($group in @($sourceShapes | Group-Object -Property { $_.GetAttribute('Type') })) { Report "Shape type $($group.Name): $($group.Count)" }
$initialCount=$nextId
if ($items.Count -eq 0) { throw "No $SourceMode found in source XML." }
# Alignment uses pads even when a verified source net makes route evidence unnecessary.
$initStage.Restart()
$evidence=Get-PadEvidence $target $targetLayers
$padBuildMs=$initStage.Elapsed.TotalMilliseconds
Report "Footprint pad evidence count: $($evidence.Count)"
$needsRouteEvidence=$AutoAssignNet -and $SourceMode -eq 'Shapes'
if ($AutoAssignNet -and $SourceMode -eq 'Pours') {
  foreach ($item in $items) {
    if (-not $layerMap.ContainsKey($item.GetAttribute('Lay'))) {continue}
    $layerId=$layerMap[$item.GetAttribute('Lay')]
    if ($layerId -in $targetLayers.Outer -and -not $verifiedSourceNets.ContainsKey($item.GetAttribute('NetId'))) {
      $needsRouteEvidence=$true
      break
    }
  }
}
$routes=@()
if ($needsRouteEvidence) {
  Report 'Net assignment algorithm: Geometric Evidence Net Assignment v2.0 (weighted authoritative; legacy comparison)'
  $initStage.Restart()
  $routes=@(Get-RouteEvidence -doc $target -pads $evidence -layers $targetLayers.Outer)
  $routeBuildMs=$initStage.Elapsed.TotalMilliseconds
  Report "Route evidence records: $($routes.Count)"
}
$initStage.Restart()
$script:layerEvidence=New-LayerEvidenceIndex -Pads $evidence -Routes $routes -Layers $targetLayers.Outer -IncludeRoutes:$needsRouteEvidence
$indexBuildMs=$initStage.Elapsed.TotalMilliseconds
Report "Spatial bounds index active: $script:compiledGeometry"
$initStage.Restart()
$checks=@([pscustomobject]@{Name='Preserve';X=$scaleDx;Y=$scaleDy})
if ($hasOrigins -and ($originDx -ne 0 -or $originDy -ne 0)) {$checks+= [pscustomobject]@{Name='Origins';X=($originDx+$scaleDx);Y=($originDy+$scaleDy)}}
$checks+= [pscustomobject]@{Name='Selected';X=$dx;Y=$dy}
$outlinePoints=@($target.SelectNodes('/Source/Board/BoardOutline/Points/Point'))
$obx=$outlinePoints | ForEach-Object {[double]::Parse($_.GetAttribute('X'),$culture)} | Measure-Object -Minimum -Maximum
$oby=$outlinePoints | ForEach-Object {[double]::Parse($_.GetAttribute('Y'),$culture)} | Measure-Object -Minimum -Maximum
$scores=@{}
$preflightCache=@{}
$preflightResults=@{}
$selectedTested=0; $selectedPadTested=0; $selectedOutside=0
# Detached shape nodes are prepared once and consumed by the final conversion.
$preparedShapes=New-Object 'System.Collections.Generic.Dictionary[System.Xml.XmlElement,System.Xml.XmlElement]'
$preparedVertices=New-Object 'System.Collections.Generic.Dictionary[System.Xml.XmlElement,object]'
foreach ($check in $checks) {
  $cacheKey=($factor.ToString('R',$culture)+'|'+$check.X.ToString('R',$culture)+'|'+$check.Y.ToString('R',$culture))
  if ($preflightCache.ContainsKey($cacheKey)) {
    $cached=$preflightCache[$cacheKey]
    $covered=$cached.Covered; $tested=$cached.Tested; $padTested=$cached.PadTested; $outside=$cached.Outside
    $minX=$cached.MinX; $maxX=$cached.MaxX; $minY=$cached.MinY; $maxY=$cached.MaxY
    Report "Alignment preflight $($check.Name): reused $($cached.Name) transformation"
  } else {
  $covered=0; $tested=0; $padTested=0; $outside=0
  $minX=[double]::PositiveInfinity; $minY=$minX; $maxX=[double]::NegativeInfinity; $maxY=$maxX
  foreach ($item in $items) {
    try {
      $layerId=Resolve-PourLayer -Item $item -Mode $SourceMode -LayerMap $layerMap -DefaultLayer $targetLayers.Top -ShapeOverride $shapeOverride
      if (-not $script:layerEvidence.ContainsKey($layerId)) {continue}
      if ($SourceMode -eq 'Shapes') {
        if (!$preparedShapes.ContainsKey($item)) {$preparedShapes.Add($item,(Convert-Shape -Shape $item -Doc $target -Lay $layerId))}
        $candidate=$preparedShapes[$item]
      } else {$candidate=$item}
    } catch {continue}
    if (!$preparedVertices.ContainsKey($item)) {
      $preparedVertices.Add($item,@($candidate.SelectNodes('./Points/Point') | ForEach-Object {
        [pscustomobject]@{X=[double]::Parse($_.GetAttribute('X'),$culture);Y=[double]::Parse($_.GetAttribute('Y'),$culture)}
      }))
    }
    $vertices=@($preparedVertices[$item] | ForEach-Object {
      if ($script:compiledGeometry) {
        [pscustomobject]@{X=[PourGeometryV2]::TransformCoordinate($_.X,$factor,$check.X);Y=[PourGeometryV2]::TransformCoordinate($_.Y,$factor,$check.Y)}
      } else {
      [pscustomobject]@{X=(Convert-CoordinateValue -Value ($_.X) -Scale $factor -Translation $check.X);Y=(Convert-CoordinateValue -Value ($_.Y) -Scale $factor -Translation $check.Y)}
      }
    })
    if ($vertices.Count -lt 3) {continue}
    $tested++
    if ($script:layerEvidence[$layerId].Pads.Records.Count -gt 0) {$padTested++}
    if ($script:compiledGeometry) {
      $boundsXY=New-Object 'double[]' ($vertices.Count*2)
      for ($vi=0;$vi -lt $vertices.Count;$vi++) {$boundsXY[2*$vi]=$vertices[$vi].X;$boundsXY[2*$vi+1]=$vertices[$vi].Y}
      $bounds=[PourGeometryV2]::Bounds($boundsXY)
      $xs=[pscustomobject]@{Minimum=$bounds[0];Maximum=$bounds[1]}
      $ys=[pscustomobject]@{Minimum=$bounds[2];Maximum=$bounds[3]}
    } else {
      $xs=$vertices | Measure-Object X -Minimum -Maximum
      $ys=$vertices | Measure-Object Y -Minimum -Maximum
    }
    $minX=[Math]::Min($minX,$xs.Minimum); $maxX=[Math]::Max($maxX,$xs.Maximum)
    $minY=[Math]::Min($minY,$ys.Minimum); $maxY=[Math]::Max($maxY,$ys.Maximum)
    if ($outlinePoints.Count -gt 0 -and ($xs.Maximum -lt $obx.Minimum -or $xs.Minimum -gt $obx.Maximum -or $ys.Maximum -lt $oby.Minimum -or $ys.Minimum -gt $oby.Maximum)) {$outside++}
    foreach ($pad in @(Get-NearbyEvidence -index $script:layerEvidence[$layerId].Pads -xs $xs -ys $ys)) {
      if ($pad.X -ge $xs.Minimum -and $pad.X -le $xs.Maximum -and $pad.Y -ge $ys.Minimum -and $pad.Y -le $ys.Maximum -and (Test-Inside -vertices $vertices -x $pad.X -y $pad.Y)) {$covered++;break}
    }
  }
  $preflightCache[$cacheKey]=[pscustomobject]@{Name=$check.Name;Covered=$covered;Tested=$tested;PadTested=$padTested;Outside=$outside;MinX=$minX;MaxX=$maxX;MinY=$minY;MaxY=$maxY}
  }
  $preflightResults[$check.Name]=$preflightCache[$cacheKey]
  $scores[$check.Name]=$covered
  if ($check.Name -eq 'Selected') {
    $selectedTested=$tested; $selectedPadTested=$padTested; $selectedOutside=$outside
    if ($tested -gt 0 -and $outlinePoints.Count -gt 0) {
      $bw=$obx.Maximum-$obx.Minimum; $bh=$oby.Maximum-$oby.Minimum
      $sw=$maxX-$minX; $sh=$maxY-$minY
      Report "Geometry dimensions ($targetUnit): PCB=$bw x $bh; transformed copper=$sw x $sh"
      foreach ($ratio in @(25.4,(1/25.4))) {
        if ($bw -gt 0 -and $bh -gt 0 -and [Math]::Abs($sw*$ratio/$bw-1) -lt 0.15 -and [Math]::Abs($sh*$ratio/$bh-1) -lt 0.15) {Report "WARNING possible unit-scale mismatch; evaluate additional scale $($GeometryScale*$ratio). Dimensions alone do not prove alignment."}
      }
    }
  }
  Report "Alignment preflight $($check.Name): $covered/$tested polygons contain pads on their destination layer; $outside outside stored outline bounds"
}
$recommended='Preserve'
if ($preflightResults.ContainsKey('Origins')) {
  $p=$preflightResults['Preserve']; $o=$preflightResults['Origins']
  if ($o.Outside -le $p.Outside -and $o.Covered -gt $p.Covered) {$recommended='Origins'}
  elseif ($o.Outside -lt $p.Outside -and $o.Covered -lt $p.Covered) {$recommended='Ambiguous - review geometry'}
}
Report "Alignment recommendation: $recommended (advisory; selected settings unchanged)"
if ($scores.ContainsKey('Origins') -and $scores['Origins'] -gt $scores['Preserve']) {Report 'WARNING origin translation improves pad containment; review Origins mode before manufacturing.'}
if (-not $AnalyzeOnly -and -not $AllowUnsafeAlignment -and $CoordinateAlignment -eq 'Origins' -and $scores['Selected'] -lt $scores['Preserve']) {throw 'Origin translation reduces pad containment. Use Preserve or verified Manual alignment.'}
if ($selectedTested -gt 0 -and (($selectedPadTested -ge 20 -and $scores['Selected']/$selectedPadTested -lt 0.05) -or $selectedOutside/$selectedTested -gt 0.5)) {
  Report 'WARNING selected alignment has very low pad containment or extensive off-board geometry.'
  if (-not $AnalyzeOnly -and -not $AllowUnsafeAlignment) {throw 'Unsafe alignment. Review analysis, adjust scale/offset, or explicitly use AllowUnsafeAlignment.'}
}
Report "Prepared geometry: $($preparedShapes.Count) reusable shapes; $($preparedVertices.Count) parsed polygons"
$preparedVertices.Clear()
$added=0;
$skipped=0;
$invalid=0;
$processed=0;
$converted=0
$priorityCandidates=New-Object 'System.Collections.Generic.List[object]'
$preflightMs=$initStage.Elapsed.TotalMilliseconds
Report ('Initialization profile: fingerprintCompileMs={0:F1}; targetLoadMs={1:F1}; baselineMs={2:F1}; sourceLoadMs={3:F1}; padBuildMs={4:F1}; routeBuildMs={5:F1}; indexBuildMs={6:F1}; preflightMs={7:F1}' -f $fingerprintCompileMs,$targetLoadMs,$baselineMs,$sourceLoadMs,$padBuildMs,$routeBuildMs,$indexBuildMs,$preflightMs)
Report ('PERF initialization ms={0:F1}' -f $phase.Elapsed.TotalMilliseconds)
$phase.Restart()
$importWorkers=if ($MaxThreads -eq 0) {[int][Math]::Max(1,[Math]::Min(16,[Math]::Floor([Environment]::ProcessorCount*0.75)))} else {$MaxThreads}
$importWindow=if ($script:compiledGeometry -and $AutoAssignNet -and $importWorkers -gt 1) {[Math]::Max(16,$importWorkers*4)} else {1}
for ($base=0;$base -lt $items.Count;$base+=$importWindow) {
  $pending=New-Object 'System.Collections.Generic.List[object]'
  $windowSignatures=New-Object 'System.Collections.Generic.HashSet[string]'
  # Keep the source cursor independent of coordinate translations (including zero offsets).
  $windowEnd=[Math]::Min($base+$importWindow,$items.Count)
  for ($sourceIndex=$base;$sourceIndex -lt $windowEnd;$sourceIndex++) {
  $item=$items[$sourceIndex]
  $processed++
  if ($processed -gt $items.Count) {throw 'Internal import error: source traversal exceeded item count.'}
  if ($processed -eq 1 -or $processed % 25 -eq 0 -or $processed -eq $items.Count) { Report "PROGRESS $processed/$($items.Count)" }
  try {
  $layerId=Resolve-PourLayer -Item $item -Mode $SourceMode -LayerMap $layerMap -DefaultLayer $targetLayers.Top -ShapeOverride $shapeOverride
  if (-not $layerId -or -not $targetLayers.ById.ContainsKey($layerId)) {throw "Invalid destination copper layer: '$layerId'"}
  if ($SourceMode -eq 'Pours') {
    $new=[System.Xml.XmlElement]$target.ImportNode($item,$true)
    $new.SetAttribute('Lay',$layerId)
    $new.RemoveAttribute('Poured');
    $new.RemoveAttribute('Selected');
    $new.RemoveAttribute('Group');
    $new.RemoveAttribute('ShieldGroup');
    $new.RemoveAttribute('TraceShieldGroup')
    $new.SetAttribute('NetId','-1');
    $new.SetAttribute('RegionsDone','N')
    # Imported dimensions are expressed in source units; area scales quadratically.
    if ($factor -ne 1) {
      foreach ($attr in @('Clearance','BoardClearance','LineWidth','LineSpacing','SpokeWidth','SMD_SpokeWidth','MinimumArea')) {
        if ($new.HasAttribute($attr)) {
          $scale = if ($attr -eq 'MinimumArea') {$factor*$factor} else {$factor}
          $new.SetAttribute($attr,(Num ([double]::Parse($new.GetAttribute($attr),$culture)*$scale)))
        }
      }
    }
    foreach ($n in @($new.SelectNodes('./Lines|./Polygons|./SpokeLine|./Regions'))) { [void]$new.RemoveChild($n) }
  } else {
    if ($preparedShapes.ContainsKey($item)) {
      $new=$preparedShapes[$item]
      [void]$preparedShapes.Remove($item)
    } else {$new=Convert-Shape -Shape $item -Doc $target -Lay $layerId}
  }
  $pts=@($new.SelectNodes('./Points/Point'))
  if ($pts.Count -lt 3) { throw 'Fewer than three vertices' }
  foreach ($pt in $pts) {
    if ($factor -ne 1 -or $dx -ne 0 -or $dy -ne 0) {
      foreach ($axis in @('X','Y')) {
        $v=[double]::Parse($pt.GetAttribute($axis),$culture)
        $axisTranslation=if ($axis -eq 'X') {$dx} else {$dy}
        $transformed=if ($script:compiledGeometry) {[PourGeometryV2]::TransformCoordinate($v,$factor,$axisTranslation)} else {Convert-CoordinateValue -Value $v -Scale $factor -Translation $axisTranslation}
        $pt.SetAttribute($axis,(Num $transformed))
      }
    }
  }
  Assert-PourPolygon $new
  $new.SetAttribute('Id',[string]($nextId+$pending.Count))
  $signature=Get-PolygonSignature $new
  $converted++
  if ($VerbosePreference -eq 'Continue') { Report "Item $processed prepared: $($pts.Count) vertices" }
  if ($DuplicateMode -eq 'Skip' -and ($existing.Contains($signature) -or $windowSignatures.Contains($signature))) { $skipped++;Report "Item $processed skipped: duplicate outline";continue }
  if ($SourceMode -eq 'Shapes' -or $layerId -eq $targetLayers.Top) {
  foreach ($pair in @{Clearance=$Clearance;LineWidth=$LineWidth;LineSpacing=$LineSpacing;SpokeWidth=$SpokeWidth;SMD_SpokeWidth=$SpokeWidth}.GetEnumerator()) {
    $new.SetAttribute($pair.Key,(Num $pair.Value))
  }
  $new.SetAttribute('UseNetClearance','N')
  }
  $sourceNetId=$item.GetAttribute('NetId')
  $context=$null; $job=$null
  if ($importWindow -gt 1 -and $script:layerEvidence.ContainsKey($layerId) -and -not ($SourceMode -eq 'Pours' -and $verifiedSourceNets.ContainsKey($sourceNetId))) {
    $context=New-PourEvidenceContext $new
    $job=New-PourNumericJob $context
  }
  $pending.Add([pscustomobject]@{Node=$new;Layer=$layerId;Signature=$signature;SourceNet=$sourceNetId;Item=$processed;Context=$context;Job=$job;Numeric=$null})
  [void]$windowSignatures.Add($signature)
  } catch { $invalid++;Report "WARNING item ${processed}: $($_.Exception.Message)" }
  }
  $scheduled=@($pending | Where-Object {$null -ne $_.Job})
  if ($scheduled.Count -gt 0) {
    $jobs=[PourGeometryV2+PourEvidenceJob[]]@($scheduled | ForEach-Object {$_.Job})
    $netTimer=[Diagnostics.Stopwatch]::StartNew()
    $results=[PourGeometryV2]::EvaluatePours($jobs,$importWorkers)
    $netMilliseconds+=$netTimer.Elapsed.TotalMilliseconds
    for ($k=0;$k -lt $scheduled.Count;$k++) {$scheduled[$k].Numeric=$results[$k]}
  }
  foreach ($entry in $pending) {
  $new=$entry.Node; $layerId=$entry.Layer; $signature=$entry.Signature; $sourceNetId=$entry.SourceNet
  $sourceItem=$entry.Item
  try {
  $new.SetAttribute('Id',[string]$nextId)
  if ($SourceMode -eq 'Pours' -and $verifiedSourceNets.ContainsKey($sourceNetId)) {
    $verified=$verifiedSourceNets[$sourceNetId]
    $new.SetAttribute('NetId',$verified.Id)
    $assigned++
    Report "Pour $nextId assigned $($verified.Name) (NetId=$($verified.Id)) from verified source net membership on layer $layerId"
  } elseif ($AutoAssignNet -and $script:layerEvidence.ContainsKey($layerId)) {
    $netTimer=[Diagnostics.Stopwatch]::StartNew()
    $choice=Get-PourNetDecision $new $padWeights -Context $entry.Context -Numeric $entry.Numeric
    $netMilliseconds+=$netTimer.Elapsed.TotalMilliseconds
    $new.SetAttribute('NetId',$choice.Id)
    if ($choice.Id -eq '-1') { $unassigned++;Report "WARNING pour $nextId remains unassigned; pad evidence: $($choice.Details)" }
    else {$assigned++;Report "Pour $nextId assigned $($choice.Name) NetId=$($choice.Id); pad evidence: $($choice.Details)"}
    $review=($choice.Id -eq '-1' -or $choice.Competing)
    if ($review) {
      $reviewCount++
      $reviewSeverity=if ($choice.Id -eq '-1') {'HIGH'} else {'REVIEW'}
      $reviewList.Add("Pour $nextId [$reviewSeverity] $($choice.Name); $($choice.Location) $targetUnit; $($choice.Details)")
      Add-PourReviewRow -Rows $reviewRows -Choice $choice -PourId $nextId -Item $sourceItem -Units $targetUnit
      Report "WARNING DRC REVIEW [$reviewSeverity] pour ${nextId}: verify intended net, pad connections, clearance to other nets and repour before DRC."
    }
    if ($review -or $VerbosePreference -eq 'Continue') {
      Report "INSPECTION pour $nextId; source item $sourceItem; layer $layerId ($($targetLayers.ById[$layerId].Name)); units=$targetUnit; $($choice.Location)"
      Report "  Decision: $($choice.Name) (NetId=$($choice.Id)); $($choice.Reason)"
      foreach ($line in $choice.PadDetails) {Report "  Enclosed pad centers: $line"}
      if ($choice.PadDetails.Count -eq 0) {Report '  No eligible pad centers found; inspect nearby pads and rails manually.'}
      foreach ($line in $choice.RouteDetails) {Report "  Route evidence: $line"}
      Report '  Scope: pad centers and route centerlines; strip area is approximate and excludes edge-only overlap, end caps and union correction.'
    }
  }
  # Only newly imported pours with an assigned net are marked poured.
  $pourState=if ($new.GetAttribute('NetId') -ne '-1' -and $new.GetAttribute('NetId') -ne '') {'Y'} else {'N'}
  $new.SetAttribute('Poured',$pourState)
  $new.SetAttribute('RegionsDone',$pourState)
  if ($pourState -eq 'Y') {$pouredCount++} else {$unpouredCount++}
  [void]$existing.Add($signature)
  [void]$targetPours.AppendChild($new)
  if ($SequentialPriority) {
    $priorityCandidates.Add((New-PourPriorityCandidate $new $nextId))
  }
  $nextId++;
  $added++
  } catch { $invalid++;Report "WARNING item ${sourceItem}: $($_.Exception.Message)" }
  }
}
if ($processed -ne $items.Count) {throw "Internal import error: processed $processed of $($items.Count) source items."}
Report ('PERF conversion ms={0:F1}; net detection ms={1:F1}' -f $phase.Elapsed.TotalMilliseconds,$netMilliseconds)
$rp=$script:routeProfile
$tickMs=1000.0/[Diagnostics.Stopwatch]::Frequency
Report ('Route evaluation profile: pours={0}; candidates={1}; contained={2}; indexMs={3:F1}; clippingAndAggregationMs={4:F1}; connectivityMs={5:F1}' -f $rp.Pours,$rp.Candidates,$rp.Contained,($rp.IndexTicks*$tickMs),($rp.MetricTicks*$tickMs),($rp.ConnectivityTicks*$tickMs))
$phase.Restart()
if ($SequentialPriority) {
  Set-SequentialPourPriority -priorityCandidates $priorityCandidates -PriorityStart $PriorityStart -PriorityIncrement $PriorityIncrement -PriorityArrangementPath $PriorityArrangementPath `
    -PriorityDirection $PriorityDirection -CircularCenter $CircularCenter -StartAngle $StartAngle -PriorityAngleConvention $PriorityAngleConvention `
    -RadialRotation $RadialRotation -RadialBands $RadialBands -RadialRingTolerance $RadialRingTolerance -PriorityCenterX $PriorityCenterX -PriorityCenterY $PriorityCenterY -RadialSpacing $RadialSpacing -AngularStep $AngularStep -PrioritySweep $PrioritySweep -ReferenceRadius $ReferenceRadius -ReferenceRadiusTolerance $ReferenceRadiusTolerance -origin $to -sourceOrigin $so `
    -outline $outlinePoints -bx $obx -by $oby -CoordinateAlignment $CoordinateAlignment `
    -existingPriorities $existingPriorities -culture $culture
}
Report ('PERF priority ms={0:F1}' -f $phase.Elapsed.TotalMilliseconds)
$phase.Restart()
Report "SUMMARY detected=$($items.Count); prepared=$converted; shapesConverted=$(if ($SourceMode -eq 'Shapes') {$converted} else {0}); duplicates=$skipped; invalid=$invalid; plannedMerge=$added; existing=$initialCount; plannedTotal=$nextId"
Report "Net assignment: assigned=$assigned; unresolved=$unassigned; enabled=$AutoAssignNet"
Report "Pour state: plannedPoured=$pouredCount; plannedUnpoured=$unpouredCount; existingPreserved=$initialCount"
Report "DRC REVIEW SUMMARY: $reviewCount pours require targeted inspection"
foreach ($entry in $reviewList) {Report "  $entry"}
if ($WriteReviewCsv) {Write-PourReviewCsv $outputFull $reviewRows}
Report ('PERF summary ms={0:F1}; reporting cumulative ms={1:F1}' -f $phase.Elapsed.TotalMilliseconds,$reportMilliseconds)
$phase.Restart()
if ($AnalyzeOnly) {
  if ($PriorityPreviewPath) {
    if ($invalid -gt 0) {throw "Cannot preview: $invalid invalid source items."}
    Write-PriorityPreview -Board $target -Candidates @($priorityCandidates.ToArray()) -Path $PriorityPreviewPath -PadEvidence $evidence
  }
  Write-ReportingProfile
  Report "ANALYSIS COMPLETE: no PCB exported; elapsed=$($timer.Elapsed.TotalSeconds) seconds"; return
}
if ($invalid -gt 0) { throw "Merge aborted: $invalid source items failed. No output created; review log." }
if ($added -eq 0) { throw "Nothing to merge (duplicates=$skipped; unsupported=$invalid). No output created." }
# Source geometry is no longer needed after conversion and priority reporting.
# Drop references before export/reparse so the GC can reclaim the source DOM.
$source=$null; $sourcePours=$null; $sourceShapes=$null; $items=$null
$item=$null; $so=$null; $sourceOrigin=$null; $candidate=$null; $group=$null
$preparedShapes.Clear()
$preparedVertices.Clear()
$script:lastVertices=$null
$script:lastXY=$null
# Verify before publishing the staged export.
Export-VerifiedBoard -Document $target -OutputPath $outputFull -Verify {
  param($check)
  $newPours=$check.SelectNodes('/Source/Board/CopperPours/CopperPour')
  $finalCount=$newPours.Count
  if ($finalCount -ne $nextId) {throw "Verification failed: expected $nextId pours, found $finalCount."}
  for($i=0;$i -lt $oldPours.Count;$i++) {
    if ($oldPours[$i] -cne (Canonical $newPours[$i])) { throw "Existing pour $i changed" }
  }
  for($i=$oldPours.Count;$i -lt $newPours.Count;$i++) {
    $node=$newPours[$i]
    $expected=if ($node.GetAttribute('NetId') -ne '-1' -and $node.GetAttribute('NetId') -ne '') {'Y'} else {'N'}
    if ($node.GetAttribute('Poured') -cne $expected -or $node.GetAttribute('RegionsDone') -cne $expected) {throw "New pour $i has incorrect pour state"}
  }
  if ($SequentialPriority) {
    $verifiedPriorities=New-Object 'System.Collections.Generic.HashSet[int]'
    for ($i=$oldPours.Count;$i -lt $newPours.Count;$i++) {
      $priorityValue=[int]::Parse($newPours[$i].GetAttribute('Priority'),$culture)
      if ($priorityValue -lt $PriorityStart -or [long]$priorityValue -gt ([long]$PriorityStart+[long]($added-1)*$PriorityIncrement) -or (([long]$priorityValue-$PriorityStart)%$PriorityIncrement) -ne 0 -or !$verifiedPriorities.Add($priorityValue)) {
        throw "New pour $i has invalid or duplicate sequential priority: $priorityValue"
      }
    }
    Report "Sequential priority verification passed: $($verifiedPriorities.Count) unique new priorities"
  }
  if ($baselineFingerprint -cne (Get-NonPourFingerprint $check)) { throw 'Non-pour XML changed' }
}
$finalCount=$nextId
Report ('PERF export and verification ms={0:F1}; reporting cumulative ms={1:F1}' -f $phase.Elapsed.TotalMilliseconds,$reportMilliseconds)
$proc=[Diagnostics.Process]::GetCurrentProcess()
try {
  Report ("PERF resources: peakWorkingMB={0:F2}; privateMB={1:F2}; handles={2}; GC0={3}; GC1={4}; GC2={5}; compiledGeometry={6}" -f ($proc.PeakWorkingSet64/1MB),($proc.PrivateMemorySize64/1MB),$proc.HandleCount,[GC]::CollectionCount(0),[GC]::CollectionCount(1),[GC]::CollectionCount(2),$script:compiledGeometry)
} finally {$proc.Dispose()}
Report "Verification passed: XML readable, existing pours and non-pour XML retained; new pour states verified"
Report "Exported pour state: poured=$pouredCount; unpoured=$unpouredCount; existingPreserved=$initialCount"
$status=if ($invalid -gt 0 -or $skipped -gt 0 -or $unassigned -gt 0 -or $reviewCount -gt 0) {'SUCCESS WITH WARNINGS'} else {'SUCCESS'}
Write-ReportingProfile
Report "$status : Merged=$added; ExportedTotal=$finalCount; Elapsed=$($timer.Elapsed.TotalSeconds) seconds; Output=$outputFull"
} catch {
  Report "FAILED: $($_.Exception.Message); elapsed=$($timer.Elapsed.TotalSeconds) seconds"
  Report "Failure location: script line $($_.InvocationInfo.ScriptLineNumber); error ID=$($_.FullyQualifiedErrorId)"
  throw
} finally {
  if ($logWriter) {$logWriter.Dispose()}
}

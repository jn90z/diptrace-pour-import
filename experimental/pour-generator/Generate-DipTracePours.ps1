#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$TargetPath,
    [Parameter(Mandatory)][string]$OutputPath,
    [Parameter(Mandatory)][double]$GridPitch,
    [Parameter(Mandatory)][double]$Clearance,
    [Parameter(Mandatory)][double]$BoardClearance,
    [Parameter(Mandatory)][double]$ArcTolerance,
    [double]$MinimumCopperWidth=0,
    [double]$PreferredBoundaryStep=0,
    [switch]$VectorPreview,
    [switch]$PathFirstRadial,
    [switch]$PathFirstConvex,
    [switch]$PathFirstLocal,
    [switch]$PathFirstAuto,
    [switch]$RouteKeepoutsAsStrokes,
    [ValidateSet('Top','Bottom')][string]$Side='Top',
    [Parameter(Mandatory)][switch]$ConfirmNoUnmodeledCopperOrExclusions
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
if(-not $ConfirmNoUnmodeledCopperOrExclusions){throw 'Preview requires explicit verification of unsupported copper and exclusions'}
. (Join-Path $PSScriptRoot 'Invoke-NativePourPreview.ps1')
. (Join-Path $PSScriptRoot 'Invoke-PathFirstRadial.ps1')
. (Join-Path $PSScriptRoot 'Invoke-PathFirstConvex.ps1')
. (Join-Path $PSScriptRoot 'Invoke-PathFirstLocal.ps1')
. (Join-Path $PSScriptRoot 'Invoke-PathFirstStepped.ps1')
. (Join-Path $PSScriptRoot 'Invoke-PathFirstAuto.ps1')
if(([int][bool]$PathFirstRadial+[int][bool]$PathFirstConvex+[int][bool]$PathFirstLocal+[int][bool]$PathFirstAuto+[int][bool]$VectorPreview) -gt 1){throw 'Choose one preview strategy'}
. (Join-Path $PSScriptRoot 'Convert-BoardOutline.ps1')
. (Join-Path $PSScriptRoot 'Convert-PadEvidence.ps1')
. (Join-Path $PSScriptRoot 'Convert-MountingHoles.ps1')
. (Join-Path $PSScriptRoot 'Convert-RouteKeepouts.ps1')
Initialize-NativePourEngine
# Extract only named geometry functions from the trusted, bundled importer.
# Never dot-source the importer entry point (it writes PCB XML).
$importer=Join-Path (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent) 'Merge-DipTracePours.ps1'
$tokens=$null;$errors=$null
$ast=[System.Management.Automation.Language.Parser]::ParseFile($importer,[ref]$tokens,[ref]$errors)
if($errors.Count){throw 'Bundled importer parse failure'}
foreach($name in @('Get-DocumentUnit','Get-CopperLayerTable','Get-PadEvidence')){
    $defs=@($ast.FindAll({param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $name},$false))
    if($defs.Count -ne 1){throw "Missing or ambiguous geometry function: $name"}
    . ([scriptblock]::Create($defs[0].Extent.Text))
}
$culture=[Globalization.CultureInfo]::InvariantCulture
# Pad evidence samples are not required: the native adapter reads actual surfaces.
$script:compiledGeometry=$false
function Report([string]$Message){Write-Verbose $Message}
$source=[IO.Path]::GetFullPath($TargetPath)
$settings=New-Object System.Xml.XmlReaderSettings
$settings.DtdProcessing=[System.Xml.DtdProcessing]::Prohibit
$settings.XmlResolver=$null
$doc=New-Object System.Xml.XmlDocument
$doc.XmlResolver=$null
$reader=[Xml.XmlReader]::Create($source,$settings)
try{$doc.Load($reader)}finally{$reader.Dispose()}
if($doc.DocumentElement.GetAttribute('Type') -ne 'DipTrace-PCB'){throw 'Expected DipTrace PCB XML'}
$units=Get-DocumentUnit $doc
if($units -eq 'mil'){throw 'Mil coordinates not yet supported by preview exporter'}
$layerTable=Get-CopperLayerTable $doc
$layer=if($Side -eq 'Top'){$layerTable.Top}else{$layerTable.Bottom}
if($null -eq $layer){throw 'Requested copper layer missing'}
if($doc.SelectSingleNode('/Source/Board/CopperPours/CopperPour | /Source/Board/Vias/*')) {
    throw 'Existing pours or vias require exclusion extraction; not supported by this first preview entry point'
}
# Fail closed for all component pads that are not represented by GENA.
$evidence=Get-PadEvidence $doc $layerTable
foreach($component in $doc.SelectNodes('/Source/Board/Components/Component')){
    foreach($pad in $component.SelectNodes('./Pads/Pad')){
        $key=$component.GetAttribute('Id')+':'+$pad.GetAttribute('Id')
        if(-not $evidence.ContainsKey($key)){throw "Unmodeled component pad: $key"}
    }
}
$keys=@($evidence.Keys | Where-Object {$layer -in $evidence[$_].Layers} | Sort-Object)
$pads=if($keys.Count){Convert-PadEvidenceToSeed -Evidence $evidence -Layer $layer -ExpectedPadKeys $keys}else{ @() }
$arc={param($ax,$ay,$mx,$my,$bx,$by,$tol) [CopperPourGeneration.ArcGeometry]::SubdivideArc($ax,$ay,$mx,$my,$bx,$by,$tol)}
$callback=[Func[double,double,double,double,double,double,double,double[]]]$arc
$outline=Convert-BoardOutlineToRing -Document $doc -ArcTolerance $ArcTolerance -SubdivideArc $arc
$traces=[CopperPourGeneration.TraceInventory]::Read($source,$layer,$ArcTolerance,$callback)
$holes=Convert-MountingHolesToSeed -Document $doc
$keepouts=@()
if($doc.SelectSingleNode('/Source/Board/Shapes/Shape[contains(@Layer,"Keepout")]')){
    if(-not $RouteKeepoutsAsStrokes){throw 'Route keepout interpretation requires explicit -RouteKeepoutsAsStrokes for experimental preview'}
    $keepouts=Convert-RouteKeepoutsToSeed -Document $doc -Layer $layer -ArcTolerance $ArcTolerance
}
$exclusions=@($holes)+@($keepouts)
$unitName=if($units -eq 'mm'){'Millimeter'}else{'Inch'}
if($PathFirstAuto){
    Invoke-PathFirstAuto -Outline $outline -TraceSeeds @($traces) -PadSeeds @($pads) -Exclusions $exclusions -OutputPath $OutputPath -Side $Side.ToUpperInvariant() -Units $unitName -GridPitch $GridPitch -Clearance $Clearance -BoardClearance $BoardClearance -ArcTolerance $ArcTolerance -MinimumCopperWidth $MinimumCopperWidth -PreferredBoundaryStep $PreferredBoundaryStep
    return
}
if($PathFirstLocal){
    Invoke-PathFirstLocal -Outline $outline -TraceSeeds @($traces) -PadSeeds @($pads) -Exclusions $exclusions -OutputPath $OutputPath -Side $Side.ToUpperInvariant() -Units $unitName -GridPitch $GridPitch -Clearance $Clearance -BoardClearance $BoardClearance -ArcTolerance $ArcTolerance
    return
}
if($PathFirstConvex){
    Invoke-PathFirstConvex -Outline $outline -TraceSeeds @($traces) -PadSeeds @($pads) -Exclusions $exclusions -OutputPath $OutputPath -Side $Side.ToUpperInvariant() -Units $unitName -GridPitch $GridPitch -Clearance $Clearance -BoardClearance $BoardClearance -ArcTolerance $ArcTolerance
    return
}
if($PathFirstRadial){
    Invoke-PathFirstRadial -Outline $outline -TraceSeeds @($traces) -PadSeeds @($pads) -Exclusions $exclusions -OutputPath $OutputPath -Side $Side.ToUpperInvariant() -Units $unitName -GridPitch $GridPitch -Clearance $Clearance -BoardClearance $BoardClearance -ArcTolerance $ArcTolerance
    return
}
Invoke-NativePourPreview -Outline $outline -TraceSeeds @($traces) -PadSeeds @($pads) -Exclusions $exclusions -OutputPath $OutputPath -Side $Side.ToUpperInvariant() -Units $unitName -GridPitch $GridPitch -Clearance $Clearance -BoardClearance $BoardClearance -ExclusionClearance $Clearance -OutlineApproximationError $ArcTolerance -MinimumCopperWidth $MinimumCopperWidth -PreferredBoundaryStep $PreferredBoundaryStep -VectorPreview:$VectorPreview

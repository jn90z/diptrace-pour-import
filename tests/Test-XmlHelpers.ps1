# Synthetic XML helper regression tests; no production board data.
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$culture=[System.Globalization.CultureInfo]::InvariantCulture
$path=Join-Path (Split-Path $PSScriptRoot -Parent) 'Merge-DipTracePours.ps1'
$tokens=$null; $errors=$null
$ast=[System.Management.Automation.Language.Parser]::ParseFile($path,[ref]$tokens,[ref]$errors)
if ($errors.Count) {throw ($errors | Out-String)}
foreach ($name in @('Num','Get-CoordinateTransform','Convert-CoordinateValue','Get-PadPreferenceBonusMap','Invoke-WeightedNetAssignment','Get-DocumentUnit','Get-Factor','Get-RatlineEndpoint','Get-CopperLayerTable','Get-CopperLayerMap','Canonical','Get-PriorityGeometryFingerprint','Get-NonPourFingerprint','Initialize-XmlFingerprintEngine')) {
  $nodes=@($ast.FindAll({param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $name},$true))
  if ($nodes.Count -ne 1) {throw "Expected exactly one function: $name"}
  . ([scriptblock]::Create($nodes[0].Extent.Text))
}
function Assert-True($condition,[string]$name) {
  if (-not $condition) {throw "FAIL: $name"}
  Write-Host "PASS: $name"
}
function Assert-Throws([scriptblock]$action,[string]$name) {
  $threw=$false
  try {& $action | Out-Null} catch {$threw=$true}
  Assert-True $threw $name
}
foreach ($unit in @('mm','inch','mil','in','MM')) {
  $doc=[xml]("<Source Units='"+$unit+"'/>")
  $expected=if ($unit -eq 'in') {'inch'} else {$unit.ToLowerInvariant()}
  Assert-True ((Get-DocumentUnit $doc) -eq $expected) "Units: $unit"
}
Assert-Throws {Get-DocumentUnit ([xml]'<Source/>')} 'Missing units rejected'
Assert-Throws {Get-DocumentUnit ([xml]'<Source Units="cm"/>')} 'Unsupported units rejected'
Assert-True ([Math]::Abs((Get-Factor 'inch' 'mm')-25.4) -lt 1e-12) 'Inches to mm'
Assert-True ([Math]::Abs((Get-Factor 'mil' 'inch')-0.001) -lt 1e-12) 'Mils to inches'
Assert-True ([Math]::Abs((Get-Factor 'mm' 'inch')*(Get-Factor 'inch' 'mm')-1) -lt 1e-12) 'Round trip'
$pad=[pscustomobject]@{X=3.0;Y=4.0}
$rl=([xml]'<Ratline X1="1.25" Y1="-2.5" X2="6" Y2="7"/>').DocumentElement
$a=Get-RatlineEndpoint $rl 1 $pad
$b=Get-RatlineEndpoint $rl 2 $pad
Assert-True ($a.X -eq 1.25 -and $a.Y -eq -2.5 -and $b.X -eq 6 -and $b.Y -eq 7) 'Stored endpoint coordinates'
$a=Get-RatlineEndpoint (([xml]'<Ratline/>').DocumentElement) 1 $pad
Assert-True ([object]::ReferenceEquals($a,$pad)) 'Missing coordinates reuse pad reference'
Assert-Throws {Get-RatlineEndpoint (([xml]'<Ratline X1="1"/>').DocumentElement) 1 $pad} 'Incomplete endpoint rejected'
Assert-Throws {Get-RatlineEndpoint (([xml]'<Ratline X1="NaN" Y1="1"/>').DocumentElement) 1 $pad} 'Nonfinite endpoint rejected'
$bottomZero=[xml]'<Source><Board><CopperLayers><Lay Id="0"><Name>Bottom</Name></Lay><Lay Id="5"/></CopperLayers></Board></Source>'
$stack=Get-CopperLayerTable $bottomZero
Assert-True ($stack.Top -eq '5' -and $stack.Bottom -eq '0' -and $stack.Outer.Count -eq 2) 'A named Bottom on ID 0 cannot also become Top'
$legacy=[xml]'<Source><Board><CopperLayers><Lay Id="0"/><Lay Id="3"/></CopperLayers></Board></Source>'
$topOnly=[xml]'<Source><Board><CopperLayers><Lay Id="3"><Name>Top</Name></Lay></CopperLayers></Board></Source>'
$map=Get-CopperLayerMap (Get-CopperLayerTable $legacy) (Get-CopperLayerTable $topOnly)
Assert-True ($map['0'] -eq '3' -and -not $map.ContainsKey('3')) 'An inferred Bottom cannot map to a destination Top with the same ID'
$preferredPad=[pscustomobject]@{Key='1:3';Net='55'}
$secondPad=[pscustomobject]@{Key='2:3';Net='55'}
$preferenceEvidence=[pscustomobject]@{hits=@($secondPad);coverage=@([pscustomobject]@{Pad=$preferredPad;Net='55';Fraction=0.60});containedRoutes=@()}
$weights=@{'1:3'=20;'2:3'=10;'3:3'=20}
$bonuses=Get-PadPreferenceBonusMap $preferenceEvidence $weights
Assert-True ($bonuses.ByNet.Count -eq 1 -and $bonuses.ByNet['55'] -eq 12 -and $bonuses.RoutedByNet.Count -eq 0) 'Partial pad coverage scales the bonus and overlapping preferences do not stack'
$doc=[xml]'<Source><Board><Components><Component Id="1" X="2"/></Components><CopperPours><CopperPour Id="0"/></CopperPours><Nets><Net Id="1"/></Nets></Board></Source>'
$original=$doc.OuterXml
$hash=Get-NonPourFingerprint $doc
Assert-True ($doc.OuterXml -ceq $original) 'Fingerprint restores original XML and sibling order'
$pour=$doc.CreateElement('CopperPour')
$pour.SetAttribute('Id','1')
[void]$doc.SelectSingleNode('/Source/Board/CopperPours').AppendChild($pour)
Assert-True ((Get-NonPourFingerprint $doc) -ceq $hash) 'New pour does not change non-pour fingerprint'
$doc.SelectSingleNode('/Source/Board/Components/Component').SetAttribute('X','3')
Assert-True ((Get-NonPourFingerprint $doc) -cne $hash) 'Component change detected'
$doc.SelectSingleNode('/Source/Board/Components/Component').SetAttribute('X','2')
$doc.SelectSingleNode('/Source/Board/Nets/Net').SetAttribute('Id','2')
Assert-True ((Get-NonPourFingerprint $doc) -cne $hash) 'Net change detected'
$plain=[xml]'<Source><Board><Nets/></Board></Source>'
$withPour=[xml]'<Source><Board><Nets/><CopperPours/></Board></Source>'
Assert-True ((Get-NonPourFingerprint $plain) -ceq (Get-NonPourFingerprint $withPour)) 'Missing and empty pour containers equivalent'
$formatted=New-Object System.Xml.XmlDocument
$formatted.PreserveWhitespace=$true
$formatted.LoadXml("<Source>  <Board>  <Nets/>  </Board>  </Source>")
Assert-True ((Get-NonPourFingerprint $plain) -ceq (Get-NonPourFingerprint $formatted)) 'Insignificant formatting ignored'
# Compute fallback fingerprints before loading the compiled type.
$fixtures=@(
  '<Source><Board><Nets/></Board></Source>',
  '<Source><Board><Nets></Nets></Board></Source>',
  '<Source xmlns:p="urn:test"><Board><p:Item p:Id="1"/></Board></Source>',
  '<Source><Board><Name>&#x03A9; &#x4E2D;</Name></Board></Source>',
  '<Source><Board><Name xml:space="preserve">  </Name></Board></Source>',
  '<Source><Board><!--comment--><Name><![CDATA[a<b]]></Name></Board></Source>',
  '<Source><Board><CopperPours><CopperPour Id="0"/></CopperPours><Nets/></Board></Source>'
)
$cases=@(foreach ($fixture in $fixtures) {
  $d=New-Object System.Xml.XmlDocument
  $d.PreserveWhitespace=$true
  $d.LoadXml($fixture)
  [pscustomobject]@{Document=$d;Original=$d.OuterXml;Fallback=(Get-NonPourFingerprint $d)}
})
Initialize-XmlFingerprintEngine
Assert-True ($null -ne ('PourXmlFingerprint' -as [type])) 'Compiled fingerprint type loaded'
for ($i=0;$i -lt $cases.Count;$i++) {
  $case=$cases[$i]
  Assert-True ((Get-NonPourFingerprint $case.Document) -ceq $case.Fallback) "Compiled and fallback parity: fixture $i"
  Assert-True ($case.Document.OuterXml -ceq $case.Original) "Document unchanged: fixture $i"
}
Assert-True ($cases[0].Fallback -ceq $cases[1].Fallback) 'Empty element syntax equivalent'
$changed=[xml]'<Source><Board><Name xml:space="preserve"> </Name></Board></Source>'
Assert-True ((Get-NonPourFingerprint $changed) -cne $cases[4].Fallback) 'Significant whitespace change detected'
Write-Host 'All XML helper regression checks passed.'

# Isolated weighted scoring fixtures (no production data).
function New-ScoringFixture {
  [pscustomobject]@{
    vertices=@(); xs=[pscustomobject]@{Minimum=0;Maximum=10}; ys=[pscustomobject]@{Minimum=0;Maximum=10}
    lay='0'; hits=@(); groups=@(); details=@(); location='synthetic'; padDetails=@()
    depths=@(); metrics=@{}; routeDetails=@(); coverage=@(); coverageGroups=@(); connected=@()
  }
}
function New-TestGroup([string]$id,[int]$count) {
  [pscustomobject]@{Name=$id;Count=$count;Group=@([pscustomobject]@{Name="TEST_$id"})}
}
$fixture=New-ScoringFixture
$result=Invoke-WeightedNetAssignment $fixture
Assert-True ($result.Id -eq '-1' -and $result.Competing) 'GENA: no evidence remains unassigned'
$fixture.groups=@((New-TestGroup '0' 2))
$fixture.coverage=@(
  [pscustomobject]@{Net='0';Fraction=1.0;Pad=[pscustomobject]@{Name='TEST_0'}}
  [pscustomobject]@{Net='0';Fraction=1.0;Pad=[pscustomobject]@{Name='TEST_0'}}
)
$fixture.connected=@([pscustomobject]@{Group=$fixture.groups[0];Rat=@(1);Trace=@()})
$result=Invoke-WeightedNetAssignment $fixture
Assert-True ($result.Id -eq '0' -and -not $result.Competing) 'GENA: clear ratline winner'
Assert-True (($result.PadDetails -join ' ') -match 'score=80;.*rat=35;.*coverage=25;.*centers=20;') 'GENA: exact 80-point ratline score'
$fixture.connected=@([pscustomobject]@{Group=$fixture.groups[0];Rat=@();Trace=@(1)})
$result=Invoke-WeightedNetAssignment $fixture
Assert-True ($result.Id -eq '0' -and -not $result.Competing) 'GENA: clear trace winner'
Assert-True (($result.PadDetails -join ' ') -match 'score=55;.*rat=0;.*directTrace=10;') 'GENA: exact 55-point trace score'
$fixture.connected=@()
$fixture.groups+= (New-TestGroup '1' 2)
$fixture.coverage+= @(
  [pscustomobject]@{Net='1';Fraction=1.0;Pad=[pscustomobject]@{Name='TEST_1'}}
  [pscustomobject]@{Net='1';Fraction=1.0;Pad=[pscustomobject]@{Name='TEST_1'}}
)
$result=Invoke-WeightedNetAssignment $fixture
Assert-True ($result.Id -eq '-1' -and $result.Competing) 'GENA: equal candidates rejected'
$fixture.connected=@([pscustomobject]@{Group=$fixture.groups[0];Rat=@(1);Trace=@()})
$result=Invoke-WeightedNetAssignment $fixture
Assert-True ($result.Id -eq '0' -and $result.Competing) 'GENA: winner with meaningful competitor requires review'

# Direct coordinate helper contracts, independent of export orchestration.
function Report([string]$Message) { Write-Verbose $Message }
$src=[xml]'<Source><Board><Settings><Origin><X>1</X><Y>2</Y></Origin></Settings></Board></Source>'
$dst=[xml]'<Source><Board><Settings><Origin><X>10</X><Y>20</Y></Origin></Settings></Board></Source>'
$srcBefore=$src.OuterXml; $dstBefore=$dst.OuterXml
$t=Get-CoordinateTransform $src $dst 1 2 0.5 -0.5 Origins mm $culture
Assert-True ($t.Factor -eq 2 -and $t.X -eq 8.5 -and $t.Y -eq 15.5) 'Coordinate transform composition'
Assert-True ((Convert-CoordinateValue 1 $t.Factor $t.X) -eq 10.5) 'Coordinate pivot maps to destination plus offset'
Assert-True ($src.OuterXml -ceq $srcBefore -and $dst.OuterXml -ceq $dstBefore) 'Coordinate helper leaves XML unchanged'
Assert-Throws {Get-CoordinateTransform $src $dst 1 1 0 0 Invalid mm $culture} 'Invalid alignment rejected'
Assert-Throws {Get-CoordinateTransform $src $dst 1 1 0 0 Preserve cm $culture} 'Invalid destination units rejected'
Assert-Throws {Get-CoordinateTransform $src $dst 1 0 0 0 Preserve mm $culture} 'Zero scale rejected'
Assert-Throws {Get-CoordinateTransform $src $dst 1 1 ([double]::NaN) 0 Preserve mm $culture} 'Nonfinite offset rejected'

# The streaming priority hash must remain byte-identical to the released schema-2 arrangement contract.
$priorityDoc=[xml]'<Board><CopperPour Id="2" Lay="1"><Points><Point X="1" Y="2"/><Point X="3" Y="4"/><Point X="5" Y="6"/></Points></CopperPour><CopperPour Id="1" Lay="0"><Points><Point X="0" Y="0"/><Point X="2" Y="0"/><Point X="0" Y="2"/></Points></CopperPour></Board>'
$candidates=@(foreach ($node in $priorityDoc.SelectNodes('/Board/CopperPour')) {[pscustomobject]@{PourId=[int]$node.GetAttribute('Id');Node=$node}})
$builder=New-Object Text.StringBuilder
foreach ($candidate in @($candidates | Sort-Object PourId)) {
  [void]$builder.AppendLine(([string]$candidate.PourId))
  [void]$builder.AppendLine($candidate.Node.GetAttribute('Lay'))
  [void]$builder.AppendLine((Canonical ($candidate.Node.SelectSingleNode('./Points'))))
}
$sha=[Security.Cryptography.SHA256]::Create()
try {
  $expected=([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($builder.ToString())))).Replace('-','').ToLowerInvariant()
  $empty=([BitConverter]::ToString($sha.ComputeHash([byte[]]@()))).Replace('-','').ToLowerInvariant()
} finally {$sha.Dispose()}
Assert-True ((Get-PriorityGeometryFingerprint -Candidates $candidates) -ceq $expected) 'Streaming priority hash matches legacy bytes'
Assert-True ((Get-PriorityGeometryFingerprint -Candidates @()) -ceq $empty) 'Empty candidate fingerprint matches SHA256 of empty input'
$candidates[0].Node.SetAttribute('Priority','123')
Assert-True ((Get-PriorityGeometryFingerprint -Candidates $candidates) -ceq $expected) 'Priority-only change does not change geometry hash'
$candidates[0].Node.SelectSingleNode('./Points/Point').SetAttribute('X','99')
Assert-True ((Get-PriorityGeometryFingerprint -Candidates $candidates) -cne $expected) 'Geometry change invalidates approved arrangement'

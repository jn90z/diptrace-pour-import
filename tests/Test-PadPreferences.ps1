#requires -Version 5.1
# Synthetic PCB fixtures for pad discovery and preference-aware import.
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$engine=Join-Path (Split-Path $PSScriptRoot -Parent) 'Merge-DipTracePours.ps1'
$engineHost=if ($PSVersionTable.PSEdition -eq 'Desktop') {'powershell.exe'} else {(Get-Process -Id $PID).Path}
$directory=Join-Path ([IO.Path]::GetTempPath()) ('pad-preferences-'+[guid]::NewGuid().ToString('N'))
[void](New-Item -ItemType Directory -Path $directory)

try {
  $target=Join-Path $directory 'board.dipxml'
  $source=Join-Path $directory 'source.dipxml'
  [IO.File]::WriteAllText($target,@'
<Source Type="DipTrace-PCB" Units="mm">
  <Library>
    <PadStyle Name="S" Type="Surface"><MainStack Shape="Rectangle" Width="0.1" Height="0.1"/></PadStyle>
    <Pattern PatternStyle="RGB"><Name>RGB 3030</Name><Pads><Pad Id="3" Side="Top" Style="S" X="0" Y="0"><Number>2</Number><Note>CATHODE_(RED)</Note></Pad></Pads></Pattern>
    <Pattern PatternStyle="Simple"><Name>LED 2835</Name><Pads><Pad Id="2" Side="Top" Style="S" X="0" Y="0"><Number>2</Number><Note>K</Note></Pad></Pads></Pattern>
    <Pattern PatternStyle="Unnamed"><Pads><Pad Id="8" Side="Top" Style="S" X="0" Y="0"/></Pads></Pattern>
  </Library>
  <Board>
    <CopperLayers><Lay Id="0" Type="Signal"><Name>Top</Name></Lay></CopperLayers>
    <Components>
      <Component Id="1" PatternStyle="RGB" Side="Top" X="1.2" Y="1.4"><RefDes>D57</RefDes><Name>RGB LED</Name><Value>Red Green Blue</Value><Pads><Pad Id="3" NetId="55"/></Pads></Component>
      <Component Id="2" PatternStyle="RGB" Side="Top" X="1.8" Y="1.4"><RefDes>D58</RefDes><Name>RGB LED</Name><Value>Red Green Blue</Value><Pads><Pad Id="3" NetId="55"/></Pads></Component>
      <Component Id="3" PatternStyle="Simple" Side="Top" X="1.2" Y="1.6"><RefDes>D1</RefDes><Name>LED</Name><Pads><Pad Id="2" NetId="52"/></Pads></Component>
      <Component Id="4" PatternStyle="Simple" Side="Top" X="1.8" Y="1.6"><RefDes>D2</RefDes><Name>LED</Name><Pads><Pad Id="2" NetId="52"/></Pads></Component>
      <Component Id="5" PatternStyle="RGB" Side="Top" X="3.5" Y="1.5"><RefDes>D59</RefDes><Name>RGB LED</Name><Value>Red Green Blue</Value><Pads><Pad Id="3" NetId="55"/></Pads></Component>
      <Component Id="6" PatternStyle="Unnamed" Side="Top" X="5" Y="1"><RefDes>J1</RefDes><Pads><Pad Id="8" NetId="52"/></Pads></Component>
      <Component Id="7" PatternStyle="RGB" Side="Top" X="6.025" Y="1.5"><RefDes>D60</RefDes><Name>RGB LED</Name><Value>Red Green Blue</Value><Pads><Pad Id="3" NetId="55"/></Pads></Component>
      <Component Id="8" PatternStyle="RGB" Side="Top" X="6.8" Y="1.5"><RefDes>D61</RefDes><Name>RGB LED</Name><Value>Red Green Blue</Value><Pads><Pad Id="3" NetId="55"/></Pads></Component>
      <Component Id="9" PatternStyle="RGB" Side="Top" X="9.025" Y="1.5"><RefDes>D62</RefDes><Name>RGB LED</Name><Value>Red Green Blue</Value><Pads><Pad Id="3" NetId="55"/></Pads></Component>
    </Components>
    <Nets>
      <Net Id="55"><Name>Net55</Name><Traces>
        <Trace Id="0" Connected1="Pad" Object1="7" SubObject1="3" Connected2="Pad" Object2="8" SubObject2="3"><Points><Point X="6.025" Y="1.5"/><Point X="6.8" Y="1.5" Lay="0" Width="0.04"/></Points></Trace>
        <Trace Id="1"><Points><Point X="9.1" Y="1.4"/><Point X="9.6" Y="1.4" Lay="0" Width="0.04"/></Points></Trace>
      </Traces></Net>
      <Net Id="52"><Name>Net52</Name></Net>
    </Nets>
  </Board>
</Source>
'@)
  [IO.File]::WriteAllText($source,@'
<Source Type="DipTrace-PCB" Units="mm"><Board><CopperPours>
  <CopperPour Id="0" Lay="0" NetId="-1"><Points><Point X="1" Y="1"/><Point X="2" Y="1"/><Point X="2" Y="2"/><Point X="1" Y="2"/></Points></CopperPour>
  <CopperPour Id="1" Lay="0" NetId="-1"><Points><Point X="3" Y="1"/><Point X="4" Y="1"/><Point X="4" Y="2"/><Point X="3" Y="2"/></Points></CopperPour>
  <CopperPour Id="2" Lay="0" NetId="-1"><Points><Point X="6.05" Y="1"/><Point X="6.7" Y="1"/><Point X="6.7" Y="2"/><Point X="6.05" Y="2"/></Points></CopperPour>
  <CopperPour Id="3" Lay="0" NetId="-1"><Points><Point X="9.05" Y="1"/><Point X="9.7" Y="1"/><Point X="9.7" Y="2"/><Point X="9.05" Y="2"/></Points></CopperPour>
</CopperPours></Board></Source>
'@)
  $hash=(Get-FileHash -LiteralPath $target).Hash
  $optionsPath=Join-Path $directory 'options.json'
  & $engineHost -NoProfile -ExecutionPolicy Bypass -File $engine -ListPadOptions -TargetPath $target -PadOptionsPath $optionsPath
  if ($LASTEXITCODE -ne 0) {throw 'Pad discovery failed.'}
  $options=Get-Content -LiteralPath $optionsPath -Raw | ConvertFrom-Json
  $rgb=@($options | Where-Object Label -eq 'CATHODE_(RED)')
  $simple=@($options | Where-Object Label -eq 'K')
  $unnamed=@($options | Where-Object Pad -eq 'ID 8')
  if ($rgb.Count -ne 1 -or $simple.Count -ne 1 -or $unnamed.Count -ne 1 -or
      $rgb[0].Pad -ne '2' -or $rgb[0].Example -ne 'D57' -or $rgb[0].Value -ne 'Red Green Blue' -or
      $simple[0].Pad -ne '2' -or $simple[0].Key -ceq $rgb[0].Key) {throw 'Pad labels, displayed numbers or per-part grouping were incorrect.'}

  if ($PSVersionTable.PSEdition -eq 'Desktop') {
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
    $guiPath=Join-Path (Split-Path $PSScriptRoot -Parent) 'Start-PourImporter.ps1'
    $tokens=$null; $errors=$null
    $ast=[System.Management.Automation.Language.Parser]::ParseFile($guiPath,[ref]$tokens,[ref]$errors)
    if ($errors.Count) {throw ($errors | Out-String)}
    foreach ($name in @('New-PadPreferenceDialog','Get-PadPreferenceSelection')) {
      $functionAst=$ast.Find({param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name},$true)
      . ([scriptblock]::Create($functionAst.Extent.Text))
    }
    $dialog=New-PadPreferenceDialog ([Drawing.SystemFonts]::DefaultFont) $options
    try {
      if (@(Get-PadPreferenceSelection $dialog).Count -ne 0) {throw 'The pad preference window should start with no selections.'}
      $row=@($dialog.Grid.Rows | Where-Object {$_.Tag.Key -ceq $rgb[0].Key})[0]
      if ($row.Cells[3].Value -ne '2' -or $row.Cells[4].Value -ne 'CATHODE_(RED)') {throw 'The window displayed the wrong RGB pad identity.'}
      $row.Cells[$dialog.PreferenceColumn.Index].Value='Favor (+10pts)'
      $favor=@(Get-PadPreferenceSelection $dialog)
      if ($favor.Count -ne 1 -or $favor[0].Weight -ne 10 -or $favor[0].Key -cne $rgb[0].Key) {throw 'Favor label must map to weight 10.'}
      $row.Cells[$dialog.PreferenceColumn.Index].Value='Strong (+20pts)'
      $dialog.Filter.Text='LED 2835'
      $visible=@($dialog.Grid.Rows | Where-Object Visible)
      $selected=@(Get-PadPreferenceSelection $dialog)
      if ($row.Visible -or $visible.Count -ne 1 -or $visible[0].Tag.Key -cne $simple[0].Key -or
          $selected.Count -ne 1 -or $selected[0].Key -cne $rgb[0].Key -or $selected[0].Weight -ne 20) {
        throw 'The filter or selected pad weight was incorrect.'
      }
    } finally {$dialog.Form.Dispose()}
    Write-Host 'PASS: the Windows preference window displays and filters pads while retaining selections'
  }

  foreach ($case in @(
    @{Name='default';Key=$null;Net='-1,-1,-1,-1'},
    @{Name='rgb';Key=$rgb[0].Key;Net='55,-1,55,-1'},
    @{Name='simple';Key=$simple[0].Key;Net='52,-1,-1,-1'}
  )) {
    $output=Join-Path $directory ($case.Name+'.dipxml')
    $arguments=@('-TargetPath',$target,'-SourcePath',$source,'-OutputPath',$output,'-WriteReviewCsv')
    if ($case.Key) {
      $preferencesPath=Join-Path $directory ($case.Name+'.json')
      $preferenceJson=ConvertTo-Json -InputObject @([pscustomobject]@{Key=$case.Key;Weight=20}) -Compress
      [IO.File]::WriteAllText($preferencesPath,$preferenceJson)
      $arguments+=@('-PadPreferencesPath',$preferencesPath)
    }
    & $engineHost -NoProfile -ExecutionPolicy Bypass -File $engine @arguments
    if ($LASTEXITCODE -ne 0) {throw "Import with $($case.Name) preference failed."}
    [xml]$result=Get-Content -LiteralPath $output -Raw
    $actual=($result.SelectNodes('/Source/Board/CopperPours/CopperPour') | ForEach-Object {$_.GetAttribute('NetId')}) -join ','
    if ($actual -ne $case.Net) {throw "Unexpected net assignments for $($case.Name): $actual"}
    if ($case.Key) {
      $review=@(Import-Csv -LiteralPath "$output.review.csv")
      if (@($review | Where-Object {$_.PourId -eq '0' -and $_.Reason -match 'pad preference \+20'}).Count -ne 1) {
        throw 'The weighted result must be available for review.'
      }
      if ($case.Name -eq 'rgb' -and @($review | Where-Object {$_.PourId -eq '2' -and $_.Reason -match 'connects to a trace inside the pour'}).Count -ne 1) {
        throw 'The routed overlap must be available for review.'
      }
    }
  }
  if ((Get-FileHash -LiteralPath $target).Hash -ne $hash) {throw 'Pad preferences changed the input PCB.'}
  Write-Host 'PASS: displayed pad labels, per-part preferences, qualified geometry and review'
} finally {
  Remove-Item -LiteralPath $directory -Recurse -Force
}

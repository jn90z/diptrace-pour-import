#requires -Version 5.1
<#
.SYNOPSIS
    Launch the Windows Forms copper pour importer.
.DESCRIPTION
    Collect import settings and stream diagnostics from a separate PowerShell
    engine process. The GUI does not perform PCB geometry calculations.
.PARAMETER PluginWorkspace
    Temporary workspace supplied by the DipTrace plugin launcher.
.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File .\Start-PourImporter.ps1
.NOTES
    Windows PowerShell 5.1 and Windows Forms are required.
#>

[CmdletBinding()]
param([string]$PluginWorkspace)

$pluginMode=-not [string]::IsNullOrEmpty($PluginWorkspace)
$script:pluginPrepared=$false
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()
$base = Split-Path -Parent $MyInvocation.MyCommand.Path
$merge = Join-Path $base 'Merge-DipTracePours.ps1'
$form=New-Object Windows.Forms.Form
$form.Text='DipTrace Copper Pour Importer'
$form.Size=New-Object Drawing.Size(790,970)
$form.StartPosition='CenterScreen'
$form.MinimumSize=New-Object Drawing.Size(790,870)
$formFont=New-Object Drawing.Font('Segoe UI',9)
$form.Font=$formFont
# --- Input controls ---
$fields=@{}
<#
.SYNOPSIS
    Create a labeled path field and browse button. Capture row-specific values in the click closure and dispose each dialog after use.
#>
function Add-FileRow([string]$caption,[int]$y,[string]$key,[string]$filter) {
 $label=New-Object Windows.Forms.Label;
 $label.Text=$caption;
 $label.Location=New-Object Drawing.Point(18,$y);
 $label.AutoSize=$true;
 $form.Controls.Add($label)
 $tb=New-Object Windows.Forms.TextBox;
 $tb.Location=New-Object Drawing.Point(18,($y+23));
 $tb.Size=New-Object Drawing.Size(625,25);
 $form.Controls.Add($tb)
 $btn=New-Object Windows.Forms.Button;
 $btn.Text='Browse...';
 $btn.Location=New-Object Drawing.Point(655,($y+20));
 $btn.Size=New-Object Drawing.Size(100,29);
 $form.Controls.Add($btn)
 $btn.Add_Click({
   if ($key -eq 'Output') { $dialog=New-Object Windows.Forms.SaveFileDialog;$dialog.Filter=$filter;$dialog.FileName='merged_pours.dipxml' }
   else {$dialog=New-Object Windows.Forms.OpenFileDialog;$dialog.Filter=$filter}
   try { if ($dialog.ShowDialog() -eq [Windows.Forms.DialogResult]::OK) { $tb.Text=$dialog.FileName } } finally { $dialog.Dispose() }
 }.GetNewClosure())
 $fields[$key]=$tb
}
if ($pluginMode) {
  $activeBoard=New-Object Windows.Forms.Label
  $activeBoard.Text='1. Destination is the active DipTrace PCB'
  $activeBoard.Location=New-Object Drawing.Point(18,16)
  $activeBoard.AutoSize=$true
  $form.Controls.Add($activeBoard)
} else {
  Add-FileRow '1. Existing PCB layout (.dipxml)' 16 'Target' 'DipTrace XML (*.dipxml)|*.dipxml|XML (*.xml)|*.xml|All files (*.*)|*.*'
}
if ($pluginMode) {$sourceRow=50} else {$sourceRow=94}
Add-FileRow '2. Source pours or DXF-converted shapes (.dipxml)' $sourceRow 'Source' 'DipTrace XML (*.dipxml)|*.dipxml|XML (*.xml)|*.xml|All files (*.*)|*.*'
if (-not $pluginMode) {
  Add-FileRow '3. New merged board output (.dipxml)' 172 'Output' 'DipTrace XML (*.dipxml)|*.dipxml|XML (*.xml)|*.xml'
}
$settingsLabel=New-Object Windows.Forms.Label;
$settingsLabel.Text='Import settings';
$headingFont=New-Object Drawing.Font('Segoe UI',10,[Drawing.FontStyle]::Bold);
$settingsLabel.Font=$headingFont;
$settingsLabel.Location=New-Object Drawing.Point(18,259);
$settingsLabel.AutoSize=$true;
$form.Controls.Add($settingsLabel)
$modeLabel=New-Object Windows.Forms.Label;
$modeLabel.Text='Source type';
$modeLabel.Location=New-Object Drawing.Point(18,292);
$modeLabel.AutoSize=$true;
$form.Controls.Add($modeLabel)
$mode=New-Object Windows.Forms.ComboBox;
$mode.DropDownStyle='DropDownList';
[void]$mode.Items.AddRange(@('Auto','Pours','Shapes'));
$mode.SelectedIndex=0;
$mode.Location=New-Object Drawing.Point(130,289);
$mode.Width=160;
$form.Controls.Add($mode)
$dup=New-Object Windows.Forms.CheckBox;
$dup.Text='Skip existing matching pour outlines';
$dup.Checked=$true;
$dup.Location=New-Object Drawing.Point(325,290);
$dup.AutoSize=$true;
$form.Controls.Add($dup)
$convert=New-Object Windows.Forms.CheckBox;
$convert.Text='Convert source units to target units when different';
$convert.Checked=$false;
$convert.Location=New-Object Drawing.Point(18,330);
$convert.AutoSize=$true;
$form.Controls.Add($convert)
$layerLabel=New-Object Windows.Forms.Label;
$layerLabel.Text='Layer ID for source shapes';
$layerLabel.Location=New-Object Drawing.Point(18,366);
$layerLabel.AutoSize=$true;
$form.Controls.Add($layerLabel)
$layer=New-Object Windows.Forms.NumericUpDown;
$layer.Location=New-Object Drawing.Point(190,363);
$layer.Maximum=100;
$layer.Width=75;
$form.Controls.Add($layer)
$auto=New-Object Windows.Forms.CheckBox;
$auto.Text='Auto Net Assignment';
$auto.Checked=$true;
$auto.Location=New-Object Drawing.Point(325,365);
$auto.AutoSize=$true;
$form.Controls.Add($auto)
$dimensions=@{}
$i=0
foreach ($entry in @(@('Clearance','0.020'),@('LineWidth','0.013'),@('LineSpacing','0.030'),@('SpokeWidth','0.013'))) {
  $x=18+185*$i
  $l=New-Object Windows.Forms.Label;
  $l.Text=$entry[0]+' (in)';
  $l.Location=New-Object Drawing.Point($x,394);
  $l.AutoSize=$true;
  $form.Controls.Add($l)
  $t=New-Object Windows.Forms.TextBox;
  $t.Text=$entry[1];
  $t.Location=New-Object Drawing.Point($x,411);
  $t.Width=100;
  $form.Controls.Add($t);
  $dimensions[$entry[0]]=$t
  $i++
}
$note=New-Object Windows.Forms.Label;
$note.Text='Auto Net Assignment uses pad centers, ratlines, traces and boundary depth. Review flagged pours and verify in DipTrace.';
$note.Location=New-Object Drawing.Point(18,435);
$note.Size=New-Object Drawing.Size(735,43);
$form.Controls.Add($note)
# --- Priority controls ---
$seq=New-Object Windows.Forms.CheckBox;
$seq.Text='Assign sequential pour priorities';
$seq.Checked=$true;
$seq.Location=New-Object Drawing.Point(18,480);
$seq.AutoSize=$true;
$form.Controls.Add($seq)
$startLabel=New-Object Windows.Forms.Label;
$startLabel.Text='Start';
$startLabel.Location=New-Object Drawing.Point(290,482);
$startLabel.AutoSize=$true;
$form.Controls.Add($startLabel)
$startPriority=New-Object Windows.Forms.NumericUpDown;
$startPriority.Location=New-Object Drawing.Point(335,478);
$startPriority.Width=90;
$startPriority.Maximum=2147483647;
$startPriority.Value=100;
$startPriority.Enabled=$false;
$form.Controls.Add($startPriority)
$direction=New-Object Windows.Forms.ComboBox;
$direction.DropDownStyle='DropDownList';
[void]$direction.Items.AddRange(@('Left to right','Right to left','Clockwise','Counterclockwise','Outside to center','Center to outside'));
$direction.SelectedIndex=0;
$direction.Location=New-Object Drawing.Point(455,478);
$direction.Width=180;
$direction.Enabled=$false;
$form.Controls.Add($direction)
$center=New-Object Windows.Forms.ComboBox;
$center.DropDownStyle='DropDownList';
[void]$center.Items.AddRange(@('Auto center from board outline','DipTrace origin is board center'));
$center.SelectedIndex=0;
$center.Location=New-Object Drawing.Point(18,515);
$center.Width=260;
$form.Controls.Add($center)
$rotation=New-Object Windows.Forms.ComboBox;
$rotation.DropDownStyle='DropDownList';
[void]$rotation.Items.AddRange(@('Clockwise','Counterclockwise'));
$rotation.SelectedIndex=0;
$rotation.Location=New-Object Drawing.Point(290,515);
$rotation.Width=145;
$form.Controls.Add($rotation)
$angle=New-Object Windows.Forms.ComboBox;
$angle.DropDownStyle='DropDownList';
[void]$angle.Items.AddRange(@("12 o'clock","3 o'clock","6 o'clock","9 o'clock"));
$angle.SelectedIndex=0;
$angle.Location=New-Object Drawing.Point(450,515);
$angle.Width=125;
$form.Controls.Add($angle)
$bandLabel=New-Object Windows.Forms.Label;
$bandLabel.Text='Radial bands';
$bandLabel.Location=New-Object Drawing.Point(18,553);
$bandLabel.AutoSize=$true;
$form.Controls.Add($bandLabel)
$bands=New-Object Windows.Forms.NumericUpDown;
$bands.Minimum=1;
$bands.Maximum=100;
$bands.Value=5;
$bands.Location=New-Object Drawing.Point(125,550);
$bands.Width=75;
$form.Controls.Add($bands)
<#
.SYNOPSIS
    Enable only controls relevant to the selected ordering mode; preserve the user's selections.
#>
# Priority controls are derived from the selected mode, not independent settings.
# Linear modes do not use a center or angle; only radial modes use bands/rotation.
function Update-PriorityControlState {
  $startPriority.Enabled=$seq.Checked;
  $direction.Enabled=$seq.Checked
  $circular=$seq.Checked -and $direction.SelectedIndex -ge 2
  $radial=$seq.Checked -and $direction.SelectedIndex -ge 4
  $center.Enabled=$circular;
  $angle.Enabled=$circular;
  $rotation.Enabled=$radial;
  $bands.Enabled=$radial
}
$seq.Add_CheckedChanged({Update-PriorityControlState})
$direction.Add_SelectedIndexChanged({Update-PriorityControlState})
Update-PriorityControlState
# --- Coordinate alignment ---
$alignLabel=New-Object Windows.Forms.Label
$alignLabel.Text='Coordinate alignment'
$alignLabel.Location=New-Object Drawing.Point(18,582)
$alignLabel.AutoSize=$true
$form.Controls.Add($alignLabel)
$alignment=New-Object Windows.Forms.ComboBox
$alignment.DropDownStyle='DropDownList'
[void]$alignment.Items.AddRange(@('Preserve coordinates','Align XML origins','Manual offset'))
$alignment.SelectedIndex=0
$alignment.Location=New-Object Drawing.Point(155,579)
$alignment.Size=New-Object Drawing.Size(190,25)
$form.Controls.Add($alignment)
$offsetFields=@{}
foreach ($axis in @('X','Y')) {
  $x=if ($axis -eq 'X') {355} else {495}
  $l=New-Object Windows.Forms.Label
  $l.Text=$axis
  $l.Location=New-Object Drawing.Point($x,582)
  $l.AutoSize=$true
  $form.Controls.Add($l)
  $tb=New-Object Windows.Forms.TextBox
  $tb.Text='0'
  $tb.Location=New-Object Drawing.Point(($x+20),579)
  $tb.Size=New-Object Drawing.Size(105,25)
  $tb.Enabled=$true
  $form.Controls.Add($tb)
  $offsetFields[$axis]=$tb
}

$offsetLabel=New-Object Windows.Forms.Label
$offsetLabel.Text='Additional offsets in destination XML units'
$offsetLabel.Location=New-Object Drawing.Point(355,603)
$offsetLabel.AutoSize=$true
$form.Controls.Add($offsetLabel)
$scaleLabel=New-Object Windows.Forms.Label
$scaleLabel.Text='Additional geometry scale'
$scaleLabel.Location=New-Object Drawing.Point(18,630)
$scaleLabel.AutoSize=$true
$form.Controls.Add($scaleLabel)
$geometryScale=New-Object Windows.Forms.ComboBox
$geometryScale.DropDownStyle='DropDown'
[void]$geometryScale.Items.AddRange(@('1','25.4','0.0393700787401575'))
$geometryScale.Text='1'
$geometryScale.Location=New-Object Drawing.Point(180,627)
$geometryScale.Size=New-Object Drawing.Size(150,25)
$form.Controls.Add($geometryScale)
$unsafe=New-Object Windows.Forms.CheckBox
$unsafe.Text='Allow unsafe alignment (review required)'
$unsafe.Location=New-Object Drawing.Point(355,630)
$unsafe.AutoSize=$true
$form.Controls.Add($unsafe)
# --- Execution and diagnostic controls ---
$run=New-Object Windows.Forms.Button;
$run.Text=if ($pluginMode) {'Prepare import'} else {'Merge copper pours'}
$run.Location=New-Object Drawing.Point(18,680);
$run.Size=New-Object Drawing.Size(180,36);
$run.BackColor=[Drawing.Color]::FromArgb(35,106,177);
$run.ForeColor=[Drawing.Color]::White;
$form.Controls.Add($run)
$preview=New-Object Windows.Forms.CheckBox;
$preview.Text='Analyze only (no PCB output)';
$preview.Location=New-Object Drawing.Point(215,682);
$preview.AutoSize=$true;
$form.Controls.Add($preview)
$verboseBox=New-Object Windows.Forms.CheckBox;
$verboseBox.Text='Verbose logging';
$verboseBox.Location=New-Object Drawing.Point(480,682);
$verboseBox.AutoSize=$true;
$form.Controls.Add($verboseBox)
if ($pluginMode) {
  $cancel=New-Object Windows.Forms.Button
  $cancel.Text='Cancel'
  $cancel.Location=New-Object Drawing.Point(645,680)
  $cancel.Size=New-Object Drawing.Size(110,36)
  $cancel.DialogResult=[Windows.Forms.DialogResult]::Cancel
  $form.Controls.Add($cancel)
  $form.CancelButton=$cancel
  $preview.Text='Analyze only'
}
$progress=New-Object Windows.Forms.ProgressBar;
$progress.Location=New-Object Drawing.Point(18,722);
$progress.Size=New-Object Drawing.Size(737,18);
$form.Controls.Add($progress)
$log=New-Object Windows.Forms.RichTextBox;
$log.Multiline=$true;
$log.ReadOnly=$true;
$log.ScrollBars='Both';
$log.WordWrap=$false;
$log.DetectUrls=$false;
$log.BackColor=[Drawing.Color]::Black;
$log.ForeColor=[Drawing.Color]::Gainsboro;
$logFont=New-Object Drawing.Font('Consolas',9);
$log.Font=$logFont;
$log.Location=New-Object Drawing.Point(18,748);
$log.Size=New-Object Drawing.Size(737,167);
$log.Anchor='Top,Left,Right,Bottom';
$form.Controls.Add($log)
if ($pluginMode) {
  # The host supplies the target and output, so remove their unused vertical space.
  foreach ($control in $form.Controls) {
    if ($control.Top -ge 250) {$control.Top-=130}
  }
  $log.Anchor='Top,Left,Right'
  $form.MinimumSize=[Drawing.Size]::new(790,520)
  $screen=[Windows.Forms.Screen]::FromPoint([Windows.Forms.Cursor]::Position)
  $form.Size=[Drawing.Size]::new(790,[Math]::Min(840,$screen.WorkingArea.Height))
  $form.AutoScroll=$true
}
<#
.SYNOPSIS
    Append a color-coded diagnostic and trim old displayed text when the log grows large. Full disk logs are maintained by the child engine.
#>
function Add-LogLine([string]$line) {
  $color=[Drawing.Color]::Gainsboro
  switch -Regex ($line) {
    'ERROR|\[HIGH\]|remains unassigned|\bDecision:\s*Unassigned|\bFAILED\b|\binvalid=[1-9]\d*|ParserError|Exception|Cannot overwrite|Cannot convert' {$color=[Drawing.Color]::FromArgb(255,85,85);break}
    'WARNING|\[REVIEW\]|duplicates=[1-9]\d*|unresolved=[1-9]\d*|DRC REVIEW SUMMARY:\s*[1-9]\d*|Completed with warnings|review required' {$color=[Drawing.Color]::FromArgb(255,218,85);break}
    'verification.*pass|\bPASS(?:ED)?\b|\bPour\s+\d+\s+assigned\b|\bDecision:\s*(?!Unassigned)\S|ANALYSIS COMPLETE|Merge complete|\bSUCCESS\b|DRC REVIEW SUMMARY:\s*0\b' {$color=[Drawing.Color]::FromArgb(80,232,120);break}
    'PROGRESS|Starting merge|SUMMARY|Net assignment:' {$color=[Drawing.Color]::FromArgb(100,181,246);break}
  }
  if ($log.TextLength -gt 1000000) {
    $log.Select(0,250000);
    $log.SelectedText='';
  }
  $log.SelectionStart=$log.TextLength
  $log.SelectionLength=0
  $log.SelectionColor=$color
  $log.AppendText($line+[Environment]::NewLine)
  $log.SelectionColor=$log.ForeColor
}
<#
.SYNOPSIS
    Scroll to the latest diagnostic and pump Windows Forms events. Callers throttle refreshes; the active-merge guard prevents reentry.
#>
function Update-LogView {
  $log.SelectionStart=$log.TextLength
  $log.ScrollToCaret()
  [Windows.Forms.Application]::DoEvents()
}
# --- Child-process lifecycle and reentry protection ---
$script:mergeActive=$false
# Prevent disposal of controls while the child process is still streaming diagnostics.
$form.Add_FormClosing({
  if ($script:mergeActive) {$_.Cancel=$true}
})
# Execution transaction: freeze settings, construct the CLI contract, stream
# diagnostics, interpret the exit code, then restore the exact control states.
# DoEvents can dispatch UI events during streaming; mergeActive guards reentry
# and prevents closing the form until the child invocation has returned.
$run.Add_Click({
  if ($script:mergeActive) {return}
  $script:mergeActive=$true
  $run.Enabled=$false
  # Preserve individual enabled states, including mode-dependent controls.
  $controlStates=@{}
  $showImportReview=$false
  try {
    foreach ($control in $form.Controls) {
      if ($control -eq $log -or $control -eq $progress -or $control -eq $run) {continue}
      $controlStates[$control]=$control.Enabled
      $control.Enabled=$false
    }
    # Capture mode before invoking the child; completion messaging must use
    # the same mode that was passed to the engine.
    $analyzeOnly=$preview.Checked
    $sourcePath=$fields['Source'].Text
    if ($pluginMode) {
      $targetPath=Join-Path $PluginWorkspace 'target.dipxml'
      $outputPath=Join-Path $PluginWorkspace ('attempt-'+[guid]::NewGuid().ToString('N')+'.dipxml')
    } else {
      $targetPath=$fields['Target'].Text
      $outputPath=$fields['Output'].Text
    }
    foreach ($file in @{Target=$targetPath; Source=$sourcePath; Output=$outputPath}.GetEnumerator()) {
      if ([string]::IsNullOrWhiteSpace($file.Value)) {throw "Select $($file.Key) file first."}
    }
    Add-LogLine "Starting merge..."
    # Pass paths as separate arguments, not interpolated command text.
    # The engine is authoritative for file and geometry validation.
    $argsList=@('-NoProfile','-ExecutionPolicy','Bypass','-File',$merge,'-TargetPath',$targetPath,'-SourcePath',$sourcePath,'-OutputPath',$outputPath,'-SourceMode',$mode.SelectedItem.ToString(),'-TargetLayer',$layer.Value.ToString())
    # Serialize dimensions with invariant culture to match the engine parser.
    foreach ($key in $dimensions.Keys) {
      $value=[double]::Parse($dimensions[$key].Text,[Globalization.CultureInfo]::InvariantCulture)
      $argsList+=@("-$key",$value.ToString([Globalization.CultureInfo]::InvariantCulture))
    }
    # Translate display selection indexes to the engine's stable enum values.
    if ($seq.Checked) {
      $dir=@('LeftToRight','RightToLeft','Clockwise','Counterclockwise','OutsideIn','InsideOut')[$direction.SelectedIndex]
      $argsList+=@('-SequentialPriority','-PriorityStart',$startPriority.Value.ToString([Globalization.CultureInfo]::InvariantCulture),'-PriorityDirection',$dir)
    } else {$argsList+='-DisableSequentialPriority'}
    if ($seq.Checked -and $direction.SelectedIndex -ge 2) {
      $centerMode=@('Outline','Origin')[$center.SelectedIndex]
      $argsList+=@('-CircularCenter',$centerMode,'-StartAngle',([string]($angle.SelectedIndex*90)),'-RadialRotation',$rotation.SelectedItem.ToString(),'-RadialBands',$bands.Value.ToString())
    }
    # Offsets are always additive in destination units, regardless of mode.
    $argsList+=@('-CoordinateAlignment',@('Preserve','Origins','Manual')[$alignment.SelectedIndex])
    foreach ($axis in @('X','Y')) {
      $v=[double]::Parse($offsetFields[$axis].Text,[Globalization.CultureInfo]::InvariantCulture)
      $argsList+=@("-Offset$axis",$v.ToString([Globalization.CultureInfo]::InvariantCulture))
    }
    $scaleValue=[double]::Parse($geometryScale.Text,[Globalization.CultureInfo]::InvariantCulture)
    if ($scaleValue -le 0 -or [double]::IsNaN($scaleValue) -or [double]::IsInfinity($scaleValue)) {throw 'Geometry scale must be finite and positive.'}
    $argsList+=@('-GeometryScale',$scaleValue.ToString([Globalization.CultureInfo]::InvariantCulture))
    if ($unsafe.Checked) {$argsList+='-AllowUnsafeAlignment'}
    if ($auto.Checked) {$argsList+='-AutoAssignNet'} else {$argsList+='-DisableAutoAssignNet'}
    # Analysis must not reserve the export's review CSV filename.
    if (-not $analyzeOnly -and ($pluginMode -or $auto.Checked)) {$argsList+='-WriteReviewCsv'}
    if (-not $dup.Checked) {$argsList+=@('-DuplicateMode','Allow')}
    if ($convert.Checked) {$argsList+='-AllowUnitConversion'}
    if ($analyzeOnly) {$argsList+='-AnalyzeOnly'}
    if ($verboseBox.Checked) {$argsList+='-Verbose'}
    $progress.Value=0
    $script:hasWarnings=$false
    $script:refreshTimer=[Diagnostics.Stopwatch]::StartNew()
    # A fresh process isolates XML allocations from the persistent GUI.
    & (Join-Path $PSHOME 'powershell.exe') @argsList 2>&1 | ForEach-Object {
      $line=$_.ToString()
      Add-LogLine $line
      if ($line -match 'PROGRESS (\d+)/(\d+)') { $progress.Value=[int][Math]::Min(100,100*[double]$Matches[1]/[double]$Matches[2]) }
      if ($line -match 'WARNING|duplicates=[1-9]|invalid=[1-9]|unresolved=[1-9]|DRC REVIEW SUMMARY:\s*[1-9]') {$script:hasWarnings=$true}
      if ($script:refreshTimer.ElapsedMilliseconds -ge 100) {Update-LogView;$script:refreshTimer.Restart()}
    }
    # Capture immediately: later UI event processing must not replace this status.
    $mergeExitCode=$LASTEXITCODE
    Update-LogView
    if ($mergeExitCode -ne 0) { throw 'Merge failed. Review the log for details.' }
    $progress.Value=100
    if ($pluginMode -and -not $analyzeOnly) {
      $preparedPath=Join-Path $PluginWorkspace 'merged.dipxml'
      [IO.File]::Copy(($outputPath+'.review.csv'),($preparedPath+'.review.csv'),$true)
      [IO.File]::Move($outputPath,$preparedPath)
      $script:pluginPrepared=$true
      $showImportReview=$true
      return
    }
    $message=if ($analyzeOnly) {'Analysis complete. No PCB exported.'} else {'Merge complete. Verify the new board in DipTrace and run DRC.'}
    $status=if ($script:hasWarnings) {'Completed with warnings'} else {'Success'}
    Add-LogLine "$status - $message"
    Update-LogView
    [Windows.Forms.MessageBox]::Show($message,$status) | Out-Null
  } catch { Add-LogLine "ERROR: $($_.Exception.Message)";Update-LogView;[Windows.Forms.MessageBox]::Show($_.Exception.Message,'Merge error') | Out-Null }
  # Restore mode-dependent states on success, validation failure or child failure.
  finally {
    foreach ($control in $controlStates.Keys) {
      $control.Enabled=$controlStates[$control]
    }
    $script:mergeActive=$false
    $run.Enabled=$true
    if ($showImportReview) {$form.Close()}
  }
})
# The form owns its child controls; the explicitly created fonts are disposed
# separately after the modal window closes.
try { [void]$form.ShowDialog() } finally { $form.Dispose();$logFont.Dispose();$headingFont.Dispose();$formFont.Dispose() }
if ($script:pluginPrepared) {exit 10}

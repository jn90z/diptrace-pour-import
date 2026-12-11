#requires -Version 5.1
<#
.SYNOPSIS
    Launch the Windows Forms copper pour importer.
.DESCRIPTION
    Collect import settings and stream diagnostics from a separate PowerShell
    engine process. The GUI does not perform PCB geometry calculations.
.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File .\Start-PourImporter.ps1
.NOTES
    Windows PowerShell 5.1 and Windows Forms are required.
#>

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
$fileRows=@{}
$operationLabel=New-Object Windows.Forms.Label
$operationLabel.Text='Action'
$operationLabel.Location=New-Object Drawing.Point(18,15)
$operationLabel.AutoSize=$true
$form.Controls.Add($operationLabel)
$operation=New-Object Windows.Forms.ComboBox
$operation.DropDownStyle='DropDownList'
[void]$operation.Items.AddRange(@('Import new pours','Update existing pours'))
$operation.SelectedIndex=0
$operation.Location=New-Object Drawing.Point(92,12)
$operation.Width=240
$form.Controls.Add($operation)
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
   if ($key -eq 'Output') {
     $dialog=New-Object Windows.Forms.SaveFileDialog
     $dialog.Filter=$filter
     # The engine requires a fresh output path and reports conflicts in the log.
     $dialog.OverwritePrompt=$false
     $dialog.FileName=if ($operation.SelectedIndex -eq 1) {'updated_pours.dipxml'} else {'merged_pours.dipxml'}
   }
   else {$dialog=New-Object Windows.Forms.OpenFileDialog;$dialog.Filter=$filter}
   try { if ($dialog.ShowDialog($form) -eq [Windows.Forms.DialogResult]::OK) { $tb.Text=$dialog.FileName } } finally { $dialog.Dispose() }
 }.GetNewClosure())
 $fields[$key]=$tb
 $fileRows[$key]=@($label,$tb,$btn)
}
Add-FileRow -caption 'Complete PCB layout XML (.dipxml)' -y 50 -key 'Target' -filter 'DipTrace XML (*.dipxml)|*.dipxml|XML (*.xml)|*.xml|All files (*.*)|*.*'
Add-FileRow -caption 'Source pours, shapes or native DXF drawing' -y 113 -key 'Source' -filter 'Supported sources (*.dipxml;*.xml;*.dxf)|*.dipxml;*.xml;*.dxf|DXF drawings (*.dxf)|*.dxf|DipTrace XML (*.dipxml)|*.dipxml|All files (*.*)|*.*'
Add-FileRow -caption 'New PCB XML output (.dipxml)' -y 176 -key 'Output' -filter 'DipTrace XML (*.dipxml)|*.dipxml|XML (*.xml)|*.xml'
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
$layerOverride=New-Object Windows.Forms.CheckBox;
$layerOverride.Text='Override shape layer';
$layerOverride.Location=New-Object Drawing.Point(18,365);
$layerOverride.AutoSize=$true;
$form.Controls.Add($layerOverride)
$layer=New-Object Windows.Forms.NumericUpDown;
$layer.Location=New-Object Drawing.Point(190,363);
$layer.Maximum=[int]::MaxValue;
$layer.Width=75;
$layer.Enabled=$false;
$form.Controls.Add($layer)
$layerOverride.Add_CheckedChanged({$layer.Enabled=$layerOverride.Checked -and $layerOverride.Enabled})
$importControls=$fileRows['Source']+@($modeLabel,$mode,$dup,$convert,$layerOverride,$layer)
$auto=New-Object Windows.Forms.CheckBox;
$auto.Text='Auto Net Assignment';
$auto.Checked=$true;
$auto.Location=New-Object Drawing.Point(325,365);
$auto.AutoSize=$true;
$form.Controls.Add($auto)
$replaceNets=New-Object Windows.Forms.CheckBox
$replaceNets.Text='Replace existing nets'
$replaceNets.Location=New-Object Drawing.Point(515,365)
$replaceNets.AutoSize=$true
$replaceNets.Visible=$false
$form.Controls.Add($replaceNets)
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
  $importControls+=@($l,$t)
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
$angle=New-Object Windows.Forms.NumericUpDown
$angle.Minimum=-360
$angle.Maximum=360
$angle.DecimalPlaces=2
$angle.Increment=1
$angle.Location=New-Object Drawing.Point(450,515)
$angle.Width=85
$form.Controls.Add($angle)
$angleLabel=New-Object Windows.Forms.Label
$angleLabel.Text='Start deg.'
$angleLabel.Location=New-Object Drawing.Point(540,518)
$angleLabel.AutoSize=$true
$form.Controls.Add($angleLabel)
$angleConvention=New-Object Windows.Forms.ComboBox
$angleConvention.DropDownStyle='DropDownList'
[void]$angleConvention.Items.AddRange(@('Clock','Cartesian'))
$angleConvention.SelectedIndex=0
$angleConvention.Location=New-Object Drawing.Point(615,515)
$angleConvention.Width=130
$form.Controls.Add($angleConvention)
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
$observedRings=New-Object Windows.Forms.CheckBox
$observedRings.Text='Detect rings'
$observedRings.Location=New-Object Drawing.Point(215,550)
$observedRings.AutoSize=$true
$form.Controls.Add($observedRings)
$ringTolerance=New-Object Windows.Forms.NumericUpDown
$ringTolerance.DecimalPlaces=4
$ringTolerance.Minimum=0.0001
$ringTolerance.Maximum=100000
$ringTolerance.Value=0.01
$ringTolerance.Increment=0.01
$ringTolerance.Location=New-Object Drawing.Point(330,550)
$ringTolerance.Width=95
$form.Controls.Add($ringTolerance)
$ringLabel=New-Object Windows.Forms.Label
$ringLabel.Text='Radius tolerance (PCB units)'
$ringLabel.Location=New-Object Drawing.Point(430,553)
$ringLabel.AutoSize=$true
$form.Controls.Add($ringLabel)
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
  $angleConvention.Enabled=$circular
  $rotation.Enabled=$radial;
  $bands.Enabled=$radial -and -not $observedRings.Checked
  $observedRings.Enabled=$radial
  $ringTolerance.Enabled=$radial -and $observedRings.Checked
}
$seq.Add_CheckedChanged({Update-PriorityControlState})
$direction.Add_SelectedIndexChanged({Update-PriorityControlState})
$observedRings.Add_CheckedChanged({Update-PriorityControlState})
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
  $importControls+=@($l,$tb)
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
$importControls+=@($alignLabel,$alignment,$offsetLabel,$scaleLabel,$geometryScale,$unsafe)
# --- Execution and diagnostic controls ---
$run=New-Object Windows.Forms.Button;
$run.Text='Merge copper pours';
$run.Location=New-Object Drawing.Point(18,680);
$run.Size=New-Object Drawing.Size(180,36);
$run.BackColor=[Drawing.Color]::FromArgb(35,106,177);
$run.ForeColor=[Drawing.Color]::White;
$form.Controls.Add($run)
$preview=New-Object Windows.Forms.CheckBox;
$preview.Text='Analyze only (no PCB output)';
$preview.Checked=$false;
$preview.Location=New-Object Drawing.Point(215,682);
$preview.AutoSize=$true;
$form.Controls.Add($preview)
$verboseBox=New-Object Windows.Forms.CheckBox;
$verboseBox.Text='Verbose logging';
$verboseBox.Location=New-Object Drawing.Point(480,682);
$verboseBox.AutoSize=$true;
$form.Controls.Add($verboseBox)
$priorityView=New-Object Windows.Forms.CheckBox
$priorityView.Text='Priority viewer'
$priorityView.Location=New-Object Drawing.Point(620,682)
$priorityView.AutoSize=$true
$form.Controls.Add($priorityView)
$progress=New-Object Windows.Forms.ProgressBar;
$progress.Location=New-Object Drawing.Point(18,722);
$progress.Size=New-Object Drawing.Size(220,18);
$form.Controls.Add($progress)
$runStatus=New-Object Windows.Forms.Label
$runStatus.Location=New-Object Drawing.Point(250,722)
$runStatus.AutoSize=$true
$form.Controls.Add($runStatus)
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

$optionHelp=New-Object Windows.Forms.ToolTip
$optionHelp.AutoPopDelay=12000
$optionHelp.SetToolTip($operation,'Import adds pours from a source XML. Update works on the pours already in one complete PCB.')
$optionHelp.SetToolTip($fields['Target'],'Select the complete destination PCB exported as DipTrace PCB Layout XML.')
$optionHelp.SetToolTip($fields['Source'],'Select a separate DipTrace PCB Layout XML with native pours or signal-plane shapes.')
$optionHelp.SetToolTip($fields['Output'],'Choose a fresh PCB XML filename. Analyze only uses it for the log location.')
$optionHelp.SetToolTip($mode,'Auto uses native pours when present and otherwise uses shapes. Pours and Shapes explicitly select one source type.')
$optionHelp.SetToolTip($dup,'Skip matching outlines on the same destination layer. Clear to allow duplicate pours.')
$optionHelp.SetToolTip($convert,'Convert the units declared by the two XML files. Leave Additional geometry scale at 1 for unit conversion alone.')
$optionHelp.SetToolTip($layerOverride,'Put all converted shapes on one destination copper layer. Native pours follow their source layer mapping.')
$optionHelp.SetToolTip($layer,'Enter the ID of the destination copper layer from its XML layer table.')
$optionHelp.SetToolTip($auto,'Infer nets using evidence on each pour layer. Import also offers optional pad preferences. Update keeps valid existing nets by default.')
$optionHelp.SetToolTip($replaceNets,'In Update, let a clear automatic assignment replace a valid existing net. Review the planned changes first.')
$optionHelp.SetToolTip($dimensions['Clearance'],'Set the copper clearance in inches for converted shapes and imported Top native pours.')
$optionHelp.SetToolTip($dimensions['LineWidth'],'Set the pour line width in inches for converted shapes and imported Top native pours.')
$optionHelp.SetToolTip($dimensions['LineSpacing'],'Set the pour line spacing in inches for converted shapes and imported Top native pours.')
$optionHelp.SetToolTip($dimensions['SpokeWidth'],'Set the thermal spoke width in inches for converted shapes and imported Top native pours.')
$optionHelp.SetToolTip($seq,'Assign consecutive priorities to imported pours in Import mode or to existing pours in Update mode.')
$optionHelp.SetToolTip($startPriority,'Choose the first assigned priority. The sequence increases by one for each pour.')
$optionHelp.SetToolTip($direction,'Choose a left-to-right, right-to-left, circular or radial order based on pour centers.')
$optionHelp.SetToolTip($center,'For circular and radial orders, use the center of the destination outline bounds or the destination DipTrace origin.')
$optionHelp.SetToolTip($rotation,'Choose the sweep direction within each radial band.')
$optionHelp.SetToolTip($angle,'Start angle in degrees, interpreted using the selected convention.')
$optionHelp.SetToolTip($angleConvention,'Clock: 0 at positive Y, increasing CW. Cartesian: 0 at positive X, increasing CCW. XML rotations remain radians.')
$optionHelp.SetToolTip($observedRings,'Group pours by actual radius instead of equal-width bands.')
$optionHelp.SetToolTip($ringTolerance,'Maximum radius spread within each detected ring, in destination PCB XML units.')
$optionHelp.SetToolTip($bands,'Choose how many equal-width bands to use for outside-to-center or center-to-outside ordering.')
$optionHelp.SetToolTip($alignment,'Preserve coordinates by default. Align XML origins uses both stored origins. Manual offset uses the values you enter.')
foreach ($axis in @('X','Y')) {
  $optionHelp.SetToolTip($offsetFields[$axis],"Add an $axis offset in destination XML units. This applies in every alignment mode.")
}
$optionHelp.SetToolTip($geometryScale,'Apply an extra scale about the source XML origin after unit conversion. Use 1 to keep the normalized size.')
$optionHelp.SetToolTip($unsafe,'Export despite an alignment preflight block. Use Analyze only to inspect alignment and verify the geometry before enabling this.')
$optionHelp.SetToolTip($preview,'Run the selected action as a preview. The importer writes a log without exporting a PCB or review CSV.')
$optionHelp.SetToolTip($verboseBox,'Include detailed geometry and net evidence in the log for troubleshooting.')

$script:editingExisting=$false
$script:netChoices=@{Import=$true; Update=$true}
$auto.Add_CheckedChanged({$replaceNets.Enabled=$script:editingExisting -and $auto.Checked})
$operation.Add_SelectedIndexChanged({
  $previous=if ($script:editingExisting) {'Update'} else {'Import'}
  $script:netChoices[$previous]=$auto.Checked
  $script:editingExisting=$operation.SelectedIndex -eq 1
  $selected=if ($script:editingExisting) {'Update'} else {'Import'}
  $auto.Checked=$script:netChoices[$selected]
  foreach ($control in $importControls) {$control.Enabled=-not $script:editingExisting}
  $layer.Enabled=$layerOverride.Checked -and $layerOverride.Enabled
  $replaceNets.Visible=$script:editingExisting
  $replaceNets.Enabled=$script:editingExisting -and $auto.Checked
  $settingsLabel.Text=if ($script:editingExisting) {'Existing pour settings'} else {'Import settings'}
  $run.Text=if ($script:editingExisting) {'Update existing pours'} else {'Merge copper pours'}
})
<#
.SYNOPSIS
    Append a color-coded diagnostic and trim old displayed text when the log grows large. Full disk logs are maintained by the child engine.
#>
function Add-LogLine([string]$line) {
  $color=[Drawing.Color]::Gainsboro
  switch -Regex ($line) {
    'ERROR|\[HIGH\]|remains unassigned|\bDecision:\s*Unassigned|\bFAILED\b|\binvalid=[1-9]\d*|ParserError|Exception|Cannot overwrite|Cannot convert' {$color=[Drawing.Color]::FromArgb(255,85,85);break}
    'WARNING|\[REVIEW\]|duplicates=[1-9]\d*|unresolved=[1-9]\d*|DRC REVIEW SUMMARY:\s*[1-9]\d*|Completed with warnings|review required' {$color=[Drawing.Color]::FromArgb(255,218,85);break}
    'verification.*pass|\bPASS(?:ED)?\b|\bPour\s+\d+\s+assigned\b|\bDecision:\s*(?!Unassigned)\S|ANALYSIS COMPLETE|Merge complete|Update complete|\bSUCCESS\b|DRC REVIEW SUMMARY:\s*0\b' {$color=[Drawing.Color]::FromArgb(80,232,120);break}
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
<#
.SYNOPSIS
    Create the pad preference window and its filterable choices.
.DESCRIPTION
    Each row represents a pad across matching parts. The engine supplies labels
    from the destination PCB and owns the mapping back to electrical evidence.
#>
function New-PadPreferenceDialog([Drawing.Font]$Font,[object[]]$Options) {
  $dialog=New-Object Windows.Forms.Form
  $dialog.Text='Pad preferences'
  $dialog.StartPosition='CenterParent'
  $dialog.Size=New-Object Drawing.Size(1040,565)
  $dialog.MinimumSize=New-Object Drawing.Size(760,420)
  $dialog.Font=$Font
  try {
    $layout=New-Object Windows.Forms.TableLayoutPanel
    $layout.Dock='Fill'
    $layout.Padding=New-Object Windows.Forms.Padding(12)
    $layout.ColumnCount=1
    $layout.RowCount=4
    [void]$layout.RowStyles.Add((New-Object Windows.Forms.RowStyle('AutoSize')))
    [void]$layout.RowStyles.Add((New-Object Windows.Forms.RowStyle('AutoSize')))
    [void]$layout.RowStyles.Add((New-Object Windows.Forms.RowStyle('Percent',100)))
    [void]$layout.RowStyles.Add((New-Object Windows.Forms.RowStyle('AutoSize')))
    $dialog.Controls.Add($layout)

    $instructions=New-Object Windows.Forms.Label
    $instructions.AutoSize=$true
    $instructions.Text='Favor a pad on matching parts, or leave it at None. Preferences apply when net assignment finds geometric evidence.'
    $layout.Controls.Add($instructions,0,0)
    $search=New-Object Windows.Forms.FlowLayoutPanel
    $search.AutoSize=$true
    $filterLabel=New-Object Windows.Forms.Label
    $filterLabel.AutoSize=$true
    $filterLabel.Text='Filter pads'
    $filterLabel.Margin=New-Object Windows.Forms.Padding(3,7,5,3)
    $filter=New-Object Windows.Forms.TextBox
    $filter.Width=290
    $search.Controls.AddRange(@($filterLabel,$filter))
    $layout.Controls.Add($search,0,1)

    $grid=New-Object Windows.Forms.DataGridView
    $grid.Dock='Fill'
    $grid.RowHeadersVisible=$false
    $grid.AllowUserToAddRows=$false
    $grid.AllowUserToDeleteRows=$false
    $grid.AutoSizeColumnsMode='Fill'
    foreach ($caption in @('Part','Value','Footprint','Pad','Pin / note','Example')) {
      $column=New-Object Windows.Forms.DataGridViewTextBoxColumn
      $column.HeaderText=$caption
      $column.ReadOnly=$true
      $column.SortMode='Automatic'
      $column.FillWeight=switch ($caption) {'Pad' {42} 'Example' {55} default {100}}
      [void]$grid.Columns.Add($column)
    }
    $preference=New-Object Windows.Forms.DataGridViewComboBoxColumn
    $preference.HeaderText='Preference'
    $preference.ToolTipText='None uses the standard score. Favor adds up to 10 points and Strong adds up to 20 when the geometry supports the net.'
    $preference.FillWeight=78
    $preference.MinimumWidth=104
    $preference.Items.AddRange(@('None','Favor','Strong'))
    [void]$grid.Columns.Add($preference)
    foreach ($option in $Options) {
      $index=$grid.Rows.Add(@($option.Part,$option.Value,$option.Footprint,$option.Pad,$option.Label,$option.Example,'None'))
      $grid.Rows[$index].Tag=$option
    }
    $filter.Add_TextChanged({
      [void]$grid.EndEdit()
      $grid.CurrentCell=$null
      $query=$filter.Text.Trim()
      foreach ($row in $grid.Rows) {
        $option=$row.Tag
        $text=@($option.Part,$option.Value,$option.Footprint,$option.Pad,$option.Label,$option.Example) -join ' '
        $row.Visible=$text.IndexOf($query,[StringComparison]::OrdinalIgnoreCase) -ge 0
      }
    }.GetNewClosure())
    $layout.Controls.Add($grid,0,2)

    $buttons=New-Object Windows.Forms.FlowLayoutPanel
    $buttons.Dock='Fill'
    $buttons.AutoSize=$true
    $buttons.FlowDirection='RightToLeft'
    $continueButton=New-Object Windows.Forms.Button
    $continueButton.Text='Continue'
    $continueButton.AutoSize=$true
    $continueButton.DialogResult='OK'
    $cancelButton=New-Object Windows.Forms.Button
    $cancelButton.Text='Cancel'
    $cancelButton.AutoSize=$true
    $cancelButton.DialogResult='Cancel'
    $buttons.Controls.AddRange(@($continueButton,$cancelButton))
    $layout.Controls.Add($buttons,0,3)
    $dialog.AcceptButton=$continueButton
    $dialog.CancelButton=$cancelButton
    return [pscustomobject]@{Form=$dialog;Filter=$filter;Grid=$grid;PreferenceColumn=$preference}
  } catch {$dialog.Dispose();throw}
}
<#
.SYNOPSIS
    Read the selected pad options, including selections hidden by the filter.
#>
function Get-PadPreferenceSelection($Dialog) {
  [void]$Dialog.Grid.EndEdit()
  foreach ($row in $Dialog.Grid.Rows) {
    switch ($row.Cells[$Dialog.PreferenceColumn.Index].Value) {
      'Favor' {[pscustomobject]@{Key=$row.Tag.Key;Weight=10}}
      'Strong' {[pscustomobject]@{Key=$row.Tag.Key;Weight=20}}
    }
  }
}
<#
.SYNOPSIS
    Collect native DXF layer, destination side, units and repair options.
.DESCRIPTION
    Discover model-space layers without modifying the source. Return null on cancellation; worker allocation remains automatic.
#>
function Get-DxfImportOption([string]$Path) {
  if (-not ('DxfLayerReader' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.IO;
using System.Collections.Generic;
using System.Globalization;

/// <summary>Discovers model-space entity layers without modifying the drawing.
/// This is a metadata reader, not a geometry converter.</summary>
public static class DxfImportUnitMetadata {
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


public static class DxfLayerReader {
    /// <summary>Layer name and number of top-level model-space entities.</summary>
    public sealed class LayerInfo {
        public string Name { get; private set; }
        public int Count { get; private set; }
        internal LayerInfo(string name, int count) { Name = name; Count = count; }
    }

    /// <summary>Reads ASCII group-code pairs. Rejects malformed pairs and missing EOF.
    /// Excludes block definitions, paper-space entities and legacy polyline child records.</summary>
    public static LayerInfo[] Read(string path) {
        var counts = new Dictionary<string,int>(StringComparer.OrdinalIgnoreCase);
        bool entities = false, sectionPending = false, eof = false;
        string type = null, layer = "0";
        bool paper = false;
        Action flush = delegate {
            if (type != null && !paper && type != "VERTEX" && type != "SEQEND" && type != "ATTRIB") {
                int count;
                counts.TryGetValue(layer, out count);
                counts[layer] = checked(count + 1);
            }
            type = null; layer = "0"; paper = false;
        };
        using (var reader = new StreamReader(path, true)) {
            string codeLine;
            while ((codeLine = reader.ReadLine()) != null) {
                string value = reader.ReadLine();
                int code;
                if (value == null || !int.TryParse(codeLine.Trim(), NumberStyles.Integer,
                    CultureInfo.InvariantCulture, out code))
                    throw new FormatException("Invalid ASCII DXF group-code pair.");
                value = value.Trim();
                if (code == 999) continue;
                if (sectionPending) {
                    if (code != 2) throw new FormatException("Missing DXF section name.");
                    entities = value == "ENTITIES";
                    sectionPending = false;
                    continue;
                }
                if (code == 0) {
                    if (entities) flush();
                    if (value == "SECTION") { sectionPending = true; entities = false; }
                    else if (value == "ENDSEC") entities = false;
                    else if (value == "EOF") { eof = true; break; }
                    else if (entities) type = value;
                } else if (entities && type != null) {
                    if (code == 8) layer = value;
                    else if (code == 67 && value != "0") paper = true;
                    else if (code == 410 && !value.Equals("Model", StringComparison.OrdinalIgnoreCase)) paper = true;
                }
            }
        }
        if (!eof || entities || sectionPending) throw new FormatException("Incomplete DXF file.");
        var result = new List<LayerInfo>();
        foreach (var entry in counts) result.Add(new LayerInfo(entry.Key, entry.Value));
        result.Sort(delegate(LayerInfo a, LayerInfo b) { return StringComparer.OrdinalIgnoreCase.Compare(a.Name,b.Name); });
        return result.ToArray();
    }

    /// <summary>Suggests exactly one recognized pour layer; null requires manual selection.
    /// Never selects a layer merely because it contains the most entities.</summary>
    public static string Suggest(LayerInfo[] layers) {
        string match = null;
        foreach (LayerInfo layer in layers) {
            string key = layer.Name.Replace(" ", "").Replace("_", "").Replace("-", "").ToUpperInvariant();
            if (key != "POURS" && key != "COPPERPOURS") continue;
            if (match != null) return null;
            match = layer.Name;
        }
        return match;
    }
}

'@
  }
  $layers=[DxfLayerReader]::Read($Path)
  if ($layers.Length -eq 0) {throw 'No model-space DXF layers found.'}
  $dialog=New-Object Windows.Forms.Form
  $dialog.Text='Native DXF import settings'
  $dialog.ClientSize=New-Object Drawing.Size(480,285)
  $dialog.StartPosition='CenterParent'
  $dialog.FormBorderStyle='FixedDialog'
  $dialog.MaximizeBox=$false
  $dialog.MinimizeBox=$false
  try {
    $layout=New-Object Windows.Forms.FlowLayoutPanel
    $layout.Dock='Fill'
    $layout.FlowDirection='TopDown'
    $layout.WrapContents=$false
    $layout.Padding=New-Object Windows.Forms.Padding(12)
    $dialog.Controls.Add($layout)
    $label=New-Object Windows.Forms.Label
    $label.Text='Source drawing layer'
    $label.AutoSize=$true
    $layout.Controls.Add($label)
    $choice=New-Object Windows.Forms.ComboBox
    $choice.DropDownStyle='DropDownList'
    $choice.Width=430
    foreach ($entry in $layers) {[void]$choice.Items.Add(('{0} ({1} entities)' -f $entry.Name,$entry.Count))}
    $suggested=[DxfLayerReader]::Suggest($layers)
    for ($i=0;$i -lt $layers.Length;$i++) {if ($layers[$i].Name -eq $suggested) {$choice.SelectedIndex=$i}}
    $layout.Controls.Add($choice)
    $label=New-Object Windows.Forms.Label
    $label.Text='Destination copper side'
    $label.AutoSize=$true
    $layout.Controls.Add($label)
    $side=New-Object Windows.Forms.ComboBox
    $side.DropDownStyle='DropDownList'
    $side.Width=200
    [void]$side.Items.AddRange(@('Top','Bottom'))
    $side.SelectedIndex=0
    $layout.Controls.Add($side)
    $label=New-Object Windows.Forms.Label
    $label.Text='Drawing units (explicit choice required if unspecified)'
    $label.AutoSize=$true
    $layout.Controls.Add($label)
    $units=New-Object Windows.Forms.ComboBox
    $units.DropDownStyle='DropDownList'
    $units.Width=200
    [void]$units.Items.AddRange(@('Auto-detect','Inches','Feet','Millimeters','Centimeters','Meters','Microinches','Mils','Microns'))
    $unitCodes=@(0,1,2,4,5,6,8,9,13)
    $declared=[DxfImportUnitMetadata]::Read($Path)
    $detectedIndex=[array]::IndexOf($unitCodes,$declared)
    if ($detectedIndex -lt 0) {throw "Unsupported declared DXF units: $declared"}
    if ($declared -eq 0) {$units.SelectedIndex=-1;$label.Text='Units unspecified: select actual drawing units to continue'}
    else {$units.SelectedIndex=$detectedIndex;$units.Enabled=$false;$label.Text='Declared drawing units (from DXF header)'}
    $layout.Controls.Add($units)
    $repair=New-Object Windows.Forms.CheckBox
    $repair.Text='Automatically repair minor geometry defects'
    $repair.Checked=$true
    $repair.AutoSize=$true
    $layout.Controls.Add($repair)
    $label=New-Object Windows.Forms.Label
    $label.Text='Worker allocation is automatic. Geometry validation is always enabled.'
    $label.AutoSize=$true
    $layout.Controls.Add($label)
    $buttons=New-Object Windows.Forms.FlowLayoutPanel
    $buttons.AutoSize=$true
    $ok=New-Object Windows.Forms.Button
    $ok.Text='Continue'
    $ok.DialogResult='OK'
    $ok.Enabled=($choice.SelectedIndex -ge 0 -and $units.SelectedIndex -gt 0)
    $validateSelection={$ok.Enabled=($choice.SelectedIndex -ge 0 -and $units.SelectedIndex -gt 0)}.GetNewClosure()
    $choice.Add_SelectedIndexChanged($validateSelection)
    $units.Add_SelectedIndexChanged($validateSelection)
    $cancel=New-Object Windows.Forms.Button
    $cancel.Text='Cancel'
    $cancel.DialogResult='Cancel'
    $buttons.Controls.AddRange(@($ok,$cancel))
    $layout.Controls.Add($buttons)
    $dialog.AcceptButton=$ok
    $dialog.CancelButton=$cancel
    if ($dialog.ShowDialog($form) -ne [Windows.Forms.DialogResult]::OK) {return $null}
    return [pscustomobject]@{Layer=$layers[$choice.SelectedIndex].Name;Side=[string]$side.SelectedItem;Units=@(0,1,2,4,5,6,8,9,13)[$units.SelectedIndex];Repair=$repair.Checked}
  } finally {$dialog.Dispose()}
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
<#
.SYNOPSIS
    Display a read-only geometry snapshot generated by the actual priority engine.
.DESCRIPTION
    The canvas consumes only the JSON contract. It never edits PCB geometry
    or computes priority assignments. Unsupported pad surfaces and arc
    segments are explicitly marked as approximations.
#>
function Show-PriorityInspector {
  param([string]$Path,[Windows.Forms.Form]$Owner,[string]$ApprovedPath,[string]$RecalculatePath,[switch]$AllowExport,[switch]$AllowRangeFiltering)
  $rangeFilteringEnabled=[bool]$AllowRangeFiltering
  $approvedFull=[IO.Path]::GetFullPath($ApprovedPath)
  $recalculateFull=[IO.Path]::GetFullPath($RecalculatePath)
  $data=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($Path))
  if ($data.SchemaVersion -ne 1) {throw 'Unsupported priority preview schema.'}
  if (-not ('PriorityPreviewCanvas' -as [type])) {
    Add-Type -ReferencedAssemblies @('System.dll','System.Drawing.dll','System.Windows.Forms.dll','System.Web.Extensions.dll') -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Windows.Forms;
using System.Web.Script.Serialization;

public sealed class PriorityPreviewCanvas : Control {
    private readonly Dictionary<string,object> data;
    private float scale=1, ox, oy;
    private Point last;
    private bool dragging;
    public string SelectedId="";
    public bool ShowGuides=true;
    public bool PickCenter=false;
    public double PickedCenterX, PickedCenterY;
    public event EventHandler CenterPicked;
    public void SetProposedPriority(string id,string priority) {
        foreach(object v in Items(data,"Pours")){var p=Map(v);if(Str(p,"Id")==id){p["ProposedPriority"]=priority;break;}}
    }
    public event EventHandler SelectionChanged;
    public bool ShowOutline=true, ShowPours=true, ShowComponents=true, ShowPads=true, ShowRefs=true, ShowPriorities=true, Original=false;
    public string Layer="Both";
    public PriorityPreviewCanvas(string json) {
        var serializer=new JavaScriptSerializer(); serializer.MaxJsonLength=int.MaxValue; serializer.RecursionLimit=64;
        data=serializer.Deserialize<Dictionary<string,object>>(json);
        DoubleBuffered=true; ResizeRedraw=true; BackColor=Color.FromArgb(16,22,30); ForeColor=Color.White;
        SetStyle(ControlStyles.Selectable,true); TabStop=true;
    }
    private static Dictionary<string,object> Map(object value) {return (Dictionary<string,object>)value;}
    private static object[] Items(Dictionary<string,object> map,string key) {
        object v;
        if(!map.TryGetValue(key,out v)||v==null)return new object[0];
        var array=v as object[];
        if(array!=null)return array;
        var list=v as System.Collections.IList;
        if(list==null)throw new FormatException("Expected preview array: "+key);
        var result=new object[list.Count];list.CopyTo(result,0);return result;
    }
    public int PourCount {get{return Items(data,"Pours").Length;}}
    public int PadCount {get{return Items(data,"Pads").Length;}}
    public int ComponentCount {get{return Items(data,"Components").Length;}}
    private static string Str(Dictionary<string,object> map,string key) {object v;return map.TryGetValue(key,out v)&&v!=null?Convert.ToString(v,System.Globalization.CultureInfo.InvariantCulture):"";}
    private static double Num(Dictionary<string,object> map,string key) {object v;return map.TryGetValue(key,out v)&&v!=null?Convert.ToDouble(v,System.Globalization.CultureInfo.InvariantCulture):0;}
    private static bool Flag(Dictionary<string,object> map,string key) {object v;return map.TryGetValue(key,out v)&&v is bool&&(bool)v;}
    private PointF Screen(double x,double y) {return new PointF(ox+(float)(x*scale),oy-(float)(y*scale));}
    private bool VisibleLayer(string id) {return Layer=="Both"||id==Str(data,Layer+"Layer");}
    private bool PadVisible(Dictionary<string,object> p) {if(Layer=="Both")return true;foreach(object id in Items(p,"Layers"))if(Convert.ToString(id)==Str(data,Layer+"Layer"))return true;return false;}
    public void FitBoard() {
        double minX=double.PositiveInfinity,minY=double.PositiveInfinity,maxX=double.NegativeInfinity,maxY=double.NegativeInfinity;
        var points=new List<object>(); points.AddRange(Items(data,"Outline"));
        foreach(object p in Items(data,"Pours"))points.AddRange(Items(Map(p),"Points"));
        points.AddRange(Items(data,"Components"));points.AddRange(Items(data,"Pads"));
        foreach(object v in points){var p=Map(v);double x=Num(p,"X"),y=Num(p,"Y");minX=Math.Min(minX,x);maxX=Math.Max(maxX,x);minY=Math.Min(minY,y);maxY=Math.Max(maxY,y);}
        if(points.Count==0)return;
        scale=(float)Math.Min(Math.Max(1,Width-60)/Math.Max(1e-9,maxX-minX),Math.Max(1,Height-60)/Math.Max(1e-9,maxY-minY));
        ox=Width/2f-(float)((minX+maxX)*scale/2);oy=Height/2f+(float)((minY+maxY)*scale/2);Invalidate();
    }
    protected override void OnMouseDown(MouseEventArgs e){base.OnMouseDown(e);Focus();if((e.Button==MouseButtons.Left&&!PickCenter)||e.Button==MouseButtons.Middle){last=e.Location;dragging=true;Capture=true;}}
    protected override void OnMouseMove(MouseEventArgs e){base.OnMouseMove(e);if(dragging){ox+=e.X-last.X;oy+=e.Y-last.Y;last=e.Location;Invalidate();}}
    protected override void OnMouseUp(MouseEventArgs e){base.OnMouseUp(e);dragging=false;Capture=false; if(e.Button==MouseButtons.Right) SelectAt(e.Location);else if(e.Button==MouseButtons.Left&&PickCenter){PickedCenterX=(e.X-ox)/scale;PickedCenterY=(oy-e.Y)/scale;PickCenter=false;Cursor=Cursors.Default;if(CenterPicked!=null)CenterPicked(this,EventArgs.Empty);Invalidate();}}
    private void SelectAt(Point point) {
        string selected=""; double best=double.PositiveInfinity;
        foreach(object v in Items(data,"Pours")) {
            var p=Map(v); if(!Flag(p,"Candidate")||!VisibleLayer(Str(p,"Layer")))continue;
            var pts=new List<PointF>(); foreach(object node in Items(p,"Points")){var n=Map(node);pts.Add(Screen(Num(n,"X"),Num(n,"Y")));}
            if(pts.Count<3)continue;
            using(var path=new GraphicsPath()){path.AddPolygon(pts.ToArray());if(!path.IsVisible(point))continue;}
            PointF center=Screen(Num(p,"CenterX"),Num(p,"CenterY"));double dx=point.X-center.X,dy=point.Y-center.Y,dist=dx*dx+dy*dy;
            if(dist<best){best=dist;selected=Str(p,"Id");}
        }
        SelectedId=selected;Invalidate();if(SelectionChanged!=null)SelectionChanged(this,EventArgs.Empty);
    }
    protected override void OnMouseCaptureChanged(EventArgs e){base.OnMouseCaptureChanged(e);if(!Capture)dragging=false;}
    protected override void OnMouseWheel(MouseEventArgs e){base.OnMouseWheel(e);float old=scale;scale=Math.Max(1e-9f,Math.Min(1e9f,scale*(float)Math.Pow(1.2,e.Delta/120.0)));float ratio=scale/old;ox=e.X-(e.X-ox)*ratio;oy=e.Y-(e.Y-oy)*ratio;Invalidate();}
    private void Ring(Graphics g,object[] nodes,Color color,bool fill) {
        var pts=new List<PointF>();bool arc=false;
        foreach(object node in nodes){var p=Map(node);pts.Add(Screen(Num(p,"X"),Num(p,"Y")));arc|=Flag(p,"Arc");}
        if(pts.Count<2)return;
        using(var pen=new Pen(color,1.2f)){
            if(arc)pen.DashStyle=DashStyle.Dash;
            if(pts.Count>=3){if(fill&&!arc)using(var b=new SolidBrush(Color.FromArgb(32,color)))g.FillPolygon(b,pts.ToArray());g.DrawPolygon(pen,pts.ToArray());}
            else g.DrawLines(pen,pts.ToArray());
        }
    }
    private void DrawGuides(Graphics g) {
        object value;
        if(!data.TryGetValue("Guides",out value)||value==null)return;
        var guide=Map(value);
        PointF center=Screen(Num(guide,"CenterX"),Num(guide,"CenterY"));
        var radii=new Dictionary<string,double>();
        double max=0;
        foreach(object v in Items(data,"Pours")){
            var p=Map(v);if(!Flag(p,"Candidate")||!VisibleLayer(Str(p,"Layer")))continue;
            double radius=Num(p,"Radius");max=Math.Max(max,radius);
            string ring=Str(p,"Ring");double previous;
            if(ring!=""&&(!radii.TryGetValue(ring,out previous)||radius>previous))radii[ring]=radius;
        }
        using(var pen=new Pen(Color.FromArgb(140,150,165,180))){
            pen.DashStyle=DashStyle.Dash;
            foreach(double radius in radii.Values){float r=(float)(radius*scale);if(r>0&&r<1000000)g.DrawEllipse(pen,center.X-r,center.Y-r,2*r,2*r);}
            double step=Num(guide,"AngularStep"),start=Num(guide,"StartAngle"),sweep=Num(guide,"Sweep");
            double sign=(Str(guide,"Direction")=="Counterclockwise"||((Str(guide,"Direction")=="InsideOut"||Str(guide,"Direction")=="OutsideIn")&&Str(guide,"Rotation")=="Counterclockwise"))?-1:1;
            int count=step>0?(int)Math.Min(360,Math.Floor(sweep/step)+1):1;
            for(int i=0;i<count;i++){
                double a=(start+sign*i*step)*Math.PI/180;
                float length=(float)Math.Max(20,max*scale);
                if(length<1000000)g.DrawLine(pen,center.X,center.Y,center.X+length*(float)Math.Sin(a),center.Y-length*(float)Math.Cos(a));
            }
            float extent=(float)Math.Max(20,max*scale);
            if(sweep<360&&extent<1000000) {
                double end=(start+sign*sweep)*Math.PI/180;
                using(var endPen=new Pen(Color.Gold,1.5f)) {
                    endPen.DashStyle=DashStyle.Dash;
                    g.DrawLine(endPen,center.X,center.Y,center.X+extent*(float)Math.Sin(end),center.Y-extent*(float)Math.Cos(end));
                }
            }
            double reference=Num(guide,"ReferenceRadius"),tolerance=Num(guide,"ReferenceRadiusTolerance");
            if(reference>=0) {
                using(var radiusPen=new Pen(Color.Gold,1.5f)) {
                    radiusPen.DashStyle=DashStyle.Dot;
                    foreach(double bound in new double[]{Math.Max(0,reference-tolerance),reference,reference+tolerance}) {
                        float rr=(float)(bound*scale);
                        if(rr>0&&rr<1000000)g.DrawEllipse(radiusPen,center.X-rr,center.Y-rr,2*rr,2*rr);
                    }
                }
            }
            g.DrawLine(pen,center.X-7,center.Y,center.X+7,center.Y);g.DrawLine(pen,center.X,center.Y-7,center.X,center.Y+7);
        }
    }
    protected override void OnPaint(PaintEventArgs e) {
        base.OnPaint(e);Graphics g=e.Graphics;g.SmoothingMode=SmoothingMode.AntiAlias;
        if(ShowGuides)DrawGuides(g);
        if(ShowOutline)Ring(g,Items(data,"Outline"),Color.SlateGray,false);
        if(ShowPours)foreach(object v in Items(data,"Pours")){var p=Map(v);if(!VisibleLayer(Str(p,"Layer")))continue;Color c=Str(p,"Id")==SelectedId?Color.Orange:Flag(p,"Candidate")?Color.MediumSeaGreen:Color.SteelBlue;Ring(g,Items(p,"Points"),c,true);}
        if(ShowPads)foreach(object v in Items(data,"Pads")){
            var p=Map(v);if(!PadVisible(p))continue;PointF pt=Screen(Num(p,"CopperX"),Num(p,"CopperY"));float w=(float)(Num(p,"Width")*scale),h=(float)(Num(p,"Height")*scale);
            var state=g.Save();g.TranslateTransform(pt.X,pt.Y);g.RotateTransform((float)(-Num(p,"Angle")*180/Math.PI));
            string shape=Str(p,"Shape");using(var b=new SolidBrush(Color.FromArgb(210,208,169,70)))using(var pen=new Pen(Color.Goldenrod)){
                if(w<1||h<1||Flag(p,"Approximate")){g.DrawLine(pen,-3,0,3,0);g.DrawLine(pen,0,-3,0,3);}
                else if(shape=="Ellipse")g.FillEllipse(b,-w/2,-h/2,w,h);
                else if(shape=="Rectangle")g.FillRectangle(b,-w/2,-h/2,w,h);
                else {g.DrawRectangle(pen,-w/2,-h/2,w,h);}
            }g.Restore(state);
        }
        if(ShowComponents)foreach(object v in Items(data,"Components")){var p=Map(v);if(Layer!="Both"&&Layer!=Str(p,"Side"))continue;PointF pt=Screen(Num(p,"X"),Num(p,"Y"));double a=Num(p,"Angle");using(var pen=new Pen(Color.Plum)){g.DrawLine(pen,pt.X-4,pt.Y,pt.X+4,pt.Y);g.DrawLine(pen,pt.X,pt.Y-4,pt.X,pt.Y+4);g.DrawLine(pen,pt.X,pt.Y,pt.X+8*(float)Math.Cos(a),pt.Y-8*(float)Math.Sin(a));}if(ShowRefs)g.DrawString(Str(p,"RefDes"),Font,Brushes.Plum,pt.X+5,pt.Y-12);}
        if(ShowPriorities)foreach(object v in Items(data,"Pours")){var p=Map(v);if(!Flag(p,"Candidate")||!VisibleLayer(Str(p,"Layer")))continue;PointF pt=Screen(Num(p,"CenterX"),Num(p,"CenterY"));string label=Str(p,Original?"OriginalPriority":"ProposedPriority");SizeF size=g.MeasureString(label,Font);g.FillRectangle(Brushes.Black,pt.X-size.Width/2,pt.Y-size.Height/2,size.Width,size.Height);g.DrawString(label,Font,Brushes.White,pt.X-size.Width/2,pt.Y-size.Height/2);}
    }
}
'@
  }
  $dialog=New-Object Windows.Forms.Form
  $dialog.Text='Pour Priority Inspector (read-only preview)'
  $dialog.Size=New-Object Drawing.Size(1050,780)
  $dialog.MinimumSize=New-Object Drawing.Size(700,500)
  $dialog.StartPosition='CenterParent'
  $canvas=New-Object PriorityPreviewCanvas -ArgumentList ([IO.File]::ReadAllText($Path))
  $canvas.Dock='Fill'
  $bar=New-Object Windows.Forms.FlowLayoutPanel
  $bar.Dock='Top';$bar.Height=100;$bar.WrapContents=$true
  $status=New-Object Windows.Forms.Label
  $status.Dock='Bottom';$status.Height=42
  $status.Text="Units: $($data.Units) | Drag to pan; wheel to zoom; right-click pour to select | Component crosses are origins; dashed arcs and pad markers are approximate."
  $arrangement=New-Object Windows.Forms.ListView
  $arrangement.Dock='Right';$arrangement.Width=285;$arrangement.View='Details';$arrangement.FullRowSelect=$true;$arrangement.MultiSelect=$false;$arrangement.HideSelection=$false
  foreach ($column in @(@('Pour',55),@('Layer',50),@('Old',65),@('Proposed',90))) {[void]$arrangement.Columns.Add($column[0],[int]$column[1])}
  foreach ($pour in @($data.Pours | Where-Object {$_.Candidate} | Sort-Object {[long]$_.ProposedPriority})) {
    $row=New-Object Windows.Forms.ListViewItem([string]$pour.Id)
    $row.Tag=[string]$pour.Id
    [void]$row.SubItems.Add([string]$pour.Layer)
    [void]$row.SubItems.Add([string]$pour.OriginalPriority)
    [void]$row.SubItems.Add([string]$pour.ProposedPriority)
    [void]$arrangement.Items.Add($row)
  }
  $initialOrder=@($arrangement.Items | ForEach-Object {[string]$_.Tag})
  $priorityValues=@($arrangement.Items | ForEach-Object {$_.SubItems[3].Text})
  $arrangement.Add_SelectedIndexChanged({
    $canvas.SelectedId=if ($arrangement.SelectedItems.Count) {[string]$arrangement.SelectedItems[0].Tag} else {''}
    $canvas.Invalidate()
  })
  $canvas.Add_SelectionChanged({
    $selectedId=$canvas.SelectedId
    foreach ($row in $arrangement.Items) {
      $row.Selected=([string]$row.Tag -ceq $selectedId)
      if ($row.Selected) {$row.EnsureVisible()}
    }
  })
  $dialog.Controls.Add($canvas);$dialog.Controls.Add($arrangement);$dialog.Controls.Add($bar);$dialog.Controls.Add($status)
  foreach ($entry in @(@('Outline','ShowOutline'),@('Pours','ShowPours'),@('Components','ShowComponents'),@('Pads','ShowPads'),@('RefDes','ShowRefs'),@('Priorities','ShowPriorities'),@('Original','Original'),@('Guides','ShowGuides'))) {
    $check=New-Object Windows.Forms.CheckBox
    $check.Text=$entry[0];$check.Tag=$entry[1];$check.AutoSize=$true;$check.Checked=$entry[1] -ne 'Original'
    $check.Add_CheckedChanged({$canvas.($this.Tag)=$this.Checked;$canvas.Invalidate()})
    $bar.Controls.Add($check)
  }
  $side=New-Object Windows.Forms.ComboBox
  $side.DropDownStyle='DropDownList';[void]$side.Items.AddRange(@('Both','Top','Bottom'));$side.SelectedIndex=0
  $side.Add_SelectedIndexChanged({$canvas.Layer=[string]$side.SelectedItem;$canvas.Invalidate()})
  $bar.Controls.Add($side)
  $fit=New-Object Windows.Forms.Button;$fit.Text='Fit board';$fit.AutoSize=$true
  $fit.Add_Click({$canvas.FitBoard()});$bar.Controls.Add($fit)
  $refreshOrder={
    for ($index=0;$index -lt $arrangement.Items.Count;$index++) {
      $item=$arrangement.Items[$index]
      $item.SubItems[3].Text=[string]$priorityValues[$index]
      $canvas.SetProposedPriority([string]$item.Tag,[string]$priorityValues[$index])
    }
    $canvas.Invalidate()
  }
  foreach ($delta in @(-1,1)) {
    $moveButton=New-Object Windows.Forms.Button
    $moveButton.Text=if ($delta -lt 0) {'Move up'} else {'Move down'}
    $moveButton.Tag=$delta;$moveButton.AutoSize=$true
    $moveButton.Add_Click({
      if ($arrangement.SelectedItems.Count -ne 1) {return}
      $item=$arrangement.SelectedItems[0];$index=$item.Index;$destination=$index+[int]$this.Tag
      if ($destination -lt 0 -or $destination -ge $arrangement.Items.Count) {return}
      $arrangement.Items.RemoveAt($index)
      [void]$arrangement.Items.Insert($destination,$item)
      $item.Selected=$true;$item.EnsureVisible()
      & $refreshOrder
    })
    $bar.Controls.Add($moveButton)
  }
  $resetOrder=New-Object Windows.Forms.Button
  $resetOrder.Text='Reset order';$resetOrder.AutoSize=$true
  $resetOrder.Add_Click({
    $rows=@{};foreach ($item in $arrangement.Items) {$rows[[string]$item.Tag]=$item}
    $arrangement.Items.Clear()
    foreach ($id in $initialOrder) {[void]$arrangement.Items.Add($rows[$id])}
    & $refreshOrder
  });$bar.Controls.Add($resetOrder)
  $saveOrder=New-Object Windows.Forms.Button
  $saveOrder.Text='Save arrangement';$saveOrder.AutoSize=$true
  $saveOrder.Add_Click({
    $picker=New-Object Windows.Forms.SaveFileDialog
    $picker.Filter='Priority arrangement (*.json)|*.json';$picker.DefaultExt='json';$picker.OverwritePrompt=$true
    try {
      if ($picker.ShowDialog($dialog) -eq [Windows.Forms.DialogResult]::OK) {
        $plan=@{SchemaVersion=2;GeometryFingerprint=$data.GeometryFingerprint;PourIds=@($arrangement.Items | ForEach-Object {[string]$_.Tag})}
        $json=ConvertTo-Json -InputObject $plan -Depth 4
        [IO.File]::WriteAllText($picker.FileName,$json)
        $status.Text='Arrangement saved. No PCB was modified.'
      }
    } catch {[void][Windows.Forms.MessageBox]::Show($dialog,$_.Exception.Message,'Save arrangement failed')} finally {$picker.Dispose()}
  });$bar.Controls.Add($saveOrder)
  $pickCenterButton=New-Object Windows.Forms.Button
  $pickCenterButton.Text='Pick radial center';$pickCenterButton.AutoSize=$true
  $pickCenterButton.Add_Click({$canvas.PickCenter=$true;$canvas.Cursor=[Windows.Forms.Cursors]::Cross;$status.Text='Click a new reference center to recalculate the automatic arrangement.'})
  $canvas.Add_CenterPicked({
    $xy=('{0:G10}, {1:G10}' -f $canvas.PickedCenterX,$canvas.PickedCenterY)
    $status.Text="Selected center X/Y: $xy (PCB units)"
    if ([Windows.Forms.MessageBox]::Show($dialog,"Recalculate with center $xy? Manual changes to the order will be discarded.",'Recalculate priority order',[Windows.Forms.MessageBoxButtons]::YesNo) -eq [Windows.Forms.DialogResult]::Yes) {
      $settings=@{}
      foreach ($property in $data.Settings.PSObject.Properties) {$settings[$property.Name]=$property.Value}
      $settings.CircularCenter='Custom';$settings.PriorityCenterX=$canvas.PickedCenterX;$settings.PriorityCenterY=$canvas.PickedCenterY
      if ($settings.PriorityDirection -in @('LeftToRight','RightToLeft')) {$settings.PriorityDirection='OutsideIn'}
      [IO.File]::WriteAllText($recalculateFull,(ConvertTo-Json -InputObject $settings -Compress))
      $dialog.DialogResult=[Windows.Forms.DialogResult]::Retry
      $dialog.Close()
    }
  })
  $bar.Controls.Add($pickCenterButton)
  $settingsButton=New-Object Windows.Forms.Button
  $settingsButton.Text='Ordering settings';$settingsButton.AutoSize=$true
  $settingsButton.Add_Click({
    $settingsDialog=New-Object Windows.Forms.Form
    $settingsDialog.Text='Priority arrangement settings'
    $settingsDialog.Size=New-Object Drawing.Size(570,740)
    $settingsDialog.StartPosition='CenterParent'
    $settingsDialog.FormBorderStyle='FixedDialog'
    $settingsDialog.MaximizeBox=$false;$settingsDialog.MinimizeBox=$false
    $layout=New-Object Windows.Forms.TableLayoutPanel
    $layout.Dock='Fill';$layout.AutoScroll=$true;$layout.ColumnCount=2
    [void]$layout.ColumnStyles.Add((New-Object Windows.Forms.ColumnStyle('Percent',55)))
    [void]$layout.ColumnStyles.Add((New-Object Windows.Forms.ColumnStyle('Percent',45)))
    $settingsDialog.Controls.Add($layout)
    $editors=@{}
    $definitions=@(
      @{Key='PriorityDirection';Label='Ordering method';Choices=@('LeftToRight','RightToLeft','Clockwise','Counterclockwise','OutsideIn','InsideOut')},
      @{Key='CircularCenter';Label='Reference center';Choices=@('Outline','Origin','Custom')},
      @{Key='PriorityCenterX';Label='Custom X (PCB units)';Min=-1000000000;Max=1000000000;Decimals=6},
      @{Key='PriorityCenterY';Label='Custom Y (PCB units)';Min=-1000000000;Max=1000000000;Decimals=6},
      @{Key='PriorityAngleConvention';Label='Angle convention';Choices=@('Clock','Cartesian')},
      @{Key='StartAngle';Label='Start angle (degrees)';Min=-360;Max=360;Decimals=4},
      @{Key='AngularStep';Label='Angular step (0 = none)';Min=0;Max=360;Decimals=4},
      @{Key='RadialRotation';Label='Radial sweep';Choices=@('Clockwise','Counterclockwise')},
      @{Key='RadialBands';Label='Legacy band count';Min=1;Max=100;Decimals=0},
      @{Key='RadialRingTolerance';Label='Ring tolerance (0 = off)';Min=0;Max=1000000000;Decimals=6},
      @{Key='RadialSpacing';Label='Fixed spacing (0 = off)';Min=0;Max=1000000000;Decimals=6},
      @{Key='PrioritySweep';Label='Directed sweep (360 = all)';Min=0;Max=360;Decimals=4},
      @{Key='ReferenceRadius';Label='Reference radius (-1 = all)';Min=-1;Max=1000000000;Decimals=6},
      @{Key='ReferenceRadiusTolerance';Label='Reference radius tolerance';Min=0;Max=1000000000;Decimals=6},
      @{Key='PriorityStart';Label='Starting priority';Min=0;Max=2147483647;Decimals=0},
      @{Key='PriorityIncrement';Label='Priority increment';Min=1;Max=2147483647;Decimals=0}
    )
    foreach ($definition in $definitions) {
      $key=$definition.Key
      $label=New-Object Windows.Forms.Label
      $label.Text=$definition.Label;$label.AutoSize=$true;$label.Margin=New-Object Windows.Forms.Padding(8,8,4,4)
      $value=$data.Settings.$key
      if ($definition.ContainsKey('Choices')) {
        $editor=New-Object Windows.Forms.ComboBox
        $editor.DropDownStyle='DropDownList'
        [void]$editor.Items.AddRange([object[]]$definition.Choices)
        $editor.SelectedItem=[string]$value
      } else {
        $editor=New-Object Windows.Forms.NumericUpDown
        $editor.DecimalPlaces=$definition.Decimals;$editor.Minimum=$definition.Min;$editor.Maximum=$definition.Max
        $editor.Value=[decimal]$value
      }
      if ($key -in @('PrioritySweep','ReferenceRadius','ReferenceRadiusTolerance') -and -not $rangeFilteringEnabled) {$editor.Enabled=$false}
      $editor.Dock='Fill';$editors[$key]=$editor
      [void]$layout.Controls.Add($label);[void]$layout.Controls.Add($editor)
    }
    $hint=New-Object Windows.Forms.Label
    $hint.Text='Use either fixed spacing or detected-ring tolerance. Range filtering applies only to existing pours. Sweep is measured in the selected direction from the start angle. Recalculation replaces manual edits.'
    $hint.AutoSize=$true;$hint.MaximumSize=New-Object Drawing.Size(470,0)
    [void]$layout.Controls.Add($hint);$layout.SetColumnSpan($hint,2)
    $ok=New-Object Windows.Forms.Button;$ok.Text='Recalculate';$ok.AutoSize=$true
    $ok.DialogResult=[Windows.Forms.DialogResult]::OK
    $cancel=New-Object Windows.Forms.Button;$cancel.Text='Cancel';$cancel.DialogResult=[Windows.Forms.DialogResult]::Cancel
    [void]$layout.Controls.Add($ok);[void]$layout.Controls.Add($cancel)
    $settingsDialog.AcceptButton=$ok;$settingsDialog.CancelButton=$cancel
    try {
      if ($settingsDialog.ShowDialog($dialog) -eq [Windows.Forms.DialogResult]::OK) {
        $settings=@{}
        foreach ($key in $editors.Keys) {
          $editor=$editors[$key]
          $settings[$key]=if ($editor -is [Windows.Forms.ComboBox]) {[string]$editor.SelectedItem} else {[double]$editor.Value}
        }
        if (($settings.PrioritySweep -lt 360 -or $settings.ReferenceRadius -ge 0) -and $settings.PriorityDirection -in @('LeftToRight','RightToLeft')) {
          [void][Windows.Forms.MessageBox]::Show($dialog,'Range filtering requires circular or radial ordering.','Invalid ordering mode')
          return
        }
        if ($settings.RadialSpacing -gt 0 -and $settings.RadialRingTolerance -gt 0) {
          [void][Windows.Forms.MessageBox]::Show($dialog,'Choose fixed spacing OR detected-ring tolerance.','Conflicting radial settings')
          return
        }
        if ([Windows.Forms.MessageBox]::Show($dialog,'Recalculate automatic priorities? Manual order changes will be discarded.','Confirm',[Windows.Forms.MessageBoxButtons]::YesNo) -ne [Windows.Forms.DialogResult]::Yes) {return}
        [IO.File]::WriteAllText($recalculateFull,(ConvertTo-Json -InputObject $settings -Compress))
        $dialog.DialogResult=[Windows.Forms.DialogResult]::Retry
        $dialog.Close()
      }
    } catch {[void][Windows.Forms.MessageBox]::Show($dialog,$_.Exception.Message,'Ordering settings failed')} finally {$settingsDialog.Dispose()}
  })
  $bar.Controls.Add($settingsButton)
  if ($AllowExport) {
    $approve=New-Object Windows.Forms.Button
    $approve.Text='Approve and export';$approve.AutoSize=$true
    $approve.Add_Click({
      try {
        $plan=@{SchemaVersion=2;GeometryFingerprint=$data.GeometryFingerprint;PourIds=@($arrangement.Items | ForEach-Object {[string]$_.Tag})}
        [IO.File]::WriteAllText($approvedFull,(ConvertTo-Json -InputObject $plan -Depth 4))
        $dialog.DialogResult=[Windows.Forms.DialogResult]::OK
        $dialog.Close()
      } catch {[void][Windows.Forms.MessageBox]::Show($dialog,$_.Exception.Message,'Approval failed')}
    })
    $bar.Controls.Add($approve)
  }
  $close=New-Object Windows.Forms.Button;$close.Text='Close';$close.AutoSize=$true
  $close.Add_Click({$dialog.Close()});$bar.Controls.Add($close)
  $dialog.Add_Shown({$canvas.FitBoard();$canvas.Focus()})
  try {return $dialog.ShowDialog($Owner)} finally {$dialog.Dispose()}
}

$run.Add_Click({
  if ($script:mergeActive) {return}
  $script:mergeActive=$true
  $run.Enabled=$false
  $progress.Value=0
  $runStatus.Text='Preparing...'
  # Preserve individual enabled states, including mode-dependent controls.
  $controlStates=@{}
  $optionsPath=$null
  $preferencesPath=$null
  $inspectorPath=$null
  $priorityPreviewPath=$null
  $approvedPath=$null
  $recalculatePath=$null
  try {
    foreach ($control in $form.Controls) {
      if ($control -eq $log -or $control -eq $progress -or $control -eq $runStatus -or $control -eq $run) {continue}
      $controlStates[$control]=$control.Enabled
      $control.Enabled=$false
    }
    # Capture mode before invoking the child; completion messaging must use
    # the same mode that was passed to the engine.
    $requestedAnalysis=$preview.Checked
    $analyzeOnly=$requestedAnalysis -or $priorityView.Checked
    if ($priorityView.Checked -and -not $seq.Checked) {throw 'Enable sequential priorities to open the priority viewer.'}
    if ($priorityView.Checked) {
      $priorityPreviewPath=Join-Path ([IO.Path]::GetTempPath()) ('diptrace-priority-'+[guid]::NewGuid().ToString('N')+'.json')
    }
    $update=$script:editingExisting
    $requiredFields=if ($update) {@('Target','Output')} else {@('Target','Source','Output')}
    foreach ($key in $requiredFields) { if ([string]::IsNullOrWhiteSpace($fields[$key].Text)) { throw "Select $key file first." } }
    if (Test-Path -LiteralPath $fields['Output'].Text) {throw 'Output already exists. Choose a new filename to avoid overwriting prior work.'}
    if ($update -and -not ($seq.Checked -or $auto.Checked)) {throw 'Enable sequential priority or automatic net assignment.'}
    $startMessage=if ($update) {'Starting existing pour update...'} else {'Starting merge...'}
    Add-LogLine $startMessage
    # Pass paths as separate arguments, not interpolated command text.
    # The engine is authoritative for file and geometry validation.
    $argsList=@('-NoProfile','-ExecutionPolicy','Bypass','-File',$merge,'-TargetPath',$fields['Target'].Text,'-OutputPath',$fields['Output'].Text)
    if ($update) {
      $argsList+='-UpdateExistingPours'
      if ($auto.Checked -and $replaceNets.Checked) {$argsList+='-ReplaceExistingNets'}
    } else {
      if ([IO.Path]::GetExtension($fields['Source'].Text) -ieq '.dxf') {
        $dxfOptions=Get-DxfImportOption $fields['Source'].Text
        if ($null -eq $dxfOptions) {return}
        if (-not ('DxfInspectorSession' -as [type])) {
          Add-Type -ReferencedAssemblies @('System.dll','System.Core.dll','System.Drawing.dll','System.Windows.Forms.dll') -TypeDefinition @'
using System;
using System.IO;
using System.Globalization;
using System.Collections.Generic;
using System.Collections.Concurrent;
using System.Threading;
using System.Threading.Tasks;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Windows.Forms;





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




/// <summary>Inspector state isolated from source files and UI controls.
/// All changes are transactional; callers serialize session operations.</summary>
public sealed class DxfInspectorSession {
    private readonly DxfPolylineReader.Contour[] source;
    private readonly double sagitta,tolerance,clearance;
    private readonly int budget,workers,unitCode;
    private readonly string sourceLayer;
    public readonly List<string> IgnoredAnnotations=new List<string>();
    private DxfContourAnalysis.Result[] current;
    private DxfContourRelationships.Finding[] relationships;
    public readonly double InchesPerUnit;

    public DxfInspectorSession(string path,string layer,int units,double sagittaInches,
        double repairInches,double clearanceInches,int maxVertices,int maxWorkers,CancellationToken token) {
        token.ThrowIfCancellationRequested();
        if(string.IsNullOrWhiteSpace(layer)) throw new ArgumentException("Select a layer.");
        if(maxWorkers<1||maxWorkers>16) throw new ArgumentOutOfRangeException("maxWorkers");
        int declared=DxfUnits.Read(path);
        InchesPerUnit=DxfUnits.InchesPerUnit(declared,units);
        unitCode=units==0?declared:units; sourceLayer=layer;
        source=DxfPolylineReader.Read(path,layer,IgnoredAnnotations);
        sagitta=sagittaInches/InchesPerUnit; tolerance=repairInches/InchesPerUnit;
        clearance=clearanceInches/InchesPerUnit; budget=maxVertices; workers=maxWorkers;
        Reset(token);
    }
    /// <summary>Return a defensive copy for display; no caller can mutate session geometry.</summary>
    public DxfContourAnalysis.Result GetContour(int index) {
        var r=current[index];
        return new DxfContourAnalysis.Result(r.Handle,r.Disposition,
            (DxfArcGeometry.Point[])r.Points.Clone(),new System.Collections.Generic.List<string>(r.Diagnostics));
    }
    public int Count { get { return current.Length; } }
    public bool AllowBoundaryIntersections { get; set; }
    public bool CanExport {
        get {
            if(current.Length==0) return false;
            foreach(var c in current) if(c.Disposition=="Rejected") return false;
            foreach(var r in relationships) if(r.Kind!="NearClearance"&&!(AllowBoundaryIntersections&&r.Kind=="BoundaryIntersection")) return false;
            return true;
        }
    }
    public DxfContourRelationships.Finding[] GetRelationships() {
        return (DxfContourRelationships.Finding[])relationships.Clone();
    }
    /// <summary>Write validated linearized contours to a new ASCII DXF.
    /// The original drawing and unrelated layers are never modified.</summary>
    public void Export(string path) {
        if(!CanExport) throw new InvalidOperationException("Unresolved geometry blocks export.");
        if(sourceLayer.IndexOfAny(new char[]{'\r','\n'})>=0) throw new InvalidOperationException("Invalid layer name.");
        var culture=System.Globalization.CultureInfo.InvariantCulture;
        path=System.IO.Path.GetFullPath(path);
        string temp=System.IO.Path.Combine(System.IO.Path.GetDirectoryName(path),".pour-"+Guid.NewGuid().ToString("N")+".tmp");
        bool created=false;
        try {
        using(var stream=new System.IO.FileStream(temp,System.IO.FileMode.CreateNew,System.IO.FileAccess.Write,System.IO.FileShare.None))
        using(var writer=new System.IO.StreamWriter(stream,new System.Text.UTF8Encoding(false))) {
            created=true;
            Action<int,string> pair=(code,value)=>{writer.WriteLine(code.ToString(culture));writer.WriteLine(value);};
            pair(0,"SECTION");pair(2,"HEADER");pair(9,"$ACADVER");pair(1,"AC1015");
            pair(9,"$INSUNITS");pair(70,unitCode.ToString(culture));pair(0,"ENDSEC");
            pair(0,"SECTION");pair(2,"ENTITIES");
            for(int i=0;i<current.Length;i++) {
                var c=current[i];
                pair(0,"LWPOLYLINE");pair(5,(i+256).ToString("X",culture));
                pair(100,"AcDbEntity");pair(8,sourceLayer);pair(100,"AcDbPolyline");
                pair(90,c.Points.Length.ToString(culture));pair(70,"1");
                foreach(var p in c.Points) {pair(10,p.X.ToString("R",culture));pair(20,p.Y.ToString("R",culture));}
            }
            pair(0,"ENDSEC");pair(0,"EOF");
        }
        var check=new DxfInspectorSession(temp,sourceLayer,unitCode,sagitta*InchesPerUnit,tolerance*InchesPerUnit,clearance*InchesPerUnit,budget,workers,CancellationToken.None);
        check.AllowBoundaryIntersections=AllowBoundaryIntersections;
        if(!check.CanExport||check.Count!=Count) throw new InvalidOperationException("Staged DXF failed validation.");
        for(int i=0;i<Count;i++) {
            var a=current[i].Points; var b=check.current[i].Points;
            if(a.Length!=b.Length) throw new InvalidOperationException("Staged DXF vertex count changed.");
            for(int j=0;j<a.Length;j++) if(a[j].X!=b[j].X||a[j].Y!=b[j].Y) throw new InvalidOperationException("Staged DXF coordinates changed.");
        }
        System.IO.File.Move(temp,path);
        } finally { if(created&&System.IO.File.Exists(temp)) System.IO.File.Delete(temp); }
    }
    private void Commit(DxfContourAnalysis.Result[] next,CancellationToken token) {
        token.ThrowIfCancellationRequested();
        var findings=DxfContourRelationships.Check(next,clearance);
        token.ThrowIfCancellationRequested();
        current=next; relationships=findings;
    }
    /// <summary>Restore normalized original contours without optional repairs.</summary>
    public void Reset(CancellationToken token) {
        Commit(DxfBatchAnalysis.Run(source,sagitta,tolerance,budget,false,workers,token),token);
    }
    /// <summary>Attempt every supported repair, then validate the entire layer.</summary>
    public void FixAll(CancellationToken token) {
        Commit(DxfBatchAnalysis.Run(source,sagitta,tolerance,budget,true,workers,token),token);
    }
    /// <summary>Repair one contour from its original source and recheck its neighbors.</summary>
    public void FixSelected(int index,CancellationToken token) {
        token.ThrowIfCancellationRequested();
        var next=(DxfContourAnalysis.Result[])current.Clone();
        next[index]=DxfContourAnalysis.Analyze(source[index],sagitta,tolerance,budget,true);
        Commit(next,token);
    }
}






/// <summary>Read-only contour canvas. All methods must run on the UI thread.
/// Original and current geometry share one viewport and physical scale.</summary>
public sealed class DxfInspectorView : Control {
    private DxfArcGeometry.Point[][] original = new DxfArcGeometry.Point[0][];
    private DxfContourAnalysis.Result[] current = new DxfContourAnalysis.Result[0];
    private double minX,minY,maxX,maxY;
    private int selected=-1;
    private double zoom=1,panX,panY;
    private Point dragStart;
    private bool dragging;
    private Point down;
    public event Action<int> ContourSelected;
    public void Fit() { zoom=1; panX=panY=0; Invalidate(); }
    protected override void OnMouseWheel(MouseEventArgs e) {
        base.OnMouseWheel(e);
        double next=Math.Max(0.25,Math.Min(64,zoom*Math.Pow(1.2,e.Delta/120.0)));
        double ratio=next/zoom;
        panX=e.X-ClientSize.Width/2.0-(e.X-ClientSize.Width/2.0-panX)*ratio;
        double anchor=ClientSize.Height/2.0-e.Y;
        panY=anchor-(anchor-panY)*ratio;
        zoom=next; Invalidate();
    }
    protected override void OnMouseDown(MouseEventArgs e) {
        base.OnMouseDown(e); Focus();
        if(e.Button==MouseButtons.Left||e.Button==MouseButtons.Middle) { dragging=true; down=dragStart=e.Location; Capture=true; }
    }
    protected override void OnMouseMove(MouseEventArgs e) {
        base.OnMouseMove(e);
        if(!dragging) return;
        panX+=e.X-dragStart.X; panY-=e.Y-dragStart.Y; dragStart=e.Location; Invalidate();
    }
    protected override void OnMouseUp(MouseEventArgs e) { base.OnMouseUp(e); bool click=dragging&&e.Button==MouseButtons.Left&&Math.Abs(e.X-down.X)<=3&&Math.Abs(e.Y-down.Y)<=3; dragging=false; Capture=false; if(click) Pick(e.Location); }
    protected override void OnMouseCaptureChanged(EventArgs e) { base.OnMouseCaptureChanged(e); if(!Capture) dragging=false; }
    private string mode="Overlay";
    public DxfInspectorView() {
        SetStyle(ControlStyles.Selectable,true); TabStop=true;
        DoubleBuffered=true;
        ResizeRedraw=true;
        BackColor=Color.FromArgb(24,35,44);
    }
    public void LoadOriginal(DxfInspectorSession session) {
        original=new DxfArcGeometry.Point[session.Count][];
        for(int i=0;i<original.Length;i++) original[i]=session.GetContour(i).Points;
        RefreshResults(session);
    }
    public void RefreshResults(DxfInspectorSession session) {
        if(session.Count!=original.Length) throw new ArgumentException("Contour count changed.");
        current=new DxfContourAnalysis.Result[session.Count];
        minX=minY=double.PositiveInfinity; maxX=maxY=double.NegativeInfinity;
        for(int i=0;i<current.Length;i++) {
            current[i]=session.GetContour(i);
            Include(original[i]); Include(current[i].Points);
        }
        Invalidate();
    }
    private void Include(DxfArcGeometry.Point[] points) {
        foreach(var p in points) {
            if(double.IsNaN(p.X)||double.IsInfinity(p.X)||double.IsNaN(p.Y)||double.IsInfinity(p.Y)) continue;
            minX=Math.Min(minX,p.X); minY=Math.Min(minY,p.Y);
            maxX=Math.Max(maxX,p.X); maxY=Math.Max(maxY,p.Y);
        }
    }
    public void SetView(string value,int index) {
        if(value!="Original"&&value!="Repaired"&&value!="Overlay") throw new ArgumentException("Unknown view.");
        mode=value; selected=index; Invalidate();
    }
    private void Pick(Point mouse) {
        if(current.Length==0||double.IsInfinity(minX)||ClientSize.Width<=24||ClientSize.Height<=24) return;
        double scale=zoom*Math.Min((ClientSize.Width-24)/Math.Max(maxX-minX,1e-12),(ClientSize.Height-24)/Math.Max(maxY-minY,1e-12));
        if(scale<=0||double.IsInfinity(scale)||double.IsNaN(scale)) return;
        double x=(mouse.X-ClientSize.Width/2.0-panX)/scale+minX+(maxX-minX)/2,y=(ClientSize.Height/2.0-panY-mouse.Y)/scale+minY+(maxY-minY)/2;
        int best=-1; double distance=6/scale;
        for(int i=0;i<current.Length;i++) {
            var p=mode=="Original"?original[i]:current[i].Points;
            for(int j=1;j<p.Length;j++) {
                double dx=p[j].X-p[j-1].X,dy=p[j].Y-p[j-1].Y;
                double len=dx*dx+dy*dy;
                double t=len==0?0:Math.Max(0,Math.Min(1,((x-p[j-1].X)*dx+(y-p[j-1].Y)*dy)/len));
                double a=x-p[j-1].X-t*dx,b=y-p[j-1].Y-t*dy;
                double d=Math.Sqrt(a*a+b*b);
                if(d<distance){distance=d;best=i;}
            }
        }
        if(best>=0&&ContourSelected!=null) ContourSelected(best);
    }
    protected override void OnPaint(PaintEventArgs e) {
        base.OnPaint(e);
        if(current.Length==0||double.IsInfinity(minX)||ClientSize.Width<=24||ClientSize.Height<=24) return;
        double w=Math.Max(maxX-minX,1e-12),h=Math.Max(maxY-minY,1e-12);
        double scale=zoom*Math.Min((ClientSize.Width-24)/w,(ClientSize.Height-24)/h);
        if(double.IsInfinity(scale)||double.IsNaN(scale)||scale<=0) return;
        e.Graphics.SmoothingMode=SmoothingMode.AntiAlias;
        for(int i=0;i<current.Length;i++) {
            var r=current[i];
            Color color=r.Disposition=="Rejected"?Color.Tomato:r.Disposition=="Repaired"?Color.DeepSkyBlue:Color.MediumSeaGreen;
            if(mode=="Original"||mode=="Overlay") Draw(e.Graphics,original[i],scale,mode=="Overlay"?Color.SlateGray:color,i==selected,false,mode=="Overlay");
            if(mode!="Original") Draw(e.Graphics,r.Points,scale,color,i==selected,r.Disposition!="Rejected",false);
        }
    }
    private void Draw(Graphics g,DxfArcGeometry.Point[] points,double scale,Color color,bool highlight,bool close,bool dashed) {
        if(points.Length<2) return;
        var screen=new PointF[points.Length];
        for(int i=0;i<points.Length;i++) {
            double x=ClientSize.Width/2.0+panX+(points[i].X-(minX+(maxX-minX)/2))*scale,y=ClientSize.Height/2.0-panY-(points[i].Y-(minY+(maxY-minY)/2))*scale;
            if(double.IsNaN(x)||double.IsInfinity(x)||double.IsNaN(y)||double.IsInfinity(y)) return;
            screen[i]=new PointF((float)x,(float)y);
        }
        using(var pen=new Pen(color,highlight?3f:1.4f)) {
            if(dashed) pen.DashStyle=DashStyle.Dash;
            if(close&&screen.Length>=3) g.DrawPolygon(pen,screen); else g.DrawLines(pen,screen);
        }
    }
}






/// <summary>Prototype modal inspector. Operations are serialized on the UI thread;
/// the session performs bulk geometry work using its bounded worker pool.</summary>
public sealed class DxfInspectorDialog : Form {
    private readonly DxfInspectorSession session;
    private readonly DxfInspectorView canvas=new DxfInspectorView();
    private readonly ListBox list=new ListBox();
    private readonly TextBox details=new TextBox();
    private readonly Label status=new Label();
    private readonly ComboBox mode=new ComboBox();
    private readonly Button export=new Button(), cancel=new Button();
    private CancellationTokenSource operation;
    private bool closePending;
    private readonly Button closeInspector=new Button();
    private readonly CheckBox allowOverlap=new CheckBox();
    private readonly Button selected=new Button(), all=new Button(), reset=new Button(), proceed=new Button();
    public DxfInspectorDialog(DxfInspectorSession value) {
        if(value==null) throw new ArgumentNullException("value");
        session=value;
        Text="DXF Geometry Inspector - development preview";
        Size=new Size(1200,800); MinimumSize=new Size(900,480);
        StartPosition=FormStartPosition.CenterParent;
        var toolbar=new FlowLayoutPanel { Dock=DockStyle.Top,Height=42,WrapContents=false };
        selected.Text="Fix Selected"; all.Text="Fix All"; reset.Text="Reset";
        proceed.Text="Continue"; proceed.AutoSize=true;
        selected.AutoSize=all.AutoSize=reset.AutoSize=true;
        mode.DropDownStyle=ComboBoxStyle.DropDownList;
        mode.Items.AddRange(new object[]{"Original","Repaired","Overlay"}); mode.SelectedIndex=2;
        var fit=new Button { Text="Fit",AutoSize=true };
        fit.Click+=(s,e)=>canvas.Fit();
        export.Text="Export repaired DXF"; export.AutoSize=true;
        export.Click+=(s,e)=>{using(var save=new SaveFileDialog { Filter="DXF drawing (*.dxf)|*.dxf", DefaultExt="dxf", AddExtension=true, OverwritePrompt=true }) { if(save.ShowDialog(this)==DialogResult.OK) Execute(()=>session.Export(save.FileName)); }};
        cancel.Text="Cancel operation"; cancel.AutoSize=true; cancel.Enabled=false;
        cancel.Click+=(s,e)=>{if(operation!=null) operation.Cancel();};
        closeInspector.Text="Close"; closeInspector.AutoSize=true;
        closeInspector.Click+=(s,e)=>{DialogResult=DialogResult.Cancel;Close();};
        allowOverlap.Text="Allow intersecting outlines"; allowOverlap.AutoSize=true;
        allowOverlap.CheckedChanged+=(s,e)=>{session.AllowBoundaryIntersections=allowOverlap.Checked;RefreshState();};
        toolbar.WrapContents=true; toolbar.Height=72;
        toolbar.Controls.AddRange(new Control[]{selected,all,reset,mode,fit,export,proceed,cancel,closeInspector,allowOverlap});
        FormClosing+=(s,e)=>{if(operation!=null){closePending=true;operation.Cancel();e.Cancel=true;}};
        var split=new SplitContainer { Dock=DockStyle.Fill,Orientation=Orientation.Vertical };
        canvas.Dock=DockStyle.Fill; split.Panel1.Controls.Add(canvas);
        Shown+=(s,e)=>{split.SplitterDistance=(int)(split.ClientSize.Width*0.72);};
        list.Dock=DockStyle.Top; list.Height=180;
        details.Dock=DockStyle.Fill; details.Multiline=true; details.ReadOnly=true; details.ScrollBars=ScrollBars.Vertical;
        split.Panel2.Controls.Add(details); split.Panel2.Controls.Add(list);
        status.Dock=DockStyle.Bottom; status.Height=28;
        Controls.Add(split); Controls.Add(toolbar); Controls.Add(status);
        canvas.LoadOriginal(session);
        canvas.ContourSelected+=i=>{if(operation==null&&i>=0&&i<list.Items.Count) list.SelectedIndex=i;};
        selected.Click+=(s,e)=>{int index=list.SelectedIndex; RunRepair(t=>session.FixSelected(index,t));};
        all.Click+=(s,e)=>RunRepair(t=>session.FixAll(t));
        reset.Click+=(s,e)=>RunRepair(t=>session.Reset(t));
        proceed.Click+=(s,e)=>{if(session.CanExport){DialogResult=DialogResult.OK;Close();}};
        list.SelectedIndexChanged+=(s,e)=>ShowSelection();
        mode.SelectedIndexChanged+=(s,e)=>ShowSelection();
        RefreshState();
    }
    private async void RunRepair(Action<CancellationToken> action) {
        if(operation!=null) return;
        operation=new CancellationTokenSource();
        var token=operation.Token;
        selected.Enabled=all.Enabled=reset.Enabled=export.Enabled=proceed.Enabled=list.Enabled=mode.Enabled=false;
        allowOverlap.Enabled=false; cancel.Enabled=true; UseWaitCursor=true; status.Text="Analyzing geometry...";
        int before=0; for(int i=0;i<session.Count;i++) if(session.GetContour(i).Disposition=="Rejected") before++;
        string outcome="";
        try {
            await System.Threading.Tasks.Task.Run(()=>action(token),token);
            int after=0; for(int i=0;i<session.Count;i++) if(session.GetContour(i).Disposition=="Rejected") after++;
            outcome=string.Format("Operation completed. Rejected before: {0}; after: {1}. {2}",before,after,after==before&&after>0?"No additional contours could be safely repaired. Inspect diagnostics.":"");
        } catch(OperationCanceledException) {
            outcome="Operation canceled.";
        } catch(Exception ex) {
            MessageBox.Show(this,ex.Message,"Geometry operation failed",MessageBoxButtons.OK,MessageBoxIcon.Error);
        } finally {
            operation.Dispose(); operation=null;
            allowOverlap.Enabled=true; cancel.Enabled=false; UseWaitCursor=false;
            all.Enabled=reset.Enabled=list.Enabled=mode.Enabled=true;
            if(closePending){DialogResult=DialogResult.Cancel;Close();}
            else { RefreshState();
            if(!string.IsNullOrEmpty(outcome)) MessageBox.Show(this,outcome,"Geometry repair result",MessageBoxButtons.OK,MessageBoxIcon.Information); }
        }
    }
    private void Execute(Action action) {
        UseWaitCursor=true;
        try { action(); RefreshState(); }
        catch(Exception ex) { MessageBox.Show(this,ex.Message,"Geometry operation failed",MessageBoxButtons.OK,MessageBoxIcon.Error); }
        finally { UseWaitCursor=false; }
    }
    private void RefreshState() {
        int previous=list.SelectedIndex,valid=0,repaired=0,rejected=0;
        var blocked=new System.Collections.Generic.HashSet<int>();
        int conflicts=0;
        foreach(var r in session.GetRelationships()) if(r.Kind!="NearClearance"&&!(session.AllowBoundaryIntersections&&r.Kind=="BoundaryIntersection")){blocked.Add(r.First);blocked.Add(r.Second);conflicts++;}
        list.BeginUpdate();
        try {
            list.Items.Clear();
            for(int i=0;i<session.Count;i++) {
                var c=session.GetContour(i);
                list.Items.Add(c.Handle+" - "+c.Disposition+(blocked.Contains(i)?" [CONFLICT]":""));
                if(c.Disposition=="Accepted") valid++; else if(c.Disposition=="Repaired") repaired++; else rejected++;
            }
            if(session.Count>0) list.SelectedIndex=Math.Max(0,Math.Min(previous,session.Count-1));
        } finally {list.EndUpdate();}
        canvas.RefreshResults(session);
        status.Text=string.Format("Valid: {0}   Repaired: {1}   Rejected: {2}   Blocking pairs: {3}   Layer: {4}",valid,repaired,rejected,conflicts,session.CanExport?(session.AllowBoundaryIntersections?"passed (overlap allowed)":"passed"):"blocked");
        proceed.Enabled=session.CanExport; export.Enabled=session.CanExport;
        ShowSelection();
    }
    private void ShowSelection() {
        int i=list.SelectedIndex;
        selected.Enabled=i>=0;
        canvas.SetView((string)mode.SelectedItem,i);
        if(i<0){details.Clear();return;}
        var c=session.GetContour(i);
        var lines=new System.Collections.Generic.List<string>();
        lines.Add("Handle: "+c.Handle); lines.Add("Status: "+c.Disposition); lines.Add("Vertices: "+c.Points.Length);
        if(c.Points.Length>1) { var a=c.Points[0]; var b=c.Points[c.Points.Length-1]; double dx=a.X-b.X,dy=a.Y-b.Y; double gap=Math.Sqrt(dx*dx+dy*dy)*session.InchesPerUnit; lines.Add(string.Format("First/last vertex distance: {0:G6} in ({1:G6} mil)",gap,gap*1000)); }
        lines.AddRange(c.Diagnostics);
        foreach(var r in session.GetRelationships())
            if(r.First==i||r.Second==i) lines.Add(r.Kind+" - contour indices "+r.First+", "+r.Second);
        lines.Add(""); lines.Add("Layer-wide outline conflicts (review before repour):");
        foreach(var r in session.GetRelationships()) if(r.Kind!="NearClearance") lines.Add(r.Kind+": "+session.GetContour(r.First).Handle+" / "+session.GetContour(r.Second).Handle);
        details.Lines=lines.ToArray();
    }
}

'@
        }
        $workers=[Math]::Max(1,[Math]::Min(16,[Math]::Floor([Environment]::ProcessorCount*0.75)))
        $session=New-Object DxfInspectorSession -ArgumentList $fields['Source'].Text,$dxfOptions.Layer,([int]$dxfOptions.Units),0.00005,0.00005,0.02,100000,([int]$workers),([Threading.CancellationToken]::None)
        foreach ($annotation in $session.IgnoredAnnotations) {Add-LogLine "DXF annotation ignored: $annotation"}
        $inspector=New-Object DxfInspectorDialog -ArgumentList $session
        try {if ($inspector.ShowDialog($form) -ne [Windows.Forms.DialogResult]::OK) {$runStatus.Text='Merge cancelled.'; Add-LogLine 'Geometry inspector closed; merge cancelled.'; return}} finally {$inspector.Dispose(); $form.Activate()}
        $inspectorPath=Join-Path ([IO.Path]::GetTempPath()) ('diptrace-inspector-'+[guid]::NewGuid().ToString('N')+'.dxf')
        $session.Export($inspectorPath)
        $argsList+=@('-SourcePath',$inspectorPath,'-SourceMode','Shapes','-DxfLayer',$dxfOptions.Layer,'-DxfSide',$dxfOptions.Side,'-DxfUnits','0','-DisableDxfRepair')
        if ($session.AllowBoundaryIntersections) {$argsList+='-AllowDxfBoundaryIntersections'; Add-LogLine 'WARNING: intersecting DXF outlines explicitly allowed; repour and run DRC.'}
        Add-LogLine 'Inspector geometry validated; merging staged repaired contours.'
      } else {
      $argsList+=@('-SourcePath',$fields['Source'].Text,'-SourceMode',$mode.SelectedItem.ToString())
      if ($layerOverride.Checked) {$argsList+=@('-TargetLayer',$layer.Value.ToString())}
      }
      # Serialize dimensions with invariant culture to match the engine parser.
      foreach ($key in $dimensions.Keys) {
        $value=[double]::Parse($dimensions[$key].Text,[Globalization.CultureInfo]::InvariantCulture)
        $argsList+=@("-$key",$value.ToString([Globalization.CultureInfo]::InvariantCulture))
      }
      # Offsets are additive in destination units in all alignment modes.
      $argsList+=@('-CoordinateAlignment',@('Preserve','Origins','Manual')[$alignment.SelectedIndex])
      foreach ($axis in @('X','Y')) {
        $v=[double]::Parse($offsetFields[$axis].Text,[Globalization.CultureInfo]::InvariantCulture)
        $argsList+=@("-Offset$axis",$v.ToString([Globalization.CultureInfo]::InvariantCulture))
      }
      $scaleValue=[double]::Parse($geometryScale.Text,[Globalization.CultureInfo]::InvariantCulture)
      if ($scaleValue -le 0 -or [double]::IsNaN($scaleValue) -or [double]::IsInfinity($scaleValue)) {throw 'Geometry scale must be finite and positive.'}
      $argsList+=@('-GeometryScale',$scaleValue.ToString([Globalization.CultureInfo]::InvariantCulture))
      if ($unsafe.Checked) {$argsList+='-AllowUnsafeAlignment'}
      if (-not $dup.Checked) {$argsList+=@('-DuplicateMode','Allow')}
      if ($convert.Checked) {$argsList+='-AllowUnitConversion'}
    }
    # Translate display selection indexes to the engine's stable enum values.
    if ($seq.Checked) {
      $dir=@('LeftToRight','RightToLeft','Clockwise','Counterclockwise','OutsideIn','InsideOut')[$direction.SelectedIndex]
      $argsList+=@('-SequentialPriority','-PriorityStart',$startPriority.Value.ToString([Globalization.CultureInfo]::InvariantCulture),'-PriorityDirection',$dir)
    } else {$argsList+='-DisableSequentialPriority'}
    if ($seq.Checked -and $direction.SelectedIndex -ge 2) {
      $centerMode=@('Outline','Origin')[$center.SelectedIndex]
      $argsList+=@('-CircularCenter',$centerMode,'-StartAngle',$angle.Value.ToString([Globalization.CultureInfo]::InvariantCulture),'-PriorityAngleConvention',$angleConvention.SelectedItem.ToString(),'-RadialRotation',$rotation.SelectedItem.ToString(),'-RadialBands',$bands.Value.ToString())
      if ($direction.SelectedIndex -ge 4 -and $observedRings.Checked) {$argsList+=@('-RadialRingTolerance',$ringTolerance.Value.ToString([Globalization.CultureInfo]::InvariantCulture))}
    }
    if ($auto.Checked) {
      $argsList+='-AutoAssignNet'
      # Analysis must not reserve the export's review CSV filename.
      if (-not $analyzeOnly) {$argsList+='-WriteReviewCsv'}
    } else {$argsList+='-DisableAutoAssignNet'}
    if ($analyzeOnly) {$argsList+='-AnalyzeOnly'}
    if ($priorityPreviewPath) {$argsList+=@('-PriorityPreviewPath',$priorityPreviewPath)}
    if ($verboseBox.Checked) {$argsList+='-Verbose'}
    if (-not $update -and $auto.Checked) {
      Add-LogLine 'Reading destination pads...'
      Update-LogView
      $optionsPath=Join-Path ([IO.Path]::GetTempPath()) ('diptrace-pad-options-'+[guid]::NewGuid().ToString('N')+'.json')
      & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $merge -ListPadOptions -TargetPath $fields['Target'].Text -PadOptionsPath $optionsPath
      if ($LASTEXITCODE -ne 0) {throw 'Could not read the pads in the destination PCB XML.'}
      $options=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($optionsPath)) -ErrorAction Stop
      if ($options) {
        $preferencesDialog=New-PadPreferenceDialog $form.Font $options
        try {
          if ($preferencesDialog.Form.ShowDialog($form) -ne [Windows.Forms.DialogResult]::OK) {
            $runStatus.Text='Merge cancelled.'
            Add-LogLine $runStatus.Text
            Update-LogView
            return
          }
          $selections=@(Get-PadPreferenceSelection $preferencesDialog)
        } finally {$preferencesDialog.Form.Dispose()}
        if ($selections.Count) {
          $preferencesPath=[IO.Path]::GetTempFileName()
          [IO.File]::WriteAllText($preferencesPath,(ConvertTo-Json -InputObject $selections -Compress))
          $argsList+=@('-PadPreferencesPath',$preferencesPath)
        }
      }
    }
    $runStatus.Text='Running...'
    $script:hasWarnings=$false
    $script:refreshTimer=[Diagnostics.Stopwatch]::StartNew()
    # A fresh process isolates XML allocations from the persistent GUI.
    & powershell.exe @argsList 2>&1 | ForEach-Object {
      $line=$_.ToString()
      Add-LogLine $line
      if ($line -match 'PROGRESS (\d+)/(\d+)') { $progress.Value=[int][Math]::Min(100,100*[double]$Matches[1]/[double]$Matches[2]) }
      if ($line -match 'WARNING|duplicates=[1-9]|invalid=[1-9]|unresolved=[1-9]|DRC REVIEW SUMMARY:\s*[1-9]') {$script:hasWarnings=$true}
      if ($script:refreshTimer.ElapsedMilliseconds -ge 100) {Update-LogView;$script:refreshTimer.Restart()}
    }
    # Capture immediately: later UI event processing must not replace this status.
    $mergeExitCode=$LASTEXITCODE
    Update-LogView
    if ($mergeExitCode -ne 0) { throw 'The operation failed. Review the log for details.' }
    $progress.Value=100
    if ($priorityPreviewPath) {
      $approvedPath=Join-Path ([IO.Path]::GetTempPath()) ('diptrace-approved-'+[guid]::NewGuid().ToString('N')+'.json')
      $recalculatePath=Join-Path ([IO.Path]::GetTempPath()) ('diptrace-center-'+[guid]::NewGuid().ToString('N')+'.json')
      do {
        $decision=Show-PriorityInspector -Path $priorityPreviewPath -Owner $form -ApprovedPath $approvedPath -RecalculatePath $recalculatePath -AllowExport:(-not $requestedAnalysis) -AllowRangeFiltering:$update
        if ($decision -eq [Windows.Forms.DialogResult]::Retry) {
          $newSettings=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($recalculatePath))
          $settingKeys=@('PriorityStart','PriorityIncrement','PriorityDirection','CircularCenter','PriorityCenterX','PriorityCenterY','StartAngle','PriorityAngleConvention','RadialRotation','RadialBands','RadialRingTolerance','RadialSpacing','AngularStep','PrioritySweep','ReferenceRadius','ReferenceRadiusTolerance')
          $newArgs=@()
          for ($argIndex=0;$argIndex -lt $argsList.Count;$argIndex++) {
            if ($argsList[$argIndex] -in @($settingKeys | ForEach-Object {"-$_"})) {$argIndex++;continue}
            $newArgs+=@($argsList[$argIndex])
          }
          $invariant=[Globalization.CultureInfo]::InvariantCulture
          foreach ($key in $settingKeys) {
            $value=$newSettings.$key
            if ($null -eq $value) {throw "Missing priority setting: $key"}
            $newArgs+=@("-$key",[Convert]::ToString($value,$invariant))
          }
          $argsList=$newArgs
          Remove-Item -LiteralPath $priorityPreviewPath -Force
          Remove-Item -LiteralPath $recalculatePath -Force
          $runStatus.Text='Recalculating priority arrangement...'
          Add-LogLine $runStatus.Text
          Update-LogView
          & powershell.exe @argsList 2>&1 | ForEach-Object {Add-LogLine $_.ToString()}
          $recalculateExit=$LASTEXITCODE
          Update-LogView
          if ($recalculateExit -ne 0) {throw 'Priority recalculation failed. Review the log.'}
        }
      } while ($decision -eq [Windows.Forms.DialogResult]::Retry)
      if ($decision -eq [Windows.Forms.DialogResult]::OK -and -not $requestedAnalysis) {
        # Reuse the exact same inputs and staged repaired DXF. Only the approved
        # priority order changes. The engine checks the candidate fingerprint.
        $exportArgs=@()
        for ($argIndex=0;$argIndex -lt $argsList.Count;$argIndex++) {
          if ($argsList[$argIndex] -eq '-PriorityPreviewPath') {$argIndex++;continue}
          if ($argsList[$argIndex] -eq '-AnalyzeOnly') {continue}
          $exportArgs+=@($argsList[$argIndex])
        }
        $exportArgs+=@('-PriorityArrangementPath',$approvedPath)
        if ($auto.Checked) {$exportArgs+='-WriteReviewCsv'}
        $runStatus.Text='Exporting approved arrangement...'
        Add-LogLine $runStatus.Text
        Update-LogView
        & powershell.exe @exportArgs 2>&1 | ForEach-Object {
          $line=$_.ToString()
          Add-LogLine $line
          if ($line -match 'WARNING|duplicates=[1-9]|invalid=[1-9]|unresolved=[1-9]') {$script:hasWarnings=$true}
          if ($script:refreshTimer.ElapsedMilliseconds -ge 100) {Update-LogView;$script:refreshTimer.Restart()}
        }
        $exportExitCode=$LASTEXITCODE
        if ($exportExitCode -ne 0) {throw 'Approved arrangement export failed. Review the log.'}
        $analyzeOnly=$false
      }
    }
    $message=if ($analyzeOnly) {'Analysis complete. No PCB exported.'}
    elseif ($update) {'Update complete. Open the new PCB XML in DipTrace, repour and run DRC.'}
    else {'Merge complete. Verify the new board in DipTrace and run DRC.'}
    $runStatus.Text=if ($script:hasWarnings) {'Completed with warnings. See the log.'} else {'Completed.'}
    Add-LogLine $message
    Update-LogView
  } catch {
    $runStatus.Text='Failed. See the log.'
    Add-LogLine "ERROR: $($_.Exception.Message)"
    Update-LogView
  }
  # Restore mode-dependent states on success, validation failure or child failure.
  finally {
    foreach ($tempPath in @($optionsPath,$preferencesPath,$inspectorPath,$priorityPreviewPath,$approvedPath,$recalculatePath)) {
      if ($tempPath) {Remove-Item -LiteralPath $tempPath -Force -ErrorAction SilentlyContinue}
    }
    foreach ($control in $controlStates.Keys) {
      $control.Enabled=$controlStates[$control]
    }
    $script:mergeActive=$false
    $run.Enabled=$true
  }
})
# The form owns its child controls; the explicitly created fonts are disposed
# separately after the modal window closes.
try { [void]$form.ShowDialog() } finally { $optionHelp.Dispose();$form.Dispose();$logFont.Dispose();$headingFont.Dispose();$formFont.Dispose() }

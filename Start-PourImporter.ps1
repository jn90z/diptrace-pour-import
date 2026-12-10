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
Add-FileRow 'Complete PCB layout XML (.dipxml)' 50 'Target' 'DipTrace XML (*.dipxml)|*.dipxml|XML (*.xml)|*.xml|All files (*.*)|*.*'
Add-FileRow 'Source pours, shapes or native DXF drawing' 113 'Source' 'Supported sources (*.dipxml;*.xml;*.dxf)|*.dipxml;*.xml;*.dxf|DXF drawings (*.dxf)|*.dxf|DipTrace XML (*.dipxml)|*.dipxml|All files (*.*)|*.*'
Add-FileRow 'New PCB XML output (.dipxml)' 176 'Output' 'DipTrace XML (*.dipxml)|*.dipxml|XML (*.xml)|*.xml'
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
$optionHelp.SetToolTip($angle,'Choose where a circular or radial sweep begins around its center.')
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
function Get-PadPreferenceSelections($Dialog) {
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
function Get-DxfImportOptions([string]$Path) {
  if (-not ('DxfLayerReader' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.IO;
using System.Collections.Generic;
using System.Globalization;

/// <summary>Discovers model-space entity layers without modifying the drawing.
/// This is a metadata reader, not a geometry converter.</summary>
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
    $units.SelectedIndex=0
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
    $ok.Enabled=$choice.SelectedIndex -ge 0
    $choice.Add_SelectedIndexChanged({$ok.Enabled=$choice.SelectedIndex -ge 0}.GetNewClosure())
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
  try {
    foreach ($control in $form.Controls) {
      if ($control -eq $log -or $control -eq $progress -or $control -eq $runStatus -or $control -eq $run) {continue}
      $controlStates[$control]=$control.Enabled
      $control.Enabled=$false
    }
    # Capture mode before invoking the child; completion messaging must use
    # the same mode that was passed to the engine.
    $analyzeOnly=$preview.Checked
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
        $dxfOptions=Get-DxfImportOptions $fields['Source'].Text
        if ($null -eq $dxfOptions) {return}
        $argsList+=@('-SourcePath',$fields['Source'].Text,'-SourceMode','Shapes','-DxfLayer',$dxfOptions.Layer,'-DxfSide',$dxfOptions.Side,'-DxfUnits',[string]$dxfOptions.Units)
        if (-not $dxfOptions.Repair) {$argsList+='-DisableDxfRepair'}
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
      $argsList+=@('-CircularCenter',$centerMode,'-StartAngle',([string]($angle.SelectedIndex*90)),'-RadialRotation',$rotation.SelectedItem.ToString(),'-RadialBands',$bands.Value.ToString())
    }
    if ($auto.Checked) {
      $argsList+='-AutoAssignNet'
      # Analysis must not reserve the export's review CSV filename.
      if (-not $analyzeOnly) {$argsList+='-WriteReviewCsv'}
    } else {$argsList+='-DisableAutoAssignNet'}
    if ($analyzeOnly) {$argsList+='-AnalyzeOnly'}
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
          $selections=@(Get-PadPreferenceSelections $preferencesDialog)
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
    foreach ($tempPath in @($optionsPath,$preferencesPath)) {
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

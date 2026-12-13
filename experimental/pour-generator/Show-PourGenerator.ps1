#requires -Version 5.1
function Show-PourGenerator {
    param([Windows.Forms.IWin32Window]$Owner,[string]$InitialTarget='', [switch]$SmokeTest)
    $root=$PSScriptRoot
    if(-not $root){throw 'Generator script directory unavailable'}
    $dialog=New-Object Windows.Forms.Form
    $dialog.Text='Experimental copper pour generator (DXF preview only)'
    $dialog.StartPosition='CenterParent'
    $dialog.ClientSize=New-Object Drawing.Size(780,700)
    $dialog.MinimumSize=New-Object Drawing.Size(796,739)
    $font=New-Object Drawing.Font('Segoe UI',9)
    $dialog.Font=$font
    $controls=@{}
    function Add-TextField($key,$caption,$x,$y,$w,$value){
        $label=New-Object Windows.Forms.Label
        $label.Text=$caption;$label.AutoSize=$true;$label.Location=New-Object Drawing.Point($x,$y)
        $dialog.Controls.Add($label)
        $box=New-Object Windows.Forms.TextBox
        $box.Text=$value;$box.Location=New-Object Drawing.Point($x,($y+21));$box.Width=$w
        $dialog.Controls.Add($box);$controls[$key]=$box
    }
    function Add-Button($caption,$x,$y,$w){
        $b=New-Object Windows.Forms.Button
        $b.Text=$caption;$b.Location=New-Object Drawing.Point($x,$y);$b.Size=New-Object Drawing.Size($w,29)
        $dialog.Controls.Add($b);return $b
    }
    Add-TextField Target 'Traces-only PCB XML' 16 12 640 $InitialTarget
    $browse=Add-Button 'Browse...' 665 31 95
    Add-TextField Output 'New results directory (must not exist)' 16 67 640 ''
    $folder=Add-Button 'Choose...' 665 86 95
    $strategy=New-Object Windows.Forms.ComboBox
    $strategy.DropDownStyle='DropDownList';$strategy.Location=New-Object Drawing.Point(16,150);$strategy.Width=340
    [void]$strategy.Items.AddRange(@('Compare all (recommended)','Automatic path-first','Local partition','Convex partition','Radial partition','Orthogonal baseline','Vector baseline'))
    $strategy.SelectedIndex=0;$dialog.Controls.Add($strategy)
    $side=New-Object Windows.Forms.ComboBox
    $side.DropDownStyle='DropDownList';$side.Location=New-Object Drawing.Point(370,150);$side.Width=100
    [void]$side.Items.AddRange(@('Top','Bottom'));$side.SelectedIndex=0;$dialog.Controls.Add($side)
    $units=New-Object Windows.Forms.ComboBox
    $units.DropDownStyle='DropDownList';$units.Location=New-Object Drawing.Point(484,150);$units.Width=180
    [void]$units.Items.AddRange(@('Inch defaults','Millimeter defaults'));$units.SelectedIndex=0;$dialog.Controls.Add($units)
    foreach($spec in @(@('Strategy',16),@('Copper side',370),@('Settings units',484))){
        $l=New-Object Windows.Forms.Label;$l.Text=$spec[0];$l.AutoSize=$true;$l.Location=New-Object Drawing.Point([int]$spec[1],129);$dialog.Controls.Add($l)
    }
    Add-TextField GridPitch 'Grid pitch' 16 190 110 '0.010'
    Add-TextField Clearance 'Copper clearance' 142 190 110 '0.020'
    Add-TextField BoardClearance 'Board clearance' 268 190 110 '0.040'
    Add-TextField ArcTolerance 'Arc tolerance' 394 190 110 '0.001'
    Add-TextField MinimumCopperWidth 'Min. width target' 520 190 110 '0.030'
    Add-TextField PreferredBoundaryStep 'Preferred edge' 646 190 114 '0.040'
    $keepout=New-Object Windows.Forms.CheckBox
    $keepout.Text='Interpret route keepouts as strokes (experimental)';$keepout.AutoSize=$true;$keepout.Location=New-Object Drawing.Point(16,247);$dialog.Controls.Add($keepout)
    $confirm=New-Object Windows.Forms.CheckBox
    $confirm.Text='I verified there are no unmodeled copper objects or exclusions.';$confirm.AutoSize=$true;$confirm.Location=New-Object Drawing.Point(16,274);$dialog.Controls.Add($confirm)
    $warning=New-Object Windows.Forms.Label
    $warning.Text='Preview only. Settings must match PCB XML units. Minimum neck and all-anchor retention are not fully verified. Repour and run DipTrace DRC before production.'
    $warning.Location=New-Object Drawing.Point(16,303);$warning.Size=New-Object Drawing.Size(744,43);$dialog.Controls.Add($warning)
    $run=Add-Button 'Run preview' 16 352 120
    $open=Add-Button 'Open results' 146 352 120
    $visual=Add-Button 'Open comparison' 276 352 140
    $open.Enabled=$false;$visual.Enabled=$false
    $status=New-Object Windows.Forms.Label
    $status.Text='Ready';$status.Location=New-Object Drawing.Point(430,358);$status.Size=New-Object Drawing.Size(330,25);$dialog.Controls.Add($status)
    $log=New-Object Windows.Forms.TextBox
    $log.Multiline=$true;$log.ReadOnly=$true;$log.ScrollBars='Both';$log.WordWrap=$false
    $log.Location=New-Object Drawing.Point(16,390);$log.Size=New-Object Drawing.Size(744,294)
    $log.Anchor='Top, Bottom, Left, Right';$dialog.Controls.Add($log)
    $state=@{Active=$false;Directory=''}
    if($InitialTarget -and (Test-Path -LiteralPath $InitialTarget -PathType Leaf)){
        $controls.Output.Text=Join-Path ([IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($InitialTarget))) (([IO.Path]::GetFileNameWithoutExtension($InitialTarget))+'_preview_'+(Get-Date -Format 'yyyyMMdd_HHmmss'))
    }
    $browse.Add_Click({
        $d=New-Object Windows.Forms.OpenFileDialog;$d.Filter='DipTrace XML (*.dipxml;*.xml)|*.dipxml;*.xml'
        try{if($d.ShowDialog($dialog) -eq 'OK'){
            $controls.Target.Text=$d.FileName
            $controls.Output.Text=Join-Path ([IO.Path]::GetDirectoryName($d.FileName)) (([IO.Path]::GetFileNameWithoutExtension($d.FileName))+'_preview_'+(Get-Date -Format 'yyyyMMdd_HHmmss'))
        }}finally{$d.Dispose()}
    })
    $folder.Add_Click({
        $d=New-Object Windows.Forms.FolderBrowserDialog
        try{if($d.ShowDialog($dialog) -eq 'OK'){$controls.Output.Text=Join-Path $d.SelectedPath ('PourPreview_'+(Get-Date -Format 'yyyyMMdd_HHmmss'))}}finally{$d.Dispose()}
    })
    $units.Add_SelectedIndexChanged({
        $values=if($units.SelectedIndex -eq 0){@('0.010','0.020','0.040','0.001','0.030','0.040')}else{@('0.254','0.508','1.016','0.0254','0.762','1.016')}
        $i=0;foreach($key in @('GridPitch','Clearance','BoardClearance','ArcTolerance','MinimumCopperWidth','PreferredBoundaryStep')){$controls[$key].Text=$values[$i];$i++}
    })
    $open.Add_Click({if(Test-Path -LiteralPath $state.Directory){Invoke-Item -LiteralPath $state.Directory}})
    $visual.Add_Click({$p=Join-Path $state.Directory 'path-first-comparison.svg';if(Test-Path -LiteralPath $p){Invoke-Item -LiteralPath $p}})
    $dialog.Add_FormClosing({param($sender,$e) if($state.Active){$e.Cancel=$true}})
    $run.Add_Click({
        if($state.Active){return}
        try{
            if(-not $confirm.Checked){throw 'Confirm the geometry verification checkbox first.'}
            if(-not (Test-Path -LiteralPath $controls.Target.Text -PathType Leaf)){throw 'Choose a valid PCB XML file.'}
            if([string]::IsNullOrWhiteSpace($controls.Output.Text)){throw 'Choose a new results directory.'}
            $dir=[IO.Path]::GetFullPath($controls.Output.Text)
            if(Test-Path -LiteralPath $dir){throw 'The results directory already exists; choose a fresh name.'}
            $culture=[Globalization.CultureInfo]::InvariantCulture
            $argsList=@('-NoProfile','-ExecutionPolicy','Bypass','-File')
            $benchmark=$strategy.SelectedIndex -eq 0
            $scriptPath=Join-Path $root $(if($benchmark){'Compare-PathFirstBoard.ps1'}else{'Generate-DipTracePours.ps1'})
            if(-not (Test-Path -LiteralPath $scriptPath)){throw 'Generator files missing; extract the complete branch archive.'}
            $argsList+=@($scriptPath,'-TargetPath',[IO.Path]::GetFullPath($controls.Target.Text),'-Side',[string]$side.SelectedItem)
            foreach($key in @('GridPitch','Clearance','BoardClearance','ArcTolerance','MinimumCopperWidth','PreferredBoundaryStep')){
                $v=[double]::Parse($controls[$key].Text,$culture)
                if([double]::IsNaN($v) -or [double]::IsInfinity($v) -or $v -le 0){throw "Invalid $key"}
                $argsList+=@("-$key",$v.ToString($culture))
            }
            $argsList+='-ConfirmNoUnmodeledCopperOrExclusions'
            if($keepout.Checked){$argsList+='-RouteKeepoutsAsStrokes'}
            if($benchmark){$argsList+=@('-OutputDirectory',$dir)}
            else{
                [void](New-Item -ItemType Directory -Path $dir)
                $argsList+=@('-OutputPath',(Join-Path $dir 'preview.dxf'))
                $flag=@('','-PathFirstAuto','-PathFirstLocal','-PathFirstConvex','-PathFirstRadial','','-VectorPreview')[$strategy.SelectedIndex]
                if($flag){$argsList+=$flag}
            }
            $state.Active=$true;$state.Directory=$dir;$run.Enabled=$false;$browse.Enabled=$false;$folder.Enabled=$false
            $open.Enabled=$false;$visual.Enabled=$false;$status.Text='Running preview...';$log.Clear()
            $dialog.Refresh()
            & powershell.exe @argsList 2>&1 | ForEach-Object {
                $log.AppendText($_.ToString()+[Environment]::NewLine)
                [Windows.Forms.Application]::DoEvents()
            }
            $exit=$LASTEXITCODE
            if(Test-Path -LiteralPath $dir){[IO.File]::WriteAllText((Join-Path $dir 'gui.log'),$log.Text)}
            if($exit -ne 0){throw "Generator exited with code $exit. Review diagnostics."}
            if($benchmark){
                $csv=Import-Csv -LiteralPath (Join-Path $dir 'benchmark.csv')
                $good=@($csv | Where-Object {$_.Success -eq 'True'})
                $status.Text=if($good.Count -eq 0){'All strategies rejected'}elseif($good.Count -lt $csv.Count){'Completed with rejected strategies'}else{'Comparison completed'}
            }else{$status.Text='Preview completed'}
        }catch{
            $status.Text='Failed / rejected'
            $log.AppendText("ERROR: "+$_.Exception.Message+[Environment]::NewLine)
        }finally{
            $state.Active=$false;$run.Enabled=$true;$browse.Enabled=$true;$folder.Enabled=$true
            $open.Enabled=($state.Directory -ne '' -and (Test-Path -LiteralPath $state.Directory))
            $visual.Enabled=($open.Enabled -and (Test-Path -LiteralPath (Join-Path $state.Directory 'path-first-comparison.svg')))
        }
    })
    try{
        if($SmokeTest){if($strategy.Items.Count -ne 7 -or $controls.Count -ne 8){throw 'Generator controls missing'};return}
        [void]$dialog.ShowDialog($Owner)
    }finally{$dialog.Dispose();$font.Dispose()}
}

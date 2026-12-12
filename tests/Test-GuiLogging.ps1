<#
.SYNOPSIS
Exercise the production buffered RichTextBox logging functions on Windows.
#>
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Windows.Forms,System.Drawing
$path=Join-Path (Split-Path $PSScriptRoot -Parent) 'Start-PourImporter.ps1'
$tokens=$null; $errors=$null
$ast=[System.Management.Automation.Language.Parser]::ParseFile($path,[ref]$tokens,[ref]$errors)
if ($errors.Count) {throw ($errors | Out-String)}
foreach ($name in @('Add-LogLine','Flush-LogLines','Update-LogView')) {
    $fn=@($ast.FindAll({param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $name},$true))
    if ($fn.Count -ne 1) {throw "Missing or duplicate logging function: $name"}
    . ([scriptblock]::Create($fn[0].Extent.Text))
}
$script:pendingLogLines=New-Object 'System.Collections.Generic.List[object]'
$log=New-Object Windows.Forms.RichTextBox
try {
    $log.ForeColor=[Drawing.Color]::Gainsboro
    $lines=@('plain first','plain second','WARNING test','ERROR test','SUCCESS test','PROGRESS 1/2','plain last')
    foreach ($line in $lines) {Add-LogLine $line}
    if ($log.TextLength -ne 0 -or $script:pendingLogLines.Count -ne $lines.Count) {throw 'Messages not queued'}
    Flush-LogLines
    if ($script:pendingLogLines.Count) {throw 'Queue not emptied'}
    $expected=($lines -join "`n")+"`n"
    if (($log.Text -replace "`r",'') -cne $expected) {throw 'Message ordering or contents changed'}
    $colors=@([Drawing.Color]::Gainsboro,[Drawing.Color]::Gainsboro,[Drawing.Color]::FromArgb(255,218,85),[Drawing.Color]::FromArgb(255,85,85),[Drawing.Color]::FromArgb(80,232,120),[Drawing.Color]::FromArgb(100,181,246),[Drawing.Color]::Gainsboro)
    for ($i=0;$i -lt $lines.Count;$i++) {
        $offset=$log.Text.IndexOf($lines[$i],[StringComparison]::Ordinal)
        $log.Select($offset,1)
        if ($log.SelectionColor.ToArgb() -ne $colors[$i].ToArgb()) {throw "Incorrect color at line $i"}
    }
    Flush-LogLines
    if (($log.Text -replace "`r",'') -cne $expected) {throw 'Empty flush changed output'}
    $log.Clear()
    for ($batch=0;$batch -lt 5;$batch++) {
        for ($i=0;$i -lt 256;$i++) {Add-LogLine (("row {0}/{1} " -f $batch,$i)+('x'*1000))}
        Flush-LogLines
    }
    Add-LogLine 'SUCCESS final sentinel'
    Update-LogView
    if ($log.TextLength -gt 1000000 -or !$log.Text.TrimEnd().EndsWith('SUCCESS final sentinel') -or $script:pendingLogLines.Count) {throw 'Retention or final flush failed'}
    Write-Host 'PASS: production GUI log buffering, order, colors and retention'
} finally {$log.Dispose()}

#requires -Version 5.1
$ErrorActionPreference='Stop'
if (-not ('CopperPourGeneration.TraceInventory' -as [type])) {
    # Compile both together so internal helpers are visible.
    $code = (Get-Content (Join-Path $PSScriptRoot 'Territory.cs') -Raw) + "`n" + ((Get-Content (Join-Path $PSScriptRoot 'TraceInventory.cs') -Raw) -replace '(?m)^using .*;\r?\n','')
    # Put all using directives before namespace declarations.
    Add-Type -TypeDefinition ("using System.Collections.Generic; using System.Globalization; using System.Xml;`n" + $code) -ReferencedAssemblies @('System.dll','System.Xml.dll')
}
$path=[IO.Path]::GetTempFileName()
function Assert-True($condition,[string]$message) { if (-not $condition) { throw $message } }
try {
    $fixture='<Source Type="DipTrace-PCB" Units="inch"><Board><Nets><Net Id="1"><Traces><Trace><Points><Point X="0" Y="0"/><Point X="1" Y="0" Lay="0" Width="0.1"/><Point X="1" Y="1" Lay="1" Width="0.2"/><Point X="2" Y="1" Lay="0" Width="0.3"/></Points></Trace></Traces></Net></Nets></Board></Source>'
    [IO.File]::WriteAllText($path,$fixture)
    $before=(Get-FileHash -LiteralPath $path).Hash
    $seeds=[CopperPourGeneration.TraceInventory]::Read($path,'0',0.0001,$null)
    Assert-True ($seeds.Length -eq 2) 'Layer filtering failed'
    Assert-True ($seeds[0].Width -eq 0.1 -and $seeds[1].Width -eq 0.3) 'Destination width failed'
    Assert-True ($seeds[1].AX -eq 1 -and $seeds[1].AY -eq 1) 'Layer transition failed'
    Assert-True ((Get-FileHash -LiteralPath $path).Hash -eq $before) 'Input changed'
    foreach($bad in @($fixture.Replace('Width="0.1"','Width="NaN"'),$fixture.Replace('Width="0.1"','Width="0.1" Jumper="1"'),$fixture.Replace('Width="0.3"','Width="0.3" Arc="Y"'))) {
        [IO.File]::WriteAllText($path,$bad)
        $rejected=$false
        try { [void][CopperPourGeneration.TraceInventory]::Read($path,'0',0.0001,$null) } catch { $rejected=$true }
        Assert-True $rejected 'Invalid geometry accepted'
    }
    Write-Host 'Trace inventory regression passed'
} finally { Remove-Item -LiteralPath $path -Force }

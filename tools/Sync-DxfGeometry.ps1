<#
.SYNOPSIS
Synchronize the canonical DXF geometry into both self-contained runtime scripts.
.DESCRIPTION
Check mode does not modify any file. Write mode updates only the shared C#
class region, retaining the GUI and CLI-specific wrappers and imports.
#>
param([switch]$Write)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
$utf8=New-Object System.Text.UTF8Encoding($false)
$canonical=[IO.File]::ReadAllText((Join-Path $root 'src/Dxf/DxfGeometry.cs')).Replace("`r`n","`n")
$anchor='/// <summary>Reads selected model-space LWPOLYLINE'
$start=$canonical.IndexOf($anchor,[StringComparison]::Ordinal)
if ($start -lt 0) {throw 'Canonical geometry start missing'}
$common=$canonical.Substring($start).TrimEnd()
if ([regex]::Matches($common,'(?m)^public (?:static |sealed )*class ').Count -ne 13) {throw 'Unexpected canonical shared class count'}
$targets=@(
    @{File='Start-PourImporter.ps1';End='/// <summary>Inspector state isolated from source files'},
    @{File='Merge-DipTracePours.ps1';End='/// <summary>Native DXF preflight'}
)
foreach ($target in $targets) {
    $path=Join-Path $root $target.File
    $original=[IO.File]::ReadAllText($path)
    $source=$original.Replace("`r`n","`n")
    $first=$source.IndexOf($anchor,[StringComparison]::Ordinal)
    $last=$source.IndexOf($target.End,[StringComparison]::Ordinal)
    if ($first -lt 0 -or $last -le $first) {throw "Shared source boundaries missing: $path"}
    if ($source.LastIndexOf($anchor,[StringComparison]::Ordinal) -ne $first) {throw "Ambiguous shared source: $path"}
    $current=$source.Substring($first,$last-$first).TrimEnd()
    if ($current -cne $common) {
        if (!$Write) {throw "Embedded DXF source drift: $($target.File). Run tools/Sync-DxfGeometry.ps1 -Write."}
        $next=$source.Substring(0,$first)+$common+"`n`n"+$source.Substring($last)
        if ($original.Contains("`r`n")) {$next=$next.Replace("`n","`r`n")}
        [IO.File]::WriteAllText($path,$next,$utf8)
        Write-Host "Synchronized $($target.File)"
    } else {Write-Host "Shared source verified: $($target.File)"}
}

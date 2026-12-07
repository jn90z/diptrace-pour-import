#requires -Version 5.1
<#
.SYNOPSIS
    Build and verify a Windows DipTrace plugin ZIP and SHA-256 file.
.PARAMETER OutputDirectory
    Destination for the verified package.
.PARAMETER RestoreSource
    Optional NuGet source for an offline or mirrored build.
#>
[CmdletBinding()]
param(
    [string]$OutputDirectory = (Join-Path $PSScriptRoot 'dist'),
    [string]$RestoreSource
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$repo = Split-Path -Parent $PSScriptRoot
$project = Join-Path $PSScriptRoot 'CopperPourImporter.csproj'
$build = @('build', $project, '--configuration', 'Release')
if ($RestoreSource) { $build += @('--source', $RestoreSource) }
& dotnet @build
if ($LASTEXITCODE -ne 0) { throw 'Plugin build failed.' }

$exe = Join-Path $PSScriptRoot 'bin/Release/net48/CopperPourImporter.exe'
$version = [Reflection.AssemblyName]::GetAssemblyName($exe).Version.ToString()
$files = [ordered]@{
    'CopperPourImporter.exe' = $exe
    'settings.xml' = (Join-Path $PSScriptRoot 'settings.xml')
    'Start-PourImporter.ps1' = (Join-Path $repo 'Start-PourImporter.ps1')
    'Merge-DipTracePours.ps1' = (Join-Path $repo 'Merge-DipTracePours.ps1')
    'README.md' = (Join-Path $PSScriptRoot 'README.md')
    'LICENSE' = (Join-Path $repo 'LICENSE')
    'NOTICE.md' = (Join-Path $repo 'NOTICE.md')
}
[void](New-Item -ItemType Directory -Path $OutputDirectory -Force)
$OutputDirectory = (Resolve-Path -LiteralPath $OutputDirectory).ProviderPath
$archiveName = "DipTrace-CopperPourImporter-Plugin-v$version.zip"
$archive = Join-Path $OutputDirectory $archiveName
$temporary = Join-Path ([IO.Path]::GetTempPath()) ('pour-plugin-build-' + [guid]::NewGuid().ToString('N'))
Add-Type -AssemblyName System.IO.Compression
[void](New-Item -ItemType Directory -Path $temporary)
try {
    $package = Join-Path $temporary $archiveName
    $stream = [IO.File]::Open($package, [IO.FileMode]::CreateNew)
    try {
        $zip = [IO.Compression.ZipArchive]::new($stream, [IO.Compression.ZipArchiveMode]::Create)
        try {
            foreach ($file in $files.GetEnumerator()) {
                $entry = $zip.CreateEntry('CopperPourImporter/' + $file.Key)
                $entryStream = $entry.Open()
                try {
                    $inputStream = [IO.File]::OpenRead($file.Value)
                    try { $inputStream.CopyTo($entryStream) } finally { $inputStream.Dispose() }
                } finally { $entryStream.Dispose() }
            }
        } finally { $zip.Dispose() }
    } finally { $stream.Dispose() }
    $verify = Join-Path $temporary 'verify'
    Expand-Archive -LiteralPath $package -DestinationPath $verify
    $unpacked = Join-Path $verify 'CopperPourImporter'
    $actual = @(Get-ChildItem -LiteralPath $unpacked -Force)
    if ($actual.Count -ne $files.Count) { throw 'Unexpected plugin archive contents.' }
    foreach ($file in $files.GetEnumerator()) {
        $expectedHash = (Get-FileHash -LiteralPath $file.Value).Hash
        $archiveHash = (Get-FileHash -LiteralPath (Join-Path $unpacked $file.Key)).Hash
        if ($expectedHash -ne $archiveHash) { throw "Package mismatch for $($file.Key)." }
    }
    $checksum = (Get-FileHash -LiteralPath $package -Algorithm SHA256).Hash.ToLowerInvariant()
    "$checksum  $archiveName" | Set-Content -LiteralPath "$package.sha256" -Encoding Ascii
    Copy-Item -LiteralPath $package, "$package.sha256" -Destination $OutputDirectory -Force
    Write-Host "Verified plugin package $archive"
} finally {
    if (Test-Path -LiteralPath $temporary) { Remove-Item -LiteralPath $temporary -Recurse -Force }
}

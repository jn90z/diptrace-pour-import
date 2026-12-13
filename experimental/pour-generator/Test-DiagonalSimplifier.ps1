#requires -Version 5.1
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. (Join-Path $PSScriptRoot 'Invoke-NativePourPreview.ps1')
Initialize-NativePourEngine
# CCW ring with outward steps along the ascending right boundary.
$xy=[double[]]@(0,0,8,0,8,2,6,2,6,4,4,4,4,6,2,6,2,8,0,8)
$c=[CopperPourGeneration.CopperContour]::new('1',$xy,$false)
$before=[CopperPourGeneration.BoundaryQuality]::Measure(@($c),1)
$after=[CopperPourGeneration.DiagonalSimplifier]::Simplify($c,2,2)
$q=[CopperPourGeneration.BoundaryQuality]::Measure(@($after),1)
if($q.VertexCount -ge $before.VertexCount -or $q.Area -ge $before.Area -or $q.Area -le 0){throw 'Expected subtractive simplification'}
$path=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString()+'.dxf')
try{
    $rejected=$false
    try{[CopperPourGeneration.PreviewDxf]::WriteContours($path,@($after),4,'TOP')}catch{$rejected=$true}
    if(-not $rejected -or (Test-Path -LiteralPath $path)){throw 'Default exporter accepted a diagonal'}
    [CopperPourGeneration.PreviewDxf]::WriteVectorPreview($path,@($after),4,'TOP')
    if(-not (Test-Path -LiteralPath $path)){throw 'Vector export missing'}
    Write-Host ("Vertices: {0} -> {1}; area: {2} -> {3}" -f $before.VertexCount,$q.VertexCount,$before.Area,$q.Area)
}finally{if(Test-Path -LiteralPath $path){Remove-Item -LiteralPath $path -Force}}

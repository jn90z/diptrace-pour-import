#requires -Version 5.1
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. (Join-Path $PSScriptRoot 'Invoke-NativePourPreview.ps1')
Initialize-NativePourEngine
$straight=[CopperPourGeneration.SeparatorPoint[]]@([CopperPourGeneration.SeparatorPoint]::new(5,0),[CopperPourGeneration.SeparatorPoint]::new(5,10))
$faces=[CopperPourGeneration.SharedSeparator]::Build($straight,'1','2',0,0,10,10,1)
$q=[CopperPourGeneration.BoundaryQuality]::Measure($faces,0.5)
if($faces.Length -ne 2 -or $q.VertexCount -ne 8 -or [Math]::Abs($q.Area-90) -gt 1e-8){throw 'Straight paired faces failed'}
if($faces[0].Net -ne '1' -or $faces[1].Net -ne '2'){throw 'Wrong face ownership'}
$left=[CopperPourGeneration.PolygonPadSeed]::new('1','left',$faces[0].XY)
$right=[CopperPourGeneration.PolygonPadSeed]::new('2','right',$faces[1].XY)
if([Math]::Abs($left.Distance(5,5)-0.5) -gt 1e-8 -or [Math]::Abs($right.Distance(5,5)-0.5) -gt 1e-8){throw 'Incorrect facing clearance'}
$angled=[CopperPourGeneration.SeparatorPoint[]]@(
    [CopperPourGeneration.SeparatorPoint]::new(4,0)
    [CopperPourGeneration.SeparatorPoint]::new(4,3)
    [CopperPourGeneration.SeparatorPoint]::new(6,5)
    [CopperPourGeneration.SeparatorPoint]::new(6,10))
$pair=[CopperPourGeneration.SharedSeparator]::Build($angled,'1','2',0,0,10,10,1)
$quality=[CopperPourGeneration.BoundaryQuality]::Measure($pair,0.5)
if($quality.VertexCount -ne 12 -or $quality.Area -ge 90 -or $quality.Area -le 85){throw 'Unexpected angled pair geometry'}
$rejected=$false
try{[void][CopperPourGeneration.SharedSeparator]::Build($straight,'1','2',0,0,10,10,12)}catch{$rejected=$true}
if(-not $rejected){throw 'Oversized gap accepted'}
$path=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString()+'.dxf')
try{
    [CopperPourGeneration.PreviewDxf]::WriteVectorPreview($path,$pair,4,'TOP')
    if(-not (Test-Path -LiteralPath $path)){throw 'Missing shared pair DXF'}
    Write-Host ("Shared separator: straight {0} vertices, angled {1} vertices; angled area {2}" -f $q.VertexCount,$quality.VertexCount,$quality.Area)
}finally{if(Test-Path -LiteralPath $path){Remove-Item -LiteralPath $path -Force}}

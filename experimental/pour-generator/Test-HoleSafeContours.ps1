#requires -Version 5.1
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$code=foreach($file in @('Territory.cs','PadSeed.cs','BoardDomain.cs','CellAllocation.cs','OrthogonalUnion.cs','HoleSafeContours.cs','PreviewDxf.cs')) {
    (Get-Content -LiteralPath (Join-Path $PSScriptRoot $file) -Raw) -replace '(?m)^using .*;\r?\n',''
}
Add-Type -TypeDefinition ("using System; using System.Collections.Generic; using System.Linq; using System.IO; using System.Text; using System.Globalization;`n"+($code -join "`n")) -ReferencedAssemblies @('System.dll','System.Core.dll')
function Rect($net,$l,$b,$r,$t) { [CopperPourGeneration.CopperRectangle]::new($net,$l,$b,$r,$t) }
$rects=[CopperPourGeneration.CopperRectangle[]]@(
    (Rect '1' 0 0 5 1)
    (Rect '1' 0 4 5 5)
    (Rect '1' 0 1 1 4)
    (Rect '1' 4 1 5 4)
    (Rect '2' 7 0 9 1)
    (Rect '2' 7 1 8 3)
)
$contours=[CopperPourGeneration.HoleSafeContours]::Build($rects,0,0,1)
if($contours.Length -ne 5 -or @($contours | Where-Object IsHole).Count -ne 0) {throw 'Hole-safe decomposition failed'}
$area=0.0
foreach($r in $contours) {
    $a=0.0
    for($i=0;$i -lt $r.XY.Length;$i+=2) {
        $j=($i+2)%$r.XY.Length
        $a+=$r.XY[$i]*$r.XY[$j+1]-$r.XY[$j]*$r.XY[$i+1]
    }
    $area+=$a/2
    if($r.Net -eq '1') {
        $p=[CopperPourGeneration.PolygonPadSeed]::new('1','test',$r.XY)
        if($p.Distance(2.5,2.5) -le 0) {throw 'Hole filled'}
    }
}
if($area -ne 20) {throw 'Area not preserved'}
$path=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString()+'.dxf')
try {
    [CopperPourGeneration.PreviewDxf]::WriteContours($path,$contours,1,'TOP')
    $lines=Get-Content -LiteralPath $path
    $counts=@()
    for($i=0;$i -lt $lines.Count;$i+=2) {
        if($lines[$i] -eq '90') {$counts+= [int]$lines[$i+1]}
    }
    if($counts.Count -ne 5 -or 6 -notin $counts) {throw 'Continuous contour not exported'}
} finally {if(Test-Path -LiteralPath $path){Remove-Item -LiteralPath $path -Force}}
Write-Host 'Hole-safe contour and DXF regression passed'

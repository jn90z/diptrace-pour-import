#requires -Version 5.1
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$code=foreach($file in @('Territory.cs','PadSeed.cs','BoardDomain.cs','CellAllocation.cs','OrthogonalUnion.cs')) {
    (Get-Content -LiteralPath (Join-Path $PSScriptRoot $file) -Raw) -replace '(?m)^using .*;\r?\n',''
}
Add-Type -TypeDefinition ("using System; using System.Collections.Generic; using System.Linq;`n"+($code -join "`n")) -ReferencedAssemblies @('System.dll','System.Core.dll')
function Rect($net,$l,$b,$r,$t) { [CopperPourGeneration.CopperRectangle]::new($net,$l,$b,$r,$t) }
function Merge-Rings($rects) { [CopperPourGeneration.OrthogonalUnion]::Merge([CopperPourGeneration.CopperRectangle[]]$rects,0,0,1) }
function Area($ring) {
    $a=0.0
    for($i=0;$i -lt $ring.XY.Length;$i+=2) {
        $j=($i+2)%$ring.XY.Length
        $a+=$ring.XY[$i]*$ring.XY[$j+1]-$ring.XY[$j]*$ring.XY[$i+1]
    }
    return ($a/2)
}
$rings=@(Merge-Rings @((Rect '1' 0 0 2 1),(Rect '1' 0 1 1 3)))
if($rings.Count -ne 1 -or $rings[0].XY.Length -ne 12 -or (Area $rings[0]) -ne 4) {throw 'L-shaped union failed'}
$rings=@(Merge-Rings @((Rect '1' 0 0 5 1),(Rect '1' 0 4 5 5),(Rect '1' 0 1 1 4),(Rect '1' 4 1 5 4)))
if($rings.Count -ne 2 -or @($rings | Where-Object IsHole).Count -ne 1) {throw 'Hole preservation failed'}
$total=0.0
foreach($r in $rings){$total+=Area $r}
if($total -ne 16) {throw 'Hole area mismatch'}
$rings=@(Merge-Rings @((Rect '1' 0 0 1 1),(Rect '1' 3 0 4 1),(Rect '2' 5 0 6 1)))
if($rings.Count -ne 3) {throw 'Disconnected regions or nets merged'}
foreach($bad in @(
    ,@((Rect '1' 0 0 1 1),(Rect '1' 1 1 2 2))
    ,@((Rect '1' 0 0 2 2),(Rect '2' 1 1 3 3))
    ,@((Rect '1' 0.5 0 1 1))
)) {
    $rejected=$false
    try {[void](Merge-Rings $bad)} catch {$rejected=$true}
    if(-not $rejected){throw 'Invalid topology or grid accepted'}
}
Write-Host 'Orthogonal union regression passed'

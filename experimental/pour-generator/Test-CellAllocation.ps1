#requires -Version 5.1
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
if (-not ('CopperPourGeneration.CellAllocation' -as [type])) {
    $code=foreach($file in @('Territory.cs','PadSeed.cs','BoardDomain.cs','CellAllocation.cs')) {
        (Get-Content -LiteralPath (Join-Path $PSScriptRoot $file) -Raw) -replace '(?m)^using .*;\r?\n',''
    }
    Add-Type -TypeDefinition ("using System; using System.Collections.Generic;`n"+($code -join "`n"))
}
$hole=[CopperPourGeneration.PadSeed]::new('excluded','hole',5,2,2,2,0,1)
$board=[CopperPourGeneration.BoardDomain]::new([double[]]@(0,0,10,0,10,8,6,8,6,6,4,6,4,8,0,8),[CopperPourGeneration.PadSeed[]]@($hole),0)
if ($board.Allows(5,7,0.1,0.1,0)) {throw 'Notch containment failed'}
if ($board.Allows(5,2,0.1,0.1,0)) {throw 'Hole exclusion failed'}
if ($board.Allows(0.2,4,0.1,0.1,0.2)) {throw 'Cell footprint clearance failed'}
if (-not $board.Allows(2,4,0.1,0.1,0.2)) {throw 'Interior rejected'}
$traces=[CopperPourGeneration.TraceSeed[]]@(
    [CopperPourGeneration.TraceSeed]::new('A',2,1,2,5,0.3),
    [CopperPourGeneration.TraceSeed]::new('B',8,1,8,5,0.3))
$pads=[CopperPourGeneration.PadSeed[]]@()
$rects=[CopperPourGeneration.CellAllocation]::Generate($board,$traces,$pads,0,0,40,32,0.25,0.5,0.2,0.2)
if (@($rects | Where-Object Net -eq 'A').Count -eq 0 -or @($rects | Where-Object Net -eq 'B').Count -eq 0) {throw 'Missing territory'}
foreach($a in $rects) {
    for($x=$a.Left+0.125;$x -lt $a.Right;$x+=0.25) {
        for($y=$a.Bottom+0.125;$y -lt $a.Top;$y+=0.25) {
            if (-not $board.Allows($x,$y,0.2,0.2,(0.25/[Math]::Sqrt(2)))) {throw 'Allocated forbidden cell'}
        }
    }
    foreach($b in $rects) {
        if($a.Net -eq $b.Net) {continue}
        $dx=[Math]::Max(0,[Math]::Max($a.Left-$b.Right,$b.Left-$a.Right))
        $dy=[Math]::Max(0,[Math]::Max($a.Bottom-$b.Top,$b.Bottom-$a.Top))
        if ([Math]::Sqrt($dx*$dx+$dy*$dy) -lt 0.5-1e-9) {throw 'Foreign rectangle clearance failed'}
    }
}
Write-Host "Board domain and allocation regression passed; rectangles=$($rects.Count)"

#requires -Version 5.1
$ErrorActionPreference='Stop'
$code=foreach($file in @('Territory.cs','PadSeed.cs','BoardDomain.cs','CellAllocation.cs','OrthogonalUnion.cs','HoleSafeContours.cs','PreviewDxf.cs')) {
    (Get-Content -LiteralPath (Join-Path $PSScriptRoot $file) -Raw) -replace '(?m)^using .*;\r?\n',''
}
Add-Type -TypeDefinition ("using System; using System.Collections.Generic; using System.IO; using System.Text; using System.Globalization; using System.Linq;`n"+($code -join "`n")) -ReferencedAssemblies @('System.dll','System.Core.dll')
$path=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString()+'.dxf')
try {
    $rects=[CopperPourGeneration.CopperRectangle[]]@([CopperPourGeneration.CopperRectangle]::new('17',0,0,2,1),[CopperPourGeneration.CopperRectangle]::new('18',3,0,5,1))
    [CopperPourGeneration.PreviewDxf]::Write($path,$rects,1,'TOP')
    $lines=Get-Content -LiteralPath $path
    if ($lines.Count % 2 -ne 0 -or $lines[-1] -ne 'EOF') {throw 'Invalid DXF pairs'}
    $entities=0
    for($i=0;$i -lt $lines.Count;$i+=2) {
        if ($lines[$i] -eq '0' -and $lines[$i+1] -eq 'LWPOLYLINE') {
            $entities++
            $j=$i+2;$closed=$false;$vertices=0
            while ($j -lt $lines.Count -and $lines[$j] -ne '0') {
                if ($lines[$j] -eq '70' -and $lines[$j+1] -eq '1') {$closed=$true}
                if ($lines[$j] -eq '10') {$vertices++}
                $j+=2
            }
            if (-not $closed -or $vertices -ne 4) {throw 'Invalid rectangle contour'}
        }
    }
    if ($entities -ne 2 -or 'PREVIEW_TOP_NET17' -notin $lines -or 'PREVIEW_TOP_NET18' -notin $lines) {throw 'Entity or net layer missing'}
    $hash=(Get-FileHash -LiteralPath $path).Hash
    $rejected=$false
    try {[CopperPourGeneration.PreviewDxf]::Write($path,$rects,1,'TOP')} catch {$rejected=$true}
    if (-not $rejected -or (Get-FileHash -LiteralPath $path).Hash -ne $hash) {throw 'Overwrite protection failed'}
    Write-Host 'Native DXF preview regression passed'
} finally {if(Test-Path -LiteralPath $path){Remove-Item -LiteralPath $path -Force}}

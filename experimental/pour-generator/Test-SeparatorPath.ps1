#requires -Version 5.1
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. (Join-Path $PSScriptRoot 'Invoke-NativePourPreview.ps1')
Initialize-NativePourEngine
$a=[CopperPourGeneration.SeparatorPoint]::new(5,0)
$b=[CopperPourGeneration.SeparatorPoint]::new(5,10)
$traces=[CopperPourGeneration.TraceSeed[]]@(
    [CopperPourGeneration.TraceSeed]::new('1',0,0,0,10,0.4)
    [CopperPourGeneration.TraceSeed]::new('2',10,0,10,10,0.4))
$pads=[CopperPourGeneration.PadSeed[]]@()
$empty=[CopperPourGeneration.PadSeed[]]@()
$hole=[CopperPourGeneration.PadSeed[]]@([CopperPourGeneration.PadSeed]::new('excluded','h',5,5,2,2,0,1))
$straight=[CopperPourGeneration.SeparatorCorridor]::Find($a,$b,0.5,0,9.5,10,1,$traces,$pads,$empty,1,0.2,4,2,2)
if($straight.Length -ne 2){throw 'Expected direct unobstructed separator'}
if([CopperPourGeneration.SeparatorClearance]::Clears($a,$b,$traces,$pads,$hole,1,0.2)){throw 'Direct path crosses obstacle'}
$detour=[CopperPourGeneration.SeparatorCorridor]::Find($a,$b,0.5,0,9.5,10,1,$traces,$pads,$hole,1,0.2,4,2,2)
if($detour.Length -lt 3 -or $detour.Length -gt 6){throw 'Expected simple obstacle detour'}
for($i=1;$i -lt $detour.Length;$i++){
    if(-not [CopperPourGeneration.SeparatorClearance]::Clears($detour[$i-1],$detour[$i],$traces,$pads,$hole,1,0.2)){throw 'Illegal separator segment'}
}
$wall=[CopperPourGeneration.PadSeed[]]@([CopperPourGeneration.PadSeed]::new('excluded','wall',5,5,12,2,0))
$blocked=[CopperPourGeneration.SeparatorCorridor]::Find($a,$b,0.5,0,9.5,10,1,$traces,$pads,$wall,1,0.2,4,2,2)
if($blocked.Length -ne 0){throw 'Blocked corridor must fail closed'}
Write-Host ("Separator regression: straight {0} vertices; detour {1}; blocked {2}" -f $straight.Length,$detour.Length,$blocked.Length)
foreach($p in $detour){Write-Host ("Waypoint {0}, {1}" -f $p.X,$p.Y)}

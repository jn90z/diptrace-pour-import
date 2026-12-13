#requires -Version 5.1
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. (Join-Path $PSScriptRoot 'Invoke-NativePourPreview.ps1')
Initialize-NativePourEngine
$regions=[CopperPourGeneration.CopperRectangle[]]@(
    [CopperPourGeneration.CopperRectangle]::new('1',0,0,4,10)
    [CopperPourGeneration.CopperRectangle]::new('2',5,0,10,4)
    [CopperPourGeneration.CopperRectangle]::new('3',5,5,10,10))
$neighbors=[CopperPourGeneration.NetAdjacency]::Discover($regions,0,0,10,10,1,1)
if($neighbors.Length -ne 3){throw 'Expected three candidate net pairs'}
$ab=$neighbors[0];$ac=$neighbors[1];$bc=$neighbors[2]
if($ab.NetA -ne '1' -or $ab.NetB -ne '2' -or $ab.HorizontalWitnesses -ne 4 -or $ab.VerticalWitnesses -ne 0){throw 'Incorrect first corridor'}
if($ac.NetA -ne '1' -or $ac.NetB -ne '3' -or $ac.HorizontalWitnesses -ne 5){throw 'Incorrect second corridor'}
if($bc.NetA -ne '2' -or $bc.NetB -ne '3' -or $bc.VerticalWitnesses -ne 5){throw 'Incorrect third corridor'}
if($ab.Left -ne 4 -or $ab.Right -ne 5 -or $ab.Bottom -ne 0 -or $ab.Top -ne 4){throw 'Incorrect corridor envelope'}
$none=[CopperPourGeneration.NetAdjacency]::Discover($regions,0,0,10,10,1,0)
if($none.Length -ne 0){throw 'Channel threshold ignored'}
$intervening=[CopperPourGeneration.CopperRectangle[]]@(
    [CopperPourGeneration.CopperRectangle]::new('1',0,0,2,4)
    [CopperPourGeneration.CopperRectangle]::new('2',3,0,5,4)
    [CopperPourGeneration.CopperRectangle]::new('3',6,0,8,4))
$pairs=[CopperPourGeneration.NetAdjacency]::Discover($intervening,0,0,8,4,1,10)
if($pairs.Length -ne 2 -or @($pairs | Where-Object {$_.NetA -eq '1' -and $_.NetB -eq '3'}).Count){throw 'Intervening net ignored'}
Write-Host 'Net adjacency regression passed: three-way neighborhood and intervening net'

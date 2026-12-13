#requires -Version 5.1
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. (Join-Path $PSScriptRoot 'Invoke-NativePourPreview.ps1')
Initialize-NativePourEngine
$regions=[CopperPourGeneration.CopperRectangle[]]@(
    [CopperPourGeneration.CopperRectangle]::new('1',0,0,4,10)
    [CopperPourGeneration.CopperRectangle]::new('2',5,0,10,4)
    [CopperPourGeneration.CopperRectangle]::new('3',5,5,10,10))
$n=[CopperPourGeneration.NetAdjacency]::Discover($regions,0,0,10,10,1,1)
$p=[CopperPourGeneration.ThreeNetJunction]::Plan($n,'1',0,0,10,10,0.01)
if($null -eq $p -or $p.LeftNet -ne '1' -or $p.LowerNet -ne '2' -or $p.UpperNet -ne '3'){throw 'Incorrect junction ownership'}
if($p.Junction.X -ne 4.5 -or $p.Junction.Y -ne 4.5 -or $p.Bottom.Y -ne 0 -or $p.Top.Y -ne 10 -or $p.Right.X -ne 10){throw 'Incorrect junction endpoints'}
if($null -ne [CopperPourGeneration.ThreeNetJunction]::Plan($n,'2',0,0,10,10,0.01)){throw 'Unverified orientation accepted'}
Write-Host 'Three-net junction: (4.5,4.5), three boundary endpoints, explicit side ownership'

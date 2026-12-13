#requires -Version 5.1
$ErrorActionPreference = 'Stop'
if (-not ('CopperPourGeneration.Territory' -as [type])) {
    Add-Type -Path (Join-Path $PSScriptRoot 'Territory.cs')
}
$a = [CopperPourGeneration.TraceSeed]::new('A',0,0,10,0,2)
$b = [CopperPourGeneration.TraceSeed]::new('B',0,6,10,6,2)
$seeds = [CopperPourGeneration.TraceSeed[]]@($a,$b)
if ($a.Distance(5,3) -ne 2) { throw 'Physical width distance failed' }
if ([CopperPourGeneration.Territory]::Nearest($seeds,5,1,0.00001) -ne 'A') { throw 'Net A failed' }
if ([CopperPourGeneration.Territory]::Nearest($seeds,5,5,0.00001) -ne 'B') { throw 'Net B failed' }
if ($null -ne [CopperPourGeneration.Territory]::Nearest($seeds,5,3,0.00001)) { throw 'Tie rejection failed' }
Write-Host 'Territory smoke tests passed'

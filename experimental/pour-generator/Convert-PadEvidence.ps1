#requires -Version 5.1
function Convert-PadEvidenceToSeed {
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Evidence,
          [Parameter(Mandatory)][string]$Layer,
          [Parameter(Mandatory)][string[]]$ExpectedPadKeys)
    $result=New-Object 'System.Collections.Generic.List[CopperPourGeneration.PadSeed]'
    $seen=@{}
    foreach($key in $ExpectedPadKeys) {
        if($seen.ContainsKey($key)) {throw "Duplicate expected pad key: $key"}
        $seen[$key]=$true
        if(-not $Evidence.ContainsKey($key)) {throw "Missing pad evidence: $key"}
        $p=$Evidence[$key]
        if($Layer -notin $p.Layers) {throw "Pad layer mismatch: $key"}
        $s=$p.Surface
        if($null -eq $s -or $s.Shape -notin @('Rectangle','Ellipse','Obround') -or $s.CoverageTemplate.HasTerminals) {
            throw "Unsupported pad surface: $key"
        }
        $radius=0.0
        switch ($s.Shape) {
            'Rectangle' {
                if($s.Stack.HasAttribute('Corner')) {
                    $radius=[Math]::Min($s.W,$s.H)*[double]::Parse($s.Stack.GetAttribute('Corner'),[Globalization.CultureInfo]::InvariantCulture)/100
                }
            }
            'Ellipse' {
                if($s.W -ne $s.H) {throw "Noncircular ellipse unsupported: $key"}
                $radius=$s.W/2
            }
            'Obround' {$radius=[Math]::Min($s.W,$s.H)/2}
        }
        $result.Add([CopperPourGeneration.PadSeed]::new(
            [string]$p.Net,[string]$key,($p.X+$s.DeltaX),($p.Y+$s.DeltaY),$s.W,$s.H,$s.Angle,$radius))
    }
    foreach($key in $Evidence.Keys) {
        if($Layer -in $Evidence[$key].Layers -and -not $seen.ContainsKey($key)) {
            throw "Unexpected eligible pad: $key"
        }
    }
    return ,$result.ToArray()
}

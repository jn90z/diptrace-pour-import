#requires -Version 5.1
function Get-NativePadNumber($Node,[string]$Name,[double]$Default=0,[switch]$Required) {
    if (-not $Node.HasAttribute($Name)) {
        if ($Required) {throw "Missing pad attribute: $Name"}
        return $Default
    }
    $v=[double]::Parse($Node.GetAttribute($Name),[Globalization.CultureInfo]::InvariantCulture)
    if ([double]::IsNaN($v) -or [double]::IsInfinity($v)) {throw "Nonfinite pad attribute: $Name"}
    return $v
}
function Convert-NativePadPart($Pad,$Node,[bool]$Main,[string]$Key) {
    $s=$Pad.Surface
    $mirror=if ($s.MirrorX) {-1.0} else {1.0}
    $a=[double]$s.Angle
    $ca=[Math]::Cos($a);$sa=[Math]::Sin($a)
    $dx=if ($Main) {Get-NativePadNumber $Node 'XOff'} else {Get-NativePadNumber $Node 'X'}
    $dy=if ($Main) {Get-NativePadNumber $Node 'YOff'} else {Get-NativePadNumber $Node 'Y'}
    $localAngle=if ($Main) {0.0} else {Get-NativePadNumber $Node 'Angle'}
    $x=$Pad.X+$mirror*$dx*$ca-$dy*$sa
    $y=$Pad.Y+$mirror*$dx*$sa+$dy*$ca
    $angle=$a+$mirror*$localAngle
    $shape=switch ($Node.GetAttribute('Shape')) {
        '0' {'Ellipse'} '1' {'Obround'} '2' {'Rectangle'} '3' {'Polygon'}
        default {$Node.GetAttribute('Shape')}
    }
    if ($shape -eq 'Polygon') {
        $ring=New-Object 'System.Collections.Generic.List[double]'
        $lc=[Math]::Cos($localAngle);$ls=[Math]::Sin($localAngle)
        foreach ($point in $Node.SelectNodes('./Points/Point')) {
            if ($point.GetAttribute('Arc') -eq 'Y') {throw "Curved pad polygon unsupported: $Key"}
            $px=Get-NativePadNumber $point 'X' -Required
            $py=Get-NativePadNumber $point 'Y' -Required
            $u=$mirror*($px*$lc-$py*$ls);$v=$px*$ls+$py*$lc
            $ring.Add($x+$u*$ca-$v*$sa)
            $ring.Add($y+$u*$sa+$v*$ca)
        }
        if ($ring.Count -ge 8 -and $ring[0] -eq $ring[$ring.Count-2] -and $ring[1] -eq $ring[$ring.Count-1]) {
            $ring.RemoveRange($ring.Count-2,2)
        }
        return [CopperPourGeneration.PolygonPadSeed]::new([string]$Pad.Net,$Key,$ring.ToArray())
    }
    $w=Get-NativePadNumber $Node 'Width' -Required
    $h=Get-NativePadNumber $Node 'Height' -Required
    $radius=0.0
    switch ($shape) {
        'Rectangle' {$radius=[Math]::Min($w,$h)*(Get-NativePadNumber $Node 'Corner')/100}
        'Ellipse' {if ($w -ne $h) {throw "Noncircular ellipse unsupported: $Key"};$radius=$w/2}
        'Obround' {$radius=[Math]::Min($w,$h)/2}
        default {throw "Unsupported pad surface $shape : $Key"}
    }
    return [CopperPourGeneration.PadSeed]::new([string]$Pad.Net,$Key,$x,$y,$w,$h,$angle,$radius)
}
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
        if($null -eq $s -or $null -eq $s.Stack) {throw "Missing pad surface: $key"}
        $result.Add((Convert-NativePadPart $p $s.Stack $true $key))
        if($s.CoverageTemplate.HasTerminals) {
            $nodes=@($s.CoverageTemplate.StyleNode.SelectNodes('./Terminals/* | ./MainStack/Terminals/*'))
            if ($nodes.Count -lt 1) {throw "Missing terminal surfaces: $key"}
            $i=0
            foreach($node in $nodes) {
                if ($node.LocalName -ne 'Terminal') {throw "Unsupported terminal element: $key"}
                $i++
                $result.Add((Convert-NativePadPart $p $node $false ($key+'/terminal/'+$i)))
            }
        }
    }
    foreach($key in $Evidence.Keys) {
        if($Layer -in $Evidence[$key].Layers -and -not $seen.ContainsKey($key)) {
            throw "Unexpected eligible pad: $key"
        }
    }
    return ,$result.ToArray()
}

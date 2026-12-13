#requires -Version 5.1
function Convert-RouteKeepoutsToSeed {
    [CmdletBinding()]
    param([Parameter(Mandatory)][xml]$Document,[Parameter(Mandatory)][string]$Layer,
          [Parameter(Mandatory)][double]$ArcTolerance)
    if($ArcTolerance -le 0 -or [double]::IsNaN($ArcTolerance) -or [double]::IsInfinity($ArcTolerance)){throw 'Invalid keepout tolerance'}
    $result=New-Object 'System.Collections.Generic.List[CopperPourGeneration.PadSeed]'
    $culture=[Globalization.CultureInfo]::InvariantCulture
    foreach($s in $Document.SelectNodes('/Source/Board/Shapes/Shape[contains(@Layer,"Keepout")]')){
        if($s.GetAttribute('Layer') -ne 'Route Keepout'){throw 'Unsupported keepout category'}
        if($s.GetAttribute('AllLayers') -ne 'Y'){
            if(-not $s.HasAttribute('LayId')){throw 'Missing keepout layer'}
            if($s.GetAttribute('LayId') -ne $Layer){continue}
        }
        $type=$s.GetAttribute('Type')
        $points=@($s.SelectNodes('./Points/Point'))
        $xy=New-Object 'System.Collections.Generic.List[double]'
        foreach($p in $points){
            foreach($axis in @('X','Y')){
                if(-not $p.HasAttribute($axis)){throw 'Missing keepout coordinate'}
                $v=[double]::Parse($p.GetAttribute($axis),$culture)
                if([double]::IsNaN($v) -or [double]::IsInfinity($v)){throw 'Invalid keepout coordinate'}
                $xy.Add($v)
            }
        }
        if(-not $s.HasAttribute('LineWidth')){throw 'Missing keepout stroke width'}
        $w=[double]::Parse($s.GetAttribute('LineWidth'),$culture)
        if($w -lt 0 -or [double]::IsNaN($w) -or [double]::IsInfinity($w)){throw 'Invalid keepout width'}
        $d=$w+2*$ArcTolerance
        if($type -eq 'Arc'){
            if($xy.Count -ne 6){throw 'Expected three-point keepout arc'}
            $coords=[CopperPourGeneration.ArcGeometry]::SubdivideArc($xy[0],$xy[1],$xy[2],$xy[3],$xy[4],$xy[5],$ArcTolerance)
        }elseif($type -eq 'Polyline'){
            if($xy.Count -lt 2){throw 'Empty keepout polyline'}
            $coords=$xy.ToArray()
        }else{throw "Unsupported route keepout type: $type"}
        # Singleton polyline records are treated as point obstacles.
        if($coords.Length -eq 2){$coords=[double[]]@($coords[0],$coords[1],$coords[0],$coords[1])}
        for($i=2;$i -lt $coords.Length;$i+=2){
            $ax=$coords[$i-2];$ay=$coords[$i-1];$bx=$coords[$i];$by=$coords[$i+1]
            $dx=$bx-$ax;$dy=$by-$ay
            $len=[Math]::Sqrt($dx*$dx+$dy*$dy)
            $angle=[Math]::Atan2($dy,$dx)
            $key='route-keepout:'+$s.GetAttribute('Id')+':'+$i
            $result.Add([CopperPourGeneration.PadSeed]::new('excluded',$key,(($ax+$bx)/2),(($ay+$by)/2),($len+$d),$d,$angle,($d/2)))
        }
    }
    return ,$result.ToArray()
}

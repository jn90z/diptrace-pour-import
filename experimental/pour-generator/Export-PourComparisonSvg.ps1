#requires -Version 5.1
function Export-PourComparisonSvg {
    param([Parameter(Mandatory)][string]$OrthogonalPath,[Parameter(Mandatory)][string]$VectorPath,[Parameter(Mandatory)][string]$OutputPath)
    $culture=[Globalization.CultureInfo]::InvariantCulture
    function Read-PreviewPolygons($Path){
        $lines=[IO.File]::ReadAllLines($Path)
        $polygons=New-Object System.Collections.ArrayList
        $current=$null;$x=$null
        for($i=0;$i+1 -lt $lines.Length;$i+=2){
            $code=$lines[$i].Trim();$value=$lines[$i+1].Trim()
            if($code -eq '0'){
                if($null -ne $current){
                    if($current.Points.Count -lt 3){throw 'Invalid DXF polygon'}
                    [void]$polygons.Add($current)
                }
                $current=$null;$x=$null
                if($value -eq 'LWPOLYLINE'){$current=@{Layer='';Points=(New-Object System.Collections.ArrayList)}}
            }elseif($null -ne $current){
                switch($code){
                    '8' {$current.Layer=$value}
                    '10' {$x=[double]::Parse($value,$culture)}
                    '20' {
                        if($null -eq $x){throw 'Missing DXF X coordinate'}
                        [void]$current.Points.Add(@($x,[double]::Parse($value,$culture)))
                        $x=$null
                    }
                }
            }
        }
        return ,$polygons.ToArray()
    }
    $a=Read-PreviewPolygons $OrthogonalPath
    $b=Read-PreviewPolygons $VectorPath
    if(-not $a.Count -or -not $b.Count){throw 'No polygons to compare'}
    $minX=[double]::PositiveInfinity;$minY=$minX;$maxX=[double]::NegativeInfinity;$maxY=$maxX
    foreach($p in @($a)+@($b)){
        foreach($v in $p.Points){
            $minX=[Math]::Min($minX,$v[0]);$maxX=[Math]::Max($maxX,$v[0])
            $minY=[Math]::Min($minY,$v[1]);$maxY=[Math]::Max($maxY,$v[1])
        }
    }
    $span=[Math]::Max($maxX-$minX,$maxY-$minY)
    if($span -le 0){throw 'Invalid comparison extent'}
    $scale=560/$span
    $sb=New-Object Text.StringBuilder
    [void]$sb.AppendLine('<svg xmlns="http://www.w3.org/2000/svg" width="1240" height="650" viewBox="0 0 1240 650">')
    [void]$sb.AppendLine('<rect width="1240" height="650" fill="#182028"/>')
    for($panel=0;$panel -lt 2;$panel++){
        $offset=20+620*$panel
        $label=if($panel -eq 0){'Orthogonal DFM'}else{'Vector DFM preview'}
        $polys=if($panel -eq 0){$a}else{$b}
        [void]$sb.AppendLine(('<text x="{0}" y="30" fill="#ffffff" font-family="sans-serif" font-size="20">{1}</text>' -f $offset,$label))
        foreach($p in $polys){
            if($p.Layer -notmatch '^PREVIEW_(TOP|BOTTOM)_NET([0-9]+)$'){throw 'Unexpected preview layer'}
            $hue=([double]::Parse($Matches[2],$culture)*137.508)%360
            $pts=foreach($v in $p.Points){
                ($offset+($v[0]-$minX)*$scale).ToString('F3',$culture)+','+(610-($v[1]-$minY)*$scale).ToString('F3',$culture)
            }
            [void]$sb.AppendLine(('<polygon points="{0}" fill="hsl({1},55%,53%)" stroke="#182028" stroke-width="0.35"/>' -f ($pts -join ' '),$hue.ToString('F2',$culture)))
        }
    }
    [void]$sb.AppendLine('</svg>')
    $stream=[IO.File]::Open($OutputPath,[IO.FileMode]::CreateNew)
    try{$writer=New-Object IO.StreamWriter($stream);try{$writer.Write($sb.ToString())}finally{$writer.Dispose()}}finally{$stream.Dispose()}
}

#requires -Version 5.1
function Convert-BoardOutlineToRing {
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Xml.XmlDocument]$Document,
          [Parameter(Mandatory)][double]$ArcTolerance,
          [scriptblock]$SubdivideArc)
    if ([double]::IsNaN($ArcTolerance) -or [double]::IsInfinity($ArcTolerance) -or $ArcTolerance -le 0) {throw 'Invalid arc tolerance'}
    $nodes=@($Document.SelectNodes('/Source/Board/BoardOutline/Points/Point'))
    if ($nodes.Count -lt 3) {throw 'Missing board outline'}
    $points=@(foreach ($n in $nodes) {
        $x=[double]::Parse($n.GetAttribute('X'),[Globalization.CultureInfo]::InvariantCulture)
        $y=[double]::Parse($n.GetAttribute('Y'),[Globalization.CultureInfo]::InvariantCulture)
        if ([double]::IsNaN($x) -or [double]::IsInfinity($x) -or [double]::IsNaN($y) -or [double]::IsInfinity($y)) {throw 'Nonfinite outline coordinate'}
        [pscustomobject]@{X=$x;Y=$y;Arc=($n.GetAttribute('Arc') -eq 'Y')}
    })
    if ($points[0].Arc) {throw 'Outline begins at an arc midpoint; rotate ring first'}
    if ($points[-1].X -eq $points[0].X -and $points[-1].Y -eq $points[0].Y) {
        if ($points[-1].Arc) {throw 'Invalid closing arc marker'}
        $points=@($points[0..($points.Count-2)])
    }
    $points+=@($points[0])
    $ring=New-Object 'System.Collections.Generic.List[double]'
    $ring.Add($points[0].X);$ring.Add($points[0].Y)
    for ($i=1;$i -lt $points.Count;$i++) {
        $a=$points[$i-1];$b=$points[$i]
        if ($b.Arc) {
            if ($i+1 -ge $points.Count -or $points[$i+1].Arc) {throw 'Incomplete outline arc'}
            $i++;$c=$points[$i]
            if ($null -eq $SubdivideArc) {throw 'Outline arc requires native subdivision callback'}
            $xy=[double[]](& $SubdivideArc $a.X $a.Y $b.X $b.Y $c.X $c.Y $ArcTolerance)
            if ($xy.Length -lt 4 -or $xy.Length % 2 -ne 0 -or $xy[0] -ne $a.X -or $xy[1] -ne $a.Y -or $xy[-2] -ne $c.X -or $xy[-1] -ne $c.Y) {throw 'Invalid outline arc subdivision'}
            for ($j=2;$j -lt $xy.Length;$j++) {$ring.Add($xy[$j])}
        } else {$ring.Add($b.X);$ring.Add($b.Y)}
    }
    $ring.RemoveRange($ring.Count-2,2)
    return ,$ring.ToArray()
}

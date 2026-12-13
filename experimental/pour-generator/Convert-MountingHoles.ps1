#requires -Version 5.1
function Convert-MountingHolesToSeed {
    param([Parameter(Mandatory)][System.Xml.XmlDocument]$Document)
    $result=New-Object 'System.Collections.Generic.List[CopperPourGeneration.PadSeed]'
    $patterns=@{}
    foreach($p in $Document.SelectNodes('/Source/Library//Pattern[@PatternStyle]')){
        $patterns[$p.GetAttribute('PatternStyle')]=$p
    }
    foreach($c in $Document.SelectNodes('/Source/Board/Components/Component')){
        $style=$c.GetAttribute('PatternStyle')
        if(-not $patterns.ContainsKey($style)){throw "Missing footprint: $style"}
        $holes=@($patterns[$style].SelectNodes('./Holes/*'))
        if(-not $holes.Count){continue}
        $side=$c.GetAttribute('Side')
        if($side -notin @('Top','Bottom')){throw 'Unknown mounting hole footprint side'}
        $mirror=if($side -eq 'Bottom'){-1}else{1}
        $a=Get-NativePadNumber $c 'Angle'
        $cx=Get-NativePadNumber $c 'X' -Required
        $cy=Get-NativePadNumber $c 'Y' -Required
        foreach($h in $holes){
            if($h.LocalName -ne 'Hole'){throw 'Unsupported footprint hole'}
            $u=$mirror*(Get-NativePadNumber $h 'X' -Required)
            $v=Get-NativePadNumber $h 'Y' -Required
            $x=$cx+$u*[Math]::Cos($a)-$v*[Math]::Sin($a)
            $y=$cy+$u*[Math]::Sin($a)+$v*[Math]::Cos($a)
            $d=Get-NativeMountingDiameter $h
            $key=$c.GetAttribute('Id')+':hole:'+$h.GetAttribute('Id')
            $result.Add([CopperPourGeneration.PadSeed]::new('excluded',$key,$x,$y,$d,$d,0,$d/2))
        }
    }
    foreach($h in $Document.SelectNodes('/Source/Board/Holes/* | /Source/Board/MountingHoles/*')){
        if($h.LocalName -ne 'Hole'){throw 'Unsupported standalone hole'}
        $d=Get-NativeMountingDiameter $h
        $x=Get-NativePadNumber $h 'X' -Required
        $y=Get-NativePadNumber $h 'Y' -Required
        $result.Add([CopperPourGeneration.PadSeed]::new('excluded',('board:hole:'+$h.GetAttribute('Id')),$x,$y,$d,$d,0,$d/2))
    }
    return ,$result.ToArray()
}
function Get-NativeMountingDiameter($Node){
    if($Node.HasAttribute('Slot') -or $Node.HasAttribute('HoleLength') -or $Node.HasAttribute('SlotLength')){throw 'Slotted hole unsupported'}
    $drill=Get-NativePadNumber $Node 'HoleDiam' -Required
    $outer=Get-NativePadNumber $Node 'Diam' -Required
    if($drill -le 0 -or $outer -lt $drill){throw 'Invalid mounting hole dimensions'}
    # Conservatively exclude the larger mechanical/copper envelope.
    return $outer
}

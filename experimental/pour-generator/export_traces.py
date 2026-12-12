"""Experimental DXF trace centerline export; no pour generation or DRC."""
import argparse
import math
import xml.etree.ElementTree as ET
from pathlib import Path


def xy(p):
    return float(p.attrib["X"]), float(p.attrib["Y"])


def arc_points(a, b, c, tolerance=0.0001):
    # b is an intermediate point, not a center.
    bx, by = b[0]-a[0], b[1]-a[1]
    cx, cy = c[0]-a[0], c[1]-a[1]
    d = 2*(bx*cy-by*cx)
    if abs(d) < 1e-14:
        raise ValueError("Degenerate three-point arc")
    u = ((bx*bx+by*by)*cy-(cx*cx+cy*cy)*by)/d
    v = (bx*(cx*cx+cy*cy)-cx*(bx*bx+by*by))/d
    ox, oy = a[0]+u, a[1]+v
    r = math.hypot(u,v)
    start, mid, end = [math.atan2(y-oy,x-ox) for x,y in (a,b,c)]
    sweep = (end-start) % math.tau
    if (mid-start) % math.tau > sweep:
        sweep -= math.tau
    step = 2*math.acos(max(-1,min(1,1-tolerance/r)))
    n = max(2, math.ceil(abs(sweep)/step))
    return [a]+[(ox+r*math.cos(start+sweep*i/n),oy+r*math.sin(start+sweep*i/n))
                for i in range(1,n)]+[c]


def segments(points, tolerance):
    i = 0
    while i+1 < len(points):
        a, b = points[i:i+2]
        if a.get("Arc") == "Y":
            raise ValueError("Unexpected arc marker")
        width, layer = float(a.attrib["Width"]), a.attrib["Lay"]
        if width <= 0:
            raise ValueError("Nonpositive trace width")
        if b.get("Arc") == "Y":
            if i+2 >= len(points):
                raise ValueError("Incomplete arc")
            c = points[i+2]
            if any(p.get("Lay") != layer or float(p.attrib["Width"]) != width for p in (b,c)):
                raise ValueError("Arc changes width or layer")
            yield arc_points(xy(a),xy(b),xy(c),tolerance),width,layer
            i += 2
        else:
            yield [xy(a),xy(b)],width,layer
            i += 1


def export(source, destination):
    import ezdxf
    root = ET.parse(source).getroot()
    if root.get("Type") != "DipTrace-PCB":
        raise ValueError("Expected PCB XML")
    units = root.attrib["Units"]
    if units not in ("inch","mm"):
        raise ValueError("Unsupported units: "+units)
    doc = ezdxf.new("R2010")
    doc.units = {"inch":1,"mm":4}[units]
    model = doc.modelspace()
    count = 0
    for net in root.findall("Board/Nets/Net"):
        for trace in net.findall("Traces/Trace"):
            for coords,width,side in segments(trace.findall("Points/Point"),0.0001 if units=="inch" else 0.00254):
                layer = "TRACE_L"+str(int(side))+"_NET"+str(int(net.attrib["Id"]))
                if layer not in doc.layers:
                    doc.layers.new(layer)
                model.add_lwpolyline(coords, dxfattribs={"layer":layer,"const_width":width})
                count += 1
    if Path(destination).exists():
        raise FileExistsError(destination)
    doc.saveas(destination)
    return count


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("input")
    p.add_argument("output")
    a = p.parse_args()
    print("Trace entities:",export(a.input,a.output))

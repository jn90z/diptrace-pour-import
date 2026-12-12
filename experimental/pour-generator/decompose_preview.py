"""Experimental hole-free polygon decomposition."""
from shapely.geometry import Polygon, LineString
from shapely.ops import unary_union, split

def polygons(g):
    if g.geom_type == "Polygon":
        if not g.is_empty:
            yield g
    elif hasattr(g, "geoms"):
        for part in g.geoms:
            yield from polygons(part)

def decompose(p):
    if not p.is_valid:
        raise ValueError("Invalid input polygon")
    pending = [p]
    done = []
    while pending:
        g = pending.pop()
        if not g.interiors:
            done.append(g)
            continue
        q = Polygon(g.interiors[0]).representative_point()
        a,b,c,d = g.bounds
        for line in (LineString([(a-1,q.y),(c+1,q.y)]),
                     LineString([(q.x,b-1),(q.x,d+1)])):
            pieces = list(polygons(split(g,line)))
            if len(pieces)>1 and sum(len(s.interiors) for s in pieces)<len(g.interiors):
                pending.extend(pieces)
                break
        else:
            raise ValueError("Could not safely split internal hole")
    if unary_union(done).symmetric_difference(p).area > 1e-9 or any(not x.is_valid for x in done):
        raise ValueError("Decomposition changed geometry")
    return done

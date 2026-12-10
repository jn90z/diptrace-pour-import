using System;
using System.Collections.Generic;

/// <summary>Dependency-free planar DXF curve approximation.
/// Coordinates and tolerance must use the same drawing units.</summary>
public static class DxfArcGeometry {
    public struct Point {
        public readonly double X, Y;
        public Point(double x, double y) { X = x; Y = y; }
    }

    private static bool Finite(double x) { return !double.IsNaN(x) && !double.IsInfinity(x); }

    /// <summary>Approximates a signed DXF bulge segment, including both exact endpoints.
    /// Bulge = tan(signed included angle / 4); positive is counterclockwise.
    /// Maximum chord sagitta is bounded by tolerance. A segment budget prevents
    /// malformed or extremely large curves from exhausting memory.</summary>
    /// <param name="a">Starting point.</param>
    /// <param name="b">Ending point.</param>
    /// <param name="bulge">Signed DXF group code 42 value.</param>
    /// <param name="tolerance">Maximum permitted chord deviation, in drawing units.</param>
    /// <param name="maxSegments">Maximum allowed subdivision count.</param>
    /// <returns>Ordered vertices, including original endpoints.</returns>
    /// <exception cref="ArgumentException">Invalid coordinates, tolerance or degenerate curved segment.</exception>
    /// <exception cref="InvalidOperationException">Subdivision budget exceeded.</exception>
    public static Point[] Tessellate(Point a, Point b, double bulge, double tolerance, int maxSegments) {
        if (!Finite(a.X) || !Finite(a.Y) || !Finite(b.X) || !Finite(b.Y) ||
            !Finite(bulge) || !Finite(tolerance) || tolerance <= 0 || maxSegments < 1)
            throw new ArgumentException("Invalid curve input.");
        double dx = b.X-a.X, dy = b.Y-a.Y;
        double chord = Math.Sqrt(dx*dx+dy*dy);
        if (!Finite(chord)) throw new ArgumentException("Invalid chord length.");
        if (bulge == 0) return new Point[] { a,b };
        if (chord == 0) throw new ArgumentException("Curved segment has coincident endpoints.");
        double theta = 4*Math.Atan(bulge);
        // A minor arc whose sagitta is already below tolerance needs no subdivision.
        if (Math.Abs(bulge) <= 1 && chord*Math.Abs(bulge)/2 <= tolerance)
            return new Point[] { a,b };
        double radius = chord*(Math.Abs(bulge)+1/Math.Abs(bulge))/4;
        double offset = chord*(1/bulge-bulge)/4;
        double cx = a.X+dx/2-dy/chord*offset;
        double cy = a.Y+dy/2+dx/chord*offset;
        if (!Finite(radius) || !Finite(cx) || !Finite(cy))
            throw new ArgumentException("Unrepresentable arc geometry.");
        // Stable inverse sagitta formula: angle = 4 asin(sqrt(sagitta/(2R))).
        // Cap at pi/2 to avoid coarse major-arc approximations.
        double step = Math.Min(Math.PI/2,4*Math.Asin(Math.Sqrt(Math.Min(1,tolerance/radius/2))));
        double needed = Math.Ceiling(Math.Abs(theta)/step);
        if (!Finite(needed) || needed > maxSegments)
            throw new InvalidOperationException("Arc subdivision budget exceeded.");
        int count = Math.Max(1,(int)needed);
        var points = new Point[count+1];
        points[0]=a; points[count]=b;
        double start = Math.Atan2(a.Y-cy,a.X-cx);
        for (int i=1;i<count;i++) {
            double angle = start+theta*i/count;
            points[i] = new Point(cx+radius*Math.Cos(angle),cy+radius*Math.Sin(angle));
        }
        return points;
    }
}

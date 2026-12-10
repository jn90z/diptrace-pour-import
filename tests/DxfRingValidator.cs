using System;
using System.Collections.Generic;

/// <summary>Validates a linear ring before it can be considered for copper export.
/// Uses pairwise edge checks as a correctness baseline; spatial acceleration is pending.
/// Coordinates must be finite and expressed in consistent drawing units.</summary>
public static class DxfRingValidator {
    private static double Cross(DxfArcGeometry.Point a,DxfArcGeometry.Point b,DxfArcGeometry.Point c) {
        return (b.X-a.X)*(c.Y-a.Y)-(b.Y-a.Y)*(c.X-a.X);
    }
    private static bool On(DxfArcGeometry.Point a,DxfArcGeometry.Point b,DxfArcGeometry.Point p) {
        return p.X>=Math.Min(a.X,b.X)&&p.X<=Math.Max(a.X,b.X)&&p.Y>=Math.Min(a.Y,b.Y)&&p.Y<=Math.Max(a.Y,b.Y);
    }
    private static bool Intersects(DxfArcGeometry.Point a,DxfArcGeometry.Point b,DxfArcGeometry.Point c,DxfArcGeometry.Point d) {
        double p=Cross(a,b,c),q=Cross(a,b,d),r=Cross(c,d,a),s=Cross(c,d,b);
        if(p==0&&On(a,b,c)||q==0&&On(a,b,d)||r==0&&On(c,d,a)||s==0&&On(c,d,b)) return true;
        return ((p>0&&q<0)||(p<0&&q>0))&&((r>0&&s<0)||(r<0&&s>0));
    }
    /// <summary>Returns diagnostic messages; an empty array indicates a valid ring
    /// under this baseline predicate. The input must omit the repeated closing vertex.
    /// Adjacent edges may share their common endpoint but must not backtrack.
    /// Nonadjacent edges must not touch or cross. No input mutation occurs.
    /// Floating-point predicates are not exact arithmetic; near-degenerate cases
    /// require additional tolerance-aware review before production use.</summary>
    public static string[] Validate(DxfArcGeometry.Point[] points) {
        if(points==null) throw new ArgumentNullException("points");
        var errors=new List<string>();
        int n=points.Length;
        if(n<3) return new string[]{"Fewer than three vertices."};
        foreach(var p in points)
            if(double.IsNaN(p.X)||double.IsInfinity(p.X)||double.IsNaN(p.Y)||double.IsInfinity(p.Y))
                return new string[]{"Nonfinite coordinate."};
        double area=0;
        for(int i=0;i<n;i++) {
            var a=points[i]; var b=points[(i+1)%n]; var c=points[(i+2)%n];
            if(a.X==b.X&&a.Y==b.Y) errors.Add("Zero-length edge "+i);
            if(Cross(a,b,c)==0 && (b.X-a.X)*(c.X-b.X)+(b.Y-a.Y)*(c.Y-b.Y)<0)
                errors.Add("Adjacent backtracking at edge "+i);
            area+=Cross(points[0],a,b);
        }
        if(area==0||double.IsNaN(area)||double.IsInfinity(area)) errors.Add("Invalid signed area.");
        for(int i=0;i<n;i++) for(int j=i+2;j<n;j++) {
            if(i==0&&j==n-1) continue;
            if(Intersects(points[i],points[(i+1)%n],points[j],points[(j+1)%n])) {
                errors.Add("Nonadjacent edges intersect: "+i+", "+j);
                return errors.ToArray();
            }
        }
        return errors.ToArray();
    }
}

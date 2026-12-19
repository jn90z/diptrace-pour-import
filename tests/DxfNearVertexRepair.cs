using System;
using System.Collections.Generic;

/// <summary>Proposes a single local vertex deletion on an already valid ring.
/// Invalid rings require a separate reconstruction policy. No cumulative edits
/// are performed, and neighboring clearance must be checked by the caller.</summary>
public static class DxfNearVertexRepair {
    private static double Area(DxfArcGeometry.Point[] p) {
        double sum=0;
        for(int i=1;i<p.Length-1;i++)
            sum+=(p[i].X-p[0].X)*(p[i+1].Y-p[0].Y)-(p[i].Y-p[0].Y)*(p[i+1].X-p[0].X);
        return sum/2;
    }
    private static double Distance(DxfArcGeometry.Point a,DxfArcGeometry.Point b) {
        double x=a.X-b.X,y=a.Y-b.Y;
        return Math.Sqrt(x*x+y*y);
    }
    /// <summary>Returns a unique valid deletion candidate, or an unchanged copy.
    /// Deleting a vertex within tolerance of its neighbor bounds the local
    /// boundary displacement by that distance. Both deletion alternatives are
    /// considered; ambiguous repairs are rejected rather than chosen arbitrarily.
    /// Relative area change must not exceed 0.01 percent.</summary>
    public static DxfArcGeometry.Point[] Repair(DxfArcGeometry.Point[] input,double tolerance,out int removedIndex) {
        if(input==null) throw new ArgumentNullException("input");
        if(double.IsNaN(tolerance)||double.IsInfinity(tolerance)||tolerance<=0)
            throw new ArgumentOutOfRangeException("tolerance");
        removedIndex=-1;
        var original=(DxfArcGeometry.Point[])input.Clone();
        if(input.Length<=3||DxfRingValidator.Validate(original).Length!=0) return original;
        double area=Area(original);
        if(area==0||double.IsInfinity(area)||double.IsNaN(area)) return original;
        DxfArcGeometry.Point[] accepted=null;
        int index=-1;
        for(int i=0;i<input.Length;i++) {
            if(Math.Min(Distance(input[i],input[(i+input.Length-1)%input.Length]),
                        Distance(input[i],input[(i+1)%input.Length]))>tolerance) continue;
            var candidate=new List<DxfArcGeometry.Point>(original);
            candidate.RemoveAt(i);
            var ring=candidate.ToArray();
            double after=Area(ring);
            if(double.IsNaN(after)||double.IsInfinity(after)||Math.Sign(area)!=Math.Sign(after)||
                Math.Abs(after-area)>Math.Abs(area)*0.0001||
                DxfRingValidator.Validate(ring).Length!=0) continue;
            if(accepted!=null) return original;
            accepted=ring; index=i;
        }
        if(accepted==null) return original;
        removedIndex=index;
        return accepted;
    }
}

using System;
using System.Collections.Generic;

/// <summary>Repairs one exactly retraced, bounded spike in an invalid ring.
/// General self-intersections and approximate retracing are not repaired.
/// Neighboring clearance validation remains the caller's responsibility.</summary>
public static class DxfSpikeRepair {
    private static bool Same(DxfArcGeometry.Point a,DxfArcGeometry.Point b) {
        return a.X==b.X && a.Y==b.Y;
    }
    /// <summary>Recognizes A-B-A where the excursion from A to B is within
    /// tolerance. Removing B and the repeated A preserves the enclosed region
    /// because the two removed edges traverse the same segment in opposite
    /// directions. Accepts only one candidate that yields a valid simple ring.
    /// Returns an independent unchanged copy when no unique repair exists.</summary>
    /// <param name="input">Original ring without repeated closing endpoint.</param>
    /// <param name="tolerance">Maximum spike length in drawing units.</param>
    /// <param name="spikeIndex">Removed spike tip index, or -1 if unchanged.</param>
    public static DxfArcGeometry.Point[] Repair(DxfArcGeometry.Point[] input,double tolerance,out int spikeIndex) {
        if(input==null) throw new ArgumentNullException("input");
        if(double.IsNaN(tolerance)||double.IsInfinity(tolerance)||tolerance<=0)
            throw new ArgumentOutOfRangeException("tolerance");
        spikeIndex=-1;
        var original=(DxfArcGeometry.Point[])input.Clone();
        int n=original.Length;
        if(n<5||DxfRingValidator.Validate(original).Length==0) return original;
        DxfArcGeometry.Point[] accepted=null;
        int index=-1;
        for(int i=0;i<n;i++) {
            int previous=(i+n-1)%n,next=(i+1)%n;
            var a=original[previous]; var b=original[i];
            if(!Same(a,original[next])||Same(a,b)) continue;
            double dx=b.X-a.X,dy=b.Y-a.Y;
            double length=Math.Sqrt(dx*dx+dy*dy);
            if(double.IsNaN(length)||double.IsInfinity(length)||length>tolerance) continue;
            var candidate=new List<DxfArcGeometry.Point>(n-2);
            for(int j=0;j<n;j++) if(j!=i&&j!=next) candidate.Add(original[j]);
            var ring=candidate.ToArray();
            if(DxfRingValidator.Validate(ring).Length!=0) continue;
            if(accepted!=null) return original;
            accepted=ring; index=i;
        }
        if(accepted==null) return original;
        spikeIndex=index;
        return accepted;
    }
}

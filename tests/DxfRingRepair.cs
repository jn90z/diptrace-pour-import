using System;
using System.Collections.Generic;

/// <summary>Conservative simplification of already valid closed rings.
/// Invalid topology is deliberately not repaired by this initial implementation.</summary>
public static class DxfRingRepair {
    private static double Area(DxfArcGeometry.Point[] p) {
        double sum=0;
        for(int i=1;i<p.Length-1;i++)
            sum+=(p[i].X-p[0].X)*(p[i+1].Y-p[0].Y)-(p[i].Y-p[0].Y)*(p[i+1].X-p[0].X);
        return sum/2;
    }
    /// <summary>Removes exactly collinear interior vertices only. Restricting edits
    /// to the original straight edge avoids cumulative boundary displacement.
    /// Revalidates the resulting ring and preserves the original on failure.
    /// The caller retains ownership of the input; the returned array is independent.</summary>
    public static DxfArcGeometry.Point[] Simplify(DxfArcGeometry.Point[] input,out int removed) {
        if(input==null) throw new ArgumentNullException("input");
        removed=0;
        var original=(DxfArcGeometry.Point[])input.Clone();
        if(DxfRingValidator.Validate(original).Length!=0) return original;
        var p=new List<DxfArcGeometry.Point>(original);
        bool changed=true;
        while(changed&&p.Count>3) {
            changed=false;
            for(int i=0;i<p.Count;i++) {
                var a=p[(i+p.Count-1)%p.Count]; var b=p[i]; var c=p[(i+1)%p.Count];
                double cross=(b.X-a.X)*(c.Y-a.Y)-(b.Y-a.Y)*(c.X-a.X);
                if(cross!=0||b.X<Math.Min(a.X,c.X)||b.X>Math.Max(a.X,c.X)||
                    b.Y<Math.Min(a.Y,c.Y)||b.Y>Math.Max(a.Y,c.Y)) continue;
                p.RemoveAt(i); changed=true; break;
            }
        }
        var result=p.ToArray();
        double area=Area(original), after=Area(result);
        if(DxfRingValidator.Validate(result).Length!=0||Math.Sign(area)!=Math.Sign(after)||
            Math.Abs(after-area)>Math.Abs(area)*0.0001) return original;
        removed=original.Length-result.Length;
        return result;
    }
}

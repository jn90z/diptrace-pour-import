using System;
using System.Collections.Generic;

/// <summary>Checks locally valid contours on one destination copper layer.
/// Bounding-box sweep avoids comparing distant outlines. Distances are in
/// drawing units and describe outlines, not the final filled copper clearance.</summary>
public static class DxfContourRelationships {
    private sealed class Entry {
        public int Index;
        public DxfArcGeometry.Point[] P;
        public double X0,X1,Y0,Y1;
    }
    public sealed class Finding {
        public readonly int First,Second;
        public readonly string Kind;
        public readonly double Distance;
        internal Finding(int a,int b,string kind,double distance) {
            First=Math.Min(a,b); Second=Math.Max(a,b); Kind=kind; Distance=distance;
        }
    }
    public static Finding[] Check(DxfContourAnalysis.Result[] results,double clearance) {
        if(results==null) throw new ArgumentNullException("results");
        if(double.IsNaN(clearance)||double.IsInfinity(clearance)||clearance<0)
            throw new ArgumentOutOfRangeException("clearance");
        var entries=new List<Entry>();
        for(int i=0;i<results.Length;i++) {
            if(results[i].Disposition=="Rejected") continue;
            var p=results[i].Points;
            var e=new Entry {Index=i,P=p,X0=p[0].X,X1=p[0].X,Y0=p[0].Y,Y1=p[0].Y};
            foreach(var v in p) {
                e.X0=Math.Min(e.X0,v.X); e.X1=Math.Max(e.X1,v.X);
                e.Y0=Math.Min(e.Y0,v.Y); e.Y1=Math.Max(e.Y1,v.Y);
            }
            entries.Add(e);
        }
        entries.Sort(delegate(Entry a,Entry b) {
            int c=a.X0.CompareTo(b.X0); return c!=0?c:a.Index.CompareTo(b.Index);
        });
        var findings=new List<Finding>();
        for(int i=0;i<entries.Count;i++) {
            var a=entries[i];
            for(int j=i+1;j<entries.Count;j++) {
                var b=entries[j];
                if(b.X0-a.X1>clearance) break;
                if(b.Y0-a.Y1>clearance||a.Y0-b.Y1>clearance) continue;
                double distance=double.PositiveInfinity;
                bool intersect=false;
                for(int k=0;k<a.P.Length&&!intersect;k++)
                    for(int l=0;l<b.P.Length;l++) {
                        var p=a.P[k]; var q=a.P[(k+1)%a.P.Length];
                        var r=b.P[l]; var s=b.P[(l+1)%b.P.Length];
                        if(Intersects(p,q,r,s)) {intersect=true;break;}
                        distance=Math.Min(distance,Math.Min(Math.Min(Distance(p,r,s),Distance(q,r,s)),Math.Min(Distance(r,p,q),Distance(s,p,q))));
                    }
                if(intersect) findings.Add(new Finding(a.Index,b.Index,"BoundaryIntersection",0));
                else if(Inside(a.P[0],b.P)||Inside(b.P[0],a.P))
                    findings.Add(new Finding(a.Index,b.Index,"Nested",distance));
                else if(distance<clearance)
                    findings.Add(new Finding(a.Index,b.Index,"NearClearance",distance));
            }
        }
        findings.Sort(delegate(Finding a,Finding b) {
            int c=a.First.CompareTo(b.First);return c!=0?c:a.Second.CompareTo(b.Second);
        });
        return findings.ToArray();
    }
    private static double Cross(DxfArcGeometry.Point a,DxfArcGeometry.Point b,DxfArcGeometry.Point p) {
        return (b.X-a.X)*(p.Y-a.Y)-(b.Y-a.Y)*(p.X-a.X);
    }
    private static bool On(DxfArcGeometry.Point a,DxfArcGeometry.Point b,DxfArcGeometry.Point p) {
        return p.X>=Math.Min(a.X,b.X)&&p.X<=Math.Max(a.X,b.X)&&p.Y>=Math.Min(a.Y,b.Y)&&p.Y<=Math.Max(a.Y,b.Y);
    }
    private static bool Intersects(DxfArcGeometry.Point a,DxfArcGeometry.Point b,DxfArcGeometry.Point c,DxfArcGeometry.Point d) {
        double x=Cross(a,b,c),y=Cross(a,b,d),z=Cross(c,d,a),w=Cross(c,d,b);
        return ((x>0&&y<0||x<0&&y>0)&&(z>0&&w<0||z<0&&w>0))||
            (x==0&&On(a,b,c))||(y==0&&On(a,b,d))||(z==0&&On(c,d,a))||(w==0&&On(c,d,b));
    }
    private static bool Inside(DxfArcGeometry.Point p,DxfArcGeometry.Point[] ring) {
        bool inside=false;
        for(int i=0,j=ring.Length-1;i<ring.Length;j=i++) {
            var a=ring[i];var b=ring[j];
            if((a.Y>p.Y)!=(b.Y>p.Y)&&p.X<(b.X-a.X)*(p.Y-a.Y)/(b.Y-a.Y)+a.X) inside=!inside;
        }
        return inside;
    }
    private static double Distance(DxfArcGeometry.Point p,DxfArcGeometry.Point a,DxfArcGeometry.Point b) {
        double x=b.X-a.X,y=b.Y-a.Y;
        double t=Math.Max(0,Math.Min(1,((p.X-a.X)*x+(p.Y-a.Y)*y)/(x*x+y*y)));
        double dx=p.X-a.X-t*x,dy=p.Y-a.Y-t*y;
        return Math.Sqrt(dx*dx+dy*dy);
    }
}

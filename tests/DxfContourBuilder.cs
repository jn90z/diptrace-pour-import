using System;
using System.Collections.Generic;

/// <summary>Converts a selected lightweight polyline into an open or closed
/// linear boundary. No topology-changing repair or implicit gap bridging.</summary>
public static class DxfContourBuilder {
    public sealed class Result {
        public readonly DxfArcGeometry.Point[] Points;
        public readonly bool Closed;
        public readonly int RemovedDuplicates;
        public readonly string Handle;
        internal Result(DxfArcGeometry.Point[] points,bool closed,int removed,string handle) {
            Points=points; Closed=closed; RemovedDuplicates=removed; Handle=handle;
        }
    }
    private static bool Same(DxfArcGeometry.Point a,DxfArcGeometry.Point b) {
        return a.X==b.X && a.Y==b.Y;
    }
    /// <summary>Expands outgoing bulges, including the closing edge of closed
    /// polylines. Removes only exactly coincident consecutive points, preserving
    /// near-coincident vertices for a later topology-aware repair pass.
    /// An explicitly repeated endpoint establishes closure without bridging.
    /// Throws on invalid curves or exhausted vertex budget.</summary>
    /// <param name="contour">Original extracted entity.</param>
    /// <param name="sagitta">Maximum curve deviation in drawing units.</param>
    /// <param name="maxVertices">Maximum generated vertices before cleanup.</param>
    public static Result Build(DxfPolylineReader.Contour contour,double sagitta,int maxVertices) {
        if(contour==null) throw new ArgumentNullException("contour");
        if(double.IsNaN(sagitta)||double.IsInfinity(sagitta)||sagitta<=0||maxVertices<3)
            throw new ArgumentException("Invalid conversion limits.");
        var v=contour.Vertices;
        if(v.Length<2) throw new ArgumentException("Insufficient vertices.");
        var points=new List<DxfArcGeometry.Point>();
        int removed=0, generated=1;
        points.Add(new DxfArcGeometry.Point(v[0].X,v[0].Y));
        int edges=contour.Closed?v.Length:v.Length-1;
        for(int i=0;i<edges;i++) {
            var a=new DxfArcGeometry.Point(v[i].X,v[i].Y);
            var next=v[(i+1)%v.Length];
            var b=new DxfArcGeometry.Point(next.X,next.Y);
            if(Same(a,b)&&v[i].Bulge==0) { removed++; continue; }
            int remaining=maxVertices-generated;
            if(remaining<1) throw new InvalidOperationException("Contour vertex budget exceeded.");
            var segment=DxfArcGeometry.Tessellate(a,b,v[i].Bulge,sagitta,remaining);
            generated+=segment.Length-1;
            for(int j=1;j<segment.Length;j++) {
                if(Same(points[points.Count-1],segment[j])) removed++;
                else points.Add(segment[j]);
            }
        }
        bool closed=contour.Closed;
        if(points.Count>1&&Same(points[0],points[points.Count-1])) {
            closed=true; points.RemoveAt(points.Count-1);
            // A generated closing endpoint is normal representation, not a defect.
            if(!contour.Closed) removed++;
        }
        if(closed&&points.Count<3) throw new FormatException("Degenerate closed contour: "+contour.Handle);
        return new Result(points.ToArray(),closed,removed,contour.Handle);
    }
}

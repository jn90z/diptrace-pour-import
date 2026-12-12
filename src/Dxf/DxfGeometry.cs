using System;
using System.IO;
using System.Globalization;
using System.Collections.Generic;
using System.Collections.Concurrent;
using System.Threading;
using System.Threading.Tasks;

/// <summary>Reads selected model-space LWPOLYLINE entities from ASCII DXF.
/// Unsupported geometry is not converted by this prototype.</summary>
public static class DxfPolylineReader {
    public sealed class Vertex {
        public readonly double X,Y,Bulge;
        public Vertex(double x,double y,double bulge) { X=x; Y=y; Bulge=bulge; }
    }
    public sealed class Contour {
        public readonly string Handle,Layer;
        public readonly bool Closed;
        public readonly Vertex[] Vertices;
        internal Contour(string handle,string layer,bool closed,Vertex[] vertices) {
            Handle=handle; Layer=layer; Closed=closed; Vertices=vertices;
        }
    }
    private static double Number(string value) {
        double n;
        if (!double.TryParse(value,NumberStyles.Float,CultureInfo.InvariantCulture,out n)
            || double.IsNaN(n)||double.IsInfinity(n)) throw new FormatException("Invalid DXF coordinate.");
        return n;
    }
    /// <summary>Extracts vertices in source order. Bulge belongs to the outgoing edge.
    /// Rejects non-default extrusion, elevation, widths and inconsistent vertex counts.
    /// Does not close, repair or tessellate the original contour.</summary>
    public static Contour[] Read(string path,string selectedLayer) { return Read(path,selectedLayer,new List<string>()); }
    public static Contour[] Read(string path,string selectedLayer,List<string> ignored) {
        if (String.IsNullOrWhiteSpace(selectedLayer)) throw new ArgumentException("Select a DXF layer.");
        var output=new List<Contour>();
        var fields=new List<KeyValuePair<int,string>>();
        bool entities=false,pending=false,eof=false;
        string entity=null;
        Action flush=delegate {
            if (entity==null) return;
            string layer="0",handle=""; bool paper=false,closed=false;
            foreach(var f in fields) {
                if(f.Key==8) layer=f.Value;
                if(f.Key==5) handle=f.Value;
                if(f.Key==67 && f.Value!="0") paper=true;
                if(f.Key==410 && !f.Value.Equals("Model",StringComparison.OrdinalIgnoreCase)) paper=true;
            }
            if(paper || !layer.Equals(selectedLayer,StringComparison.OrdinalIgnoreCase)) return;
            if(entity=="DIMENSION"||entity=="TEXT"||entity=="MTEXT"||entity=="LEADER"||entity=="MLEADER"||entity=="TOLERANCE") { ignored.Add(entity+" ("+handle+")"); return; }
            if(entity!="LWPOLYLINE") throw new NotSupportedException("Unsupported selected-layer entity: "+entity+" ("+handle+")");
            var vertices=new List<Vertex>();
            double x=0,y=0,b=0; bool hasX=false,hasY=false;
            int declared=-1;
            Action vertex=delegate {
                if(!hasX) return;
                if(!hasY) throw new FormatException("Missing Y coordinate: "+handle);
                vertices.Add(new Vertex(x,y,b)); hasX=false; hasY=false; b=0;
            };
            foreach(var f in fields) {
                switch(f.Key) {
                    case 90: declared=int.Parse(f.Value,CultureInfo.InvariantCulture); break;
                    case 70: closed=(int.Parse(f.Value,CultureInfo.InvariantCulture)&1)!=0; break;
                    case 10: vertex(); x=Number(f.Value); hasX=true; break;
                    case 20: if(!hasX||hasY) throw new FormatException("Unexpected Y coordinate: "+handle); y=Number(f.Value); hasY=true; break;
                    case 42: if(!hasX) throw new FormatException("Unexpected bulge: "+handle); b=Number(f.Value); break;
                    case 38: case 39: case 40: case 41: case 43: case 210: case 220:
                        if(Number(f.Value)!=0) throw new NotSupportedException("Unsupported elevation, width or extrusion: "+handle); break;
                    case 230: if(Number(f.Value)!=1) throw new NotSupportedException("Unsupported extrusion: "+handle); break;
                }
            }
            vertex();
            if(declared!=vertices.Count || vertices.Count<2) throw new FormatException("Invalid vertex count: "+handle);
            output.Add(new Contour(handle,layer,closed,vertices.ToArray()));
        };
        using(var reader=new StreamReader(path,true)) {
            string line;
            while((line=reader.ReadLine())!=null) {
                string value=reader.ReadLine(); int code;
                if(value==null||!int.TryParse(line.Trim(),NumberStyles.Integer,CultureInfo.InvariantCulture,out code))
                    throw new FormatException("Invalid DXF group-code pair.");
                value=value.Trim();
                if(code==999) continue;
                if(pending) {
                    if(code!=2) throw new FormatException("Missing section name.");
                    entities=value=="ENTITIES"; pending=false; continue;
                }
                if(code==0) {
                    flush(); fields.Clear(); entity=null;
                    if(value=="SECTION") { pending=true; entities=false; }
                    else if(value=="ENDSEC") entities=false;
                    else if(value=="EOF") { eof=true; break; }
                    else if(entities) entity=value;
                } else if(entity!=null) fields.Add(new KeyValuePair<int,string>(code,value));
            }
        }
        if(!eof||entities||pending) throw new FormatException("Incomplete DXF.");
        return output.ToArray();
    }
}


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


/// <summary>Conservative endpoint closure for a single linear contour.
/// Does not join separate entities or modify the supplied vertices.</summary>
public static class DxfGapRepair {
    /// <summary>Attempts to close an open contour by adding its implicit closing edge.
    /// The gap must not exceed the supplied physical tolerance, converted by the
    /// caller into drawing units. A valid simple ring is required after closure.
    /// No vertex is moved, and the original array is never modified.
    /// This local check does not establish clearance from neighboring contours.</summary>
    /// <param name="points">Open boundary, without an exact repeated endpoint.</param>
    /// <param name="tolerance">Maximum permitted endpoint gap in drawing units.</param>
    /// <param name="gap">Measured endpoint distance, or NaN for insufficient vertices.</param>
    /// <returns>True only if the proposed implicit closing edge passes validation.</returns>
    public static bool CanClose(DxfArcGeometry.Point[] points,double tolerance,out double gap) {
        if(points==null) throw new ArgumentNullException("points");
        if(double.IsNaN(tolerance)||double.IsInfinity(tolerance)||tolerance<=0)
            throw new ArgumentOutOfRangeException("tolerance");
        gap=double.NaN;
        if(points.Length<3) return false;
        var a=points[0]; var b=points[points.Length-1];
        double dx=a.X-b.X,dy=a.Y-b.Y;
        gap=Math.Sqrt(dx*dx+dy*dy);
        if(double.IsNaN(gap)||double.IsInfinity(gap)||gap==0||gap>tolerance) return false;
        return DxfRingValidator.Validate(points).Length==0;
    }
}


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


/// <summary>Local contour analysis. Acceptance here is provisional: cross-contour
/// overlap, nesting, clearance and unsupported entity checks are required before export.</summary>
public static class DxfContourAnalysis {
    public sealed class Result {
        public readonly string Handle,Disposition;
        public readonly DxfArcGeometry.Point[] Points;
        public readonly string[] Diagnostics;
        internal Result(string handle,string disposition,DxfArcGeometry.Point[] points,List<string> diagnostics) {
            Handle=handle; Disposition=disposition; Points=points; Diagnostics=diagnostics.ToArray();
        }
    }
    /// <summary>Converts curves and applies bounded local repairs in a fixed order.
    /// Tolerances are in drawing units. Disabling repair prevents gap closure,
    /// spike removal and optional simplification, but exact endpoint normalization
    /// remains part of representation conversion. No input geometry is mutated.</summary>
    public static Result Analyze(DxfPolylineReader.Contour contour,double sagitta,double tolerance,int maxVertices,bool repair) {
        if(contour==null) throw new ArgumentNullException("contour");
        if(double.IsNaN(tolerance)||double.IsInfinity(tolerance)||tolerance<=0)
            throw new ArgumentOutOfRangeException("tolerance");
        var notes=new List<string>();
        DxfArcGeometry.Point[] points=new DxfArcGeometry.Point[0];
        bool changed=false;
        try {
            var built=DxfContourBuilder.Build(contour,sagitta,maxVertices);
            points=built.Points;
            if(built.RemovedDuplicates>0) {
                notes.Add("Normalized duplicate vertices: "+built.RemovedDuplicates);
                changed=true;
            }
            if(!built.Closed) {
                double gap;
                bool closed=repair&&DxfGapRepair.CanClose(points,tolerance,out gap);
                // A completed ring followed by a single redundant straight tail
                // along its first edge is not an open gap. Never trim off-edge tails.
                if(!closed&&repair&&points.Length>=5) {
                    int n=points.Length;
                    var start=points[0]; var repeat=points[n-2]; var tail=points[n-1]; var next=points[1];
                    double vx=next.X-start.X,vy=next.Y-start.Y;
                    double tx=tail.X-start.X,ty=tail.Y-start.Y;
                    double length=vx*vx+vy*vy;
                    double projection=length>0?(tx*vx+ty*vy)/length:-1;
                    double cross=Math.Abs(vx*ty-vy*tx);
                    bool retraced=projection>0&&projection<=1&&cross<=1e-10*Math.Sqrt(length)*Math.Sqrt(tx*tx+ty*ty);
                    // A terminal tail may follow the incoming tessellated arc.
                    // Require the entire straight tail to remain within a narrow
                    // corridor of the completed boundary, not merely its endpoint.
                    double corridor=3*tolerance;
                    if(!retraced&&start.X==repeat.X&&start.Y==repeat.Y) {
                        double tailLength=Math.Sqrt(tx*tx+ty*ty);
                        double steps=Math.Ceiling(tailLength/corridor);
                        if(steps>=1&&steps<=100000) {
                            int samples=(int)steps;
                            retraced=true;
                            for(int k=1;k<=samples&&retraced;k++) {
                                double x=start.X+tx*k/samples,y=start.Y+ty*k/samples;
                                double best=double.PositiveInfinity;
                                for(int j=n-3;j>=0;j--) {
                                    var a=points[j]; var b=points[j+1];
                                    double dx=b.X-a.X,dy=b.Y-a.Y,l=dx*dx+dy*dy;
                                    double t=l==0?0:Math.Max(0,Math.Min(1,((x-a.X)*dx+(y-a.Y)*dy)/l));
                                    double px=x-a.X-t*dx,py=y-a.Y-t*dy;
                                    best=Math.Min(best,px*px+py*py);
                                    if(best<=corridor*corridor) break;
                                }
                                if(best>corridor*corridor) retraced=false;
                            }
                        }
                    }
                    if(start.X==repeat.X&&start.Y==repeat.Y&&retraced) {
                        var ring=new DxfArcGeometry.Point[n-2];
                        Array.Copy(points,ring,ring.Length);
                        if(DxfRingValidator.Validate(ring).Length==0) {
                            points=ring; closed=true;
                            notes.Add("Removed redundant terminal segment along completed ring.");
                        }
                    }
                }
                if(!closed&&repair&&points.Length>=4) {
                    var first=points[0]; var last=points[points.Length-1];
                    double ex=first.X-last.X,ey=first.Y-last.Y;
                    double distance=Math.Sqrt(ex*ex+ey*ey);
                    if(distance>0&&distance<=tolerance) {
                        // Collapse only the near-coincident terminal pair. Retain
                        // the original first endpoint; all other vertices stay fixed.
                        var candidate=new DxfArcGeometry.Point[points.Length-1];
                        Array.Copy(points,candidate,candidate.Length);
                        if(DxfRingValidator.Validate(candidate).Length==0) {
                            points=candidate; closed=true;
                            notes.Add("Normalized near-coincident terminal vertices.");
                        }
                    }
                }
                if(!closed) {
                    double dx=points.Length>0?points[0].X-points[points.Length-1].X:double.NaN, dy=points.Length>0?points[0].Y-points[points.Length-1].Y:double.NaN;
                    double measured=Math.Sqrt(dx*dx+dy*dy);
                    notes.Add(string.Format(System.Globalization.CultureInfo.InvariantCulture,"Open contour: gap={0:G9}, repair limit={1:G9} (drawing units). {2}",measured,tolerance,!repair?"Repair not attempted.":measured>tolerance?"Gap exceeds safe limit.":"Closing edge would not form a valid ring."));
                    notes.AddRange(DxfRingValidator.Validate(points));
                    return new Result(contour.Handle,"Rejected",points,notes);
                }
                notes.Add("Closed bounded endpoint gap.");
                changed=true;
            }
            if(repair) {
                int index;
                points=DxfSpikeRepair.Repair(points,tolerance,out index);
                if(index>=0) { notes.Add("Removed exactly retraced spike at vertex "+index); changed=true; }
                points=DxfNearVertexRepair.Repair(points,tolerance,out index);
                if(index>=0) { notes.Add("Removed near-duplicate vertex "+index); changed=true; }
                int removed;
                points=DxfRingRepair.Simplify(points,out removed);
                if(removed>0) { notes.Add("Removed collinear vertices: "+removed); changed=true; }
            }
            var errors=DxfRingValidator.Validate(points);
            notes.AddRange(errors);
            return new Result(contour.Handle,errors.Length>0?"Rejected":changed?"Repaired":"Accepted",points,notes);
        } catch(FormatException ex) {
            notes.Add(ex.Message);
        } catch(ArgumentException ex) {
            notes.Add(ex.Message);
        } catch(InvalidOperationException ex) {
            notes.Add(ex.Message);
        }
        return new Result(contour.Handle,"Rejected",points,notes);
    }
}


// Prototype: workers must use immutable input and must never invoke PowerShell.
public static class ConcurrentPourScheduler {
    public static TResult[] Run<TJob, TResult>(TJob[] jobs, int maxWorkers,
        Func<TJob, TResult> analyze, CancellationToken cancellation) {
        if (jobs == null) throw new ArgumentNullException("jobs");
        if (analyze == null) throw new ArgumentNullException("analyze");
        if (maxWorkers < 1) throw new ArgumentOutOfRangeException("maxWorkers");
        cancellation.ThrowIfCancellationRequested();
        var results = new TResult[jobs.Length];
        if (jobs.Length == 0) return results;
        var pending = new ConcurrentQueue<int>();
        for (int i = 0; i < jobs.Length; i++) pending.Enqueue(i);
        using (var stop = CancellationTokenSource.CreateLinkedTokenSource(cancellation)) {
            int count = Math.Min(maxWorkers, jobs.Length);
            var workers = new Task[count];
            for (int w = 0; w < count; w++) {
                workers[w] = Task.Factory.StartNew(delegate {
                    try {
                        int index;
                        while (!stop.IsCancellationRequested && pending.TryDequeue(out index)) {
                            stop.Token.ThrowIfCancellationRequested();
                            results[index] = analyze(jobs[index]);
                        }
                    } catch {
                        stop.Cancel();
                        throw;
                    }
                }, CancellationToken.None, TaskCreationOptions.None, TaskScheduler.Default);
            }
            Task.WaitAll(workers);
            cancellation.ThrowIfCancellationRequested();
        }
        return results;
    }
}


/// <summary>Schedules independent local contour analysis jobs. Results retain
/// input order regardless of worker completion order. Cross-contour checks
/// must run after this batch; workers do not modify XML or call PowerShell.</summary>
public static class DxfBatchAnalysis {
    /// <summary>Runs local geometry analysis using the existing concurrent scheduler.
    /// The caller must not mutate contour vertices while analysis is running.
    /// Cancellation is observed between jobs, not within an individual contour.
    /// Unexpected worker failures abort the batch rather than return partial results.</summary>
    public static DxfContourAnalysis.Result[] Run(DxfPolylineReader.Contour[] contours,
        double sagitta,double tolerance,int maxVertices,bool repair,int workers,
        CancellationToken cancellation) {
        return ConcurrentPourScheduler.Run<DxfPolylineReader.Contour,DxfContourAnalysis.Result>(
            contours,workers,delegate(DxfPolylineReader.Contour contour) {
                return DxfContourAnalysis.Analyze(contour,sagitta,tolerance,maxVertices,repair);
            },cancellation);
    }
}


/// <summary>Reads $INSUNITS from the ASCII DXF HEADER. Missing or zero
/// units require explicit user selection; unsupported units fail closed.</summary>
public static class DxfUnits {
    public static int Read(string path) {
        bool header=false,section=false,pending=false,found=false,eof=false;
        int units=0;
        using(var reader=new StreamReader(path)) {
            string line;
            while((line=reader.ReadLine())!=null) {
                string value=reader.ReadLine();
                int code;
                if(value==null||!int.TryParse(line.Trim(),NumberStyles.Integer,CultureInfo.InvariantCulture,out code))
                    throw new FormatException("Invalid DXF group pair.");
                value=value.Trim();
                if(pending) {
                    if(code!=70||!int.TryParse(value,NumberStyles.Integer,CultureInfo.InvariantCulture,out units)||units<0)
                        throw new FormatException("Invalid DXF INSUNITS.");
                    pending=false; found=true; continue;
                }
                if(section) {
                    if(code!=2) throw new FormatException("Invalid DXF section.");
                    header=value=="HEADER"; section=false; continue;
                }
                if(code==0) {
                    if(value=="SECTION") section=true;
                    if(value=="ENDSEC") header=false;
                    if(value=="EOF") { eof=true; break; }
                }
                if(header&&code==9&&value=="$INSUNITS") {
                    if(found) throw new FormatException("Duplicate DXF INSUNITS.");
                    pending=true;
                }
            }
        }
        if(!eof||pending||section) throw new FormatException("Incomplete DXF.");
        return units;
    }
    /// <summary>Returns physical inches per drawing unit. An explicit override
    /// is permitted only for unitless drawings or when matching declared units.</summary>
    public static double InchesPerUnit(int declared,int selected) {
        if(declared!=0&&selected!=0&&declared!=selected)
            throw new ArgumentException("Selected units conflict with declared DXF units.");
        switch(declared==0?selected:declared) {
            case 1:return 1.0;
            case 2:return 12.0;
            case 4:return 1.0/25.4;
            case 5:return 10.0/25.4;
            case 6:return 1000.0/25.4;
            case 8:return 0.000001;
            case 9:return 0.001;
            case 13:return 0.001/25.4;
            case 0:throw new ArgumentException("Unitless DXF requires explicit units.");
            default:throw new NotSupportedException("Unsupported DXF drawing units.");
        }
    }
}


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

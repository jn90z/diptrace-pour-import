using System;
using System.Collections.Generic;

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

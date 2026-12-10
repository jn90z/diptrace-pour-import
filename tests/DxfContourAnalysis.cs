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

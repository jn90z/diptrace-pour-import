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
                if(!repair||!DxfGapRepair.CanClose(points,tolerance,out gap)) {
                    notes.Add("Open contour requires review.");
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

using System;
using System.Threading;

/// <summary>Native DXF preflight for one explicitly selected source layer.
/// Physical tolerances are expressed in inches. Geometry remains in source
/// units until the merge engine applies its coordinate transform.</summary>
public static class DxfImportAnalysis {
    public sealed class Result {
        public readonly double InchesPerUnit;
        public readonly DxfContourAnalysis.Result[] Contours;
        public readonly DxfContourRelationships.Finding[] Relationships;
        public readonly bool CanExport;
        internal Result(double scale,DxfContourAnalysis.Result[] contours,DxfContourRelationships.Finding[] relationships) {
            InchesPerUnit=scale; Contours=contours; Relationships=relationships;
            bool allowed=contours.Length>0;
            foreach(var c in contours) if(c.Disposition=="Rejected") allowed=false;
            foreach(var r in relationships) if(r.Kind!="NearClearance") allowed=false;
            CanExport=allowed;
        }
    }
    /// <summary>Runs all local and cross-contour checks without writing files.
    /// Near-clearance findings are advisory because DipTrace applies final copper
    /// clearance during repour. Intersections and nesting are blocking.</summary>
    public static Result Run(string path,string layer,int selectedUnits,double sagittaInches,
        double repairInches,double clearanceInches,int maxVertices,bool repair,int workers,
        CancellationToken cancellation) {
        if(string.IsNullOrWhiteSpace(layer)) throw new ArgumentException("Select a source layer.");
        cancellation.ThrowIfCancellationRequested();
        double scale=DxfUnits.InchesPerUnit(DxfUnits.Read(path),selectedUnits);
        var contours=DxfPolylineReader.Read(path,layer);
        var results=DxfBatchAnalysis.Run(contours,sagittaInches/scale,repairInches/scale,maxVertices,repair,workers,cancellation);
        cancellation.ThrowIfCancellationRequested();
        var relationships=DxfContourRelationships.Check(results,clearanceInches/scale);
        cancellation.ThrowIfCancellationRequested();
        return new Result(scale,results,relationships);
    }
}

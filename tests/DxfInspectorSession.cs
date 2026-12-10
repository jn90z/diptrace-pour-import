using System;
using System.Threading;

/// <summary>Inspector state isolated from source files and UI controls.
/// All changes are transactional; callers serialize session operations.</summary>
public sealed class DxfInspectorSession {
    private readonly DxfPolylineReader.Contour[] source;
    private readonly double sagitta,tolerance,clearance;
    private readonly int budget,workers;
    private DxfContourAnalysis.Result[] current;
    private DxfContourRelationships.Finding[] relationships;
    public readonly double InchesPerUnit;

    public DxfInspectorSession(string path,string layer,int units,double sagittaInches,
        double repairInches,double clearanceInches,int maxVertices,int maxWorkers,CancellationToken token) {
        token.ThrowIfCancellationRequested();
        if(string.IsNullOrWhiteSpace(layer)) throw new ArgumentException("Select a layer.");
        if(maxWorkers<1||maxWorkers>16) throw new ArgumentOutOfRangeException("maxWorkers");
        InchesPerUnit=DxfUnits.InchesPerUnit(DxfUnits.Read(path),units);
        source=DxfPolylineReader.Read(path,layer);
        sagitta=sagittaInches/InchesPerUnit; tolerance=repairInches/InchesPerUnit;
        clearance=clearanceInches/InchesPerUnit; budget=maxVertices; workers=maxWorkers;
        Reset(token);
    }
    /// <summary>Return a defensive copy for display; no caller can mutate session geometry.</summary>
    public DxfContourAnalysis.Result GetContour(int index) {
        var r=current[index];
        return new DxfContourAnalysis.Result(r.Handle,r.Disposition,
            (DxfArcGeometry.Point[])r.Points.Clone(),new System.Collections.Generic.List<string>(r.Diagnostics));
    }
    public int Count { get { return current.Length; } }
    public bool CanExport {
        get {
            if(current.Length==0) return false;
            foreach(var c in current) if(c.Disposition=="Rejected") return false;
            foreach(var r in relationships) if(r.Kind!="NearClearance") return false;
            return true;
        }
    }
    public DxfContourRelationships.Finding[] GetRelationships() {
        return (DxfContourRelationships.Finding[])relationships.Clone();
    }
    private void Commit(DxfContourAnalysis.Result[] next,CancellationToken token) {
        token.ThrowIfCancellationRequested();
        var findings=DxfContourRelationships.Check(next,clearance);
        token.ThrowIfCancellationRequested();
        current=next; relationships=findings;
    }
    /// <summary>Restore normalized original contours without optional repairs.</summary>
    public void Reset(CancellationToken token) {
        Commit(DxfBatchAnalysis.Run(source,sagitta,tolerance,budget,false,workers,token),token);
    }
    /// <summary>Attempt every supported repair, then validate the entire layer.</summary>
    public void FixAll(CancellationToken token) {
        Commit(DxfBatchAnalysis.Run(source,sagitta,tolerance,budget,true,workers,token),token);
    }
    /// <summary>Repair one contour from its original source and recheck its neighbors.</summary>
    public void FixSelected(int index,CancellationToken token) {
        token.ThrowIfCancellationRequested();
        var next=(DxfContourAnalysis.Result[])current.Clone();
        next[index]=DxfContourAnalysis.Analyze(source[index],sagitta,tolerance,budget,true);
        Commit(next,token);
    }
}

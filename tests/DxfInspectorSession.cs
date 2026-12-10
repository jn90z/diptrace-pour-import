using System;
using System.Threading;

/// <summary>Inspector state isolated from source files and UI controls.
/// All changes are transactional; callers serialize session operations.</summary>
public sealed class DxfInspectorSession {
    private readonly DxfPolylineReader.Contour[] source;
    private readonly double sagitta,tolerance,clearance;
    private readonly int budget,workers,unitCode;
    private readonly string sourceLayer;
    private DxfContourAnalysis.Result[] current;
    private DxfContourRelationships.Finding[] relationships;
    public readonly double InchesPerUnit;

    public DxfInspectorSession(string path,string layer,int units,double sagittaInches,
        double repairInches,double clearanceInches,int maxVertices,int maxWorkers,CancellationToken token) {
        token.ThrowIfCancellationRequested();
        if(string.IsNullOrWhiteSpace(layer)) throw new ArgumentException("Select a layer.");
        if(maxWorkers<1||maxWorkers>16) throw new ArgumentOutOfRangeException("maxWorkers");
        int declared=DxfUnits.Read(path);
        InchesPerUnit=DxfUnits.InchesPerUnit(declared,units);
        unitCode=units==0?declared:units; sourceLayer=layer;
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
    public bool AllowBoundaryIntersections { get; set; }
    public bool CanExport {
        get {
            if(current.Length==0) return false;
            foreach(var c in current) if(c.Disposition=="Rejected") return false;
            foreach(var r in relationships) if(r.Kind!="NearClearance"&&!(AllowBoundaryIntersections&&r.Kind=="BoundaryIntersection")) return false;
            return true;
        }
    }
    public DxfContourRelationships.Finding[] GetRelationships() {
        return (DxfContourRelationships.Finding[])relationships.Clone();
    }
    /// <summary>Write validated linearized contours to a new ASCII DXF.
    /// The original drawing and unrelated layers are never modified.</summary>
    public void Export(string path) {
        if(!CanExport) throw new InvalidOperationException("Unresolved geometry blocks export.");
        if(sourceLayer.IndexOfAny(new char[]{'\r','\n'})>=0) throw new InvalidOperationException("Invalid layer name.");
        var culture=System.Globalization.CultureInfo.InvariantCulture;
        path=System.IO.Path.GetFullPath(path);
        string temp=System.IO.Path.Combine(System.IO.Path.GetDirectoryName(path),".pour-"+Guid.NewGuid().ToString("N")+".tmp");
        bool created=false;
        try {
        using(var stream=new System.IO.FileStream(temp,System.IO.FileMode.CreateNew,System.IO.FileAccess.Write,System.IO.FileShare.None))
        using(var writer=new System.IO.StreamWriter(stream,new System.Text.UTF8Encoding(false))) {
            created=true;
            Action<int,string> pair=(code,value)=>{writer.WriteLine(code.ToString(culture));writer.WriteLine(value);};
            pair(0,"SECTION");pair(2,"HEADER");pair(9,"$ACADVER");pair(1,"AC1015");
            pair(9,"$INSUNITS");pair(70,unitCode.ToString(culture));pair(0,"ENDSEC");
            pair(0,"SECTION");pair(2,"ENTITIES");
            for(int i=0;i<current.Length;i++) {
                var c=current[i];
                pair(0,"LWPOLYLINE");pair(5,(i+256).ToString("X",culture));
                pair(100,"AcDbEntity");pair(8,sourceLayer);pair(100,"AcDbPolyline");
                pair(90,c.Points.Length.ToString(culture));pair(70,"1");
                foreach(var p in c.Points) {pair(10,p.X.ToString("R",culture));pair(20,p.Y.ToString("R",culture));}
            }
            pair(0,"ENDSEC");pair(0,"EOF");
        }
        var check=new DxfInspectorSession(temp,sourceLayer,unitCode,sagitta*InchesPerUnit,tolerance*InchesPerUnit,clearance*InchesPerUnit,budget,workers,CancellationToken.None);
        check.AllowBoundaryIntersections=AllowBoundaryIntersections;
        if(!check.CanExport||check.Count!=Count) throw new InvalidOperationException("Staged DXF failed validation.");
        for(int i=0;i<Count;i++) {
            var a=current[i].Points; var b=check.current[i].Points;
            if(a.Length!=b.Length) throw new InvalidOperationException("Staged DXF vertex count changed.");
            for(int j=0;j<a.Length;j++) if(a[j].X!=b[j].X||a[j].Y!=b[j].Y) throw new InvalidOperationException("Staged DXF coordinates changed.");
        }
        System.IO.File.Move(temp,path);
        } finally { if(created&&System.IO.File.Exists(temp)) System.IO.File.Delete(temp); }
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

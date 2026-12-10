using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Windows.Forms;

/// <summary>Read-only contour canvas. All methods must run on the UI thread.
/// Original and current geometry share one viewport and physical scale.</summary>
public sealed class DxfInspectorView : Control {
    private DxfArcGeometry.Point[][] original = new DxfArcGeometry.Point[0][];
    private DxfContourAnalysis.Result[] current = new DxfContourAnalysis.Result[0];
    private double minX,minY,maxX,maxY;
    private int selected=-1;
    private string mode="Overlay";
    public DxfInspectorView() {
        DoubleBuffered=true;
        ResizeRedraw=true;
        BackColor=Color.FromArgb(24,35,44);
    }
    public void LoadOriginal(DxfInspectorSession session) {
        original=new DxfArcGeometry.Point[session.Count][];
        for(int i=0;i<original.Length;i++) original[i]=session.GetContour(i).Points;
        RefreshResults(session);
    }
    public void RefreshResults(DxfInspectorSession session) {
        if(session.Count!=original.Length) throw new ArgumentException("Contour count changed.");
        current=new DxfContourAnalysis.Result[session.Count];
        minX=minY=double.PositiveInfinity; maxX=maxY=double.NegativeInfinity;
        for(int i=0;i<current.Length;i++) {
            current[i]=session.GetContour(i);
            Include(original[i]); Include(current[i].Points);
        }
        Invalidate();
    }
    private void Include(DxfArcGeometry.Point[] points) {
        foreach(var p in points) {
            if(double.IsNaN(p.X)||double.IsInfinity(p.X)||double.IsNaN(p.Y)||double.IsInfinity(p.Y)) continue;
            minX=Math.Min(minX,p.X); minY=Math.Min(minY,p.Y);
            maxX=Math.Max(maxX,p.X); maxY=Math.Max(maxY,p.Y);
        }
    }
    public void SetView(string value,int index) {
        if(value!="Original"&&value!="Repaired"&&value!="Overlay") throw new ArgumentException("Unknown view.");
        mode=value; selected=index; Invalidate();
    }
    protected override void OnPaint(PaintEventArgs e) {
        base.OnPaint(e);
        if(current.Length==0||double.IsInfinity(minX)||ClientSize.Width<=24||ClientSize.Height<=24) return;
        double w=Math.Max(maxX-minX,1e-12),h=Math.Max(maxY-minY,1e-12);
        double scale=Math.Min((ClientSize.Width-24)/w,(ClientSize.Height-24)/h);
        if(double.IsInfinity(scale)||double.IsNaN(scale)||scale<=0) return;
        e.Graphics.SmoothingMode=SmoothingMode.AntiAlias;
        for(int i=0;i<current.Length;i++) {
            var r=current[i];
            Color color=r.Disposition=="Rejected"?Color.Tomato:r.Disposition=="Repaired"?Color.Gold:Color.MediumSeaGreen;
            if(mode=="Original"||mode=="Overlay") Draw(e.Graphics,original[i],scale,mode=="Overlay"?Color.SlateGray:color,i==selected,false,mode=="Overlay");
            if(mode!="Original") Draw(e.Graphics,r.Points,scale,color,i==selected,r.Disposition!="Rejected",false);
        }
    }
    private void Draw(Graphics g,DxfArcGeometry.Point[] points,double scale,Color color,bool highlight,bool close,bool dashed) {
        if(points.Length<2) return;
        var screen=new PointF[points.Length];
        for(int i=0;i<points.Length;i++) {
            double x=12+(points[i].X-minX)*scale,y=ClientSize.Height-12-(points[i].Y-minY)*scale;
            if(double.IsNaN(x)||double.IsInfinity(x)||double.IsNaN(y)||double.IsInfinity(y)) return;
            screen[i]=new PointF((float)x,(float)y);
        }
        using(var pen=new Pen(color,highlight?3f:1.4f)) {
            if(dashed) pen.DashStyle=DashStyle.Dash;
            if(close&&screen.Length>=3) g.DrawPolygon(pen,screen); else g.DrawLines(pen,screen);
        }
    }
}

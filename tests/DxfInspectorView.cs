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
    private double zoom=1,panX,panY;
    private Point dragStart;
    private bool dragging;
    private Point down;
    public event Action<int> ContourSelected;
    public void Fit() { zoom=1; panX=panY=0; Invalidate(); }
    protected override void OnMouseWheel(MouseEventArgs e) {
        base.OnMouseWheel(e);
        double next=Math.Max(0.25,Math.Min(64,zoom*Math.Pow(1.2,e.Delta/120.0)));
        double ratio=next/zoom;
        panX=e.X-ClientSize.Width/2.0-(e.X-ClientSize.Width/2.0-panX)*ratio;
        double anchor=ClientSize.Height/2.0-e.Y;
        panY=anchor-(anchor-panY)*ratio;
        zoom=next; Invalidate();
    }
    protected override void OnMouseDown(MouseEventArgs e) {
        base.OnMouseDown(e); Focus();
        if(e.Button==MouseButtons.Left||e.Button==MouseButtons.Middle) { dragging=true; down=dragStart=e.Location; Capture=true; }
    }
    protected override void OnMouseMove(MouseEventArgs e) {
        base.OnMouseMove(e);
        if(!dragging) return;
        panX+=e.X-dragStart.X; panY-=e.Y-dragStart.Y; dragStart=e.Location; Invalidate();
    }
    protected override void OnMouseUp(MouseEventArgs e) { base.OnMouseUp(e); bool click=dragging&&e.Button==MouseButtons.Left&&Math.Abs(e.X-down.X)<=3&&Math.Abs(e.Y-down.Y)<=3; dragging=false; Capture=false; if(click) Pick(e.Location); }
    protected override void OnMouseCaptureChanged(EventArgs e) { base.OnMouseCaptureChanged(e); if(!Capture) dragging=false; }
    private string mode="Overlay";
    public DxfInspectorView() {
        SetStyle(ControlStyles.Selectable,true); TabStop=true;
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
    private void Pick(Point mouse) {
        if(current.Length==0||double.IsInfinity(minX)||ClientSize.Width<=24||ClientSize.Height<=24) return;
        double scale=zoom*Math.Min((ClientSize.Width-24)/Math.Max(maxX-minX,1e-12),(ClientSize.Height-24)/Math.Max(maxY-minY,1e-12));
        if(scale<=0||double.IsInfinity(scale)||double.IsNaN(scale)) return;
        double x=(mouse.X-ClientSize.Width/2.0-panX)/scale+minX+(maxX-minX)/2,y=(ClientSize.Height/2.0-panY-mouse.Y)/scale+minY+(maxY-minY)/2;
        int best=-1; double distance=6/scale;
        for(int i=0;i<current.Length;i++) {
            var p=mode=="Original"?original[i]:current[i].Points;
            for(int j=1;j<p.Length;j++) {
                double dx=p[j].X-p[j-1].X,dy=p[j].Y-p[j-1].Y;
                double len=dx*dx+dy*dy;
                double t=len==0?0:Math.Max(0,Math.Min(1,((x-p[j-1].X)*dx+(y-p[j-1].Y)*dy)/len));
                double a=x-p[j-1].X-t*dx,b=y-p[j-1].Y-t*dy;
                double d=Math.Sqrt(a*a+b*b);
                if(d<distance){distance=d;best=i;}
            }
        }
        if(best>=0&&ContourSelected!=null) ContourSelected(best);
    }
    protected override void OnPaint(PaintEventArgs e) {
        base.OnPaint(e);
        if(current.Length==0||double.IsInfinity(minX)||ClientSize.Width<=24||ClientSize.Height<=24) return;
        double w=Math.Max(maxX-minX,1e-12),h=Math.Max(maxY-minY,1e-12);
        double scale=zoom*Math.Min((ClientSize.Width-24)/w,(ClientSize.Height-24)/h);
        if(double.IsInfinity(scale)||double.IsNaN(scale)||scale<=0) return;
        e.Graphics.SmoothingMode=SmoothingMode.AntiAlias;
        for(int i=0;i<current.Length;i++) {
            var r=current[i];
            Color color=r.Disposition=="Rejected"?Color.Tomato:r.Disposition=="Repaired"?Color.DeepSkyBlue:Color.MediumSeaGreen;
            if(mode=="Original"||mode=="Overlay") Draw(e.Graphics,original[i],scale,mode=="Overlay"?Color.SlateGray:color,i==selected,false,mode=="Overlay");
            if(mode!="Original") Draw(e.Graphics,r.Points,scale,color,i==selected,r.Disposition!="Rejected",false);
        }
    }
    private void Draw(Graphics g,DxfArcGeometry.Point[] points,double scale,Color color,bool highlight,bool close,bool dashed) {
        if(points.Length<2) return;
        var screen=new PointF[points.Length];
        for(int i=0;i<points.Length;i++) {
            double x=ClientSize.Width/2.0+panX+(points[i].X-(minX+(maxX-minX)/2))*scale,y=ClientSize.Height/2.0-panY-(points[i].Y-(minY+(maxY-minY)/2))*scale;
            if(double.IsNaN(x)||double.IsInfinity(x)||double.IsNaN(y)||double.IsInfinity(y)) return;
            screen[i]=new PointF((float)x,(float)y);
        }
        using(var pen=new Pen(color,highlight?3f:1.4f)) {
            if(dashed) pen.DashStyle=DashStyle.Dash;
            if(close&&screen.Length>=3) g.DrawPolygon(pen,screen); else g.DrawLines(pen,screen);
        }
    }
}

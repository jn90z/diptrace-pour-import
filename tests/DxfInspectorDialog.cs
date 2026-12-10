using System;
using System.Drawing;
using System.Threading;
using System.Windows.Forms;

/// <summary>Prototype modal inspector. Operations are serialized on the UI thread;
/// the session performs bulk geometry work using its bounded worker pool.</summary>
public sealed class DxfInspectorDialog : Form {
    private readonly DxfInspectorSession session;
    private readonly DxfInspectorView canvas=new DxfInspectorView();
    private readonly ListBox list=new ListBox();
    private readonly TextBox details=new TextBox();
    private readonly Label status=new Label();
    private readonly ComboBox mode=new ComboBox();
    private readonly Button export=new Button(), cancel=new Button();
    private CancellationTokenSource operation;
    private bool closePending;
    private readonly Button closeInspector=new Button();
    private readonly CheckBox allowOverlap=new CheckBox();
    private readonly Button selected=new Button(), all=new Button(), reset=new Button(), proceed=new Button();
    public DxfInspectorDialog(DxfInspectorSession value) {
        if(value==null) throw new ArgumentNullException("value");
        session=value;
        Text="DXF Geometry Inspector - development preview";
        Size=new Size(1200,800); MinimumSize=new Size(900,480);
        StartPosition=FormStartPosition.CenterParent;
        var toolbar=new FlowLayoutPanel { Dock=DockStyle.Top,Height=42,WrapContents=false };
        selected.Text="Fix Selected"; all.Text="Fix All"; reset.Text="Reset";
        proceed.Text="Continue"; proceed.AutoSize=true;
        selected.AutoSize=all.AutoSize=reset.AutoSize=true;
        mode.DropDownStyle=ComboBoxStyle.DropDownList;
        mode.Items.AddRange(new object[]{"Original","Repaired","Overlay"}); mode.SelectedIndex=2;
        var fit=new Button { Text="Fit",AutoSize=true };
        fit.Click+=(s,e)=>canvas.Fit();
        export.Text="Export repaired DXF"; export.AutoSize=true;
        export.Click+=(s,e)=>{using(var save=new SaveFileDialog { Filter="DXF drawing (*.dxf)|*.dxf", DefaultExt="dxf", AddExtension=true, OverwritePrompt=true }) { if(save.ShowDialog(this)==DialogResult.OK) Execute(()=>session.Export(save.FileName)); }};
        cancel.Text="Cancel operation"; cancel.AutoSize=true; cancel.Enabled=false;
        cancel.Click+=(s,e)=>{if(operation!=null) operation.Cancel();};
        closeInspector.Text="Close"; closeInspector.AutoSize=true;
        closeInspector.Click+=(s,e)=>{DialogResult=DialogResult.Cancel;Close();};
        allowOverlap.Text="Allow intersecting outlines"; allowOverlap.AutoSize=true;
        allowOverlap.CheckedChanged+=(s,e)=>{session.AllowBoundaryIntersections=allowOverlap.Checked;RefreshState();};
        toolbar.WrapContents=true; toolbar.Height=72;
        toolbar.Controls.AddRange(new Control[]{selected,all,reset,mode,fit,export,proceed,cancel,closeInspector,allowOverlap});
        FormClosing+=(s,e)=>{if(operation!=null){closePending=true;operation.Cancel();e.Cancel=true;}};
        var split=new SplitContainer { Dock=DockStyle.Fill,Orientation=Orientation.Vertical };
        canvas.Dock=DockStyle.Fill; split.Panel1.Controls.Add(canvas);
        Shown+=(s,e)=>{split.SplitterDistance=(int)(split.ClientSize.Width*0.72);};
        list.Dock=DockStyle.Top; list.Height=180;
        details.Dock=DockStyle.Fill; details.Multiline=true; details.ReadOnly=true; details.ScrollBars=ScrollBars.Vertical;
        split.Panel2.Controls.Add(details); split.Panel2.Controls.Add(list);
        status.Dock=DockStyle.Bottom; status.Height=28;
        Controls.Add(split); Controls.Add(toolbar); Controls.Add(status);
        canvas.LoadOriginal(session);
        canvas.ContourSelected+=i=>{if(operation==null&&i>=0&&i<list.Items.Count) list.SelectedIndex=i;};
        selected.Click+=(s,e)=>{int index=list.SelectedIndex; RunRepair(t=>session.FixSelected(index,t));};
        all.Click+=(s,e)=>RunRepair(t=>session.FixAll(t));
        reset.Click+=(s,e)=>RunRepair(t=>session.Reset(t));
        proceed.Click+=(s,e)=>{if(session.CanExport){DialogResult=DialogResult.OK;Close();}};
        list.SelectedIndexChanged+=(s,e)=>ShowSelection();
        mode.SelectedIndexChanged+=(s,e)=>ShowSelection();
        RefreshState();
    }
    private async void RunRepair(Action<CancellationToken> action) {
        if(operation!=null) return;
        operation=new CancellationTokenSource();
        var token=operation.Token;
        selected.Enabled=all.Enabled=reset.Enabled=export.Enabled=proceed.Enabled=list.Enabled=mode.Enabled=false;
        allowOverlap.Enabled=false; cancel.Enabled=true; UseWaitCursor=true; status.Text="Analyzing geometry...";
        int before=0; for(int i=0;i<session.Count;i++) if(session.GetContour(i).Disposition=="Rejected") before++;
        string outcome="";
        try {
            await System.Threading.Tasks.Task.Run(()=>action(token),token);
            int after=0; for(int i=0;i<session.Count;i++) if(session.GetContour(i).Disposition=="Rejected") after++;
            outcome=string.Format("Operation completed. Rejected before: {0}; after: {1}. {2}",before,after,after==before&&after>0?"No additional contours could be safely repaired. Inspect diagnostics.":"");
        } catch(OperationCanceledException) {
            outcome="Operation canceled.";
        } catch(Exception ex) {
            MessageBox.Show(this,ex.Message,"Geometry operation failed",MessageBoxButtons.OK,MessageBoxIcon.Error);
        } finally {
            operation.Dispose(); operation=null;
            allowOverlap.Enabled=true; cancel.Enabled=false; UseWaitCursor=false;
            all.Enabled=reset.Enabled=list.Enabled=mode.Enabled=true;
            if(closePending){DialogResult=DialogResult.Cancel;Close();}
            else { RefreshState();
            if(!string.IsNullOrEmpty(outcome)) MessageBox.Show(this,outcome,"Geometry repair result",MessageBoxButtons.OK,MessageBoxIcon.Information); }
        }
    }
    private void Execute(Action action) {
        UseWaitCursor=true;
        try { action(); RefreshState(); }
        catch(Exception ex) { MessageBox.Show(this,ex.Message,"Geometry operation failed",MessageBoxButtons.OK,MessageBoxIcon.Error); }
        finally { UseWaitCursor=false; }
    }
    private void RefreshState() {
        int previous=list.SelectedIndex,valid=0,repaired=0,rejected=0;
        var blocked=new System.Collections.Generic.HashSet<int>();
        int conflicts=0;
        foreach(var r in session.GetRelationships()) if(r.Kind!="NearClearance"&&!(session.AllowBoundaryIntersections&&r.Kind=="BoundaryIntersection")){blocked.Add(r.First);blocked.Add(r.Second);conflicts++;}
        list.BeginUpdate();
        try {
            list.Items.Clear();
            for(int i=0;i<session.Count;i++) {
                var c=session.GetContour(i);
                list.Items.Add(c.Handle+" - "+c.Disposition+(blocked.Contains(i)?" [CONFLICT]":""));
                if(c.Disposition=="Accepted") valid++; else if(c.Disposition=="Repaired") repaired++; else rejected++;
            }
            if(session.Count>0) list.SelectedIndex=Math.Max(0,Math.Min(previous,session.Count-1));
        } finally {list.EndUpdate();}
        canvas.RefreshResults(session);
        status.Text=string.Format("Valid: {0}   Repaired: {1}   Rejected: {2}   Blocking pairs: {3}   Layer: {4}",valid,repaired,rejected,conflicts,session.CanExport?(session.AllowBoundaryIntersections?"passed (overlap allowed)":"passed"):"blocked");
        proceed.Enabled=session.CanExport; export.Enabled=session.CanExport;
        ShowSelection();
    }
    private void ShowSelection() {
        int i=list.SelectedIndex;
        selected.Enabled=i>=0;
        canvas.SetView((string)mode.SelectedItem,i);
        if(i<0){details.Clear();return;}
        var c=session.GetContour(i);
        var lines=new System.Collections.Generic.List<string>();
        lines.Add("Handle: "+c.Handle); lines.Add("Status: "+c.Disposition); lines.Add("Vertices: "+c.Points.Length);
        if(c.Points.Length>1) { var a=c.Points[0]; var b=c.Points[c.Points.Length-1]; double dx=a.X-b.X,dy=a.Y-b.Y; double gap=Math.Sqrt(dx*dx+dy*dy)*session.InchesPerUnit; lines.Add(string.Format("First/last vertex distance: {0:G6} in ({1:G6} mil)",gap,gap*1000)); }
        lines.AddRange(c.Diagnostics);
        foreach(var r in session.GetRelationships())
            if(r.First==i||r.Second==i) lines.Add(r.Kind+" - contour indices "+r.First+", "+r.Second);
        lines.Add(""); lines.Add("Layer-wide outline conflicts (review before repour):");
        foreach(var r in session.GetRelationships()) if(r.Kind!="NearClearance") lines.Add(r.Kind+": "+session.GetContour(r.First).Handle+" / "+session.GetContour(r.Second).Handle);
        details.Lines=lines.ToArray();
    }
}

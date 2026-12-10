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
    private readonly Button export=new Button();
    private readonly Button selected=new Button(), all=new Button(), reset=new Button(), proceed=new Button();
    public DxfInspectorDialog(DxfInspectorSession value) {
        if(value==null) throw new ArgumentNullException("value");
        session=value;
        Text="DXF Geometry Inspector — development preview";
        Size=new Size(1000,700); MinimumSize=new Size(720,480);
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
        toolbar.Controls.AddRange(new Control[]{selected,all,reset,mode,fit,export,proceed});
        var split=new SplitContainer { Dock=DockStyle.Fill,Orientation=Orientation.Vertical };
        canvas.Dock=DockStyle.Fill; split.Panel1.Controls.Add(canvas);
        list.Dock=DockStyle.Top; list.Height=220;
        details.Dock=DockStyle.Fill; details.Multiline=true; details.ReadOnly=true; details.ScrollBars=ScrollBars.Vertical;
        split.Panel2.Controls.Add(details); split.Panel2.Controls.Add(list);
        status.Dock=DockStyle.Bottom; status.Height=28;
        Controls.Add(split); Controls.Add(toolbar); Controls.Add(status);
        canvas.LoadOriginal(session);
        selected.Click+=(s,e)=>Execute(()=>session.FixSelected(list.SelectedIndex,CancellationToken.None));
        all.Click+=(s,e)=>Execute(()=>session.FixAll(CancellationToken.None));
        reset.Click+=(s,e)=>Execute(()=>session.Reset(CancellationToken.None));
        proceed.Click+=(s,e)=>{if(session.CanExport){DialogResult=DialogResult.OK;Close();}};
        list.SelectedIndexChanged+=(s,e)=>ShowSelection();
        mode.SelectedIndexChanged+=(s,e)=>ShowSelection();
        RefreshState();
    }
    private void Execute(Action action) {
        UseWaitCursor=true;
        try { action(); RefreshState(); }
        catch(Exception ex) { MessageBox.Show(this,ex.Message,"Geometry operation failed",MessageBoxButtons.OK,MessageBoxIcon.Error); }
        finally { UseWaitCursor=false; }
    }
    private void RefreshState() {
        int previous=list.SelectedIndex,valid=0,repaired=0,rejected=0;
        list.BeginUpdate();
        try {
            list.Items.Clear();
            for(int i=0;i<session.Count;i++) {
                var c=session.GetContour(i);
                list.Items.Add(c.Handle+" — "+c.Disposition);
                if(c.Disposition=="Accepted") valid++; else if(c.Disposition=="Repaired") repaired++; else rejected++;
            }
            if(session.Count>0) list.SelectedIndex=Math.Max(0,Math.Min(previous,session.Count-1));
        } finally {list.EndUpdate();}
        canvas.RefreshResults(session);
        status.Text=string.Format("Valid: {0}   Repaired: {1}   Rejected: {2}   Layer validation: {3}",valid,repaired,rejected,session.CanExport?"passed":"blocked");
        proceed.Enabled=session.CanExport; export.Enabled=session.CanExport;
        ShowSelection();
    }
    private void ShowSelection() {
        int i=list.SelectedIndex;
        selected.Enabled=i>=0;
        canvas.SetView((string)mode.SelectedItem,i);
        if(i<0){details.Clear();return;}
        var c=session.GetContour(i);
        var lines=new System.Collections.Generic.List<string>(c.Diagnostics);
        foreach(var r in session.GetRelationships())
            if(r.First==i||r.Second==i) lines.Add(r.Kind+" — contour indices "+r.First+", "+r.Second);
        details.Lines=lines.ToArray();
    }
}

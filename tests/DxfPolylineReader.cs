using System;
using System.IO;
using System.Globalization;
using System.Collections.Generic;

/// <summary>Reads selected model-space LWPOLYLINE entities from ASCII DXF.
/// Unsupported geometry is not converted by this prototype.</summary>
public static class DxfPolylineReader {
    public sealed class Vertex {
        public readonly double X,Y,Bulge;
        public Vertex(double x,double y,double bulge) { X=x; Y=y; Bulge=bulge; }
    }
    public sealed class Contour {
        public readonly string Handle,Layer;
        public readonly bool Closed;
        public readonly Vertex[] Vertices;
        internal Contour(string handle,string layer,bool closed,Vertex[] vertices) {
            Handle=handle; Layer=layer; Closed=closed; Vertices=vertices;
        }
    }
    private static double Number(string value) {
        double n;
        if (!double.TryParse(value,NumberStyles.Float,CultureInfo.InvariantCulture,out n)
            || double.IsNaN(n)||double.IsInfinity(n)) throw new FormatException("Invalid DXF coordinate.");
        return n;
    }
    /// <summary>Extracts vertices in source order. Bulge belongs to the outgoing edge.
    /// Rejects non-default extrusion, elevation, widths and inconsistent vertex counts.
    /// Does not close, repair or tessellate the original contour.</summary>
    public static Contour[] Read(string path,string selectedLayer) { return Read(path,selectedLayer,new List<string>()); }
    public static Contour[] Read(string path,string selectedLayer,List<string> ignored) {
        if (String.IsNullOrWhiteSpace(selectedLayer)) throw new ArgumentException("Select a DXF layer.");
        var output=new List<Contour>();
        var fields=new List<KeyValuePair<int,string>>();
        bool entities=false,pending=false,eof=false;
        string entity=null;
        Action flush=delegate {
            if (entity==null) return;
            string layer="0",handle=""; bool paper=false,closed=false;
            foreach(var f in fields) {
                if(f.Key==8) layer=f.Value;
                if(f.Key==5) handle=f.Value;
                if(f.Key==67 && f.Value!="0") paper=true;
                if(f.Key==410 && !f.Value.Equals("Model",StringComparison.OrdinalIgnoreCase)) paper=true;
            }
            if(paper || !layer.Equals(selectedLayer,StringComparison.OrdinalIgnoreCase)) return;
            if(entity=="DIMENSION"||entity=="TEXT"||entity=="MTEXT"||entity=="LEADER"||entity=="MLEADER"||entity=="TOLERANCE") { ignored.Add(entity+" ("+handle+")"); return; }
            if(entity!="LWPOLYLINE") throw new NotSupportedException("Unsupported selected-layer entity: "+entity+" ("+handle+")");
            var vertices=new List<Vertex>();
            double x=0,y=0,b=0; bool hasX=false,hasY=false;
            int declared=-1;
            Action vertex=delegate {
                if(!hasX) return;
                if(!hasY) throw new FormatException("Missing Y coordinate: "+handle);
                vertices.Add(new Vertex(x,y,b)); hasX=false; hasY=false; b=0;
            };
            foreach(var f in fields) {
                switch(f.Key) {
                    case 90: declared=int.Parse(f.Value,CultureInfo.InvariantCulture); break;
                    case 70: closed=(int.Parse(f.Value,CultureInfo.InvariantCulture)&1)!=0; break;
                    case 10: vertex(); x=Number(f.Value); hasX=true; break;
                    case 20: if(!hasX||hasY) throw new FormatException("Unexpected Y coordinate: "+handle); y=Number(f.Value); hasY=true; break;
                    case 42: if(!hasX) throw new FormatException("Unexpected bulge: "+handle); b=Number(f.Value); break;
                    case 38: case 39: case 40: case 41: case 43: case 210: case 220:
                        if(Number(f.Value)!=0) throw new NotSupportedException("Unsupported elevation, width or extrusion: "+handle); break;
                    case 230: if(Number(f.Value)!=1) throw new NotSupportedException("Unsupported extrusion: "+handle); break;
                }
            }
            vertex();
            if(declared!=vertices.Count || vertices.Count<2) throw new FormatException("Invalid vertex count: "+handle);
            output.Add(new Contour(handle,layer,closed,vertices.ToArray()));
        };
        using(var reader=new StreamReader(path,true)) {
            string line;
            while((line=reader.ReadLine())!=null) {
                string value=reader.ReadLine(); int code;
                if(value==null||!int.TryParse(line.Trim(),NumberStyles.Integer,CultureInfo.InvariantCulture,out code))
                    throw new FormatException("Invalid DXF group-code pair.");
                value=value.Trim();
                if(code==999) continue;
                if(pending) {
                    if(code!=2) throw new FormatException("Missing section name.");
                    entities=value=="ENTITIES"; pending=false; continue;
                }
                if(code==0) {
                    flush(); fields.Clear(); entity=null;
                    if(value=="SECTION") { pending=true; entities=false; }
                    else if(value=="ENDSEC") entities=false;
                    else if(value=="EOF") { eof=true; break; }
                    else if(entities) entity=value;
                } else if(entity!=null) fields.Add(new KeyValuePair<int,string>(code,value));
            }
        }
        if(!eof||entities||pending) throw new FormatException("Incomplete DXF.");
        return output.ToArray();
    }
}

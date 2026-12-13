using System;
using System.Collections.Generic;
using System.Globalization;
using System.Xml;

namespace CopperPourGeneration {
    // Read-only trace seed inventory. Does not generate or approve copper pours.
    public static class TraceInventory {
        private static double Number(XmlElement e, string name) {
            double value;
            if (!Double.TryParse(e.GetAttribute(name), NumberStyles.Float,
                CultureInfo.InvariantCulture, out value) || !TraceSeed.Finite(value))
                throw new FormatException("Invalid "+name);
            return value;
        }
        public static TraceSeed[] Read(string path, string layer, double arcTolerance,
            Func<double,double,double,double,double,double,double,double[]> subdivide) {
            if (String.IsNullOrEmpty(layer) || !TraceSeed.Finite(arcTolerance) || arcTolerance<=0)
                throw new ArgumentException("Invalid layer or tolerance");
            var settings=new XmlReaderSettings { DtdProcessing=DtdProcessing.Prohibit, XmlResolver=null };
            var doc=new XmlDocument { XmlResolver=null };
            using(var reader=XmlReader.Create(path,settings)) doc.Load(reader);
            if(doc.DocumentElement==null || doc.DocumentElement.Name!="Source" ||
                doc.DocumentElement.GetAttribute("Type")!="DipTrace-PCB" ||
                doc.SelectSingleNode("/Source/Board")==null)
                throw new FormatException("Expected DipTrace PCB XML");
            var results=new List<TraceSeed>();
            var ids=new HashSet<string>(StringComparer.Ordinal);
            foreach(XmlElement net in doc.SelectNodes("/Source/Board/Nets/Net")) {
                string id=net.GetAttribute("Id");
                if(id.Length==0 || !ids.Add(id)) throw new FormatException("Invalid or duplicate net ID");
                foreach(XmlElement trace in net.SelectNodes("Traces/Trace")) {
                    XmlNodeList points=trace.SelectNodes("Points/Point");
                    if(points.Count<2) throw new FormatException("Incomplete trace");
                    for(int i=1;i<points.Count;i++) {
                        var a=(XmlElement)points[i-1];
                        var b=(XmlElement)points[i];
                        var end=b;
                        string lay=b.GetAttribute("Lay");
                        if(lay.Length==0) throw new FormatException("Missing segment layer");
                        bool arc=b.GetAttribute("Arc")=="Y";
                        if(arc) {
                            if(++i>=points.Count) throw new FormatException("Incomplete arc");
                            end=(XmlElement)points[i];
                            foreach(string attr in new[]{"Lay","Width","Jumper"})
                                if(b.GetAttribute(attr)!=end.GetAttribute(attr))
                                    throw new FormatException("Arc changes segment attributes");
                            if(end.GetAttribute("Arc")=="Y") throw new FormatException("Nested arc marker");
                        }
                        if(lay!=layer) continue;
                        string jumper=b.GetAttribute("Jumper");
                        if(jumper!="" && jumper!="0") throw new NotSupportedException("Jumper on selected layer");
                        double width=Number(b,"Width");
                        double ax=Number(a,"X"), ay=Number(a,"Y"), bx=Number(b,"X"), by=Number(b,"Y");
                        double[] xy;
                        if(arc) {
                            if(subdivide==null) throw new NotSupportedException("Arc subdivision required");
                            xy=subdivide(ax,ay,bx,by,Number(end,"X"),Number(end,"Y"),arcTolerance);
                            if(xy==null || xy.Length<4 || xy.Length%2!=0 ||
                                xy[0]!=ax || xy[1]!=ay ||
                                xy[xy.Length-2]!=Number(end,"X") || xy[xy.Length-1]!=Number(end,"Y"))
                                throw new FormatException("Invalid arc subdivision");
                            // Expand chord surface by sagitta allowance on each side.
                            width+=2*arcTolerance;
                        } else xy=new[]{ax,ay,bx,by};
                        for(int j=2;j<xy.Length;j+=2)
                            results.Add(new TraceSeed(id,xy[j-2],xy[j-1],xy[j],xy[j+1],width));
                    }
                }
            }
            return results.ToArray();
        }
    }
}

using System;
using System.IO;
using System.Text;
using System.Globalization;
using System.Collections.Generic;
namespace CopperPourGeneration {
    public static class PreviewDxf {
        private static void Pair(TextWriter w,int code,string value) {
            w.WriteLine(code.ToString(CultureInfo.InvariantCulture)); w.WriteLine(value);
        }
        private static string Num(double v) { return v.ToString("R",CultureInfo.InvariantCulture); }
        public static void Write(string path,CopperRectangle[] rectangles,int units,string side) {
            if(rectangles==null) throw new ArgumentNullException("rectangles");
            var contours=new List<CopperContour>();
            foreach(var r in rectangles) {
                if(r==null||r.Left>=r.Right||r.Bottom>=r.Top) throw new ArgumentException("Invalid rectangle");
                contours.Add(new CopperContour(r.Net,new[]{r.Left,r.Bottom,r.Right,r.Bottom,r.Right,r.Top,r.Left,r.Top},false));
            }
            WriteContours(path,contours.ToArray(),units,side);
        }
        public static void WriteContours(string path,CopperContour[] contours,int units,string side) {
            WriteContoursCore(path,contours,units,side,false,false);
        }
        public static void WriteVectorPreview(string path,CopperContour[] contours,int units,string side) {
            WriteContoursCore(path,contours,units,side,true,false);
        }
        public static void WritePathFirstPreview(string path,CopperContour[] contours,int units,string side) {
            WriteContoursCore(path,contours,units,side,true,true);
        }
        private static void WriteContoursCore(string path,CopperContour[] contours,int units,string side,bool allowDiagonal,bool allowArbitrary)  {
            if(contours==null || contours.Length==0 || (units!=1&&units!=4) ||
                (side!="TOP"&&side!="BOTTOM")) throw new ArgumentException("Invalid preview settings");
            var layers=new SortedSet<string>(StringComparer.Ordinal);
            foreach(var r in contours) {
                if(r==null||String.IsNullOrEmpty(r.Net)||r.IsHole||r.XY==null)
                    throw new ArgumentException("Invalid contour or internal hole");
                new PolygonPadSeed(r.Net,"preview",r.XY);
                double area=0;
                for(int i=0;i<r.XY.Length;i+=2) {
                    int j=(i+2)%r.XY.Length;
                    double dx=Math.Abs(r.XY[i]-r.XY[j]),dy=Math.Abs(r.XY[i+1]-r.XY[j+1]);
                    if(!allowArbitrary&&dx!=0&&dy!=0&&(!allowDiagonal||Math.Abs(dx-dy)>1e-9*Math.Max(dx,dy)))
                        throw new ArgumentException("Unsupported contour edge");
                    area+=r.XY[i]*r.XY[j+1]-r.XY[j]*r.XY[i+1];
                }
                if(area<=0||!TraceSeed.Finite(area)) throw new ArgumentException("Invalid exterior orientation");
                foreach(char c in r.Net) if(c<'0'||c>'9') throw new ArgumentException("Expected numeric DipTrace net ID");
                layers.Add("PREVIEW_"+side+"_NET"+r.Net);
            }
            using(var fs=new FileStream(path,FileMode.CreateNew,FileAccess.Write))
            using(var w=new StreamWriter(fs,Encoding.ASCII)) {
                Pair(w,0,"SECTION");Pair(w,2,"HEADER");
                Pair(w,9,"$ACADVER");Pair(w,1,"AC1015");
                Pair(w,9,"$INSUNITS");Pair(w,70,units.ToString(CultureInfo.InvariantCulture));
                Pair(w,0,"ENDSEC");
                Pair(w,0,"SECTION");Pair(w,2,"TABLES");
                Pair(w,0,"TABLE");Pair(w,2,"LAYER");Pair(w,70,(layers.Count+1).ToString(CultureInfo.InvariantCulture));
                Pair(w,0,"LAYER");Pair(w,2,"0");Pair(w,70,"0");Pair(w,62,"7");Pair(w,6,"CONTINUOUS");
                foreach(string layer in layers) {
                    Pair(w,0,"LAYER");Pair(w,2,layer);Pair(w,70,"0");Pair(w,62,"7");Pair(w,6,"CONTINUOUS");
                }
                Pair(w,0,"ENDTAB");Pair(w,0,"ENDSEC");
                Pair(w,0,"SECTION");Pair(w,2,"ENTITIES");
                foreach(var r in contours) {
                    Pair(w,0,"LWPOLYLINE");Pair(w,100,"AcDbEntity");Pair(w,8,"PREVIEW_"+side+"_NET"+r.Net);
                    Pair(w,100,"AcDbPolyline");Pair(w,90,(r.XY.Length/2).ToString(CultureInfo.InvariantCulture));Pair(w,70,"1");
                    double[] xy=r.XY;
                    for(int i=0;i<xy.Length;i+=2) {Pair(w,10,Num(xy[i]));Pair(w,20,Num(xy[i+1]));}
                }
                Pair(w,0,"ENDSEC");Pair(w,0,"EOF");
            }
        }
    }
}

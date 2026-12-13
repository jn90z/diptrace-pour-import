using System;
using System.Collections.Generic;

namespace CopperPourGeneration {
    // Exact rounded rectangle, circle and capsule distance in local coordinates.
    public class PadSeed {
        public readonly string Net, Key;
        public readonly double X,Y,Width,Height,Angle,Radius;
        public PadSeed(string net,string key,double x,double y,double width,double height,double angle) : this(net,key,x,y,width,height,angle,0) {}
        public PadSeed(string net,string key,double x,double y,double width,double height,double angle,double radius) {
            if(String.IsNullOrEmpty(net)||String.IsNullOrEmpty(key)||
                !TraceSeed.Finite(x)||!TraceSeed.Finite(y)||!TraceSeed.Finite(width)||
                !TraceSeed.Finite(height)||!TraceSeed.Finite(angle)||width<=0||height<=0||!TraceSeed.Finite(radius)||radius<0||radius>Math.Min(width,height)/2)
                throw new ArgumentException("Invalid pad seed");
            Net=net;Key=key;X=x;Y=y;Width=width;Height=height;Angle=angle;Radius=radius;
        }
        public virtual double Distance(double x,double y) {
            double c=Math.Cos(Angle),s=Math.Sin(Angle),dx=x-X,dy=y-Y;
            double u=Math.Max(0,Math.Abs(dx*c+dy*s)-Width/2+Radius);
            double v=Math.Max(0,Math.Abs(-dx*s+dy*c)-Height/2+Radius);
            return Math.Max(0,Math.Sqrt(u*u+v*v)-Radius);
        }
    }
    // Straight-edged simple polygon in world coordinates. The union of
    // multiple terminal surfaces is represented by multiple same-net seeds.
    public sealed class PolygonPadSeed : PadSeed {
        private readonly double[] xy;
        public PolygonPadSeed(string net,string key,double[] ring)
            : base(net,key,0,0,1,1,0) {
            if(ring==null || ring.Length<6 || ring.Length%2!=0)
                throw new ArgumentException("Invalid polygon ring");
            xy=(double[])ring.Clone();
            double area=0;
            int n=xy.Length/2;
            for(int i=0;i<n;i++) {
                int j=(i+1)%n;
                if(!TraceSeed.Finite(xy[2*i]) || !TraceSeed.Finite(xy[2*i+1]) ||
                   (xy[2*i]==xy[2*j] && xy[2*i+1]==xy[2*j+1]))
                    throw new ArgumentException("Invalid polygon vertex");
                area+=xy[2*i]*xy[2*j+1]-xy[2*j]*xy[2*i+1];
            }
            if(!TraceSeed.Finite(area)||area==0) throw new ArgumentException("Degenerate polygon");
            for(int i=0;i<n;i++) for(int j=i+1;j<n;j++) {
                if(j==i+1 || (i==0 && j==n-1)) continue;
                if(Intersects(i,(i+1)%n,j,(j+1)%n))
                    throw new ArgumentException("Self-intersecting polygon");
            }
        }
        private double Cross(int a,int b,int c) {
            return (xy[2*b]-xy[2*a])*(xy[2*c+1]-xy[2*a+1])-
                   (xy[2*b+1]-xy[2*a+1])*(xy[2*c]-xy[2*a]);
        }
        private bool On(int a,int b,int c) {
            return xy[2*c]>=Math.Min(xy[2*a],xy[2*b]) && xy[2*c]<=Math.Max(xy[2*a],xy[2*b]) &&
                   xy[2*c+1]>=Math.Min(xy[2*a+1],xy[2*b+1]) && xy[2*c+1]<=Math.Max(xy[2*a+1],xy[2*b+1]);
        }
        private bool Intersects(int a,int b,int c,int d) {
            double p=Cross(a,b,c),q=Cross(a,b,d),r=Cross(c,d,a),s=Cross(c,d,b);
            return (p==0&&On(a,b,c))||(q==0&&On(a,b,d))||(r==0&&On(c,d,a))||(s==0&&On(c,d,b))||
                   ((p>0&&q<0||p<0&&q>0)&&(r>0&&s<0||r<0&&s>0));
        }
        public override double Distance(double x,double y) {
            bool inside=false; double best=Double.PositiveInfinity;
            int n=xy.Length/2;
            for(int i=0;i<n;i++) {
                int j=(i+1)%n;
                double ax=xy[2*i],ay=xy[2*i+1],bx=xy[2*j],by=xy[2*j+1];
                double dx=bx-ax,dy=by-ay;
                double t=Math.Max(0,Math.Min(1,((x-ax)*dx+(y-ay)*dy)/(dx*dx+dy*dy)));
                double u=x-ax-t*dx,v=y-ay-t*dy;
                best=Math.Min(best,u*u+v*v);
                if((ay>y)!=(by>y) && x<ax+(y-ay)*dx/dy) inside=!inside;
            }
            return inside?0:Math.Sqrt(best);
        }
    }
    public static class CopperTerritory {
        public static string Nearest(TraceSeed[] traces,PadSeed[] pads,double x,double y,double tolerance) {
            if(traces==null||pads==null||!TraceSeed.Finite(x)||!TraceSeed.Finite(y)||
                !TraceSeed.Finite(tolerance)||tolerance<0) throw new ArgumentException();
            var distances=new Dictionary<string,double>(StringComparer.Ordinal);
            foreach(var t in traces) Record(distances,t.Net,t.Distance(x,y));
            foreach(var p in pads) Record(distances,p.Net,p.Distance(x,y));
            string owner=null;double best=Double.PositiveInfinity;
            foreach(var pair in distances)
                if(pair.Value<best) {owner=pair.Key;best=pair.Value;}
            foreach(var pair in distances)
                if(pair.Key!=owner && pair.Value-best<=tolerance) return null;
            return owner;
        }
        private static void Record(Dictionary<string,double> d,string net,double distance) {
            double previous;
            if(!d.TryGetValue(net,out previous)||distance<previous) d[net]=distance;
        }
    }
}

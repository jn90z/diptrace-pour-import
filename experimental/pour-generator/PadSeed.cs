using System;
using System.Collections.Generic;

namespace CopperPourGeneration {
    // Exact rounded rectangle, circle and capsule distance in local coordinates.
    public sealed class PadSeed {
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
        public double Distance(double x,double y) {
            double c=Math.Cos(Angle),s=Math.Sin(Angle),dx=x-X,dy=y-Y;
            double u=Math.Max(0,Math.Abs(dx*c+dy*s)-Width/2+Radius);
            double v=Math.Max(0,Math.Abs(-dx*s+dy*c)-Height/2+Radius);
            return Math.Max(0,Math.Sqrt(u*u+v*v)-Radius);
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

using System;
using System.Collections.Generic;
namespace CopperPourGeneration {
    public sealed class RadialPlan {
        public readonly string[] Nets;
        public readonly double[] Angles;
        internal RadialPlan(string[] nets,double[] angles){Nets=nets;Angles=angles;}
    }
    public static class RadialPlanner {
        private const double Tau=2*Math.PI;
        private sealed class Envelope {
            public string Net; public double Reference,Low,High;
        }
        // Conservative angular envelopes. Bounding disks contain each
        // physical seed plus half the requested separator gap.
        // Interleaved nets, central copper and polygon pads are unsupported.
        public static RadialPlan Plan(double cx,double cy,TraceSeed[] traces,PadSeed[] pads,double gap){
            if(!TraceSeed.Finite(cx)||!TraceSeed.Finite(cy)||traces==null||pads==null||
                !TraceSeed.Finite(gap)||gap<=0)throw new ArgumentException("Invalid radial planning parameters");
            var envelopes=new Dictionary<string,Envelope>(StringComparer.Ordinal);
            foreach(var t in traces){
                if(t==null)throw new ArgumentException("Missing trace");
                double dx=t.BX-t.AX,dy=t.BY-t.AY;
                if(!Add(envelopes,t.Net,(t.AX+t.BX)/2-cx,(t.AY+t.BY)/2-cy,
                    Math.Sqrt(dx*dx+dy*dy)/2+t.Width/2+gap/2))return null;
            }
            foreach(var p in pads){
                if(p==null)throw new ArgumentException("Missing pad");
                if(p is PolygonPadSeed)return null;
                if(!Add(envelopes,p.Net,p.X-cx,p.Y-cy,Math.Sqrt(p.Width*p.Width+p.Height*p.Height)/2+gap/2))return null;
            }
            if(envelopes.Count<2)return null;
            var list=new List<Envelope>(envelopes.Values);
            foreach(var e in list){
                double mid=(e.Low+e.High)/2;
                double shift=Normalize(mid)-mid;
                e.Low+=shift;e.High+=shift;
            }
            list.Sort((a,b)=>{int c=(a.Low+a.High).CompareTo(b.Low+b.High);return c!=0?c:String.CompareOrdinal(a.Net,b.Net);});
            int n=list.Count;
            var nets=new string[n];var angles=new double[n];
            for(int i=0;i<n;i++){
                var cur=list[i];var prev=list[(i+n-1)%n];
                double prevHigh=prev.High-(i==0?Tau:0);
                if(cur.Low<=prevHigh)return null;
                angles[i]=(cur.Low+prevHigh)/2;
                nets[i]=cur.Net;
            }
            for(int i=0;i<n;i++){
                double next=i+1<n?angles[i+1]:angles[0]+Tau;
                if(next<=angles[i]||next-angles[i]>Math.PI+1e-12)return null;
            }
            return new RadialPlan(nets,angles);
        }
        private static bool Add(Dictionary<string,Envelope> map,string net,double x,double y,double radius){
            double d=Math.Sqrt(x*x+y*y);
            if(!TraceSeed.Finite(d)||!TraceSeed.Finite(radius)||d<=radius)return false;
            double a=Math.Atan2(y,x),spread=Math.Asin(radius/d);
            Envelope e;
            if(!map.TryGetValue(net,out e)){
                e=new Envelope{Net=net,Reference=a,Low=a-spread,High=a+spread};map.Add(net,e);
            }else{
                a=e.Reference+Normalize(a-e.Reference+Math.PI)-Math.PI;
                e.Low=Math.Min(e.Low,a-spread);e.High=Math.Max(e.High,a+spread);
            }
            return e.High-e.Low<Math.PI;
        }
        private static double Normalize(double a){a%=Tau;return a<0?a+Tau:a;}
    }
}

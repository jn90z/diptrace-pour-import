using System;
using System.Collections.Generic;
namespace CopperPourGeneration {
    public static class ConvexPartition {
        private sealed class Seed {
            public double X,Y,R;
            public Seed(double x,double y,double r){X=x;Y=y;R=r;}
        }
        private sealed class Cut {
            public double X,Y,Offset;
            public Cut(double x,double y,double o){X=x;Y=y;Offset=o;}
        }
        // Convex board prototype. Every net pair must admit a separating
        // support line; otherwise return null, not a partial territory.
        public static CopperContour[] Build(double[] domain,TraceSeed[] traces,PadSeed[] pads,double gap){
            if(domain==null||traces==null||pads==null||!TraceSeed.Finite(gap)||gap<=0)
                throw new ArgumentException("Invalid partition input");
            new PolygonPadSeed("domain","domain",domain);
            int n=domain.Length/2;
            for(int i=0;i<n;i++){
                int j=(i+1)%n,k=(i+2)%n;
                double cross=(domain[2*j]-domain[2*i])*(domain[2*k+1]-domain[2*j+1])-
                    (domain[2*j+1]-domain[2*i+1])*(domain[2*k]-domain[2*j]);
                if(cross<0)return null;
            }
            var map=new SortedDictionary<string,List<Seed>>(StringComparer.Ordinal);
            foreach(var t in traces){
                Add(map,t.Net,new Seed(t.AX,t.AY,t.Width/2));
                Add(map,t.Net,new Seed(t.BX,t.BY,t.Width/2));
            }
            foreach(var p in pads){
                if(p is PolygonPadSeed)return null;
                Add(map,p.Net,new Seed(p.X,p.Y,Math.Sqrt(p.Width*p.Width+p.Height*p.Height)/2));
            }
            if(map.Count<2||map.Count>256)return null;
            var nets=new List<string>(map.Keys);
            var cuts=new List<Cut>[nets.Count];
            for(int i=0;i<cuts.Length;i++)cuts[i]=new List<Cut>();
            for(int i=0;i<nets.Count;i++)for(int j=i+1;j<nets.Count;j++){
                var a=map[nets[i]];var b=map[nets[j]];
                double best=Double.NegativeInfinity,nx=0,ny=0,offset=0;
                // Prefer horizontal/vertical/45-degree separators, then
                // test other orientations at five-degree increments.
                for(int k=0;k<72;k++){
                    double angle=k*Math.PI/36,x=Math.Cos(angle),y=Math.Sin(angle);
                    double hi=Double.NegativeInfinity,lo=Double.PositiveInfinity;
                    foreach(var s in a)hi=Math.Max(hi,s.X*x+s.Y*y+s.R);
                    foreach(var s in b)lo=Math.Min(lo,s.X*x+s.Y*y-s.R);
                    double width=lo-hi;
                    if(width<2*gap)continue;
                    double score=width+(k%9==0?gap:0);
                    if(score>best){best=score;nx=x;ny=y;offset=(hi+lo)/2;}
                }
                if(Double.IsNegativeInfinity(best))return null;
                cuts[i].Add(new Cut(-nx,-ny,-offset+gap/2));
                cuts[j].Add(new Cut(nx,ny,offset+gap/2));
            }
            var result=new List<CopperContour>();
            for(int i=0;i<nets.Count;i++){
                var ring=new List<double>(domain);
                foreach(var c in cuts[i]){
                    ring=Clip(ring,c);
                    if(ring.Count<6)return null;
                }
                var xy=ring.ToArray();
                new PolygonPadSeed(nets[i],"partition-face",xy);
                result.Add(new CopperContour(nets[i],xy,false));
            }
            return result.ToArray();
        }
        private static void Add(SortedDictionary<string,List<Seed>> map,string net,Seed s){
            List<Seed> a;if(!map.TryGetValue(net,out a)){a=new List<Seed>();map.Add(net,a);}a.Add(s);
        }
        private static List<double> Clip(List<double> ring,Cut c){
            var result=new List<double>();
            for(int i=0;i<ring.Count;i+=2){
                int j=(i+2)%ring.Count;
                double x=ring[i],y=ring[i+1],u=ring[j],v=ring[j+1];
                double a=c.X*x+c.Y*y-c.Offset,b=c.X*u+c.Y*v-c.Offset;
                if(a>=0)AddPoint(result,x,y);
                if((a<0&&b>0)||(a>0&&b<0)){
                    double t=a/(a-b);AddPoint(result,x+t*(u-x),y+t*(v-y));
                }
            }
            if(result.Count>=4&&result[0]==result[result.Count-2]&&result[1]==result[result.Count-1])result.RemoveRange(result.Count-2,2);
            return result;
        }
        private static void AddPoint(List<double> r,double x,double y){
            if(r.Count>=2&&r[r.Count-2]==x&&r[r.Count-1]==y)return;
            r.Add(x);r.Add(y);
        }
    }
}

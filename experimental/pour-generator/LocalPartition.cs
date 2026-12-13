using System;
using System.Collections.Generic;
namespace CopperPourGeneration {
    public static class LocalPartition {
        private sealed class Seed {
            public double X,Y,R;
            public Seed(double x,double y,double r){X=x;Y=y;R=r;}
        }
        private sealed class Group {
            public string Net;public List<Seed> Seeds=new List<Seed>();
        }
        private sealed class Projection {
            public Group Group;public double Lo,Hi;
        }
        private sealed class Split {
            public double X,Y,Offset,Score;
            public List<Group> A,B;
        }
        // Recursive convex subdivision. A separator is shared only by the
        // groups within its parent territory. No raster contour construction.
        // Fail closed when no supported guillotine decomposition exists.
        public static CopperContour[] Build(double[] domain,TraceSeed[] traces,PadSeed[] pads,double gap){
            if(domain==null||traces==null||pads==null||!TraceSeed.Finite(gap)||gap<=0)throw new ArgumentException("Invalid local partition input");
            new PolygonPadSeed("domain","domain",domain);
            int n=domain.Length/2;
            for(int i=0;i<n;i++){
                int j=(i+1)%n,k=(i+2)%n;
                double dx=domain[2*j]-domain[2*i],dy=domain[2*j+1]-domain[2*i+1];
                double ux=domain[2*k]-domain[2*j],uy=domain[2*k+1]-domain[2*j+1];
                if(dx*uy-dy*ux < -1e-12*Math.Sqrt((dx*dx+dy*dy)*(ux*ux+uy*uy)))return null;
            }
            var map=new SortedDictionary<string,Group>(StringComparer.Ordinal);
            foreach(var t in traces){
                if(t==null)throw new ArgumentException("Missing trace");
                Add(map,t.Net,new Seed(t.AX,t.AY,t.Width/2));
                Add(map,t.Net,new Seed(t.BX,t.BY,t.Width/2));
            }
            foreach(var p in pads){
                if(p==null)throw new ArgumentException("Missing pad");
                if(p is PolygonPadSeed)return null;
                Add(map,p.Net,new Seed(p.X,p.Y,Math.Sqrt(p.Width*p.Width+p.Height*p.Height)/2));
            }
            if(map.Count<2||map.Count>256)return null;
            int budget=2000;
            var result=Solve(new List<double>(domain),new List<Group>(map.Values),gap,ref budget);
            return result==null?null:result.ToArray();
        }
        private static List<CopperContour> Solve(List<double> ring,List<Group> groups,double gap,ref int budget){
            if(--budget<0)return null;
            if(ring.Count<6)return null;
            if(groups.Count==1){
                var xy=ring.ToArray();
                try{new PolygonPadSeed(groups[0].Net,"local-face",xy);}
                catch(ArgumentException){return null;}
                return new List<CopperContour>{new CopperContour(groups[0].Net,xy,false)};
            }
            var splits=new List<Split>();
            // Opposite normals describe the same split; sample 0..175 degrees.
            for(int k=0;k<36;k++){
                double angle=k*Math.PI/36,x=Math.Cos(angle),y=Math.Sin(angle);
                if(k==0){x=1;y=0;}else if(k==18){x=0;y=1;}
                var projections=new List<Projection>();
                foreach(var g in groups){
                    double lo=Double.PositiveInfinity,hi=Double.NegativeInfinity;
                    foreach(var s in g.Seeds){double v=s.X*x+s.Y*y;lo=Math.Min(lo,v-s.R);hi=Math.Max(hi,v+s.R);}
                    projections.Add(new Projection{Group=g,Lo=lo,Hi=hi});
                }
                projections.Sort((a,b)=>{int c=a.Lo.CompareTo(b.Lo);return c!=0?c:String.CompareOrdinal(a.Group.Net,b.Group.Net);});
                double prefix=Double.NegativeInfinity;
                for(int i=0;i+1<projections.Count;i++){
                    prefix=Math.Max(prefix,projections[i].Hi);
                    double width=projections[i+1].Lo-prefix;
                    if(width<2*gap)continue;
                    int balance=Math.Min(i+1,projections.Count-i-1);
                    var split=new Split{X=x,Y=y,Offset=(prefix+projections[i+1].Lo)/2,
                        Score=width+(k%9==0?gap:0)+gap*balance/groups.Count,A=new List<Group>(),B=new List<Group>()};
                    for(int j=0;j<projections.Count;j++)(j<=i?split.A:split.B).Add(projections[j].Group);
                    splits.Add(split);
                }
            }
            splits.Sort((a,b)=>{int c=b.Score.CompareTo(a.Score);if(c!=0)return c;c=a.X.CompareTo(b.X);if(c!=0)return c;c=a.Y.CompareTo(b.Y);return c!=0?c:a.Offset.CompareTo(b.Offset);});
            foreach(var s in splits){
                if(budget<=0)return null;
                var ra=Clip(ring,-s.X,-s.Y,-s.Offset+gap/2);
                var rb=Clip(ring,s.X,s.Y,s.Offset+gap/2);
                if(ra.Count<6||rb.Count<6)continue;
                var a=Solve(ra,s.A,gap,ref budget);
                if(a==null)continue;
                var b=Solve(rb,s.B,gap,ref budget);
                if(b==null)continue;
                a.AddRange(b);return a;
            }
            return null;
        }
        private static void Add(SortedDictionary<string,Group> map,string net,Seed s){
            Group g;if(!map.TryGetValue(net,out g)){g=new Group{Net=net};map.Add(net,g);}g.Seeds.Add(s);
        }
        private static List<double> Clip(List<double> ring,double nx,double ny,double offset){
            var result=new List<double>();
            for(int i=0;i<ring.Count;i+=2){
                int j=(i+2)%ring.Count;double x=ring[i],y=ring[i+1],u=ring[j],v=ring[j+1];
                double a=nx*x+ny*y-offset,b=nx*u+ny*v-offset;
                if(a>=0)AddPoint(result,x,y);
                if((a<0&&b>0)||(a>0&&b<0)){double t=a/(a-b);AddPoint(result,x+t*(u-x),y+t*(v-y));}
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

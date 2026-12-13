using System;
using System.Collections.Generic;
namespace CopperPourGeneration {
    public static class RadialFaces {
        // Angles are radians, counterclockwise, strictly increasing.
        // Each sector spans at most pi. The final sector wraps to angle[0]+2pi.
        // Outer perimeter is inscribed, so chord approximation removes copper.
        public static CopperContour[] Build(double cx,double cy,double radius,double edgeClearance,double gap,double tolerance,string[] nets,double[] angles){
            if(!TraceSeed.Finite(cx)||!TraceSeed.Finite(cy)||!TraceSeed.Finite(radius)||!TraceSeed.Finite(edgeClearance)||
               !TraceSeed.Finite(gap)||!TraceSeed.Finite(tolerance)||edgeClearance<0||radius<=edgeClearance||gap<=0||tolerance<=0||
               nets==null||angles==null||nets.Length<2||nets.Length!=angles.Length)
                throw new ArgumentException("Invalid radial domain");
            double r=radius-edgeClearance;
            double count=Math.Ceiling(Math.PI/Math.Acos(1-Math.Min(tolerance/r,0.5)));
            if(!TraceSeed.Finite(count)||count>4096)throw new ArgumentException("Radial perimeter exceeds vertex budget");
            int n=Math.Max(12,(int)count);
            var disk=new List<double>();
            for(int i=0;i<n;i++){double a=2*Math.PI*i/n;disk.Add(r*Math.Cos(a));disk.Add(r*Math.Sin(a));}
            var seen=new HashSet<string>(StringComparer.Ordinal);
            var result=new List<CopperContour>();
            for(int i=0;i<nets.Length;i++){
                if(String.IsNullOrEmpty(nets[i])||!seen.Add(nets[i])||!TraceSeed.Finite(angles[i]))
                    throw new ArgumentException("Invalid sector ownership");
                double a=angles[i],b=i+1<angles.Length?angles[i+1]:angles[0]+2*Math.PI;
                if(!TraceSeed.Finite(b)||b<=a||b-a>Math.PI+1e-12)throw new ArgumentException("Sector must be convex");
                // Left of starting ray and right of ending ray, offset by gap/2.
                var ring=Clip(disk,-Math.Sin(a),Math.Cos(a),gap/2);
                ring=Clip(ring,Math.Sin(b),-Math.Cos(b),gap/2);
                if(ring.Count<6)throw new ArgumentException("Empty sector");
                for(int k=0;k<ring.Count;k+=2){ring[k]+=cx;ring[k+1]+=cy;}
                var xy=ring.ToArray();
                new PolygonPadSeed(nets[i],"radial-face",xy);
                result.Add(new CopperContour(nets[i],xy,false));
            }
            return result.ToArray();
        }
        private static List<double> Clip(List<double> ring,double nx,double ny,double offset){
            var result=new List<double>();
            for(int i=0;i<ring.Count;i+=2){
                int j=(i+2)%ring.Count;
                double ax=ring[i],ay=ring[i+1],bx=ring[j],by=ring[j+1];
                double a=nx*ax+ny*ay-offset,b=nx*bx+ny*by-offset;
                if(a>=0)Add(result,ax,ay);
                if((a<0&&b>0)||(a>0&&b<0)){
                    double t=a/(a-b);Add(result,ax+t*(bx-ax),ay+t*(by-ay));
                }
            }
            if(result.Count>=4&&result[0]==result[result.Count-2]&&result[1]==result[result.Count-1])result.RemoveRange(result.Count-2,2);
            return result;
        }
        private static void Add(List<double> r,double x,double y){
            if(r.Count>=2&&r[r.Count-2]==x&&r[r.Count-1]==y)return;
            r.Add(x);r.Add(y);
        }
    }
}

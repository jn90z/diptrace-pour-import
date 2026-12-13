using System;
namespace CopperPourGeneration {
    public static class SeparatorClearance {
        // Distance-to-surface is 1-Lipschitz. Sampling each interval
        // midpoint with a half-interval margin proves the entire interval
        // clears the surface, not just its sampled points.
        public static bool Clears(SeparatorPoint a,SeparatorPoint b,TraceSeed[] traces,PadSeed[] pads,PadSeed[] exclusions,double requiredGap,double samplePitch) {
            if(a==null||b==null||traces==null||pads==null||exclusions==null||
               !TraceSeed.Finite(requiredGap)||requiredGap<=0||!TraceSeed.Finite(samplePitch)||samplePitch<=0)
                throw new ArgumentException("Invalid separator clearance parameters");
            double dx=b.X-a.X,dy=b.Y-a.Y,len=Math.Sqrt(dx*dx+dy*dy);
            if(!TraceSeed.Finite(len)||len<=0)return false;
            double count=Math.Ceiling(len/samplePitch);
            if(count>100000)return false;
            int n=(int)Math.Max(1,count);
            double margin=requiredGap/2+len/(2*n);
            for(int i=0;i<n;i++){
                double t=(i+0.5)/n,x=a.X+t*dx,y=a.Y+t*dy;
                foreach(var s in traces)if(s.Distance(x,y)<=margin)return false;
                foreach(var p in pads)if(p.Distance(x,y)<=margin)return false;
                foreach(var p in exclusions)if(p.Distance(x,y)<=margin)return false;
            }
            return true;
        }
    }
}

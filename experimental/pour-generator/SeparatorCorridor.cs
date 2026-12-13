using System;
using System.Collections.Generic;
namespace CopperPourGeneration {
    // Rectangular corridor prototype. Candidate points are deliberately sparse;
    // the output path is vector geometry, not a raster polygon boundary.
    public static class SeparatorCorridor {
        public static SeparatorPoint[] Find(SeparatorPoint start,SeparatorPoint end,
            double left,double bottom,double right,double top,double step,
            TraceSeed[] traces,PadSeed[] pads,PadSeed[] exclusions,
            double gap,double samplePitch,double bendPenalty,double shortPenalty,double preferredLength) {
            if(start==null||end==null||!TraceSeed.Finite(left)||!TraceSeed.Finite(bottom)||
                !TraceSeed.Finite(right)||!TraceSeed.Finite(top)||left>=right||bottom>=top||
                !TraceSeed.Finite(step)||step<=0||!TraceSeed.Finite(gap)||gap<=0)
                throw new ArgumentException("Invalid corridor");
            double half=gap/2;
            // Inset the lateral boundaries by half the gap. Endpoint caps
            // may terminate at the top/bottom of the corridor.
            left+=half;right-=half;
            if(left>right||!Inside(start,left,bottom,right,top)||!Inside(end,left,bottom,right,top))
                throw new ArgumentException("Endpoint outside corridor");
            double nx=Math.Floor((right-left)/step)+1,ny=Math.Floor((top-bottom)/step)+1;
            if(nx*ny>510)throw new ArgumentException("Candidate corridor exceeds prototype node limit");
            var nodes=new List<SeparatorPoint>{start,end};
            for(int y=0;y<(int)ny;y++)for(int x=0;x<(int)nx;x++){
                double px=left+x*step,py=bottom+y*step;
                if((px==start.X&&py==start.Y)||(px==end.X&&py==end.Y))continue;
                nodes.Add(new SeparatorPoint(px,py));
            }
            return SeparatorPath.Find(nodes.ToArray(),0,1,
                (a,b)=>SeparatorClearance.Clears(a,b,traces,pads,exclusions,gap,samplePitch),
                bendPenalty,shortPenalty,preferredLength);
        }
        private static bool Inside(SeparatorPoint p,double l,double b,double r,double t){
            return p.X>=l&&p.X<=r&&p.Y>=b&&p.Y<=t;
        }
    }
}

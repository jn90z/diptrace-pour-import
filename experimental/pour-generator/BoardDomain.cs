using System;
using System.Collections.Generic;
namespace CopperPourGeneration {
    public sealed class BoardDomain {
        private readonly double[] ring;
        private readonly PadSeed[] exclusions;
        private readonly double approximation;
        public BoardDomain(double[] outline, PadSeed[] forbidden, double approximationError) {
            if(!TraceSeed.Finite(approximationError)||approximationError<0) throw new ArgumentException("Invalid approximation error");
            // Reuse simple polygon validation.
            new PolygonPadSeed("board","outline",outline);
            ring=(double[])outline.Clone();
            exclusions=forbidden==null ? new PadSeed[0] : (PadSeed[])forbidden.Clone();
            foreach(var e in exclusions) if(e==null) throw new ArgumentException("Null exclusion");
            approximation=approximationError;
        }
        public bool Allows(double x,double y,double edgeClearance,double exclusionClearance,double footprintRadius) {
            if(!TraceSeed.Finite(x)||!TraceSeed.Finite(y)||!TraceSeed.Finite(edgeClearance)||
                !TraceSeed.Finite(exclusionClearance)||!TraceSeed.Finite(footprintRadius)||
                edgeClearance<0||exclusionClearance<0||footprintRadius<0)
                throw new ArgumentException("Invalid clearance query");
            bool inside=false;
            double best=Double.PositiveInfinity;
            int n=ring.Length/2;
            for(int i=0;i<n;i++) {
                int j=(i+1)%n;
                double ax=ring[2*i],ay=ring[2*i+1],bx=ring[2*j],by=ring[2*j+1];
                double dx=bx-ax,dy=by-ay;
                double t=Math.Max(0,Math.Min(1,((x-ax)*dx+(y-ay)*dy)/(dx*dx+dy*dy)));
                double u=x-ax-t*dx,v=y-ay-t*dy;
                best=Math.Min(best,u*u+v*v);
                if((ay>y)!=(by>y)&&x<ax+(y-ay)*dx/dy) inside=!inside;
            }
            if(!inside||Math.Sqrt(best)<=edgeClearance+approximation+footprintRadius) return false;
            foreach(var e in exclusions)
                if(e.Distance(x,y)<=exclusionClearance+footprintRadius) return false;
            return true;
        }
    }
}

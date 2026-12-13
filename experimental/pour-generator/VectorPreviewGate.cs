using System;
namespace CopperPourGeneration {
    public static class VectorPreviewGate {
        // This is an anchor witness, not a comprehensive minimum-neck DRC.
        // If any candidate fails, keep the original validated orthogonal ring.
        public static CopperContour Choose(CopperContour original,TraceSeed[] traces,PadSeed[] pads,double ox,double oy,double pitch,double minimumWidth,double maxDeviation,double minimumEdge) {
            if(original==null||traces==null||pads==null||!TraceSeed.Finite(pitch)||pitch<=0||
               !TraceSeed.Finite(minimumWidth)||minimumWidth<=0) throw new ArgumentException("Invalid vector gate");
            var candidate=DiagonalSimplifier.Simplify(original,maxDeviation,minimumEdge);
            if(candidate.XY.Length>=original.XY.Length) return original;
            var p=candidate.XY;
            int n=p.Length/2;
            for(int i=0;i<n;i++) {
                int j=(i+1)%n,k=(i+2)%n;
                double ax=p[2*j]-p[2*i],ay=p[2*j+1]-p[2*i+1];
                double bx=p[2*k]-p[2*j],by=p[2*k+1]-p[2*j+1];
                double al=Math.Sqrt(ax*ax+ay*ay),bl=Math.Sqrt(bx*bx+by*by);
                if(al<minimumEdge-1e-9*minimumEdge) return original;
                if(ax*by-ay*bx>0 && ax*bx+ay*by < -1e-9*al*bl) return original;
            }
            var surface=new PolygonPadSeed(original.Net,"candidate",p);
            double minX=p[0],maxX=p[0],minY=p[1],maxY=p[1];
            for(int i=2;i<p.Length;i+=2) {
                minX=Math.Min(minX,p[i]);maxX=Math.Max(maxX,p[i]);
                minY=Math.Min(minY,p[i+1]);maxY=Math.Max(maxY,p[i+1]);
            }
            double cols=Math.Ceiling((maxX-minX)/pitch)+2,rows=Math.Ceiling((maxY-minY)/pitch)+2;
            if(cols*rows>2000000) return original;
            double startX=ox+(Math.Floor((minX-ox)/pitch)+0.5)*pitch;
            double startY=oy+(Math.Floor((minY-oy)/pitch)+0.5)*pitch;
            for(int y=0;y<(int)rows;y++) for(int x=0;x<(int)cols;x++) {
                double cx=startX+x*pitch,cy=startY+y*pitch;
                if(surface.Distance(cx,cy)!=0 || BoundaryDistance(p,cx,cy)<minimumWidth/2) continue;
                foreach(var t in traces) if(t.Net==original.Net&&t.Distance(cx,cy)==0) return candidate;
                foreach(var pad in pads) if(pad.Net==original.Net&&pad.Distance(cx,cy)==0) return candidate;
            }
            return original;
        }
        private static double BoundaryDistance(double[] p,double x,double y) {
            double best=Double.PositiveInfinity;
            for(int i=0;i<p.Length;i+=2) {
                int j=(i+2)%p.Length;
                double dx=p[j]-p[i],dy=p[j+1]-p[i+1];
                double t=Math.Max(0,Math.Min(1,((x-p[i])*dx+(y-p[i+1])*dy)/(dx*dx+dy*dy)));
                double u=x-p[i]-t*dx,v=y-p[i+1]-t*dy;
                best=Math.Min(best,u*u+v*v);
            }
            return Math.Sqrt(best);
        }
    }
}

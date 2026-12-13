using System;
namespace CopperPourGeneration {
    // Distances are measured to the physical copper surface, not the centerline.
    public sealed class TraceSeed {
        public readonly string Net;
        public readonly double AX, AY, BX, BY, Width;
        public TraceSeed(string net, double ax, double ay, double bx, double by, double width) {
            if (String.IsNullOrEmpty(net) || !Finite(ax) || !Finite(ay) ||
                !Finite(bx) || !Finite(by) || !Finite(width) || width <= 0)
                throw new ArgumentException("Invalid trace seed");
            Net=net; AX=ax; AY=ay; BX=bx; BY=by; Width=width;
        }
        internal static bool Finite(double x) { return !Double.IsNaN(x) && !Double.IsInfinity(x); }
        public double Distance(double x, double y) {
            double dx=BX-AX, dy=BY-AY, length=dx*dx+dy*dy;
            double t=length==0 ? 0 : Math.Max(0, Math.Min(1, ((x-AX)*dx+(y-AY)*dy)/length));
            double ex=x-AX-t*dx, ey=y-AY-t*dy;
            return Math.Max(0, Math.Sqrt(ex*ex+ey*ey)-Width/2);
        }
    }
    public static class Territory {
        // Reference classifier only: ties and overlapping foreign seeds remain unassigned.
        // A classifier result is not a validated copper polygon.
        public static string Nearest(TraceSeed[] seeds, double x, double y, double tolerance) {
            if (seeds==null || !TraceSeed.Finite(x) || !TraceSeed.Finite(y) ||
                !TraceSeed.Finite(tolerance) || tolerance<0) throw new ArgumentException();
            double best=Double.PositiveInfinity;
            string owner=null;
            foreach (TraceSeed s in seeds) {
                double d=s.Distance(x,y);
                if(d<best) {best=d;owner=s.Net;}
            }
            foreach (TraceSeed s in seeds)
                if(s.Net!=owner && s.Distance(x,y)-best<=tolerance) return null;
            return owner;
        }
    }
}

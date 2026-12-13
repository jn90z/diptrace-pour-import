using System;
using System.Collections.Generic;
namespace CopperPourGeneration {
    public static class SharedSeparator {
        // Prototype for a rectangular domain and a bottom-to-top monotone
        // separator. End segments must be vertical, so offsets terminate
        // exactly on the top and bottom edges. No arbitrary junctions yet.
        public static CopperContour[] Build(SeparatorPoint[] path,string leftNet,string rightNet,double left,double bottom,double right,double top,double gap) {
            if(path==null||path.Length<2||String.IsNullOrEmpty(leftNet)||String.IsNullOrEmpty(rightNet)||leftNet==rightNet||
              !TraceSeed.Finite(left)||!TraceSeed.Finite(bottom)||!TraceSeed.Finite(right)||!TraceSeed.Finite(top)||
              left>=right||bottom>=top||!TraceSeed.Finite(gap)||gap<=0) throw new ArgumentException("Invalid shared separator");
            int n=path.Length;
            var dx=new double[n-1];var dy=new double[n-1];
            for(int i=0;i<n;i++){
                if(path[i]==null||path[i].X<=left||path[i].X>=right||path[i].Y<bottom||path[i].Y>top)
                    throw new ArgumentException("Separator outside domain");
                if(i==0)continue;
                double x=path[i].X-path[i-1].X,y=path[i].Y-path[i-1].Y;
                if(y<0||(x==0&&y==0)||(x!=0&&y!=0&&Math.Abs(Math.Abs(x)-y)>1e-9*Math.Max(Math.Abs(x),y)))
                    throw new ArgumentException("Expected upward vertical, horizontal or 45-degree segment");
                double l=Math.Sqrt(x*x+y*y);dx[i-1]=x/l;dy[i-1]=y/l;
            }
            if(path[0].Y!=bottom||path[n-1].Y!=top||dx[0]!=0||dx[n-2]!=0)
                throw new ArgumentException("Expected vertical boundary endpoints");
            var a=Offset(path,dx,dy,gap/2,left,bottom,right,top);
            var b=Offset(path,dx,dy,-gap/2,left,bottom,right,top);
            // Reject offset folds and duplicate vertices through polygon validation.
            var lring=new List<double>{left,bottom};
            lring.AddRange(a);lring.Add(left);lring.Add(top);
            var rring=new List<double>{right,top};
            for(int i=b.Length-2;i>=0;i-=2){rring.Add(b[i]);rring.Add(b[i+1]);}
            rring.Add(right);rring.Add(bottom);
            // Both rings above traverse counterclockwise.
            new PolygonPadSeed(leftNet,"left-face",lring.ToArray());
            new PolygonPadSeed(rightNet,"right-face",rring.ToArray());
            // Independently verify the distance between every pair of
            // facing edges, including corners. Reject if not provable.
            for(int i=0;i<a.Length-2;i+=2)for(int j=0;j<b.Length-2;j+=2)
                if(SegmentDistance(a[i],a[i+1],a[i+2],a[i+3],b[j],b[j+1],b[j+2],b[j+3])<gap-1e-9*gap)
                    throw new ArgumentException("Shared boundary clearance failed");
            return new[]{new CopperContour(leftNet,lring.ToArray(),false),new CopperContour(rightNet,rring.ToArray(),false)};
        }
        private static double[] Offset(SeparatorPoint[] p,double[] dx,double[] dy,double h,double l,double b,double r,double t){
            var q=new double[p.Length*2];
            for(int i=0;i<p.Length;i++){
                int k=Math.Max(0,i-1),j=Math.Min(dx.Length-1,i);
                double denom=1+dx[k]*dx[j]+dy[k]*dy[j];
                if(denom<=1e-12)throw new ArgumentException("Separator reverses direction");
                double x=p[i].X-h*(dy[k]+dy[j])/denom,y=p[i].Y+h*(dx[k]+dx[j])/denom;
                if(x<=l||x>=r||y<b||y>t||(i>0&&y<q[2*i-1]-1e-10* Math.Max(1,Math.Abs(y))))throw new ArgumentException("Offset leaves monotone domain");
                q[2*i]=x;q[2*i+1]=y;
            }
            return q;
        }
        private static double PointDistance(double x,double y,double ax,double ay,double bx,double by){
            double dx=bx-ax,dy=by-ay;
            double t=Math.Max(0,Math.Min(1,((x-ax)*dx+(y-ay)*dy)/(dx*dx+dy*dy)));
            double u=x-ax-t*dx,v=y-ay-t*dy;return Math.Sqrt(u*u+v*v);
        }
        private static double Cross(double ax,double ay,double bx,double by,double x,double y){return (bx-ax)*(y-ay)-(by-ay)*(x-ax);}
        private static double SegmentDistance(double ax,double ay,double bx,double by,double cx,double cy,double dx,double dy){
            double p=Cross(ax,ay,bx,by,cx,cy),q=Cross(ax,ay,bx,by,dx,dy),r=Cross(cx,cy,dx,dy,ax,ay),s=Cross(cx,cy,dx,dy,bx,by);
            if(((p>0&&q<0)||(p<0&&q>0))&&((r>0&&s<0)||(r<0&&s>0)))return 0;
            return Math.Min(Math.Min(PointDistance(ax,ay,cx,cy,dx,dy),PointDistance(bx,by,cx,cy,dx,dy)),
                Math.Min(PointDistance(cx,cy,ax,ay,bx,by),PointDistance(dx,dy,ax,ay,bx,by)));
        }
    }
}

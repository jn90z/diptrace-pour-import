using System;
using System.Collections.Generic;
namespace CopperPourGeneration {
    public sealed class BoundaryReport {
        public int PolygonCount,VertexCount,ShortEdges,ConcaveCorners,ConvexCorners;
        public double Perimeter,MinimumEdge,Area;
    }
    public static class BoundaryQuality {
        public static BoundaryReport Measure(CopperContour[] contours,double preferredEdge) {
            if(contours==null||!TraceSeed.Finite(preferredEdge)||preferredEdge<=0)
                throw new ArgumentException("Invalid quality settings");
            var r=new BoundaryReport();
            r.MinimumEdge=Double.PositiveInfinity;
            foreach(var c in contours) {
                if(c==null||c.IsHole||c.XY==null||c.XY.Length<6||c.XY.Length%2!=0)
                    throw new ArgumentException("Invalid contour");
                double[] p=c.XY;int n=p.Length/2;
                r.PolygonCount++;r.VertexCount+=n;
                double area=0;
                for(int i=0;i<n;i++) {
                    int j=(i+1)%n,k=(i+2)%n;
                    double dx=p[2*j]-p[2*i],dy=p[2*j+1]-p[2*i+1];
                    double ex=p[2*k]-p[2*j],ey=p[2*k+1]-p[2*j+1];
                    double length=Math.Sqrt(dx*dx+dy*dy);
                    if(!TraceSeed.Finite(length)||length<=0) throw new ArgumentException("Invalid edge");
                    r.Perimeter+=length;r.MinimumEdge=Math.Min(r.MinimumEdge,length);
                    if(length<preferredEdge-1e-9*preferredEdge) r.ShortEdges++;
                    double cross=dx*ey-dy*ex;
                    if(cross<0) r.ConcaveCorners++;
                    else if(cross>0) r.ConvexCorners++;
                    area+=(p[2*i]-p[0])*(p[2*j+1]-p[1])-(p[2*j]-p[0])*(p[2*i+1]-p[1]);
                }
                if(!TraceSeed.Finite(area)||area<=0) throw new ArgumentException("Invalid polygon area");
                r.Area+=area/2;
            }
            if(r.PolygonCount==0) r.MinimumEdge=0;
            return r;
        }
    }
}

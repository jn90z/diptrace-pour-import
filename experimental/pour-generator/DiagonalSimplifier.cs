using System;
using System.Collections.Generic;
namespace CopperPourGeneration {
    // Experimental vector candidate stage. Not enabled in production preview
    // until independent neck and electrical anchor checks are available.
    public static class DiagonalSimplifier {
        public static CopperContour Simplify(CopperContour contour,double maxDeviation,double minimumEdge) {
            if(contour==null||contour.IsHole||!TraceSeed.Finite(maxDeviation)||maxDeviation<=0||
               !TraceSeed.Finite(minimumEdge)||minimumEdge<=0) throw new ArgumentException("Invalid diagonal settings");
            new PolygonPadSeed(contour.Net,"original",contour.XY);
            var p=new List<double>(contour.XY);
            if(Area(p)<=0) throw new ArgumentException("Expected CCW polygon");
            bool changed=true;
            while(changed) {
                changed=false;
                int n=p.Count/2;
                for(int a=0;a<n-2&&!changed;a++) {
                    // Keep original ring seam; try longest local chain first.
                    for(int b=Math.Min(n-1,a+16);b>=a+2;b--) {
                        if(n-(b-a-1)<4) continue;
                        double ax=p[2*a],ay=p[2*a+1],dx=p[2*b]-ax,dy=p[2*b+1]-ay;
                        double len=Math.Sqrt(dx*dx+dy*dy);
                        if(len<minimumEdge||Math.Abs(Math.Abs(dx)-Math.Abs(dy))>1e-9*len) continue;
                        bool valid=true;
                        double previous=0;
                        for(int j=a+1;j<b;j++) {
                            double x=p[2*j]-ax,y=p[2*j+1]-ay;
                            double projection=(x*dx+y*dy)/(len*len);
                            double signed=(dx*y-dy*x)/len;
                            // Strictly outward chain, monotone projection, bounded cut.
                            if(projection<=previous||projection>=1||signed>=0||signed < -maxDeviation){valid=false;break;}
                            previous=projection;
                        }
                        if(!valid) continue;
                        var candidate=new List<double>(p);
                        candidate.RemoveRange(2*(a+1),2*(b-a-1));
                        if(Area(candidate)<=0||Area(candidate)>=Area(p)) continue;
                        try {new PolygonPadSeed(contour.Net,"candidate",candidate.ToArray());}
                        catch(ArgumentException){continue;}
                        // A simple replacement ring and a chain entirely on
                        // the outward side of its chord imply subtraction only.
                        p=candidate;changed=true;break;
                    }
                }
            }
            return new CopperContour(contour.Net,p.ToArray(),false);
        }
        private static double Area(List<double> p) {
            double sum=0;
            for(int i=0;i<p.Count;i+=2) {
                int j=(i+2)%p.Count;
                sum+=(p[i]-p[0])*(p[j+1]-p[1])-(p[j]-p[0])*(p[i+1]-p[1]);
            }
            return sum/2;
        }
    }
}

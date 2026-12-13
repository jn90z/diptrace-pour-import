using System;
using System.Collections.Generic;
namespace CopperPourGeneration {
    public static class ConvexInset {
        public static double[] Build(double[] outline,double inset){
            if(outline==null||!TraceSeed.Finite(inset)||inset<0)throw new ArgumentException("Invalid inset");
            new PolygonPadSeed("board","outline",outline);
            int n=outline.Length/2;
            double area=0;
            for(int i=0;i<n;i++){int j=(i+1)%n;area+=outline[2*i]*outline[2*j+1]-outline[2*j]*outline[2*i+1];}
            var original=new List<double>();
            for(int i=0;i<n;i++){int j=area>0?i:n-1-i;original.Add(outline[2*j]);original.Add(outline[2*j+1]);}
            for(int i=0;i<n;i++){
                int j=(i+1)%n,k=(i+2)%n;
                double dx=original[2*j]-original[2*i],dy=original[2*j+1]-original[2*i+1];
                double ux=original[2*k]-original[2*j],uy=original[2*k+1]-original[2*j+1];
                if(dx*uy-dy*ux < -1e-12*Math.Sqrt((dx*dx+dy*dy)*(ux*ux+uy*uy)))return null;
            }
            var ring=new List<double>(original);
            for(int i=0;i<n;i++){
                int j=(i+1)%n;double ax=original[2*i],ay=original[2*i+1];
                double dx=original[2*j]-ax,dy=original[2*j+1]-ay,len=Math.Sqrt(dx*dx+dy*dy);
                if(len<=0)return null;
                double nx=-dy/len,ny=dx/len,off=nx*ax+ny*ay+inset;
                var next=new List<double>();
                for(int p=0;p<ring.Count;p+=2){
                    int q=(p+2)%ring.Count;double x=ring[p],y=ring[p+1],u=ring[q],v=ring[q+1];
                    double a=nx*x+ny*y-off,b=nx*u+ny*v-off;
                    if(a>=0)Add(next,x,y);
                    if((a<0&&b>0)||(a>0&&b<0)){double t=a/(a-b);Add(next,x+t*(u-x),y+t*(v-y));}
                }
                if(next.Count>=4&&next[0]==next[next.Count-2]&&next[1]==next[next.Count-1])next.RemoveRange(next.Count-2,2);
                if(next.Count<6)return null;
                ring=next;
            }
            return ring.ToArray();
        }
        private static void Add(List<double> r,double x,double y){
            if(r.Count>=2&&r[r.Count-2]==x&&r[r.Count-1]==y)return;
            r.Add(x);r.Add(y);
        }
    }
}

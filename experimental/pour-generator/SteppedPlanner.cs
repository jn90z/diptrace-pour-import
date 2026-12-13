using System;
using System.Collections.Generic;
namespace CopperPourGeneration {
    public static class SteppedPlanner {
        // Two-net rectangular prototype. Candidate coordinates come from
        // physical envelopes, not raster contours. Try a straight separator
        // before a single deliberate horizontal or 45-degree transition.
        public static CopperContour[] Build(double left,double bottom,double right,double top,
            BoardDomain board,TraceSeed[] traces,PadSeed[] pads,double gap,double boardClearance,
            double exclusionClearance,double pitch,double minimumWidth,double preferredEdge){
            if(board==null||traces==null||pads==null||!TraceSeed.Finite(left)||!TraceSeed.Finite(bottom)||
                !TraceSeed.Finite(right)||!TraceSeed.Finite(top)||left>=right||bottom>=top||
                !TraceSeed.Finite(gap)||gap<=0||!TraceSeed.Finite(pitch)||pitch<=0||
                !TraceSeed.Finite(minimumWidth)||minimumWidth<=0||!TraceSeed.Finite(preferredEdge)||preferredEdge<=0)
                throw new ArgumentException("Invalid stepped planner parameters");
            var nets=new SortedSet<string>(StringComparer.Ordinal);
            var xs=new SortedSet<double>();var ys=new SortedSet<double>();
            foreach(var t in traces){
                nets.Add(t.Net);
                Add(xs,Math.Min(t.AX,t.BX)-t.Width/2,left,right);
                Add(xs,Math.Max(t.AX,t.BX)+t.Width/2,left,right);
                Add(ys,Math.Min(t.AY,t.BY)-t.Width/2,bottom,top);
                Add(ys,Math.Max(t.AY,t.BY)+t.Width/2,bottom,top);
            }
            foreach(var p in pads){
                if(p is PolygonPadSeed)return null;
                nets.Add(p.Net);
                double r=Math.Sqrt(p.Width*p.Width+p.Height*p.Height)/2;
                Add(xs,p.X-r,left,right);Add(xs,p.X+r,left,right);
                Add(ys,p.Y-r,bottom,top);Add(ys,p.Y+r,bottom,top);
            }
            if(nets.Count!=2||xs.Count>32||ys.Count>32)return null;
            var x=Midpoints(xs,left,right);var y=Midpoints(ys,bottom,top);
            var names=new List<string>(nets);
            CopperContour[] best=null;double bestLength=Double.PositiveInfinity;
            foreach(double a in x){
                Try(new[]{new SeparatorPoint(a,bottom),new SeparatorPoint(a,top)},names,left,bottom,right,top,board,traces,pads,gap,boardClearance,exclusionClearance,pitch,minimumWidth,preferredEdge,ref best,ref bestLength);
            }
            if(best!=null)return best;
            // Search only one intentional transition; reject if no candidate
            // satisfies the independent validation rather than add notches.
            int attempts=0;
            foreach(double a in x)foreach(double b in x){
                if(Math.Abs(a-b)<preferredEdge+gap)continue;
                foreach(double h in y){
                    if(++attempts>4096)return best;
                    if(h-bottom<preferredEdge+gap||top-h<preferredEdge+gap)continue;
                    Try(new[]{new SeparatorPoint(a,bottom),new SeparatorPoint(a,h),new SeparatorPoint(b,h),new SeparatorPoint(b,top)},names,left,bottom,right,top,board,traces,pads,gap,boardClearance,exclusionClearance,pitch,minimumWidth,preferredEdge,ref best,ref bestLength);
                    double end=h+Math.Abs(a-b);
                    if(top-end>=preferredEdge+gap)
                        Try(new[]{new SeparatorPoint(a,bottom),new SeparatorPoint(a,h),new SeparatorPoint(b,end),new SeparatorPoint(b,top)},names,left,bottom,right,top,board,traces,pads,gap,boardClearance,exclusionClearance,pitch,minimumWidth,preferredEdge,ref best,ref bestLength);
                }
            }
            return best;
        }
        private static void Try(SeparatorPoint[] path,List<string> nets,double l,double b,double r,double t,
            BoardDomain board,TraceSeed[] traces,PadSeed[] pads,double gap,double edge,double exclusion,double pitch,
            double width,double preferred,ref CopperContour[] best,ref double bestLength){
            double length=0;
            foreach(var p in path)if(p.X-l<width+gap/2||r-p.X<width+gap/2)return;
            for(int i=1;i<path.Length;i++){
                double dx=path[i].X-path[i-1].X,dy=path[i].Y-path[i-1].Y;
                double d=Math.Sqrt(dx*dx+dy*dy);
                if(d<preferred+gap)return;
                length+=d;
            }
            if(length>=bestLength)return;
            for(int orientation=0;orientation<2;orientation++){
                CopperContour[] faces;
                try{faces=SharedSeparator.Build(path,nets[orientation],nets[1-orientation],l,b,r,t,gap);}
                catch(ArgumentException){continue;}
                bool valid=true;
                foreach(var face in faces){
                    if(!FaceValidation.Validate(face,board,traces,pads,gap,edge,exclusion,pitch)){valid=false;break;}
                    // Require every modeled trace endpoint and standard pad
                    // center of the assigned net to lie inside its face.
                    var p=new PolygonPadSeed(face.Net,"ownership",face.XY);
                    foreach(var s in traces)if(s.Net==face.Net&&(p.Distance(s.AX,s.AY)>1e-9||p.Distance(s.BX,s.BY)>1e-9)){valid=false;break;}
                    foreach(var s in pads)if(s.Net==face.Net&&p.Distance(s.X,s.Y)>1e-9){valid=false;break;}
                    if(!valid)break;
                }
                if(valid){best=faces;bestLength=length;return;}
            }
        }
        private static void Add(SortedSet<double> values,double x,double l,double r){if(x>l&&x<r)values.Add(x);}
        private static List<double> Midpoints(SortedSet<double> values,double l,double r){
            var a=new List<double>{l};a.AddRange(values);a.Add(r);
            var result=new List<double>();
            for(int i=1;i<a.Count;i++)result.Add((a[i-1]+a[i])/2);
            return result;
        }
    }
}

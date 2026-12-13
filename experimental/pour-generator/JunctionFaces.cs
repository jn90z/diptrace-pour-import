using System;
namespace CopperPourGeneration {
    public static class JunctionFaces {
        // Restricted orthogonal T topology. Input bounds are already inset
        // for board clearance. Independent physical validation is required.
        public static CopperContour[] Build(JunctionPlan plan,double left,double bottom,double right,double top,double gap,double minimumWidth){
            if(plan==null||!TraceSeed.Finite(left)||!TraceSeed.Finite(bottom)||!TraceSeed.Finite(right)||!TraceSeed.Finite(top)||
                !TraceSeed.Finite(gap)||gap<=0||!TraceSeed.Finite(minimumWidth)||minimumWidth<=0||
                left>=right||bottom>=top)throw new ArgumentException("Invalid junction face domain");
            double x=plan.Junction.X,y=plan.Junction.Y,h=gap/2;
            if(plan.Bottom.X!=x||plan.Top.X!=x||plan.Right.Y!=y||
                plan.Bottom.Y!=bottom||plan.Top.Y!=top||plan.Right.X!=right)
                throw new ArgumentException("Junction does not span domain");
            if(x-h-left<minimumWidth||right-x-h<minimumWidth||
                y-h-bottom<minimumWidth||top-y-h<minimumWidth||top-bottom<minimumWidth)
                throw new ArgumentException("Junction creates narrow copper");
            return new[]{
                Rect(plan.LeftNet,left,bottom,x-h,top),
                Rect(plan.LowerNet,x+h,bottom,right,y-h),
                Rect(plan.UpperNet,x+h,y+h,right,top)
            };
        }
        private static CopperContour Rect(string net,double l,double b,double r,double t){
            var xy=new[]{l,b,r,b,r,t,l,t};
            new PolygonPadSeed(net,"junction-face",xy);
            return new CopperContour(net,xy,false);
        }
    }
}

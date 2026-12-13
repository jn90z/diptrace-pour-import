using System;
namespace CopperPourGeneration {
    public static class FaceValidation {
        // Cover the whole polygon with square tiles. Distance functions are
        // 1-Lipschitz, so a center test with the tile circumradius proves
        // clearance throughout the tile. Conservative: near-limit geometry
        // may be rejected. No claim of minimum neck or full anchor retention.
        public static bool Validate(CopperContour face,BoardDomain board,TraceSeed[] traces,PadSeed[] pads,
            double clearance,double edgeClearance,double exclusionClearance,double pitch){
            if(face==null||face.IsHole||board==null||traces==null||pads==null||
                !TraceSeed.Finite(clearance)||clearance<=0||!TraceSeed.Finite(edgeClearance)||edgeClearance<0||
                !TraceSeed.Finite(exclusionClearance)||exclusionClearance<0||!TraceSeed.Finite(pitch)||pitch<=0)
                throw new ArgumentException("Invalid face validation");
            var polygon=new PolygonPadSeed(face.Net,"face",face.XY);
            double l=Double.PositiveInfinity,b=l,r=Double.NegativeInfinity,t=r;
            for(int i=0;i<face.XY.Length;i+=2){
                l=Math.Min(l,face.XY[i]);r=Math.Max(r,face.XY[i]);
                b=Math.Min(b,face.XY[i+1]);t=Math.Max(t,face.XY[i+1]);
            }
            double nx=Math.Ceiling((r-l)/pitch),ny=Math.Ceiling((t-b)/pitch);
            if(nx*ny>2000000||nx<1||ny<1)return false;
            bool anchored=false;
            double radius=pitch/Math.Sqrt(2);
            for(int j=0;j<(int)ny;j++)for(int i=0;i<(int)nx;i++){
                double x=l+(i+0.5)*pitch,y=b+(j+0.5)*pitch;
                double d=polygon.Distance(x,y);
                if(d>radius)continue;
                if(!board.Allows(x,y,edgeClearance,exclusionClearance,radius))return false;
                foreach(var s in traces){
                    double sd=s.Distance(x,y);
                    if(s.Net!=face.Net&&sd<=clearance+radius)return false;
                    if(s.Net==face.Net&&d==0&&sd==0)anchored=true;
                }
                foreach(var p in pads){
                    double pd=p.Distance(x,y);
                    if(p.Net!=face.Net&&pd<=clearance+radius)return false;
                    if(p.Net==face.Net&&d==0&&pd==0)anchored=true;
                }
            }
            return anchored;
        }
    }
}

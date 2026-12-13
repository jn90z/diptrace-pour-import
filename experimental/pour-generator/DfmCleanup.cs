using System;
using System.Collections.Generic;
namespace CopperPourGeneration {
    public static class DfmCleanup {
        // A subtractive square morphological opening: retain only cells that
        // belong to a full same-net minimum-width square. Coarse blocks are
        // accepted only if every underlying allocation cell has the same net.
        // Never add copper or change ownership; all prior clearance holds.
        public static CopperRectangle[] Clean(CopperRectangle[] input,double ox,double oy,int cols,int rows,double pitch,double minimumWidth,double preferredStep) {
            if(input==null||cols<=0||rows<=0||(long)cols*rows>2000000||
                !TraceSeed.Finite(ox)||!TraceSeed.Finite(oy)||!TraceSeed.Finite(pitch)||pitch<=0||
                !TraceSeed.Finite(minimumWidth)||minimumWidth<=0||!TraceSeed.Finite(preferredStep)||preferredStep<=0)
                throw new ArgumentException("Invalid DFM settings");
            var grid=new string[cols*rows];
            foreach(var r in input) {
                if(r==null||String.IsNullOrEmpty(r.Net)) throw new ArgumentException("Invalid rectangle");
                int l=Index(r.Left,ox,pitch,cols),h=Index(r.Right,ox,pitch,cols);
                int b=Index(r.Bottom,oy,pitch,rows),t=Index(r.Top,oy,pitch,rows);
                if(l>=h||b>=t) throw new ArgumentException("Invalid rectangle bounds");
                for(int y=b;y<t;y++) for(int x=l;x<h;x++) {
                    int i=y*cols+x;
                    if(grid[i]!=null) throw new ArgumentException("Overlapping input rectangles");
                    grid[i]=r.Net;
                }
            }
            double ratio=Math.Ceiling(preferredStep/pitch-1e-9);
            int block=(int)Math.Min(Math.Max(cols,rows)+1,Math.Max(1,ratio));
            int cw=cols/block,ch=rows/block;
            if(cw==0||ch==0) return new CopperRectangle[0];
            var coarse=new string[cw*ch];
            for(int y=0;y<ch;y++) for(int x=0;x<cw;x++) {
                int sx=x*block,sy=y*block;
                string net=grid[sy*cols+sx];
                if(net==null) continue;
                bool ok=true;
                for(int dy=0;dy<block&&ok;dy++) for(int dx=0;dx<block;dx++)
                    if(grid[(sy+dy)*cols+sx+dx]!=net){ok=false;break;}
                if(ok) coarse[y*cw+x]=net;
            }
            double step=block*pitch;
            double width=Math.Ceiling(minimumWidth/step-1e-9);
            if(width>Math.Min(cw,ch)) return new CopperRectangle[0];
            int k=(int)Math.Max(1,width);
            // Dynamic programming: largest same-net square ending at each cell.
            var squares=new int[cw*ch];
            var diff=new int[(cw+1)*(ch+1)];
            int stride=cw+1;
            for(int y=0;y<ch;y++) for(int x=0;x<cw;x++) {
                int i=y*cw+x;string n=coarse[i];
                if(n==null) continue;
                int s=1;
                if(x>0&&y>0&&coarse[i-1]==n&&coarse[i-cw]==n&&coarse[i-cw-1]==n)
                    s=1+Math.Min(squares[i-1],Math.Min(squares[i-cw],squares[i-cw-1]));
                squares[i]=s;
                if(s>=k) {
                    int l=x-k+1,b=y-k+1;
                    diff[b*stride+l]++;diff[b*stride+x+1]--;
                    diff[(y+1)*stride+l]--;diff[(y+1)*stride+x+1]++;
                }
            }
            var result=new List<CopperRectangle>();
            var previous=new Dictionary<Tuple<string,int,int>,int>();
            for(int y=0;y<ch;y++) {
                var current=new Dictionary<Tuple<string,int,int>,int>();
                string owner=null;int start=0;
                for(int x=0;x<=cw;x++) {
                    string n=null;
                    if(x<cw) {
                        int i=y*stride+x;
                        if(x>0) diff[i]+=diff[i-1];
                        if(y>0) diff[i]+=diff[i-stride];
                        if(x>0&&y>0) diff[i]-=diff[i-stride-1];
                        if(diff[i]>0) n=coarse[y*cw+x];
                    }
                    if(n==owner) continue;
                    if(owner!=null) {
                        var key=Tuple.Create(owner,start,x);int index;
                        double top=oy+(y+1)*step;
                        if(previous.TryGetValue(key,out index)) {
                            var r=result[index];result[index]=new CopperRectangle(owner,r.Left,r.Bottom,r.Right,top);
                        } else {
                            index=result.Count;result.Add(new CopperRectangle(owner,ox+start*step,oy+y*step,ox+x*step,top));
                        }
                        current.Add(key,index);
                    }
                    owner=n;start=x;
                }
                previous=current;
            }
            return result.ToArray();
        }
        private static int Index(double v,double origin,double pitch,int limit) {
            double t=(v-origin)/pitch,r=Math.Round(t);
            if(!TraceSeed.Finite(t)||Math.Abs(t-r)>1e-7||r<0||r>limit) throw new ArgumentException("Off-grid rectangle");
            return (int)r;
        }
    }
}

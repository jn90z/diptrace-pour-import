using System;
using System.Collections.Generic;
namespace CopperPourGeneration {
    public static class ConnectedCopper {
        public static CopperRectangle[] KeepAnchored(CopperRectangle[] input,TraceSeed[] traces,PadSeed[] pads,double ox,double oy,int cols,int rows,double pitch) {
            if(input==null||traces==null||pads==null||cols<=0||rows<=0||(long)cols*rows>2000000||!TraceSeed.Finite(pitch)||pitch<=0)
                throw new ArgumentException("Invalid connectivity grid");
            var grid=new string[cols*rows];
            foreach(var r in input) {
                if(r==null||String.IsNullOrEmpty(r.Net)) throw new ArgumentException("Invalid region");
                int l=Index(r.Left,ox,pitch,cols),h=Index(r.Right,ox,pitch,cols),b=Index(r.Bottom,oy,pitch,rows),t=Index(r.Top,oy,pitch,rows);
                if(l>=h||b>=t) throw new ArgumentException("Invalid region bounds");
                for(int y=b;y<t;y++) for(int x=l;x<h;x++) {
                    int i=y*cols+x;
                    if(grid[i]!=null) throw new ArgumentException("Overlapping regions");
                    grid[i]=r.Net;
                }
            }
            var visited=new bool[grid.Length];
            var queue=new List<int>();
            for(int i=0;i<grid.Length;i++) {
                if(visited[i]||grid[i]==null) continue;
                string net=grid[i];bool anchored=false;
                queue.Clear();queue.Add(i);visited[i]=true;
                for(int j=0;j<queue.Count;j++) {
                    int k=queue[j],x=k%cols,y=k/cols;
                    double cx=ox+(x+0.5)*pitch,cy=oy+(y+0.5)*pitch;
                    // Center strictly within same-net copper is sufficient
                    // evidence of overlap, not merely a near or point contact.
                    if(!anchored) {
                        foreach(var t in traces) if(t.Net==net&&t.Distance(cx,cy)==0){anchored=true;break;}
                        if(!anchored) foreach(var p in pads) if(p.Net==net&&p.Distance(cx,cy)==0){anchored=true;break;}
                    }
                    if(x>0) Visit(k-1,net,grid,visited,queue);
                    if(x+1<cols) Visit(k+1,net,grid,visited,queue);
                    if(y>0) Visit(k-cols,net,grid,visited,queue);
                    if(y+1<rows) Visit(k+cols,net,grid,visited,queue);
                }
                if(!anchored) foreach(int k in queue) grid[k]=null;
            }
            // Every original rectangle belongs entirely to one component.
            var output=new List<CopperRectangle>();
            foreach(var r in input) {
                int x=Index(r.Left,ox,pitch,cols),y=Index(r.Bottom,oy,pitch,rows);
                if(grid[y*cols+x]!=null) output.Add(r);
            }
            return output.ToArray();
        }
        private static void Visit(int i,string net,string[] grid,bool[] visited,List<int> queue) {
            if(!visited[i]&&grid[i]==net){visited[i]=true;queue.Add(i);}
        }
        private static int Index(double v,double o,double p,int limit) {
            double t=(v-o)/p,r=Math.Round(t);
            if(!TraceSeed.Finite(t)||Math.Abs(t-r)>1e-7||r<0||r>limit) throw new ArgumentException("Off-grid region");
            return (int)r;
        }
    }
}

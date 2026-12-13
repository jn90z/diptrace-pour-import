using System;
using System.Collections.Generic;
namespace CopperPourGeneration {
    public sealed class NetNeighbor {
        public readonly string NetA,NetB;
        public readonly int HorizontalWitnesses,VerticalWitnesses;
        public readonly double Left,Bottom,Right,Top;
        internal NetNeighbor(string a,string b,int h,int v,double l,double bot,double r,double t){
            NetA=a;NetB=b;HorizontalWitnesses=h;VerticalWitnesses=v;Left=l;Bottom=bot;Right=r;Top=t;
        }
    }
    public static class NetAdjacency {
        private sealed class Evidence {
            public int H,V;
            public int L=int.MaxValue,B=int.MaxValue,R=int.MinValue,T=int.MinValue;
        }
        // Scan along rows and columns for distinct territories separated
        // by a bounded empty channel. These are candidate adjacencies only:
        // empty cells may include physical exclusions or outside-board space.
        public static NetNeighbor[] Discover(CopperRectangle[] regions,double ox,double oy,int cols,int rows,double pitch,double maxChannel){
            if(regions==null||cols<=0||rows<=0||(long)cols*rows>2000000||
              !TraceSeed.Finite(ox)||!TraceSeed.Finite(oy)||!TraceSeed.Finite(pitch)||pitch<=0||
              !TraceSeed.Finite(maxChannel)||maxChannel<0)throw new ArgumentException("Invalid adjacency grid");
            var grid=new string[cols*rows];
            foreach(var r in regions){
                if(r==null||String.IsNullOrEmpty(r.Net))throw new ArgumentException("Invalid territory");
                int l=Index(r.Left,ox,pitch,cols),rr=Index(r.Right,ox,pitch,cols);
                int b=Index(r.Bottom,oy,pitch,rows),t=Index(r.Top,oy,pitch,rows);
                if(l>=rr||b>=t)throw new ArgumentException("Invalid territory bounds");
                for(int y=b;y<t;y++)for(int x=l;x<rr;x++){
                    int i=y*cols+x;
                    if(grid[i]!=null)throw new ArgumentException("Overlapping territories");
                    grid[i]=r.Net;
                }
            }
            var found=new Dictionary<Tuple<string,string>,Evidence>();
            for(int axis=0;axis<2;axis++){
                int lines=axis==0?rows:cols,length=axis==0?cols:rows;
                for(int line=0;line<lines;line++){
                    string previous=null;int last=-1;
                    for(int k=0;k<length;k++){
                        string net=grid[axis==0?line*cols+k:k*cols+line];
                        if(net==null)continue;
                        if(previous!=null&&previous!=net&&(k-last-1)*pitch<=maxChannel+1e-9*pitch){
                            var key=String.CompareOrdinal(previous,net)<0?Tuple.Create(previous,net):Tuple.Create(net,previous);
                            Evidence e;
                            if(!found.TryGetValue(key,out e)){e=new Evidence();found.Add(key,e);}
                            if(axis==0){e.H++;e.L=Math.Min(e.L,last+1);e.R=Math.Max(e.R,k);e.B=Math.Min(e.B,line);e.T=Math.Max(e.T,line+1);}
                            else{e.V++;e.L=Math.Min(e.L,line);e.R=Math.Max(e.R,line+1);e.B=Math.Min(e.B,last+1);e.T=Math.Max(e.T,k);}
                        }
                        previous=net;last=k;
                    }
                }
            }
            var keys=new List<Tuple<string,string>>(found.Keys);
            keys.Sort((a,b)=>{int c=String.CompareOrdinal(a.Item1,b.Item1);return c!=0?c:String.CompareOrdinal(a.Item2,b.Item2);});
            var output=new List<NetNeighbor>();
            foreach(var key in keys){
                var e=found[key];
                output.Add(new NetNeighbor(key.Item1,key.Item2,e.H,e.V,ox+e.L*pitch,oy+e.B*pitch,ox+e.R*pitch,oy+e.T*pitch));
            }
            return output.ToArray();
        }
        private static int Index(double v,double o,double p,int limit){
            double t=(v-o)/p,r=Math.Round(t);
            if(!TraceSeed.Finite(t)||Math.Abs(t-r)>1e-7||r<0||r>limit)throw new ArgumentException("Off-grid territory");
            return (int)r;
        }
    }
}

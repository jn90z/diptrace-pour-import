using System;
using System.Collections.Generic;
namespace CopperPourGeneration {
    public sealed class SeparatorPoint {
        public readonly double X,Y;
        public SeparatorPoint(double x,double y) {
            if(!TraceSeed.Finite(x)||!TraceSeed.Finite(y)) throw new ArgumentException("Nonfinite point");
            X=x;Y=y;
        }
    }
    public static class SeparatorPath {
        // Nodes are candidate bends and endpoints in a caller-defined corridor.
        // The caller must validate the full swept separator segment, including
        // physical copper, obstacles and corridor topology.
        private sealed class Edge {
            public int To,Direction; public double Length;
            public Edge(int to,int direction,double length){To=to;Direction=direction;Length=length;}
        }
        public static SeparatorPoint[] Find(SeparatorPoint[] nodes,int start,int end,
            Func<SeparatorPoint,SeparatorPoint,bool> legal,double bendPenalty,double shortPenalty,double preferredLength) {
            if(nodes==null||nodes.Length<2||nodes.Length>512||start<0||end<0||start>=nodes.Length||end>=nodes.Length||start==end||legal==null||
               !TraceSeed.Finite(bendPenalty)||bendPenalty<0||!TraceSeed.Finite(shortPenalty)||shortPenalty<0||
               !TraceSeed.Finite(preferredLength)||preferredLength<=0) throw new ArgumentException("Invalid separator search");
            int n=nodes.Length;
            var edges=new List<Edge>[n];
            for(int i=0;i<n;i++){if(nodes[i]==null)throw new ArgumentException("Missing node");edges[i]=new List<Edge>();}
            for(int i=0;i<n;i++) for(int j=i+1;j<n;j++) {
                double dx=nodes[j].X-nodes[i].X,dy=nodes[j].Y-nodes[i].Y;
                double len=Math.Sqrt(dx*dx+dy*dy);
                if(!TraceSeed.Finite(len)||len<=0) continue;
                int d=Direction(dx,dy);
                if(d<0||!legal(nodes[i],nodes[j]))continue;
                edges[i].Add(new Edge(j,d,len));edges[j].Add(new Edge(i,(d+4)%8,len));
            }
            // Incoming direction is part of the search state. State 8 is the
            // initial direction; cost includes bends and short segments.
            int count=n*9,initial=start*9+8;
            var dist=new double[count];var prev=new int[count];var done=new bool[count];
            for(int i=0;i<count;i++){dist[i]=Double.PositiveInfinity;prev[i]=-1;}
            dist[initial]=0;int goal=-1;
            for(int iteration=0;iteration<count;iteration++){
                int s=-1;double best=Double.PositiveInfinity;
                for(int i=0;i<count;i++)if(!done[i]&&dist[i]<best){s=i;best=dist[i];}
                if(s<0)break;
                done[s]=true;int node=s/9,dir=s%9;
                if(node==end){goal=s;break;}
                foreach(var e in edges[node]){
                    // A reversal is never a useful separator turn.
                    if(dir!=8&&(dir+4)%8==e.Direction)continue;
                    // Adjacent headings are 45 degrees apart. Disallow
                    // 135-degree changes (acute interior corners).
                    if(dir!=8){int turn=Math.Abs(dir-e.Direction);turn=Math.Min(turn,8-turn);if(turn>2)continue;}
                    int next=e.To*9+e.Direction;
                    double cost=e.Length+(dir!=8&&dir!=e.Direction?bendPenalty:0)
                        +shortPenalty*Math.Max(0,preferredLength-e.Length)/preferredLength;
                    if(best+cost<dist[next]){dist[next]=best+cost;prev[next]=s;}
                }
            }
            if(goal<0)return new SeparatorPoint[0];
            var path=new List<SeparatorPoint>();
            for(int s=goal;s>=0;s=prev[s])path.Add(nodes[s/9]);
            path.Reverse();
            // Merge collinear forward segments only when the replacement
            // itself passes the full corridor validator.
            for(int i=1;i+1<path.Count;){
                var a=path[i-1];var b=path[i];var c=path[i+1];
                if(Direction(b.X-a.X,b.Y-a.Y)==Direction(c.X-b.X,c.Y-b.Y)&&legal(a,c))path.RemoveAt(i);
                else i++;
            }
            return path.ToArray();
        }
        private static int Direction(double dx,double dy){
            double ax=Math.Abs(dx),ay=Math.Abs(dy);
            if(ax==0&&ay==0)return -1;
            if(dy==0)return dx>0?0:4;
            if(dx==0)return dy>0?2:6;
            if(Math.Abs(ax-ay)>1e-9*Math.Max(ax,ay))return -1;
            return dx>0?(dy>0?1:7):(dy>0?3:5);
        }
    }
}

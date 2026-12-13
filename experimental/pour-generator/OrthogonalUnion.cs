using System;
using System.Collections.Generic;
using System.Linq;
namespace CopperPourGeneration {
    public sealed class CopperContour {
        public readonly string Net;
        public readonly double[] XY;
        public readonly bool IsHole;
        public CopperContour(string net,double[] xy,bool hole) {Net=net;XY=xy;IsHole=hole;}
    }
    public static class OrthogonalUnion {
        private struct P : IEquatable<P> {
            public readonly int X,Y;
            public P(int x,int y){X=x;Y=y;}
            public bool Equals(P p){return X==p.X&&Y==p.Y;}
            public override bool Equals(object o){return o is P&&Equals((P)o);}
            public override int GetHashCode(){unchecked{return X*397^Y;}}
        }
        private static int Index(double v,double origin,double pitch) {
            double t=(v-origin)/pitch, r=Math.Round(t);
            if(!TraceSeed.Finite(t)||Math.Abs(t-r)>1e-7||r<0||r>2000000)
                throw new ArgumentException("Rectangle not on allocation grid");
            return (int)r;
        }
        private static void Edge(Dictionary<P,HashSet<P>> edges,P a,P b) {
            HashSet<P> reverse;
            if(edges.TryGetValue(b,out reverse)&&reverse.Remove(a)) {
                if(reverse.Count==0) edges.Remove(b);
                return;
            }
            HashSet<P> targets;
            if(!edges.TryGetValue(a,out targets)){targets=new HashSet<P>();edges.Add(a,targets);}
            if(!targets.Add(b)) throw new ArgumentException("Duplicate boundary edge");
        }
        public static CopperContour[] Merge(CopperRectangle[] rectangles,double ox,double oy,double pitch) {
            if(rectangles==null||!TraceSeed.Finite(ox)||!TraceSeed.Finite(oy)||!TraceSeed.Finite(pitch)||pitch<=0)
                throw new ArgumentException("Invalid grid");
            var groups=new SortedDictionary<string,HashSet<P>>(StringComparer.Ordinal);
            var occupied=new HashSet<P>();
            foreach(var r in rectangles) {
                if(r==null||String.IsNullOrEmpty(r.Net)) throw new ArgumentException("Missing rectangle net");
                int l=Index(r.Left,ox,pitch),b=Index(r.Bottom,oy,pitch),h=Index(r.Right,ox,pitch),t=Index(r.Top,oy,pitch);
                if(l>=h||b>=t||(long)(h-l)*(t-b)>2000000) throw new ArgumentException("Invalid rectangle size");
                HashSet<P> cells;
                if(!groups.TryGetValue(r.Net,out cells)){cells=new HashSet<P>();groups.Add(r.Net,cells);}
                for(int y=b;y<t;y++) for(int x=l;x<h;x++) {
                    var p=new P(x,y);
                    if(!occupied.Add(p)) throw new ArgumentException("Overlapping input rectangles");
                    if(occupied.Count>2000000) throw new ArgumentException("Allocation size limit");
                    cells.Add(p);
                }
            }
            var result=new List<CopperContour>();
            foreach(var group in groups) {
                var edges=new Dictionary<P,HashSet<P>>();
                foreach(var p in group.Value) {
                    var a=p;var b=new P(p.X+1,p.Y);var c=new P(p.X+1,p.Y+1);var d=new P(p.X,p.Y+1);
                    Edge(edges,a,b);Edge(edges,b,c);Edge(edges,c,d);Edge(edges,d,a);
                }
                // A point-touching boundary has ambiguous topology. Reject rather than
                // silently join separate islands or create a self-touching ring.
                var incoming=new Dictionary<P,int>();
                foreach(var e in edges) {
                    if(e.Value.Count!=1) throw new InvalidOperationException("Point-touching boundary requires decomposition");
                    foreach(var q in e.Value) {int n;incoming.TryGetValue(q,out n);incoming[q]=n+1;}
                }
                foreach(var e in edges) {int n;if(!incoming.TryGetValue(e.Key,out n)||n!=1) throw new InvalidOperationException("Nonmanifold boundary");}
                var starts=edges.Keys.OrderBy(p=>p.X).ThenBy(p=>p.Y).ToArray();
                long totalArea2=0;
                foreach(var start in starts) {
                    if(!edges.ContainsKey(start)) continue;
                    var ring=new List<P>();var p=start;
                    do {
                        ring.Add(p);
                        var q=edges[p].First();edges.Remove(p);p=q;
                    } while(!p.Equals(start));
                    var corners=new List<P>();long area2=0;
                    for(int i=0;i<ring.Count;i++) {
                        var a=ring[(i+ring.Count-1)%ring.Count];var b=ring[i];var c=ring[(i+1)%ring.Count];
                        area2+=(long)b.X*c.Y-(long)c.X*b.Y;
                        if((a.X==b.X&&b.X==c.X)||(a.Y==b.Y&&b.Y==c.Y)) continue;
                        corners.Add(b);
                    }
                    if(corners.Count<4||area2==0) throw new InvalidOperationException("Degenerate contour");
                    totalArea2+=area2;
                    var xy=new double[corners.Count*2];
                    for(int i=0;i<corners.Count;i++){xy[2*i]=ox+corners[i].X*pitch;xy[2*i+1]=oy+corners[i].Y*pitch;}
                    result.Add(new CopperContour(group.Key,xy,area2<0));
                }
                if(totalArea2!=2L*group.Value.Count) throw new InvalidOperationException("Copper area mismatch");
            }
            return result.ToArray();
        }
    }
}

using System;
using System.Collections.Generic;
using System.Linq;
namespace CopperPourGeneration {
    public static class HoleSafeContours {
        // Grid rectangles are disjoint by construction. For a net with a hole
        // or a point-touch, retain its original rectangles rather than export
        // an exterior that fills the hole. Other nets retain merged contours.
        public static CopperContour[] Build(CopperRectangle[] rectangles,double ox,double oy,double pitch) {
            if(rectangles==null) throw new ArgumentNullException("rectangles");
            // Validate the entire grid before allowing any per-net fallback.
            var occupied=new HashSet<Tuple<int,int>>();
            foreach(var r in rectangles) {
                if(r==null||String.IsNullOrEmpty(r.Net)) throw new ArgumentException("Missing net");
                int l=Index(r.Left,ox,pitch),b=Index(r.Bottom,oy,pitch),h=Index(r.Right,ox,pitch),t=Index(r.Top,oy,pitch);
                if(l>=h||b>=t||(long)(h-l)*(t-b)>2000000) throw new ArgumentException("Invalid rectangle");
                for(int y=b;y<t;y++) for(int x=l;x<h;x++) {
                    if(!occupied.Add(Tuple.Create(x,y))) throw new ArgumentException("Overlapping rectangles");
                    if(occupied.Count>2000000) throw new ArgumentException("Allocation size limit");
                }
            }
            var result=new List<CopperContour>();
            foreach(var group in rectangles.GroupBy(r=>r.Net).OrderBy(g=>g.Key,StringComparer.Ordinal)) {
                var parts=group.OrderBy(r=>r.Left).ThenBy(r=>r.Bottom).ThenBy(r=>r.Right).ThenBy(r=>r.Top).ToArray();
                CopperContour[] merged=null;
                try { merged=OrthogonalUnion.Merge(parts,ox,oy,pitch); }
                catch(InvalidOperationException e) {
                    if(e.Message!="Point-touching boundary requires decomposition") throw;
                }
                if(merged!=null&&!merged.Any(r=>r.IsHole)) result.AddRange(merged);
                else foreach(var r in parts)
                    result.Add(new CopperContour(r.Net,new[]{r.Left,r.Bottom,r.Right,r.Bottom,r.Right,r.Top,r.Left,r.Top},false));
            }
            return result.ToArray();
        }
        private static int Index(double v,double origin,double pitch) {
            if(!TraceSeed.Finite(origin)||!TraceSeed.Finite(pitch)||pitch<=0) throw new ArgumentException("Invalid grid");
            double t=(v-origin)/pitch,r=Math.Round(t);
            if(!TraceSeed.Finite(t)||Math.Abs(t-r)>1e-7||r<0||r>2000000) throw new ArgumentException("Off-grid rectangle");
            return (int)r;
        }
    }
}

using System;
namespace CopperPourGeneration {
    public sealed class JunctionPlan {
        public readonly string LeftNet,LowerNet,UpperNet;
        public readonly SeparatorPoint Bottom,Top,Right,Junction;
        internal JunctionPlan(string l,string lo,string hi,SeparatorPoint b,SeparatorPoint t,SeparatorPoint r,SeparatorPoint j){
            LeftNet=l;LowerNet=lo;UpperNet=hi;Bottom=b;Top=t;Right=r;Junction=j;
        }
    }
    public static class ThreeNetJunction {
        // Initial topology: one net on the left and two stacked on the right.
        // The input adjacency envelopes are evidence, not final geometry.
        // Caller must establish left-side ownership from physical evidence;
        // canonical adjacency IDs do not encode orientation.
        // Returns null for ambiguous or unsupported layouts.
        public static JunctionPlan Plan(NetNeighbor[] neighbors,string verifiedLeftNet,double left,double bottom,double right,double top,double tolerance){
            if(neighbors==null||neighbors.Length!=3||!TraceSeed.Finite(left)||!TraceSeed.Finite(bottom)||
                !TraceSeed.Finite(right)||!TraceSeed.Finite(top)||left>=right||bottom>=top||
                !TraceSeed.Finite(tolerance)||tolerance<0)throw new ArgumentException("Invalid junction domain");
            NetNeighbor horizontal=null,a=null,b=null;
            foreach(var n in neighbors){
                if(n==null)throw new ArgumentException("Missing adjacency");
                if(n.HorizontalWitnesses>0&&n.VerticalWitnesses==0){if(a==null)a=n;else if(b==null)b=n;else return null;}
                else if(n.VerticalWitnesses>0&&n.HorizontalWitnesses==0){if(horizontal!=null)return null;horizontal=n;}
                else return null;
            }
            if(a==null||b==null||horizontal==null)return null;
            if(a.Bottom>b.Bottom){var swap=a;a=b;b=swap;}
            string shared=Has(b,a.NetA)?a.NetA:Has(b,a.NetB)?a.NetB:null;
            if(shared==null||shared!=verifiedLeftNet)return null;
            string lower=a.NetA==shared?a.NetB:a.NetA,upper=b.NetA==shared?b.NetB:b.NetA;
            if(lower==upper||!Has(horizontal,lower)||!Has(horizontal,upper))return null;
            double lo=Math.Max(a.Left,b.Left),hi=Math.Min(a.Right,b.Right);
            if(lo>hi||Math.Abs(a.Bottom-bottom)>tolerance||Math.Abs(b.Top-top)>tolerance||
                Math.Abs(horizontal.Right-right)>tolerance||a.Top> b.Bottom+tolerance)return null;
            double x=(lo+hi)/2,y=(horizontal.Bottom+horizontal.Top)/2;
            if(x<=left||x>=right||y<=bottom||y>=top||
                Math.Abs(a.Top-horizontal.Bottom)>tolerance||Math.Abs(b.Bottom-horizontal.Top)>tolerance||
                Math.Abs(horizontal.Left-hi)>tolerance)return null;
            return new JunctionPlan(shared,lower,upper,new SeparatorPoint(x,bottom),new SeparatorPoint(x,top),
                new SeparatorPoint(right,y),new SeparatorPoint(x,y));
        }
        private static bool Has(NetNeighbor n,string net){return n.NetA==net||n.NetB==net;}
    }
}

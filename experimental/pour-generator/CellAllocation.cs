using System;
using System.Collections.Generic;
namespace CopperPourGeneration {
    public sealed class CopperRectangle {
        public readonly string Net;
        public readonly double Left,Bottom,Right,Top;
        public CopperRectangle(string net,double l,double b,double r,double t) {
            Net=net;Left=l;Bottom=b;Right=r;Top=t;
        }
    }
    // Reference orthogonal preview, not a vector engine or production DRC.
    public static class CellAllocation {
        public static CopperRectangle[] Generate(BoardDomain board,TraceSeed[] traces,PadSeed[] pads,
            double originX,double originY,int columns,int rows,double pitch,
            double clearance,double edgeClearance,double exclusionClearance) {
            if(board==null||traces==null||pads==null||!TraceSeed.Finite(originX)||!TraceSeed.Finite(originY)||
                !TraceSeed.Finite(pitch)||pitch<=0||!TraceSeed.Finite(clearance)||clearance<=0||
                !TraceSeed.Finite(edgeClearance)||edgeClearance<0||
                !TraceSeed.Finite(exclusionClearance)||exclusionClearance<0||
                columns<=0||rows<=0||(long)columns*rows>2000000)
                throw new ArgumentException("Invalid or oversized allocation grid");
            double radius=pitch/Math.Sqrt(2);
            var rectangles=new List<CopperRectangle>();
            var previous=new Dictionary<Tuple<string,int,int>,int>();
            for(int row=0;row<rows;row++) {
                var current=new Dictionary<Tuple<string,int,int>,int>();
                string owner=null; int start=0;
                for(int col=0;col<=columns;col++) {
                    string next=null;
                    if(col<columns) {
                        double x=originX+(col+0.5)*pitch,y=originY+(row+0.5)*pitch;
                        if(board.Allows(x,y,edgeClearance,exclusionClearance,radius)) {
                            // Distance functions are 1-Lipschitz. A margin of
                            // 2*radius+clearance guarantees a cell remains at
                            // least clearance/2 from the nearest-net bisector.
                            next=CopperTerritory.Nearest(traces,pads,x,y,2*radius+clearance);
                            if(next!=null) {
                                foreach(var t in traces)
                                    if(t.Net!=next && t.Distance(x,y)<=clearance+radius) {next=null;break;}
                                if(next!=null) foreach(var p in pads)
                                    if(p.Net!=next && p.Distance(x,y)<=clearance+radius) {next=null;break;}
                            }
                        }
                    }
                    if(next==owner) continue;
                    if(owner!=null) {
                        var key=Tuple.Create(owner,start,col);
                        int index;
                        double top=originY+(row+1)*pitch;
                        if(previous.TryGetValue(key,out index)) {
                            var old=rectangles[index];
                            rectangles[index]=new CopperRectangle(owner,old.Left,old.Bottom,old.Right,top);
                        } else {
                            index=rectangles.Count;
                            rectangles.Add(new CopperRectangle(owner,originX+start*pitch,originY+row*pitch,originX+col*pitch,top));
                        }
                        current.Add(key,index);
                    }
                    owner=next;start=col;
                }
                previous=current;
            }
            return rectangles.ToArray();
        }
    }
}

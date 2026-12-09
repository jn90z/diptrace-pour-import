using System;

// Experimental storage model. All arrays are owned by the snapshot.
public sealed class PourBoardSnapshot {
    public struct Point {
        public readonly double X, Y;
        public Point(double x, double y) { X = x; Y = y; }
    }
    public struct Bounds {
        public readonly double MinX, MaxX, MinY, MaxY;
        public Bounds(double minX, double maxX, double minY, double maxY) {
            MinX = minX; MaxX = maxX; MinY = minY; MaxY = maxY;
        }
        public bool Intersects(Bounds other) {
            return MinX <= other.MaxX && MaxX >= other.MinX &&
                   MinY <= other.MaxY && MaxY >= other.MinY;
        }
    }
    public struct Polygon {
        public readonly int Offset, Count, Layer;
        public readonly Bounds Box;
        public Polygon(int offset, int count, int layer, Bounds box) {
            Offset = offset; Count = count; Layer = layer; Box = box;
        }
    }
    private readonly Point[] vertices;
    private readonly Polygon[] polygons;
    public int Count { get { return polygons.Length; } }
    public int VertexCount { get { return vertices.Length; } }
    public Polygon GetPolygon(int index) { return polygons[index]; }
    public Point GetVertex(int index) { return vertices[index]; }

    public PourBoardSnapshot(double[][] coordinates, int[] layers) {
        if (coordinates == null || layers == null || coordinates.Length != layers.Length)
            throw new ArgumentException("Mismatched polygon inputs");
        int total = 0;
        foreach (double[] xy in coordinates) {
            if (xy == null || xy.Length < 6 || xy.Length % 2 != 0)
                throw new ArgumentException("Invalid polygon coordinates");
            total = checked(total + xy.Length / 2);
        }
        vertices = new Point[total];
        polygons = new Polygon[coordinates.Length];
        int offset = 0;
        for (int i = 0; i < coordinates.Length; i++) {
            double[] xy = coordinates[i];
            double minX = double.PositiveInfinity, minY = double.PositiveInfinity;
            double maxX = double.NegativeInfinity, maxY = double.NegativeInfinity;
            for (int j = 0; j < xy.Length; j += 2) {
                double x = xy[j], y = xy[j+1];
                if (double.IsNaN(x) || double.IsInfinity(x) || double.IsNaN(y) || double.IsInfinity(y))
                    throw new ArgumentException("Nonfinite polygon coordinate");
                vertices[offset+j/2] = new Point(x,y);
                minX = Math.Min(minX,x); maxX = Math.Max(maxX,x);
                minY = Math.Min(minY,y); maxY = Math.Max(maxY,y);
            }
            polygons[i] = new Polygon(offset,xy.Length/2,layers[i],new Bounds(minX,maxX,minY,maxY));
            offset += xy.Length/2;
        }
    }
}

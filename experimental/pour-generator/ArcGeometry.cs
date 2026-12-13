using System;
namespace CopperPourGeneration {
 public static class ArcGeometry {
  public static double[] SubdivideArc(double ax,double ay,double mx,double my,double bx,double by,double tolerance) {
    if(!(tolerance>0) || double.IsInfinity(tolerance)) throw new ArgumentException("Invalid arc tolerance");
    // Solve the circumcenter relative to A to reduce cancellation from large offsets.
    double ux=mx-ax,uy=my-ay,vx=bx-ax,vy=by-ay;
    double det=2*(ux*vy-uy*vx);
    if(det==0 || double.IsNaN(det) || double.IsInfinity(det)) throw new ArgumentException("Degenerate arc");
    double u2=ux*ux+uy*uy,v2=vx*vx+vy*vy;
    double cx=(u2*vy-v2*uy)/det,cy=(ux*v2-vx*u2)/det;
    double radius=Math.Sqrt(cx*cx+cy*cy);
    if(!(radius>0)||double.IsInfinity(radius)) throw new ArgumentException("Invalid arc radius");
    double start=Math.Atan2(-cy,-cx),mid=Math.Atan2(uy-cy,ux-cx),end=Math.Atan2(vy-cy,vx-cx);
    double turn=2*Math.PI;
    double sweep=(end-start+turn)%turn, middle=(mid-start+turn)%turn;
    // Select the signed sweep that actually passes through the middle point.
    if(middle>sweep) sweep-=turn;
    // Invert the chord sagitta formula; cap the angular step independently.
    double step=4*Math.Asin(Math.Sqrt(Math.Min(1,tolerance/(2*radius))));
    step=Math.Min(step,Math.PI/2);
    double count=Math.Ceiling(Math.Abs(sweep)/step);
    if(!(count>=1)||count>65536) throw new ArgumentException("Arc subdivision exceeds safe limit");
    int n=(int)count;
    double[] result=new double[2*(n+1)];
    result[0]=ax;result[1]=ay;
    for(int i=1;i<n;i++) {
      double angle=start+sweep*i/n;
      result[2*i]=ax+cx+radius*Math.Cos(angle);
      result[2*i+1]=ay+cy+radius*Math.Sin(angle);
    }
    result[2*n]=bx;result[2*n+1]=by;
    return result;
  }
 }
}

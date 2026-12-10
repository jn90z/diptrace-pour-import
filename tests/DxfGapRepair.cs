using System;

/// <summary>Conservative endpoint closure for a single linear contour.
/// Does not join separate entities or modify the supplied vertices.</summary>
public static class DxfGapRepair {
    /// <summary>Attempts to close an open contour by adding its implicit closing edge.
    /// The gap must not exceed the supplied physical tolerance, converted by the
    /// caller into drawing units. A valid simple ring is required after closure.
    /// No vertex is moved, and the original array is never modified.
    /// This local check does not establish clearance from neighboring contours.</summary>
    /// <param name="points">Open boundary, without an exact repeated endpoint.</param>
    /// <param name="tolerance">Maximum permitted endpoint gap in drawing units.</param>
    /// <param name="gap">Measured endpoint distance, or NaN for insufficient vertices.</param>
    /// <returns>True only if the proposed implicit closing edge passes validation.</returns>
    public static bool CanClose(DxfArcGeometry.Point[] points,double tolerance,out double gap) {
        if(points==null) throw new ArgumentNullException("points");
        if(double.IsNaN(tolerance)||double.IsInfinity(tolerance)||tolerance<=0)
            throw new ArgumentOutOfRangeException("tolerance");
        gap=double.NaN;
        if(points.Length<3) return false;
        var a=points[0]; var b=points[points.Length-1];
        double dx=a.X-b.X,dy=a.Y-b.Y;
        gap=Math.Sqrt(dx*dx+dy*dy);
        if(double.IsNaN(gap)||double.IsInfinity(gap)||gap==0||gap>tolerance) return false;
        return DxfRingValidator.Validate(points).Length==0;
    }
}

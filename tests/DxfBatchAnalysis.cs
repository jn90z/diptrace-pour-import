using System;
using System.Threading;

/// <summary>Schedules independent local contour analysis jobs. Results retain
/// input order regardless of worker completion order. Cross-contour checks
/// must run after this batch; workers do not modify XML or call PowerShell.</summary>
public static class DxfBatchAnalysis {
    /// <summary>Runs local geometry analysis using the existing concurrent scheduler.
    /// The caller must not mutate contour vertices while analysis is running.
    /// Cancellation is observed between jobs, not within an individual contour.
    /// Unexpected worker failures abort the batch rather than return partial results.</summary>
    public static DxfContourAnalysis.Result[] Run(DxfPolylineReader.Contour[] contours,
        double sagitta,double tolerance,int maxVertices,bool repair,int workers,
        CancellationToken cancellation) {
        return ConcurrentPourScheduler.Run<DxfPolylineReader.Contour,DxfContourAnalysis.Result>(
            contours,workers,delegate(DxfPolylineReader.Contour contour) {
                return DxfContourAnalysis.Analyze(contour,sagitta,tolerance,maxVertices,repair);
            },cancellation);
    }
}

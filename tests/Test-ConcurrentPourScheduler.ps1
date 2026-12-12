#requires -Version 5.1
$ErrorActionPreference = 'Stop'
$source = Get-Content -Raw (Join-Path (Split-Path $PSScriptRoot -Parent) 'src/Dxf/DxfGeometry.cs')
Add-Type -TypeDefinition ($source + @'

public static class ConcurrentPourSchedulerTests {
    public static void Run() {
        foreach (int size in new int[] {0, 1, 100, 250, 500, 1000, 2000}) {
            var jobs = new int[size];
            for (int i = 0; i < size; i++) jobs[i] = i;
            foreach (int workers in new int[] {1, 2, 4, 8}) {
                var seen = new int[size];
                var results = ConcurrentPourScheduler.Run<int, int>(jobs, workers,
                    delegate(int job) {
                        Interlocked.Increment(ref seen[job]);
                        Thread.SpinWait((job % 17) * 100);
                        return job * job;
                    }, CancellationToken.None);
                for (int i = 0; i < size; i++)
                    if (seen[i] != 1 || results[i] != i * i)
                        throw new Exception("Incorrect job execution or result order");
            }
        }
        bool failed = false;
        try {
            ConcurrentPourScheduler.Run<int, int>(new int[] {1,2,3}, 2,
                delegate(int job) { throw new InvalidOperationException("Synthetic failure"); },
                CancellationToken.None);
        } catch (AggregateException) { failed = true; }
        if (!failed) throw new Exception("Worker failure was not propagated");
        using (var stop = new CancellationTokenSource()) {
            stop.Cancel();
            bool cancelled = false;
            try {
                ConcurrentPourScheduler.Run<int, int>(new int[] {1}, 1,
                    delegate(int job) { return job; }, stop.Token);
            } catch (OperationCanceledException) { cancelled = true; }
            if (!cancelled) throw new Exception("Cancellation was not propagated");
        }
    }
}
'@)
[ConcurrentPourSchedulerTests]::Run()
Write-Host 'Concurrent scheduler synthetic tests passed.'

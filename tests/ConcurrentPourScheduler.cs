using System;
using System.Collections.Concurrent;
using System.Threading;
using System.Threading.Tasks;

// Prototype: workers must use immutable input and must never invoke PowerShell.
public static class ConcurrentPourScheduler {
    public static TResult[] Run<TJob, TResult>(TJob[] jobs, int maxWorkers,
        Func<TJob, TResult> analyze, CancellationToken cancellation) {
        if (jobs == null) throw new ArgumentNullException("jobs");
        if (analyze == null) throw new ArgumentNullException("analyze");
        if (maxWorkers < 1) throw new ArgumentOutOfRangeException("maxWorkers");
        cancellation.ThrowIfCancellationRequested();
        var results = new TResult[jobs.Length];
        if (jobs.Length == 0) return results;
        var pending = new ConcurrentQueue<int>();
        for (int i = 0; i < jobs.Length; i++) pending.Enqueue(i);
        using (var stop = CancellationTokenSource.CreateLinkedTokenSource(cancellation)) {
            int count = Math.Min(maxWorkers, jobs.Length);
            var workers = new Task[count];
            for (int w = 0; w < count; w++) {
                workers[w] = Task.Factory.StartNew(delegate {
                    try {
                        int index;
                        while (!stop.IsCancellationRequested && pending.TryDequeue(out index)) {
                            stop.Token.ThrowIfCancellationRequested();
                            results[index] = analyze(jobs[index]);
                        }
                    } catch {
                        stop.Cancel();
                        throw;
                    }
                }, CancellationToken.None, TaskCreationOptions.None, TaskScheduler.Default);
            }
            Task.WaitAll(workers);
            cancellation.ThrowIfCancellationRequested();
        }
        return results;
    }
}

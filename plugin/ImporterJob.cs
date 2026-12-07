using System;
using System.ComponentModel;
using System.Diagnostics;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;

namespace CopperPourImporter
{
    // If DipTrace terminates its plugin, close the settings window and engine with it.
    internal sealed class ImporterJob : IDisposable
    {
        private readonly SafeFileHandle handle;

        public ImporterJob()
        {
            const int extendedLimitInformation = 9;
            const uint killOnJobClose = 0x2000;
            handle = CreateJobObject(IntPtr.Zero, null);
            if (handle.IsInvalid)
                throw new Win32Exception();
            var settings = new ExtendedLimits();
            settings.Basic.LimitFlags = killOnJobClose;
            if (!SetInformationJobObject(handle, extendedLimitInformation, ref settings,
                (uint)Marshal.SizeOf(typeof(ExtendedLimits))))
            {
                var error = new Win32Exception();
                handle.Dispose();
                throw error;
            }
        }

        public void Add(Process process)
        {
            if (AssignProcessToJobObject(handle, process.Handle))
                return;
            var error = new Win32Exception();
            if (!process.HasExited)
                process.Kill();
            throw error;
        }

        public void Dispose()
        {
            handle.Dispose();
        }

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern SafeFileHandle CreateJobObject(IntPtr attributes, string name);

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern bool SetInformationJobObject(SafeFileHandle job, int kind,
            ref ExtendedLimits limits, uint length);

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern bool AssignProcessToJobObject(SafeFileHandle job, IntPtr process);

        [StructLayout(LayoutKind.Sequential)]
        private struct BasicLimits
        {
            public long PerProcessUserTime;
            public long PerJobUserTime;
            public uint LimitFlags;
            public UIntPtr MinimumWorkingSet;
            public UIntPtr MaximumWorkingSet;
            public uint ActiveProcessLimit;
            public UIntPtr Affinity;
            public uint PriorityClass;
            public uint SchedulingClass;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct ExtendedLimits
        {
            public BasicLimits Basic;
            public ulong ReadOperations;
            public ulong WriteOperations;
            public ulong OtherOperations;
            public ulong ReadBytes;
            public ulong WriteBytes;
            public ulong OtherBytes;
            public UIntPtr ProcessMemoryLimit;
            public UIntPtr JobMemoryLimit;
            public UIntPtr PeakProcessMemory;
            public UIntPtr PeakJobMemory;
        }
    }
}

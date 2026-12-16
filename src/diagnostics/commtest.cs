// commtest.cs - low-level Win32 serial test, isolates what .NET SerialPort does on Open():
//   step 1: CreateFile(\\.\COMx, FILE_FLAG_OVERLAPPED), SetCommState 115200 8N1, DTR+RTS, SetCommMask
//   step 2: WaitCommEvent() with an OVERLAPPED (this is the background "event loop" of SerialPort,
//           which DataReceived/PinChanged depend on), wait N ms, then CancelIo + CloseHandle
//   with --sync, step 2 uses a non-overlapped handle and a 2nd thread calling SetCommMask(0) to release it.
// Build: scripts/build-diagnostics.sh   (or csc.exe with /platform:x64 to compare)
// Usage: commtest.exe COM3 [--sync] [--ms 2000]
using System;
using System.Runtime.InteropServices;
using System.Threading;

class CommTest
{
    [StructLayout(LayoutKind.Sequential)] struct DCB { public int DCBlength, BaudRate, Flags; public short wReserved, XonLim, XoffLim; public byte ByteSize, Parity, StopBits; public sbyte XonChar, XoffChar, ErrorChar, EofChar, EvtChar; public short wReserved1; }
    [StructLayout(LayoutKind.Sequential)] struct OVERLAPPED { public IntPtr Internal, InternalHigh; public int Offset, OffsetHigh; public IntPtr hEvent; }
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)] static extern IntPtr CreateFile(string n, uint a, uint s, IntPtr sec, uint d, uint f, IntPtr t);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool GetCommState(IntPtr h, ref DCB d);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool SetCommState(IntPtr h, ref DCB d);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool SetCommMask(IntPtr h, uint m);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool EscapeCommFunction(IntPtr h, uint f);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool WaitCommEvent(IntPtr h, out uint m, IntPtr ov);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool CancelIo(IntPtr h);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool CloseHandle(IntPtr h);
    [DllImport("kernel32.dll", SetLastError = true)] static extern IntPtr CreateEvent(IntPtr a, bool m, bool i, string n);
    [DllImport("kernel32.dll", SetLastError = true)] static extern uint WaitForSingleObject(IntPtr h, uint ms);

    static int Main(string[] args)
    {
        string port = args.Length > 0 ? args[0] : "COM3";
        bool sync = Array.IndexOf(args, "--sync") >= 0;
        int ms = 2000; int k = Array.IndexOf(args, "--ms"); if (k >= 0 && k + 1 < args.Length) ms = int.Parse(args[k + 1]);
        Console.WriteLine("== commtest " + port + " (" + (IntPtr.Size * 8) + "-bit, " + (sync ? "non-overlapped" : "overlapped") + ")");
        IntPtr h = CreateFile(@"\\.\" + port, 0xC0000000, 0, IntPtr.Zero, 3, sync ? 0u : 0x40000000u, IntPtr.Zero);
        if (h == new IntPtr(-1)) { Console.WriteLine("CreateFile failed err=" + Marshal.GetLastWin32Error()); return 2; }
        DCB d = new DCB(); d.DCBlength = Marshal.SizeOf(d);
        Console.WriteLine("GetCommState: " + GetCommState(h, ref d) + " baud was " + d.BaudRate);
        d.BaudRate = 115200; d.ByteSize = 8; d.Parity = 0; d.StopBits = 0; d.Flags = 1; // fBinary
        Console.WriteLine("SetCommState 115200 8N1: " + SetCommState(h, ref d) + " err=" + Marshal.GetLastWin32Error());
        Console.WriteLine("SETDTR: " + EscapeCommFunction(h, 5) + "  SETRTS: " + EscapeCommFunction(h, 3));
        Console.WriteLine("SetCommMask(EV_RXCHAR|EV_CTS|EV_DSR|EV_RLSD|EV_ERR): " + SetCommMask(h, 0x1 | 0x8 | 0x10 | 0x20 | 0x80));
        Console.Out.Flush();
        uint mask;
        if (sync)
        {
            Thread t = new Thread(delegate() { Thread.Sleep(ms); Console.WriteLine("releasing wait with SetCommMask(0): " + SetCommMask(h, 0)); });
            t.Start();
            Console.WriteLine("WaitCommEvent (blocking) ..."); Console.Out.Flush();
            bool r = WaitCommEvent(h, out mask, IntPtr.Zero);
            Console.WriteLine("WaitCommEvent returned " + r + " mask=0x" + mask.ToString("X") + " err=" + Marshal.GetLastWin32Error());
            t.Join();
        }
        else
        {
            IntPtr ov = Marshal.AllocHGlobal(Marshal.SizeOf(typeof(OVERLAPPED)));
            OVERLAPPED o = new OVERLAPPED(); o.hEvent = CreateEvent(IntPtr.Zero, true, false, null);
            Marshal.StructureToPtr(o, ov, false);
            Console.WriteLine("WaitCommEvent (overlapped) ..."); Console.Out.Flush();
            bool r = WaitCommEvent(h, out mask, ov);
            int err = Marshal.GetLastWin32Error();
            Console.WriteLine("WaitCommEvent returned " + r + " err=" + err + (err == 997 ? " (ERROR_IO_PENDING, normal)" : ""));
            Console.Out.Flush();
            uint w = WaitForSingleObject(o.hEvent, (uint)ms);
            Console.WriteLine("after " + ms + " ms: wait result=" + w + (w == 0x102 ? " (timeout, normal - no data)" : " (event signalled)"));
            Console.WriteLine("CancelIo: " + CancelIo(h));
            Thread.Sleep(200);
        }
        Console.WriteLine("CloseHandle: " + CloseHandle(h));
        Console.WriteLine("RESULT: PASS - process survived WaitCommEvent");
        return 0;
    }
}

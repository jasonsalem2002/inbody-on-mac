// portlist.cs - list COM ports the way .NET (and LookinBody) sees them, then try to open each.
// Build: scripts/build-diagnostics.sh
// Usage: portlist.exe [--baud 115200] [--no-open] [--echo] [--rtscts] [--hold ms] [COMx ...]
//   --echo    after opening, register a DataReceived handler (needs Wine WaitCommEvent support), send
//             "PING-portlist\r\n" and wait 3 s for a reply (use with pty_echo.py, or a loopback plug)
//   --rtscts  use Handshake.RequestToSend (hardware flow control) like LookinBody does later
//   --hold ms keep the port open this long before closing (default 200)
// Exit code: 0 = at least one port listed AND opened, 1 = ports listed but none opened, 2 = no ports.
using System;
using System.IO.Ports;
using Microsoft.Win32;

static class SetupPorts
{
    [System.Runtime.InteropServices.DllImport("setupapi.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode)]
    static extern IntPtr SetupDiGetClassDevs(ref Guid g, string e, IntPtr w, int f);
    [System.Runtime.InteropServices.DllImport("setupapi.dll")]
    static extern bool SetupDiEnumDeviceInfo(IntPtr s, int i, byte[] d);
    [System.Runtime.InteropServices.DllImport("setupapi.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode)]
    static extern bool SetupDiGetDeviceRegistryProperty(IntPtr s, byte[] d, int prop, out int type, byte[] buf, int size, out int req);
    [System.Runtime.InteropServices.DllImport("setupapi.dll")]
    static extern bool SetupDiDestroyDeviceInfoList(IntPtr s);
    public static void Dump()
    {
        Guid ports = new Guid("4D36E978-E325-11CE-BFC1-08002BE10318");
        IntPtr set = SetupDiGetClassDevs(ref ports, null, IntPtr.Zero, 0x2 /*DIGCF_PRESENT*/);
        if (set == new IntPtr(-1)) { Console.WriteLine("   (SetupDiGetClassDevs failed)"); return; }
        int n = 0;
        for (int i = 0; ; i++)
        {
            byte[] d = new byte[IntPtr.Size == 8 ? 32 : 28];
            BitConverter.GetBytes(d.Length).CopyTo(d, 0);
            if (!SetupDiEnumDeviceInfo(set, i, d)) break;
            n++;
            byte[] b = new byte[1024]; int t, r;
            string fn = SetupDiGetDeviceRegistryProperty(set, d, 0xC /*FRIENDLYNAME*/, out t, b, b.Length, out r) ? Z(b) : "(no friendly name)";
            b = new byte[1024];
            string hw = SetupDiGetDeviceRegistryProperty(set, d, 0x1 /*HARDWAREID*/, out t, b, b.Length, out r) ? Z(b) : "-";
            Console.WriteLine("   " + fn + "   hwid=" + hw);
        }
        if (n == 0) Console.WriteLine("   (no devices - normal under Wine; LookinBody then falls back to GetPortNames)");
        SetupDiDestroyDeviceInfoList(set);
    }
    static string Z(byte[] b) { string s = System.Text.Encoding.Unicode.GetString(b); int z = s.IndexOf('\0'); return z >= 0 ? s.Substring(0, z) : s; }
}

class PortList
{
    static int Main(string[] args)
    {
        int baud = 115200;
        bool open = true, echo = false, rtscts = false;
        int hold = 200;
        System.Collections.Generic.List<string> explicitPorts = new System.Collections.Generic.List<string>();
        for (int i = 0; i < args.Length; i++)
        {
            if (args[i] == "--baud" && i + 1 < args.Length) baud = int.Parse(args[++i]);
            else if (args[i] == "--no-open") open = false;
            else if (args[i] == "--echo") echo = true;
            else if (args[i] == "--rtscts") rtscts = true;
            else if (args[i] == "--hold" && i + 1 < args.Length) hold = int.Parse(args[++i]);
            else explicitPorts.Add(args[i]);
        }

        Console.WriteLine("== portlist: .NET " + Environment.Version + ", " + (IntPtr.Size * 8) + "-bit process");

        // 1. Raw registry view (what GetPortNames reads)
        Console.WriteLine("-- HKLM\\HARDWARE\\DEVICEMAP\\SERIALCOMM:");
        try
        {
            using (RegistryKey k = Registry.LocalMachine.OpenSubKey(@"HARDWARE\DEVICEMAP\SERIALCOMM"))
            {
                if (k == null) Console.WriteLine("   (key does not exist)");
                else
                {
                    string[] names = k.GetValueNames();
                    if (names.Length == 0) Console.WriteLine("   (key empty)");
                    foreach (string n in names) Console.WriteLine("   " + n + " = " + k.GetValue(n));
                }
            }
        }
        catch (Exception e) { Console.WriteLine("   registry read failed: " + e.Message); }

        // 1b. SetupAPI "Ports" class (LookinBody looks here first, by friendly name)
        Console.WriteLine("-- SetupAPI Ports class {4D36E978-E325-11CE-BFC1-08002BE10318}:");
        try { SetupPorts.Dump(); } catch (Exception e) { Console.WriteLine("   SetupAPI query failed: " + e.Message); }

        // 2. What LookinBody gets
        string[] ports;
        try { ports = SerialPort.GetPortNames(); }
        catch (Exception e) { Console.WriteLine("GetPortNames threw: " + e); ports = new string[0]; }
        Console.WriteLine("-- SerialPort.GetPortNames(): " + ports.Length + " port(s): " + string.Join(", ", ports));
        if (explicitPorts.Count > 0) ports = explicitPorts.ToArray();
        if (ports.Length == 0)
        {
            Console.WriteLine("RESULT: NO_PORTS (run map-serial.sh with the dongle plugged in)");
            return 2;
        }
        if (!open) { Console.WriteLine("RESULT: LISTED_ONLY"); return 0; }

        // 3. Open/close each at the requested baud (LookinBody probes at 115200 8N1)
        int ok = 0;
        foreach (string p in ports)
        {
            SerialPort sp = new SerialPort(p, baud, Parity.None, 8, StopBits.One);
            sp.ReadTimeout = 300; sp.WriteTimeout = 1000;
            sp.DtrEnable = true; sp.RtsEnable = true;               // LookinBody opens with DTR+RTS on
            if (rtscts) sp.Handshake = Handshake.RequestToSend;
            int events = 0; System.Text.StringBuilder rx = new System.Text.StringBuilder();
            if (echo) sp.DataReceived += delegate(object o, SerialDataReceivedEventArgs ev) {
                System.Threading.Interlocked.Increment(ref events);
                try { lock (rx) rx.Append(sp.ReadExisting()); } catch (Exception ex) { Console.WriteLine("   DataReceived read error: " + ex.Message); }
            };
            try
            {
                Console.WriteLine("   " + p + ": opening @" + baud + " 8N1 DTR+RTS" + (rtscts ? " RTS/CTS" : "") + " ...");
                sp.Open();
                string lines = "";
                try { lines = " CTS=" + sp.CtsHolding + " DSR=" + sp.DsrHolding + " CD=" + sp.CDHolding; } catch { }
                int avail = 0;
                try { avail = sp.BytesToRead; } catch { }
                Console.WriteLine("   " + p + ": OPEN OK @" + baud + lines + " BytesToRead=" + avail);
                if (echo)
                {
                    sp.Write("PING-portlist\r\n");
                    Console.WriteLine("   " + p + ": wrote 15 bytes, waiting 3 s for DataReceived ...");
                    for (int t = 0; t < 30 && events == 0; t++) System.Threading.Thread.Sleep(100);
                    System.Threading.Thread.Sleep(300);
                    string got; lock (rx) got = rx.ToString();
                    Console.WriteLine("   " + p + ": DataReceived fired " + events + " time(s), received " + got.Length + " chars: " + got.Replace("\r", "\\r").Replace("\n", "\\n"));
                    Console.WriteLine(events > 0 ? "   ECHO TEST: PASS (WaitCommEvent/DataReceived works)" : "   ECHO TEST: FAIL (no DataReceived event)");
                }
                System.Threading.Thread.Sleep(hold);
                Console.WriteLine("   " + p + ": closing ...");
                sp.Close();
                Console.WriteLine("   " + p + ": closed OK");
                ok++;
            }
            catch (Exception e)
            {
                Console.WriteLine("   " + p + ": OPEN FAILED - " + e.GetType().Name + ": " + e.Message);
            }
        }
        Console.WriteLine("RESULT: " + ok + "/" + ports.Length + " port(s) opened");
        return ok > 0 ? 0 : 1;
    }
}

// Reads the battery of a Logitech G502 LIGHTSPEED straight from its receiver (HID++ 2.0),
// prints one line and exits. Output: state|percent|millivolts|unix time of the reading
// state: normal, charging, full, sleep, none. Unknown numbers are -1.
using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading;
using Microsoft.Win32.SafeHandles;

static class Program
{
    const byte SoftwareId = 0x0B;
    const int VendorId = 0x046D;

    // Same voltage curve as the Linux hid-logitech-hidpp driver: index 0 = 100%, index 99 = 1%.
    static readonly int[] Curve = {
        4186, 4156, 4143, 4133, 4122, 4113, 4103, 4094, 4086, 4075,
        4067, 4059, 4051, 4043, 4035, 4027, 4019, 4011, 4003, 3997,
        3989, 3983, 3976, 3969, 3961, 3955, 3949, 3942, 3935, 3929,
        3922, 3916, 3909, 3902, 3896, 3890, 3883, 3877, 3870, 3865,
        3859, 3853, 3848, 3842, 3837, 3833, 3828, 3824, 3819, 3815,
        3811, 3808, 3804, 3800, 3797, 3793, 3790, 3787, 3784, 3781,
        3778, 3775, 3772, 3770, 3767, 3764, 3762, 3759, 3757, 3754,
        3751, 3748, 3744, 3741, 3737, 3734, 3730, 3726, 3724, 3720,
        3717, 3714, 3710, 3706, 3702, 3697, 3693, 3688, 3683, 3677,
        3671, 3666, 3662, 3658, 3654, 3646, 3633, 3612, 3579, 3537 };

    static int Main(string[] args)
    {
        try
        {
            if (args.Length == 2 && args[0] == "--simulate") return Simulate(args[1]);
            if (args.Length == 2 && args[0] == "--decode") return Decode(args[1]);
            Run(args.Length == 1 && args[0] == "--raw");
        }
        catch (Exception e)
        {
            Console.Error.WriteLine(e.Message);
            Print("none", -1, -1, 0);
        }
        Console.Out.Flush();
        Environment.Exit(0); // reader threads may still be blocked on the device
        return 0;
    }

    static void Run(bool raw)
    {
        bool receiverFound = false;
        foreach (Channel c in Channel.OpenAll())
        {
            receiverFound = true;
            byte[] r = c.ReadBattery(raw);
            if (r == null) continue;
            int mv = r[0] << 8 | r[1];
            if (mv < 3000 || mv > 5000) continue;
            string state; int percent;
            Interpret(mv, r[2], out state, out percent);
            long now = Now();
            SaveLast(percent, mv, now);
            Print(state, percent, mv, now);
            return;
        }
        if (!receiverFound) { Print("none", -1, -1, 0); return; }
        // The receiver is there but the mouse is silent: asleep, switched off or out of range.
        int p, v; long t;
        if (LoadLast(out p, out v, out t)) Print("sleep", p, v, t);
        else Print("none", -1, -1, 0);
    }

    static void Interpret(int mv, int flags, out string state, out int percent)
    {
        percent = ToPercent(mv);
        state = "normal";
        if ((flags & 0x80) == 0) return;
        int s = flags & 0x07;
        if (s == 1) { state = "full"; percent = 100; }
        else if (s == 0) { state = "charging"; percent = Math.Min(percent, 99); }
        // 2 = has power but is not charging: shown as normal
    }

    static int ToPercent(int mv)
    {
        for (int i = 0; i < Curve.Length; i++) if (mv >= Curve[i]) return Curve.Length - i;
        return 0;
    }

    static int Simulate(string spec)
    {
        string[] p = spec.Split(':');
        Print(p[0], p.Length > 1 ? int.Parse(p[1], CultureInfo.InvariantCulture) : -1, -1, Now());
        return 0;
    }

    static int Decode(string hex) // e.g. 0fd480 = 4052 mV, flags 80
    {
        int v = Convert.ToInt32(hex, 16);
        string state; int percent;
        Interpret(v >> 8, v & 0xFF, out state, out percent);
        Print(state, percent, v >> 8, 0);
        return 0;
    }

    static void Print(string state, int percent, int mv, long time)
    {
        Console.WriteLine(string.Format(CultureInfo.InvariantCulture, "{0}|{1}|{2}|{3}", state, percent, mv, time));
    }

    static long Now() { return (long)(DateTime.UtcNow - new DateTime(1970, 1, 1)).TotalSeconds; }

    static string LastFile { get { return Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "last.txt"); } }

    static void SaveLast(int percent, int mv, long time)
    {
        try { File.WriteAllText(LastFile, string.Format(CultureInfo.InvariantCulture, "{0}|{1}|{2}", percent, mv, time)); }
        catch (IOException) { }
        catch (UnauthorizedAccessException) { }
    }

    static bool LoadLast(out int percent, out int mv, out long time)
    {
        percent = mv = -1; time = 0;
        try
        {
            string[] p = File.ReadAllText(LastFile).Split('|');
            return p.Length == 3 && int.TryParse(p[0], out percent) && int.TryParse(p[1], out mv) && long.TryParse(p[2], out time);
        }
        catch (IOException) { return false; }
        catch (UnauthorizedAccessException) { return false; }
    }

    sealed class Channel
    {
        FileStream writer;
        byte device;
        readonly BlockingCollection<byte[]> inbox = new BlockingCollection<byte[]>();

        // Wired first (C08D), then the LIGHTSPEED receiver (C539) and POWERPLAY (C53A).
        public static IEnumerable<Channel> OpenAll()
        {
            List<string> paths = Hid.Paths();
            foreach (int pid in new[] { 0xC08D, 0xC539, 0xC53A })
            {
                string id = string.Format("vid_{0:x4}&pid_{1:x4}", VendorId, pid);
                var groups = new Dictionary<string, Channel>();
                foreach (string path in paths)
                {
                    if (path.ToLowerInvariant().IndexOf(id, StringComparison.Ordinal) < 0) continue;
                    Hid.Caps caps;
                    if (!Hid.GetCaps(path, out caps) || caps.UsagePage != 0xFF00 || (caps.Usage != 1 && caps.Usage != 2)) continue;
                    FileStream fs = Hid.Open(path, caps.InputLength);
                    if (fs == null) continue;
                    string key = GroupKey(path);
                    Channel c;
                    if (!groups.TryGetValue(key, out c)) groups[key] = c = new Channel { device = (byte)(pid == 0xC08D ? 0xFF : 1) };
                    if (caps.Usage == 2) c.writer = fs;
                    c.Listen(fs, caps.InputLength); // errors arrive on the short-report collection
                }
                foreach (Channel c in groups.Values) if (c.writer != null) yield return c;
            }
        }

        // The short and long collections of one interface differ only in "&colNN" and the last instance digits.
        static string GroupKey(string path)
        {
            string[] p = path.ToLowerInvariant().Split('#');
            if (p.Length < 3) return path;
            int col = p[1].IndexOf("&col", StringComparison.Ordinal);
            int last = p[2].LastIndexOf('&');
            return (col < 0 ? p[1] : p[1].Substring(0, col)) + "#" + (last < 0 ? p[2] : p[2].Substring(0, last));
        }

        void Listen(FileStream fs, int length)
        {
            var t = new Thread(delegate()
            {
                try
                {
                    while (true)
                    {
                        var b = new byte[length];
                        if (fs.Read(b, 0, length) < 5) continue;
                        inbox.Add(b);
                    }
                }
                catch (IOException) { }
                catch (OperationCanceledException) { }
                catch (ObjectDisposedException) { }
            });
            t.IsBackground = true;
            t.Start();
        }

        public byte[] ReadBattery(bool raw)
        {
            // Replies sometimes get lost while the mouse saves power, so one silence does not mean asleep.
            byte index = 0;
            for (int attempt = 0; attempt < 6; attempt++)
            {
                if (index == 0)
                {
                    byte[] f = Request(0, 0, 0x10, 0x01); // root.getFeature(0x1001 battery voltage)
                    if (f == null) continue;
                    if (f[0] == 0) return null;
                    index = f[0];
                }
                byte[] r = Request(index, 0);
                if (r == null) continue;
                if (raw) Console.Error.WriteLine("raw " + BitConverter.ToString(r, 0, 3));
                return r;
            }
            return null;
        }

        byte[] Request(byte feature, byte function, params byte[] data)
        {
            var m = new byte[20];
            byte call = (byte)(function << 4 | SoftwareId);
            m[0] = 0x11; m[1] = device; m[2] = feature; m[3] = call;
            Array.Copy(data, 0, m, 4, data.Length);
            byte[] r;
            while (inbox.TryTake(out r)) { }
            try { writer.Write(m, 0, m.Length); writer.Flush(); }
            catch (IOException) { return null; }
            DateTime end = DateTime.UtcNow.AddMilliseconds(600);
            while (true)
            {
                int left = (int)(end - DateTime.UtcNow).TotalMilliseconds;
                if (left <= 0 || !inbox.TryTake(out r, left)) { Console.Error.WriteLine("no reply"); return null; }
                if (r[1] != device) continue;
                if ((r[2] == 0x8F || r[2] == 0xFF) && r[3] == feature && r[4] == call)
                {
                    Console.Error.WriteLine("error {0:X2} code {1:X2}", r[2], r[5]);
                    return null;
                }
                if (r[2] != feature || r[3] != call) continue;
                var p = new byte[16];
                Array.Copy(r, 4, p, 0, Math.Min(16, r.Length - 4));
                return p;
            }
        }
    }

    static class Hid
    {
        [StructLayout(LayoutKind.Sequential)]
        public struct Caps
        {
            public ushort Usage, UsagePage, InputLength, OutputLength;
            [MarshalAs(UnmanagedType.ByValArray, SizeConst = 28)] public ushort[] Rest;
        }

        [StructLayout(LayoutKind.Sequential)]
        struct InterfaceData { public int Size; public Guid Class; public int Flags; public IntPtr Reserved; }

        [DllImport("hid.dll")] static extern void HidD_GetHidGuid(out Guid g);
        [DllImport("hid.dll")] static extern bool HidD_GetPreparsedData(SafeFileHandle h, out IntPtr p);
        [DllImport("hid.dll")] static extern bool HidD_FreePreparsedData(IntPtr p);
        [DllImport("hid.dll")] static extern int HidP_GetCaps(IntPtr p, out Caps c);
        [DllImport("setupapi.dll", CharSet = CharSet.Unicode)]
        static extern IntPtr SetupDiGetClassDevs(ref Guid g, IntPtr e, IntPtr w, int flags);
        [DllImport("setupapi.dll")]
        static extern bool SetupDiEnumDeviceInterfaces(IntPtr s, IntPtr d, ref Guid g, int i, ref InterfaceData data);
        [DllImport("setupapi.dll", CharSet = CharSet.Unicode)]
        static extern bool SetupDiGetDeviceInterfaceDetail(IntPtr s, ref InterfaceData data, IntPtr detail, int size, IntPtr need, IntPtr info);
        [DllImport("setupapi.dll")] static extern bool SetupDiDestroyDeviceInfoList(IntPtr s);
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        static extern SafeFileHandle CreateFile(string n, uint access, int share, IntPtr sec, int disp, int flags, IntPtr t);

        public static List<string> Paths()
        {
            var list = new List<string>();
            Guid g;
            HidD_GetHidGuid(out g);
            IntPtr set = SetupDiGetClassDevs(ref g, IntPtr.Zero, IntPtr.Zero, 0x12); // present | interfaces
            IntPtr buf = Marshal.AllocHGlobal(2048);
            try
            {
                var d = new InterfaceData { Size = Marshal.SizeOf(typeof(InterfaceData)) };
                for (int i = 0; SetupDiEnumDeviceInterfaces(set, IntPtr.Zero, ref g, i, ref d); i++)
                {
                    Marshal.WriteInt32(buf, IntPtr.Size == 8 ? 8 : 6);
                    if (SetupDiGetDeviceInterfaceDetail(set, ref d, buf, 2048, IntPtr.Zero, IntPtr.Zero))
                        list.Add(Marshal.PtrToStringUni(new IntPtr(buf.ToInt64() + 4)));
                }
            }
            finally { Marshal.FreeHGlobal(buf); SetupDiDestroyDeviceInfoList(set); }
            return list;
        }

        public static bool GetCaps(string path, out Caps caps)
        {
            caps = new Caps();
            using (SafeFileHandle h = CreateFile(path, 0, 3, IntPtr.Zero, 3, 0, IntPtr.Zero))
            {
                IntPtr p;
                if (h.IsInvalid || !HidD_GetPreparsedData(h, out p)) return false;
                HidP_GetCaps(p, out caps);
                HidD_FreePreparsedData(p);
                return true;
            }
        }

        public static FileStream Open(string path, int length)
        {
            SafeFileHandle h = CreateFile(path, 0xC0000000, 3, IntPtr.Zero, 3, 0x40000000, IntPtr.Zero);
            return h.IsInvalid ? null : new FileStream(h, FileAccess.ReadWrite, length, true);
        }
    }
}

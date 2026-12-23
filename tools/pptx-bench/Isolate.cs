// Runs PowerPoint where nobody can see it: on a separate, never-shown Windows desktop. A watcher
// thread kills any PowerPoint process or visible PowerPoint window that turns up on another desktop
// (the operator's), and logs every window PowerPoint opens on the hidden one, so a licence or other
// dialog is found without anyone seeing it. Used by tools/pptx-bench/powerpoint.ps1.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Management;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

public static class Isolate
{
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct STARTUPINFO
    {
        public int cb; public string lpReserved; public string lpDesktop; public string lpTitle;
        public int dwX, dwY, dwXSize, dwYSize, dwXCountChars, dwYCountChars, dwFillAttribute, dwFlags;
        public short wShowWindow, cbReserved2; public IntPtr lpReserved2, hStdInput, hStdOutput, hStdError;
    }
    [StructLayout(LayoutKind.Sequential)]
    struct PROCESS_INFORMATION { public IntPtr hProcess, hThread; public int dwProcessId, dwThreadId; }
    delegate bool EnumProc(IntPtr hWnd, IntPtr lParam);

    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern IntPtr CreateDesktop(string name, IntPtr device, IntPtr devmode, int flags, uint access, IntPtr sa);
    [DllImport("user32.dll")] static extern bool CloseDesktop(IntPtr h);
    [DllImport("user32.dll")] static extern bool EnumDesktopWindows(IntPtr desk, EnumProc f, IntPtr l);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc f, IntPtr l);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out int pid);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] static extern IntPtr GetThreadDesktop(int threadId);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool GetUserObjectInformation(IntPtr h, int index, StringBuilder info, int len, out int needed);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern bool CreateProcess(string app, string cmd, IntPtr pa, IntPtr ta, bool inherit, uint flags, IntPtr env, string dir, ref STARTUPINFO si, out PROCESS_INFORMATION pi);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
    [DllImport("user32.dll")] static extern IntPtr GetProcessWindowStation();

    const uint DESKTOP_ALL = 0x01FF;
    const uint CREATE_NO_WINDOW = 0x08000000;

    static IntPtr desk = IntPtr.Zero;
    static string deskName;
    /// The window station this job runs in: WinSta0 in a logged-in session, another name under a service.
    public static string Station = "WinSta0";
    static Thread watcher;
    static volatile bool running;
    public static readonly List<string> Log = new List<string>();
    static readonly HashSet<IntPtr> seen = new HashSet<IntPtr>();
    static readonly HashSet<IntPtr> before = new HashSet<IntPtr>();
    /// PowerPoint processes seen with a window on the hidden desktop: the only ones cleanup may stop.
    public static readonly HashSet<int> OnHidden = new HashSet<int>();
    static readonly Dictionary<int, bool> automation = new Dictionary<int, bool>();

    public static void Open(string name)
    {
        deskName = name;
        var sb = new StringBuilder(256); int n;
        if (GetUserObjectInformation(GetProcessWindowStation(), 2, sb, 512, out n)) Station = sb.ToString();
        desk = CreateDesktop(name, IntPtr.Zero, IntPtr.Zero, 0, DESKTOP_ALL, IntPtr.Zero);
        if (desk == IntPtr.Zero) throw new Exception("CreateDesktop failed: " + Marshal.GetLastWin32Error());
    }

    /// Starts a program on the hidden desktop, without a console window; returns its process id.
    public static int Start(string app, string cmd)
    {
        var si = new STARTUPINFO();
        si.cb = Marshal.SizeOf(si);
        si.lpDesktop = Station + "\\" + deskName;
        PROCESS_INFORMATION pi;
        if (!CreateProcess(app, cmd, IntPtr.Zero, IntPtr.Zero, false, CREATE_NO_WINDOW, IntPtr.Zero, null, ref si, out pi))
            throw new Exception("CreateProcess failed: " + Marshal.GetLastWin32Error());
        CloseHandle(pi.hThread); CloseHandle(pi.hProcess);
        return pi.dwProcessId;
    }

    static string DesktopOf(Process p)
    {
        try
        {
            foreach (ProcessThread t in p.Threads)
            {
                IntPtr d = GetThreadDesktop(t.Id);
                if (d == IntPtr.Zero) continue;
                var sb = new StringBuilder(256); int n;
                if (GetUserObjectInformation(d, 2, sb, 512, out n)) return sb.ToString(); // UOI_NAME
            }
        }
        catch { }
        return "";
    }

    static string Describe(IntPtr h)
    {
        var t = new StringBuilder(256); var c = new StringBuilder(256);
        GetWindowText(h, t, 256); GetClassName(h, c, 256);
        return "'" + t + "' (" + c + ")";
    }

    static void Say(string s) { lock (Log) Log.Add(DateTime.Now.ToString("HH:mm:ss.fff") + " " + s); }

    /// Started by COM (-Embedding or /automation), not by a person: only those are ever killed.
    static bool Automation(int pid)
    {
        bool a;
        if (automation.TryGetValue(pid, out a)) return a;
        a = false;
        try
        {
            using (var q = new ManagementObjectSearcher("SELECT CommandLine FROM Win32_Process WHERE ProcessId=" + pid))
                foreach (ManagementObject o in q.Get())
                {
                    string c = (o["CommandLine"] as string) ?? "";
                    a = c.IndexOf("embedding", StringComparison.OrdinalIgnoreCase) >= 0 || c.IndexOf("automation", StringComparison.OrdinalIgnoreCase) >= 0;
                }
        }
        catch { }
        automation[pid] = a;
        return a;
    }

    /// Every 50 ms: PowerPoint outside the hidden desktop is killed at once; visible PowerPoint
    /// windows on the hidden desktop are logged.
    public static void Watch()
    {
        running = true;
        EnumWindows((h, l) => { before.Add(h); return true; }, IntPtr.Zero);
        watcher = new Thread(() =>
        {
            var known = new HashSet<int>();
            while (running)
            {
                foreach (var p in Process.GetProcessesByName("POWERPNT"))
                {
                    string d = DesktopOf(p);
                    if (known.Add(p.Id)) Say("PowerPoint pid " + p.Id + " runs on desktop '" + d + "'");
                    if (d != "" && d != deskName && Automation(p.Id)) { Say("KILLED PowerPoint pid " + p.Id + ": it was on desktop '" + d + "'"); try { p.Kill(); } catch { } }
                }
                // this thread lives on the runner's own desktop: what EnumWindows sees is the operator's
                // desktop. Any PowerPoint window there, even an invisible one, means PowerPoint started on
                // it: killed before it can show anything. Other Office programs' new windows are logged.
                EnumWindows((h, l) =>
                {
                    int pid; GetWindowThreadProcessId(h, out pid);
                    if (known.Contains(pid) && !OnHidden.Contains(pid))
                    {
                        if (Automation(pid))
                        {
                            Say("KILLED PowerPoint pid " + pid + ": window on the user's desktop " + Describe(h) + (IsWindowVisible(h) ? " VISIBLE" : " (not visible)"));
                            try { Process.GetProcessById(pid).Kill(); } catch { }
                        }
                        else if (seen.Add(h)) Say("PowerPoint pid " + pid + " opened by a person on the user's desktop, left alone: " + Describe(h));
                    }
                    else if (IsWindowVisible(h) && !before.Contains(h) && seen.Add(h))
                    {
                        string name = "";
                        try { name = Process.GetProcessById(pid).ProcessName; } catch { }
                        if (name.IndexOf("office", StringComparison.OrdinalIgnoreCase) >= 0 || name.StartsWith("MSO", StringComparison.OrdinalIgnoreCase) || name.IndexOf("C2R", StringComparison.OrdinalIgnoreCase) >= 0)
                            Say("new window of " + name + " on the user's desktop: " + Describe(h));
                    }
                    return true;
                }, IntPtr.Zero);
                EnumDesktopWindows(desk, (h, l) =>
                {
                    int pid; GetWindowThreadProcessId(h, out pid);
                    if (known.Contains(pid)) OnHidden.Add(pid);
                    if (known.Contains(pid) && IsWindowVisible(h) && seen.Add(h)) Say("window on the hidden desktop: " + Describe(h));
                    return true;
                }, IntPtr.Zero);
                Thread.Sleep(50);
            }
        });
        watcher.IsBackground = true;
        watcher.Start();
    }

    public static void Close()
    {
        running = false;
        if (watcher != null) watcher.Join(2000);
        if (desk != IntPtr.Zero) CloseDesktop(desk);
    }
}

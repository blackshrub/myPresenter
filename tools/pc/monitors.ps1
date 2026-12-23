# Lists the PC's monitors: name and physical size from EDID, resolution, position, Windows scaling.
# The UI's type sizes and the first-run setup depend on these. Read-only.
Add-Type -TypeDefinition @'
using System; using System.Collections.Generic; using System.Runtime.InteropServices;
public static class Mon {
  [DllImport("user32.dll")] static extern bool SetProcessDpiAwarenessContext(IntPtr v);
  delegate bool EnumProc(IntPtr h, IntPtr dc, IntPtr r, IntPtr d);
  [DllImport("user32.dll")] static extern bool EnumDisplayMonitors(IntPtr dc, IntPtr clip, EnumProc f, IntPtr d);
  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
  struct MI { public int cb; public int l, t, r, b; public int wl, wt, wr, wb; public uint flags;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dev; }
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool GetMonitorInfo(IntPtr h, ref MI mi);
  [DllImport("shcore.dll")] static extern int GetDpiForMonitor(IntPtr h, int type, out uint x, out uint y);
  public static List<string> All() {
    bool aware = SetProcessDpiAwarenessContext(new IntPtr(-4)); // per-monitor v2: real pixels and DPI
    var res = new List<string>();
    res.Add("per-monitor DPI aware: " + aware);
    EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, (h, dc, r, d) => {
      var mi = new MI(); mi.cb = Marshal.SizeOf(typeof(MI)); GetMonitorInfo(h, ref mi);
      uint x, y; GetDpiForMonitor(h, 0, out x, out y);
      res.Add(String.Format("{0}: {1} x {2} px at ({3},{4}), scaling {5}%{6}", mi.dev, mi.r - mi.l, mi.b - mi.t, mi.l, mi.t,
        x * 100 / 96, (mi.flags & 1) != 0 ? ", primary" : ""));
      return true; }, IntPtr.Zero);
    return res;
  }
}
'@
[Mon]::All()
'EDID (physical size; LED processors and capture devices report their own values):'
$names = @{}
Get-CimInstance -Namespace root\wmi -ClassName WmiMonitorID -ErrorAction SilentlyContinue | ForEach-Object {
  $names[$_.InstanceName] = (($_.UserFriendlyName | Where-Object { $_ -ne 0 } | ForEach-Object { [char]$_ }) -join '')
}
Get-CimInstance -Namespace root\wmi -ClassName WmiMonitorBasicDisplayParams -ErrorAction SilentlyContinue | ForEach-Object {
  $w = $_.MaxHorizontalImageSize; $h = $_.MaxVerticalImageSize
  $diag = [math]::Round([math]::Sqrt($w * $w + $h * $h) / 2.54, 1)
  '  {0}: {1} x {2} cm, about {3} inch ({4})' -f $names[$_.InstanceName], $w, $h, $diag, ($_.InstanceName -split '\\')[1]
}

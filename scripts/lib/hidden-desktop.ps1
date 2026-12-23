# Rex-Recomp — autor: Jhowzxcv (https://github.com/Jhowzxcv)
# Roda um programa numa área de trabalho separada do Windows (CreateDesktop): as
# janelas dele não aparecem, não ganham foco e não recebem o teclado/mouse de quem
# usa o PC. Usado pelos testes de fundo (run-game.ps1 -Hidden).
if (-not ('GenRex.HiddenDesktop' -as [type])) {
    Add-Type -ReferencedAssemblies System.Drawing.Common, System.Drawing.Primitives, System.Threading.Thread, Microsoft.Win32.Primitives, System.ComponentModel.Primitives, System.Private.Windows.GdiPlus, System.Private.Windows.Core -ErrorAction Stop -TypeDefinition @"
using System;
using System.ComponentModel;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

namespace GenRex {
public static class HiddenDesktop {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct STARTUPINFO {
        public int cb; public string r1; public string desktop; public string title;
        public int x, y, w, h, cx, cy, fill, flags; public short show, r2; public IntPtr r3, i, o, e;
    }
    [StructLayout(LayoutKind.Sequential)] struct PROCESS_INFORMATION { public IntPtr process, thread; public int pid, tid; }
    [StructLayout(LayoutKind.Sequential)] struct RECT { public int L, T, R, B; }
    delegate bool EnumProc(IntPtr h, IntPtr l);
    [DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern IntPtr CreateDesktopW(string name, IntPtr dev, IntPtr mode, int flags, uint access, IntPtr sa);
    [DllImport("user32.dll", SetLastError = true)] static extern bool SetThreadDesktop(IntPtr d);
    [DllImport("user32.dll")] static extern bool EnumDesktopWindows(IntPtr d, EnumProc p, IntPtr l);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out int pid);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] static extern bool PrintWindow(IntPtr h, IntPtr dc, uint f);
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern bool CreateProcessW(string app, StringBuilder cmd, IntPtr pa, IntPtr ta, bool inherit, uint flags,
        IntPtr env, string dir, ref STARTUPINFO si, out PROCESS_INFORMATION pi);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool SetProcessAffinityMask(IntPtr p, UIntPtr mask);
    [DllImport("kernel32.dll", SetLastError = true)] static extern uint ResumeThread(IntPtr t);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);

    const uint GENERIC_ALL = 0x10000000, CREATE_SUSPENDED = 4;
    static IntPtr desktop = IntPtr.Zero;
    const string Name = "GenRexTeste";

    static IntPtr Desktop() {
        if (desktop == IntPtr.Zero) {
            desktop = CreateDesktopW(Name, IntPtr.Zero, IntPtr.Zero, 0, GENERIC_ALL, IntPtr.Zero);
            if (desktop == IntPtr.Zero) throw new Win32Exception();
        }
        return desktop;
    }

    // priority: classe de prioridade (0x4000 = abaixo do normal); affinity 0 = todos os núcleos.
    public static int Start(string exe, string args, string dir, uint priority, ulong affinity) {
        Desktop();
        var si = new STARTUPINFO(); si.cb = Marshal.SizeOf(si); si.desktop = Name;
        PROCESS_INFORMATION pi;
        var cmd = new StringBuilder("\"" + exe + "\" " + args);
        if (!CreateProcessW(exe, cmd, IntPtr.Zero, IntPtr.Zero, false, priority | CREATE_SUSPENDED, IntPtr.Zero, dir, ref si, out pi))
            throw new Win32Exception();
        if (affinity != 0) SetProcessAffinityMask(pi.process, (UIntPtr)affinity);
        ResumeThread(pi.thread);
        CloseHandle(pi.thread); CloseHandle(pi.process);
        return pi.pid;
    }

    // Captura a maior janela visível do processo, sem trocar a área de trabalho ativa.
    public static string Capture(int pid, string file) {
        string result = "sem janela";
        var d = Desktop();
        var t = new Thread(() => {
            try {
                if (!SetThreadDesktop(d)) { result = "SetThreadDesktop: " + new Win32Exception().Message; return; }
                IntPtr best = IntPtr.Zero; long area = 0;
                EnumDesktopWindows(d, (h, l) => {
                    int p; GetWindowThreadProcessId(h, out p); RECT r;
                    if (p == pid && IsWindowVisible(h) && GetWindowRect(h, out r)) {
                        long a = (long)(r.R - r.L) * (r.B - r.T); if (a > area) { area = a; best = h; }
                    }
                    return true;
                }, IntPtr.Zero);
                if (best == IntPtr.Zero) return;
                RECT q; GetWindowRect(best, out q);
                using (var bmp = new Bitmap(q.R - q.L, q.B - q.T)) {
                    using (var g = Graphics.FromImage(bmp)) {
                        IntPtr dc = g.GetHdc(); bool ok = PrintWindow(best, dc, 2); g.ReleaseHdc(dc);
                        result = (ok ? "ok " : "PrintWindow falhou ") + bmp.Width + "x" + bmp.Height;
                    }
                    bmp.Save(file);
                }
            } catch (Exception e) { result = e.Message; }
        });
        t.Start(); t.Join();
        return result;
    }
}
}
"@
}
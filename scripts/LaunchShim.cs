// Launch.exe 转发壳：把 MiDropShellExt.dll 传入的命令行原样转交给
// 官方 C:\Program Files\MI\XiaomiPCManager\Launch.exe。
// 原因：MiDropShellExt.dll 的 Invoke 会按“自己所在目录向上 3 层 + \Launch.exe”
// 推算启动器路径，并把继承的共享内存句柄传给子进程，因此需要把外置目录
// 搭成 6.0.2.47\MiSmartShare\MiDropShellExt.dll 的结构，并在根放一个 Launch.exe。
using System;
using System.IO;
using System.Runtime.InteropServices;

static class LaunchShim
{
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)]
    static extern IntPtr GetCommandLineW();

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern bool CreateProcessW(string lpApplicationName, string lpCommandLine,
        IntPtr lpProcessAttributes, IntPtr lpThreadAttributes, bool bInheritHandles,
        uint dwCreationFlags, IntPtr lpEnvironment, string lpCurrentDirectory,
        ref STARTUPINFO lpStartupInfo, out PROCESS_INFORMATION lpProcessInformation);

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct STARTUPINFO
    {
        public int cb;
        public string lpReserved;
        public string lpDesktop;
        public string lpTitle;
        public int dwX, dwY, dwXSize, dwYSize, dwXCountChars, dwYCountChars, dwFillAttribute, dwFlags;
        public short wShowWindow, cbReserved2;
        public IntPtr lpReserved2, hStdInput, hStdOutput, hStdError;
    }

    [StructLayout(LayoutKind.Sequential)]
    struct PROCESS_INFORMATION
    {
        public IntPtr hProcess, hThread;
        public int dwProcessId, dwThreadId;
    }

    static string FindRealLaunch()
    {
        string pf = Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles);
        string[] candidates = new string[]
        {
            Path.Combine(pf, @"MI\XiaomiPCManager\Launch.exe"),
            @"C:\Program Files\MI\XiaomiPCManager\Launch.exe"
        };
        foreach (string c in candidates)
        {
            if (File.Exists(c)) return c;
        }
        return null;
    }

    static int Main()
    {
        string real = FindRealLaunch();
        if (real == null) return 2;

        string cmd = Marshal.PtrToStringUni(GetCommandLineW()) ?? "";
        string rest = "";
        if (cmd.Length > 0)
        {
            if (cmd[0] == '"')
            {
                int q = cmd.IndexOf('"', 1);
                if (q > 0 && q + 1 < cmd.Length) rest = cmd.Substring(q + 1).TrimStart();
            }
            else
            {
                int sp = cmd.IndexOf(' ');
                if (sp > 0) rest = cmd.Substring(sp + 1).TrimStart();
            }
        }

        string cmdline = "\"" + real + "\"" + (rest.Length > 0 ? " " + rest : "");
        STARTUPINFO si = new STARTUPINFO();
        si.cb = Marshal.SizeOf(typeof(STARTUPINFO));
        PROCESS_INFORMATION pi;
        bool ok = CreateProcessW(real, cmdline, IntPtr.Zero, IntPtr.Zero, true, 0,
            IntPtr.Zero, null, ref si, out pi);
        return ok ? 0 : 3;
    }
}
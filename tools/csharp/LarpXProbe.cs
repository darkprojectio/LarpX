// LarpX Next — C# (.NET Framework) probe helper.
// Compiled with the built-in .NET Framework csc.exe as tools/bin/larpx-probe-cs.exe.
using System;
using System.Diagnostics;
using System.Globalization;
using System.Text;

internal static class Program
{
    private static string Esc(string s)
    {
        if (s == null) return "";
        return s.Replace("\\", "\\\\").Replace("\"", "\\\"");
    }

    private static void Main()
    {
        var ci = CultureInfo.InvariantCulture;
        long workingSetMb = Process.GetCurrentProcess().WorkingSet64 / (1024 * 1024);
        long uptimeSec = Environment.TickCount / 1000;
        string runtime = ".NET Framework " + Esc(Environment.Version.ToString());
        string os = Esc(Environment.OSVersion.VersionString);
        Console.WriteLine(string.Format(
            ci,
            "{{\"ok\":true,\"language\":\"C#\",\"runtime\":\"{0}\",\"os\":\"{1}\",\"cpus\":{2},\"working_set_mb\":{3},\"uptime_sec\":{4}}}",
            runtime, os, Environment.ProcessorCount, workingSetMb, uptimeSec
        ));
    }
}

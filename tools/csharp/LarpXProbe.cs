// LarpX Next — C# (.NET Framework) probe helper.
// Compiled with the built-in .NET Framework csc.exe as tools/bin/larpx-probe-cs.exe.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Text;

internal static class Program
{
    private static string Esc(string value)
    {
        if (value == null) return "";
        var sb = new StringBuilder(value.Length + 8);
        foreach (char c in value)
        {
            switch (c)
            {
                case '\\': sb.Append("\\\\"); break;
                case '"': sb.Append("\\\""); break;
                case '\n': sb.Append("\\n"); break;
                case '\r': sb.Append("\\r"); break;
                case '\t': sb.Append("\\t"); break;
                default:
                    if (c < 32) sb.AppendFormat("\\u{0:x4}", (int)c);
                    else sb.Append(c);
                    break;
            }
        }
        return sb.ToString();
    }

    private static string DrivesJson()
    {
        var parts = new List<string>();
        try
        {
            foreach (DriveInfo drive in DriveInfo.GetDrives())
            {
                try
                {
                    if (drive.DriveType != DriveType.Fixed && drive.DriveType != DriveType.Removable) continue;
                    if (!drive.IsReady) continue;
                    double totalGb = drive.TotalSize / (1024.0 * 1024.0 * 1024.0);
                    double freeGb = drive.AvailableFreeSpace / (1024.0 * 1024.0 * 1024.0);
                    parts.Add(string.Format(
                        CultureInfo.InvariantCulture,
                        "{{\"letter\":\"{0}\",\"type\":\"{1}\",\"format\":\"{2}\",\"total_gb\":{3:0.00},\"free_gb\":{4:0.00}}}",
                        Esc(drive.Name), Esc(drive.DriveType.ToString().ToLowerInvariant()),
                        Esc(drive.DriveFormat), totalGb, freeGb
                    ));
                }
                catch { }
            }
        }
        catch { }
        return "[" + string.Join(",", parts.ToArray()) + "]";
    }

    private static void Main()
    {
        var ci = CultureInfo.InvariantCulture;
        Process process = Process.GetCurrentProcess();
        long workingSetMb = process.WorkingSet64 / (1024 * 1024);
        long privateMb = process.PrivateMemorySize64 / (1024 * 1024);
        int threads = 0;
        try { threads = process.Threads.Count; } catch { }
        long uptimeSec = Environment.TickCount / 1000;
        string runtime = ".NET Framework " + Esc(Environment.Version.ToString());
        string os = Esc(Environment.OSVersion.VersionString);
        string machine = Esc(Environment.MachineName);
        string user = Esc(Environment.UserName);
        string dir = Esc(Environment.CurrentDirectory);
        string json = string.Format(
            ci,
            "{{\"ok\":true,\"language\":\"C#\",\"runtime\":\"{0}\",\"os\":\"{1}\",\"machine\":\"{2}\",\"user\":\"{3}\","
            + "\"cpus\":{4},\"working_set_mb\":{5},\"private_mb\":{6},\"threads\":{7},\"uptime_sec\":{8},"
            + "\"current_dir\":\"{9}\",\"drives\":{10}}}",
            runtime, os, machine, user, Environment.ProcessorCount,
            workingSetMb, privateMb, threads, uptimeSec, dir, DrivesJson()
        );
        Console.WriteLine(json);
    }
}

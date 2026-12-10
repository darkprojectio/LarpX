using System;
using System.Diagnostics;
using System.IO;
using System.Windows.Forms;

namespace LarpX
{
    internal static class Program
    {
        [STAThread]
        private static void Main()
        {
            string dir = AppDomain.CurrentDomain.BaseDirectory;
            string script = Path.Combine(dir, "LarpX.ps1");

            if (!File.Exists(script))
            {
                MessageBox.Show(
                    "LarpX.ps1 was not found next to LarpX.exe.\n\n" +
                    "Unpack the whole archive into the launcher folder:\nLarpX.exe + LarpX.ps1",
                    "LarpX", MessageBoxButtons.OK, MessageBoxIcon.Error);
                return;
            }

            var psi = new ProcessStartInfo
            {
                FileName = "powershell.exe",
                Arguments = "-NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File \"" + script + "\"",
                WorkingDirectory = dir,
                UseShellExecute = false,
                CreateNoWindow = true
            };

            try
            {
                Process.Start(psi);
            }
            catch (Exception ex)
            {
                MessageBox.Show("Could not start LarpX.ps1:\n" + ex.Message,
                    "LarpX", MessageBoxButtons.OK, MessageBoxIcon.Error);
            }
        }
    }
}

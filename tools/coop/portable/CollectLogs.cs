using System;
using System.Diagnostics;
using System.Windows.Forms;

// CollectLogs.exe: the zip of LogCollector, shown in Explorer. --quiet: no window, the path on stdout.
internal static class CollectLogs
{
    [STAThread]
    private static int Main(string[] args)
    {
        bool quiet = Array.IndexOf(args, "--quiet") >= 0;
        try
        {
            string file = LogCollector.Collect(AppDomain.CurrentDomain.BaseDirectory);
            if (quiet) Console.WriteLine(file);
            else Process.Start("explorer.exe", "/select,\"" + file + "\"");
            return 0;
        }
        catch (Exception error)
        {
            if (quiet) Console.Error.WriteLine(error);
            else MessageBox.Show(error.Message, "Space Rangers HD Co-op", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
    }
}

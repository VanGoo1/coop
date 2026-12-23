using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Diagnostics.Eventing.Reader;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;

// Puts what is needed to look into a problem of a co-op game into one zip: the logs of the player's
// game, of the server it started and of the planetary battle, their settings, the newest saves,
// Windows' own crash records of the package's programs, and a small memory dump (threads' stacks) of
// each copy that is still running, for a game that hangs. Start with summary.txt: the build, each
// session's end, its warnings and errors. Left out: server.pid (the server's administrator key) and
// coopid.txt (it proves whose ranger is whose).
internal static class LogCollector
{
    private const int MaxSaves = 3;
    private const int EventDays = 14;
    private const int SummaryProblems = 40;

    // root: the package's folder. Returns the zip's path.
    public static string Collect(string root)
    {
        root = Path.GetFullPath(root).TrimEnd('\\');
        string profile = Path.Combine(root, "Profile");
        string output = Path.Combine(root, "Reports");
        Directory.CreateDirectory(output);
        string name = "SRHD-report-" + Environment.MachineName + "-" + DateTime.Now.ToString("yyyyMMdd-HHmmss");
        string target = Path.Combine(output, name + ".zip");
        var summary = new StringBuilder();
        var notes = new StringBuilder();
        var sessions = new StringBuilder();

        using (var stream = new FileStream(target, FileMode.Create))
        using (var zip = new ZipArchive(stream, ZipArchiveMode.Create))
        {
            AddFile(zip, Path.Combine(root, "build.txt"), "build.txt", notes);
            AddFolder(zip, profile, "game", sessions, notes);
            AddFolder(zip, Path.Combine(profile, "CoopServer"), "server", sessions, notes);
            string events = CrashEvents(root, notes);
            if (events != "") AddText(zip, "windows-events.txt", events);
            AddDumps(zip, root, output, ServerProcess(profile), notes);

            summary.AppendLine("Collected: " + DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss zzz"));
            string build = Path.Combine(root, "build.txt");
            summary.AppendLine(File.Exists(build) ? ReadShared(build).Trim() : "build.txt is missing");
            summary.AppendLine("Windows crash records of this package: " + (events == "" ? "none" : "see windows-events.txt"));
            summary.AppendLine();
            if (notes.Length > 0) summary.AppendLine("Notes:").Append(notes).AppendLine();
            summary.Append(sessions.Length > 0 ? sessions.ToString() : "No logs: the game has not run from this folder.\r\n");
            AddText(zip, "summary.txt", summary.ToString());
        }
        return target;
    }

    private static void AddFolder(ZipArchive zip, string folder, string inZip, StringBuilder sessions, StringBuilder notes)
    {
        if (!Directory.Exists(folder)) return;
        foreach (string file in Directory.GetFiles(folder, "rangers-fpc.log*").OrderBy(f => f.Length).ThenBy(f => f))
        {
            AddFile(zip, file, inZip + "/" + Path.GetFileName(file), notes);
            try { Summarize(file, inZip + "/" + Path.GetFileName(file), sessions); }
            catch (Exception error) { notes.AppendLine("  " + file + ": " + error.Message); }
        }
        foreach (string file in Directory.GetFiles(folder, "robot_host.log*"))
            AddFile(zip, file, inZip + "/" + Path.GetFileName(file), notes);
        foreach (string file in new[] { "CFG.TXT", "newgame.txt" })
            if (File.Exists(Path.Combine(folder, file)))
                AddFile(zip, Path.Combine(folder, file), inZip + "/" + file, notes);
        string saves = Path.Combine(folder, "Save");
        if (Directory.Exists(saves))
            foreach (FileInfo save in new DirectoryInfo(saves).GetFiles("*.sav").OrderByDescending(f => f.LastWriteTime).Take(MaxSaves))
                AddFile(zip, save.FullName, inZip + "/Save/" + save.Name, notes);
    }

    private static void Summarize(string file, string name, StringBuilder summary)
    {
        string[] lines = ReadShared(file).Split(new[] { "\r\n", "\n" }, StringSplitOptions.RemoveEmptyEntries);
        if (lines.Length == 0) return;
        List<string> problems = lines.Where(l => Regex.IsMatch(l, @"^\S+ \[(WARN|ERROR)\]")).ToList();
        string last = lines[lines.Length - 1];
        summary.AppendLine("== " + name + ": " + Stamp(lines[0]) + " - " + Stamp(last));
        string start = lines.FirstOrDefault(l => l.Contains(" revision="));
        if (start != null) summary.AppendLine("  " + After(start, "SpaceRangersHD_FPC "));
        string mods = lines.FirstOrDefault(l => l.Contains("Active mods:"));
        if (mods != null) summary.AppendLine("  " + mods.Substring(mods.IndexOf("Active mods:", StringComparison.Ordinal)));
        summary.AppendLine(last.Contains("Session ended;")
            ? "  " + After(last, "[thread=main] ")
            : "  NO END OF SESSION: the game crashed, was killed or still runs. Last line: " + last);
        summary.AppendLine("  Warnings and errors: " + problems.Count
            + (problems.Count > SummaryProblems ? ", the last " + SummaryProblems + ":" : ""));
        foreach (string line in problems.Skip(Math.Max(0, problems.Count - SummaryProblems)))
            summary.AppendLine("    " + line);
        summary.AppendLine();
    }

    private static string Stamp(string line)
    {
        int space = line.IndexOf(' ');
        return space > 0 ? line.Substring(0, space) : line;
    }

    private static string After(string line, string mark)
    {
        int at = line.IndexOf(mark, StringComparison.Ordinal);
        return at < 0 ? line : line.Substring(at + mark.Length);
    }

    // A crash that leaves no exception in the log (a stack overflow, a damaged heap) and a window
    // closed as not responding are in Windows' Application log; readable without administrator rights.
    private static string CrashEvents(string root, StringBuilder notes)
    {
        var text = new StringBuilder();
        try
        {
            string query = "*[System[(EventID=1000 or EventID=1002) and TimeCreated[timediff(@SystemTime) <= "
                + (EventDays * 86400000L) + "]]]";
            using (var reader = new EventLogReader(new EventLogQuery("Application", PathType.LogName, query)))
            {
                for (EventRecord record = reader.ReadEvent(); record != null; record = reader.ReadEvent())
                    using (record)
                    {
                        string[] values = record.Properties.Select(p => Convert.ToString(p.Value)).ToArray();
                        if (!values.Any(v => v.StartsWith(root + "\\", StringComparison.OrdinalIgnoreCase))) continue;
                        text.AppendLine(record.TimeCreated + " " + record.ProviderName + " " + record.Id);
                        text.AppendLine("  " + String.Join("\r\n  ", values));
                    }
            }
        }
        catch (Exception error) { notes.AppendLine("  Windows event log: " + error.Message); }
        return text.ToString();
    }

    [DllImport("dbghelp.dll", SetLastError = true)]
    private static extern bool MiniDumpWriteDump(IntPtr process, uint id, SafeHandle file, uint type,
        IntPtr exception, IntPtr user, IntPtr callback);

    // Whether the log's last session ended as it should; a log that is not there has nothing to tell.
    public static bool SessionEnded(string log)
    {
        if (!File.Exists(log)) return true;
        string[] lines = ReadShared(log).Split(new[] { "\r\n", "\n" }, StringSplitOptions.RemoveEmptyEntries);
        return lines.Length == 0 || lines[lines.Length - 1].Contains("Session ended; exit code=0;");
    }

    // The server this player started is gone and its log has no end. A log already told of is not new.
    public static bool ServerCrashed(string profile)
    {
        string log = Path.Combine(profile, "CoopServer", "rangers-fpc.log");
        if (!File.Exists(log) || SessionEnded(log)) return false;
        if ((DateTime.Now - File.GetLastWriteTime(log)).TotalHours > 12) return false;
        try { using (Process.GetProcessById(ServerProcess(profile))) return false; }
        catch (ArgumentException) { return true; } // no such process
    }

    // The first line of server.pid; the second is the key.
    public static int ServerProcess(string profile)
    {
        int id = 0;
        try { Int32.TryParse(ReadShared(Path.Combine(profile, "CoopServer", "server.pid")).Split('\n')[0].Trim(), out id); }
        catch (IOException) { } // no server was started here
        return id;
    }

    private static void AddDumps(ZipArchive zip, string root, string folder, int server, StringBuilder notes)
    {
        foreach (Process process in Process.GetProcessesByName("Rangers"))
            using (process)
            {
                string file = Path.Combine(folder, "dump-" + process.Id + ".tmp");
                try
                {
                    if (!process.MainModule.FileName.StartsWith(root + "\\", StringComparison.OrdinalIgnoreCase)) continue;
                    string kind = process.Id == server ? "server" : "game";
                    bool written;
                    int code;
                    using (var stream = new FileStream(file, FileMode.Create, FileAccess.ReadWrite))
                    {
                        // MiniDumpWithUnloadedModules | MiniDumpWithThreadInfo, over the threads' stacks
                        written = MiniDumpWriteDump(process.Handle, (uint)process.Id, stream.SafeFileHandle, 0x1020,
                            IntPtr.Zero, IntPtr.Zero, IntPtr.Zero);
                        code = Marshal.GetLastWin32Error();
                    }
                    notes.AppendLine("  Running " + kind + ", process " + process.Id
                        + (kind == "game" && !process.Responding ? ", NOT RESPONDING" : "")
                        + (written ? ": dump-" + kind + "-" + process.Id + ".dmp" : ": no dump, error " + code));
                    if (written) AddFile(zip, file, "dump-" + kind + "-" + process.Id + ".dmp", notes);
                }
                catch (Exception error) { notes.AppendLine("  Process " + process.Id + ": " + error.Message); }
                finally { File.Delete(file); }
            }
    }

    // The running game keeps its log open for writing.
    private static FileStream OpenShared(string file)
    {
        return new FileStream(file, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
    }

    private static string ReadShared(string file)
    {
        using (var reader = new StreamReader(OpenShared(file), Encoding.UTF8)) return reader.ReadToEnd();
    }

    private static readonly Regex AdminKey = new Regex(@"(--coop-admin-key=)[0-9A-Za-z]+");

    private static void AddFile(ZipArchive zip, string file, string name, StringBuilder notes)
    {
        try
        {
            if (Path.GetFileName(file).StartsWith("rangers-fpc.log", StringComparison.OrdinalIgnoreCase))
            {
                AddText(zip, name, AdminKey.Replace(ReadShared(file), "$1<key>"));
                return;
            }
            using (FileStream source = OpenShared(file))
            using (Stream target = zip.CreateEntry(name).Open())
                source.CopyTo(target);
        }
        catch (Exception error) { notes.AppendLine("  " + file + ": " + error.Message); }
    }

    private static void AddText(ZipArchive zip, string name, string text)
    {
        using (var writer = new StreamWriter(zip.CreateEntry(name).Open(), new UTF8Encoding(false))) writer.Write(text);
    }
}

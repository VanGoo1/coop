using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Net;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;

namespace CoopLauncher
{
    // A released build, as its update.txt (tools/coop/release.ps1) tells it.
    internal sealed class Release
    {
        public string Revision, Committed, Tag, File, Sha256;
        public long Size;
    }

    // Updates the package in its own folder from the releases on GitHub, which a push to the branch
    // coop makes (.github/workflows/coop-release.yml). Newer is what was committed later: a build
    // that was made here and not pushed yet is not replaced by an older one.
    //
    // Everything happens in <package>\Update, on the same disk: the zip is read, checked and unpacked
    // to "new"; then each part of the package is moved to "old" and the new one to its place, the
    // launcher too (a running program can be moved, not written over), and "done" is written. With no
    // "done" the next start moves the old parts back, so a power cut leaves one whole build.
    // The player's own Profile, Reports and game-path.txt are not of the package and stay.
    internal static class Updater
    {
        public const string Releases = "https://github.com/VanGoo1/coop/releases/";
        private const string Launcher = "PlayCoop.exe", BuildFile = "build.txt";
        private static readonly string[] PlayersOwn = { "Profile", "Reports", "game-path.txt", "Update" };

        // The latest release if it is newer than the package in root, else null.
        public static Release Check(string root, string releases)
        {
            string mine = Value(File.ReadAllText(Path.Combine(root, BuildFile)), "Committed");
            if (mine == "") return null;
            string text;
            using (var response = Open(releases + "latest/download/update.txt"))
            using (var reader = new StreamReader(response.GetResponseStream(), Encoding.UTF8))
            {
                var buffer = new char[8192];
                text = new string(buffer, 0, reader.ReadBlock(buffer, 0, buffer.Length));
            }
            var release = new Release
            {
                Revision = Value(text, "Revision"), Committed = Value(text, "Committed"), Tag = Value(text, "Tag"),
                File = Value(text, "File"), Sha256 = Value(text, "SHA256")
            };
            long.TryParse(Value(text, "Size"), out release.Size);
            if (!Regex.IsMatch(release.Revision, "^[0-9a-f]{40}$") || !Regex.IsMatch(release.Sha256, "^[0-9a-f]{64}$")
                || !Regex.IsMatch(release.Tag, @"^[\w-]+$") || !Regex.IsMatch(release.File, @"^[\w-]+\.zip$")
                || !Regex.IsMatch(release.Committed, @"^\d{4}-\d\d-\d\d \d\d:\d\d:\d\d UTC$") || release.Size <= 0)
                throw new InvalidDataException("The release's update.txt is not understood.");
            return String.CompareOrdinal(release.Committed, mine) > 0 ? release : null;
        }

        // Is a program of the package running: the game, its server, a planetary battle?
        public static bool InUse(string root)
        {
            string bin = Path.Combine(root, "bin") + "\\";
            bool found = false;
            foreach (Process process in Process.GetProcessesByName("Rangers").Concat(Process.GetProcessesByName("robot_host")))
            {
                try { found |= process.MainModule.FileName.StartsWith(bin, StringComparison.OrdinalIgnoreCase); }
                catch (Exception) { } // another user's program, or one that has just ended
                process.Dispose();
            }
            return found;
        }

        // Puts the release in the package's place. progress gets the percent downloaded; 100: installing.
        public static void Install(string root, string releases, Release release, Action<int> progress)
        {
            using (var only = new OnlyOne(root))
            {
                if (!only.Mine) throw new InvalidOperationException("Another launcher window is updating this folder.");
                Recover(root);
                string work = Path.Combine(root, "Update"), fresh = Path.Combine(work, "new");
                Directory.CreateDirectory(fresh);
                string zip = Path.Combine(work, "download.zip");
                Download(releases + "download/" + release.Tag + "/" + release.File, zip, release, progress);
                progress(100);
                Unpack(zip, fresh);
                string package = Path.Combine(fresh, "SRHD-Coop");
                foreach (string needed in new[] { Launcher, BuildFile, @"bin\Rangers.exe" })
                    if (!File.Exists(Path.Combine(package, needed))) throw new InvalidDataException("The update has no " + needed + ".");
                if (Value(File.ReadAllText(Path.Combine(package, BuildFile)), "Revision") != release.Revision)
                    throw new InvalidDataException("The update is of another build than announced.");
                if (InUse(root)) throw new InvalidOperationException("The game or its server was started meanwhile. Try again after it ends.");
                Swap(root, work, package);
            }
        }

        // At the launcher's start: finishes or undoes what an update left. The launcher that updated may
        // still be closing, so its program is asked for a few times.
        public static void CleanUp(string root)
        {
            using (var only = new OnlyOne(root))
            {
                if (!only.Mine) return;
                for (int i = 0; i < 20; i++)
                {
                    try { Recover(root); return; }
                    catch (IOException) { }
                    catch (UnauthorizedAccessException) { }
                    Thread.Sleep(250);
                }
            }
        }

        // "name: value" lines, as in build.txt; "" if there is none.
        public static string Value(string text, string name)
        {
            return Regex.Match(text, "^" + name + @": *(.*?)\s*$", RegexOptions.Multiline).Groups[1].Value;
        }

        private static WebResponse Open(string address)
        {
            // Without it the .NET Framework of an unmarked program offers only TLS 1.0.
            ServicePointManager.SecurityProtocol |= (SecurityProtocolType)3072; // TLS 1.2
            var request = (HttpWebRequest)WebRequest.Create(address);
            request.UserAgent = "SRHD-Coop-Launcher";
            request.Timeout = 15000;
            request.ReadWriteTimeout = 30000;
            return request.GetResponse();
        }

        private static void Download(string address, string target, Release release, Action<int> progress)
        {
            using (var response = Open(address))
            using (var from = response.GetResponseStream())
            using (var to = File.Create(target))
            {
                var buffer = new byte[81920];
                long done = 0;
                int told = -1, count;
                while ((count = from.Read(buffer, 0, buffer.Length)) > 0)
                {
                    to.Write(buffer, 0, count);
                    done += count;
                    if (done > release.Size) break;
                    int percent = (int)(done * 99 / release.Size);
                    if (percent != told) progress(told = percent);
                }
            }
            string sum;
            using (var file = File.OpenRead(target))
            using (var sha = SHA256.Create())
                sum = BitConverter.ToString(sha.ComputeHash(file)).Replace("-", "").ToLowerInvariant();
            if (sum != release.Sha256) throw new InvalidDataException("The download is damaged. Try again.");
        }

        private static void Unpack(string zip, string folder)
        {
            string inside = Path.GetFullPath(folder) + "\\";
            using (var stream = File.OpenRead(zip))
            using (var archive = new ZipArchive(stream, ZipArchiveMode.Read))
                foreach (ZipArchiveEntry entry in archive.Entries)
                {
                    string target = Path.GetFullPath(Path.Combine(folder, entry.FullName));
                    if (!target.StartsWith(inside, StringComparison.OrdinalIgnoreCase)) throw new InvalidDataException("The update is not understood.");
                    if (entry.Name == "") continue;
                    Directory.CreateDirectory(Path.GetDirectoryName(target));
                    using (var from = entry.Open())
                    using (var to = File.Create(target)) from.CopyTo(to);
                }
        }

        private static void Swap(string root, string work, string package)
        {
            string old = Path.Combine(work, "old");
            Directory.CreateDirectory(old);
            // The launcher and build.txt last: until then the old launcher is there to undo the rest.
            List<string> parts = Directory.GetFileSystemEntries(package).Select(Path.GetFileName)
                .OrderBy(p => p == BuildFile ? 2 : p == Launcher ? 1 : 0).ToList();
            if (parts.Any(p => PlayersOwn.Contains(p, StringComparer.OrdinalIgnoreCase)))
                throw new InvalidDataException("The update would replace your own files.");
            try
            {
                foreach (string part in parts)
                {
                    string target = Path.Combine(root, part);
                    if (Exists(target)) Move(target, Path.Combine(old, part));
                    Move(Path.Combine(package, part), target);
                }
                File.WriteAllText(Path.Combine(work, "done"), "");
            }
            catch (Exception)
            {
                Restore(root, work);
                throw;
            }
        }

        private static void Recover(string root)
        {
            string work = Path.Combine(root, "Update"), done = Path.Combine(work, "done");
            if (!Directory.Exists(work)) return;
            if (!File.Exists(done)) Restore(root, work);
            // "done" last: without it what is left of "old" would be moved back.
            foreach (string entry in Directory.GetFileSystemEntries(work).Where(e => e != done))
                if (Directory.Exists(entry)) Directory.Delete(entry, true); else File.Delete(entry);
            File.Delete(done);
            Directory.Delete(work);
        }

        // Moves the old parts back; the new ones aside, as the launcher among them may be running.
        private static void Restore(string root, string work)
        {
            string old = Path.Combine(work, "old");
            if (!Directory.Exists(old)) return;
            string aside = Path.Combine(work, Guid.NewGuid().ToString("N"));
            Directory.CreateDirectory(aside);
            foreach (string kept in Directory.GetFileSystemEntries(old))
            {
                string part = Path.GetFileName(kept), target = Path.Combine(root, part);
                if (Exists(target)) Move(target, Path.Combine(aside, part));
                Move(kept, target);
            }
        }

        private static bool Exists(string path) { return File.Exists(path) || Directory.Exists(path); }

        private static void Move(string from, string to)
        {
            if (Directory.Exists(from)) Directory.Move(from, to); else File.Move(from, to);
        }

        // One update at a time in a folder; the name goes with the process, however it ends.
        private sealed class OnlyOne : IDisposable
        {
            public readonly bool Mine;
            private readonly Mutex mutex;
            public OnlyOne(string root) { mutex = new Mutex(false, @"Local\SrhdCoopUpdate:" + root.ToLowerInvariant().Replace('\\', '/'), out Mine); }
            public void Dispose() { mutex.Dispose(); }
        }
    }
}

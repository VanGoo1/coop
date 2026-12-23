using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Text;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Markup;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using Microsoft.Win32;

namespace CoopLauncher
{
    // The co-op package's launcher (checklist p11-launcher): finds the installed game, starts the
    // packaged engine on its data with the profile of the package's own, and waits for its end. A
    // game that ended without its log's "Session ended" crashed: a report (LogCollector) is made at
    // once. The window is Launcher.xaml.
    // --report: makes a report without a window, its path on stdout.
    // --shot=<png> [--state=nogame|settings|running|crash]: draws the window into a file, for a look at it.
    internal sealed class Launcher
    {
        private const string Title = "Space Rangers HD Co-op";
        private const string GameVersion = "2.1.2500";
        private const string IconOk = "\uE73E", IconWarning = "\uE7BA", IconSearch = "\uE721", IconRunning = "\uE768";

        private static readonly string Root = AppDomain.CurrentDomain.BaseDirectory;
        private static readonly string Engine = Path.Combine(Root, "bin", "Rangers.exe");
        private static readonly string Profile = Path.Combine(Root, "Profile");
        private static readonly string PathFile = Path.Combine(Root, "game-path.txt");
        private static readonly Encoding Latin1 = Encoding.GetEncoding(28591); // bytes kept as they are

        private readonly Window window;
        private string game = "";
        private string report = "";
        private Process running;

        [STAThread]
        private static int Main(string[] args)
        {
            if (args.Contains("--report"))
            {
                try { Console.WriteLine(LogCollector.Collect(Root)); return 0; }
                catch (Exception error) { Console.Error.WriteLine(error); return 1; }
            }
            try
            {
                var launcher = new Launcher();
                string shot = args.Where(a => a.StartsWith("--shot=")).Select(a => a.Substring(7)).FirstOrDefault();
                if (shot != null)
                    launcher.Draw(shot, args.Where(a => a.StartsWith("--state=")).Select(a => a.Substring(8)).FirstOrDefault());
                else
                    new Application().Run(launcher.window);
                return 0;
            }
            catch (Exception error)
            {
                if (args.Length > 0) Console.Error.WriteLine(error);
                else MessageBox.Show(error.Message, Title, MessageBoxButton.OK, MessageBoxImage.Error);
                return 1;
            }
        }

        private Launcher()
        {
            using (Stream xaml = typeof(Launcher).Assembly.GetManifestResourceStream("Launcher.xaml"))
                window = (Window)XamlReader.Load(xaml);
            Part<Grid>("Bar").MouseLeftButtonDown += delegate { window.DragMove(); };
            Click("Minimize", delegate { window.WindowState = WindowState.Minimized; });
            Click("Close", delegate { window.Close(); });
            Click("Play", delegate { if (game == "") ChooseGame(); else StartGame(); });
            Click("OpenSettings", delegate { ShowSettings(true); });
            Click("CloseSettings", delegate { ShowSettings(false); });
            Click("Browse", ChooseGame);
            Click("OpenLogs", OpenLogs);
            Click("MakeReport", delegate { MakeReport(true); });
            Click("ShowReport", delegate { Reveal(report); });

            string build = Path.Combine(Root, "build.txt");
            // "Build: da4db5c (clean), 2026-12-23 17:25"
            Text("Build", File.Exists(build) ? File.ReadLines(build).First().Replace("Build: ", "Build ").Replace(" (clean)", "") : "Build unknown");
            game = FindGame();
            ShowAddresses();
            Refresh();
            WatchRunningGame();
        }

        private T Part<T>(string name) where T : class { return (T)window.FindName(name); }
        private void Text(string name, string text) { Part<TextBlock>(name).Text = text; }
        private void Show(string name, bool on) { Part<UIElement>(name).Visibility = on ? Visibility.Visible : Visibility.Collapsed; }

        // A failed action is told, never closes the launcher.
        private void Click(string name, Action action)
        {
            Part<Button>(name).Click += delegate
            {
                try { action(); }
                catch (Exception error) { MessageBox.Show(window, error.Message, Title, MessageBoxButton.OK, MessageBoxImage.Warning); }
            };
        }

        private void ShowSettings(bool on)
        {
            Show("Settings", on);
            Show("Home", !on);
            Part<Button>("Play").IsDefault = !on;
            Part<Button>(on ? "Browse" : "OpenSettings").Focus();
        }

        // ---- the installed game

        private static bool HasGameData(string folder)
        {
            return !String.IsNullOrWhiteSpace(folder)
                && Path.IsPathRooted(folder)
                && File.Exists(Path.Combine(folder, "CFG", "Main.dat"))
                && File.Exists(Path.Combine(folder, "DATA", "common.pkg"));
        }

        private static string FindGame()
        {
            string saved = File.Exists(PathFile) ? File.ReadAllText(PathFile).Trim() : "";
            if (HasGameData(saved)) return saved;
            try { return Installed().FirstOrDefault(HasGameData) ?? ""; }
            catch (Exception) { return ""; } // an unreadable registry or library: the player chooses
        }

        private static IEnumerable<string> Installed()
        {
            yield return Registry.GetValue(@"HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\GOG.com\Games\1207667113", "path", null) as string;
            string steam = Registry.GetValue(@"HKEY_CURRENT_USER\Software\Valve\Steam", "SteamPath", null) as string;
            if (steam == null) yield break;
            var libraries = new List<string> { steam };
            string list = Path.Combine(steam, "steamapps", "libraryfolders.vdf");
            if (File.Exists(list))
                libraries.AddRange(File.ReadLines(list).Select(l => l.Split('"')).Where(p => p.Length > 3 && p[1] == "path")
                    .Select(p => p[3].Replace(@"\\", @"\")));
            foreach (string library in libraries)
            {
                string common = Path.Combine(library, "steamapps", "common");
                if (!Directory.Exists(common)) continue;
                foreach (string folder in Directory.GetDirectories(common, "Space Rangers*")) yield return folder;
            }
        }

        // The version of the game in the folder, "" if its Rangers.exe does not tell.
        private static string VersionOf(string folder)
        {
            string exe = Path.Combine(folder, "Rangers.exe");
            return File.Exists(exe) ? (FileVersionInfo.GetVersionInfo(exe).ProductVersion ?? "").Trim() : "";
        }

        private void ChooseGame()
        {
            var picker = new OpenFileDialog
            {
                Title = "Choose Rangers.exe of the installed Space Rangers HD: A War Apart",
                Filter = "Space Rangers HD (Rangers.exe)|Rangers.exe"
            };
            if (game != "") picker.InitialDirectory = game;
            if (picker.ShowDialog(window) != true) return;
            string folder = Path.GetDirectoryName(picker.FileName);
            if (!HasGameData(folder))
                throw new InvalidOperationException("This folder has no game data (CFG and DATA).\nChoose Rangers.exe in the folder where the original game is installed.");
            File.WriteAllText(PathFile, folder);
            game = folder;
            Refresh();
        }

        // ---- what the window says

        private void Refresh()
        {
            var play = Part<Button>("Play");
            play.IsEnabled = running == null;
            Show("AddressBlock", game != "" && Part<StackPanel>("Addresses").Children.Count > 0);
            Part<Button>("Browse").IsEnabled = running == null;
            string version = game == "" ? "" : VersionOf(game);
            bool other = version != "" && version != GameVersion;
            Text("GamePath", game == "" ? "Not chosen" : game);
            Part<TextBlock>("GamePath").ToolTip = game == "" ? null : game;
            Text("PathText", game == "" ? "Choose Rangers.exe of the installed game, version " + GameVersion + "."
                : other ? "This is version " + version + ". The co-op needs " + GameVersion + "."
                : "Space Rangers HD: A War Apart " + version);
            if (running != null)
            {
                play.Content = "Running";
                Status(IconRunning, "Cyan", "The game is running", "The launcher waits here. If the game freezes, open Settings and create a report.");
            }
            else if (game == "")
            {
                play.Content = "Choose game";
                Status(IconSearch, "Amber", "Where is Space Rangers HD?", "The co-op needs the original game installed, version " + GameVersion + ".");
            }
            else
            {
                play.Content = "Play";
                if (other) Status(IconWarning, "Amber", "Another version of the game", "Version " + version + " is installed, the co-op needs " + GameVersion + ".");
                else Status(IconOk, "Green", "Ready to play", "Everyone needs the same build, shown below.");
            }
        }

        private void Status(string icon, string colour, string title, string text)
        {
            Text("StatusIcon", icon);
            Part<TextBlock>("StatusIcon").Foreground = (Brush)window.FindResource(colour);
            Text("StatusTitle", title);
            Text("StatusText", text);
        }

        // This computer's addresses, the network with a way out first; VPNs for games (Hamachi,
        // Radmin) are among them, virtual machines' networks are not.
        private void ShowAddresses()
        {
            var panel = Part<StackPanel>("Addresses");
            var found = NetworkInterface.GetAllNetworkInterfaces()
                .Where(n => n.OperationalStatus == OperationalStatus.Up && n.NetworkInterfaceType != NetworkInterfaceType.Loopback
                    && !n.Name.StartsWith("vEthernet") && n.Description.IndexOf("VirtualBox", StringComparison.OrdinalIgnoreCase) < 0
                    && n.Description.IndexOf("VMware", StringComparison.OrdinalIgnoreCase) < 0)
                .OrderByDescending(n => n.GetIPProperties().GatewayAddresses.Count)
                .SelectMany(n => n.GetIPProperties().UnicastAddresses
                    .Where(a => a.Address.AddressFamily == AddressFamily.InterNetwork && !a.Address.ToString().StartsWith("169.254."))
                    .Select(a => new { Address = a.Address.ToString(), n.Name }))
                .Take(2).ToList();
            foreach (var one in found) panel.Children.Add(AddressRow(one.Address, one.Name));
        }

        private UIElement AddressRow(string address, string network)
        {
            var copy = new Button { Content = "Copy", Height = 32, Width = 84, Padding = new Thickness(0), FontSize = 14, Margin = new Thickness(16, 0, 0, 0) };
            System.Windows.Automation.AutomationProperties.SetName(copy, "Copy " + address);
            copy.Click += delegate
            {
                try { Clipboard.SetText(address); copy.Content = "Copied"; }
                catch (System.Runtime.InteropServices.COMException) { copy.Content = "Try again"; } // held by another program
                var timer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(2) };
                timer.Tick += delegate { timer.Stop(); copy.Content = "Copy"; };
                timer.Start();
            };
            var row = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(0, 4, 0, 0) };
            row.Children.Add(new TextBlock { Text = address, FontSize = 17, FontWeight = FontWeights.SemiBold, Foreground = Brushes.White, VerticalAlignment = VerticalAlignment.Center });
            row.Children.Add(new TextBlock { Text = network, FontSize = 14, Foreground = (Brush)window.FindResource("Quiet"), VerticalAlignment = VerticalAlignment.Center,
                Margin = new Thickness(12, 1, 0, 0), MaxWidth = 130, TextTrimming = TextTrimming.CharacterEllipsis });
            row.Children.Add(copy);
            return row;
        }

        // ---- the game's run

        // The first run's settings: the game's own, but for MultiThread. Without it (the original's
        // default) every copy keeps to processor 0, and the player's game and its server would share it.
        private void SeedSettings()
        {
            string target = Path.Combine(Profile, "CFG.TXT"), source = Path.Combine(game, "CFG.TXT");
            if (File.Exists(target) || !File.Exists(source)) return;
            var lines = new List<string>(File.ReadAllLines(source, Latin1));
            lines.RemoveAll(l => l.StartsWith("MultiThread=") || l.StartsWith("CurrentVersion="));
            lines.Add("MultiThread=True");
            lines.Add("CurrentVersion=" + GameVersion); // else the game takes the profile for a new one and resets it
            File.WriteAllLines(target, lines, Latin1);
        }

        private void StartGame()
        {
            Directory.CreateDirectory(Profile);
            SeedSettings();
            Show("Crash", false);
            Watch(Process.Start(new ProcessStartInfo
            {
                FileName = Engine,
                WorkingDirectory = Path.GetDirectoryName(Engine),
                Arguments = "\"--game-dir=" + game + "\" \"--user-dir=" + Profile + "\" --language=russian",
                UseShellExecute = false
            }));
            window.WindowState = WindowState.Minimized;
        }

        // The launcher closed and opened again during the game.
        private void WatchRunningGame()
        {
            foreach (Process process in Process.GetProcessesByName("Rangers"))
            {
                try
                {
                    if (process.Id != LogCollector.ServerProcess(Profile)
                        && String.Equals(process.MainModule.FileName, Engine, StringComparison.OrdinalIgnoreCase))
                    {
                        Watch(process);
                        return;
                    }
                }
                catch (Exception) { } // another user's program, or one that has just ended
                process.Dispose();
            }
        }

        private void Watch(Process process)
        {
            running = process;
            Refresh();
            Task.Factory.StartNew(delegate { process.WaitForExit(); }, TaskCreationOptions.LongRunning)
                .ContinueWith(delegate { GameEnded(); }, TaskScheduler.FromCurrentSynchronizationContext());
        }

        private void GameEnded()
        {
            running.Dispose();
            running = null;
            Refresh();
            if (window.WindowState == WindowState.Minimized) window.WindowState = WindowState.Normal;
            if (!LogCollector.SessionEnded(Path.Combine(Profile, "rangers-fpc.log")))
                CrashReport("The game closed unexpectedly");
            else if (LogCollector.ServerCrashed(Profile))
                CrashReport("The game's server stopped unexpectedly");
        }

        private void CrashReport(string title)
        {
            Text("CrashTitle", title);
            ShowSettings(false);
            MakeReport(false);
        }

        // ---- logs

        private void OpenLogs()
        {
            string log = Path.Combine(Profile, "rangers-fpc.log");
            Directory.CreateDirectory(Profile);
            if (File.Exists(log)) Reveal(log);
            else Process.Start("explorer.exe", "\"" + Profile + "\"");
        }

        private static void Reveal(string file) { Process.Start("explorer.exe", "/select,\"" + file + "\""); }

        private void MakeReport(bool asked)
        {
            var button = Part<Button>("MakeReport");
            button.IsEnabled = false;
            button.Content = "Creating";
            Task.Factory.StartNew(() => LogCollector.Collect(Root)).ContinueWith(task =>
            {
                button.IsEnabled = true;
                button.Content = "Create report";
                if (task.IsFaulted)
                {
                    MessageBox.Show(window, "The report was not made: " + task.Exception.InnerException.Message, Title, MessageBoxButton.OK, MessageBoxImage.Warning);
                    return;
                }
                report = task.Result;
                if (asked) Reveal(report);
                else Show("Crash", true);
            }, TaskScheduler.FromCurrentSynchronizationContext());
        }

        // ---- a picture of the window

        private void Draw(string file, string state)
        {
            if (state == "nogame") { game = ""; Refresh(); }
            if (state == "settings") ShowSettings(true);
            if (state == "crash") Show("Crash", true);
            if (state == "running") { running = Process.GetCurrentProcess(); Refresh(); }
            var root = Part<Grid>("Root");
            var size = new Size(window.Width, window.Height);
            window.Content = null; // its own window is never opened
            var host = new Border { Child = root, Width = size.Width, Height = size.Height, Resources = window.Resources };
            TextElementDefaults(host);
            host.Measure(size);
            host.Arrange(new Rect(size));
            host.UpdateLayout();
            var picture = new RenderTargetBitmap((int)size.Width, (int)size.Height, 96, 96, PixelFormats.Pbgra32);
            picture.Render(host);
            var png = new PngBitmapEncoder();
            png.Frames.Add(BitmapFrame.Create(picture));
            using (var stream = File.Create(file)) png.Save(stream);
        }

        private void TextElementDefaults(DependencyObject host)
        {
            System.Windows.Documents.TextElement.SetFontFamily(host, window.FontFamily);
            System.Windows.Documents.TextElement.SetFontSize(host, window.FontSize);
            System.Windows.Documents.TextElement.SetForeground(host, window.Foreground);
        }
    }
}

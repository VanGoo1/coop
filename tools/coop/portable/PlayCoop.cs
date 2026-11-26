using System;
using System.Diagnostics;
using System.IO;
using System.Windows.Forms;

internal static class PlayCoop
{
    private static bool HasGameData(string folder)
    {
        return !String.IsNullOrWhiteSpace(folder)
            && Path.IsPathRooted(folder)
            && File.Exists(Path.Combine(folder, "CFG", "Main.dat"))
            && File.Exists(Path.Combine(folder, "DATA", "common.pkg"));
    }

    [STAThread]
    private static int Main()
    {
        const string title = "Space Rangers HD Co-op";
        try
        {
            string root = AppDomain.CurrentDomain.BaseDirectory;
            string setting = Path.Combine(root, "game-path.txt");
            string game = File.Exists(setting) ? File.ReadAllText(setting).Trim() : "";
            if (!HasGameData(game))
            {
                using (var picker = new OpenFileDialog())
                {
                    picker.Title = "Оберіть Rangers.exe з оригінальної Space Rangers HD 2.1.2500";
                    picker.Filter = "Space Rangers HD (Rangers.exe)|Rangers.exe";
                    picker.RestoreDirectory = true;
                    do
                    {
                        if (picker.ShowDialog() != DialogResult.OK) return 0;
                        game = Path.GetDirectoryName(picker.FileName);
                        if (HasGameData(game)) break;
                        MessageBox.Show("У цій теці бракує файлів CFG та DATA. Оберіть Rangers.exe з установленої гри.",
                            title, MessageBoxButtons.OK, MessageBoxIcon.Information);
                    } while (true);
                }
                File.WriteAllText(setting, game);
            }

            string bin = Path.Combine(root, "bin");
            string profile = Path.Combine(root, "Profile");
            Directory.CreateDirectory(profile);
            Process.Start(new ProcessStartInfo
            {
                FileName = Path.Combine(bin, "Rangers.exe"),
                WorkingDirectory = bin,
                Arguments = "\"--game-dir=" + game + "\" \"--user-dir=" + profile + "\" --language=russian",
                UseShellExecute = false
            });
            return 0;
        }
        catch (Exception error)
        {
            MessageBox.Show(error.Message, title, MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
    }
}

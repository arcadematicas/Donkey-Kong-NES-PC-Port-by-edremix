using System;
using System.IO;
using System.IO.Compression;
using System.Security.Cryptography;
using System.Windows.Forms;

internal static class Installer
{
    [STAThread]
    private static int Main()
    {
        Application.EnableVisualStyles();
#if !BUNDLED
        string rom = null;
        using (var picker = new OpenFileDialog())
        {
            picker.Title = "Select your Donkey Kong NES ROM";
            picker.Filter = "NES ROM (*.nes)|*.nes";
            picker.CheckFileExists = true;
            if (picker.ShowDialog() != DialogResult.OK) return 2;
            rom = picker.FileName;
            string hash;
            using (var sha = SHA1.Create())
            using (var stream = File.OpenRead(rom))
                hash = BitConverter.ToString(sha.ComputeHash(stream)).Replace("-", "");
            if (hash != "6F0AE51888043F04D8AAA8AAB005B9B6CE1DFE81" &&
                hash != "EE3603417CCB2058866B6C16396503609EF272AE")
            {
                MessageBox.Show("This is not a supported, unmodified Donkey Kong NES ROM.", "Unsupported ROM", MessageBoxButtons.OK, MessageBoxIcon.Error);
                return 3;
            }
        }
#endif
        string appName = "Donkey Kong Arcade NES PC-Port by edremix";
        string defaultPath = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Programs", "DonkeyKongNES");
        using (var folder = new FolderBrowserDialog())
        {
            folder.Description = "Choose where to install " + appName;
            folder.SelectedPath = defaultPath;
            if (folder.ShowDialog() != DialogResult.OK) return 2;
            try
            {
                Directory.CreateDirectory(folder.SelectedPath);
                using (Stream zipStream = typeof(Installer).Assembly.GetManifestResourceStream("payload.zip"))
                using (var archive = new ZipArchive(zipStream, ZipArchiveMode.Read))
                {
                    foreach (var entry in archive.Entries)
                    {
                        string target = Path.GetFullPath(Path.Combine(folder.SelectedPath, entry.FullName));
                        if (!target.StartsWith(Path.GetFullPath(folder.SelectedPath) + Path.DirectorySeparatorChar, StringComparison.OrdinalIgnoreCase))
                            throw new InvalidDataException("Invalid path in installer payload.");
                        if (entry.FullName.EndsWith("/", StringComparison.Ordinal)) Directory.CreateDirectory(target);
                        else { Directory.CreateDirectory(Path.GetDirectoryName(target)); entry.ExtractToFile(target, true); }
                    }
                }
#if BUNDLED
                string[] shortcutNames = { "Donkey Kong NES - World Rev 1", "Donkey Kong NES - Original Edition" };
                string[] romNames = { "World-Rev-1.nes", "Original-Edition.nes" };
#else
                Directory.CreateDirectory(Path.Combine(folder.SelectedPath, "roms"));
                File.Copy(rom, Path.Combine(folder.SelectedPath, "roms", "DonkeyKong.nes"), true);
                string[] shortcutNames = { "Donkey Kong NES" };
                string[] romNames = { "DonkeyKong.nes" };
#endif
                Type shellType = Type.GetTypeFromProgID("WScript.Shell");
                dynamic shell = Activator.CreateInstance(shellType);
                string desktop = Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory);
                for (int i = 0; i < shortcutNames.Length; i++)
                {
                    dynamic link = shell.CreateShortcut(Path.Combine(desktop, shortcutNames[i] + ".lnk"));
                    link.TargetPath = Path.Combine(folder.SelectedPath, "DonkeyKongNES.exe");
                    link.Arguments = "\"" + Path.Combine(folder.SelectedPath, "roms", romNames[i]) + "\"";
                    link.WorkingDirectory = folder.SelectedPath;
                    link.Description = appName;
                    link.Save();
                }
                MessageBox.Show("Installation is complete. A desktop shortcut was created.", "Setup complete", MessageBoxButtons.OK, MessageBoxIcon.Information);
                return 0;
            }
            catch (Exception ex)
            {
                MessageBox.Show("Setup could not complete:\r\n" + ex.Message, "Installation error", MessageBoxButtons.OK, MessageBoxIcon.Error);
                return 1;
            }
        }
    }
}

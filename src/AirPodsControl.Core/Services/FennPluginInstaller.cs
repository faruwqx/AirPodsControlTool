using System.Diagnostics;
using System.Security.Cryptography;
namespace AirPodsControl.Core.Services;

public enum FennPluginSyncResult { NoFenn, NoSource, UpToDate, Installed, Updated, Failed }

/// <summary>
/// Keeps the AirPods Control plugin of the Fenn notch app (https://fenn.click/) in place: when Fenn is installed,
/// copies <c>fenn-plugin\airpods-control</c> from next to the exe into <c>%APPDATA%\Fenn\plugins\airpods-control</c>
/// and writes <c>airpodsctl.path</c> so the plugin finds this copy of airpodsctl.exe. Fenn reads plugins only at
/// start-up, so after an install/update a running Fenn is restarted once.
/// </summary>
public sealed class FennPluginInstaller
{
    public const string PluginFolderName = "airpods-control";
    public const string CtlPathFile = "airpodsctl.path";

    private readonly ILog _log;

    /// <summary>The plugin shipped with the app (release zip / build output).</summary>
    public string SourceDir { get; init; } = Path.Combine(AppContext.BaseDirectory, "fenn-plugin", PluginFolderName);
    /// <summary>%APPDATA%\Fenn — Fenn's data folder; it also exists once Fenn has run.</summary>
    public string FennDataDir { get; init; } = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "Fenn");
    public IReadOnlyList<string> FennExeCandidates { get; init; } = DefaultExeCandidates();
    public Func<bool> IsFennRunning { get; init; } = () => Process.GetProcessesByName("fenn").Length > 0;

    public string DestDir => Path.Combine(FennDataDir, "plugins", PluginFolderName);

    public FennPluginInstaller(ILog log) => _log = log;

    public static IReadOnlyList<string> DefaultExeCandidates()
    {
        static string P(Environment.SpecialFolder f, params string[] parts) =>
            Path.Combine([Environment.GetFolderPath(f), .. parts]);
        return
        [
            P(Environment.SpecialFolder.ProgramFiles, "Fenn", "fenn.exe"),
            P(Environment.SpecialFolder.ProgramFilesX86, "Fenn", "fenn.exe"),
            P(Environment.SpecialFolder.LocalApplicationData, "Programs", "Fenn", "fenn.exe"),
        ];
    }

    public bool IsFennInstalled() =>
        FennExeCandidates.Any(File.Exists) || Directory.Exists(FennDataDir) || SafeRunning();

    private bool SafeRunning() { try { return IsFennRunning(); } catch { return false; } }

    /// <summary>Installs or updates the plugin when Fenn is present. <paramref name="ctlPath"/> is written to
    /// airpodsctl.path (null = leave it). Never throws.</summary>
    public FennPluginSyncResult Sync(string? ctlPath)
    {
        try
        {
            if (!IsFennInstalled()) return FennPluginSyncResult.NoFenn;
            if (!File.Exists(Path.Combine(SourceDir, "plugin.toml")))
            {
                _log.Info($"Fenn found, but the plugin is not shipped next to the app ({SourceDir})");
                return FennPluginSyncResult.NoSource;
            }

            bool fresh = !Directory.Exists(DestDir);
            int changed = 0;
            var wanted = new HashSet<string>(StringComparer.OrdinalIgnoreCase) { CtlPathFile };
            foreach (var src in Directory.EnumerateFiles(SourceDir, "*", SearchOption.AllDirectories))
            {
                var rel = Path.GetRelativePath(SourceDir, src);
                wanted.Add(rel);
                var dst = Path.Combine(DestDir, rel);
                if (SameContent(src, dst)) continue;
                Directory.CreateDirectory(Path.GetDirectoryName(dst)!);
                File.Copy(src, dst, overwrite: true);
                changed++;
            }
            // files an older plugin version had but this one does not
            foreach (var dst in Directory.EnumerateFiles(DestDir, "*", SearchOption.AllDirectories))
            {
                if (wanted.Contains(Path.GetRelativePath(DestDir, dst))) continue;
                File.Delete(dst);
                changed++;
            }
            if (ctlPath is not null)
            {
                var pf = Path.Combine(DestDir, CtlPathFile);
                var current = File.Exists(pf) ? File.ReadAllText(pf).Trim() : null;
                if (!string.Equals(current, ctlPath, StringComparison.OrdinalIgnoreCase))
                {
                    File.WriteAllText(pf, ctlPath + Environment.NewLine);
                    changed++;
                }
            }

            var result = fresh ? FennPluginSyncResult.Installed : changed > 0 ? FennPluginSyncResult.Updated : FennPluginSyncResult.UpToDate;
            if (result != FennPluginSyncResult.UpToDate) _log.Info($"Fenn plugin {result.ToString().ToLowerInvariant()}: {DestDir} ({changed} file(s))");
            return result;
        }
        catch (Exception ex)
        {
            _log.Warn("Fenn plugin sync failed: " + ex.Message);
            return FennPluginSyncResult.Failed;
        }
    }

    /// <summary>Restarts a running Fenn so it loads the new plugin. Returns true when Fenn was restarted.</summary>
    public bool RestartFennIfRunning()
    {
        try
        {
            var procs = Process.GetProcessesByName("fenn");
            if (procs.Length == 0) return false;
            string? exe = null;
            foreach (var p in procs)
            {
                try { exe ??= p.MainModule?.FileName; } catch { /* other integrity level */ }
            }
            exe ??= FennExeCandidates.FirstOrDefault(File.Exists);
            if (exe is null) { _log.Info("Fenn is running, but its exe was not found; restart Fenn to load the plugin"); return false; }
            foreach (var p in procs)
            {
                try { p.Kill(); p.WaitForExit(5000); } catch { }
                p.Dispose();
            }
            Process.Start(new ProcessStartInfo(exe) { UseShellExecute = true });
            _log.Info("Fenn restarted to load the AirPods plugin");
            return true;
        }
        catch (Exception ex)
        {
            _log.Warn("Fenn restart failed: " + ex.Message);
            return false;
        }
    }

    private static bool SameContent(string a, string b)
    {
        if (!File.Exists(b)) return false;
        var fa = new FileInfo(a); var fb = new FileInfo(b);
        if (fa.Length != fb.Length) return false;
        using var sa = fa.OpenRead(); using var sb = fb.OpenRead();
        return SHA256.HashData(sa).AsSpan().SequenceEqual(SHA256.HashData(sb));
    }
}

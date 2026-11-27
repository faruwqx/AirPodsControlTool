using AirPodsControl.Core.Services;
using Xunit;

namespace AirPodsControl.Tests;

public sealed class FennPluginInstallerTests : IDisposable
{
    private sealed class NullLog : ILog { public void Write(LogLevel level, string message, Exception? ex = null) { } }

    private readonly string _root = Path.Combine(Path.GetTempPath(), "apc-fenn-" + Guid.NewGuid().ToString("N"));
    private string Src => Path.Combine(_root, "src", "airpods-control");
    private string Data => Path.Combine(_root, "appdata", "Fenn");

    public FennPluginInstallerTests()
    {
        Directory.CreateDirectory(Path.Combine(Src, "img"));
        File.WriteAllText(Path.Combine(Src, "plugin.toml"), "id = \"airpods-control\"");
        File.WriteAllText(Path.Combine(Src, "plugin.ps1"), "v1");
        File.WriteAllText(Path.Combine(Src, "img", "left.png"), "png");
    }

    public void Dispose() { try { Directory.Delete(_root, true); } catch { } }

    private FennPluginInstaller Make(bool fennPresent = true)
    {
        if (fennPresent) Directory.CreateDirectory(Data);   // %APPDATA%\Fenn exists once Fenn has run
        return new FennPluginInstaller(new NullLog())
        {
            SourceDir = Src,
            FennDataDir = Data,
            FennExeCandidates = [],
            IsFennRunning = () => false,
        };
    }

    [Fact]
    public void Does_nothing_without_fenn()
    {
        var i = Make(fennPresent: false);
        Assert.Equal(FennPluginSyncResult.NoFenn, i.Sync(@"C:\x\airpodsctl.exe"));
        Assert.False(Directory.Exists(i.DestDir));
    }

    [Fact]
    public void Installs_then_reports_up_to_date()
    {
        var i = Make();
        Assert.Equal(FennPluginSyncResult.Installed, i.Sync(@"C:\x\airpodsctl.exe"));
        Assert.Equal("v1", File.ReadAllText(Path.Combine(i.DestDir, "plugin.ps1")));
        Assert.True(File.Exists(Path.Combine(i.DestDir, "img", "left.png")));
        Assert.Equal(@"C:\x\airpodsctl.exe", File.ReadAllText(Path.Combine(i.DestDir, FennPluginInstaller.CtlPathFile)).Trim());
        Assert.Equal(FennPluginSyncResult.UpToDate, i.Sync(@"C:\x\airpodsctl.exe"));
    }

    [Fact]
    public void Updates_changed_files_removes_stale_ones_and_follows_the_exe()
    {
        var i = Make();
        i.Sync(@"C:\x\airpodsctl.exe");
        File.WriteAllText(Path.Combine(Src, "plugin.ps1"), "v2");
        File.WriteAllText(Path.Combine(i.DestDir, "old.txt"), "stale");
        Assert.Equal(FennPluginSyncResult.Updated, i.Sync(@"C:\x\airpodsctl.exe"));
        Assert.Equal("v2", File.ReadAllText(Path.Combine(i.DestDir, "plugin.ps1")));
        Assert.False(File.Exists(Path.Combine(i.DestDir, "old.txt")));

        Assert.Equal(FennPluginSyncResult.Updated, i.Sync(@"D:\moved\airpodsctl.exe"));
        Assert.Equal(@"D:\moved\airpodsctl.exe", File.ReadAllText(Path.Combine(i.DestDir, FennPluginInstaller.CtlPathFile)).Trim());
    }

    [Fact]
    public void Reports_missing_source()
    {
        var i = Make();
        Directory.Delete(Src, true);
        Assert.Equal(FennPluginSyncResult.NoSource, i.Sync(null));
    }
}

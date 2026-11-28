using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Interop;
using System.Windows.Media;
using Microsoft.Win32;

namespace AirPodsControl.App;

/// <summary>
/// Light / dark palette that follows Windows ("Choose your app mode"): swaps Themes/Light.xaml or Themes/Dark.xaml in
/// the application resources at start-up and whenever the setting changes. Everything theme-dependent in XAML uses
/// DynamicResource; code that copies colours subscribes to <see cref="ThemeChanged"/>.
/// </summary>
public static class ThemeService
{
    private const string PersonalizeKey = @"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize";
    private static ResourceDictionary? _current;

    public static bool IsLight { get; private set; }
    public static event Action? ThemeChanged;

    public static void Start(Application app)
    {
        Apply(app, force: true);
        SystemEvents.UserPreferenceChanged += (_, e) =>
        {
            if (e.Category is UserPreferenceCategory.General or UserPreferenceCategory.Color or UserPreferenceCategory.VisualStyle)
                app.Dispatcher.BeginInvoke(() => Apply(app, force: false));
        };
    }

    /// <summary>Pins one palette and stops following Windows (used by the snapshot switches).</summary>
    public static void Force(Application app, bool light)
    {
        _forced = light;
        Apply(app, force: true);
    }

    private static bool? _forced;

    private static bool ReadLight()
    {
        try
        {
            using var k = Registry.CurrentUser.OpenSubKey(PersonalizeKey);
            return k?.GetValue("AppsUseLightTheme") is int v && v != 0;
        }
        catch { return false; }
    }

    private static void Apply(Application app, bool force)
    {
        bool light = _forced ?? ReadLight();
        if (!force && light == IsLight) return;
        IsLight = light;
        var dict = new ResourceDictionary { Source = new Uri($"/Themes/{(light ? "Light" : "Dark")}.xaml", UriKind.Relative) };
        var merged = app.Resources.MergedDictionaries;
        if (_current is not null) merged.Remove(_current);
        else if (merged.Count > 0) merged.RemoveAt(0);   // the default Dark.xaml from App.xaml
        merged.Insert(0, dict);
        _current = dict;
        ThemeChanged?.Invoke();
    }
}

/// <summary>
/// Windows 11 backdrop for a window: acrylic (frosted glass) behind a transparent client area, rounded corners and
/// the dark/light title-bar flag. Needs a non-layered window (AllowsTransparency=False) with WindowChrome glass frame.
/// On Windows 10 / older Windows 11 builds <see cref="Supported"/> is false and the caller uses a solid background.
/// </summary>
public static class Backdrop
{
    private const int DWMWA_USE_IMMERSIVE_DARK_MODE = 20, DWMWA_WINDOW_CORNER_PREFERENCE = 33, DWMWA_SYSTEMBACKDROP_TYPE = 38;
    private const int DWMWCP_ROUND = 2, DWMSBT_TRANSIENTWINDOW = 3;

    [StructLayout(LayoutKind.Sequential)]
    private struct Margins { public int Left, Right, Top, Bottom; }

    [DllImport("dwmapi.dll")] private static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int value, int size);
    [DllImport("dwmapi.dll")] private static extern int DwmExtendFrameIntoClientArea(IntPtr hwnd, ref Margins m);

    /// <summary>DWMWA_SYSTEMBACKDROP_TYPE exists from Windows 11 22H2 (build 22621).</summary>
    public static bool Supported => Environment.OSVersion.Version.Build >= 22621;

    public static void Apply(Window w, bool dark)
    {
        var h = new WindowInteropHelper(w).Handle;
        if (h == IntPtr.Zero) return;
        int d = dark ? 1 : 0;
        DwmSetWindowAttribute(h, DWMWA_USE_IMMERSIVE_DARK_MODE, ref d, sizeof(int));
        int corner = DWMWCP_ROUND;
        DwmSetWindowAttribute(h, DWMWA_WINDOW_CORNER_PREFERENCE, ref corner, sizeof(int));
        if (!Supported) return;
        if (HwndSource.FromHwnd(h)?.CompositionTarget is { } ct) ct.BackgroundColor = Colors.Transparent;
        var m = new Margins { Left = -1, Right = -1, Top = -1, Bottom = -1 };
        DwmExtendFrameIntoClientArea(h, ref m);
        int type = DWMSBT_TRANSIENTWINDOW;
        DwmSetWindowAttribute(h, DWMWA_SYSTEMBACKDROP_TYPE, ref type, sizeof(int));
    }
}

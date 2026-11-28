using System.Windows;
using System.Windows.Media.Animation;
using System.Windows.Threading;
using AirPodsControl.App.Controls;
using AirPodsControl.App.ViewModels;

namespace AirPodsControl.App;

/// <summary>
/// "AirPods connected" card shown once when the app starts with the AirPods connected: it slides up from the bottom of
/// the screen, the buds rise out of the case (AirPodsVisual's connect animation) and the battery bars fill; it closes on
/// Done / ✕, or by itself after a few seconds unless the mouse is over it.
/// </summary>
public partial class ConnectCardWindow : Window
{
    private static readonly TimeSpan AutoClose = TimeSpan.FromSeconds(9);
    private readonly DispatcherTimer _timer = new() { Interval = AutoClose };
    private bool _closing;

    public ConnectCardWindow(MainViewModel vm)
    {
        InitializeComponent();
        DataContext = vm;
        _timer.Tick += (_, _) => { if (!IsMouseOver) BeginClose(); };
        MouseLeave += (_, _) => { _timer.Stop(); _timer.Start(); };
        Loaded += (_, _) => PlayIn();
    }

    /// <summary>Bottom-centre of the work area of the screen the cursor is on (the primary screen as a fallback).</summary>
    private void PlaceAtBottom()
    {
        var area = SystemParameters.WorkArea;
        Left = area.Left + (area.Width - ActualWidth) / 2;
        Top = area.Bottom - ActualHeight - 8;
    }

    private void PlayIn()
    {
        PlaceAtBottom();
        bool still = AirPodsVisual.ReduceMotion;
        var ease = new CubicEase { EasingMode = EasingMode.EaseOut };
        var dur = TimeSpan.FromMilliseconds(still ? 1 : 520);
        shellSlide.BeginAnimation(System.Windows.Media.TranslateTransform.YProperty,
            new DoubleAnimation(still ? 0 : ActualHeight, 0, dur) { EasingFunction = ease });
        shell.BeginAnimation(OpacityProperty, new DoubleAnimation(0, 1, TimeSpan.FromMilliseconds(still ? 1 : 260)));

        // buds start in the case and rise out once the card has (almost) arrived
        visual.IsConnected = false;
        var rise = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(still ? 1 : 380) };
        rise.Tick += (_, _) => { rise.Stop(); visual.IsConnected = true; };
        rise.Start();
        _timer.Start();
    }

    private void BeginClose()
    {
        if (_closing) return;
        _closing = true;
        _timer.Stop();
        bool still = AirPodsVisual.ReduceMotion;
        var slide = new DoubleAnimation(0, ActualHeight, TimeSpan.FromMilliseconds(still ? 1 : 320))
        {
            EasingFunction = new CubicEase { EasingMode = EasingMode.EaseIn },
        };
        slide.Completed += (_, _) => Close();
        shell.BeginAnimation(OpacityProperty, new DoubleAnimation(1, 0, TimeSpan.FromMilliseconds(still ? 1 : 300)));
        shellSlide.BeginAnimation(System.Windows.Media.TranslateTransform.YProperty, slide);
    }

    private void Close_Click(object sender, RoutedEventArgs e) => BeginClose();
}

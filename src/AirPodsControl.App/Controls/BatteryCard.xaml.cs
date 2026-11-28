using System.ComponentModel;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Animation;
using AirPodsControl.App.ViewModels;

namespace AirPodsControl.App.Controls;

/// <summary>Battery tile as a ring (iOS battery widget). The ring fills and recolours with an animation on change;
/// the charging bolt pulses only while charging and visible. Colours follow the current theme.</summary>
public partial class BatteryCard : UserControl
{
    public static readonly DependencyProperty ProgressProperty = DependencyProperty.Register(nameof(Progress), typeof(double), typeof(BatteryCard),
        new PropertyMetadata(0.0, (d, _) => ((BatteryCard)d).DrawArc()));

    /// <summary>0..1 — the drawn part of the ring.</summary>
    public double Progress { get => (double)GetValue(ProgressProperty); set => SetValue(ProgressProperty, value); }

    private BatteryItemViewModel? _vm;
    private readonly DoubleAnimation _pulse = new(1, 0.35, TimeSpan.FromSeconds(0.9)) { AutoReverse = true, RepeatBehavior = RepeatBehavior.Forever };
    private const double Size = 64, Thickness = 5;

    public BatteryCard()
    {
        InitializeComponent();
        DataContextChanged += (_, e) =>
        {
            if (_vm is not null) _vm.PropertyChanged -= OnVm;
            _vm = e.NewValue as BatteryItemViewModel;
            if (_vm is not null) { _vm.PropertyChanged += OnVm; Apply(animate: false); }
        };
        IsVisibleChanged += (_, _) => UpdatePulse();
        Loaded += (_, _) => { ThemeService.ThemeChanged -= OnTheme; ThemeService.ThemeChanged += OnTheme; };
        Unloaded += (_, _) => ThemeService.ThemeChanged -= OnTheme;
    }

    public static bool ReduceMotion { get; set; }

    private void OnVm(object? s, PropertyChangedEventArgs e) => Apply(animate: true);
    private void OnTheme() => Dispatcher.BeginInvoke(() => Apply(animate: false));

    private void Apply(bool animate)
    {
        if (_vm is null) return;
        var target = _vm.IsKnown ? Math.Clamp(_vm.Fraction, 0, 1) : 0;
        if (animate && !ReduceMotion)
            BeginAnimation(ProgressProperty, new DoubleAnimation(target, TimeSpan.FromSeconds(0.8)) { EasingFunction = new CubicEase { EasingMode = EasingMode.EaseOut } });
        else { BeginAnimation(ProgressProperty, null); Progress = target; }

        var color = (Color)FindResource(_vm.IsCritical ? "BadColor" : _vm.IsLow ? "WarnColor" : "BatteryColor");
        if (arc.Stroke is SolidColorBrush b && !b.IsFrozen && animate && !ReduceMotion)
            b.BeginAnimation(SolidColorBrush.ColorProperty, new ColorAnimation(color, TimeSpan.FromSeconds(0.4)));
        else arc.Stroke = new SolidColorBrush(color);

        pct.SetResourceReference(TextBlock.ForegroundProperty, _vm.IsKnown && !_vm.IsStale ? "TextBrush" : "SubtleTextBrush");
        bolt.Visibility = _vm.IsCharging ? Visibility.Visible : Visibility.Collapsed;
        UpdatePulse();
    }

    /// <summary>Arc from 12 o'clock clockwise; a full ring is drawn as an ellipse (an ArcSegment cannot close itself).</summary>
    private void DrawArc()
    {
        double p = Math.Clamp(Progress, 0, 1);
        double r = (Size - Thickness) / 2, c = Size / 2;
        if (p <= 0.001) { arc.Data = null; return; }
        if (p >= 0.999) { arc.Data = new EllipseGeometry(new Point(c, c), r, r); return; }
        double a = p * 2 * Math.PI;
        var start = new Point(c, c - r);
        var end = new Point(c + r * Math.Sin(a), c - r * Math.Cos(a));
        var fig = new PathFigure { StartPoint = start, IsClosed = false };
        fig.Segments.Add(new ArcSegment(end, new Size(r, r), 0, p > 0.5, SweepDirection.Clockwise, true));
        arc.Data = new PathGeometry([fig]);
    }

    private void UpdatePulse()
    {
        bool run = _vm?.IsCharging == true && IsVisible && !ReduceMotion;
        bolt.BeginAnimation(OpacityProperty, run ? _pulse : null);
    }
}

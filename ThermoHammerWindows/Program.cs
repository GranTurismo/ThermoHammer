namespace ThermoHammer;

public static class Program
{
    /// <summary>`--gpuTest` checks run without WPF at all; a challenge link with the app already open is handed to it; everything else starts the app.</summary>
    [STAThread]
    public static int Main(string[] args)
    {
        int at = Array.IndexOf(args, "--gpuTest");
        if (at >= 0 && at + 1 < args.Length)
        {
            string? Arg(string name) { int i = Array.IndexOf(args, name); return i >= 0 && i + 1 < args.Length ? args[i + 1] : null; }
            System.Globalization.CultureInfo.CurrentCulture = System.Globalization.CultureInfo.InvariantCulture;
            Engine.Gpu.GpuCheck.Run(args[at + 1], double.TryParse(Arg("--seconds"), out var s) ? s : 10, Arg("--png"));
            return 0;
        }
        int ux = Array.IndexOf(args, "--uxTest");
        if (ux >= 0 && ux + 1 < args.Length)
        {
            string? Arg(string name) { int i = Array.IndexOf(args, name); return i >= 0 && i + 1 < args.Length ? args[i + 1] : null; }
            System.Globalization.CultureInfo.CurrentCulture = System.Globalization.CultureInfo.InvariantCulture;
            Engine.Ux.UxCheck.Run(args[ux + 1], double.TryParse(Arg("--seconds"), out var s) ? s : 10, Arg("--png"));
            return 0;
        }
        int ai = Array.IndexOf(args, "--aiTest");
        if (ai >= 0 && ai + 1 < args.Length)
        {
            string? Arg(string name) { int i = Array.IndexOf(args, name); return i >= 0 && i + 1 < args.Length ? args[i + 1] : null; }
            System.Globalization.CultureInfo.CurrentCulture = System.Globalization.CultureInfo.InvariantCulture;
            Engine.Ai.AiCheck.Run(args[ai + 1], double.TryParse(Arg("--seconds"), out var s) ? s : 3, Arg("--png"));
            return 0;
        }
        if (Array.IndexOf(args, "--headlessBenchmark") >= 0)
        {
            string? Arg(string name) { int i = Array.IndexOf(args, name); return i >= 0 && i + 1 < args.Length ? args[i + 1] : null; }
            System.Globalization.CultureInfo.CurrentCulture = System.Globalization.CultureInfo.InvariantCulture;
            return Engine.HeadlessCheck.Run(Arg("--only"));
        }
        // a challenge link (thermohammer://challenge/123) opened while the app is running goes to that window: no second one
        bool first = SingleInstance.Claim();
        if (!first && Engine.ChallengeLink.FromArgs(args) is { } challenge)
        {
            if (SingleInstance.HandOff(challenge)) return 0;
            SingleInstance.Claim();   // the other window just closed: this one takes over
        }
        var app = new App();
        app.InitializeComponent();
        return app.Run();
    }
}

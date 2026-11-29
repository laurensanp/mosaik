// Tiny hotkey helper. Setup compiles it to MosaikHotkeys.exe and starts it with Windows.
// Usage: MosaikHotkeys.exe "CTRL+ALT+W" "C:\...\Tile-Windows.ps1" "CTRL+ALT+R" "C:\...\Restore-Windows.ps1"
// A pair "START" "C:\...\Restore-Windows.ps1" runs that script once with -Startup when the helper starts (at sign-in).
// Each pressed hotkey runs its script in a hidden PowerShell.
// Pairs "DOCK" "C:\...\Tile-Windows.ps1": when the monitors change and stay the same for ~6 s, runs it with -Dock.
// Pairs "SHARE" "C:\...\Share-Guard.ps1": when a screen share shows up (see FindIndicator), runs it with -Indicator <window>;
// if no window shows it but Windows' capture record does (see SharingApp), with -App <name> until the record ends.
// In the background, every 2 s, it notes which app you are in, only with "LearnWeights": true in settings.json (off by
// default; only while you use keyboard or mouse; stored in usage\<day>.json next to it, 14 days, never sent anywhere;
// Suggest-Weights.ps1 reads it). Turned off, the usage folder is deleted.
// (Shortcut-file hotkeys are not used: Explorer often stops reacting to them after the shortcut changes.)
using System; using System.Collections.Generic; using System.Diagnostics; using System.IO; using System.Runtime.InteropServices;
using System.Text; using System.Text.RegularExpressions; using System.Threading;

static class Hotkeys {
    [DllImport("user32.dll")] static extern bool RegisterHotKey(IntPtr hWnd, int id, uint mods, uint vk);
    [DllImport("user32.dll")] static extern int GetMessage(out MSG msg, IntPtr hWnd, uint min, uint max);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int MessageBox(IntPtr h, string text, string caption, uint type);
    [StructLayout(LayoutKind.Sequential)] struct MSG { public IntPtr hwnd; public uint message; public IntPtr wParam, lParam; public uint time; public int x, y; }
    struct RECT { public int L, T, R, B; }
    struct LASTINPUTINFO { public uint cbSize, dwTime; }
    delegate bool MonProc(IntPtr m, IntPtr dc, ref RECT r, IntPtr p);
    delegate bool WinProc(IntPtr h, IntPtr p);
    [DllImport("user32.dll")] static extern bool EnumWindows(WinProc f, IntPtr p);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsWindow(IntPtr h);
    [DllImport("user32.dll")] static extern IntPtr GetWindow(IntPtr h, uint cmd);
    [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr h, int i);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] static extern bool GetLastInputInfo(ref LASTINPUTINFO i);
    [DllImport("user32.dll")] static extern IntPtr OpenInputDesktop(uint flags, bool inherit, uint access);
    [DllImport("user32.dll")] static extern bool CloseDesktop(IntPtr d);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] static extern bool EnumDisplayMonitors(IntPtr dc, IntPtr clip, MonProc f, IntPtr p);
    [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(uint access, bool inherit, uint pid);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool QueryFullProcessImageName(IntPtr p, int flags, StringBuilder s, ref int n);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);

    // "CTRL+ALT+W" -> modifiers and virtual key. Supports CTRL, ALT, SHIFT, WIN with a letter, digit or F1-F24.
    // A letter or digit needs at least one of CTRL, ALT, SHIFT, WIN: alone it would take that key away from every app.
    static bool Parse(string text, out uint mods, out uint vk) {
        mods = 0x4000; vk = 0; // MOD_NOREPEAT
        foreach (string raw in text.ToUpperInvariant().Split('+')) {
            string p = raw.Trim();
            if (p == "CTRL" || p == "CONTROL") mods |= 2; else if (p == "ALT") mods |= 1; else if (p == "SHIFT") mods |= 4; else if (p == "WIN") mods |= 8;
            else if (p.Length == 1 && char.IsLetterOrDigit(p[0])) vk = p[0];
            else if (p.Length > 1 && p[0] == 'F') { int n; if (int.TryParse(p.Substring(1), out n) && n >= 1 && n <= 24) vk = (uint)(0x6F + n); else return false; }
            else return false;
        }
        bool fKey = vk >= 0x70 && vk <= 0x87;
        return vk != 0 && (fKey || (mods & 0xF) != 0);
    }

    static void Main(string[] args) {
        bool first; var single = new Mutex(true, "MosaikHotkeys", out first);
        if (!first) return; // already running
        SetProcessDPIAware(); // real pixels, so a fullscreen window matches its monitor
        string ps = Environment.ExpandEnvironmentVariables(@"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe");
        string problems = "", dock = null, guard = null;
        var used = new System.Collections.Generic.List<ulong>();
        for (int i = 0; i + 1 < args.Length; i += 2) {
            uint mods, vk;
            if (args[i] == "START") { Run(ps, args[i + 1], " -Startup"); continue; }
            if (args[i] == "DOCK") { dock = args[i + 1]; continue; }
            if (args[i] == "SHARE") { guard = args[i + 1]; continue; }
            if (!Parse(args[i], out mods, out vk)) problems += "Can't use the hotkey \"" + args[i] + "\" (use e.g. CTRL+ALT+W: a letter or digit needs CTRL, ALT, SHIFT or WIN).\n";
            else if (used.Contains(((ulong)mods << 32) | vk)) problems += args[i] + " is set for both hotkeys.\n";
            // The tile hotkey repeats while held: how a hold is seen when an app run as administrator is in front.
            else if (!RegisterHotKey(IntPtr.Zero, i / 2 + 1, IsTile(args[i + 1]) ? mods & ~0x4000u : mods, vk)) problems += args[i] + " is already used by another program.\n";
            else used.Add(((ulong)mods << 32) | vk);
        }
        if (problems != "") { // shown on its own thread so the hotkeys that did work keep working meanwhile
            string text = problems + "Pick another hotkey in settings.json, then run the install command again and choose Update.";
            new Thread(() => MessageBox(IntPtr.Zero, text, "Mosaik", 0x30)).Start();
        }
        var watch = new Thread(() => Watch(AppDomain.CurrentDomain.BaseDirectory, ps, dock, guard)); watch.IsBackground = true; watch.Start();
        // Set while the tile hotkey is held, seen by its auto-repeat. Tile-Windows.ps1 reads it when an app run as
        // administrator is in front: Windows then hides the key state from it.
        var held = new EventWaitHandle(false, EventResetMode.ManualReset, "MosaikHeld");
        int last = 0; bool down = false, repeated = false;
        var release = new Thread(() => { for (;;) { Thread.Sleep(30); lock (held) if (down && Environment.TickCount - last > RepeatGap(!repeated)) { down = false; held.Reset(); } } });
        release.IsBackground = true; release.Start();
        MSG msg;
        while (GetMessage(out msg, IntPtr.Zero, 0, 0) > 0) {
            if (msg.message != 0x0312) continue; // WM_HOTKEY
            int idx = (msg.wParam.ToInt32() - 1) * 2 + 1;
            if (idx < 1 || idx >= args.Length) continue;
            if (IsTile(args[idx])) lock (held) {
                bool again = down; last = Environment.TickCount; repeated = again; down = true; held.Set();
                if (again) continue; // an auto-repeat, not a new press
            }
            Run(ps, args[idx], "");
        }
        GC.KeepAlive(single);
    }

    static bool IsTile(string script) { return string.Equals(Path.GetFileName(script), "Tile-Windows.ps1", StringComparison.OrdinalIgnoreCase); }

    [DllImport("user32.dll")] static extern bool SystemParametersInfo(uint action, uint param, out uint value, uint winIni);
    // Longest gap between two auto-repeats of a held key (keyboard settings) plus slack; first: before the first repeat.
    static int RepeatGap(bool first) {
        uint delay = 1, speed = 31;
        SystemParametersInfo(0x16, 0, out delay, 0); // SPI_GETKEYBOARDDELAY: 0..3 = 250..1000 ms
        SystemParametersInfo(0x0A, 0, out speed, 0); // SPI_GETKEYBOARDSPEED: 0..31 = about 2.5..30 repeats per second
        return first ? 250 * ((int)delay + 1) + 150 : (int)(1000 / (2.5 + speed * 27.5 / 31)) + 100;
    }

    static void Run(string ps, string script, string extra) {
        var start = new ProcessStartInfo(ps, "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File \"" + script + "\"" + extra);
        start.UseShellExecute = false; start.CreateNoWindow = true;
        try { Process.Start(start); } catch { }
    }

    // Lists from settings.json (falls back to settings.default.json), read with a regex: only flat string lists are needed.
    static string settings = "", defaults = "";
    static string[] List(string key) {
        foreach (string text in new[] { settings, defaults }) {
            var m = Regex.Match(text, "\"" + Regex.Escape(key) + "\"\\s*:\\s*\\[([^\\]]*)\\]");
            if (!m.Success) continue;
            var list = new List<string>();
            foreach (Match s in Regex.Matches(m.Groups[1].Value, "\"((?:[^\"\\\\]|\\\\.)*)\"")) list.Add(s.Groups[1].Value.Replace("\\\\", "\\"));
            return list.ToArray();
        }
        return new string[0];
    }
    // A true/false setting from settings.json (falls back to settings.default.json); missing = false.
    static bool Flag(string key) {
        foreach (string text in new[] { settings, defaults }) {
            var m = Regex.Match(text, "\"" + Regex.Escape(key) + "\"\\s*:\\s*(true|false)");
            if (m.Success) return m.Groups[1].Value == "true";
        }
        return false;
    }
    static bool Has(string[] list, string name) { foreach (string s in list) if (string.Equals(s, name, StringComparison.OrdinalIgnoreCase)) return true; return false; }

    static string PathOf(IntPtr h) {
        uint pid; GetWindowThreadProcessId(h, out pid);
        IntPtr p = OpenProcess(0x1000, false, pid); if (p == IntPtr.Zero) return null; // PROCESS_QUERY_LIMITED_INFORMATION
        try { var sb = new StringBuilder(1024); int n = sb.Capacity; return QueryFullProcessImageName(p, 0, sb, ref n) ? sb.ToString() : null; }
        finally { CloseHandle(p); }
    }

    static List<RECT> Monitors() {
        var list = new List<RECT>();
        EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, (IntPtr m, IntPtr dc, ref RECT r, IntPtr p) => { list.Add(r); return true; }, IntPtr.Zero);
        return list;
    }

    // The app you are using right now, or null: no input for 60 s, screen locked, a fullscreen window (game, video),
    // a weight-0 app or one from a game folder.
    static string ActiveApp(List<RECT> monitors) {
        var li = new LASTINPUTINFO(); li.cbSize = 8;
        if (!GetLastInputInfo(ref li) || unchecked((uint)Environment.TickCount - li.dwTime) > 60000) return null;
        IntPtr d = OpenInputDesktop(0, false, 1); if (d == IntPtr.Zero) return null; CloseDesktop(d); // locked: the input desktop is the secure one
        IntPtr h = GetForegroundWindow(); if (h == IntPtr.Zero) return null;
        uint pid; GetWindowThreadProcessId(h, out pid); var title = new StringBuilder(256); GetWindowText(h, title, 256);
        if (IsMosaik(pid, title.ToString())) return null;
        RECT r; GetWindowRect(h, out r);
        foreach (RECT m in monitors) if (r.L <= m.L && r.T <= m.T && r.R >= m.R && r.B >= m.B) return null;
        string path = PathOf(h); if (path == null) return null;
        foreach (string f in List("GameFolders")) if (path.IndexOf(f, StringComparison.OrdinalIgnoreCase) >= 0) return null;
        string name = Path.GetFileNameWithoutExtension(path);
        return name == "LockApp" || Has(List("0"), name) ? null : name; // "0": the weight-0 group
    }

    // Mosaik itself: this helper (its message boxes) and the windows of Mosaik's scripts (preview, suggestions).
    static bool IsMosaik(uint pid, string title) {
        return pid == (uint)Process.GetCurrentProcess().Id || title == "Mosaik preview" || title == "Mosaik suggestions";
    }

    // usage\<day>.json: {"Time":{"Code":1234,...},"Switches":{"Code|chrome":12,...}} (seconds; switches between two apps).
    static void Load(string file, Dictionary<string, int> time, Dictionary<string, int> switches) {
        time.Clear(); switches.Clear(); if (!File.Exists(file)) return;
        string text = File.ReadAllText(file); int cut = text.IndexOf("\"Switches\""); if (cut < 0) cut = text.Length;
        var pair = new Regex("\"((?:[^\"\\\\]|\\\\.)*)\":(\\d+)");
        foreach (Match m in pair.Matches(text.Substring(0, cut))) time[m.Groups[1].Value] = int.Parse(m.Groups[2].Value);
        foreach (Match m in pair.Matches(text.Substring(cut))) switches[m.Groups[1].Value] = int.Parse(m.Groups[2].Value);
    }
    static void Save(string file, Dictionary<string, int> time, Dictionary<string, int> switches) {
        var sb = new StringBuilder("{\"Time\":{"); Append(sb, time); sb.Append("},\"Switches\":{"); Append(sb, switches); sb.Append("}}");
        File.WriteAllText(file, sb.ToString());
    }
    static void Append(StringBuilder sb, Dictionary<string, int> d) {
        bool first = true;
        foreach (var kv in d) { if (!first) sb.Append(','); first = false; sb.Append('"').Append(kv.Key.Replace("\\", "\\\\").Replace("\"", "\\\"")).Append("\":").Append(kv.Value); }
    }

    // Monitor set as text: sorted bounds, so the same monitors always give the same text.
    static string MonitorKey(List<RECT> monitors) {
        var list = new List<string>(); foreach (RECT r in monitors) list.Add(r.L + "," + r.T + "," + r.R + "," + r.B);
        list.Sort(StringComparer.Ordinal); return string.Join(";", list.ToArray());
    }

    static bool Like(string s, string pattern) { return Regex.IsMatch(s, "^" + Regex.Escape(pattern).Replace("\\*", ".*").Replace("\\?", ".") + "$", RegexOptions.IgnoreCase); }

    // A window showing that a screen share runs, or zero. It belongs to a StreamApps app and either its title or class
    // matches a ShareWindows pattern, or it is a browser's floating share bar ("... is sharing your screen", any language):
    // a Chromium window that is topmost, unowned, titled and at most 150 px high.
    static IntPtr FindIndicator() {
        string[] stream = List("StreamApps"), patterns = List("ShareWindows"); IntPtr found = IntPtr.Zero;
        EnumWindows((h, p) => {
            if (!IsWindowVisible(h)) return true;
            var title = new StringBuilder(512); GetWindowText(h, title, 512); var cls = new StringBuilder(256); GetClassName(h, cls, 256);
            bool hit = false; foreach (string pat in patterns) if (Like(title.ToString(), pat) || Like(cls.ToString(), pat)) hit = true;
            RECT r; GetWindowRect(h, out r);
            if (cls.ToString() == "Chrome_WidgetWin_1" && title.Length > 0 && (GetWindowLong(h, -20) & 8) != 0 && GetWindow(h, 4) == IntPtr.Zero && r.B - r.T <= 150) hit = true;
            string path = hit ? PathOf(h) : null;
            if (path != null && Has(stream, Path.GetFileNameWithoutExtension(path))) { found = h; return false; }
            return true;
        }, IntPtr.Zero);
        return found;
    }

    // Windows notes per app in the user's registry when it captures the screen with Windows.Graphics.Capture (Discord,
    // Teams, browsers...): LastUsedTimeStart, and LastUsedTimeStop once it ends. Desktop apps sit under NonPackaged as
    // their path with # for \, store apps as their package ("MSTeams_8wekyb3d8bbwe" -> "MSTeams"). Only read.
    static readonly string[] CaptureKeys = {
        @"Software\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\graphicsCaptureProgrammatic",
        @"Software\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\graphicsCaptureWithoutBorder" };
    static string CaptureApp(string key, bool packaged) {
        if (!packaged) return Path.GetFileNameWithoutExtension(key.Replace('#', '\\'));
        key = key.Split('_')[0]; return key.Substring(key.LastIndexOf('.') + 1);
    }
    // Capturing now: a StreamApps app that started and hasn't stopped since; a desktop app must still run (a crash never
    // writes the stop time; store apps run under another process name, so they aren't checked).
    static bool Capturing(string app, bool packaged, long start, long stop, string[] stream, Func<string, bool> running) {
        return start != 0 && stop < start && Has(stream, app) && (packaged || running(app));
    }
    static string SharingApp(string[] stream) {
        Func<string, bool> running = n => Process.GetProcessesByName(n).Length > 0;
        foreach (string path in CaptureKeys) foreach (bool packaged in new[] { true, false }) {
            using (var key = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(packaged ? path : path + @"\NonPackaged")) {
                if (key == null) continue;
                foreach (string sub in key.GetSubKeyNames()) using (var k = key.OpenSubKey(sub)) {
                    if (k == null) continue;
                    string app = CaptureApp(sub, packaged);
                    if (Capturing(app, packaged, Convert.ToInt64(k.GetValue("LastUsedTimeStart", 0L)), Convert.ToInt64(k.GetValue("LastUsedTimeStop", 0L)), stream, running)) return app;
                }
            }
        }
        return null;
    }

    static void Watch(string dir, string ps, string dock, string guard) {
        IntPtr indicator = IntPtr.Zero; string capturing = null;   // capturing: app of a share found only in the registry
        var shareEnd = new EventWaitHandle(false, EventResetMode.ManualReset, "MosaikShareEnd");   // Share-Guard.ps1 -App waits for it
        string usage = Path.Combine(dir, "usage"), day = null, prev = null, current = null, seen = null; int stable = 0;
        var time = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase); var switches = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase);
        bool dirty = false;
        for (int tick = 0; ; tick++) {
            Thread.Sleep(2000);
            try {
                if (tick % 30 == 0) { // settings once a minute, so changes count without a restart
                    string s = Path.Combine(dir, "settings.json"), def = Path.Combine(dir, "settings.default.json");
                    settings = File.Exists(s) ? File.ReadAllText(s) : ""; defaults = File.Exists(def) ? File.ReadAllText(def) : "";
                }
                string today = DateTime.Now.ToString("yyyy-MM-dd");
                bool learn = Flag("LearnWeights");
                if (!learn) { // off: nothing is recorded and what was recorded goes
                    if (Directory.Exists(usage)) Directory.Delete(usage, true);
                    time.Clear(); switches.Clear(); dirty = false; day = null; prev = null;
                } else if (today != day) {
                    if (dirty) Save(Path.Combine(usage, day + ".json"), time, switches);
                    Directory.CreateDirectory(usage); day = today; dirty = false; Load(Path.Combine(usage, day + ".json"), time, switches);
                    foreach (string f in Directory.GetFiles(usage, "*.json")) { // keep 14 days
                        DateTime d; if (DateTime.TryParseExact(Path.GetFileNameWithoutExtension(f), "yyyy-MM-dd", null, 0, out d) && d < DateTime.Today.AddDays(-14)) File.Delete(f);
                    }
                }
                var monitors = Monitors();
                string set = MonitorKey(monitors); // dock/undock: wait until the new set has stayed the same for 3 samples
                if (set != seen) { seen = set; stable = 0; }
                else if (current == null) current = set;
                else if (set != current && ++stable >= 3) { current = set; if (dock != null) Run(ps, dock, " -Dock"); }
                string app = learn ? ActiveApp(monitors) : null;
                if (app != null) {
                    int t; time.TryGetValue(app, out t); time[app] = t + 2; dirty = true;
                    if (prev != null && !string.Equals(prev, app, StringComparison.OrdinalIgnoreCase)) {
                        string key = string.Compare(prev, app, StringComparison.OrdinalIgnoreCase) < 0 ? prev + "|" + app : app + "|" + prev;
                        int c; switches.TryGetValue(key, out c); switches[key] = c + 1;
                    }
                    prev = app;
                }
                if (guard != null && capturing != null) { // guard from the registry record: ends when the record says so
                    if (SharingApp(List("StreamApps")) == null) { capturing = null; shareEnd.Set(); }
                } else if (guard != null && !(IsWindow(indicator) && IsWindowVisible(indicator))) { // one guard per share, it runs until the indicator closes
                    indicator = FindIndicator();
                    if (indicator != IntPtr.Zero) Run(ps, guard, " -Indicator " + indicator.ToInt64());
                    else if ((capturing = SharingApp(List("StreamApps"))) != null) { shareEnd.Reset(); Run(ps, guard, " -App \"" + capturing + "\""); }
                }
                if (dirty && tick % 30 == 29) { Save(Path.Combine(usage, day + ".json"), time, switches); dirty = false; }
            } catch { } // a failed sample is just skipped
        }
    }
}

using System.Text;
using System.Text.RegularExpressions;

namespace JarvisLite;

/// <summary>Findet zu einem gesprochenen Namen das passende Programm, auch wenn die Erkennung ihn etwas anders schreibt
/// ("diskord", "spotifai") oder nur einen Teil sagt ("Word" für "Microsoft Word").</summary>
public static class AppSuche
{
    /// <summary>Was Windows selbst mitbringt: direkt starten, ohne im Startmenü zu suchen.</summary>
    public static readonly Dictionary<string, string> Eingebaut = new()
    {
        ["rechner"] = "calc.exe", ["taschenrechner"] = "calc.exe", ["calculator"] = "calc.exe",
        ["editor"] = "notepad.exe", ["texteditor"] = "notepad.exe", ["notepad"] = "notepad.exe", ["notizblock"] = "notepad.exe",
        ["explorer"] = "explorer.exe", ["datei explorer"] = "explorer.exe", ["dateiexplorer"] = "explorer.exe", ["dateien"] = "explorer.exe",
        ["task manager"] = "taskmgr.exe", ["taskmanager"] = "taskmgr.exe", ["aufgabenverwaltung"] = "taskmgr.exe",
        ["paint"] = "mspaint.exe", ["eingabeaufforderung"] = "cmd.exe", ["cmd"] = "cmd.exe", ["konsole"] = "cmd.exe",
        ["powershell"] = "powershell.exe", ["systemsteuerung"] = "control.exe", ["registry"] = "regedit.exe",
    };

    /// <summary>Wie die Erkennung Namen oft schreibt → wie das Programm heißt.</summary>
    public static readonly Dictionary<string, string> Aliase = new()
    {
        ["diskord"] = "discord", ["diskort"] = "discord", ["discorde"] = "discord", ["discort"] = "discord", ["this court"] = "discord", ["spotifai"] = "spotify", ["spotty fei"] = "spotify",
        ["vs code"] = "visual studio code", ["vscode"] = "visual studio code", ["code"] = "visual studio code",
        ["google chrome"] = "chrome", ["browser"] = "edge", ["microsoft edge"] = "edge", ["epic"] = "epic games launcher",
        ["epic games"] = "epic games launcher", ["obs"] = "obs studio", ["whats app"] = "whatsapp", ["minecraft launcher"] = "minecraft",
        ["power point"] = "powerpoint", ["fortnight"] = "fortnite", ["for night"] = "fortnite", ["steam client"] = "steam",
        ["t s"] = "teamspeak", ["team speak"] = "teamspeak", ["photo shop"] = "photoshop", ["pre mia"] = "premiere",
        ["e mail"] = "outlook",
        ["roblox player"] = "roblox", ["valorant"] = "riot client", ["league"] = "league of legends", ["lol"] = "league of legends",
        ["cs"] = "counter strike", ["counter strike"] = "counter strike 2", ["gta"] = "grand theft auto v", ["gta 5"] = "grand theft auto v",
    };

    /// <summary>Prozessnamen zum Schließen, wenn der Name allein nicht reicht ("Rechner" heißt als Prozess "CalculatorApp").</summary>
    public static readonly Dictionary<string, string[]> Prozesse = new()
    {
        ["rechner"] = new[] { "CalculatorApp", "Calculator", "calc" }, ["taschenrechner"] = new[] { "CalculatorApp", "Calculator", "calc" },
        ["editor"] = new[] { "notepad" }, ["notepad"] = new[] { "notepad" }, ["chrome"] = new[] { "chrome" },
        ["edge"] = new[] { "msedge" }, ["browser"] = new[] { "msedge", "chrome", "firefox", "opera", "brave" },
        ["teams"] = new[] { "ms-teams", "Teams" }, ["word"] = new[] { "WINWORD" }, ["excel"] = new[] { "EXCEL" },
        ["powerpoint"] = new[] { "POWERPNT" }, ["outlook"] = new[] { "OUTLOOK", "olk" }, ["paint"] = new[] { "mspaint" },
        ["task manager"] = new[] { "Taskmgr" }, ["taskmanager"] = new[] { "Taskmgr" }, ["obs studio"] = new[] { "obs64" },
        ["epic games launcher"] = new[] { "EpicGamesLauncher" }, ["minecraft"] = new[] { "Minecraft.Windows", "MinecraftLauncher", "javaw" },
        ["fortnite"] = new[] { "FortniteClient-Win64-Shipping", "FortniteLauncher" }, ["visual studio code"] = new[] { "Code" },
        ["eingabeaufforderung"] = new[] { "cmd", "WindowsTerminal" }, ["cmd"] = new[] { "cmd", "WindowsTerminal" },
        ["powershell"] = new[] { "powershell", "pwsh" }, ["einstellungen"] = new[] { "SystemSettings" },
        ["spotify"] = new[] { "Spotify" }, ["discord"] = new[] { "Discord" }, ["steam"] = new[] { "steam" },
        ["whatsapp"] = new[] { "WhatsApp", "WhatsApp.Root" }, ["telegram"] = new[] { "Telegram" }, ["firefox"] = new[] { "firefox" },
        ["opera"] = new[] { "opera" }, ["opera gx"] = new[] { "opera" }, ["brave"] = new[] { "brave" }, ["vlc"] = new[] { "vlc" },
        ["teamspeak"] = new[] { "ts3client_win64", "TeamSpeak" }, ["zoom"] = new[] { "Zoom" }, ["roblox"] = new[] { "RobloxPlayerBeta" },
        ["riot client"] = new[] { "RiotClientServices", "VALORANT-Win64-Shipping" }, ["league of legends"] = new[] { "LeagueClient", "League of Legends" },
        ["grand theft auto v"] = new[] { "GTA5", "PlayGTAV" }, ["counter strike 2"] = new[] { "cs2" }, ["photoshop"] = new[] { "Photoshop" },
        ["fotos"] = new[] { "Microsoft.Photos" }, ["kamera"] = new[] { "WindowsCamera" }, ["xbox"] = new[] { "XboxPcApp" },
        ["battle net"] = new[] { "Battle.net" }, ["ea"] = new[] { "EADesktop" }, ["ubisoft connect"] = new[] { "upc" },
    };

    static readonly Regex Unwichtig = new(@"\b(?:uninstall|deinstall\w*|readme|hilfe|help|documentation|dokumentation|website|webseite|release notes|license|lizenz|support|manual|handbuch|update|updater)\b",
        RegexOptions.CultureInvariant);

    /// <summary>Kleinbuchstaben, Umlaute ausgeschrieben, nur Buchstaben, Ziffern und einzelne Leerzeichen.</summary>
    public static string Norm(string s)
    {
        var t = (s ?? "").ToLowerInvariant().Replace("ä", "ae").Replace("ö", "oe").Replace("ü", "ue").Replace("ß", "ss");
        var sb = new StringBuilder(t.Length);
        foreach (var c in t) sb.Append(char.IsLetterOrDigit(c) ? c : ' ');
        return Regex.Replace(sb.ToString(), @"\s+", " ").Trim();
    }

    /// <summary>Der Name, nach dem gesucht wird: Aliase aufgelöst ("diskord" → "discord").</summary>
    public static string Gesucht(string gesagt)
    {
        var g = (gesagt ?? "").Trim().ToLowerInvariant();
        return Aliase.TryGetValue(g, out var a) ? a : g;
    }

    /// <summary>Wie gut passt ein Programmname zu dem, was gesagt wurde? 0 bis 100, ab etwa 60 ist es ein Treffer.</summary>
    public static int Punkte(string gesagt, string name)
    {
        var g = Norm(Gesucht(gesagt));
        var n = Norm(name);
        if (g.Length == 0 || n.Length == 0) return 0;
        int punkte;
        var gk = g.Replace(" ", "");
        var nk = n.Replace(" ", "");
        if (g == n) punkte = 100;
        else if (gk == nk) punkte = 97;
        else if (n.StartsWith(g + " ", StringComparison.Ordinal)) punkte = 92;
        else if ((" " + n + " ").Contains(" " + g + " ", StringComparison.Ordinal)) punkte = 86;
        else if (g.StartsWith(n + " ", StringComparison.Ordinal)) punkte = 80;
        else if (gk.Length >= 4 && nk.Contains(gk, StringComparison.Ordinal)) punkte = 74;
        else
        {
            var bester = Aehnlich(gk, nk);
            foreach (var wort in n.Split(' ')) bester = Math.Max(bester, Aehnlich(gk, wort) * 0.95);
            punkte = bester >= 0.72 ? (int)Math.Round(bester * 80) : bester >= 0.7 && gk.Length >= 6 ? 60 : 0;
            // Klingt gleich ("spotifei" und "spotify", "diskort" und "discord"): nach Gehör falsch geschrieben
            if (gk.Length >= 4)
            {
                if (Phonetik.Gleich(gk, nk)) punkte = Math.Max(punkte, 82);
                else if (n.Split(' ').Any(w => w.Length >= 4 && Phonetik.Gleich(gk, w))) punkte = Math.Max(punkte, 76);
            }
        }
        if (punkte > 0 && Unwichtig.IsMatch(n) && !Unwichtig.IsMatch(g)) punkte -= 40;
        return Math.Max(0, punkte);
    }

    /// <summary>Das beste Programm aus der Liste oder default, wenn keins gut genug passt. Bei Gleichstand gewinnt
    /// der kürzere Name ("Spotify" vor "Spotify Widget").</summary>
    public static T? Bester<T>(string gesagt, IEnumerable<T> liste, Func<T, string> name, int mindestens = 60) where T : class
    {
        T? bester = null;
        var bestePunkte = mindestens - 1;
        var besteLaenge = int.MaxValue;
        foreach (var item in liste)
        {
            var n = name(item);
            var p = Punkte(gesagt, n);
            if (p > bestePunkte || (p == bestePunkte && bester is not null && n.Length < besteLaenge))
            {
                bester = item;
                bestePunkte = p;
                besteLaenge = n.Length;
            }
        }
        return bester;
    }

    /// <summary>Ähnlichkeit zweier Wörter von 0 bis 1 (Levenshtein).</summary>
    public static double Aehnlich(string a, string b)
    {
        if (a.Length == 0 || b.Length == 0) return 0;
        if (a == b) return 1;
        var vorher = new int[b.Length + 1];
        var jetzt = new int[b.Length + 1];
        for (var j = 0; j <= b.Length; j++) vorher[j] = j;
        for (var i = 1; i <= a.Length; i++)
        {
            jetzt[0] = i;
            for (var j = 1; j <= b.Length; j++)
            {
                var kosten = a[i - 1] == b[j - 1] ? 0 : 1;
                jetzt[j] = Math.Min(Math.Min(jetzt[j - 1] + 1, vorher[j] + 1), vorher[j - 1] + kosten);
            }
            (vorher, jetzt) = (jetzt, vorher);
        }
        return 1.0 - (double)vorher[b.Length] / Math.Max(a.Length, b.Length);
    }
}

// Aufrufschalter des Launchers. Windows-Schreibweise (/still) und Strich-Schreibweise (--still) gehen beide.
using System;
using System.Collections.Generic;

namespace ZweitaktSetup
{
    public sealed class Schalter
    {
        public bool Still, Uninstall, Reparieren, Test, Spielstaende, Starten, Hilfe, NachUpdate;
        public bool Desktop = true, Startmenue = true;
        public string Ordner = "", Quelle = "", Bilder = "", Protokoll = "", Aus = "", Umziehen = "", AltWeg = "", Weg = "";
        public List<string> Unbekannt = new List<string>();

        public static Schalter Lesen(IEnumerable<string> args)
        {
            var s = new Schalter();
            foreach (var roh in args)
            {
                var a = roh.Trim(); if (a.Length == 0) continue;
                string k, w = ""; int g = a.IndexOf('=');
                k = (g < 0 ? a : a.Substring(0, g)).TrimStart('/', '-').ToLowerInvariant(); if (g >= 0) w = a.Substring(g + 1).Trim('"');
                switch (k)
                {
                    case "still": case "silent": case "s": s.Still = true; break;
                    case "uninstall": case "entfernen": s.Uninstall = true; break;
                    case "reparieren": s.Reparieren = true; break;
                    case "test": s.Test = true; break;
                    case "spielstaende": s.Spielstaende = true; break;
                    case "starten": s.Starten = true; break;
                    case "ohnedesktop": s.Desktop = false; break;
                    case "ohnestartmenue": s.Startmenue = false; break;
                    case "ordner": case "dir": s.Ordner = w; break;
                    case "quelle": s.Quelle = w; break;
                    case "bilder": s.Bilder = w; break;
                    case "protokoll": case "log": s.Protokoll = w; break;
                    case "aus": s.Aus = w; break;
                    case "umziehen": s.Umziehen = w; break;
                    case "altweg": s.AltWeg = w; break;
                    case "weg": s.Weg = w; break;                    // nur diesen einen Weg ins Netz nehmen: Windows, Direkt, ZweiteAdresse, Curl
                    case "nachupdate": s.NachUpdate = true; break;
                    case "hilfe": case "help": case "?": s.Hilfe = true; break;
                    default: s.Unbekannt.Add(roh); break;
                }
            }
            return s;
        }

        /// <summary>Der gleiche Aufruf als Text, für den Neustart aus dem Temp-Ordner.</summary>
        public string Zeile(string aus)
        {
            var t = new List<string>();
            if (Still) t.Add("/still"); if (Uninstall) t.Add("/uninstall"); if (Reparieren) t.Add("/reparieren"); if (Test) t.Add("/test"); if (Spielstaende) t.Add("/spielstaende"); if (Starten) t.Add("/starten"); if (NachUpdate) t.Add("/nachupdate");
            if (!Desktop) t.Add("/ohnedesktop"); if (!Startmenue) t.Add("/ohnestartmenue");
            foreach (var p in new[] { new[] { "ordner", Ordner }, new[] { "quelle", Quelle }, new[] { "bilder", Bilder }, new[] { "protokoll", Protokoll }, new[] { "umziehen", Umziehen }, new[] { "altweg", AltWeg }, new[] { "weg", Weg }, new[] { "aus", aus } })
                if (!string.IsNullOrEmpty(p[1])) t.Add("\"/" + p[0] + "=" + p[1].TrimEnd('\\') + "\"");
            return string.Join(" ", t);
        }
    }
}

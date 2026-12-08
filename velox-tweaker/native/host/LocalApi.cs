// A small client for the running local backend (http://127.0.0.1:<port>/api/...), used by the tray menu.
// The API token stays inside this process: it is read from the Backend object and sent as the X-Velox-Token header,
// never written to a file, a log or a command line.
using System;
using System.Collections.Generic;
using System.IO;
using System.Net;
using System.Text;
using System.Threading;
using System.Web.Script.Serialization;
using Velox.Native;

namespace Velox.Host
{
    internal sealed class LocalApi
    {
        private readonly Backend _backend;
        private readonly Log _log;

        public LocalApi(Backend backend, Log log) { _backend = backend; _log = log; }

        public bool Ready { get { return _backend != null && !string.IsNullOrEmpty(_backend.Origin) && !_backend.HasExited; } }

        /// <summary>One request; the parsed JSON object (a dictionary) or null. HTTP errors become null plus <paramref name="status"/>.</summary>
        public Dictionary<string, object> Call(string method, string path, string jsonBody, int timeoutMs, out int status)
        {
            status = 0;
            if (!Ready) return null;
            try
            {
                var req = (HttpWebRequest)WebRequest.Create(_backend.Origin + path.TrimStart('/'));
                req.Method = method;
                req.Timeout = timeoutMs;
                req.ReadWriteTimeout = timeoutMs;
                req.Proxy = null;
                req.Headers["X-Velox-Token"] = _backend.Token;
                if (jsonBody != null)
                {
                    byte[] b = new UTF8Encoding(false).GetBytes(jsonBody);
                    req.ContentType = "application/json";
                    req.ContentLength = b.Length;
                    using (Stream s = req.GetRequestStream()) s.Write(b, 0, b.Length);
                }
                else if (method == "POST") req.ContentLength = 0;
                using (var resp = (HttpWebResponse)req.GetResponse())
                {
                    status = (int)resp.StatusCode;
                    return Parse(resp);
                }
            }
            catch (WebException ex)
            {
                var r = ex.Response as HttpWebResponse;
                if (r != null) { status = (int)r.StatusCode; var d = Parse(r); r.Close(); return d; }
                _log.Warn("Lokale API " + path + ": " + ex.Message);
                return null;
            }
            catch (Exception ex) { _log.Warn("Lokale API " + path + ": " + ex.Message); return null; }
        }

        private static Dictionary<string, object> Parse(HttpWebResponse resp)
        {
            using (var rd = new StreamReader(resp.GetResponseStream(), Encoding.UTF8))
            {
                string text = rd.ReadToEnd();
                try { return new JavaScriptSerializer { MaxJsonLength = 8 * 1024 * 1024 }.Deserialize<Dictionary<string, object>>(text); }
                catch (Exception) { return null; }
            }
        }

        public static object Get(object dict, string key)
        {
            var d = dict as Dictionary<string, object>;
            object v;
            return d != null && d.TryGetValue(key, out v) ? v : null;
        }

        public static string Str(object dict, string key) { object v = Get(dict, key); return v == null ? "" : Convert.ToString(v, System.Globalization.CultureInfo.InvariantCulture); }

        /// <summary>GET /api/lab/gamemode: "Spielmodus: aus" / "Spielmodus: läuft mit <game>".</summary>
        public string GameModeText()
        {
            int st;
            var d = Call("GET", "api/lab/gamemode", null, 4000, out st);
            if (d == null) return "Spielmodus: nicht erreichbar";
            object active = Get(d, "active");
            if (active is bool && (bool)active)
            {
                string g = Str(d, "game");
                return g.Length > 0 ? "Spielmodus: läuft mit " + g : "Spielmodus: an";
            }
            object watching = Get(d, "watching");
            return watching is bool && (bool)watching ? "Spielmodus: aus (wartet auf ein Spiel)" : "Spielmodus: aus";
        }

        /// <summary>Starts a job and waits for it. Returns the final job object (status done / error / cancelled) or null (busy: <paramref name="busy"/>).</summary>
        public Dictionary<string, object> RunJob(string type, string paramsJson, int maxSeconds, out bool busy)
        {
            busy = false;
            int st;
            var r = Call("POST", "api/jobs", "{\"type\":\"" + type + "\",\"params\":" + (paramsJson ?? "{}") + "}", 8000, out st);
            if (st == 409) { busy = true; return null; }
            string id = Str(r, "jobId");
            if (r == null || id.Length == 0) return null;
            DateTime end = DateTime.UtcNow.AddSeconds(maxSeconds);
            while (DateTime.UtcNow < end)
            {
                Thread.Sleep(1000);
                var j = Call("GET", "api/jobs/" + id + "?since=100000", null, 8000, out st);
                if (j == null) { if (!Ready) return null; continue; }
                string s = Str(j, "status");
                if (s != "running" && s.Length > 0) return j;
            }
            return null;
        }
    }
}

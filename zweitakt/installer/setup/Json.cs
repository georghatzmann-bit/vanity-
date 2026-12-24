// Kleiner JSON-Leser und -Schreiber. Der Launcher ist eine einzelne EXE ohne Zusatz-DLLs, darum kein fremdes Paket.
using System;
using System.Collections.Generic;
using System.Globalization;
using System.Text;

namespace ZweitaktSetup
{
    /// <summary>Objekt = Dictionary&lt;string, object&gt;, Liste = List&lt;object&gt;, dazu string, double, bool, null.</summary>
    public static class Json
    {
        public static object Lesen(string text)
        {
            int i = 0;
            if (text.Length > 0 && text[0] == '\uFEFF') i = 1;
            object w = Wert(text, ref i, 0);
            Leer(text, ref i);
            if (i != text.Length) throw new FormatException("JSON: Rest an Stelle " + i);
            return w;
        }

        static void Leer(string t, ref int i) { while (i < t.Length && char.IsWhiteSpace(t[i])) i++; }

        static object Wert(string t, ref int i, int tiefe)
        {
            if (tiefe > 64) throw new FormatException("JSON: zu tief");
            Leer(t, ref i);
            if (i >= t.Length) throw new FormatException("JSON: zu kurz");
            char c = t[i];
            if (c == '{')
            {
                var o = new Dictionary<string, object>(StringComparer.Ordinal); i++; Leer(t, ref i);
                if (i < t.Length && t[i] == '}') { i++; return o; }
                while (true)
                {
                    Leer(t, ref i); string k = Text(t, ref i); Leer(t, ref i); Erwarte(t, ref i, ':');
                    o[k] = Wert(t, ref i, tiefe + 1); Leer(t, ref i);
                    if (i < t.Length && t[i] == ',') { i++; continue; }
                    Erwarte(t, ref i, '}'); return o;
                }
            }
            if (c == '[')
            {
                var l = new List<object>(); i++; Leer(t, ref i);
                if (i < t.Length && t[i] == ']') { i++; return l; }
                while (true)
                {
                    l.Add(Wert(t, ref i, tiefe + 1)); Leer(t, ref i);
                    if (i < t.Length && t[i] == ',') { i++; continue; }
                    Erwarte(t, ref i, ']'); return l;
                }
            }
            if (c == '"') return Text(t, ref i);
            if (Wort(t, ref i, "true")) return true;
            if (Wort(t, ref i, "false")) return false;
            if (Wort(t, ref i, "null")) return null;
            int a = i;
            while (i < t.Length && "+-0123456789.eE".IndexOf(t[i]) >= 0) i++;
            if (a == i) throw new FormatException("JSON: unerwartetes Zeichen an Stelle " + i);
            return double.Parse(t.Substring(a, i - a), NumberStyles.Float, CultureInfo.InvariantCulture);
        }

        static bool Wort(string t, ref int i, string w)
        {
            if (string.CompareOrdinal(t, i, w, 0, w.Length) != 0) return false;
            i += w.Length; return true;
        }

        static void Erwarte(string t, ref int i, char c)
        {
            if (i >= t.Length || t[i] != c) throw new FormatException("JSON: '" + c + "' erwartet an Stelle " + i);
            i++;
        }

        static string Text(string t, ref int i)
        {
            Erwarte(t, ref i, '"');
            var b = new StringBuilder();
            while (true)
            {
                if (i >= t.Length) throw new FormatException("JSON: Text ohne Ende");
                char c = t[i++];
                if (c == '"') return b.ToString();
                if (c != '\\') { b.Append(c); continue; }
                if (i >= t.Length) throw new FormatException("JSON: Text ohne Ende");
                c = t[i++];
                switch (c)
                {
                    case 'n': b.Append('\n'); break;
                    case 't': b.Append('\t'); break;
                    case 'r': b.Append('\r'); break;
                    case 'b': b.Append('\b'); break;
                    case 'f': b.Append('\f'); break;
                    case 'u':
                        if (i + 4 > t.Length) throw new FormatException("JSON: Zeichen unvollständig");
                        b.Append((char)int.Parse(t.Substring(i, 4), NumberStyles.HexNumber, CultureInfo.InvariantCulture)); i += 4; break;
                    default: b.Append(c); break;
                }
            }
        }

        public static string Schreiben(object w) { var b = new StringBuilder(); Schreiben(b, w); return b.ToString(); }

        static void Schreiben(StringBuilder b, object w)
        {
            if (w == null) b.Append("null");
            else if (w is string s)
            {
                b.Append('"');
                foreach (char c in s)
                    if (c == '"' || c == '\\') b.Append('\\').Append(c);
                    else if (c < ' ') b.Append("\\u").Append(((int)c).ToString("x4"));
                    else b.Append(c);
                b.Append('"');
            }
            else if (w is bool j) b.Append(j ? "true" : "false");
            else if (w is IDictionary<string, object> o)
            {
                b.Append('{'); bool erstes = true;
                foreach (var kv in o) { if (!erstes) b.Append(", "); erstes = false; Schreiben(b, kv.Key); b.Append(": "); Schreiben(b, kv.Value); }
                b.Append('}');
            }
            else if (w is System.Collections.IEnumerable l)
            {
                b.Append('['); bool erstes = true;
                foreach (var x in l) { if (!erstes) b.Append(", "); erstes = false; Schreiben(b, x); }
                b.Append(']');
            }
            else b.Append(Convert.ToString(w, CultureInfo.InvariantCulture));
        }

        public static T Hole<T>(this Dictionary<string, object> o, string k, T sonst = default(T))
        {
            object v;
            return o != null && o.TryGetValue(k, out v) && v is T ? (T)v : sonst;
        }
        public static long Zahl(this Dictionary<string, object> o, string k) { return (long)o.Hole<double>(k); }
    }
}

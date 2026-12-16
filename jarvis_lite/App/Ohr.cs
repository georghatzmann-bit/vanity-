using System.IO;
using System.Text.Json;
using NAudio.Wave;
using Vosk;

namespace JarvisLite.App;

/// <summary>Hört über das Mikrofon zu und schreibt mit, was gesagt wird. Komplett offline mit Vosk und dem kleinen
/// deutschen Modell (liegt im Programmordner unter "modell").</summary>
public sealed class Ohr : IDisposable
{
    Model? _modell;
    VoskRecognizer? _erkenner;
    WaveInEvent? _mikro;
    readonly object _sperre = new();
    volatile bool _pause;
    bool _zuruecksetzen;

    public event Action<string>? Teil;   // was gerade gesagt wird (noch nicht fertig)
    public event Action<string>? Satz;   // ein fertiger Satz
    public event Action<double>? Pegel;  // 0 bis 1, für die Anzeige

    public string Geraet { get; private set; } = "";

    /// <summary>Wo das Sprachmodell liegt: neben der App ("modell") oder beim Entwickeln im Projektordner.</summary>
    public static string? ModellOrdner()
    {
        var basis = AppContext.BaseDirectory;
        foreach (var kandidat in new[] { Path.Combine(basis, "modell"), Path.Combine(basis, "..", "modell") })
        {
            if (File.Exists(Path.Combine(kandidat, "am", "final.mdl")) && File.Exists(Path.Combine(kandidat, "conf", "mfcc.conf"))
                && Directory.Exists(Path.Combine(kandidat, "graph")))
                return Path.GetFullPath(kandidat);
        }
        return null;
    }

    /// <summary>Alle Mikrofone (Nummer, Name). Nummer -1 ist der Windows-Standard.</summary>
    public static List<(int Nummer, string Name)> Mikrofone()
    {
        var liste = new List<(int, string)>();
        try
        {
            for (var i = 0; i < WaveInEvent.DeviceCount; i++) liste.Add((i, WaveInEvent.GetCapabilities(i).ProductName));
        }
        catch (Exception ex)
        {
            Protokoll.Fehler("Mikrofone", ex);
        }
        return liste;
    }

    static IntPtr Zeiger(object vosk)
    {
        var feld = vosk.GetType().GetField("handle", System.Reflection.BindingFlags.NonPublic | System.Reflection.BindingFlags.Instance);
        return feld?.GetValue(vosk) is System.Runtime.InteropServices.HandleRef h ? h.Handle : new IntPtr(1); // unbekannt: nicht blockieren
    }

    static string StandardName()
    {
        try { return WaveInEvent.DeviceCount > 0 ? WaveInEvent.GetCapabilities(0).ProductName : "Standardmikrofon"; }
        catch (Exception) { return "Standardmikrofon"; }
    }

    /// <summary>Lädt das Modell (ein, zwei Sekunden). Wirft, wenn es fehlt oder kaputt ist.</summary>
    public void ModellLaden(string ordner)
    {
        Vosk.Vosk.SetLogLevel(-1);
        var modell = new Model(ordner);
        // Vosk wirft nicht, wenn das Modell kaputt ist: es gibt einen leeren Zeiger, und der nächste Aufruf stürzt ab
        if (Zeiger(modell) == IntPtr.Zero) throw new InvalidDataException("Das Sprachmodell lässt sich nicht laden: " + ordner);
        var erkenner = new VoskRecognizer(modell, 16000f);
        if (Zeiger(erkenner) == IntPtr.Zero) throw new InvalidDataException("Die Spracherkennung lässt sich nicht starten.");
        _modell = modell;
        _erkenner = erkenner;
        _erkenner.SetMaxAlternatives(0);
        _erkenner.SetWords(false);
    }

    /// <summary>Startet das Mikrofon. false, wenn keins da ist.</summary>
    public bool Starten(int geraet)
    {
        if (_erkenner is null) return false;
        Stoppen();
        if (WaveInEvent.DeviceCount == 0) return false;
        // -1 heißt bei WinMM "das Standardmikrofon von Windows" (WAVE_MAPPER)
        var nummer = geraet >= 0 && geraet < WaveInEvent.DeviceCount ? geraet : -1;
        try
        {
            Geraet = nummer >= 0 ? WaveInEvent.GetCapabilities(nummer).ProductName : StandardName();
            _mikro = new WaveInEvent { DeviceNumber = nummer, WaveFormat = new WaveFormat(16000, 16, 1), BufferMilliseconds = 100 };
            _mikro.DataAvailable += Daten;
            _mikro.StartRecording();
            return true;
        }
        catch (Exception ex)
        {
            Protokoll.Fehler("Mikrofon starten", ex);
            _mikro?.Dispose();
            _mikro = null;
            return false;
        }
    }

    /// <summary>Während Jarvis spricht, nicht zuhören (sonst hört er sich selbst).</summary>
    public bool Pause
    {
        get => _pause;
        set
        {
            if (_pause && !value) _zuruecksetzen = true;
            _pause = value;
        }
    }

    void Daten(object? sender, WaveInEventArgs e)
    {
        if (e.BytesRecorded > 1) Pegel?.Invoke(Lautheit(e.Buffer, e.BytesRecorded));
        if (_pause) return;
        string? fertig = null;
        string? teil = null;
        lock (_sperre)
        {
            var erk = _erkenner; // beim Schließen schon freigegeben: nichts mehr tun
            if (erk is null) return;
            if (_zuruecksetzen)
            {
                erk.Reset();
                _zuruecksetzen = false;
            }
            if (erk.AcceptWaveform(e.Buffer, e.BytesRecorded)) fertig = Text(erk.Result(), "text");
            else teil = Text(erk.PartialResult(), "partial");
        }
        if (!string.IsNullOrWhiteSpace(fertig)) Satz?.Invoke(fertig!);
        else if (teil is not null) Teil?.Invoke(teil);
    }

    /// <summary>Für den Selbsttest: eine WAV-Datei (16 kHz, 16 Bit, mono) erkennen lassen.</summary>
    public string Erkennen(byte[] pcm)
    {
        if (_erkenner is null) return "";
        lock (_sperre)
        {
            _erkenner.Reset();
            for (var i = 0; i < pcm.Length; i += 3200)
                _erkenner.AcceptWaveform(pcm[i..Math.Min(pcm.Length, i + 3200)], Math.Min(3200, pcm.Length - i));
            return Text(_erkenner.FinalResult(), "text");
        }
    }

    static string Text(string json, string feld)
    {
        try
        {
            using var doc = JsonDocument.Parse(json);
            return doc.RootElement.TryGetProperty(feld, out var t) ? t.GetString() ?? "" : "";
        }
        catch (JsonException)
        {
            return "";
        }
    }

    static double Lautheit(byte[] puffer, int laenge)
    {
        double summe = 0;
        var n = laenge / 2;
        for (var i = 0; i + 1 < laenge; i += 2)
        {
            var wert = BitConverter.ToInt16(puffer, i) / 32768.0;
            summe += wert * wert;
        }
        return Math.Min(1.0, Math.Sqrt(summe / Math.Max(1, n)) * 4);
    }

    public void Stoppen()
    {
        if (_mikro is null) return;
        try
        {
            _mikro.DataAvailable -= Daten;
            _mikro.StopRecording();
        }
        catch (Exception) { }
        _mikro.Dispose();
        _mikro = null;
    }

    public void Dispose()
    {
        Stoppen();
        // Unter der Sperre: ein Mikrofon-Rückruf, der gerade noch läuft, darf nicht in einen freigegebenen Erkenner greifen
        lock (_sperre)
        {
            _erkenner?.Dispose();
            _erkenner = null;
            _modell?.Dispose();
            _modell = null;
        }
    }
}

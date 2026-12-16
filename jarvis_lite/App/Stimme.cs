using System.Speech.Synthesis;

namespace JarvisLite.App;

/// <summary>Jarvis spricht mit einer Stimme, die Windows schon mitbringt (offline). Bevorzugt eine deutsche.</summary>
public sealed class Stimme : IDisposable
{
    readonly SpeechSynthesizer? _synth;
    public event Action<bool>? Spricht; // true beim Anfang, false am Ende

    public Stimme()
    {
        try
        {
            _synth = new SpeechSynthesizer();
            _synth.SetOutputToDefaultAudioDevice();
            _synth.SpeakStarted += (_, _) => Spricht?.Invoke(true);
            _synth.SpeakCompleted += (_, _) => Spricht?.Invoke(false);
            Waehlen("");
        }
        catch (Exception ex)
        {
            Protokoll.Fehler("Stimme", ex);
            _synth = null;
        }
    }

    public bool Da => _synth is not null;

    /// <summary>Namen aller installierten Stimmen, deutsche zuerst.</summary>
    public IReadOnlyList<string> Namen()
    {
        if (_synth is null) return Array.Empty<string>();
        return _synth.GetInstalledVoices().Where(v => v.Enabled).Select(v => v.VoiceInfo)
            .OrderByDescending(v => v.Culture.TwoLetterISOLanguageName == "de")
            .Select(v => v.Name).ToList();
    }

    public string Aktuell => _synth?.Voice?.Name ?? "";

    public void Waehlen(string name)
    {
        if (_synth is null) return;
        try
        {
            var stimmen = _synth.GetInstalledVoices().Where(v => v.Enabled).Select(v => v.VoiceInfo).ToList();
            var wahl = stimmen.FirstOrDefault(v => v.Name == name)
                       ?? stimmen.FirstOrDefault(v => v.Culture.Name.Equals("de-DE", StringComparison.OrdinalIgnoreCase))
                       ?? stimmen.FirstOrDefault(v => v.Culture.TwoLetterISOLanguageName == "de");
            if (wahl is not null) _synth.SelectVoice(wahl.Name);
        }
        catch (Exception ex)
        {
            Protokoll.Fehler("Stimme wählen", ex);
        }
    }

    public int Tempo
    {
        set { if (_synth is not null) _synth.Rate = Math.Clamp(value, -10, 10); }
    }

    public void Sagen(string text)
    {
        if (_synth is null || string.IsNullOrWhiteSpace(text)) return;
        try
        {
            _synth.SpeakAsyncCancelAll();
            _synth.SpeakAsync(text);
        }
        catch (Exception ex)
        {
            Protokoll.Fehler("Sprechen", ex);
        }
    }

    public void Stopp()
    {
        try { _synth?.SpeakAsyncCancelAll(); } catch (Exception) { }
    }

    /// <summary>Für den Selbsttest: spricht in eine WAV-Datei statt in den Lautsprecher.</summary>
    public static long InDatei(string text, string datei)
    {
        using var s = new SpeechSynthesizer();
        var de = s.GetInstalledVoices().Select(v => v.VoiceInfo).FirstOrDefault(v => v.Culture.TwoLetterISOLanguageName == "de");
        if (de is not null) s.SelectVoice(de.Name);
        s.SetOutputToWaveFile(datei, new System.Speech.AudioFormat.SpeechAudioFormatInfo(16000, System.Speech.AudioFormat.AudioBitsPerSample.Sixteen, System.Speech.AudioFormat.AudioChannel.Mono));
        s.Speak(text);
        s.SetOutputToNull();
        return new System.IO.FileInfo(datei).Length;
    }

    public void Dispose() => _synth?.Dispose();
}

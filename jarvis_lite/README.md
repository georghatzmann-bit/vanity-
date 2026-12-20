# Jarvis Lite

**An offline voice assistant for Windows that understands German.** You say "Jarvis, öffne Spotify" ("Jarvis, open Spotify") and it does it. Speech recognition, command parsing and the voice all run on your own PC. No account, no cloud, no API key and no internet needed.

![Jarvis Lite main window](docs/uebersicht.png)

<sub>Screenshot from the automated Windows test run, which has no microphone attached.</sub>

## Download

**[JarvisLiteSetup.exe](https://github.com/georghatzmann-bit/vanity-/releases/download/jarvis-lite-neueste/JarvisLiteSetup.exe)** (about 95 MB, Windows 10/11, 64-bit)

1. Download and double-click it. It installs for your user only, so no admin rights are needed.
2. Windows SmartScreen may warn you, because the installer is not code-signed. Click "More info", then "Run anyway".
3. Say "Jarvis" and then your command, or type the command into the window.

Uninstall it like any other program: Windows Settings → Apps.

## What it can do

Jarvis Lite only understands **German**. The examples below show what you say, with the English meaning in brackets.

| Area | Examples |
|---|---|
| Programs | „Öffne Spotify“, „Schließe Discord“, „Wechsle zu Chrome“, „Öffne das Programm Visual Studio Code“ |
| Windows | „Maximiere das Fenster“, „Schieb das Fenster nach rechts“ (snap right), „Schließe das Fenster“ |
| Folders and files | „Öffne den Ordner Dokumente“, „Suche die Datei Rechnung“ (find a file), „Öffne den letzten Download“ |
| Websites and settings | „Öffne golem punkt de“, „Öffne die WLAN-Einstellungen“ |
| Time | „Stell einen Timer auf 10 Minuten“, „Weck mich morgen um halb acht“ (alarm for 7:30 tomorrow), „Erinnere mich um 15 Uhr an den Zahnarzt“ (reminder), stopwatch, Pomodoro |
| Calendar | „Wie viele Tage bis Weihnachten?“, „Welcher Wochentag ist der 24.12.?“ |
| Text | „Diktiere“ (types everything you say into any app, with spoken punctuation), „Notiere Milch kaufen“, „Setz Eier auf die Einkaufsliste“ (shopping list), „Was ist in der Zwischenablage?“ |
| Math and units | „Was ist fünf mal sieben?“, „Wie viel sind 5 Meilen in Kilometer?“, „Was sind 30 Grad Celsius in Fahrenheit?“ |
| PC | „Lautstärke auf 30 Prozent“, „Helligkeit auf 70“, „Dunkelmodus an“ (dark mode), „Wie viel Akku habe ich noch?“, free disk space, CPU and memory load |
| Your own commands | One phrase runs several steps. For example, „Zockmodus“ (gaming mode) opens Discord and Steam and sets the volume to 60. |

More details:

- **Confirmation for risky actions.** Emptying the recycle bin and signing out only happen after you say „Ja“ (yes).
- **Conversation mode.** Right after an answer you can keep talking without saying "Jarvis" again. This pauses while another app such as Discord is using the microphone.
- **Reminders survive a restart.** Reminders you missed while the PC was off are reported at the next start.
- **App names are matched by sound.** A misheard name like "diskort" still finds Discord, using phonetic matching (Kölner Phonetik) and edit distance.
- **Runs in the background.** It sits in the system tray, with a small overlay at the top of the screen that shows what it heard.

![Custom commands](docs/eigene-befehle.png)

## Privacy

- **Audio never leaves your PC.** Speech recognition runs locally with [Vosk](https://alphacephei.com/vosk/) and a small German model.
- **No telemetry, no account and no network calls of its own.** It only goes online when you ask for a website, a web search, the weather or a translation, and then it opens your normal browser.
- **Your data stays local.** Notes, reminders, custom commands, settings and a log live in `%LOCALAPPDATA%\Jarvis Lite`.

## How it works

```
Microphone (NAudio, 16 kHz mono)
  → Vosk speech recognition, offline, German model vosk-model-small-de-0.15
  → wake word "Jarvis", or conversation mode right after an answer
  → command parser (Core): rule-based, no AI model. It handles German number words,
    times ("viertel nach drei"), dates, units, spoken arithmetic and fuzzy app names
  → actions (App): start and close programs, Win32 window control, volume (Core Audio),
    timers, notes, typing with SendInput
  → answer: shown in the window and spoken with the Windows voice (System.Speech)
```

| Folder | What is in it |
|---|---|
| `Core/` | Command understanding. Plain .NET 8 with no Windows dependencies, so it runs and is tested on Linux, macOS and Windows. |
| `App/` | WPF interface, microphone, voice, tray, overlay and everything that controls Windows. |
| `Tests/` | 327 checks of what Jarvis understands, for example: „erinnere mich um viertel nach drei an den anruf“ → a reminder at 15:15. |
| `installer/` | Inno Setup script. It installs per user and needs no downloads during setup. |

## Building from source

You need the [.NET 8 SDK](https://dotnet.microsoft.com/download/dotnet/8.0).

```
dotnet run --project jarvis_lite/Tests -c Release
dotnet publish jarvis_lite/App/JarvisLite.csproj -c Release -r win-x64 --self-contained true -o jarvis_lite/publish
```

The tests run on any operating system. The app itself needs Windows.

Next, download [vosk-model-small-de-0.15](https://alphacephei.com/vosk/models/vosk-model-small-de-0.15.zip) and unpack it as `jarvis_lite/modell` (the folder must contain `am/final.mdl`). Then start `jarvis_lite/publish/JarvisLite.exe`. It finds the model either next to itself or one folder up.

To build the installer, run `ISCC.exe jarvis_lite\installer\JarvisLite.iss` ([Inno Setup 6](https://jrsoftware.org/isinfo.php)).

**Self-test:** `JarvisLite.exe --selbsttest <folder>` checks the speech model, the voice, the window pages and real actions on Windows. For example, it opens Notepad, types into it and closes it again. It writes `bericht.json` and screenshots into the folder. The [CI workflow](../.github/workflows/jarvis-lite.yml) runs this on every change, on a real Windows machine. It runs it once on the built app and once more after a test install, and then also tests uninstalling.

## Limits

- German only, and the small model makes more mistakes than cloud recognition, especially with background noise or unusual names.
- Windows only.
- Brightness works only on built-in laptop screens, not on external monitors.
- The automated tests run without a microphone, so recognition quality is tested by hand.

## Contributing

Issues and pull requests are welcome. The code and the user-facing text are in German. If you add a new command, please add a test for it in `Tests/Program.cs`.

## License

[MIT](../LICENSE). The installer also ships third-party components (Vosk, the German Vosk model, NAudio, .NET). Their licenses are listed in [THIRD-PARTY-NOTICES.txt](THIRD-PARTY-NOTICES.txt).

---

## Kurz auf Deutsch

Jarvis Lite ist ein Sprachassistent für Windows, der komplett offline läuft. Er öffnet und schließt Programme und steuert Fenster. Er stellt Timer, Wecker und Erinnerungen, führt Notizen und die Einkaufsliste, diktiert in jedes Programm, rechnet und rechnet um. Dazu kommen eigene Befehle wie „Zockmodus“. Du brauchst kein Konto, keinen Schlüssel und kein Internet.

1. [JarvisLiteSetup.exe](https://github.com/georghatzmann-bit/vanity-/releases/download/jarvis-lite-neueste/JarvisLiteSetup.exe) laden und doppelklicken.
2. Falls Windows warnt: „Weitere Informationen“ und dann „Trotzdem ausführen“.
3. „Jarvis, öffne Spotify“ sagen.

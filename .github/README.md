# Jarvis Lite: an offline voice assistant for Windows

Say "Jarvis, öffne Spotify" ("Jarvis, open Spotify") and it happens. Speech recognition, command parsing and the voice all run locally on your PC. There is no account, no cloud, no API key and no telemetry. The assistant understands German.

![Jarvis Lite main window](../jarvis_lite/docs/uebersicht.png)

**[Download JarvisLiteSetup.exe](https://github.com/georghatzmann-bit/vanity-/releases/download/jarvis-lite-neueste/JarvisLiteSetup.exe)** (Windows 10/11, 64-bit, no admin rights needed)

- **Programs and windows:** open, close and switch programs, and snap, maximize or minimize windows. Misheard app names are still matched by sound.
- **Time:** timers, alarms and reminders that survive a restart, plus a stopwatch, Pomodoro and "how many days until …".
- **Text:** dictation into any app with spoken punctuation, notes, a shopping list and the clipboard.
- **Math and units:** spoken arithmetic, plus conversion of length, weight, volume, temperature, data and speed.
- **PC:** volume, media keys, brightness, dark mode, battery, disk space, CPU and memory load, and file search.
- **Your own commands:** one phrase runs several steps, for example "Zockmodus" (gaming mode).
- **Safety and tests:** risky actions need a spoken "Ja" (yes). 327 parser tests, plus a self-test of the real app on Windows CI for every change.

**[Full documentation, privacy, architecture and build instructions →](../jarvis_lite/README.md)**

Built with C# / .NET 8 (WPF), [Vosk](https://alphacephei.com/vosk/) for offline speech recognition, NAudio and System.Speech. Licensed under [MIT](../LICENSE).

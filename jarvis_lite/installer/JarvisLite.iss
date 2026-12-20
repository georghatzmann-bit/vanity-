; Jarvis Lite Installer: alles ist dabei (App und deutsches Sprachmodell), nichts wird nachgeladen.
; Bauen (GitHub): ISCC jarvis_lite\installer\JarvisLite.iss  (erwartet ..\publish und ..\modell)
#define Version GetEnv("JARVIS_LITE_VERSION")
#if Version == ""
  #define Version "1.0.0"
#endif

[Setup]
AppId={{7B2E4C1A-9F3D-4E8B-A6C5-1D2F3E4A5B6C}
AppName=Jarvis Lite
AppVersion={#Version}
AppPublisher=Jarvis
DefaultDirName={localappdata}\Programs\Jarvis Lite
DefaultGroupName=Jarvis Lite
DisableProgramGroupPage=yes
DisableDirPage=yes
DisableReadyPage=yes
PrivilegesRequired=lowest
OutputDir=Output
OutputBaseFilename=JarvisLiteSetup
SetupIconFile=..\App\Symbol.ico
UninstallDisplayIcon={app}\JarvisLite.exe
UninstallDisplayName=Jarvis Lite
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.17763
CloseApplications=force
RestartApplications=no

[Languages]
Name: "de"; MessagesFile: "compiler:Languages\German.isl"

[Tasks]
Name: "desktop"; Description: "Symbol auf dem Desktop"; GroupDescription: "Zusätzlich:"
Name: "autostart"; Description: "Mit Windows starten (läuft still im Hintergrund)"; GroupDescription: "Zusätzlich:"; Flags: unchecked

[Files]
Source: "..\publish\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\modell\*"; DestDir: "{app}\modell"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\..\LICENSE"; DestDir: "{app}"; DestName: "LICENSE.txt"; Flags: ignoreversion
Source: "..\THIRD-PARTY-NOTICES.txt"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\Jarvis Lite"; Filename: "{app}\JarvisLite.exe"
Name: "{autodesktop}\Jarvis Lite"; Filename: "{app}\JarvisLite.exe"; Tasks: desktop

[Registry]
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; ValueName: "Jarvis Lite"; ValueData: """{app}\JarvisLite.exe"" --hintergrund"; Tasks: autostart; Flags: uninsdeletevalue

[Run]
Filename: "{app}\JarvisLite.exe"; Description: "Jarvis Lite jetzt starten"; Flags: nowait postinstall skipifsilent

[UninstallRun]
Filename: "{cmd}"; Parameters: "/c taskkill /im JarvisLite.exe /f"; Flags: runhidden; RunOnceId: "JarvisLiteBeenden"

[UninstallDelete]
Type: filesandordirs; Name: "{app}"

[Code]
procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  { Autostart-Eintrag aus der App (Schalter "Mit Windows starten") ebenfalls entfernen }
  if CurUninstallStep = usPostUninstall then
    RegDeleteValue(HKEY_CURRENT_USER, 'Software\Microsoft\Windows\CurrentVersion\Run', 'Jarvis Lite');
end;

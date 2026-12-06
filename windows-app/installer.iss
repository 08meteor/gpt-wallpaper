#define MyAppName "gpt壁纸"
#define MyAppVersion "1.8.1"
#define MyAppPublisher "08meteor"
#define MyAppExeName "gpt-wallpaper.exe"

[Setup]
AppId={{8E5B1B7A-6C7E-4C57-9F3B-1F7A0B2C9D31}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL=https://github.com/08meteor/gpt-wallpaper
AppSupportURL=https://github.com/08meteor/gpt-wallpaper/issues
DefaultDirName={autopf}\gpt-wallpaper
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
OutputDir=installer-out
OutputBaseFilename=gpt-wallpaper-setup
SetupIconFile=app.ico
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
UninstallDisplayIcon={app}\{#MyAppExeName}

[Languages]
Name: "chinesesimplified"; MessagesFile: "compiler:Languages\ChineseSimplified.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[Files]
Source: "out\{#MyAppExeName}"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; IconFilename: "{app}\{#MyAppExeName}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; IconFilename: "{app}\{#MyAppExeName}"

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "立即启动 gpt壁纸"; Flags: nowait postinstall skipifsilent

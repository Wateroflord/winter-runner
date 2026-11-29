; Установщик «Зимнего раннера» для Windows (Inno Setup 6), ставится в профиль пользователя.
#define BuildNo GetEnv("BUILD_NO")
#if BuildNo == ""
  #define BuildNo "0"
#endif

[Setup]
AppId={{6E2D9B47-1C3A-4F58-8E0B-7A4C2D91F35E}
AppName=Winter Runner
AppVersion=1.0.{#BuildNo}
AppPublisher=Winter Hub
DefaultDirName={localappdata}\Programs\Winter Runner
DefaultGroupName=Winter Runner
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
OutputDir=..\dist
OutputBaseFilename=Winter-Runner-Setup
Compression=lzma2
SolidCompression=yes
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\winter_runner.exe
CloseApplications=force
RestartApplications=no
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible

[Languages]
Name: "ru"; MessagesFile: "compiler:Languages\Russian.isl"
Name: "en"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\Winter Runner"; Filename: "{app}\winter_runner.exe"
Name: "{group}\{cm:UninstallProgram,Winter Runner}"; Filename: "{uninstallexe}"
Name: "{userdesktop}\Winter Runner"; Filename: "{app}\winter_runner.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\winter_runner.exe"; Description: "{cm:LaunchProgram,Winter Runner}"; Flags: nowait postinstall skipifsilent
Filename: "{app}\winter_runner.exe"; Flags: nowait; Check: WizardSilent

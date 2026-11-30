; Установщик Merkbik для Windows (собирается в GitHub Actions)
#ifndef AppVersion
  #define AppVersion "1.0.0"
#endif

[Setup]
AppId={{8E0C5D3A-6B1F-4E7A-9C2D-4D5E6F7A8B91}
AppName=Merkbik
AppVersion={#AppVersion}
AppPublisher=Laserbik
DefaultDirName={localappdata}\Programs\Merkbik
PrivilegesRequired=lowest
DisableProgramGroupPage=yes
DisableDirPage=yes
OutputDir=..\build\installer
OutputBaseFilename=Merkbik-Setup
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\merkbik.exe
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesInstallIn64BitMode=x64compatible
CloseApplications=no

[Languages]
Name: "ru"; MessagesFile: "compiler:Languages\Russian.isl"

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion

[Icons]
Name: "{autoprograms}\Merkbik"; Filename: "{app}\merkbik.exe"
Name: "{autodesktop}\Merkbik"; Filename: "{app}\merkbik.exe"

[Run]
Filename: "{app}\merkbik.exe"; Description: "Запустить Merkbik"; Flags: nowait postinstall skipifsilent

[UninstallRun]
Filename: "{sys}\taskkill.exe"; Parameters: "/IM merkbik.exe /F"; Flags: runhidden; RunOnceId: "KillMerkbik"

[Code]
// Перед установкой обновления закрываем работающую в трее программу
function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  ResultCode: Integer;
begin
  Exec(ExpandConstant('{sys}\taskkill.exe'), '/IM merkbik.exe /F', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
  Sleep(500);
  Result := '';
end;

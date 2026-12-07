; CutFrame Windows installer (Inno Setup 6, free: https://jrsoftware.org/isinfo.php)
;
; Build steps:
;   1. flutter build windows --release
;   2. Open this file in Inno Setup and press Compile (or run: ISCC installer\cutframe.iss)
; ffmpeg.exe, ffprobe.exe and the full libmpv-2.dll are inside the Release folder (see tool\get_ffmpeg.ps1, tool\get_mpv.ps1).
; The installer lands in build\installer\CutFrame-Setup-1.0.1.exe

[Setup]
AppId={{49381BED-8862-4AB1-9269-CBD3C8D741F1}
AppName=CutFrame
AppVersion=1.0.1
AppPublisher=dewdew-del
DefaultDirName={autopf}\CutFrame
DefaultGroupName=CutFrame
DisableProgramGroupPage=yes
; Installs for the current user, so no administrator password is needed on school laptops.
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir=..\build\installer
OutputBaseFilename=CutFrame-Setup-1.0.1
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\cutframe.exe
UninstallDisplayName=CutFrame

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; Flags: unchecked

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion
; Flutter apps need the Visual C++ runtime. Shipping these three files next to the app means
; it also starts on a PC that never had Visual Studio or the VC++ redistributable installed.
; Sysnative, not System32: the Inno compiler is 32-bit, so Windows would hand it the 32-bit
; copies from System32. Sysnative is the real 64-bit folder.
Source: "C:\Windows\Sysnative\msvcp140.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "C:\Windows\Sysnative\vcruntime140.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "C:\Windows\Sysnative\vcruntime140_1.dll"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{group}\CutFrame"; Filename: "{app}\cutframe.exe"
Name: "{autodesktop}\CutFrame"; Filename: "{app}\cutframe.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\cutframe.exe"; Description: "Open CutFrame"; Flags: nowait postinstall skipifsilent

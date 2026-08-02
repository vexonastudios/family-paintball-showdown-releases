#ifndef MyAppVersion
  #error MyAppVersion must be supplied by the build script.
#endif
#ifndef MyAppFileVersion
  #error MyAppFileVersion must be supplied by the build script.
#endif
#ifndef MySourceExe
  #error MySourceExe must be supplied by the build script.
#endif
#ifndef MyOutputDir
  #error MyOutputDir must be supplied by the build script.
#endif
#ifndef MySetupIcon
  #error MySetupIcon must be supplied by the build script.
#endif

[Setup]
AppId={{A8F8911C-070B-4A5D-9AB0-FB549523286D}
AppName=Family Paintball Showdown
AppVersion={#MyAppVersion}
AppVerName=Family Paintball Showdown {#MyAppVersion}
AppPublisher=Vexona Studios
AppPublisherURL=https://github.com/vexonastudios/family-paintball-showdown-releases
AppSupportURL=https://github.com/vexonastudios/family-paintball-showdown-releases/releases/latest
AppUpdatesURL=https://github.com/vexonastudios/family-paintball-showdown-releases/releases/latest
VersionInfoVersion={#MyAppFileVersion}
VersionInfoCompany=Vexona Studios
VersionInfoDescription=Family Paintball Showdown Installer
VersionInfoProductName=Family Paintball Showdown
VersionInfoProductVersion={#MyAppVersion}
DefaultDirName={localappdata}\Programs\Vexona Studios\Family Paintball Showdown
DefaultGroupName=Family Paintball Showdown
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir={#MyOutputDir}
OutputBaseFilename=FamilyPaintballShowdown-Setup-{#MyAppVersion}
SetupIconFile={#MySetupIcon}
Compression=lzma2/ultra64
SolidCompression=yes
WizardStyle=modern
SetupLogging=yes
CloseApplications=yes
RestartApplications=no
UninstallDisplayName=Family Paintball Showdown
UninstallDisplayIcon={app}\FamilyPaintballShowdown.exe
ChangesAssociations=no

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "Create a &desktop shortcut"; GroupDescription: "Additional shortcuts:"; Flags: unchecked

[Files]
Source: "{#MySourceExe}"; DestDir: "{app}"; DestName: "FamilyPaintballShowdown.exe"; Flags: ignoreversion

[Icons]
Name: "{group}\Family Paintball Showdown"; Filename: "{app}\FamilyPaintballShowdown.exe"; WorkingDir: "{app}"
Name: "{group}\Uninstall Family Paintball Showdown"; Filename: "{uninstallexe}"
Name: "{autodesktop}\Family Paintball Showdown"; Filename: "{app}\FamilyPaintballShowdown.exe"; WorkingDir: "{app}"; Tasks: desktopicon

[Run]
Filename: "{app}\FamilyPaintballShowdown.exe"; Description: "Launch Family Paintball Showdown"; Flags: nowait postinstall skipifsilent

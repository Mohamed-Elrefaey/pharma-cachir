; ===========================================================================
; مثبّت PharmaPOS — Inno Setup
; يُنتج ملف EXE واحدًا يتضمّن التطبيق ومتطلبات MSVC ويمنع التثبيت أثناء التشغيل.
;
; المتطلبات قبل البناء:
;   1) flutter build windows --release
;   2) ضع vc_redist.x64.exe داخل مجلد installer\redist\  (من موقع Microsoft)
;   3) افتح هذا الملف في Inno Setup Compiler واضغط Compile
; ===========================================================================

#define AppName "PharmaPOS"
#define AppVersion "1.0.0"
#define AppPublisher "Cortex Studio"
#define AppExeName "PharmaPOS.exe"
#define ReleaseDir "..\build\windows\x64\runner\Release"

[Setup]
AppId={{8F2C7A10-3B5D-4E9C-9A1F-C0A7E1D2B3F4}
AppName={#AppName}
AppVersion={#AppVersion}
AppPublisher={#AppPublisher}
DefaultDirName={autopf}\PharmaPOS
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
OutputBaseFilename=PharmaPOSSetup
OutputDir=output
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=admin
; يمنع التثبيت أثناء تشغيل البرنامج (يطابق الميوتكس في main.cpp)
AppMutex=PharmaPosMutex
UninstallDisplayIcon={app}\{#AppExeName}

[Languages]
Name: "arabic"; MessagesFile: "compiler:Languages\Arabic.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
; كل مخرجات الإصدار (التطبيق + flutter_windows.dll + sqlite3.dll + الإضافات + data)
Source: "{#ReleaseDir}\*"; DestDir: "{app}"; Flags: recursesubdirs createallsubdirs ignoreversion
; متطلبات Microsoft Visual C++ (يُنسخ مؤقتًا ثم يُشغَّل بصمت)
Source: "redist\vc_redist.x64.exe"; DestDir: "{tmp}"; Flags: deleteafterinstall; Check: VCRedistNeeded

[Icons]
Name: "{group}\{#AppName}"; Filename: "{app}\{#AppExeName}"; IconFilename: "logopharma.ico"
Name: "{group}\إلغاء تثبيت {#AppName}"; Filename: "{uninstallexe}"; IconFilename: "logopharma.ico"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExeName}"; IconFilename: "logopharma.ico"; Tasks: desktopicon

[Run]
Filename: "{tmp}\vc_redist.x64.exe"; Parameters: "/install /quiet /norestart"; \
  StatusMsg: "تثبيت متطلبات Microsoft Visual C++..."; Check: VCRedistNeeded
Filename: "{app}\{#AppExeName}"; Description: "{cm:LaunchProgram,{#AppName}}"; \
  Flags: nowait postinstall skipifsilent

[Code]
// نتحقق من وجود MSVC 2015-2022 x64 المثبّت مسبقًا لتجنّب إعادة التثبيت
function VCRedistNeeded: Boolean;
var
  installed: Cardinal;
begin
  Result := True;
  if RegQueryDWordValue(HKLM,
    'SOFTWARE\Microsoft\VisualStudio\14.0\VC\Runtimes\x64',
    'Installed', installed) then
  begin
    if installed = 1 then
      Result := False;
  end;
end;

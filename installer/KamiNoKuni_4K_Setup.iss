; ==============================================================================
; Kami no Kuni: Sengoku Legends 4K — Windows Installer Script (Inno Setup 6)
; Authentic Japanese Lacquer & Gold Edition
; ==============================================================================

[Setup]
AppId={{8E4C7A21-5D1B-4F62-9A3E-71C4B89E4A01}
AppName=Kami no Kuni: Sengoku Legends 4K
AppVerName=Kami no Kuni: Sengoku Legends 4K (v1.0 Remaster)
AppVersion=1.0.0.0
AppPublisher=Kami no Kuni Studio
DefaultDirName={autopf}\Kami no Kuni Sengoku Legends 4K
DefaultGroupName=Kami no Kuni 4K
DisableWelcomePage=no
DisableProgramGroupPage=yes
DisableDirPage=no
OutputDir=..\..
OutputBaseFilename=KamiNoKuni_4K_Setup
SetupIconFile=okami.ico
UninstallDisplayIcon={app}\KamisOfSengoku_4K.exe
UninstallDisplayName=Kami no Kuni: Sengoku Legends 4K
WizardStyle=modern dynamic
WizardImageFile=wizard_side.bmp,wizard_side_200.bmp
WizardSmallImageFile=wizard_small.bmp,wizard_small_200.bmp
WizardImageFileDynamicDark=wizard_side.bmp,wizard_side_200.bmp
WizardSmallImageFileDynamicDark=wizard_small.bmp,wizard_small_200.bmp
WizardImageStretch=yes
Compression=lzma2/fast
SolidCompression=no
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=admin
PrivilegesRequiredOverridesAllowed=dialog

[Languages]
Name: "russian"; MessagesFile: "compiler:Languages\Russian.isl"

[Messages]
WelcomeLabel1=Добро пожаловать в мир «Kami no Kuni: Sengoku Legends 4K»
WelcomeLabel2=Мастер установит [name/ver] на ваш компьютер.%n%nПогрузитесь в 4K-стратегию в эстетике японской гравюры укиё-э: 5 великих кланов эпохи Сэнгоку, 3 легендарных героя, могущественные ёкаи и демоны, а также сетевые сражения по LAN и Radmin VPN.%n%nРекомендуется закрыть все остальные приложения перед началом установки.
FinishedLabel=Установка «Kami no Kuni: Sengoku Legends 4K» завершена.%n%nКлинок наточен, знамёна клана подняты. Вы можете запустить игру прямо сейчас или воспользоваться созданными ярлыками (в том числе для сетевой игры через Radmin VPN / LAN).
FinishedLabelNoIcons=Установка «Kami no Kuni: Sengoku Legends 4K» завершена.%n%nВы можете запустить игру из папки установки или сразу по завершении работы Мастера.

[Tasks]
Name: "desktopicon"; Description: "Создать ярлык на Рабочем столе (по умолчанию)"; GroupDescription: "Ярлыки запуска:"
Name: "customshortcut"; Description: "Выбрать другую папку для ярлыка (дополнительная опция)"; GroupDescription: "Ярлыки запуска:"; Flags: unchecked
Name: "startmenu"; Description: "Создать ярлык в меню «Пуск»"; GroupDescription: "Ярлыки запуска:"
Name: "firewall"; Description: "Открыть порты UDP 28960–28961 в Брандмауэре Windows (Radmin VPN / LAN)"; GroupDescription: "Сетевая игра (мультиплеер):"

[Files]
Source: "..\build\KamisOfSengoku_4K.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\build\KamisOfSengoku_4K.pck"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\build\data_KamisOfSengoku_windows_x86_64\*"; DestDir: "{app}\data_KamisOfSengoku_windows_x86_64"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "okami.ico"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autodesktop}\Kami no Kuni 4K"; Filename: "{app}\KamisOfSengoku_4K.exe"; WorkingDir: "{app}"; IconFilename: "{app}\okami.ico"; Comment: "Kami no Kuni: Sengoku Legends 4K"; Tasks: desktopicon
Name: "{code:GetCustomShortcutDir}\Kami no Kuni 4K"; Filename: "{app}\KamisOfSengoku_4K.exe"; WorkingDir: "{app}"; IconFilename: "{app}\okami.ico"; Comment: "Kami no Kuni: Sengoku Legends 4K"; Tasks: customshortcut
Name: "{group}\Kami no Kuni 4K"; Filename: "{app}\KamisOfSengoku_4K.exe"; WorkingDir: "{app}"; IconFilename: "{app}\okami.ico"; Comment: "Kami no Kuni: Sengoku Legends 4K"; Tasks: startmenu
Name: "{group}\{cm:UninstallProgram,Kami no Kuni: Sengoku Legends 4K}"; Filename: "{uninstallexe}"; IconFilename: "{app}\okami.ico"; Tasks: startmenu

[Run]
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall add rule name=""Kami no Kuni 4K (UDP 28960-28961)"" dir=in action=allow protocol=UDP localport=28960-28961 program=""{app}\KamisOfSengoku_4K.exe"" enable=yes"; StatusMsg: "Открытие портов UDP 28960–28961 в Брандмауэре Windows..."; Tasks: firewall; Check: IsAdminInstallMode; Flags: runhidden
Filename: "{app}\KamisOfSengoku_4K.exe"; Description: "Запустить Kami no Kuni: Sengoku Legends 4K"; Flags: nowait postinstall skipifsilent

[UninstallRun]
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall delete rule name=""Kami no Kuni 4K (UDP 28960-28961)"""; Check: IsAdminInstallMode; Flags: runhidden; RunOnceId: "DelKamiNoKuniFirewallRule"

[Code]
var
  CustomShortcutPage: TInputDirWizardPage;

procedure ApplyJapaneseLacquerTheme();
begin
  { Authentic dark urushi lacquer header + burnished gold typography }
  WizardForm.MainPanel.StyleElements := WizardForm.MainPanel.StyleElements - [seClient];
  WizardForm.MainPanel.ParentBackground := False;
  WizardForm.MainPanel.Color := $0018120F;
  WizardForm.MainPanel.BevelOuter := bvNone;

  WizardForm.PageNameLabel.StyleElements := WizardForm.PageNameLabel.StyleElements - [seFont];
  WizardForm.PageNameLabel.Font.Color := $007BC8F2;
  WizardForm.PageNameLabel.Font.Style := [fsBold];

  WizardForm.PageDescriptionLabel.StyleElements := WizardForm.PageDescriptionLabel.StyleElements - [seFont];
  WizardForm.PageDescriptionLabel.Font.Color := $00D5E4EE;

  WizardForm.BeveledLabel.StyleElements := WizardForm.BeveledLabel.StyleElements - [seFont];
  WizardForm.BeveledLabel.Caption := '  Kami no Kuni Studio  •  Sengoku 4K  ';
  WizardForm.BeveledLabel.Font.Color := $006A7E94;
end;

procedure InitializeWizard();
begin
  ApplyJapaneseLacquerTheme();

  CustomShortcutPage := CreateInputDirPage(
    wpSelectTasks,
    'Папка для дополнительного ярлыка',
    'Куда поместить дополнительный ярлык Kami no Kuni 4K?',
    'Укажите папку, в которой Мастер создаст ярлык запуска игры. Этот ярлык будет создан дополнительно к отмеченным выше параметрам.',
    False,
    ''
  );
  CustomShortcutPage.Add('Папка для ярлыка:');
  CustomShortcutPage.Values[0] := ExpandConstant('{userdocs}');
end;

function ShouldSkipPage(PageID: Integer): Boolean;
begin
  if (CustomShortcutPage <> nil) and (PageID = CustomShortcutPage.ID) then
    Result := not WizardIsTaskSelected('customshortcut')
  else
    Result := False;
end;

function NextButtonClick(CurPageID: Integer): Boolean;
begin
  Result := True;
  if (CustomShortcutPage <> nil) and (CurPageID = CustomShortcutPage.ID) then begin
    if Trim(CustomShortcutPage.Values[0]) = '' then begin
      MsgBox('Пожалуйста, укажите папку для создания ярлыка.', mbError, MB_OK);
      Result := False;
    end;
  end;
end;

function GetCustomShortcutDir(Param: String): String;
var
  DirPath: String;
begin
  if CustomShortcutPage <> nil then
    DirPath := Trim(CustomShortcutPage.Values[0])
  else
    DirPath := '';

  if DirPath = '' then
    DirPath := ExpandConstant('{userdocs}');

  Result := RemoveBackslashUnlessRoot(DirPath);
end;

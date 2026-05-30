unit UpdaterUnit;

{$MODE DELPHI}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, Dialogs,
  fpjson, jsonparser, zipper, fileinfo, process, ComObj, urlmon, ActiveX;

type
  TUpdateCheckResultEvent = procedure(const AHasUpdate: Boolean;
    const ALatestVersion, ADownloadUrl, AErrorText: String) of object;

  TUpdateInstallReadyEvent = procedure(const ASuccess: Boolean;
    const AErrorText, ANewExePath: String) of object;

  TUpdateCheckThread = class(TThread)
  private
    FOnFinished: TUpdateCheckResultEvent;
    FHasUpdate: Boolean;
    FLatestVersion: String;
    FDownloadUrl: String;
    FErrorText: String;
    procedure DoFinished;
  protected
    procedure Execute; override;
  public
    constructor Create(const AOnFinished: TUpdateCheckResultEvent);
  end;

  TUpdateInstallThread = class(TThread)
  private
    FOnFinished: TUpdateInstallReadyEvent;
    FDownloadUrl: String;
    FNewExePath: String;
    FErrorText: String;
    procedure DoFinished;
    procedure PromptRestart;
  protected
    procedure Execute; override;
  public
    constructor Create(const ADownloadUrl: String;
      const AOnFinished: TUpdateInstallReadyEvent = nil);
  end;

function GetCurrentVersion: String;
function CompareVersions(const V1, V2: String): Integer;
function TryGetLatestReleaseInfo(out ALatestVersion, ADownloadUrl, AErrorText: String): Boolean;
function InstallUpdateFromUrl(const ADownloadUrl: String;
  out ANewExePath, AErrorText: String): Boolean;
function ShowUpdateAvailableDialog(const ALatestVersion: String): Integer;

implementation

function GetCurrentVersion: String;
var
  FileVerInfo: TFileVersionInfo;
begin
  Result := '0.0.0.0';
  FileVerInfo := TFileVersionInfo.Create(nil);
  try
    FileVerInfo.FileName := ParamStr(0);
    FileVerInfo.ReadFileInfo;
    if FileVerInfo.VersionStrings.IndexOfName('FileVersion') >= 0 then
      Result := FileVerInfo.VersionStrings.Values['FileVersion'];
  finally
    FileVerInfo.Free;
  end;
end;

function CompareVersions(const V1, V2: String): Integer;
var
  L1, L2: TStringList;
  I, N1, N2: Integer;
  S1, S2: String;
begin
  S1 := StringReplace(V1, 'v', '', [rfReplaceAll, rfIgnoreCase]);
  S2 := StringReplace(V2, 'v', '', [rfReplaceAll, rfIgnoreCase]);

  L1 := TStringList.Create;
  L2 := TStringList.Create;
  try
    L1.Delimiter := '.';
    L1.StrictDelimiter := True;
    L1.DelimitedText := S1;

    L2.Delimiter := '.';
    L2.StrictDelimiter := True;
    L2.DelimitedText := S2;

    for I := 0 to 3 do
    begin
      N1 := 0;
      N2 := 0;
      if I < L1.Count then
        TryStrToInt(L1[I], N1);
      if I < L2.Count then
        TryStrToInt(L2[I], N2);
      if N1 > N2 then
        Exit(1);
      if N1 < N2 then
        Exit(-1);
    end;
    Result := 0;
  finally
    L1.Free;
    L2.Free;
  end;
end;

function GetHttpString(const AURL: String; out AErrorText: String): String;
var
  HTTP: OleVariant;
  CoInitResult: HRESULT;
begin
  Result := '';
  AErrorText := '';
  CoInitResult := CoInitialize(nil);
  try
    try
      HTTP := CreateOleObject('WinHttp.WinHttpRequest.5.1');
      HTTP.Open('GET', AURL, False);
      HTTP.SetRequestHeader('User-Agent', 'DataSmoother-Updater');
      HTTP.Send;
      Result := HTTP.ResponseText;
    except
      on E: Exception do
        AErrorText := E.Message;
    end;
  finally
    if CoInitResult in [S_OK, S_FALSE] then
      CoUninitialize;
  end;
end;

function DownloadFileNative(const AURL, ADest: String; out AErrorText: String): Boolean;
begin
  AErrorText := '';
  Result := URLDownloadToFile(nil, PChar(AURL), PChar(ADest), 0, nil) = 0;
  if not Result then
    AErrorText := 'Could not download the update archive';
end;

function TryGetLatestReleaseInfo(out ALatestVersion, ADownloadUrl, AErrorText: String): Boolean;
var
  JSONString: String;
  JSONData, AssetsObj: TJSONData;
  I: Integer;
begin
  Result := False;
  ALatestVersion := '';
  ADownloadUrl := '';
  AErrorText := '';

  JSONString := GetHttpString('https://api.github.com/repos/AlexVedun/DataSmoother/releases/latest', AErrorText);
  if AErrorText <> '' then
    Exit;
  if Trim(JSONString) = '' then
  begin
    AErrorText := 'Empty response from the update server';
    Exit;
  end;

  try
    JSONData := GetJSON(JSONString);
  except
    on E: Exception do
    begin
      AErrorText := E.Message;
      Exit;
    end;
  end;

  try
    try
      ALatestVersion := JSONData.FindPath('tag_name').AsString;
      AssetsObj := JSONData.FindPath('assets');
      if (AssetsObj = nil) or (AssetsObj.Count = 0) then
      begin
        AErrorText := 'No zip file was found in the release assets';
        Exit;
      end;

      for I := 0 to AssetsObj.Count - 1 do
      begin
        if Pos('.zip', LowerCase(AssetsObj.Items[I].FindPath('name').AsString)) > 0 then
        begin
          ADownloadUrl := AssetsObj.Items[I].FindPath('browser_download_url').AsString;
          Break;
        end;
      end;

      if ADownloadUrl = '' then
      begin
        AErrorText := 'No zip file was found in the release assets';
        Exit;
      end;

      Result := True;
    except
      on E: Exception do
        AErrorText := E.Message;
    end;
  finally
    JSONData.Free;
  end;
end;

function InstallUpdateFromUrl(const ADownloadUrl: String;
  out ANewExePath, AErrorText: String): Boolean;
var
  AppExe, AppDir, OldExe, ZipFile: String;
  UnZipper: TUnZipper;
begin
  Result := False;
  ANewExePath := '';
  AErrorText := '';

  AppExe := ParamStr(0);
  AppDir := ExtractFilePath(AppExe);
  ZipFile := IncludeTrailingPathDelimiter(AppDir) + 'update.zip';
  OldExe := ChangeFileExt(AppExe, '_old.exe');

  if FileExists(ZipFile) then
    DeleteFile(ZipFile);

  if not DownloadFileNative(ADownloadUrl, ZipFile, AErrorText) then
    Exit;

  if FileExists(OldExe) then
    DeleteFile(OldExe);

  if not RenameFile(AppExe, OldExe) then
  begin
    AErrorText := 'Could not prepare the current version for replacement';
    DeleteFile(ZipFile);
    Exit;
  end;

  UnZipper := TUnZipper.Create;
  try
    UnZipper.FileName := ZipFile;
    UnZipper.OutputPath := AppDir;
    try
      UnZipper.UnZipAllFiles;
    except
      on E: Exception do
      begin
        AErrorText := E.Message;
        RenameFile(OldExe, AppExe);
        DeleteFile(ZipFile);
        Exit;
      end;
    end;
  finally
    UnZipper.Free;
  end;

  if not FileExists(AppExe) then
  begin
    AErrorText := 'The new executable was not found after extraction';
    RenameFile(OldExe, AppExe);
    DeleteFile(ZipFile);
    Exit;
  end;

  DeleteFile(ZipFile);
  ANewExePath := AppExe;
  Result := True;
end;

function ExecuteTaskDialog(const ACaption, ATitle, AMessage, APrimaryButton,
  ASecondaryButton: String): Integer;
var
  Dlg: TTaskDialog;
  Button: TTaskDialogButtonItem;
begin
  Dlg := TTaskDialog.Create(nil);
  try
    Dlg.Caption := ACaption;
    Dlg.Title := ATitle;
    Dlg.Text := AMessage;
    Dlg.MainIcon := tdiInformation;
    Dlg.Flags := [tfAllowDialogCancellation, tfPositionRelativeToWindow];
    Dlg.CommonButtons := [];
    Dlg.Buttons.Clear;

    Button := TTaskDialogButtonItem(Dlg.Buttons.Add);
    Button.Caption := APrimaryButton;
    Button.ModalResult := mrOk;
    Button.Default := True;

    Button := TTaskDialogButtonItem(Dlg.Buttons.Add);
    Button.Caption := ASecondaryButton;
    Button.ModalResult := mrCancel;

    if Dlg.Execute then
      Result := Dlg.ModalResult
    else
      Result := mrCancel;
  finally
    Dlg.Free;
  end;
end;

function ShowUpdateAvailableDialog(const ALatestVersion: String): Integer;
begin
  Result := ExecuteTaskDialog('Program Update', 'Update Available',
    'Version ' + ALatestVersion + ' is available', 'Update', 'Cancel');
end;

function ShowRestartDialog: Integer;
begin
  Result := ExecuteTaskDialog('Program Update', 'Update Ready',
    'The update is ready. Restart the application?', 'OK', 'Cancel');
end;

function LaunchExecutable(const AExePath: String): Boolean;
var
  Proc: TProcess;
begin
  Result := False;
  Proc := TProcess.Create(nil);
  try
    Proc.Executable := AExePath;
    Proc.CurrentDirectory := ExtractFilePath(AExePath);
    Proc.Options := [poNoConsole];
    Proc.Execute;
    Result := True;
  finally
    Proc.Free;
  end;
end;

constructor TUpdateCheckThread.Create(const AOnFinished: TUpdateCheckResultEvent);
begin
  inherited Create(False);
  FreeOnTerminate := True;
  FOnFinished := AOnFinished;
end;

procedure TUpdateCheckThread.DoFinished;
begin
  if Assigned(FOnFinished) then
    FOnFinished(FHasUpdate, FLatestVersion, FDownloadUrl, FErrorText);
end;

procedure TUpdateCheckThread.Execute;
var
  CurrentVersion: String;
begin
  CurrentVersion := GetCurrentVersion;
  if not TryGetLatestReleaseInfo(FLatestVersion, FDownloadUrl, FErrorText) then
  begin
    FHasUpdate := False;
    Synchronize(DoFinished);
    Exit;
  end;

  FHasUpdate := CompareVersions(FLatestVersion, CurrentVersion) > 0;
  if not FHasUpdate then
    FDownloadUrl := '';

  Synchronize(DoFinished);
end;

constructor TUpdateInstallThread.Create(const ADownloadUrl: String;
  const AOnFinished: TUpdateInstallReadyEvent);
begin
  inherited Create(False);
  FreeOnTerminate := True;
  FDownloadUrl := ADownloadUrl;
  FOnFinished := AOnFinished;
end;

procedure TUpdateInstallThread.DoFinished;
begin
  if Assigned(FOnFinished) then
    FOnFinished(FErrorText = '', FErrorText, FNewExePath);
end;

procedure TUpdateInstallThread.PromptRestart;
begin
  if FErrorText <> '' then
    Exit;

  if ShowRestartDialog = mrOk then
  begin
    if LaunchExecutable(FNewExePath) then
      Application.Terminate
    else
      MessageDlg('Program Update', 'Could not launch the updated version.', mtError, [mbOK], 0);
  end;
end;

procedure TUpdateInstallThread.Execute;
begin
  if not InstallUpdateFromUrl(FDownloadUrl, FNewExePath, FErrorText) then
  begin
    Synchronize(DoFinished);
    Exit;
  end;

  Synchronize(DoFinished);
  Synchronize(PromptRestart);
end;

end.

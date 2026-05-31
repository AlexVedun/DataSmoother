unit MainUnit;

{$MODE DELPHI}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, ActnList, Menus,
  ComCtrls, StdActns, ExtCtrls, TAGraph, TAFuncSeries, TASeries, TASources,
  fpSpreadsheetCtrls, fpSpreadsheetGrid, fpsallformats, Grids, StdCtrls,
  PopupNotifier, fpSpreadsheet, fpsTypes, fpsUtils, Generics.Collections,
  SmoothingAlgorithms, Math, UpdaterUnit, fileinfo;

const
  PANEL_SELECTED_RANGE = 0;
  PANEL_OUTPUT_CELL = 1;
  PANEL_UPDATE_STATUS = 2;

  MODE_NONE = 0;
  MODE_MOVING_AVERAGE = 1;
  MODE_SIMPLE_EXPONENTIAL = 2;
  MODE_MEDIAN = 3;
  MODE_LOWESS = 4;
  MODE_SPLINE = 5;

type
  { TMainForm }

  TMainForm = class(TForm, IsSpreadsheetControl)
    FileClose: TAction;
    MenuItem4: TMenuItem;
    MenuItem7: TMenuItem;
    SaveFile: TAction;
    ActionList1: TActionList;
    Label1: TLabel;
    ToolButton4: TToolButton;
    ToolButton5: TToolButton;
    WriteButton: TButton;
    Chart1: TChart;
    GetSelectedDataMenuItem: TMenuItem;
    SmoothedDataSource: TListChartSource;
    OriginalDataSource: TListChartSource;
    Panel1: TPanel;
    MovingAverageRadioButton: TRadioButton;
    ExponentialRadioButton: TRadioButton;
    MedianRadioButton: TRadioButton;
    OriginalData: TLineSeries;
    MovingAverageSpan: TTrackBar;
    ExponentialSpan: TTrackBar;
    MedianSpan: TTrackBar;
    LowessRadioButton: TRadioButton;
    LowessSpan: TTrackBar;
    SplineRadioButton: TRadioButton;
    SplineSpan: TTrackBar;
    WorksheetGridPopupMenu: TPopupMenu;
    SmoothedData: TLineSeries;
    FileExit: TFileExit;
    FileOpen: TFileOpen;
    ImageList1: TImageList;
    MainMenu1: TMainMenu;
    MenuItem1: TMenuItem;
    MenuItem2: TMenuItem;
    MenuItem3: TMenuItem;
    MenuItem5: TMenuItem;
    MenuItem6: TMenuItem;
    PageControl1: TPageControl;
    Separator1: TMenuItem;
    StatusBar: TStatusBar;
    sWorkbookTabControl1: TsWorkbookTabControl;
    WorkbookSource: TsWorkbookSource;
    WorksheetGrid: TsWorksheetGrid;
    TabSheet1: TTabSheet;
    TabSheet2: TTabSheet;
    ToolBar: TToolBar;
    ToolButton1: TToolButton;
    ToolButton2: TToolButton;
    ToolButton3: TToolButton;
    procedure FileCloseExecute(Sender: TObject);
    procedure ExponentialRadioButtonChange(Sender: TObject);
    procedure ExponentialRadioButtonClick(Sender: TObject);
    procedure ExponentialSpanChange(Sender: TObject);
    procedure FileOpenAccept(Sender: TObject);
    procedure GetSelectedDataMenuItemClick(Sender: TObject);
    procedure MedianRadioButtonChange(Sender: TObject);
    procedure MedianRadioButtonClick(Sender: TObject);
    procedure MedianSpanChange(Sender: TObject);
    procedure LowessRadioButtonChange(Sender: TObject);
    procedure LowessRadioButtonClick(Sender: TObject);
    procedure LowessSpanChange(Sender: TObject);
    procedure UpdateMenuItemClick(Sender: TObject);
    procedure SplineRadioButtonChange(Sender: TObject);
    procedure SplineRadioButtonClick(Sender: TObject);
    procedure SplineSpanChange(Sender: TObject);
    procedure FormCreate(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure MovingAverageRadioButtonChange(Sender: TObject);
    procedure MovingAverageRadioButtonClick(Sender: TObject);
    procedure MovingAverageSpanChange(Sender: TObject);
    procedure SaveFileExecute(Sender: TObject);
    procedure WorksheetGridSelection(Sender: TObject; aCol, aRow: Integer);
    procedure WorksheetGridTopLeftChanged(Sender: TObject);
    procedure WriteButtonClick(Sender: TObject);
  private
    FDataColumnX: Integer;
    FDataColumnY: Integer;
    FOutputColumn: Integer;
    FWorkbookDirty: Boolean;
    FIgnoreWorkbookNotifications: Boolean;
    FUpdateAvailable: Boolean;
    FLatestUpdateVersion: String;
    FUpdateDownloadUrl: String;
    procedure CloseCurrentWorkbook;
    procedure ClearSelectionData;
    function SaveCurrentWorkbook: Boolean;
    function ColumnHasNumericData(ASheet: TsWorksheet; ACol: Integer;
      const ASelection: TGridRect): Boolean;
    function ColumnHasAnyContent(ASheet: TsWorksheet; ACol: Integer;
      const ASelection: TGridRect): Boolean;
    procedure HandleUpdateCheckFinished(const AHasUpdate: Boolean;
      const ALatestVersion, ADownloadUrl, AErrorText: String);
    procedure HandleUpdateInstallFinished(const ASuccess: Boolean;
      const AErrorText, ANewExePath: String);
    function PromptOverwriteResults: Boolean;
    function PromptSaveChanges: Boolean;
    procedure StartBackgroundUpdateCheck;
    procedure CheckForUpdateFromMenu;
    procedure StartUpdateInstall(const ADownloadUrl: String);
  public
    FileName: String;
    OriginalDataArray: array of array of Double;
    SmoothingMode: Integer;
    SelectedDataRange: TGridRect;
    SmoothedY: TDoubleArray;
    function GetApplicationVersion: String;
    procedure ListenerNotification(AChangedItems: TsNotificationItems;
      AData: Pointer = nil);
    procedure RemoveWorkbookSource;
    procedure RefreshSelectionState;
    procedure redrawChart();
    procedure updateSmoothedChart();
  end;

var
  MainForm: TMainForm;

implementation

{$R *.lfm}

{ TMainForm }

procedure TMainForm.FormCreate(Sender: TObject);
var
  OldExe: String;
  AppVersion: String;
begin
  OldExe := ChangeFileExt(ParamStr(0), '_old.exe');
  if FileExists(OldExe) then
    DeleteFile(OldExe);

  SelectedDataRange.Left := 0;
  SelectedDataRange.Top := 0;
  SelectedDataRange.Right := 0;
  SelectedDataRange.Bottom := 0;
  OriginalDataArray := nil;
  SmoothedY := nil;
  MovingAverageRadioButton.Checked := True;
  SmoothingMode := MODE_MOVING_AVERAGE;
  AppVersion := GetApplicationVersion;
  if AppVersion <> '' then
    Caption := 'DataSmoother ' + AppVersion
  else
    Caption := 'DataSmoother';
  WriteButton.Enabled := False;
  StatusBar.Panels[PANEL_SELECTED_RANGE].Text := '';
  StatusBar.Panels[PANEL_OUTPUT_CELL].Text := '';
  StatusBar.Panels[PANEL_UPDATE_STATUS].Text := '';
  FUpdateAvailable := False;
  FLatestUpdateVersion := '';
  FUpdateDownloadUrl := '';
  FWorkbookDirty := False;
  FDataColumnX := -1;
  FDataColumnY := -1;
  FOutputColumn := -1;
  WorkbookSource.AddListener(Self);

  StartBackgroundUpdateCheck;
end;

procedure TMainForm.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  if FWorkbookDirty then
    if PromptSaveChanges then
      CanClose := SaveCurrentWorkbook
    else
      CanClose := True
  else
    CanClose := True;
end;

procedure TMainForm.WorksheetGridTopLeftChanged(Sender: TObject);
begin
  MainForm.WorksheetGrid.Invalidate;
end;

procedure TMainForm.WriteButtonClick(Sender: TObject);
var
  Sheet: TsWorksheet;
  row, col, rows, i: Integer;
begin
  if (FDataColumnX < 0) or (FDataColumnY < 0) or (FOutputColumn < 0) then
    Exit;

  Sheet := WorksheetGrid.WorkbookSource.worksheet;
  if (not Sheet.IsEmpty) then begin
    if Length(SmoothedY) <> Length(OriginalDataArray) then
      updateSmoothedChart;
    if Length(SmoothedY) <> Length(OriginalDataArray) then
      Exit;
    if ColumnHasAnyContent(Sheet, FOutputColumn, SelectedDataRange) then
      if not PromptOverwriteResults then
        Exit;
    rows := Length(OriginalDataArray);
    row := SelectedDataRange.Top - 1;
    col := FOutputColumn - 1;
    for i := 0 to rows - 1 do begin
      Sheet.WriteNumber(row, col, SmoothedY[i]);
      inc(row);
    end;
  end;
end;

procedure TMainForm.FileOpenAccept(Sender: TObject);
var
  FileOpenAction: TFileOpen;
begin
  FileOpenAction:=Sender as TFileOpen;
  MainForm.FileName:=FileOpenAction.Dialog.FileName;
  FIgnoreWorkbookNotifications := True;
  try
    MainForm.WorkbookSource.FileName:=MainForm.FileName;
  finally
    FIgnoreWorkbookNotifications := False;
  end;
  FWorkbookDirty := False;
  ClearSelectionData;
end;

function TMainForm.GetApplicationVersion: String;
var
  FileVerInfo: TFileVersionInfo;
begin
  Result := '';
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

procedure TMainForm.ExponentialRadioButtonChange(Sender: TObject);
begin
  ExponentialSpan.Enabled := ExponentialRadioButton.Checked;
end;

procedure TMainForm.FileCloseExecute(Sender: TObject);
begin
  if FileName = '' then
    Exit;

  if FWorkbookDirty and PromptSaveChanges then
    if not SaveCurrentWorkbook then
      Exit;

  CloseCurrentWorkbook;
end;

procedure TMainForm.ExponentialRadioButtonClick(Sender: TObject);
begin
  SmoothingMode := MODE_SIMPLE_EXPONENTIAL;
  updateSmoothedChart;
end;

procedure TMainForm.ExponentialSpanChange(Sender: TObject);
begin
  updateSmoothedChart;
end;

procedure TMainForm.GetSelectedDataMenuItemClick(Sender: TObject);
begin
  RefreshSelectionState;
end;

procedure TMainForm.RefreshSelectionState;
var
  Selection: TGridRect;
  Sheet: TsWorksheet;
  row, col, SelectedRowsAmount: Integer;
  CurrentCol, DataCol1, DataCol2, OutputCol: Integer;
  Cell: PCell;
  SelectionRange: string;
  HintText: string;
begin
  Sheet := WorksheetGrid.WorkbookSource.worksheet;
  if (not Sheet.IsEmpty) then begin
    Selection := WorksheetGrid.Selection;
    SelectedRowsAmount := Selection.Bottom - Selection.Top + 1;
    DataCol1 := -1;
    DataCol2 := -1;
    OutputCol := -1;

    for CurrentCol := Selection.Left to Selection.Right do
    begin
      if ColumnHasNumericData(Sheet, CurrentCol, Selection) then
      begin
        if DataCol1 < 0 then
        begin
          DataCol1 := CurrentCol;
        end;
        if (DataCol1 >= 0) and (CurrentCol > DataCol1) and (DataCol2 < 0) then
        begin
          DataCol2 := CurrentCol;
          OutputCol := CurrentCol + 1;
          Break;
        end;
      end;
    end;

    SelectedDataRange := Selection;
    MainForm.OriginalDataArray := nil;

    if (DataCol1 >= 0) and (DataCol2 >= 0) then
    begin
      FDataColumnX := DataCol1;
      FDataColumnY := DataCol2;

      SetLength(MainForm.OriginalDataArray, SelectedRowsAmount, 2);
      for row := Selection.Top to Selection.Bottom do
      begin
        Cell := Sheet.FindCell(row - 1, FDataColumnX - 1);
        if (Cell <> nil) and (Cell^.ContentType = cctNumber) then
          MainForm.OriginalDataArray[row - Selection.Top, 0] := Cell^.NumberValue;

        Cell := Sheet.FindCell(row - 1, FDataColumnY - 1);
        if (Cell <> nil) and (Cell^.ContentType = cctNumber) then
          MainForm.OriginalDataArray[row - Selection.Top, 1] := Cell^.NumberValue;
      end;
      MainForm.redrawChart;
      MainForm.updateSmoothedChart;
      FOutputColumn := -1;
      MainForm.WriteButton.Enabled := False;

      SelectionRange := GetCellRangeString(Selection.Top - 1, Selection.Left - 1, Selection.Bottom - 1, Selection.Right - 1);
      StatusBar.Panels[PANEL_SELECTED_RANGE].Text := SelectionRange;
      if (OutputCol > 0) and (OutputCol <= Selection.Right) then
      begin
        FOutputColumn := OutputCol;
        MainForm.WriteButton.Enabled := True;
        StatusBar.Panels[PANEL_OUTPUT_CELL].Text := 'Output: ' + GetCellString(Selection.Top - 1, FOutputColumn - 1);
      end
      else
      begin
        StatusBar.Panels[PANEL_OUTPUT_CELL].Text := 'No output column in selection';
      end;
    end
    else
    begin
      ClearSelectionData;
      SelectedDataRange := Selection;
      SelectionRange := GetCellRangeString(Selection.Top - 1, Selection.Left - 1, Selection.Bottom - 1, Selection.Right - 1);
      StatusBar.Panels[PANEL_SELECTED_RANGE].Text := SelectionRange;
      if (DataCol1 < 0) or (DataCol2 < 0) then
        HintText := 'Select 2 data columns'
      else
        HintText := 'No output column in selection';
      StatusBar.Panels[PANEL_OUTPUT_CELL].Text := HintText;
    end;
  end;
end;

procedure TMainForm.WorksheetGridSelection(Sender: TObject; aCol, aRow: Integer);
begin
  RefreshSelectionState;
end;

procedure TMainForm.LowessRadioButtonChange(Sender: TObject);
begin
  LowessSpan.Enabled := LowessRadioButton.Checked;
end;

procedure TMainForm.LowessRadioButtonClick(Sender: TObject);
begin
  SmoothingMode := MODE_LOWESS;
  updateSmoothedChart;
end;

procedure TMainForm.LowessSpanChange(Sender: TObject);
begin
  if not Odd(LowessSpan.Position) then
  begin
    if LowessSpan.Position < LowessSpan.Max then
      LowessSpan.Position := LowessSpan.Position + 1
    else
      LowessSpan.Position := LowessSpan.Position - 1;
  end;
  updateSmoothedChart;
end;

procedure TMainForm.SplineRadioButtonChange(Sender: TObject);
begin
  SplineSpan.Enabled := SplineRadioButton.Checked;
end;

procedure TMainForm.SplineRadioButtonClick(Sender: TObject);
begin
  SmoothingMode := MODE_SPLINE;
  updateSmoothedChart;
end;

procedure TMainForm.SplineSpanChange(Sender: TObject);
begin
  updateSmoothedChart;
end;

procedure TMainForm.MedianRadioButtonChange(Sender: TObject);
begin
  MedianSpan.Enabled := MedianRadioButton.Checked;
end;

procedure TMainForm.MedianRadioButtonClick(Sender: TObject);
begin
  SmoothingMode := MODE_MEDIAN;
  updateSmoothedChart;
end;

procedure TMainForm.MedianSpanChange(Sender: TObject);
begin
  if not Odd(MedianSpan.Position) then
  begin
    if MedianSpan.Position < MedianSpan.Max then
      MedianSpan.Position := MedianSpan.Position + 1
    else
      MedianSpan.Position := MedianSpan.Position - 1;
  end;
  updateSmoothedChart;
end;

procedure TMainForm.MovingAverageRadioButtonChange(Sender: TObject);
begin
  MovingAverageSpan.Enabled := MovingAverageRadioButton.Checked;
end;

procedure TMainForm.MovingAverageRadioButtonClick(Sender: TObject);
begin
  SmoothingMode := MODE_MOVING_AVERAGE;
  updateSmoothedChart;
end;

procedure TMainForm.MovingAverageSpanChange(Sender: TObject);
begin
  if not Odd(MovingAverageSpan.Position) then
  begin
    if MovingAverageSpan.Position < MovingAverageSpan.Max then
      MovingAverageSpan.Position := MovingAverageSpan.Position + 1
    else
      MovingAverageSpan.Position := MovingAverageSpan.Position - 1;
  end;
  updateSmoothedChart;
end;

function TMainForm.SaveCurrentWorkbook: Boolean;
begin
  Result := False;
  if WorkbookSource.FileName = '' then
    Exit;

  FIgnoreWorkbookNotifications := True;
  try
    try
      WorkbookSource.SaveToSpreadsheetFile(WorkbookSource.FileName);
    except
      on E: Exception do
      begin
        MessageDlg('File Save', 'Could not save the file. ' + E.Message, mtError, [mbOK], 0);
        Exit;
      end;
    end;
  finally
    FIgnoreWorkbookNotifications := False;
  end;
  FWorkbookDirty := False;
  Result := True;
end;

procedure TMainForm.SaveFileExecute(Sender: TObject);
begin
  if not SaveCurrentWorkbook then
    Exit;
  ShowMessage('File has been saved successfully');
end;

procedure TMainForm.CloseCurrentWorkbook;
begin
  FileName := '';
  FIgnoreWorkbookNotifications := True;
  try
    WorkbookSource.CreateNewWorkbook;
  finally
    FIgnoreWorkbookNotifications := False;
  end;
  ClearSelectionData;
  FWorkbookDirty := False;
end;

procedure TMainForm.ClearSelectionData;
begin
  FDataColumnX := -1;
  FDataColumnY := -1;
  FOutputColumn := -1;
  OriginalDataArray := nil;
  SmoothedY := nil;
  SelectedDataRange.Left := 0;
  SelectedDataRange.Top := 0;
  SelectedDataRange.Right := 0;
  SelectedDataRange.Bottom := 0;
  redrawChart;
  updateSmoothedChart;
  WriteButton.Enabled := False;
  StatusBar.Panels[PANEL_SELECTED_RANGE].Text := '';
  StatusBar.Panels[PANEL_OUTPUT_CELL].Text := '';
end;

function TMainForm.ColumnHasNumericData(ASheet: TsWorksheet; ACol: Integer;
  const ASelection: TGridRect): Boolean;
var
  Row: Integer;
  Cell: PCell;
begin
  Result := False;
  for Row := ASelection.Top to ASelection.Bottom do
  begin
    Cell := ASheet.FindCell(Row - 1, ACol - 1);
    if (Cell <> nil) and (Cell^.ContentType = cctNumber) then
      Exit(True);
  end;
end;

function TMainForm.ColumnHasAnyContent(ASheet: TsWorksheet; ACol: Integer;
  const ASelection: TGridRect): Boolean;
var
  Row: Integer;
  Cell: PCell;
begin
  Result := False;
  for Row := ASelection.Top to ASelection.Bottom do
  begin
    Cell := ASheet.FindCell(Row - 1, ACol - 1);
    if (Cell <> nil) and (Cell^.ContentType <> cctEmpty) then
      Exit(True);
  end;
end;

function TMainForm.PromptSaveChanges: Boolean;
var
  Dlg: TTaskDialog;
  Btn: TTaskDialogButtonItem;
begin
  Result := False;
  Dlg := TTaskDialog.Create(nil);
  try
    Dlg.Caption := 'File Changed';
    Dlg.Title := 'File Changed';
    Dlg.Text := 'The file was modified. Save it?';
    Dlg.MainIcon := tdiQuestion;
    Dlg.Flags := [tfAllowDialogCancellation];
    Dlg.CommonButtons := [];
    Dlg.Buttons.Clear;

    Btn := TTaskDialogButtonItem(Dlg.Buttons.Add);
    Btn.Caption := 'OK';
    Btn.ModalResult := mrOk;
    Btn.Default := True;

    Btn := TTaskDialogButtonItem(Dlg.Buttons.Add);
    Btn.Caption := 'Cancel';
    Btn.ModalResult := mrCancel;

    Result := Dlg.Execute and (Dlg.ModalResult = mrOk);
  finally
    Dlg.Free;
  end;
end;

function TMainForm.PromptOverwriteResults: Boolean;
var
  Dlg: TTaskDialog;
  Btn: TTaskDialogButtonItem;
begin
  Result := False;
  Dlg := TTaskDialog.Create(nil);
  try
    Dlg.Caption := 'Overwrite Results';
    Dlg.Title := 'Overwrite Results';
    Dlg.Text := 'The results column already contains data. Overwrite it?';
    Dlg.MainIcon := tdiQuestion;
    Dlg.Flags := [tfAllowDialogCancellation];
    Dlg.CommonButtons := [];
    Dlg.Buttons.Clear;

    Btn := TTaskDialogButtonItem(Dlg.Buttons.Add);
    Btn.Caption := 'OK';
    Btn.ModalResult := mrOk;
    Btn.Default := True;

    Btn := TTaskDialogButtonItem(Dlg.Buttons.Add);
    Btn.Caption := 'Cancel';
    Btn.ModalResult := mrCancel;

    Result := Dlg.Execute and (Dlg.ModalResult = mrOk);
  finally
    Dlg.Free;
  end;
end;

procedure TMainForm.ListenerNotification(AChangedItems: TsNotificationItems;
  AData: Pointer);
begin
  if FIgnoreWorkbookNotifications then
    Exit;

  if (AChangedItems * [lniCell, lniRow, lniCol, lniWorksheet] <> []) then
    FWorkbookDirty := True;
end;

procedure TMainForm.RemoveWorkbookSource;
begin
  WorkbookSource.RemoveListener(Self);
end;

procedure TMainForm.StartBackgroundUpdateCheck;
begin
  TUpdateCheckThread.Create(HandleUpdateCheckFinished);
end;

procedure TMainForm.HandleUpdateCheckFinished(const AHasUpdate: Boolean;
  const ALatestVersion, ADownloadUrl, AErrorText: String);
begin
  if AErrorText <> '' then
  begin
    FUpdateAvailable := False;
    FLatestUpdateVersion := '';
    FUpdateDownloadUrl := '';
    StatusBar.Panels[PANEL_UPDATE_STATUS].Text := '';
    Exit;
  end;

  FUpdateAvailable := AHasUpdate;
  FLatestUpdateVersion := ALatestVersion;
  FUpdateDownloadUrl := ADownloadUrl;

  if AHasUpdate then
    StatusBar.Panels[PANEL_UPDATE_STATUS].Text := 'Program update available'
  else
  begin
    FUpdateAvailable := False;
    FLatestUpdateVersion := '';
    FUpdateDownloadUrl := '';
    StatusBar.Panels[PANEL_UPDATE_STATUS].Text := '';
  end;
end;

procedure TMainForm.HandleUpdateInstallFinished(const ASuccess: Boolean;
  const AErrorText, ANewExePath: String);
begin
  if ASuccess then
    StatusBar.Panels[PANEL_UPDATE_STATUS].Text := 'Update ready'
  else
  begin
    StatusBar.Panels[PANEL_UPDATE_STATUS].Text := '';
    if AErrorText <> '' then
      MessageDlg('Program Update', 'Could not install the update. ' + AErrorText, mtError, [mbOK], 0);
  end;
end;

procedure TMainForm.CheckForUpdateFromMenu;
var
  LatestVersion, DownloadUrl, ErrorText: String;
begin
  if FUpdateAvailable and (FLatestUpdateVersion <> '') and (FUpdateDownloadUrl <> '') then
  begin
    if ShowUpdateAvailableDialog(FLatestUpdateVersion) = mrOk then
      StartUpdateInstall(FUpdateDownloadUrl);
    Exit;
  end;

  if not TryGetLatestReleaseInfo(LatestVersion, DownloadUrl, ErrorText) then
  begin
    FUpdateAvailable := False;
    FLatestUpdateVersion := '';
    FUpdateDownloadUrl := '';
    if ErrorText <> '' then
      MessageDlg('Program Update', 'Could not check for updates. ' + ErrorText, mtError, [mbOK], 0);
    Exit;
  end;

  if CompareVersions(LatestVersion, GetApplicationVersion) <= 0 then
  begin
    FUpdateAvailable := False;
    FLatestUpdateVersion := '';
    FUpdateDownloadUrl := '';
    ShowMessage('No update found');
    Exit;
  end;

  FUpdateAvailable := True;
  FLatestUpdateVersion := LatestVersion;
  FUpdateDownloadUrl := DownloadUrl;
  StatusBar.Panels[PANEL_UPDATE_STATUS].Text := 'Program update available';

  if ShowUpdateAvailableDialog(FLatestUpdateVersion) = mrOk then
    StartUpdateInstall(FUpdateDownloadUrl);
end;

procedure TMainForm.StartUpdateInstall(const ADownloadUrl: String);
begin
  StatusBar.Panels[PANEL_UPDATE_STATUS].Text := 'Downloading update...';
  TUpdateInstallThread.Create(ADownloadUrl, HandleUpdateInstallFinished);
end;

procedure TMainForm.UpdateMenuItemClick(Sender: TObject);
begin
  CheckForUpdateFromMenu;
end;

procedure TMainForm.redrawChart();
var
  arraySize, i: Integer;
begin
  arraySize := length(OriginalDataArray);
  OriginalDataSource.BeginUpdate;
  OriginalDataSource.Clear;
  if arraySize > 0 then
  begin
    for i := 0 to arraySize - 1 do
    begin
      OriginalDataSource.Add(OriginalDataArray[i, 0], OriginalDataArray[i, 1]);
    end;
  end;
  OriginalDataSource.EndUpdate;
end;

procedure TMainForm.updateSmoothedChart();
var
  maxRow, row, i, arraySize: Integer;
  X, Y: TDoubleArray;
begin
  X := nil;
  Y := nil;
  SmoothedY := nil;
  arraySize := length(OriginalDataArray);
  SmoothedDataSource.BeginUpdate;
  SmoothedDataSource.Clear;
  if arraySize <= 0 then
  begin
    SmoothedDataSource.EndUpdate;
    Exit;
  end;
  SetLength(X, arraySize);
  SetLength(Y, arraySize);

  for i := 0 to arraySize - 1 do begin
    X[i] := OriginalDataArray[i, 0];
    Y[i] := OriginalDataArray[i, 1];
  end;

  case SmoothingMode of
    MODE_MOVING_AVERAGE: begin
      TSmoother.MovingAverageMethod(Y, SmoothedY, MovingAverageSpan.Position);
    end;
    MODE_SIMPLE_EXPONENTIAL: begin
      TSmoother.SimpleExponentialMethod(Y, SmoothedY, ExponentialSpan.Position / 10);
    end;
    MODE_MEDIAN: begin
      TSmoother.MedianMethod(Y, SmoothedY, MedianSpan.Position);
    end;
    MODE_LOWESS: begin
      TSmoother.LowessMethod(X, Y, SmoothedY, LowessSpan.Position);
    end;
    MODE_SPLINE: begin
      TSmoother.SplineMethod(X, Y, SmoothedY, Math.Power(10.0, (SplineSpan.Position - 50.0) / 10.0));
    end;
  end;
  if (length(SmoothedY) > 0) then begin
    for i := 0 to arraySize - 1 do begin
      SmoothedDataSource.Add(X[i], SmoothedY[i]);
    end;
  end;
  SmoothedDataSource.EndUpdate;
end;

end.

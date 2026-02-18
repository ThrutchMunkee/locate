unit main;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls, ComCtrls,
  Process, LCLIntf, EditBtn, Grids, Menus, Clipbrd;

const
  BUF_SIZE = 2048;

type

  { TfrmMain }

  TfrmMain = class(TForm)
    ebtn_search: TEditButton;
    MenuItem1: TMenuItem;
    MenuItem2: TMenuItem;
    MenuItem3: TMenuItem;
    MenuItem4: TMenuItem;
    MenuItem5: TMenuItem;
    MenuItem6: TMenuItem;
    PopupMenu1: TPopupMenu;
    pop_name: TPopupMenu;
    pop_locn: TPopupMenu;
    ProgressBar1: TProgressBar;
    StatusBar1: TStatusBar;
    sg_result: TStringGrid;
    procedure ebtn_searchButtonClick(Sender: TObject);
    procedure ebtn_searchChange(Sender: TObject);
    procedure FormCreate(Sender: TObject);
    procedure FormResize(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure MenuItem1Click(Sender: TObject);
    procedure MenuItem2Click(Sender: TObject);
    procedure MenuItem3Click(Sender: TObject);
    procedure MenuItem4Click(Sender: TObject);
    procedure MenuItem5Click(Sender: TObject);
    procedure MenuItem6Click(Sender: TObject);
    procedure RunPlocate(SearchTerm: string);
    procedure sg_resultMouseDown(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);

    procedure dbCheck();
    procedure BuildPlocateDatabase;
  private

  public
    timeStart : tDateTime;
    selName, selPath, dbPath : string;
    indexFile, tmpFile : string;
    BytesRead    : longint;
    Buffer       : array[1..BUF_SIZE] of byte;
  end;

var
  frmMain: TfrmMain;

implementation

{$R *.lfm}

{ TfrmMain }

procedure sizeGrid();
var
  iWide, iName : integer ;
begin
  iWide := frmMain.sg_result.width;
  iName := Trunc(((iWide/100)*20) ) ;
  frmMain.sg_result.ColWidths[0] := iName;
  frmMain.sg_result.ColWidths[1] := (iWide - iName);
end;

procedure cleanGrid();
begin
  frmMain.sg_result.BeginUpdate;
    try
      frmMain.sg_result.RowCount := 1;
      frmMain.StatusBar1.SimpleText := '';
      sizeGrid();
    finally
      frmMain.sg_result.EndUpdate;
    end;
end;

procedure TfrmMain.RunPlocate(SearchTerm: string);
var
  AProcess: TProcess;
  OutList: TStringList;
  OutputStream : TMemoryStream ;
  i, rowid: Integer;
  sName, sLocn :string;
  StartTick: QWord;
begin
  if SearchTerm = '' then Exit;
  // 1. Clear the UI first so we start fresh
  StartTick := GetTickCount64;
  cleanGrid();
  rowid := 1;
  i := 0;
  OutList := TStringList.Create;
  AProcess := TProcess.Create(nil);
  try
    AProcess.Executable := '/usr/bin/plocate';
    AProcess.Options := [poUsePipes];
    AProcess.Parameters.Add('-d');
    AProcess.Parameters.Add(dbPath + 'plocate_local.db');
    AProcess.Parameters.Add('-i');
    AProcess.Parameters.Add('-b');
    AProcess.Parameters.Add(SearchTerm);
    AProcess.Execute;
    OutputStream := TMemoryStream.Create;
    repeat
      BytesRead := AProcess.Output.Read(Buffer, BUF_SIZE);
      OutputStream.Write(Buffer, BytesRead)
    until BytesRead = 0;  // Stop if no more data is available

    OutputStream.Position := 0; // Required to make sure all data is copied from the start
    OutList.LoadFromStream(OutputStream);
    OutputStream.free;
    // 3. Safety Check: Only loop if we actually got lines
    if OutList.Count > 0 then
    begin
      try
        for i := 0 to OutList.Count - 1 do
        begin
          if Trim(OutList[i]) = '' then Continue;
          sName := ExtractFileName(OutList[i]);
          sLocn := ExtractFilePath(OutList[i]);
            sg_result.InsertRowWithValues(rowid,[sName, sLocn]);
            inc(rowid);
        end;
       finally
        // showmessage('all domne');
      end;
    end;

    StatusBar1.SimpleText := Format('Found %d items in %d ms', [i, GetTickCount64 - StartTick]);

  finally
    // 4. Always free in reverse order of creation
    AProcess.Free;
    OutList.Free;
  end;
end;

procedure TfrmMain.sg_resultMouseDown(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
var
  acol, arow : integer;
begin
  sg_result.PopupMenu := nil;
  if sg_result.RowCount >2 then
  begin
    sg_result.MouseToCell(X, Y, ACol, ARow);
    selName := sg_result.Cells[0, aRow];
    selPath := sg_result.Cells[1, aRow];
    if ACol >= 0 then
      sg_result.PopupMenu := pop_name;
    if ACol >= 1 then
      sg_result.PopupMenu := pop_locn;
  end;
end;


procedure TfrmMain.ebtn_searchChange(Sender: TObject);
begin
  ebtn_search.Button.enabled := (ebtn_search.text <> '');
  if ebtn_search.text = '' then
    cleanGrid();

end;

procedure TfrmMain.FormCreate(Sender: TObject);
begin
  dbPath := ExtractFilePath(Application.ExeName) + 'database/';
  indexFile := dbPath + 'plocate_local.db';
  tmpFile := dbPath + 'plocate_input.txt';
end;

procedure TfrmMain.FormResize(Sender: TObject);
begin
  sizeGrid();
end;

procedure TfrmMain.BuildPlocateDatabase;
var
  aProcess: TProcess;
  ProgressCounter: Integer;
begin
  if not FileExists(tmpFile) then Exit;
  ProgressBar1.Visible := True;
  ProgressBar1.Position := 0;
  ProgressCounter := 0;

  aProcess := TProcess.Create(nil);
  try
    aProcess.Executable := 'plocate-build';
    aProcess.Options := [poUsePipes, poNoConsole, poStderrToOutPut];

    // tell plocate-build to use plain file input
    aProcess.Parameters.Add('-p');
    aProcess.Parameters.Add(tmpFile);    // input file
    aProcess.Parameters.Add(indexFile);  // output database

    aProcess.Execute;

    // simple pulsing progress while running
    while aProcess.Running do
    begin
      Sleep(50);
      ProgressCounter := ProgressCounter + 1;
      ProgressBar1.Position := (ProgressCounter) mod ProgressBar1.Max;
      Application.ProcessMessages; // keep GUI responsive
    end;

  finally
    aProcess.Free;
    ProgressBar1.Position := ProgressBar1.Max;
    ProgressBar1.Visible := False;
  end;

  StatusBar1.SimpleText := 'Database created: ' + indexFile;
end;


procedure TfrmMain.dbCheck();
var
  aProcess : TProcess;
  OutList : TStringList;
  OutputFile: TFileStream;
  TotalRead : integer;
  ProgressCounter: Integer;
begin

  if not(FileExists(indexFile)) then
   try
     OutList := TStringList.Create;
     if not DirectoryExists(dbPath)
       then
         ForceDirectories(dbPath);
     ProgressBar1.Visible := True;
     ProgressBar1.Position := 0;
     ProgressCounter := 0;
     TotalRead := 0;
     OutputFile := TFileStream.Create(tmpFile, fmCreate);
     aProcess := TProcess.Create(nil);
     aProcess.Executable := '/usr/bin/find';
     AProcess.Options := [poUsePipes, poNoConsole, poStderrToOutPut];
     AProcess.parameters.Add('/');
     aProcess.Parameters.Add('-type');
     aProcess.Parameters.Add('f');
     aProcess.Parameters.Add('-print');
     AProcess.Execute;

     repeat
       BytesRead := aProcess.Output.Read(Buffer, BUF_SIZE);
       if BytesRead > 0 then
       begin
         OutputFile.Write(Buffer, BytesRead);

         // simple pulsing progress bar
         ProgressCounter := ProgressCounter + 1;
         if ProgressCounter mod 10 = 0 then
         begin
           ProgressBar1.Position := (ProgressBar1.Position + 1) mod ProgressBar1.Max;
           Application.ProcessMessages;
         end;
       end;
      until BytesRead = 0; // Stop if no more data is available
   finally
     AProcess.Free;
     OutputFile.Free;
     ProgressBar1.Visible := False;
   end;
  BuildPlocateDatabase;
end;

procedure TfrmMain.FormShow(Sender: TObject);
begin
  cleanGrid();
  ebtn_search.clear;
  ebtn_search.setfocus;
  statusbar1.SimpleText := FormatDateTime('dd/mm/yyyy hh:mm:ss', FileDateToDateTime(FileAge(indexFile) )) +'  '+indexFile;
end;

procedure TfrmMain.MenuItem1Click(Sender: TObject);
begin
  Clipboard.AsText := selPath;
end;

procedure TfrmMain.MenuItem4Click(Sender: TObject);
begin
  Clipboard.AsText := selName;
end;

procedure TfrmMain.MenuItem5Click(Sender: TObject);
begin
  ebtn_search.Clear;
  ebtn_search.text := selName;
  RunPlocate(ebtn_search.Text);
end;

procedure TfrmMain.MenuItem6Click(Sender: TObject);
begin
  dbCheck();
end;

procedure TfrmMain.MenuItem2Click(Sender: TObject);
var
  AProcess: TProcess;
begin
  AProcess := TProcess.Create(nil);
  try
    AProcess.Executable := '/usr/bin/x-terminal-emulator';
    AProcess.CurrentDirectory:=selPath;
    AProcess.Execute;
  finally
    AProcess.Free;
  end;
end;

procedure TfrmMain.MenuItem3Click(Sender: TObject);
begin
  if DirectoryExists(selPath) then
      OpenDocument(selPath)
    else
      ShowMessage('Directory does not exist: ' + selPath);
end;

procedure TfrmMain.ebtn_searchButtonClick(Sender: TObject);
begin
  RunPlocate(ebtn_search.Text);
end;

end.


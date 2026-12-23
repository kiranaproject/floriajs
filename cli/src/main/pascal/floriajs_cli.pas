{ ************************************************************************** }
{                                                                          }
{   Floria JS — Standalone CLI and Interactive REPL                        }
{                                                                          }
{   Pure JavaScript runtime host using the embedded floriajs library,      }
{   with relative ES/JSON module loading, Promise/timer draining,          }
{   disassembly output, and interactive evaluation.                        }
{                                                                          }
{   Copyright (c) 2026 Dio Affriza                                         }
{   SPDX-License-Identifier: MPL-2.0                                       }
{                                                                          }
{ ************************************************************************** }

program floriajs_cli;

uses
  SysUtils, Classes, StrUtils, floriajs, floria.js.types, floria.js.core, floria.js.compiler;

type
  TCliOptions = record
    ShowHelp: Boolean;
    ShowVersion: Boolean;
    ForceModule: Boolean;
    Strict: Boolean;
    Disasm: Boolean;
    HasEval: Boolean;
    EvalCode: string;
    ReadStdin: Boolean;
    FileName: string;
  end;

  { Resolves relative ES module and JSON imports from the filesystem. }
  TCliModuleLoader = class
  public
    function Load(const ASpecifier, AReferrer: string;
      out ASource, AResolvedName: string): Boolean;
  end;

function TCliModuleLoader.Load(const ASpecifier, AReferrer: string;
  out ASource, AResolvedName: string): Boolean;
var
  baseDir, candidate, ext: string;
begin
  ASource := '';
  AResolvedName := '';

  if not (StartsStr('./', ASpecifier) or StartsStr('../', ASpecifier)) then
    Exit(False);

  baseDir := '';
  if (AReferrer <> '') and (AReferrer <> '<eval>') and (AReferrer <> '-') then
    baseDir := ExtractFileDir(AReferrer);
  if baseDir = '' then
    baseDir := GetCurrentDir();

  candidate := ExpandFileName(IncludeTrailingPathDelimiter(baseDir) + ASpecifier);
  if DirectoryExists(candidate) or (not FileExists(candidate)) then
  begin
    if FileExists(candidate + '.js') and (not DirectoryExists(candidate + '.js')) then
      candidate := candidate + '.js'
    else if FileExists(candidate + '.mjs') and (not DirectoryExists(candidate + '.mjs')) then
      candidate := candidate + '.mjs'
    else if FileExists(candidate + '.json') and (not DirectoryExists(candidate + '.json')) then
      candidate := candidate + '.json'
    else
      Exit(False);
  end;

  ext := LowerCase(ExtractFileExt(candidate));
  if ext = '.json' then
    ASource := 'export default ' + ReadFile(candidate) + ';'
  else
    ASource := ReadFile(candidate);

  AResolvedName := candidate;
  Result := True;
end;

procedure PrintUsage();
begin
  WriteLn('Usage: floriajs [options] [file.js | file.mjs | -]');
  WriteLn();
  WriteLn('Options:');
  WriteLn('  -e, --eval <code>   Evaluate inline JavaScript');
  WriteLn('  --module            Evaluate input as an ES module (automatic for .mjs)');
  WriteLn('  --strict            Prepend "use strict" directive in script mode');
  WriteLn('  --disasm            Compile script and print bytecode disassembly');
  WriteLn('  -v, --version       Print floriajs version');
  WriteLn('  -h, --help          Print this help message');
  WriteLn();
  WriteLn('Without a file, -e, or -, starts an interactive REPL.');
end;

procedure ParseCliArgs(out AOpts: TCliOptions; out AError: string);
var
  i: Int32;
  arg: string;
begin
  AOpts.ShowHelp := False;
  AOpts.ShowVersion := False;
  AOpts.ForceModule := False;
  AOpts.Strict := False;
  AOpts.Disasm := False;
  AOpts.HasEval := False;
  AOpts.EvalCode := '';
  AOpts.ReadStdin := False;
  AOpts.FileName := '';
  AError := '';

  i := 1;
  while i <= ParamCount() do
  begin
    arg := ParamStr(i);
    if (arg = '-h') or (arg = '--help') then
    begin
      AOpts.ShowHelp := True;
      Exit;
    end
    else if (arg = '-v') or (arg = '--version') then
    begin
      AOpts.ShowVersion := True;
      Exit;
    end
    else if arg = '--module' then
      AOpts.ForceModule := True
    else if arg = '--strict' then
      AOpts.Strict := True
    else if arg = '--disasm' then
      AOpts.Disasm := True
    else if (arg = '-e') or (arg = '--eval') then
    begin
      if i >= ParamCount() then
      begin
        AError := 'Missing code argument for ' + arg;
        Exit;
      end;
      if AOpts.HasEval or AOpts.ReadStdin or (AOpts.FileName <> '') then
      begin
        AError := 'Only one input source (-e, -, or file) may be specified';
        Exit;
      end;
      Inc(i);
      AOpts.HasEval := True;
      AOpts.EvalCode := ParamStr(i);
    end
    else if arg = '-' then
    begin
      if AOpts.HasEval or AOpts.ReadStdin or (AOpts.FileName <> '') then
      begin
        AError := 'Only one input source (-e, -, or file) may be specified';
        Exit;
      end;
      AOpts.ReadStdin := True;
    end
    else if StartsStr('-', arg) then
    begin
      AError := 'Unknown option: ' + arg;
      Exit;
    end
    else
    begin
      if AOpts.HasEval or AOpts.ReadStdin or (AOpts.FileName <> '') then
      begin
        AError := 'Unexpected extra argument: ' + arg;
        Exit;
      end;
      AOpts.FileName := arg;
    end;
    Inc(i);
  end;

  if AOpts.Disasm and (not AOpts.HasEval) and (not AOpts.ReadStdin) and
     (AOpts.FileName = '') then
    AError := '--disasm requires an input file, -e, or -';
end;

function ReadAllStdin(): string;
var
  sb: TStringBuilder;
  line: string;
  first: Boolean;
begin
  sb := TStringBuilder.Create();
  try
    first := True;
    while ReadLn(line) do
    begin
      if not first then
        sb.Append(LineEnding);
      sb.Append(line);
      first := False;
    end;
    Result := sb.ToString();
  finally
    sb := nil;
  end;
end;

procedure FlushOutput(ACtx: TFloriaJSContext);
var
  i: Int32;
begin
  if ACtx = nil then
    Exit;
  for i := 0 to ACtx.Output.Count - 1 do
    WriteLn(ACtx.Output[i]);
  ACtx.Output.Clear();
end;

procedure DrainAsyncWork(ACtx: TFloriaJSContext);
var
  delay: Int32;
begin
  if ACtx = nil then
    Exit;
  ACtx.DrainPromiseJobs();
  FlushOutput(ACtx);
  while ACtx.HasPendingWork() do
  begin
    delay := ACtx.NextTimerDelayMS();
    if delay > 0 then
      Sleep(delay);
    ACtx.PumpTimers();
    ACtx.DrainPromiseJobs();
    FlushOutput(ACtx);
  end;
end;

procedure ReportDiagnosticError(const ADiag: TFloriaJSDiagnosticResult);
var
  loc, msg: string;
begin
  loc := '';
  if ADiag.SourceName <> '' then
  begin
    if ADiag.Line > 0 then
      loc := ADiag.SourceName + ':' + IntToStr(ADiag.Line) + ':' +
             IntToStr(ADiag.Column)
    else
      loc := ADiag.SourceName;
  end;

  if (ADiag.ErrorName <> '') and (ADiag.Message <> '') then
    msg := ADiag.ErrorName + ': ' + ADiag.Message
  else
  begin
    msg := ADiag.Result.ErrorMessage;
    if (msg = '') and (ADiag.Message <> '') then
      msg := ADiag.Message;
  end;

  if loc <> '' then
    WriteLn(StdErr, loc + ': ' + msg)
  else
    WriteLn(StdErr, msg);
end;

function RunDisassembly(ACtx: TFloriaJSContext;
  const ASource, ASourceName: string): Int32;
var
  compiled: TFloriaJSCompiledScript;
begin
  try
    compiled := ACtx.CompileScript(ASource, ASourceName);
    try
      Write(compiled.Disassemble());
      Result := 0;
    finally
      compiled := nil;
    end;
  except
    on E: EFloriaJSParseError do
    begin
      if E.Line > 0 then
        WriteLn(StdErr, ASourceName, ':', E.Line, ':', E.Column, ': SyntaxError: ', E.Message)
      else
        WriteLn(StdErr, ASourceName, ': SyntaxError: ', E.Message);
      Result := 1;
    end;
    on E: EFloriaJSCompileError do
    begin
      WriteLn(StdErr, ASourceName, ': SyntaxError: ', E.Message);
      Result := 1;
    end;
    on E: Exception do
    begin
      WriteLn(StdErr, ASourceName, ': ', E.Message);
      Result := 1;
    end;
  end;
end;

function RunSource(ACtx: TFloriaJSContext; const ASource, ASourceName: string;
  AIsModule, AStrict, ADisasm: Boolean): Int32;
var
  src: string;
  diag: TFloriaJSDiagnosticResult;
begin
  src := ASource;
  if AStrict and (not AIsModule) then
    src := '''use strict'';' + LineEnding + src;

  if ADisasm then
    Exit(RunDisassembly(ACtx, src, ASourceName));

  if AIsModule then
    diag := ACtx.EvaluateModuleDetailed(ASourceName, src)
  else
    diag := ACtx.EvaluateDetailed(src, ASourceName);

  FlushOutput(ACtx);
  if not diag.Result.Success then
  begin
    ReportDiagnosticError(diag);
    Exit(1);
  end;

  DrainAsyncWork(ACtx);
  Result := 0;
end;

procedure RunRepl(ACtx: TFloriaJSContext; ALoader: TCliModuleLoader;
  AStrict: Boolean);
var
  line, trimmed, src: string;
  diag: TFloriaJSDiagnosticResult;
begin
  WriteLn('floriajs ', FLORIA_JS_VERSION_STRING,
    ' (type .help for commands, .exit to quit)');
  while True do
  begin
    Write('> ');
    if not ReadLn(line) then
    begin
      WriteLn();
      Break;
    end;
    trimmed := Trim(line);
    if trimmed = '' then
      Continue;

    if trimmed = '.exit' then
      Break
    else if trimmed = '.help' then
    begin
      WriteLn('.help   Show REPL commands');
      WriteLn('.clear  Reset the execution context');
      WriteLn('.exit   Exit the REPL');
      Continue;
    end
    else if trimmed = '.clear' then
    begin
      ACtx.Reset();
      ACtx.SetModuleLoader(TFloriaJSModuleLoader(@ALoader.Load));
      WriteLn('Context cleared.');
      Continue;
    end
    else if StartsStr('.', trimmed) then
    begin
      WriteLn(StdErr, 'Unknown REPL command: ', trimmed);
      Continue;
    end;

    src := trimmed;
    if AStrict then
      src := '''use strict'';' + LineEnding + src;

    diag := ACtx.EvaluateDetailed(src, '<repl>');
    FlushOutput(ACtx);
    if diag.Result.Success then
    begin
      DrainAsyncWork(ACtx);
      if diag.Result.ResultType <> fjstUndefined then
        WriteLn(diag.Result.StringValue);
    end
    else
      ReportDiagnosticError(diag);
  end;
end;

var
  opts: TCliOptions;
  parseErr, src, srcName: string;
  isModule: Boolean;
  engine: TFloriaJSEngine;
  ctx: TFloriaJSContext;
  loader: TCliModuleLoader;
  exitCode: Int32;
begin
  ParseCliArgs(opts, parseErr);
  if parseErr <> '' then
  begin
    WriteLn(StdErr, 'Error: ', parseErr);
    Halt(2);
  end;

  if opts.ShowHelp then
  begin
    PrintUsage();
    Halt(0);
  end;

  if opts.ShowVersion then
  begin
    WriteLn('floriajs ', FLORIA_JS_VERSION_STRING);
    Halt(0);
  end;

  exitCode := 0;
  engine := TFloriaJSEngine.Create();
  loader := TCliModuleLoader.Create();
  try
    ctx := engine.DefaultContext;
    ctx.SetModuleLoader(TFloriaJSModuleLoader(@loader.Load));

    if opts.HasEval then
    begin
      exitCode := RunSource(ctx, opts.EvalCode, '<eval>',
        opts.ForceModule, opts.Strict, opts.Disasm);
    end
    else if opts.ReadStdin then
    begin
      src := ReadAllStdin();
      exitCode := RunSource(ctx, src, '-',
        opts.ForceModule, opts.Strict, opts.Disasm);
    end
    else if opts.FileName <> '' then
    begin
      srcName := ExpandFileName(opts.FileName);
      if DirectoryExists(srcName) then
      begin
        WriteLn(StdErr, 'Cannot read ', opts.FileName, ': Is a directory');
        Halt(1);
      end;
      if not FileExists(srcName) then
      begin
        WriteLn(StdErr, 'File not found: ', opts.FileName);
        Halt(1);
      end;
      src := ReadFile(srcName);
      isModule := opts.ForceModule or (LowerCase(ExtractFileExt(srcName)) = '.mjs');
      exitCode := RunSource(ctx, src, srcName,
        isModule, opts.Strict, opts.Disasm);
    end
    else
      RunRepl(ctx, loader, opts.Strict);
  finally
    loader := nil;
    engine := nil;
  end;

  if exitCode <> 0 then
    Halt(exitCode);
end.

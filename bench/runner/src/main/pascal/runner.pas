{ ************************************************************************** }
{                                                                          }
{   Floria JS — File Benchmark Runner                                      }
{                                                                          }
{   Loads each workload from a .js file, runs it, and reports the time.    }
{                                                                          }
{   Usage:  runner <workload.js> [workload.js ...]                          }
{           runner --dir <directory>                                        }
{                                                                          }
{   Output is one tab-separated line per workload:                         }
{     name <TAB> runs <TAB> total_us <TAB> per_run_us <TAB> result          }
{                                                                          }
{   Copyright (c) 2026 Dio Affriza                                         }
{   SPDX-License-Identifier: MPL-2.0                                       }
{                                                                          }
{ ************************************************************************** }

program runner;

uses
  SysUtils, Classes, Math, DateUtils, Generics.Collections, IO.Files, floriajs;

const
  RUNS = 41;

type
  TWorkload = record
    Name: string;
    Source: string;
  end;
  TWorkloads = array of TWorkload;

function NowMicros(): Int64;
begin
  Result := InstantNow().Nanoseconds div 1000;
end;

procedure AddFile(var AList: TWorkloads; const APath: string);
var
  n: Int32;
begin
  n := Length(AList);
  SetLength(AList, n + 1);
  AList[n].Name := ChangeFileExt(ExtractFileName(APath), '');
  AList[n].Source := ReadFile(APath);
end;

procedure CollectFiles(const ADir: string; var AList: TWorkloads);
var
  found: TList<string>;
  i: Int32;
begin
  found := FindFiles(ADir, '*.js');
  try
    for i := 0 to found.Count - 1 do
      AddFile(AList, found[i]);
  finally
    found := nil;
  end;
end;

function TimeOnce(const ASource: string; out AResult: string; out AOk: Boolean): Int64;
var
  engine: TFloriaJSEngine;
  res: TFloriaJSResult;
  start: Int64;
begin
  engine := TFloriaJSEngine.Create();
  try
    start := NowMicros();
    res := engine.Execute(ASource);
    Result := NowMicros() - start;
    AOk := res.Success;
    if res.Success then
      AResult := res.StringValue
    else
      AResult := 'ERROR: ' + res.ErrorMessage;
  finally
    engine := nil;
  end;
end;

var
  workloads: TWorkloads;
  i, k, n: Int32;
  best, elapsed, total: Int64;
  resultText: string;
  ok: Boolean;
  args: TStringList;
begin
  args := TStringList.Create();
  try
    for n := 1 to ParamCount() do
      args.Add(ParamStr(n));

    if args.Count = 0 then
    begin
      WriteLn(StdErr, 'usage: runner <workload.js> ... | --dir <directory>');
      Halt(2);
    end;

    if (args.Count = 2) and (args[0] = '--dir') then
      CollectFiles(args[1], workloads)
    else
      for n := 0 to args.Count - 1 do
        AddFile(workloads, args[n]);

    if Length(workloads) = 0 then
    begin
      WriteLn(StdErr, 'no workloads found');
      Halt(2);
    end;

    WriteLn('name', #9, 'runs', #9, 'total_us', #9, 'per_run_us', #9, 'result');

    for i := 0 to High(workloads) do
    begin
      TimeOnce(workloads[i].Source, resultText, ok);

      best := High(Int64);
      total := 0;
      for k := 1 to RUNS do
      begin
        elapsed := TimeOnce(workloads[i].Source, resultText, ok);
        total := total + elapsed;
        if elapsed < best then
          best := elapsed;
      end;

      WriteLn(workloads[i].Name, #9, RUNS, #9, total, #9, best, #9, resultText);
    end;
  finally
    args := nil;
  end;
end.

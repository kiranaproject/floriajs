{ ************************************************************************** }
{                                                                          }
{   Floria JS — Benchmark Runner                                           }
{                                                                          }
{   Runs a named workload, repeats it, and reports the distribution of the  }
{   per-run times.                                                         }
{                                                                          }
{   Copyright (c) 2026 Dio Affriza                                         }
{   SPDX-License-Identifier: MPL-2.0                                       }
{                                                                          }
{ ************************************************************************** }

unit floria.bench.runner;

interface

uses
  Classes, SysUtils, StrUtils, floria.bench.clock, floria.bench.stats;

type
  { One unit of work. APayload is whatever the caller passed to Run. }
  TBenchProc = procedure(APayload: Pointer);

  TBenchRunner = class
  private
    FSamples: Int32;
    FTargetMicros: Int64;
    FMaxIterations: Int32;
    FResults: array of TBenchSummary;
    FVerbose: Boolean;
  public
    constructor Create();

    { Runs AProc repeatedly and records the summary.

      AName is the label in the report. APayload is handed to AProc unchanged.
      The iteration count is calibrated first, so the caller never has to guess
      a count that is large enough to be meaningful. }
    procedure Run(const AName: string; AProc: TBenchProc;
      APayload: Pointer = nil; AOpsPerRun: Int32 = 1);

    { Prints every recorded result as a table, plus a total. }
    procedure Report(const ATitle: string);

    { Writes the results as tab-separated lines, for comparing two runs. }
    procedure SaveToFile(const AFileName: string);

    { How many timed runs to take. More samples stabilise the median. }
    property SampleCount: Int32 read FSamples write FSamples;
    property TargetMicros: Int64 read FTargetMicros write FTargetMicros;
    property MaxIterations: Int32 read FMaxIterations write FMaxIterations;
    property Verbose: Boolean read FVerbose write FVerbose;
  end;

implementation

const
  { A timed run must exceed this so that a 1 us clock tick is not the signal. }
  MIN_TARGET_MICROS = 20000;

constructor TBenchRunner.Create();
begin
  inherited Create();
  { Samples must be numerous enough that the median is stable: at 15 the
    call benchmarks moved by 30% between runs, which makes the baseline
    useless for detecting anything smaller than a large regression. }
  FSamples := 31;
  FTargetMicros := 50000;
  FMaxIterations := 100000000;
  FVerbose := True;
end;

procedure TBenchRunner.Run(const AName: string; AProc: TBenchProc;
  APayload: Pointer; AOpsPerRun: Int32);
var
  iterations, i, j: Int32;
  start: Int64;
  elapsed: Int64;
  samples: TInt64Array;
  summary: TBenchSummary;
begin
  if AProc = nil then Exit;

  iterations := 1;
  while True do
  begin
    start := BenchNowMicros();
    for i := 1 to iterations do
      AProc(APayload);
    elapsed := BenchElapsedMicros(start);

    if (elapsed >= FTargetMicros) or (iterations >= FMaxIterations) then
      Break;

    if elapsed = 0 then
      iterations := iterations * 8
    else
    begin
      if elapsed < 1 then elapsed := 1;
      i := Int32((Int64(iterations) * FTargetMicros) div elapsed);
      if i < iterations * 2 then
        i := iterations * 2;
      if i > iterations * 16 then
        i := iterations * 16;
      iterations := i;
    end;
    if iterations > FMaxIterations then
      iterations := FMaxIterations;
  end;

  i := 1;
  while (i * 2 <= iterations) and (i * 2 <= FMaxIterations) do
    i := i * 2;
  iterations := i;

  { One warm-up pass so the calibration itself does not pollute the samples. }
  for i := 1 to iterations do
    AProc(APayload);

  SetLength(samples, FSamples);
  for i := 0 to FSamples - 1 do
  begin
    start := BenchNowMicros();
    for j := 1 to iterations do
      AProc(APayload);
    samples[i] := BenchElapsedMicros(start);
  end;

  summary := Summarise(AName, samples, iterations, AOpsPerRun);
  if FVerbose and (summary.Median < 2.0) then
    WriteLn(Format('  note: "%s" is at the clock resolution (%d us); treat its ' +
      'per-op figure as an upper bound', [AName, BENCH_CLOCK_TICK_MICROS]));

  SetLength(FResults, Length(FResults) + 1);
  FResults[High(FResults)] := summary;

  if FVerbose then
    WriteLn(FormatSummary(summary));
end;

procedure TBenchRunner.Report(const ATitle: string);
var
  i: Int32;
  total: Int64;
begin
  WriteLn();
  WriteLn(ATitle);
  WriteLn(DupeString('=', Length(ATitle)));
  WriteLn(SummaryHeader());
  total := 0;
  for i := 0 to High(FResults) do
  begin
    WriteLn(FormatSummary(FResults[i]));
    total := total + FResults[i].TotalMicros;
  end;
  WriteLn(DupeString('-', Length(SummaryHeader())));
  WriteLn(Format('%-30s %8s %11s %11s %11s %13s',
    ['total wall', '', FloatToStrF(total / 1000.0, ffFixed, 15, 0) + ' ms', '', '', '']));
end;

procedure TBenchRunner.SaveToFile(const AFileName: string);
var
  sl: TStringList;
  i: Int32;
begin
  sl := TStringList.Create();
  try
    sl.Add('benchmark' + #9 + 'batch' + #9 + 'sample_ms' + #9 + 'p95_ms' + #9 +
      'us_per_op' + #9 + 'ops_per_run');
    for i := 0 to High(FResults) do
      sl.Add(FResults[i].Name + #9 + IntToStr(FResults[i].Iterations) + #9 +
        FloatToStrF(FResults[i].Median / 1000.0, ffFixed, 15, 3) + #9 +
        FloatToStrF(FResults[i].P95 / 1000.0, ffFixed, 15, 3) + #9 +
        FloatToStrF(MicrosPerOp(FResults[i]), ffFixed, 15, 4) + #9 +
        IntToStr(FResults[i].OpsPerRun));
    sl.SaveToFile(AFileName);
  finally
    sl := nil;
  end;
end;

end.

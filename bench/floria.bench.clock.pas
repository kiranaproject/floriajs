{ ************************************************************************** }
{                                                                          }
{   Floria JS — Benchmark Clock                                            }
{                                                                          }
{   A monotonic microsecond clock for the benchmark suite. Wall-clock time  }
{   is unsuitable because it can jump; InstantNow() uses the monotonic     }
{   system clock.                                                          }
{                                                                          }
{   Copyright (c) 2026 Dio Affriza                                         }
{   SPDX-License-Identifier: MPL-2.0                                       }
{                                                                          }
{ ************************************************************************** }

unit floria.bench.clock;

interface

const
  { The smallest interval this clock can distinguish, in microseconds. A batch
    whose measured time is below this cannot be timed meaningfully. }
  BENCH_CLOCK_TICK_MICROS = 2;

{ Microseconds from an arbitrary fixed point. Only differences are meaningful. }
function BenchNowMicros(): Int64;

{ Microseconds elapsed since AStart. }
function BenchElapsedMicros(AStart: Int64): Int64;

implementation

uses
  DateUtils;

function BenchNowMicros(): Int64;
begin
  Result := InstantNow().Nanoseconds div 1000;
end;

function BenchElapsedMicros(AStart: Int64): Int64;
begin
  Result := BenchNowMicros() - AStart;
end;

end.

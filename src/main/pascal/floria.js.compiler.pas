{ ************************************************************************** }
{                                                                          }
{   Floria JS (floriajs) — Bytecode Compiler                               }
{                                                                          }
{   Compiles Abstract Syntax Tree (AST) programs, statements, and          }
{   expressions into flat bytecode chunks for the VM execution engine.     }
{                                                                          }
{   Copyright (c) 2026 Dio Affriza                                         }
{   SPDX-License-Identifier: MPL-2.0                                       }
{                                                                          }
{ ************************************************************************** }

unit floria.js.compiler;


interface

uses
  Classes, SysUtils, Math, floria.js.types, floria.js.number, floria.js.lexer,
  floria.js.ast, floria.js.value, floria.js.bytecode;

type
  { Typed early error raised while translating an otherwise parsed program. }
  EFloriaJSCompileError = class(Exception);

  { Loop and Label Jump Tracking Context }
  TFloriaJSLoopContext = record
    LabelName: string;
    ContinueTarget: Int32;
    BreakJumps: array of Int32;
    ContinueJumps: array of Int32;
    IsLoop: Boolean;
    TryDepth: Int32;
    EnvDepth: Int32;
  end;

  TFloriaJSPrivateScope = record
    Name: string;
    Brand: string;
  end;

  { Bytecode Compiler }
  TFloriaJSCompiler = class
  private
    FBytecode: TFloriaJSBytecode;
    FIsTopLevel: Boolean;
    { Module code is always strict, regardless of a "use strict" prologue. }
    FIsModuleProgram: Boolean;
    { True while compiling a method body whose name is a property key rather
      than a binding, so a name like `static` or `get` is allowed. }
    FIsMethodCompile: Boolean;
    { The brand of the class body currently being compiled. Two classes may
      each declare `#x` without colliding because the stored key includes the
      brand. }
    FClassBrand: string;
    { Space-separated private names of the class body being compiled. }
    FClassPrivateNames: string;
    FNextClassId: Int32;
    FPrivateScopes: array of TFloriaJSPrivateScope;
    FPrivateScopeCount: Int32;
    { Strictness inherited from the enclosing program/function/class body. }
    FIsStrictMode: Boolean;
    FResultLoc: Int32;
    FLoopStack: array of TFloriaJSLoopContext;
    FLoopDepth: Int32;
    FLoopCapacity: Int32;
    FTryDepth: Int32;
    FTryStack: array of TFloriaJSBlockStmt;
    FEnvDepth: Int32;
    FParamNames: TStringList;
    FCatchParam: string;
    { Names resolved to frame slots for this function body. Nil means every
      user identifier uses the environment. }
    FSlotNames: TStringList;

    function  IsSlotName(const AName: string): Boolean;
    function  SlotIndex(const AName: string): Int32;
    function  ResolvePrivateKey(const AName: string): string;
    procedure PushPrivateScope(const AName, ABrand: string);

    procedure PushLoopContext(const ALabel: string = ''; AIsLoop: Boolean = True);
    procedure PopLoopContext(ABreakTarget: Int32);
    procedure AddBreakJump(AJumpIdx: Int32; const ALabel: string = '');
    procedure AddContinueJump(AJumpIdx: Int32; const ALabel: string = '');
    procedure CompileParametersPrologue(AParams: TStringList);

    procedure CompileStmt(AStmt: TFloriaJSStmtNode);
    procedure CompileExpr(AExpr: TFloriaJSExprNode);

    procedure CompileLiteralExpr(ALit: TFloriaJSLiteralExpr);
    procedure CompileIdentifierExpr(AIdent: TFloriaJSIdentifierExpr);
    procedure CompileUnaryExpr(AUnary: TFloriaJSUnaryExpr);
    procedure CompileBinaryExpr(ABin: TFloriaJSBinaryExpr);
    procedure CompileAssignExpr(AAssign: TFloriaJSAssignExpr);
    procedure CompileConditionalExpr(ACond: TFloriaJSConditionalExpr);
    procedure CompileMemberExpr(AMember: TFloriaJSMemberExpr);
    procedure CompileCallExpr(ACall: TFloriaJSCallExpr);
    procedure CompileCallArgsAndInvoke(ACall: TFloriaJSCallExpr; ADirectEval: Boolean = False);
    procedure CompileOptionalChain(AExpr: TFloriaJSExprNode);
    procedure CompileObjectExpr(AObj: TFloriaJSObjectExpr);
    procedure CompileArrayExpr(AArr: TFloriaJSArrayExpr);
    procedure CompileFunctionExpr(AFunc: TFloriaJSFunctionExpr);
    procedure InferDefaultExportName(AExpr: TFloriaJSExprNode);
    procedure SpliceFieldInitializers(ACtor: TFloriaJSFunctionExpr;
      AFields: TFloriaJSBlockStmt; ADerived: Boolean);
    procedure CompileStaticField(AMember: TFloriaJSClassMember;
      AClsLoc, AMemberIndex: Int32);
    procedure CompileStaticBlock(AMember: TFloriaJSClassMember; AClsLoc: Int32);
    procedure CompileClassExpr(ACls: TFloriaJSClassNode);
    procedure CompileTaggedTemplate(ATmpl: TFloriaJSTaggedTemplateExpr);
    procedure CompileYieldStar(AIterable: TFloriaJSExprNode; ALine: Int32);

    procedure CompileVarStmt(AVar: TFloriaJSVarStmt);
    { Emits uninitialized declarations for a direct let/const statement. }
    procedure HoistLexicalDecl(AStmt: TFloriaJSStmtNode);
    procedure CompileDestructuring(APattern: TFloriaJSExprNode; AKind: TFloriaJSTokenKind = tkVar);
    procedure CompileBlockStmt(ABlock: TFloriaJSBlockStmt; AHoistFuncs: Boolean = True);
    procedure CompileIfStmt(AIf: TFloriaJSIfStmt);
    procedure CompileWhileStmt(AWhile: TFloriaJSWhileStmt);
    procedure CompileForStmt(AFor: TFloriaJSForStmt);
    procedure CompileForInOfStmt(AForInOf: TFloriaJSForInOfStmt);
    procedure CompileForOfStmt(AForInOf: TFloriaJSForInOfStmt; AIterLoc: Int32);
    procedure CompileForAwaitOfStmt(AForInOf: TFloriaJSForInOfStmt; AIterLoc: Int32);
    procedure CompileSwitchStmt(ASwitch: TFloriaJSSwitchStmt);
    procedure CompileLabeledStmt(ALabeled: TFloriaJSLabeledStmt);
    procedure CompileReturnStmt(ARet: TFloriaJSReturnStmt);
    procedure CompileTryStmt(ATry: TFloriaJSTryStmt);
    procedure CompileThrowStmt(AThrow: TFloriaJSThrowStmt);
    procedure CompileWithStmt(AWith: TFloriaJSWithStmt);
    procedure CompileBreakStmt(ABreak: TFloriaJSBreakStmt);
    procedure CompileContinueStmt(AContinue: TFloriaJSContinueStmt);
    procedure CompileFunctionDecl(AFuncDecl: TFloriaJSFunctionDecl);
  public
    constructor Create();
    destructor Destroy(); override;

    function CompileProgram(AProgram: TFloriaJSProgram): TFloriaJSBytecode;
    { Compiles a module body, which is strict code by definition. }
    property IsModuleProgram: Boolean read FIsModuleProgram write FIsModuleProgram;
    { The class brand a compilation is part of, so eval code can resolve the
      caller's private names. }
    property ClassBrand: string read FClassBrand write FClassBrand;
    function CompileExpression(AExpr: TFloriaJSExprNode): TFloriaJSBytecode;
    function CompileFunctionBody(const AName: string; AParams: TStringList; ABody: TFloriaJSStmtNode; AIsAsync: Boolean = False; AIsArrow: Boolean = False; AInheritedStrict: Boolean = False; AIsAsyncGenerator: Boolean = False): TFloriaJSBytecode;
  end;

implementation

{ The private-name key a class member is stored under: the class brand, a
  separator that cannot appear in an identifier, and the member name. }
{ The environment binding that holds a computed member key. Every computed key
  is evaluated once, in source order, while the class is being defined, exactly
  as ClassDefinitionEvaluation does; the constructor and the install loops then
  read the stored value. A stable name per member keeps nested classes apart. }
function ComputedKeyName(const ABrand: string; AIndex: Int32): string;
begin
  Result := '$ck' + ABrand + '_' + IntToStr(AIndex);
end;

function PrivateSlotName(const ABrand: string; AIndex: Int32): string;
begin
  Result := '$privslot_' + ABrand + '_' + IntToStr(AIndex);
end;

{ The hidden slot an `accessor x` field stores its value in. }
function AccessorSlot(const AName: string): string;
begin
  { A private-style name, so the backing slot lives in the private table: it is
    invisible to string keys and to enumeration. }
  Result := '#$acc$' + AName;
end;

{ The stable base name of an accessor's backing slot. A computed accessor has
  no source name, so its slot is named after the class member index, which is
  unique within the class body. }
function AccessorSlotBase(AMember: TFloriaJSClassMember; AIndex: Int32;
  const ABrand: string): string;
begin
  if AMember.Computed then
    Result := ComputedKeyName(ABrand, AIndex)
  else
    Result := AMember.Name;
end;

function PrivateKey(const ABrand, AName: string): string;
begin
  Result := ABrand + #1 + AName;
end;

procedure CheckStrictRestrictedName(const AName: string; AStrict: Boolean);
begin
  if not AStrict then
    Exit;
  if (AName = 'eval') or (AName = 'arguments') then
    raise EFloriaJSCompileError.Create('SyntaxError: Unexpected eval or arguments in strict mode');
  if (AName = 'implements') or (AName = 'interface') or (AName = 'package') or
     (AName = 'private') or (AName = 'protected') or (AName = 'public') or
     (AName = 'static') or (AName = 'yield') or (AName = 'let') then
    raise EFloriaJSCompileError.Create('SyntaxError: Unexpected reserved word in strict mode');
end;

type
  TChainLinkKind = (clkMemberNamed, clkMemberComputed, clkCall);

  TChainLink = record
    Kind: TChainLinkKind;
    IsOptional: Boolean;
    IsPrivate: Boolean;
    PropName: string;
    PropExpr: TFloriaJSExprNode;
    CallNode: TFloriaJSCallExpr;
    Line, Column: Int32;
  end;

{ The conditional-assignment operators share one shape: load the target, test
  it with a peeking jump that leaves the value on the stack when the assignment
  must be skipped, then either assign or drop the value. Only the test differs,
  so it is chosen here once. }
function ShortCircuitAssignJump(AOp: TFloriaJSTokenKind): TFloriaJSOpcode;
begin
  case AOp of
    tkAndAssign:  Result := opJumpIfFalseyPeek;  { &&= skips when falsy }
    tkOrAssign:   Result := opJumpIfTruthyPeek;  { ||= skips when truthy }
  else
    Result := opJumpIfNullish;                   { ??= skips when not nullish }
  end;
end;

{ TFloriaJSCompiler }

constructor TFloriaJSCompiler.Create();
begin
  inherited Create();
  FBytecode := nil;
  FIsModuleProgram := False;
  FIsMethodCompile := False;
  FClassBrand := '';
  FClassPrivateNames := '';
  FNextClassId := 0;
  FPrivateScopeCount := 0;
  SetLength(FPrivateScopes, 0);
  FLoopDepth := 0;
  FLoopCapacity := 16;
  SetLength(FLoopStack, FLoopCapacity);
  FTryDepth := 0;
  SetLength(FTryStack, 16);
  FEnvDepth := 0;
  FParamNames := nil;
  FCatchParam := '';
  FSlotNames := nil;
end;

destructor TFloriaJSCompiler.Destroy();
begin
  FSlotNames := nil;
  SetLength(FLoopStack, 0);
  SetLength(FTryStack, 0);
  inherited Destroy();
end;

function TFloriaJSCompiler.ResolvePrivateKey(const AName: string): string;
var
  i: Int32;
begin
  for i := FPrivateScopeCount - 1 downto 0 do
    if FPrivateScopes[i].Name = AName then
      Exit(PrivateKey(FPrivateScopes[i].Brand, AName));
  Result := PrivateKey(FClassBrand, AName);
end;

procedure TFloriaJSCompiler.PushPrivateScope(const AName, ABrand: string);
begin
  if FPrivateScopeCount >= Length(FPrivateScopes) then
  begin
    if Length(FPrivateScopes) = 0 then
      SetLength(FPrivateScopes, 8)
    else
      SetLength(FPrivateScopes, Length(FPrivateScopes) * 2);
  end;
  FPrivateScopes[FPrivateScopeCount].Name := AName;
  FPrivateScopes[FPrivateScopeCount].Brand := ABrand;
  Inc(FPrivateScopeCount);
end;

function TFloriaJSCompiler.IsSlotName(const AName: string): Boolean;
begin
  Result := ((Length(AName) > 0) and (AName[0] = Ord('$'))) or
    ((FSlotNames <> nil) and (FSlotNames.IndexOf(AName) >= 0));
end;

function TFloriaJSCompiler.SlotIndex(const AName: string): Int32;
begin
  if IsSlotName(AName) then
    Result := FBytecode.FindLocal(AName)
  else
    Result := -1;
end;

procedure TFloriaJSCompiler.PushLoopContext(const ALabel: string; AIsLoop: Boolean);
begin
  if FLoopDepth >= FLoopCapacity then
  begin
    FLoopCapacity := FLoopCapacity * 2;
    SetLength(FLoopStack, FLoopCapacity);
  end;

  FLoopStack[FLoopDepth].LabelName := ALabel;
  FLoopStack[FLoopDepth].ContinueTarget := -1;
  FLoopStack[FLoopDepth].IsLoop := AIsLoop;
  FLoopStack[FLoopDepth].TryDepth := FTryDepth;
  FLoopStack[FLoopDepth].EnvDepth := FEnvDepth;
  SetLength(FLoopStack[FLoopDepth].BreakJumps, 0);
  SetLength(FLoopStack[FLoopDepth].ContinueJumps, 0);
  Inc(FLoopDepth);
end;

procedure TFloriaJSCompiler.PopLoopContext(ABreakTarget: Int32);
var
  i: Int32;
begin
  if FLoopDepth <= 0 then Exit;
  Dec(FLoopDepth);

  // Patch all break jumps from this loop
  for i := 0 to High(FLoopStack[FLoopDepth].BreakJumps) do
    FBytecode.PatchJump(FLoopStack[FLoopDepth].BreakJumps[i], ABreakTarget);

  SetLength(FLoopStack[FLoopDepth].BreakJumps, 0);
  SetLength(FLoopStack[FLoopDepth].ContinueJumps, 0);
end;

procedure TFloriaJSCompiler.AddBreakJump(AJumpIdx: Int32; const ALabel: string);
var
  i, targetDepth: Int32;
begin
  targetDepth := -1;
  if ALabel <> '' then
  begin
    for i := FLoopDepth - 1 downto 0 do
      if FLoopStack[i].LabelName = ALabel then
      begin
        targetDepth := i;
        Break;
      end;
  end
  else if FLoopDepth > 0 then
    targetDepth := FLoopDepth - 1;

  if targetDepth >= 0 then
  begin
    SetLength(FLoopStack[targetDepth].BreakJumps, Length(FLoopStack[targetDepth].BreakJumps) + 1);
    FLoopStack[targetDepth].BreakJumps[High(FLoopStack[targetDepth].BreakJumps)] := AJumpIdx;
  end;
end;

procedure TFloriaJSCompiler.AddContinueJump(AJumpIdx: Int32; const ALabel: string);
var
  i, targetDepth: Int32;
begin
  targetDepth := -1;
  if ALabel <> '' then
  begin
    for i := FLoopDepth - 1 downto 0 do
      if (FLoopStack[i].LabelName = ALabel) and FLoopStack[i].IsLoop then
      begin
        targetDepth := i;
        Break;
      end;
  end
  else
  begin
    for i := FLoopDepth - 1 downto 0 do
      if FLoopStack[i].IsLoop then
      begin
        targetDepth := i;
        Break;
      end;
  end;

  if targetDepth >= 0 then
  begin
    if FLoopStack[targetDepth].ContinueTarget >= 0 then
      FBytecode.PatchJump(AJumpIdx, FLoopStack[targetDepth].ContinueTarget)
    else
    begin
      SetLength(FLoopStack[targetDepth].ContinueJumps, Length(FLoopStack[targetDepth].ContinueJumps) + 1);
      FLoopStack[targetDepth].ContinueJumps[High(FLoopStack[targetDepth].ContinueJumps)] := AJumpIdx;
    end;
  end;
end;

type
  TFloriaJSStmtGetter = function(AIndex: Int32): TFloriaJSStmtNode of object;

procedure CollectPatternNames(APattern: TFloriaJSExprNode; ANames: TStringList);
var
  i: Int32;
begin
  if APattern = nil then Exit;
  if APattern is TFloriaJSIdentifierExpr then
    ANames.Add(TFloriaJSIdentifierExpr(APattern).Name)
  else if APattern is TFloriaJSAssignExpr then
    CollectPatternNames(TFloriaJSAssignExpr(APattern).Target, ANames)
  else if APattern is TFloriaJSObjectExpr then
  begin
    for i := 0 to TFloriaJSObjectExpr(APattern).GetPropertyCount() - 1 do
      CollectPatternNames(TFloriaJSObjectExpr(APattern).GetPropertyValue(i), ANames);
  end
  else if APattern is TFloriaJSArrayExpr then
  begin
    for i := 0 to TFloriaJSArrayExpr(APattern).GetElementCount() - 1 do
      CollectPatternNames(TFloriaJSArrayExpr(APattern).GetElement(i), ANames);
  end;
end;

function ExprNeedsEnvironment(AExpr: TFloriaJSExprNode): Boolean; forward;
function StmtNeedsEnvironment(AStmt: TFloriaJSStmtNode): Boolean; forward;

function IsEvalIdentifier(AExpr: TFloriaJSExprNode): Boolean;
begin
  if AExpr is TFloriaJSIdentifierExpr then
    Exit(TFloriaJSIdentifierExpr(AExpr).Name = 'eval');
  if AExpr is TFloriaJSGroupExpr then
    Exit(IsEvalIdentifier(TFloriaJSGroupExpr(AExpr).Expression));
  Result := False;
end;

function ExprNeedsEnvironment(AExpr: TFloriaJSExprNode): Boolean;
var
  i: Int32;
  call: TFloriaJSCallExpr;
  obj: TFloriaJSObjectExpr;
  arr: TFloriaJSArrayExpr;
  tpl: TFloriaJSTaggedTemplateExpr;
begin
  if AExpr = nil then
    Exit(False);
  if AExpr is TFloriaJSLiteralExpr then
    Exit(False);
  if AExpr is TFloriaJSIdentifierExpr then
    Exit(TFloriaJSIdentifierExpr(AExpr).Name = 'eval');
  if AExpr is TFloriaJSUnaryExpr then
    Exit(ExprNeedsEnvironment(TFloriaJSUnaryExpr(AExpr).Operand));
  if AExpr is TFloriaJSBinaryExpr then
    Exit(ExprNeedsEnvironment(TFloriaJSBinaryExpr(AExpr).Left) or
      ExprNeedsEnvironment(TFloriaJSBinaryExpr(AExpr).Right));
  if AExpr is TFloriaJSConditionalExpr then
    Exit(ExprNeedsEnvironment(TFloriaJSConditionalExpr(AExpr).Condition) or
      ExprNeedsEnvironment(TFloriaJSConditionalExpr(AExpr).Consequent) or
      ExprNeedsEnvironment(TFloriaJSConditionalExpr(AExpr).Alternate));
  if AExpr is TFloriaJSAssignExpr then
    Exit(ExprNeedsEnvironment(TFloriaJSAssignExpr(AExpr).Target) or
      ExprNeedsEnvironment(TFloriaJSAssignExpr(AExpr).Value));
  if AExpr is TFloriaJSMemberExpr then
  begin
    if ExprNeedsEnvironment(TFloriaJSMemberExpr(AExpr).Target) then
      Exit(True);
    if TFloriaJSMemberExpr(AExpr).Computed then
      Exit(ExprNeedsEnvironment(TFloriaJSMemberExpr(AExpr).PropertyExpr));
    Exit(False);
  end;
  if AExpr is TFloriaJSCallExpr then
  begin
    call := TFloriaJSCallExpr(AExpr);
    if IsEvalIdentifier(call.Callee) then
      Exit(True);
    if ExprNeedsEnvironment(call.Callee) then
      Exit(True);
    for i := 0 to call.GetArgumentCount() - 1 do
      if ExprNeedsEnvironment(call.GetArgument(i)) then
        Exit(True);
    Exit(False);
  end;
  if AExpr is TFloriaJSArrayExpr then
  begin
    arr := TFloriaJSArrayExpr(AExpr);
    for i := 0 to arr.GetElementCount() - 1 do
      if ExprNeedsEnvironment(arr.GetElement(i)) then
        Exit(True);
    Exit(False);
  end;
  if AExpr is TFloriaJSSpreadExpr then
    Exit(ExprNeedsEnvironment(TFloriaJSSpreadExpr(AExpr).Expression));
  if AExpr is TFloriaJSGroupExpr then
    Exit(ExprNeedsEnvironment(TFloriaJSGroupExpr(AExpr).Expression));
  if AExpr is TFloriaJSObjectExpr then
  begin
    obj := TFloriaJSObjectExpr(AExpr);
    for i := 0 to obj.GetPropertyCount() - 1 do
    begin
      if ExprNeedsEnvironment(obj.GetPropertyKeyExpr(i)) then
        Exit(True);
      if ExprNeedsEnvironment(obj.GetPropertyValue(i)) then
        Exit(True);
    end;
    Exit(False);
  end;
  if AExpr is TFloriaJSTaggedTemplateExpr then
  begin
    tpl := TFloriaJSTaggedTemplateExpr(AExpr);
    if ExprNeedsEnvironment(tpl.Tag) then
      Exit(True);
    for i := 0 to tpl.GetExpressionCount() - 1 do
      if ExprNeedsEnvironment(tpl.GetExpression(i)) then
        Exit(True);
    Exit(False);
  end;
  { Function expressions, classes, and any construct not explicitly handled
    above keep the environment so a closure cannot see a stale slot copy. }
  Result := True;
end;

function StmtNeedsEnvironment(AStmt: TFloriaJSStmtNode): Boolean;
var
  i: Int32;
  block: TFloriaJSBlockStmt;
  varStmt: TFloriaJSVarStmt;
  ifStmt: TFloriaJSIfStmt;
  whileStmt: TFloriaJSWhileStmt;
  forStmt: TFloriaJSForStmt;
  forInOf: TFloriaJSForInOfStmt;
  switchStmt: TFloriaJSSwitchStmt;
  switchCase: TFloriaJSSwitchCase;
  tryStmt: TFloriaJSTryStmt;
  labeledStmt: TFloriaJSLabeledStmt;
  j: Int32;
begin
  if AStmt = nil then
    Exit(False);
  if AStmt is TFloriaJSExprStmt then
    Exit(ExprNeedsEnvironment(TFloriaJSExprStmt(AStmt).Expression));
  if AStmt is TFloriaJSVarStmt then
  begin
    varStmt := TFloriaJSVarStmt(AStmt);
    for i := 0 to varStmt.GetDeclaratorCount() - 1 do
    begin
      if varStmt.GetDeclaratorName(i) = 'eval' then
        Exit(True);
      if ExprNeedsEnvironment(varStmt.GetDeclaratorPattern(i)) or
         ExprNeedsEnvironment(varStmt.GetDeclaratorInit(i)) then
        Exit(True);
    end;
    Exit(False);
  end;
  if AStmt is TFloriaJSBlockStmt then
  begin
    block := TFloriaJSBlockStmt(AStmt);
    for i := 0 to block.GetStatementCount() - 1 do
      if StmtNeedsEnvironment(block.GetStatement(i)) then
        Exit(True);
    Exit(False);
  end;
  if AStmt is TFloriaJSIfStmt then
  begin
    ifStmt := TFloriaJSIfStmt(AStmt);
    Exit(ExprNeedsEnvironment(ifStmt.Condition) or
      StmtNeedsEnvironment(ifStmt.Consequent) or
      StmtNeedsEnvironment(ifStmt.Alternate));
  end;
  if AStmt is TFloriaJSReturnStmt then
    Exit(ExprNeedsEnvironment(TFloriaJSReturnStmt(AStmt).Argument));
  if AStmt is TFloriaJSWhileStmt then
  begin
    whileStmt := TFloriaJSWhileStmt(AStmt);
    Exit(ExprNeedsEnvironment(whileStmt.Condition) or
      StmtNeedsEnvironment(whileStmt.Body));
  end;
  if AStmt is TFloriaJSForStmt then
  begin
    forStmt := TFloriaJSForStmt(AStmt);
    if forStmt.Init <> nil then
    begin
      if forStmt.Init is TFloriaJSStmtNode then
      begin
        if StmtNeedsEnvironment(TFloriaJSStmtNode(forStmt.Init)) then
          Exit(True);
      end
      else if forStmt.Init is TFloriaJSExprNode then
        if ExprNeedsEnvironment(TFloriaJSExprNode(forStmt.Init)) then
          Exit(True);
    end;
    Exit(ExprNeedsEnvironment(forStmt.Test) or
      ExprNeedsEnvironment(forStmt.Update) or
      StmtNeedsEnvironment(forStmt.Body));
  end;
  if AStmt is TFloriaJSForInOfStmt then
  begin
    forInOf := TFloriaJSForInOfStmt(AStmt);
    Exit((forInOf.VarName = 'eval') or
      ExprNeedsEnvironment(forInOf.Iterable) or
      ExprNeedsEnvironment(forInOf.Pattern) or
      StmtNeedsEnvironment(forInOf.Body));
  end;
  if AStmt is TFloriaJSSwitchStmt then
  begin
    switchStmt := TFloriaJSSwitchStmt(AStmt);
    if ExprNeedsEnvironment(switchStmt.Discriminant) then
      Exit(True);
    for i := 0 to switchStmt.GetCaseCount() - 1 do
    begin
      switchCase := switchStmt.GetCase(i);
      if ExprNeedsEnvironment(switchCase.Test) then
        Exit(True);
      for j := 0 to switchCase.GetStatementCount() - 1 do
        if StmtNeedsEnvironment(switchCase.GetStatement(j)) then
          Exit(True);
    end;
    Exit(False);
  end;
  if AStmt is TFloriaJSTryStmt then
  begin
    tryStmt := TFloriaJSTryStmt(AStmt);
    Exit(StmtNeedsEnvironment(tryStmt.Block) or
      StmtNeedsEnvironment(tryStmt.CatchBlock) or
      StmtNeedsEnvironment(tryStmt.FinallyBlock));
  end;
  if AStmt is TFloriaJSThrowStmt then
    Exit(ExprNeedsEnvironment(TFloriaJSThrowStmt(AStmt).Expression));
  if AStmt is TFloriaJSDebuggerStmt then
    Exit(False);
  if AStmt is TFloriaJSBreakStmt then
    Exit(False);
  if AStmt is TFloriaJSContinueStmt then
    Exit(False);
  if AStmt is TFloriaJSLabeledStmt then
  begin
    labeledStmt := TFloriaJSLabeledStmt(AStmt);
    Exit(StmtNeedsEnvironment(labeledStmt.Body));
  end;
  { With statements and nested function declarations need the environment.
    Unknown statements are treated conservatively as well. }
  Result := True;
end;

function FunctionParameterLength(AParams: TStringList): Int32;
var
  i: Int32;
  paramName: string;
  paramObj: TFloriaJSExprNode;
begin
  Result := 0;
  if AParams = nil then
    Exit;
  for i := 0 to AParams.Count - 1 do
  begin
    paramName := AParams[i];
    paramObj := TFloriaJSExprNode(AParams.Objects[i]);
    if ((Length(paramName) >= 3) and (Copy(paramName, 0, 3) = '...')) or
       ((paramName <> '') and (paramObj <> nil)) or
       (paramObj is TFloriaJSAssignExpr) then
      Exit;
    Inc(Result);
  end;
end;

function ParamsAreSimple(AParams: TStringList): Boolean;
var
  i: Int32;
begin
  if AParams = nil then
    Exit(True);
  for i := 0 to AParams.Count - 1 do
    if (AParams.Strings[i] = '') or (AParams.Objects[i] <> nil) or
       ((Length(AParams.Strings[i]) >= 3) and
        (Copy(AParams.Strings[i], 0, 3) = '...')) then
      Exit(False);
  Result := True;
end;

function FunctionBodyCanUseSlots(ABody: TFloriaJSStmtNode;
  AParams: TStringList): Boolean;
begin
  Result := ParamsAreSimple(AParams) and not StmtNeedsEnvironment(ABody);
end;

procedure CollectVarNamesFromStmt(AStmt: TFloriaJSStmtNode; ANames: TStringList);
var
  i, j: Int32;
  block: TFloriaJSBlockStmt;
  ifStmt: TFloriaJSIfStmt;
  whileStmt: TFloriaJSWhileStmt;
  forStmt: TFloriaJSForStmt;
  forInOf: TFloriaJSForInOfStmt;
  switchStmt: TFloriaJSSwitchStmt;
  switchCase: TFloriaJSSwitchCase;
  tryStmt: TFloriaJSTryStmt;
  labeledStmt: TFloriaJSLabeledStmt;
  varStmt: TFloriaJSVarStmt;
  declPattern: TFloriaJSExprNode;
  declName: string;
  patternNames: TStringList;
begin
  if AStmt = nil then Exit;

  if AStmt is TFloriaJSVarStmt then
  begin
    varStmt := TFloriaJSVarStmt(AStmt);
    if varStmt.Kind = tkVar then
    begin
      patternNames := TStringList.Create();
      try
        for i := 0 to varStmt.GetDeclaratorCount() - 1 do
        begin
          declPattern := varStmt.GetDeclaratorPattern(i);
          if declPattern <> nil then
          begin
            patternNames.Clear();
            CollectPatternNames(declPattern, patternNames);
            for j := 0 to patternNames.Count - 1 do
              if ANames.IndexOf(patternNames[j]) < 0 then
                ANames.Add(patternNames[j]);
          end
          else
          begin
            declName := varStmt.GetDeclaratorName(i);
            if (declName <> '') and (ANames.IndexOf(declName) < 0) then
              ANames.Add(declName);
          end;
        end;
      finally
        patternNames := nil;
      end;
    end;
  end
  else if AStmt is TFloriaJSBlockStmt then
  begin
    block := TFloriaJSBlockStmt(AStmt);
    for i := 0 to block.GetStatementCount() - 1 do
      CollectVarNamesFromStmt(block.GetStatement(i), ANames);
  end
  else if AStmt is TFloriaJSIfStmt then
  begin
    ifStmt := TFloriaJSIfStmt(AStmt);
    CollectVarNamesFromStmt(ifStmt.Consequent, ANames);
    if ifStmt.Alternate <> nil then
      CollectVarNamesFromStmt(ifStmt.Alternate, ANames);
  end
  else if AStmt is TFloriaJSWhileStmt then
  begin
    whileStmt := TFloriaJSWhileStmt(AStmt);
    CollectVarNamesFromStmt(whileStmt.Body, ANames);
  end
  else if AStmt is TFloriaJSForStmt then
  begin
    forStmt := TFloriaJSForStmt(AStmt);
    if (forStmt.Init <> nil) and (forStmt.Init is TFloriaJSVarStmt) then
      CollectVarNamesFromStmt(TFloriaJSStmtNode(forStmt.Init), ANames);
    CollectVarNamesFromStmt(forStmt.Body, ANames);
  end
  else if AStmt is TFloriaJSForInOfStmt then
  begin
    forInOf := TFloriaJSForInOfStmt(AStmt);
    if forInOf.VarKind = tkVar then
      if (forInOf.VarName <> '') and (ANames.IndexOf(forInOf.VarName) < 0) then
        ANames.Add(forInOf.VarName);
    CollectVarNamesFromStmt(forInOf.Body, ANames);
  end
  else if AStmt is TFloriaJSSwitchStmt then
  begin
    switchStmt := TFloriaJSSwitchStmt(AStmt);
    for i := 0 to switchStmt.GetCaseCount() - 1 do
    begin
      switchCase := switchStmt.GetCase(i);
      for j := 0 to switchCase.GetStatementCount() - 1 do
        CollectVarNamesFromStmt(switchCase.GetStatement(j), ANames);
    end;
  end
  else if AStmt is TFloriaJSTryStmt then
  begin
    tryStmt := TFloriaJSTryStmt(AStmt);
    CollectVarNamesFromStmt(tryStmt.Block, ANames);
    if tryStmt.CatchBlock <> nil then
      CollectVarNamesFromStmt(tryStmt.CatchBlock, ANames);
    if tryStmt.FinallyBlock <> nil then
      CollectVarNamesFromStmt(tryStmt.FinallyBlock, ANames);
  end
  else if AStmt is TFloriaJSLabeledStmt then
  begin
    labeledStmt := TFloriaJSLabeledStmt(AStmt);
    CollectVarNamesFromStmt(labeledStmt.Body, ANames);
  end;
  // NOTE: TFloriaJSFunctionDecl is intentionally NOT traversed into!
end;

type
  TFloriaJSScopeKind = (fjskProgram, fjskFunction, fjskBlock, fjskSwitch, fjskFor, fjskCatch);

  TFloriaJSDeclarationScope = class
  private
    [Unretained] FParent: TFloriaJSDeclarationScope;
    FKind: TFloriaJSScopeKind;
    FLexicalNames: TStringList;
    FAllSubtreeVars: TStringList;
    FParamNames: TStringList;
    FCatchParam: string;
  public
    constructor Create(AParent: TFloriaJSDeclarationScope; AKind: TFloriaJSScopeKind; AParamNames: TStringList = nil; const ACatchParam: string = '');

    procedure AddLexical(const AName: string);
    procedure AddVar(const AName: string);
    procedure AddFunction(const AName: string);
    function HasAncestorLexical(const AName: string): Boolean;

    property Kind: TFloriaJSScopeKind read FKind;
    property Parent: TFloriaJSDeclarationScope read FParent;
    property LexicalNames: TStringList read FLexicalNames;
    property AllSubtreeVars: TStringList read FAllSubtreeVars;
  end;

constructor TFloriaJSDeclarationScope.Create(AParent: TFloriaJSDeclarationScope; AKind: TFloriaJSScopeKind; AParamNames: TStringList; const ACatchParam: string);
begin
  inherited Create();
  FParent := AParent;
  FKind := AKind;
  { JavaScript identifiers are case-sensitive, so `A` and `a` are different
    names. TStringList defaults to case-insensitive matching, which made
    `let A = 1; var a = 2;` a spurious redeclaration error. }
  FLexicalNames := TStringList.Create();
  FLexicalNames.CaseSensitive := True;
  FAllSubtreeVars := TStringList.Create();
  FAllSubtreeVars.CaseSensitive := True;
  FParamNames := AParamNames;
  FCatchParam := ACatchParam;
end;

function TFloriaJSDeclarationScope.HasAncestorLexical(const AName: string): Boolean;
var
  curr: TFloriaJSDeclarationScope;
begin
  curr := Self;
  while curr <> nil do
  begin
    if curr.FLexicalNames.IndexOf(AName) >= 0 then
      Exit(True);
    if curr.FKind in [fjskFunction, fjskProgram] then
      Break;
    curr := curr.FParent;
  end;
  Result := False;
end;

procedure TFloriaJSDeclarationScope.AddVar(const AName: string);
var
  curr: TFloriaJSDeclarationScope;
begin
  if HasAncestorLexical(AName) then
    raise EFloriaJSCompileError.Create('SyntaxError: Identifier ''' + AName + ''' has already been declared');

  curr := Self;
  while curr <> nil do
  begin
    if curr.FAllSubtreeVars.IndexOf(AName) < 0 then
      curr.FAllSubtreeVars.Add(AName);
    if curr.FKind in [fjskFunction, fjskProgram] then
      Break;
    curr := curr.FParent;
  end;
end;

procedure TFloriaJSDeclarationScope.AddLexical(const AName: string);
begin
  if FLexicalNames.IndexOf(AName) >= 0 then
    raise EFloriaJSCompileError.Create('SyntaxError: Identifier ''' + AName + ''' has already been declared');

  if (FKind = fjskFunction) and (FParamNames <> nil) and (FParamNames.IndexOf(AName) >= 0) then
    raise EFloriaJSCompileError.Create('SyntaxError: Identifier ''' + AName + ''' has already been declared');

  if (FCatchParam <> '') and (AName = FCatchParam) then
    raise EFloriaJSCompileError.Create('SyntaxError: Identifier ''' + AName + ''' has already been declared');

  if FAllSubtreeVars.IndexOf(AName) >= 0 then
    raise EFloriaJSCompileError.Create('SyntaxError: Identifier ''' + AName + ''' has already been declared');

  FLexicalNames.Add(AName);
end;

procedure TFloriaJSDeclarationScope.AddFunction(const AName: string);
begin
  if not (FKind in [fjskProgram, fjskFunction]) then
    AddLexical(AName)
  else
  begin
    if FLexicalNames.IndexOf(AName) >= 0 then
      raise EFloriaJSCompileError.Create('SyntaxError: Identifier ''' + AName + ''' has already been declared');
    if FAllSubtreeVars.IndexOf(AName) < 0 then
      FAllSubtreeVars.Add(AName);
  end;
end;

procedure ValidateScopeStmt(AStmt: TFloriaJSStmtNode; AScope: TFloriaJSDeclarationScope);
var
  blockStmt: TFloriaJSBlockStmt;
  ifStmt: TFloriaJSIfStmt;
  whileStmt: TFloriaJSWhileStmt;
  forStmt: TFloriaJSForStmt;
  forInOf: TFloriaJSForInOfStmt;
  switchStmt: TFloriaJSSwitchStmt;
  switchCase: TFloriaJSSwitchCase;
  tryStmt: TFloriaJSTryStmt;
  labeledStmt: TFloriaJSLabeledStmt;
  varStmt: TFloriaJSVarStmt;
  fnDecl: TFloriaJSFunctionDecl;
  childScope: TFloriaJSDeclarationScope;
  declNames: TStringList;
  i, j, k: Int32;
begin
  if AStmt = nil then Exit;

  if AStmt is TFloriaJSBlockStmt then
  begin
    blockStmt := TFloriaJSBlockStmt(AStmt);
    childScope := TFloriaJSDeclarationScope.Create(AScope, fjskBlock);
    try
      for i := 0 to blockStmt.GetStatementCount() - 1 do
        ValidateScopeStmt(blockStmt.GetStatement(i), childScope);
    finally
      childScope := nil;
    end;
  end
  else if AStmt is TFloriaJSVarStmt then
  begin
    varStmt := TFloriaJSVarStmt(AStmt);
    declNames := TStringList.Create();
    declNames.CaseSensitive := True;
    try
      for j := 0 to varStmt.GetDeclaratorCount() - 1 do
      begin
        declNames.Clear();
        if varStmt.GetDeclaratorPattern(j) <> nil then
          CollectPatternNames(varStmt.GetDeclaratorPattern(j), declNames)
        else if varStmt.GetDeclaratorName(j) <> '' then
          declNames.Add(varStmt.GetDeclaratorName(j));

        for k := 0 to declNames.Count - 1 do
        begin
          if varStmt.Kind in [tkLet, tkConst] then
            AScope.AddLexical(declNames[k])
          else
            AScope.AddVar(declNames[k]);
        end;
      end;
    finally
      declNames := nil;
    end;
  end
  else if AStmt is TFloriaJSFunctionDecl then
  begin
    fnDecl := TFloriaJSFunctionDecl(AStmt);
    AScope.AddFunction(fnDecl.Name);
  end
  else if AStmt is TFloriaJSIfStmt then
  begin
    ifStmt := TFloriaJSIfStmt(AStmt);
    ValidateScopeStmt(ifStmt.Consequent, AScope);
    if ifStmt.Alternate <> nil then
      ValidateScopeStmt(ifStmt.Alternate, AScope);
  end
  else if AStmt is TFloriaJSWhileStmt then
  begin
    whileStmt := TFloriaJSWhileStmt(AStmt);
    ValidateScopeStmt(whileStmt.Body, AScope);
  end
  else if AStmt is TFloriaJSForStmt then
  begin
    forStmt := TFloriaJSForStmt(AStmt);
    if (forStmt.Init <> nil) and (forStmt.Init is TFloriaJSVarStmt) and
       (TFloriaJSVarStmt(forStmt.Init).Kind in [tkLet, tkConst]) then
    begin
      childScope := TFloriaJSDeclarationScope.Create(AScope, fjskFor);
      try
        ValidateScopeStmt(TFloriaJSStmtNode(forStmt.Init), childScope);
        ValidateScopeStmt(forStmt.Body, childScope);
      finally
        childScope := nil;
      end;
    end
    else
    begin
      if (forStmt.Init <> nil) and (forStmt.Init is TFloriaJSStmtNode) then
        ValidateScopeStmt(TFloriaJSStmtNode(forStmt.Init), AScope);
      ValidateScopeStmt(forStmt.Body, AScope);
    end;
  end
  else if AStmt is TFloriaJSForInOfStmt then
  begin
    forInOf := TFloriaJSForInOfStmt(AStmt);
    if forInOf.VarKind in [tkLet, tkConst] then
    begin
      childScope := TFloriaJSDeclarationScope.Create(AScope, fjskFor);
      try
        childScope.AddLexical(forInOf.VarName);
        ValidateScopeStmt(forInOf.Body, childScope);
      finally
        childScope := nil;
      end;
    end
    else
    begin
      if forInOf.VarKind = tkVar then
        AScope.AddVar(forInOf.VarName);
      ValidateScopeStmt(forInOf.Body, AScope);
    end;
  end
  else if AStmt is TFloriaJSSwitchStmt then
  begin
    switchStmt := TFloriaJSSwitchStmt(AStmt);
    childScope := TFloriaJSDeclarationScope.Create(AScope, fjskSwitch);
    try
      for i := 0 to switchStmt.GetCaseCount() - 1 do
      begin
        switchCase := switchStmt.GetCase(i);
        for j := 0 to switchCase.GetStatementCount() - 1 do
          ValidateScopeStmt(switchCase.GetStatement(j), childScope);
      end;
    finally
      childScope := nil;
    end;
  end
  else if AStmt is TFloriaJSTryStmt then
  begin
    tryStmt := TFloriaJSTryStmt(AStmt);
    ValidateScopeStmt(tryStmt.Block, AScope);
    if tryStmt.CatchBlock <> nil then
    begin
      childScope := TFloriaJSDeclarationScope.Create(AScope, fjskCatch, nil, tryStmt.CatchParam);
      try
        for i := 0 to tryStmt.CatchBlock.GetStatementCount() - 1 do
          ValidateScopeStmt(tryStmt.CatchBlock.GetStatement(i), childScope);
      finally
        childScope := nil;
      end;
    end;
    if tryStmt.FinallyBlock <> nil then
      ValidateScopeStmt(tryStmt.FinallyBlock, AScope);
  end
  else if AStmt is TFloriaJSLabeledStmt then
  begin
    labeledStmt := TFloriaJSLabeledStmt(AStmt);
    ValidateScopeStmt(labeledStmt.Body, AScope);
  end;
end;

function IsDirectiveStringLiteral(AStmt: TFloriaJSStmtNode): Boolean;
var
  exprStmt: TFloriaJSExprStmt;
begin
  Result := False;
  if not (AStmt is TFloriaJSExprStmt) then
    Exit;
  exprStmt := TFloriaJSExprStmt(AStmt);
  Result := (exprStmt.Expression is TFloriaJSLiteralExpr) and
    (TFloriaJSLiteralExpr(exprStmt.Expression).ValueType = fjstString);
end;

function IsUseStrictDirective(AStmt: TFloriaJSStmtNode): Boolean;
var
  exprStmt: TFloriaJSExprStmt;
begin
  Result := False;
  if not IsDirectiveStringLiteral(AStmt) then
    Exit;
  exprStmt := TFloriaJSExprStmt(AStmt);
  Result := TFloriaJSLiteralExpr(exprStmt.Expression).StringVal = 'use strict';
end;

function BlockHasUseStrict(ABlock: TFloriaJSBlockStmt): Boolean;
var
  i: Int32;
  stmt: TFloriaJSStmtNode;
begin
  Result := False;
  if ABlock = nil then
    Exit;
  for i := 0 to ABlock.GetStatementCount() - 1 do
  begin
    stmt := ABlock.GetStatement(i);
    if not IsDirectiveStringLiteral(stmt) then
      Break;
    if IsUseStrictDirective(stmt) then
      Exit(True);
  end;
end;

function ProgramHasUseStrict(AProgram: TFloriaJSProgram): Boolean;
var
  i: Int32;
  stmt: TFloriaJSStmtNode;
begin
  Result := False;
  if AProgram = nil then
    Exit;
  for i := 0 to AProgram.GetStatementCount() - 1 do
  begin
    stmt := AProgram.GetStatement(i);
    if not IsDirectiveStringLiteral(stmt) then
      Break;
    if IsUseStrictDirective(stmt) then
      Exit(True);
  end;
end;

function TFloriaJSCompiler.CompileProgram(AProgram: TFloriaJSProgram): TFloriaJSBytecode;
var
  i, count: Int32;
  fnNames, varNames: TStringList;
  fnDecl: TFloriaJSFunctionDecl;
  vName: string;
  rootScope: TFloriaJSDeclarationScope;
begin
  FLoopDepth := 0;
  FTryDepth := 0;
  FEnvDepth := 0;
  FIsTopLevel := True;
  FIsStrictMode := FIsModuleProgram or ProgramHasUseStrict(AProgram);
  FBytecode := TFloriaJSBytecode.Create('main');
  FBytecode.IsStrict := FIsStrictMode;
  Result := FBytecode;
  FResultLoc := FBytecode.AddLocal('$result');

  if AProgram = nil then
  begin
    FBytecode.Emit(opUndefined);
    FBytecode.Emit(opReturn);
    Exit;
  end;

  count := AProgram.GetStatementCount();
  rootScope := TFloriaJSDeclarationScope.Create(nil, fjskProgram);
  try
    for i := 0 to count - 1 do
      ValidateScopeStmt(AProgram.GetStatement(i), rootScope);
  finally
    rootScope := nil;
  end;

  fnNames := TStringList.Create();
  fnNames.CaseSensitive := True;
  try
    for i := 0 to count - 1 do
    begin
      // `export function f() {}` hoists like a plain declaration; its binding is
      // the local name, and the export list is metadata.
      if AProgram.GetStatement(i) is TFloriaJSExportDecl then
      begin
        if TFloriaJSExportDecl(AProgram.GetStatement(i)).Declaration
           is TFloriaJSFunctionDecl then
        begin
          fnDecl := TFloriaJSFunctionDecl(
            TFloriaJSExportDecl(AProgram.GetStatement(i)).Declaration);
          fnNames.Add(fnDecl.Name);
          CompileFunctionDecl(fnDecl);
        end;
      end
      else if AProgram.GetStatement(i) is TFloriaJSFunctionDecl then
      begin
        fnDecl := TFloriaJSFunctionDecl(AProgram.GetStatement(i));
        fnNames.Add(fnDecl.Name);
        CompileFunctionDecl(fnDecl);
      end;
    end;

    varNames := TStringList.Create();
    try
      for i := 0 to count - 1 do
      begin
        if AProgram.GetStatement(i) is TFloriaJSExportDecl then
        begin
          if TFloriaJSExportDecl(AProgram.GetStatement(i)).Declaration <> nil then
            CollectVarNamesFromStmt(
              TFloriaJSExportDecl(AProgram.GetStatement(i)).Declaration, varNames);
        end
        else
          CollectVarNamesFromStmt(AProgram.GetStatement(i), varNames);
      end;

      for i := 0 to varNames.Count - 1 do
      begin
        vName := varNames[i];
        if fnNames.IndexOf(vName) < 0 then
          FBytecode.Emit(opDeclareVar, FBytecode.AddStringConstant(vName));
      end;
    finally
      varNames := nil;
    end;
  finally
    fnNames := nil;
  end;

  { Top-level let/const bindings are in the global/function lexical
    environment from the start of the program. }
  for i := 0 to count - 1 do
  begin
    if AProgram.GetStatement(i) is TFloriaJSExportDecl then
    begin
      if TFloriaJSExportDecl(AProgram.GetStatement(i)).Declaration <> nil then
        HoistLexicalDecl(TFloriaJSExportDecl(AProgram.GetStatement(i)).Declaration);
    end
    else
      HoistLexicalDecl(AProgram.GetStatement(i));
  end;

  for i := 0 to count - 1 do
  begin
    { An export declaration contributes its inner declaration to the module
      body; the exported name is metadata, not code. }
    if AProgram.GetStatement(i) is TFloriaJSExportDecl then
    begin
      { A function declaration was already emitted by the hoisting pass. }
      if TFloriaJSExportDecl(AProgram.GetStatement(i)).Declaration
         is TFloriaJSFunctionDecl then
        Continue;
      if TFloriaJSExportDecl(AProgram.GetStatement(i)).Declaration <> nil then
        CompileStmt(TFloriaJSExportDecl(AProgram.GetStatement(i)).Declaration)
      else if TFloriaJSExportDecl(AProgram.GetStatement(i)).Expression <> nil then
      begin
        { `export default <expr>` initialises the pre-declared `*default*`
          binding, so the value is live and the binding has a TDZ before this
          point. An anonymous function or class also takes the name `default`. }
        InferDefaultExportName(
          TFloriaJSExportDecl(AProgram.GetStatement(i)).Expression);
        CompileExpr(TFloriaJSExportDecl(AProgram.GetStatement(i)).Expression);
        FBytecode.Emit(opDefineLet, FBytecode.AddStringConstant('*default*'));
      end;
    end
    else if not (AProgram.GetStatement(i) is TFloriaJSFunctionDecl) then
      CompileStmt(AProgram.GetStatement(i));
  end;

  FBytecode.Emit(opLoadLoc, FResultLoc);
  FBytecode.Emit(opReturn);
end;

function TFloriaJSCompiler.CompileExpression(AExpr: TFloriaJSExprNode): TFloriaJSBytecode;
begin
  FLoopDepth := 0;
  FTryDepth := 0;
  FEnvDepth := 0;
  FIsTopLevel := False;
  FIsStrictMode := False;
  FResultLoc := -1;
  FBytecode := TFloriaJSBytecode.Create('expr');
  Result := FBytecode;

  if AExpr <> nil then
    CompileExpr(AExpr)
  else
    FBytecode.Emit(opUndefined);

  FBytecode.Emit(opReturn);
end;

function TFloriaJSCompiler.CompileFunctionBody(const AName: string; AParams: TStringList; ABody: TFloriaJSStmtNode; AIsAsync: Boolean; AIsArrow: Boolean; AInheritedStrict: Boolean; AIsAsyncGenerator: Boolean): TFloriaJSBytecode;
var
  compiler: TFloriaJSCompiler;
  subCode: TFloriaJSBytecode;
  i: Int32;
  pName, vName: string;
  fnNames, varNames: TStringList;
  fnDecl: TFloriaJSFunctionDecl;
  bodyBlock: TFloriaJSBlockStmt;
  rootScope: TFloriaJSDeclarationScope;
  strict: Boolean;
  seenParams: TStringList;
  slotSafe: Boolean;
begin
  strict := AInheritedStrict;
  if ABody is TFloriaJSBlockStmt then
    strict := strict or BlockHasUseStrict(TFloriaJSBlockStmt(ABody));

  { A function with non-simple parameters may not also have a "use strict"
    directive: the directive must apply before the parameters are evaluated. }
  if (ABody is TFloriaJSBlockStmt) and
     BlockHasUseStrict(TFloriaJSBlockStmt(ABody)) and (AParams <> nil) then
    for i := 0 to AParams.Count - 1 do
      if (AParams.Objects[i] <> nil) or
         ((Length(AParams[i]) >= 3) and (Copy(AParams[i], 0, 3) = '...')) then
        raise EFloriaJSCompileError.Create(
          'SyntaxError: Illegal ''use strict'' directive in function with non-simple parameter list');

  if strict and (AParams <> nil) then
  begin
    seenParams := TStringList.Create();
    try
      seenParams.CaseSensitive := True;
      for i := 0 to AParams.Count - 1 do
      begin
        pName := AParams[i];
        if pName = '' then
          Continue;
        if (pName = 'eval') or (pName = 'arguments') then
          raise EFloriaJSCompileError.Create('SyntaxError: Unexpected eval or arguments in strict mode');
        if seenParams.IndexOf(pName) >= 0 then
          raise EFloriaJSCompileError.Create('SyntaxError: Duplicate parameter name not allowed in this context');
        seenParams.Add(pName);
      end;
    finally
      seenParams := nil;
    end;
  end;

  rootScope := TFloriaJSDeclarationScope.Create(nil, fjskFunction, AParams);
  try
    if ABody is TFloriaJSBlockStmt then
    begin
      bodyBlock := TFloriaJSBlockStmt(ABody);
      for i := 0 to bodyBlock.GetStatementCount() - 1 do
        ValidateScopeStmt(bodyBlock.GetStatement(i), rootScope);
    end
    else
      ValidateScopeStmt(ABody, rootScope);
  finally
    rootScope := nil;
  end;

  compiler := TFloriaJSCompiler.Create();
  try
    subCode := TFloriaJSBytecode.Create(AName);
    subCode.IsArrow := AIsArrow;
    subCode.IsAsync := AIsAsync;
    subCode.IsAsyncGenerator := AIsAsyncGenerator;
    { Async bodies are executed as resumable generator-style state machines;
      await is the suspension point. }
    if AIsAsync then
      subCode.IsGenerator := True;
    subCode.IsStrict := strict;

    if AParams <> nil then
      for i := 0 to AParams.Count - 1 do
      begin
        pName := AParams[i];
        if pName = '' then
          pName := '$param' + IntToStr(i);
        subCode.AddArgument(pName);
      end;
    subCode.FunctionLength := FunctionParameterLength(AParams);

    compiler.FBytecode := subCode;
    compiler.FIsTopLevel := False;
    compiler.FIsStrictMode := strict;
    compiler.FResultLoc := -1;
    { A method body belongs to the class being compiled, so a private access
      inside it inherits the enclosing private scopes and class id counter. }
    compiler.FClassBrand := FClassBrand;
    compiler.FNextClassId := FNextClassId;
    for i := 0 to FPrivateScopeCount - 1 do
      compiler.PushPrivateScope(FPrivateScopes[i].Name, FPrivateScopes[i].Brand);
    subCode.ClassBrand := FClassBrand;
    subCode.ClassPrivateNames := FClassPrivateNames;
    compiler.FParamNames := AParams;
    compiler.CompileParametersPrologue(AParams);

    slotSafe := FunctionBodyCanUseSlots(ABody, AParams);
    fnNames := TStringList.Create();
    try
      if ABody is TFloriaJSBlockStmt then
      begin
        bodyBlock := TFloriaJSBlockStmt(ABody);
        for i := 0 to bodyBlock.GetStatementCount() - 1 do
          if bodyBlock.GetStatement(i) is TFloriaJSFunctionDecl then
          begin
            fnDecl := TFloriaJSFunctionDecl(bodyBlock.GetStatement(i));
            fnNames.Add(fnDecl.Name);
          end;
      end;

      varNames := TStringList.Create();
      try
        CollectVarNamesFromStmt(ABody, varNames);
        if slotSafe then
        begin
          { Parameters and var bindings live in frame slots. The VM still
            pushes the argument values into the first slots, so no environment
            mirror is needed. }
          compiler.FSlotNames := TStringList.Create();
          if AParams <> nil then
            for i := 0 to AParams.Count - 1 do
            begin
              pName := AParams[i];
              if (pName <> '') and (compiler.FSlotNames.IndexOf(pName) < 0) then
              begin
                compiler.FSlotNames.Add(pName);
                subCode.AddLocal(pName);
              end;
            end;
          for i := 0 to varNames.Count - 1 do
          begin
            vName := varNames[i];
            if (compiler.FSlotNames.IndexOf(vName) < 0) then
            begin
              compiler.FSlotNames.Add(vName);
              subCode.AddLocal(vName);
            end;
          end;
          subCode.LocalsInEnv := False;
          { Only a direct reference to `arguments` can observe it: there are
            no nested functions and no eval/with in a slot-safe body. }
          subCode.NeedsArguments := False;
        end
        else
          for i := 0 to varNames.Count - 1 do
          begin
            vName := varNames[i];
            if (fnNames.IndexOf(vName) < 0) and
               ((AParams = nil) or (AParams.IndexOf(vName) < 0)) then
              compiler.FBytecode.Emit(opDeclareVar, compiler.FBytecode.AddStringConstant(vName));
          end;
      finally
        varNames := nil;
      end;
    finally
      fnNames := nil;
    end;

    if ABody is TFloriaJSBlockStmt then
      compiler.CompileBlockStmt(TFloriaJSBlockStmt(ABody), True)
    else if ABody is TFloriaJSExprStmt then
    begin
      compiler.CompileExpr(TFloriaJSExprStmt(ABody).Expression);
      subCode.Emit(opReturn);
      Exit(subCode);
    end
    else
      compiler.CompileStmt(ABody);

    subCode.Emit(opUndefined);
    subCode.Emit(opReturn);
    Result := subCode;
  finally
    FNextClassId := compiler.FNextClassId;
    compiler := nil;
  end;
end;

procedure TFloriaJSCompiler.CompileStmt(AStmt: TFloriaJSStmtNode);
var
  exprStmt: TFloriaJSExprStmt;
begin
  if AStmt = nil then Exit;

  if AStmt is TFloriaJSExprStmt then
  begin
    exprStmt := TFloriaJSExprStmt(AStmt);
    CompileExpr(exprStmt.Expression);
    if FIsTopLevel then
      FBytecode.Emit(opSetLoc, FResultLoc)
    else
      FBytecode.Emit(opPop);
  end
  else if AStmt is TFloriaJSVarStmt then
    CompileVarStmt(TFloriaJSVarStmt(AStmt))
  else if AStmt is TFloriaJSBlockStmt then
    CompileBlockStmt(TFloriaJSBlockStmt(AStmt))
  else if AStmt is TFloriaJSIfStmt then
    CompileIfStmt(TFloriaJSIfStmt(AStmt))
  else if AStmt is TFloriaJSWhileStmt then
    CompileWhileStmt(TFloriaJSWhileStmt(AStmt))
  else if AStmt is TFloriaJSForStmt then
    CompileForStmt(TFloriaJSForStmt(AStmt))
  else if AStmt is TFloriaJSForInOfStmt then
    CompileForInOfStmt(TFloriaJSForInOfStmt(AStmt))
  else if AStmt is TFloriaJSSwitchStmt then
    CompileSwitchStmt(TFloriaJSSwitchStmt(AStmt))
  else if AStmt is TFloriaJSLabeledStmt then
    CompileLabeledStmt(TFloriaJSLabeledStmt(AStmt))
  else if AStmt is TFloriaJSReturnStmt then
    CompileReturnStmt(TFloriaJSReturnStmt(AStmt))
  else if AStmt is TFloriaJSTryStmt then
    CompileTryStmt(TFloriaJSTryStmt(AStmt))
  else if AStmt is TFloriaJSThrowStmt then
    CompileThrowStmt(TFloriaJSThrowStmt(AStmt))
  else if AStmt is TFloriaJSWithStmt then
    CompileWithStmt(TFloriaJSWithStmt(AStmt))
  else if AStmt is TFloriaJSDebuggerStmt then
  begin
    { `debugger` is a no-op in an embedded runtime: there is no host debugger
      to break into, and it must not be treated as an identifier. }
  end
  else if AStmt is TFloriaJSBreakStmt then
    CompileBreakStmt(TFloriaJSBreakStmt(AStmt))
  else if AStmt is TFloriaJSContinueStmt then
    CompileContinueStmt(TFloriaJSContinueStmt(AStmt))
  else if AStmt is TFloriaJSFunctionDecl then
    CompileFunctionDecl(TFloriaJSFunctionDecl(AStmt));
end;

procedure TFloriaJSCompiler.CompileExpr(AExpr: TFloriaJSExprNode);
begin
  if AExpr = nil then
  begin
    FBytecode.Emit(opUndefined);
    Exit;
  end;

  if AExpr is TFloriaJSLiteralExpr then
    CompileLiteralExpr(TFloriaJSLiteralExpr(AExpr))
  else if (AExpr is TFloriaJSIdentifierExpr) and
          (TFloriaJSIdentifierExpr(AExpr).Name = 'new.target') then
    FBytecode.Emit(opNewTarget, 0, AExpr.Line)
  else if AExpr is TFloriaJSIdentifierExpr then
    CompileIdentifierExpr(TFloriaJSIdentifierExpr(AExpr))
  else if AExpr is TFloriaJSUnaryExpr then
    CompileUnaryExpr(TFloriaJSUnaryExpr(AExpr))
  else if AExpr is TFloriaJSBinaryExpr then
    CompileBinaryExpr(TFloriaJSBinaryExpr(AExpr))
  else if AExpr is TFloriaJSAssignExpr then
    CompileAssignExpr(TFloriaJSAssignExpr(AExpr))
  else if AExpr is TFloriaJSConditionalExpr then
    CompileConditionalExpr(TFloriaJSConditionalExpr(AExpr))
  else if AExpr is TFloriaJSMemberExpr then
  begin
    if ContainsOptionalChain(AExpr) then
      CompileOptionalChain(AExpr)
    else
      CompileMemberExpr(TFloriaJSMemberExpr(AExpr));
  end
  else if AExpr is TFloriaJSCallExpr then
  begin
    if ContainsOptionalChain(AExpr) then
      CompileOptionalChain(AExpr)
    else
      CompileCallExpr(TFloriaJSCallExpr(AExpr));
  end
  else if AExpr is TFloriaJSObjectExpr then
    CompileObjectExpr(TFloriaJSObjectExpr(AExpr))
  else if AExpr is TFloriaJSArrayExpr then
    CompileArrayExpr(TFloriaJSArrayExpr(AExpr))
  else if AExpr is TFloriaJSFunctionExpr then
    CompileFunctionExpr(TFloriaJSFunctionExpr(AExpr))
  else if AExpr is TFloriaJSClassNode then
    CompileClassExpr(TFloriaJSClassNode(AExpr))
  else if AExpr is TFloriaJSTaggedTemplateExpr then
    CompileTaggedTemplate(TFloriaJSTaggedTemplateExpr(AExpr))
  else if AExpr is TFloriaJSSpreadExpr then
    CompileExpr(TFloriaJSSpreadExpr(AExpr).Expression)
  else if AExpr is TFloriaJSGroupExpr then
    CompileExpr(TFloriaJSGroupExpr(AExpr).Expression)
  else
    FBytecode.Emit(opUndefined);
end;

procedure TFloriaJSCompiler.CompileLiteralExpr(ALit: TFloriaJSLiteralExpr);
begin
  if FIsStrictMode and ALit.IsLegacyOctal then
    raise EFloriaJSCompileError.Create('SyntaxError: Octal literals are not allowed in strict mode');
  if FIsStrictMode and ALit.IsLegacyOctalEscape then
    raise EFloriaJSCompileError.Create('SyntaxError: Octal escape sequences are not allowed in strict mode');
  case ALit.ValueType of
    fjstNull:
      FBytecode.Emit(opNull, 0, ALit.Line);
    fjstUndefined:
      FBytecode.Emit(opUndefined, 0, ALit.Line);
    fjstBoolean:
      begin
        if ALit.BoolVal then
          FBytecode.Emit(opTrue, 0, ALit.Line)
        else
          FBytecode.Emit(opFalse, 0, ALit.Line);
      end;
    fjstBigInt:
      FBytecode.Emit(opConst, FBytecode.AddConstant(JSMakeBigInt(ALit.StringVal)), ALit.Line);
    fjstNumber:
      begin
        if ALit.NumberVal = 0.0 then
          FBytecode.Emit(opZero, 0, ALit.Line)
        else if ALit.NumberVal = 1.0 then
          FBytecode.Emit(opOne, 0, ALit.Line)
        else
          FBytecode.Emit(opConst, FBytecode.AddNumberConstant(ALit.NumberVal), ALit.Line);
      end;
    fjstString:
      FBytecode.Emit(opConst, FBytecode.AddStringConstant(ALit.StringVal), ALit.Line);
  end;
end;

procedure TFloriaJSCompiler.CompileIdentifierExpr(AIdent: TFloriaJSIdentifierExpr);
var
  locIdx: Int32;
begin
  if FIsStrictMode and
     ((AIdent.Name = 'implements') or (AIdent.Name = 'interface') or
      (AIdent.Name = 'package') or (AIdent.Name = 'private') or
      (AIdent.Name = 'protected') or (AIdent.Name = 'public') or
      (AIdent.Name = 'static') or (AIdent.Name = 'yield') or
      (AIdent.Name = 'let')) then
    raise EFloriaJSCompileError.Create('SyntaxError: Unexpected reserved word in strict mode');
  if AIdent.Name = 'arguments' then
    FBytecode.NeedsArguments := True;
  if AIdent.Name = 'undefined' then
    FBytecode.Emit(opUndefined, 0, AIdent.Line)
  else if AIdent.Name = 'NaN' then
    FBytecode.Emit(opConst, FBytecode.AddConstant(JSMakeNumber(JSNaN())), AIdent.Line)
  else if AIdent.Name = 'Infinity' then
    FBytecode.Emit(opConst, FBytecode.AddConstant(JSMakeNumber(JSInfinity())), AIdent.Line)
  else if IsSlotName(AIdent.Name) then
  begin
    locIdx := SlotIndex(AIdent.Name);
    if locIdx >= 0 then
      FBytecode.Emit(opLoadLoc, locIdx, AIdent.Line)
    else
      FBytecode.Emit(opLoadEnv, FBytecode.AddStringConstant(AIdent.Name), AIdent.Line);
  end
  else
    FBytecode.Emit(opLoadEnv, FBytecode.AddStringConstant(AIdent.Name), AIdent.Line);
end;

procedure TFloriaJSCompiler.CompileUnaryExpr(AUnary: TFloriaJSUnaryExpr);
var
  member: TFloriaJSMemberExpr;
  ident: TFloriaJSIdentifierExpr;
  targetNode: TFloriaJSExprNode;
  locIdx, nameIdx, tmpLoc: Int32;
begin
  { Parentheses are transparent for references: (a)++ and delete (a.b)
    must target the same binding/property as a++ and delete a.b. }
  targetNode := AUnary.Operand;
  while targetNode is TFloriaJSGroupExpr do
    targetNode := TFloriaJSGroupExpr(targetNode).Expression;

  case AUnary.Op of
    tkMinus:
      begin
        CompileExpr(AUnary.Operand);
        FBytecode.Emit(opNeg, 0, AUnary.Line);
      end;
    tkPlus:
      begin
        CompileExpr(AUnary.Operand);
        FBytecode.Emit(opPos, 0, AUnary.Line);
      end;
    tkNot:
      begin
        CompileExpr(AUnary.Operand);
        FBytecode.Emit(opNot, 0, AUnary.Line);
      end;
    tkBitNot:
      begin
        CompileExpr(AUnary.Operand);
        FBytecode.Emit(opBitNot, 0, AUnary.Line);
      end;
    tkTypeof:
      begin
        if AUnary.Operand is TFloriaJSIdentifierExpr then
        begin
          ident := TFloriaJSIdentifierExpr(AUnary.Operand);
          if ident.Name = 'undefined' then
            FBytecode.Emit(opUndefined, 0, ident.Line)
          else if ident.Name = 'NaN' then
            FBytecode.Emit(opConst, FBytecode.AddConstant(JSMakeNumber(JSNaN())), ident.Line)
          else if ident.Name = 'Infinity' then
            FBytecode.Emit(opConst, FBytecode.AddConstant(JSMakeNumber(JSInfinity())), ident.Line)
          else if IsSlotName(ident.Name) then
          begin
            locIdx := SlotIndex(ident.Name);
            if locIdx >= 0 then
              FBytecode.Emit(opLoadLoc, locIdx, ident.Line)
            else
              FBytecode.Emit(opLoadEnvQuiet, FBytecode.AddStringConstant(ident.Name), ident.Line);
          end
          else
            FBytecode.Emit(opLoadEnvQuiet, FBytecode.AddStringConstant(ident.Name), ident.Line);
        end
        else
          CompileExpr(AUnary.Operand);
        FBytecode.Emit(opTypeOf, 0, AUnary.Line);
      end;
    tkYield:
      begin
        { `yield* iterable` delegates: iterate the operand and re-yield each
          value. The inner node is the marker produced by the parser. }
        if (AUnary.Operand is TFloriaJSUnaryExpr) and
           (TFloriaJSUnaryExpr(AUnary.Operand).Op = tkMultiply) then
        begin
          CompileYieldStar(TFloriaJSUnaryExpr(AUnary.Operand).Operand, AUnary.Line);
        end
        else
        begin
          { The yielded value is popped by opYield; the sent value is pushed
            back in its place when the generator resumes. }
          CompileExpr(AUnary.Operand);
          FBytecode.Emit(opYield, 0, AUnary.Line);
        end;
      end;
    tkVoid:
      begin
        { `void expr` evaluates the operand for its side effects and discards
          the result, yielding undefined. }
        CompileExpr(AUnary.Operand);
        FBytecode.Emit(opVoid, 0, AUnary.Line);
      end;
    tkAwait:
      begin
        CompileExpr(AUnary.Operand);
        FBytecode.Emit(opAwait, 0, AUnary.Line);
      end;
    tkDelete:
      begin
        if targetNode is TFloriaJSMemberExpr then
        begin
          member := TFloriaJSMemberExpr(targetNode);
          CompileExpr(member.Target);
          if member.Computed then
            CompileExpr(member.PropertyExpr)
          else
            FBytecode.Emit(opConst, FBytecode.AddStringConstant(member.PropertyName));
          FBytecode.Emit(opDeleteProp, 0, AUnary.Line);
        end
        else if targetNode is TFloriaJSIdentifierExpr then
        begin
          if FIsStrictMode then
            raise EFloriaJSCompileError.Create('SyntaxError: Delete of an unqualified identifier in strict mode');
          { A bare identifier is a binding, not a property: it must not be read,
            because an undeclared name is not an error here. Declared bindings
            are non-deletable (false) and unknown names answer true. }
          if IsSlotName(TFloriaJSIdentifierExpr(targetNode).Name) then
            FBytecode.Emit(opFalse, 0, AUnary.Line)
          else
            FBytecode.Emit(opDeleteEnv,
              FBytecode.AddStringConstant(TFloriaJSIdentifierExpr(targetNode).Name),
              AUnary.Line);
        end
        else
        begin
          { `delete <non-reference>` evaluates the operand and is always true. }
          CompileExpr(targetNode);
          FBytecode.Emit(opPop);
          FBytecode.Emit(opTrue, 0, AUnary.Line);
        end;
      end;
    tkPlusPlus, tkMinusMinus:
      begin
        { The parser rejects this earlier; keep a compiler guard for ASTs built
          programmatically. }
        if ContainsOptionalChain(targetNode) then
        begin
          if AUnary.IsPrefix then
            raise EFloriaJSCompileError.Create('SyntaxError: Invalid left-hand side in prefix operation')
          else
            raise EFloriaJSCompileError.Create('SyntaxError: Invalid left-hand side in postfix operation');
        end;

        if targetNode is TFloriaJSIdentifierExpr then
        begin
          ident := TFloriaJSIdentifierExpr(targetNode);
          CheckStrictRestrictedName(ident.Name, FIsStrictMode);
          if IsSlotName(ident.Name) then
          begin
            locIdx := SlotIndex(ident.Name);
            if AUnary.IsPrefix then
            begin
              if locIdx >= 0 then
                FBytecode.Emit(opLoadLoc, locIdx, AUnary.Line)
              else
                FBytecode.Emit(opLoadEnv, FBytecode.AddStringConstant(ident.Name), AUnary.Line);
              FBytecode.Emit(opOne, 0, AUnary.Line);
              if AUnary.Op = tkPlusPlus then
                FBytecode.Emit(opAdd, 0, AUnary.Line)
              else
                FBytecode.Emit(opSub, 0, AUnary.Line);
              if locIdx >= 0 then
                FBytecode.Emit(opStoreLoc, locIdx, AUnary.Line)
              else
                FBytecode.Emit(opStoreEnv, FBytecode.AddStringConstant(ident.Name), AUnary.Line);
            end
            else
            begin
              if locIdx >= 0 then
                FBytecode.Emit(opLoadLoc, locIdx, AUnary.Line)
              else
                FBytecode.Emit(opLoadEnv, FBytecode.AddStringConstant(ident.Name), AUnary.Line);
              FBytecode.Emit(opDup);
              FBytecode.Emit(opOne, 0, AUnary.Line);
              if AUnary.Op = tkPlusPlus then
                FBytecode.Emit(opAdd, 0, AUnary.Line)
              else
                FBytecode.Emit(opSub, 0, AUnary.Line);
              if locIdx >= 0 then
                FBytecode.Emit(opStoreLoc, locIdx, AUnary.Line)
              else
                FBytecode.Emit(opStoreEnv, FBytecode.AddStringConstant(ident.Name), AUnary.Line);
              FBytecode.Emit(opPop);
            end;
          end
          else
          begin
            nameIdx := FBytecode.AddStringConstant(ident.Name);
            if AUnary.IsPrefix then
            begin
              FBytecode.Emit(opLoadEnv, nameIdx, AUnary.Line);
              FBytecode.Emit(opOne, 0, AUnary.Line);
              if AUnary.Op = tkPlusPlus then
                FBytecode.Emit(opAdd, 0, AUnary.Line)
              else
                FBytecode.Emit(opSub, 0, AUnary.Line);
              FBytecode.Emit(opStoreEnv, nameIdx, AUnary.Line);
            end
            else
            begin
              FBytecode.Emit(opLoadEnv, nameIdx, AUnary.Line);
              FBytecode.Emit(opDup);
              FBytecode.Emit(opOne, 0, AUnary.Line);
              if AUnary.Op = tkPlusPlus then
                FBytecode.Emit(opAdd, 0, AUnary.Line)
              else
                FBytecode.Emit(opSub, 0, AUnary.Line);
              FBytecode.Emit(opStoreEnv, nameIdx, AUnary.Line);
              FBytecode.Emit(opPop);
            end;
          end;
        end
        else if targetNode is TFloriaJSMemberExpr then
        begin
          member := TFloriaJSMemberExpr(targetNode);
          CompileExpr(member.Target); // Stack: [Target]
          if not member.Computed then
          begin
            nameIdx := FBytecode.AddStringConstant(member.PropertyName);
            FBytecode.Emit(opDup); // [Target, Target]
            FBytecode.Emit(opGetPropNamed, nameIdx, AUnary.Line); // [Target, Val]
            if AUnary.IsPrefix then
            begin
              FBytecode.Emit(opOne, 0, AUnary.Line);
              if AUnary.Op = tkPlusPlus then
                FBytecode.Emit(opAdd, 0, AUnary.Line)
              else
                FBytecode.Emit(opSub, 0, AUnary.Line);
              FBytecode.Emit(opSetPropNamed, nameIdx, AUnary.Line);
            end
            else
            begin
              FBytecode.Emit(opDup); // [Target, Val, Val]
              tmpLoc := FBytecode.AddLocal('$postfix');
              FBytecode.Emit(opSetLoc, tmpLoc); // [Target, Val]
              FBytecode.Emit(opOne, 0, AUnary.Line);
              if AUnary.Op = tkPlusPlus then
                FBytecode.Emit(opAdd, 0, AUnary.Line)
              else
                FBytecode.Emit(opSub, 0, AUnary.Line);
              FBytecode.Emit(opSetPropNamed, nameIdx, AUnary.Line); // [newVal]
              FBytecode.Emit(opPop); // []
              FBytecode.Emit(opLoadLoc, tmpLoc); // [origVal]
            end;
          end
          else
          begin
            CompileExpr(member.PropertyExpr); // [Target, Prop]
            FBytecode.Emit(opDup2); // [Target, Prop, Target, Prop]
            FBytecode.Emit(opGetProp, 0, AUnary.Line); // [Target, Prop, Val]
            if AUnary.IsPrefix then
            begin
              FBytecode.Emit(opOne, 0, AUnary.Line);
              if AUnary.Op = tkPlusPlus then
                FBytecode.Emit(opAdd, 0, AUnary.Line)
              else
                FBytecode.Emit(opSub, 0, AUnary.Line);
              FBytecode.Emit(opSetProp, 0, AUnary.Line);
            end
            else
            begin
              FBytecode.Emit(opDup); // [Target, Prop, Val, Val]
              tmpLoc := FBytecode.AddLocal('$postfix');
              FBytecode.Emit(opSetLoc, tmpLoc); // [Target, Prop, Val]
              FBytecode.Emit(opOne, 0, AUnary.Line);
              if AUnary.Op = tkPlusPlus then
                FBytecode.Emit(opAdd, 0, AUnary.Line)
              else
                FBytecode.Emit(opSub, 0, AUnary.Line);
              FBytecode.Emit(opSetProp, 0, AUnary.Line);
              FBytecode.Emit(opPop);
              FBytecode.Emit(opLoadLoc, tmpLoc);
            end;
          end;
        end;
      end;
  else
    CompileExpr(AUnary.Operand);
  end;
end;

procedure TFloriaJSCompiler.CompileBinaryExpr(ABin: TFloriaJSBinaryExpr);
var
  jumpIdx: Int32;
begin
  // Short-circuit logicals
  if ABin.Op = tkAnd then
  begin
    CompileExpr(ABin.Left);
    jumpIdx := FBytecode.Emit(opJumpIfFalseyPeek, 0, ABin.Line);
    CompileExpr(ABin.Right);
    FBytecode.PatchJump(jumpIdx, FBytecode.CurrentIP());
    Exit;
  end;

  if ABin.Op = tkOr then
  begin
    CompileExpr(ABin.Left);
    jumpIdx := FBytecode.Emit(opJumpIfTruthyPeek, 0, ABin.Line);
    CompileExpr(ABin.Right);
    FBytecode.PatchJump(jumpIdx, FBytecode.CurrentIP());
    Exit;
  end;

  if ABin.Op = tkNullish then
  begin
    CompileExpr(ABin.Left);
    jumpIdx := FBytecode.Emit(opJumpIfNullish, 0, ABin.Line);
    CompileExpr(ABin.Right);
    FBytecode.PatchJump(jumpIdx, FBytecode.CurrentIP());
    Exit;
  end;

  if ABin.Op = tkComma then
  begin
    CompileExpr(ABin.Left);
    FBytecode.Emit(opPop);
    CompileExpr(ABin.Right);
    Exit;
  end;

  { `#x in obj`: the left side is a private name, not a value. The check asks
    whether obj carries this class's brand, so the name itself is not
    evaluated. }
  if (ABin.Op = tkIn) and (ABin.Left is TFloriaJSIdentifierExpr) and
     (Length(TFloriaJSIdentifierExpr(ABin.Left).Name) > 0) and
     (TFloriaJSIdentifierExpr(ABin.Left).Name[0] = Ord('#')) then
  begin
    CompileExpr(ABin.Right);
    FBytecode.Emit(opPrivateIn, FBytecode.AddStringConstant(
      ResolvePrivateKey(TFloriaJSIdentifierExpr(ABin.Left).Name)), ABin.Line);
    Exit;
  end;

  // Standard binary operators
  CompileExpr(ABin.Left);
  CompileExpr(ABin.Right);

  case ABin.Op of
    tkPlus:               FBytecode.Emit(opAdd, 0, ABin.Line);
    tkMinus:              FBytecode.Emit(opSub, 0, ABin.Line);
    tkMultiply:           FBytecode.Emit(opMul, 0, ABin.Line);
    tkDivide:             FBytecode.Emit(opDiv, 0, ABin.Line);
    tkModulo:             FBytecode.Emit(opMod, 0, ABin.Line);
    tkPower:              FBytecode.Emit(opPower, 0, ABin.Line);
    tkEqual:              FBytecode.Emit(opEq, 0, ABin.Line);
    tkStrictEqual:        FBytecode.Emit(opStrictEq, 0, ABin.Line);
    tkNotEqual:           FBytecode.Emit(opNotEq, 0, ABin.Line);
    tkStrictNotEqual:     FBytecode.Emit(opStrictNotEq, 0, ABin.Line);
    tkLessThan:           FBytecode.Emit(opLt, 0, ABin.Line);
    tkLessEqual:          FBytecode.Emit(opLe, 0, ABin.Line);
    tkGreaterThan:        FBytecode.Emit(opGt, 0, ABin.Line);
    tkGreaterEqual:       FBytecode.Emit(opGe, 0, ABin.Line);
    tkIn:                 FBytecode.Emit(opIn, 0, ABin.Line);
    tkInstanceof:         FBytecode.Emit(opInstanceOf, 0, ABin.Line);
    tkBitAnd:             FBytecode.Emit(opBitAnd, 0, ABin.Line);
    tkBitOr:              FBytecode.Emit(opBitOr, 0, ABin.Line);
    tkBitXor:             FBytecode.Emit(opBitXor, 0, ABin.Line);
    tkShiftLeft:          FBytecode.Emit(opShl, 0, ABin.Line);
    tkShiftRight:         FBytecode.Emit(opShr, 0, ABin.Line);
    tkShiftRightUnsigned: FBytecode.Emit(opSar, 0, ABin.Line);
  end;
end;

procedure TFloriaJSCompiler.CompileAssignExpr(AAssign: TFloriaJSAssignExpr);
var
  targetNode: TFloriaJSExprNode;
  ident: TFloriaJSIdentifierExpr;
  member: TFloriaJSMemberExpr;
  locIdx, nameIdx, jumpSkip, jumpDone: Int32;
begin
  targetNode := AAssign.Target;
  while targetNode is TFloriaJSGroupExpr do
    targetNode := TFloriaJSGroupExpr(targetNode).Expression;

  if ContainsOptionalChain(targetNode) then
    raise EFloriaJSCompileError.Create('SyntaxError: Invalid left-hand side in assignment');

  if targetNode is TFloriaJSIdentifierExpr then
  begin
    ident := TFloriaJSIdentifierExpr(targetNode);
    CheckStrictRestrictedName(ident.Name, FIsStrictMode);

    if IsSlotName(ident.Name) then
    begin
      locIdx := SlotIndex(ident.Name);

      if AAssign.Op in [tkNullishAssign, tkAndAssign, tkOrAssign] then
      begin
        if locIdx >= 0 then
          FBytecode.Emit(opLoadLoc, locIdx)
        else
          FBytecode.Emit(opLoadEnv, FBytecode.AddStringConstant(ident.Name));

        jumpSkip := FBytecode.Emit(ShortCircuitAssignJump(AAssign.Op), 0, AAssign.Line);
        CompileExpr(AAssign.Value);
        if locIdx >= 0 then
          FBytecode.Emit(opStoreLoc, locIdx, AAssign.Line)
        else
          FBytecode.Emit(opStoreEnv, FBytecode.AddStringConstant(ident.Name), AAssign.Line);
        FBytecode.PatchJump(jumpSkip, FBytecode.CurrentIP());
      end
      else if AAssign.Op <> tkAssign then
      begin
        if locIdx >= 0 then
          FBytecode.Emit(opLoadLoc, locIdx)
        else
          FBytecode.Emit(opLoadEnv, FBytecode.AddStringConstant(ident.Name));

        CompileExpr(AAssign.Value);
        case AAssign.Op of
          tkPlusAssign:     FBytecode.Emit(opAdd);
          tkMinusAssign:    FBytecode.Emit(opSub);
          tkMultiplyAssign: FBytecode.Emit(opMul);
          tkDivideAssign:   FBytecode.Emit(opDiv);
          tkModuloAssign:   FBytecode.Emit(opMod);
          tkPowerAssign:    FBytecode.Emit(opPower);
          tkBitAndAssign:   FBytecode.Emit(opBitAnd);
          tkBitOrAssign:    FBytecode.Emit(opBitOr);
          tkBitXorAssign:   FBytecode.Emit(opBitXor);
          tkShiftLeftAssign: FBytecode.Emit(opShl);
          tkShiftRightAssign: FBytecode.Emit(opShr);
          tkShiftRightUnsignedAssign: FBytecode.Emit(opSar);
        end;

        if locIdx >= 0 then
          FBytecode.Emit(opStoreLoc, locIdx, AAssign.Line)
        else
          FBytecode.Emit(opStoreEnv, FBytecode.AddStringConstant(ident.Name), AAssign.Line);
      end
      else
      begin
        CompileExpr(AAssign.Value);
        if locIdx >= 0 then
          FBytecode.Emit(opStoreLoc, locIdx, AAssign.Line)
        else
          FBytecode.Emit(opStoreEnv, FBytecode.AddStringConstant(ident.Name), AAssign.Line);
      end;
    end
    else
    begin
      nameIdx := FBytecode.AddStringConstant(ident.Name);

      if AAssign.Op in [tkNullishAssign, tkAndAssign, tkOrAssign] then
      begin
        FBytecode.Emit(opLoadEnv, nameIdx);
        jumpSkip := FBytecode.Emit(ShortCircuitAssignJump(AAssign.Op), 0, AAssign.Line);
        CompileExpr(AAssign.Value);
        FBytecode.Emit(opStoreEnv, nameIdx, AAssign.Line);
        FBytecode.PatchJump(jumpSkip, FBytecode.CurrentIP());
      end
      else if AAssign.Op <> tkAssign then
      begin
        FBytecode.Emit(opLoadEnv, nameIdx);
        CompileExpr(AAssign.Value);
        case AAssign.Op of
          tkPlusAssign:     FBytecode.Emit(opAdd);
          tkMinusAssign:    FBytecode.Emit(opSub);
          tkMultiplyAssign: FBytecode.Emit(opMul);
          tkDivideAssign:   FBytecode.Emit(opDiv);
          tkModuloAssign:   FBytecode.Emit(opMod);
          tkPowerAssign:    FBytecode.Emit(opPower);
          tkBitAndAssign:   FBytecode.Emit(opBitAnd);
          tkBitOrAssign:    FBytecode.Emit(opBitOr);
          tkBitXorAssign:   FBytecode.Emit(opBitXor);
          tkShiftLeftAssign: FBytecode.Emit(opShl);
          tkShiftRightAssign: FBytecode.Emit(opShr);
          tkShiftRightUnsignedAssign: FBytecode.Emit(opSar);
        end;
        FBytecode.Emit(opStoreEnv, nameIdx, AAssign.Line);
      end
      else
      begin
        CompileExpr(AAssign.Value);
        FBytecode.Emit(opStoreEnv, nameIdx, AAssign.Line);
      end;
    end;
  end
  else if targetNode is TFloriaJSMemberExpr then
  begin
    member := TFloriaJSMemberExpr(targetNode);
    CompileExpr(member.Target);

    if member.Computed then
    begin
      CompileExpr(member.PropertyExpr);

      if AAssign.Op in [tkNullishAssign, tkAndAssign, tkOrAssign] then
      begin
        FBytecode.Emit(opDup2);
        FBytecode.Emit(opGetProp, 0, AAssign.Line);
        jumpSkip := FBytecode.Emit(ShortCircuitAssignJump(AAssign.Op), 0, AAssign.Line);
        CompileExpr(AAssign.Value);
        FBytecode.Emit(opSetProp, 0, AAssign.Line);
        jumpDone := FBytecode.Emit(opJump, 0, AAssign.Line);
        FBytecode.PatchJump(jumpSkip, FBytecode.CurrentIP());
        FBytecode.Emit(opSwap);
        FBytecode.Emit(opPop);
        FBytecode.Emit(opSwap);
        FBytecode.Emit(opPop);
        FBytecode.PatchJump(jumpDone, FBytecode.CurrentIP());
      end
      else if AAssign.Op <> tkAssign then
      begin
        FBytecode.Emit(opDup2);
        FBytecode.Emit(opGetProp, 0, AAssign.Line);
        CompileExpr(AAssign.Value);
        case AAssign.Op of
          tkPlusAssign:     FBytecode.Emit(opAdd);
          tkMinusAssign:    FBytecode.Emit(opSub);
          tkMultiplyAssign: FBytecode.Emit(opMul);
          tkDivideAssign:   FBytecode.Emit(opDiv);
          tkModuloAssign:   FBytecode.Emit(opMod);
          tkPowerAssign:    FBytecode.Emit(opPower);
          tkBitAndAssign:   FBytecode.Emit(opBitAnd);
          tkBitOrAssign:    FBytecode.Emit(opBitOr);
          tkBitXorAssign:   FBytecode.Emit(opBitXor);
          tkShiftLeftAssign: FBytecode.Emit(opShl);
          tkShiftRightAssign: FBytecode.Emit(opShr);
          tkShiftRightUnsignedAssign: FBytecode.Emit(opSar);
        end;
        FBytecode.Emit(opSetProp, 0, AAssign.Line);
      end
      else
      begin
        CompileExpr(AAssign.Value);
        FBytecode.Emit(opSetProp, 0, AAssign.Line);
      end;
    end
    else if member.IsPrivate then
    begin
      if AAssign.PrivateDefineKind > 0 then
        nameIdx := FBytecode.AddStringConstant(
          PrivateKey(FClassBrand, member.PropertyName))
      else
        nameIdx := FBytecode.AddStringConstant(
          ResolvePrivateKey(member.PropertyName));

      if AAssign.Op in [tkNullishAssign, tkAndAssign, tkOrAssign] then
      begin
        FBytecode.Emit(opDup);
        FBytecode.Emit(opGetPrivate, nameIdx, AAssign.Line);
        jumpSkip := FBytecode.Emit(ShortCircuitAssignJump(AAssign.Op), 0, AAssign.Line);
        CompileExpr(AAssign.Value);
        FBytecode.Emit(opSetPrivate, nameIdx, AAssign.Line);
        jumpDone := FBytecode.Emit(opJump, 0, AAssign.Line);
        FBytecode.PatchJump(jumpSkip, FBytecode.CurrentIP());
        FBytecode.Emit(opSwap);
        FBytecode.Emit(opPop);
        FBytecode.PatchJump(jumpDone, FBytecode.CurrentIP());
      end
      else if AAssign.Op <> tkAssign then
      begin
        FBytecode.Emit(opDup);
        FBytecode.Emit(opGetPrivate, nameIdx, AAssign.Line);
        CompileExpr(AAssign.Value);
        case AAssign.Op of
          tkPlusAssign:     FBytecode.Emit(opAdd);
          tkMinusAssign:    FBytecode.Emit(opSub);
          tkMultiplyAssign: FBytecode.Emit(opMul);
          tkDivideAssign:   FBytecode.Emit(opDiv);
          tkModuloAssign:   FBytecode.Emit(opMod);
          tkPowerAssign:    FBytecode.Emit(opPower);
          tkBitAndAssign:   FBytecode.Emit(opBitAnd);
          tkBitOrAssign:    FBytecode.Emit(opBitOr);
          tkBitXorAssign:   FBytecode.Emit(opBitXor);
          tkShiftLeftAssign: FBytecode.Emit(opShl);
          tkShiftRightAssign: FBytecode.Emit(opShr);
          tkShiftRightUnsignedAssign: FBytecode.Emit(opSar);
        end;
        FBytecode.Emit(opSetPrivate, nameIdx, AAssign.Line);
      end
      else if AAssign.PrivateDefineKind > 0 then
      begin
        CompileExpr(AAssign.Value);
        case AAssign.PrivateDefineKind of
          2: FBytecode.Emit(opDefinePrivateMethod, nameIdx, AAssign.Line);
          3: FBytecode.Emit(opDefinePrivateGetter, nameIdx, AAssign.Line);
          4: FBytecode.Emit(opDefinePrivateSetter, nameIdx, AAssign.Line);
        else
          FBytecode.Emit(opDefinePrivate, nameIdx, AAssign.Line);
        end;
        FBytecode.Emit(opUndefined, 0, AAssign.Line);
      end
      else
      begin
        CompileExpr(AAssign.Value);
        FBytecode.Emit(opSetPrivate, nameIdx, AAssign.Line);
      end;
    end
    else
    begin
      nameIdx := FBytecode.AddStringConstant(member.PropertyName);

      if AAssign.Op in [tkNullishAssign, tkAndAssign, tkOrAssign] then
      begin
        FBytecode.Emit(opDup);
        FBytecode.Emit(opGetPropNamed, nameIdx, AAssign.Line);
        jumpSkip := FBytecode.Emit(ShortCircuitAssignJump(AAssign.Op), 0, AAssign.Line);
        CompileExpr(AAssign.Value);
        FBytecode.Emit(opSetPropNamed, nameIdx, AAssign.Line);
        jumpDone := FBytecode.Emit(opJump, 0, AAssign.Line);
        FBytecode.PatchJump(jumpSkip, FBytecode.CurrentIP());
        FBytecode.Emit(opSwap);
        FBytecode.Emit(opPop);
        FBytecode.PatchJump(jumpDone, FBytecode.CurrentIP());
      end
      else if AAssign.Op <> tkAssign then
      begin
        FBytecode.Emit(opDup);
        FBytecode.Emit(opGetPropNamed, nameIdx, AAssign.Line);
        CompileExpr(AAssign.Value);
        case AAssign.Op of
          tkPlusAssign:     FBytecode.Emit(opAdd);
          tkMinusAssign:    FBytecode.Emit(opSub);
          tkMultiplyAssign: FBytecode.Emit(opMul);
          tkDivideAssign:   FBytecode.Emit(opDiv);
          tkModuloAssign:   FBytecode.Emit(opMod);
          tkPowerAssign:    FBytecode.Emit(opPower);
          tkBitAndAssign:   FBytecode.Emit(opBitAnd);
          tkBitOrAssign:    FBytecode.Emit(opBitOr);
          tkBitXorAssign:   FBytecode.Emit(opBitXor);
          tkShiftLeftAssign: FBytecode.Emit(opShl);
          tkShiftRightAssign: FBytecode.Emit(opShr);
          tkShiftRightUnsignedAssign: FBytecode.Emit(opSar);
        end;
        FBytecode.Emit(opSetPropNamed, nameIdx, AAssign.Line);
      end
      else
      begin
        CompileExpr(AAssign.Value);
        FBytecode.Emit(opSetPropNamed, nameIdx, AAssign.Line);
      end;
    end;
  end
  else if (targetNode is TFloriaJSArrayExpr) or (targetNode is TFloriaJSObjectExpr) then
  begin
    if AAssign.Op <> tkAssign then
      raise EFloriaJSCompileError.Create('SyntaxError: Invalid left-hand side in assignment');

    CompileExpr(AAssign.Value);
    FBytecode.Emit(opDup);
    CompileDestructuring(targetNode, tkAssign);
  end
  else
    { Anything else is not a reference. Without this the compiler emitted
      nothing and the expression silently evaluated to undefined, so `1 += 2`
      and `(a + b) = 1` looked like they succeeded. }
    raise EFloriaJSCompileError.Create('SyntaxError: Invalid left-hand side in assignment');
end;

procedure TFloriaJSCompiler.CompileConditionalExpr(ACond: TFloriaJSConditionalExpr);
var
  elseJump, endJump: Int32;
begin
  CompileExpr(ACond.Condition);
  elseJump := FBytecode.Emit(opJumpIfFalse, 0, ACond.Line);

  CompileExpr(ACond.Consequent);
  endJump := FBytecode.Emit(opJump, 0);

  FBytecode.PatchJump(elseJump, FBytecode.CurrentIP());
  CompileExpr(ACond.Alternate);
  FBytecode.PatchJump(endJump, FBytecode.CurrentIP());
end;

procedure TFloriaJSCompiler.CompileMemberExpr(AMember: TFloriaJSMemberExpr);
var
  target: TFloriaJSExprNode;
begin
  { `super.prop` reads the base prototype in an instance member and the base
    constructor in a static one; `$superProto` holds the right object. }
  target := AMember.Target;
  if (target is TFloriaJSIdentifierExpr) and
     (TFloriaJSIdentifierExpr(target).Name = 'super') then
    FBytecode.Emit(opLoadEnv, FBytecode.AddStringConstant('$superProto'))
  else
    CompileExpr(target);

  if AMember.IsOptional then
  begin
    if AMember.Computed then
    begin
      CompileExpr(AMember.PropertyExpr);
      FBytecode.Emit(opGetPropOptional, 0, AMember.Line);
    end
    else if AMember.IsPrivate then
      FBytecode.Emit(opGetPrivate,
        FBytecode.AddStringConstant(ResolvePrivateKey(AMember.PropertyName)),
        AMember.Line)
    else
      FBytecode.Emit(opGetPropNamedOpt, FBytecode.AddStringConstant(AMember.PropertyName), AMember.Line);
  end
  else
  begin
    if AMember.Computed then
    begin
      CompileExpr(AMember.PropertyExpr);
      FBytecode.Emit(opGetProp, 0, AMember.Line);
    end
    else if AMember.IsPrivate then
      FBytecode.Emit(opGetPrivate,
        FBytecode.AddStringConstant(ResolvePrivateKey(AMember.PropertyName)),
        AMember.Line)
    else
      FBytecode.Emit(opGetPropNamed, FBytecode.AddStringConstant(AMember.PropertyName), AMember.Line);
  end;
end;

procedure TFloriaJSCompiler.CompileCallArgsAndInvoke(ACall: TFloriaJSCallExpr; ADirectEval: Boolean);
var
  arg: TFloriaJSExprNode;
  i, count: Int32;
  hasSpread: Boolean;
begin
  count := ACall.GetArgumentCount();
  hasSpread := False;
  for i := 0 to count - 1 do
    if (ACall.GetArgument(i) <> nil) and (ACall.GetArgument(i) is TFloriaJSSpreadExpr) then
    begin
      hasSpread := True;
      Break;
    end;

  if hasSpread then
  begin
    FBytecode.Emit(opNewArray, 0, ACall.Line);
    for i := 0 to count - 1 do
    begin
      arg := ACall.GetArgument(i);
      if arg = nil then
      begin
        FBytecode.Emit(opDup);
        FBytecode.Emit(opDup);
        FBytecode.Emit(opGetPropNamed, FBytecode.AddStringConstant('push'));
        FBytecode.Emit(opSwap);
        FBytecode.Emit(opUndefined);
        FBytecode.Emit(opCall, 1);
        FBytecode.Emit(opPop);
      end
      else if arg is TFloriaJSSpreadExpr then
      begin
        FBytecode.Emit(opDup);
        FBytecode.Emit(opGetPropNamed, FBytecode.AddStringConstant('concat'));
        FBytecode.Emit(opSwap);
        CompileExpr(TFloriaJSSpreadExpr(arg).Expression);
        { Spread materialises an iterable into a dense array of items. }
        FBytecode.Emit(opSpreadIterable);
        FBytecode.Emit(opCall, 1);
      end
      else
      begin
        FBytecode.Emit(opDup);
        FBytecode.Emit(opDup);
        FBytecode.Emit(opGetPropNamed, FBytecode.AddStringConstant('push'));
        FBytecode.Emit(opSwap);
        CompileExpr(arg);
        FBytecode.Emit(opCall, 1);
        FBytecode.Emit(opPop);
      end;
    end;

    if ACall.IsNew then
      FBytecode.Emit(opNewSpread, 0, ACall.Line)
    else if ADirectEval then
      FBytecode.Emit(opCallEvalSpread, 0, ACall.Line)
    else
      FBytecode.Emit(opCallSpread, 0, ACall.Line);
  end
  else
  begin
    for i := 0 to count - 1 do
      CompileExpr(ACall.GetArgument(i));

    if ACall.IsNew then
      FBytecode.Emit(opNew, count, ACall.Line)
    else if ADirectEval then
      FBytecode.Emit(opCallEval, count, ACall.Line)
    else
      FBytecode.Emit(opCall, count, ACall.Line);
  end;
end;

procedure TFloriaJSCompiler.CompileCallExpr(ACall: TFloriaJSCallExpr);
var
  member: TFloriaJSMemberExpr;
begin
  if not ACall.IsNew and (ACall.Callee is TFloriaJSMemberExpr) then
  begin
    member := TFloriaJSMemberExpr(ACall.Callee);
    { `super.m()` resolves `m` on the base prototype (or the base constructor
      for a static member), which is what `$superProto` holds. }
    if (member.Target is TFloriaJSIdentifierExpr) and
       (TFloriaJSIdentifierExpr(member.Target).Name = 'super') then
      FBytecode.Emit(opLoadEnv, FBytecode.AddStringConstant('$superProto'))
    else
      CompileExpr(member.Target); // Stack: [Target]
    FBytecode.Emit(opDup);      // Stack: [Target, Target]

    if member.Computed then
    begin
      CompileExpr(member.PropertyExpr);
      FBytecode.Emit(opGetProp, 0, member.Line);
    end
    else if member.IsPrivate then
      FBytecode.Emit(opGetPrivate,
        FBytecode.AddStringConstant(ResolvePrivateKey(member.PropertyName)),
        member.Line)
    else
      FBytecode.Emit(opGetPropNamed, FBytecode.AddStringConstant(member.PropertyName), member.Line);

    // Stack: [Target, Method] -> Swap to [Method, Target (this)]
    FBytecode.Emit(opSwap);
  end
  else if ACall.IsNew then
  begin
    CompileExpr(ACall.Callee);
  end
  else if (ACall.Callee is TFloriaJSIdentifierExpr) and
          (TFloriaJSIdentifierExpr(ACall.Callee).Name = 'super') then
  begin
    { `super(...)` runs the base constructor with the *current* receiver, so
      the base initialises the same object rather than a new one. }
    CompileExpr(ACall.Callee);
    CompileIdentifierExpr(TFloriaJSIdentifierExpr.Create('this', ACall.Line, ACall.Column));
  end
  else
  begin
    CompileExpr(ACall.Callee);
    FBytecode.Emit(opUndefined); // This value
  end;

  { A syntactic call to the identifier `eval` is a direct eval. The VM checks
    that the resolved value is still the intrinsic eval function before using
    the caller's environment; a shadowed binding falls back to a normal call. }
  CompileCallArgsAndInvoke(ACall,
    (not ACall.IsNew) and (ACall.Callee is TFloriaJSIdentifierExpr) and
    (TFloriaJSIdentifierExpr(ACall.Callee).Name = 'eval'));
end;

procedure TFloriaJSCompiler.CompileOptionalChain(AExpr: TFloriaJSExprNode);
var
  curr, baseExpr: TFloriaJSExprNode;
  rawLinks, links: array of TChainLink;
  rawCount, i, linkIdx: Int32;
  exitJumps, exit2PopJumps: array of Int32;
  exitCount, exit2PopCount: Int32;
  jumpDone, exitIP, exit2PopIP, propConst: Int32;
  callNode: TFloriaJSCallExpr;
begin
  curr := AExpr;
  rawCount := 0;
  SetLength(rawLinks, 16);

  while curr <> nil do
  begin
    if curr is TFloriaJSMemberExpr then
    begin
      if rawCount = Length(rawLinks) then
        SetLength(rawLinks, rawCount * 2);
      rawLinks[rawCount].IsOptional := TFloriaJSMemberExpr(curr).IsOptional;
      rawLinks[rawCount].IsPrivate := TFloriaJSMemberExpr(curr).IsPrivate;
      rawLinks[rawCount].Line := curr.Line;
      rawLinks[rawCount].Column := curr.Column;
      if TFloriaJSMemberExpr(curr).Computed then
      begin
        rawLinks[rawCount].Kind := clkMemberComputed;
        rawLinks[rawCount].PropExpr := TFloriaJSMemberExpr(curr).PropertyExpr;
        rawLinks[rawCount].PropName := '';
        rawLinks[rawCount].CallNode := nil;
      end
      else
      begin
        rawLinks[rawCount].Kind := clkMemberNamed;
        rawLinks[rawCount].PropName := TFloriaJSMemberExpr(curr).PropertyName;
        rawLinks[rawCount].PropExpr := nil;
        rawLinks[rawCount].CallNode := nil;
      end;
      Inc(rawCount);
      curr := TFloriaJSMemberExpr(curr).Target;
    end
    else if (curr is TFloriaJSCallExpr) and (not TFloriaJSCallExpr(curr).IsNew) then
    begin
      if rawCount = Length(rawLinks) then
        SetLength(rawLinks, rawCount * 2);
      rawLinks[rawCount].Kind := clkCall;
      rawLinks[rawCount].IsOptional := TFloriaJSCallExpr(curr).IsOptional;
      rawLinks[rawCount].IsPrivate := False;
      rawLinks[rawCount].CallNode := TFloriaJSCallExpr(curr);
      rawLinks[rawCount].PropExpr := nil;
      rawLinks[rawCount].PropName := '';
      rawLinks[rawCount].Line := curr.Line;
      rawLinks[rawCount].Column := curr.Column;
      Inc(rawCount);
      curr := TFloriaJSCallExpr(curr).Callee;
    end
    else
      Break;
  end;

  if rawCount = 0 then
  begin
    if AExpr <> nil then
      CompileExpr(AExpr)
    else
      FBytecode.Emit(opUndefined);
    Exit;
  end;

  baseExpr := curr;
  SetLength(links, rawCount);
  for i := 0 to rawCount - 1 do
    links[i] := rawLinks[rawCount - 1 - i];

  exitCount := 0;
  exit2PopCount := 0;
  SetLength(exitJumps, rawCount + 4);
  SetLength(exit2PopJumps, rawCount + 4);

  if baseExpr <> nil then
    CompileExpr(baseExpr)
  else
    FBytecode.Emit(opUndefined);

  linkIdx := 0;
  while linkIdx < rawCount do
  begin
    if (links[linkIdx].Kind in [clkMemberNamed, clkMemberComputed]) and
       (linkIdx + 1 < rawCount) and (links[linkIdx + 1].Kind = clkCall) then
    begin
      callNode := links[linkIdx + 1].CallNode;

      if links[linkIdx].IsOptional then
      begin
        exitJumps[exitCount] := FBytecode.Emit(opJumpNullish, 0, links[linkIdx].Line);
        Inc(exitCount);
      end;

      FBytecode.Emit(opDup);

      if links[linkIdx].Kind = clkMemberNamed then
      begin
        if links[linkIdx].IsPrivate then
        begin
          propConst := FBytecode.AddStringConstant(
            ResolvePrivateKey(links[linkIdx].PropName));
          FBytecode.Emit(opGetPrivate, propConst, links[linkIdx].Line);
        end
        else
        begin
          propConst := FBytecode.AddStringConstant(links[linkIdx].PropName);
          FBytecode.Emit(opGetPropNamed, propConst, links[linkIdx].Line);
        end;
      end
      else
      begin
        CompileExpr(links[linkIdx].PropExpr);
        FBytecode.Emit(opGetProp, 0, links[linkIdx].Line);
      end;

      if links[linkIdx + 1].IsOptional then
      begin
        exit2PopJumps[exit2PopCount] := FBytecode.Emit(opJumpNullish, 0, links[linkIdx + 1].Line);
        Inc(exit2PopCount);
      end;

      FBytecode.Emit(opSwap);
      CompileCallArgsAndInvoke(callNode);

      Inc(linkIdx, 2);
    end
    else if links[linkIdx].Kind in [clkMemberNamed, clkMemberComputed] then
    begin
      if links[linkIdx].IsOptional then
      begin
        exitJumps[exitCount] := FBytecode.Emit(opJumpNullish, 0, links[linkIdx].Line);
        Inc(exitCount);
      end;

      if links[linkIdx].Kind = clkMemberNamed then
      begin
        if links[linkIdx].IsPrivate then
        begin
          propConst := FBytecode.AddStringConstant(
            ResolvePrivateKey(links[linkIdx].PropName));
          FBytecode.Emit(opGetPrivate, propConst, links[linkIdx].Line);
        end
        else
        begin
          propConst := FBytecode.AddStringConstant(links[linkIdx].PropName);
          FBytecode.Emit(opGetPropNamed, propConst, links[linkIdx].Line);
        end;
      end
      else
      begin
        CompileExpr(links[linkIdx].PropExpr);
        FBytecode.Emit(opGetProp, 0, links[linkIdx].Line);
      end;

      Inc(linkIdx);
    end
    else
    begin
      callNode := links[linkIdx].CallNode;

      if links[linkIdx].IsOptional then
      begin
        exitJumps[exitCount] := FBytecode.Emit(opJumpNullish, 0, links[linkIdx].Line);
        Inc(exitCount);
      end;

      FBytecode.Emit(opUndefined);
      CompileCallArgsAndInvoke(callNode);

      Inc(linkIdx);
    end;
  end;

  jumpDone := FBytecode.Emit(opJump, 0);

  if exit2PopCount > 0 then
  begin
    exit2PopIP := FBytecode.CurrentIP();
    for i := 0 to exit2PopCount - 1 do
      FBytecode.PatchJump(exit2PopJumps[i], exit2PopIP);
    FBytecode.Emit(opPop);
  end;

  exitIP := FBytecode.CurrentIP();
  for i := 0 to exitCount - 1 do
    FBytecode.PatchJump(exitJumps[i], exitIP);
  FBytecode.Emit(opUndefined);

  FBytecode.PatchJump(jumpDone, FBytecode.CurrentIP());
end;

procedure TFloriaJSCompiler.CompileObjectExpr(AObj: TFloriaJSObjectExpr);
var
  i, count, tmpLoc: Int32;
  propName: string;
begin
  FBytecode.Emit(opNewObject, 0, AObj.Line);
  count := AObj.GetPropertyCount();

  for i := 0 to count - 1 do
  begin
    case AObj.GetPropertyKind(i) of
      fjpkNormal:
        begin
          propName := AObj.GetPropertyKey(i);
          FBytecode.Emit(opDup); // Duplicate object reference
          { An anonymous function assigned to a property takes the property's
            name, as ECMAScript's named-evaluation rules require. }
          if (AObj.GetPropertyValue(i) is TFloriaJSFunctionExpr) and
             (TFloriaJSFunctionExpr(AObj.GetPropertyValue(i)).Name = '') then
            TFloriaJSFunctionExpr(AObj.GetPropertyValue(i)).Name := propName;
          CompileExpr(AObj.GetPropertyValue(i));
          FBytecode.Emit(opSetPropNamed, FBytecode.AddStringConstant(propName));
          FBytecode.Emit(opPop); // Pop assigned value, keeping object on stack
        end;
      fjpkComputed:
        begin
          FBytecode.Emit(opDup); // [obj, obj]
          CompileExpr(AObj.GetPropertyKeyExpr(i)); // [obj, obj, key]
          CompileExpr(AObj.GetPropertyValue(i)); // [obj, obj, key, val]
          FBytecode.Emit(opSetProp); // [obj, val]
          FBytecode.Emit(opPop); // [obj]
        end;
      fjpkSpread:
        begin
          tmpLoc := FBytecode.AddNewLocal('$obj');
          FBytecode.Emit(opStoreLoc, tmpLoc);
          FBytecode.Emit(opLoadEnv, FBytecode.AddStringConstant('Object'));
          FBytecode.Emit(opGetPropNamed, FBytecode.AddStringConstant('assign'));
          FBytecode.Emit(opLoadEnv, FBytecode.AddStringConstant('Object'));
          FBytecode.Emit(opLoadLoc, tmpLoc);
          CompileExpr(AObj.GetPropertyValue(i));
          FBytecode.Emit(opCall, 2);
          FBytecode.Emit(opPop);
        end;
      fjpkGetter:
        begin
          propName := AObj.GetPropertyKey(i);
          if AObj.GetPropertyKeyExpr(i) <> nil then
          begin
            CompileExpr(AObj.GetPropertyKeyExpr(i));
            CompileExpr(AObj.GetPropertyValue(i));
            FBytecode.Emit(opDefineGetter, -1);
          end
          else
          begin
            CompileExpr(AObj.GetPropertyValue(i));
            FBytecode.Emit(opDefineGetter, FBytecode.AddStringConstant(propName));
          end;
        end;
      fjpkSetter:
        begin
          propName := AObj.GetPropertyKey(i);
          if AObj.GetPropertyKeyExpr(i) <> nil then
          begin
            CompileExpr(AObj.GetPropertyKeyExpr(i));
            CompileExpr(AObj.GetPropertyValue(i));
            FBytecode.Emit(opDefineSetter, -1);
          end
          else
          begin
            CompileExpr(AObj.GetPropertyValue(i));
            FBytecode.Emit(opDefineSetter, FBytecode.AddStringConstant(propName));
          end;
        end;
    end;
  end;
end;

procedure TFloriaJSCompiler.CompileArrayExpr(AArr: TFloriaJSArrayExpr);
var
  i, count: Int32;
  hasSpread: Boolean;
begin
  count := AArr.GetElementCount();
  hasSpread := False;
  for i := 0 to count - 1 do
    if (AArr.GetElement(i) <> nil) and (AArr.GetElement(i) is TFloriaJSSpreadExpr) then
    begin
      hasSpread := True;
      Break;
    end;

  if not hasSpread then
  begin
    for i := 0 to count - 1 do
      CompileExpr(AArr.GetElement(i));
    FBytecode.Emit(opNewArray, count, AArr.Line);
    { NEW_ARRAY creates a dense array. Elisions are compiled as undefined
      placeholders, so turn each elided index into a real hole afterwards. }
    for i := 0 to count - 1 do
      if AArr.GetElement(i) = nil then
        FBytecode.Emit(opArrayMarkHole, i, AArr.Line);
  end
  else
  begin
    FBytecode.Emit(opNewArray, 0, AArr.Line);
    for i := 0 to count - 1 do
    begin
      if AArr.GetElement(i) = nil then
      begin
        FBytecode.Emit(opDup);
        FBytecode.Emit(opArrayPushHole);
      end
      else if AArr.GetElement(i) is TFloriaJSSpreadExpr then
      begin
        FBytecode.Emit(opDup);
        FBytecode.Emit(opGetPropNamed, FBytecode.AddStringConstant('concat'));
        FBytecode.Emit(opSwap);
        CompileExpr(TFloriaJSSpreadExpr(AArr.GetElement(i)).Expression);
        { Spread materialises an iterable into a dense array of items. }
        FBytecode.Emit(opSpreadIterable);
        FBytecode.Emit(opCall, 1);
      end
      else
      begin
        FBytecode.Emit(opDup);
        FBytecode.Emit(opDup);
        FBytecode.Emit(opGetPropNamed, FBytecode.AddStringConstant('push'));
        FBytecode.Emit(opSwap);
        CompileExpr(AArr.GetElement(i));
        FBytecode.Emit(opCall, 1);
        FBytecode.Emit(opPop);
      end;
    end;
  end;
end;

procedure TFloriaJSCompiler.CompileParametersPrologue(AParams: TStringList);
var
  i, nameIdx, skipJump: Int32;
  pName: string;
  defExpr, paramObj: TFloriaJSExprNode;
begin
  if AParams = nil then Exit;

  for i := 0 to AParams.Count - 1 do
  begin
    pName := AParams.Strings[i];
    paramObj := TFloriaJSExprNode(AParams.Objects[i]);
    defExpr := nil;
    if pName = '' then
    begin
      pName := '$param' + IntToStr(i);
      if (paramObj is TFloriaJSAssignExpr) and (TFloriaJSAssignExpr(paramObj).Value <> nil) then
        defExpr := TFloriaJSAssignExpr(paramObj).Value;
    end
    else
      defExpr := paramObj;

    if defExpr <> nil then
    begin
      nameIdx := FBytecode.AddStringConstant(pName);
      FBytecode.Emit(opLoadEnv, nameIdx);
      FBytecode.Emit(opUndefined);
      FBytecode.Emit(opStrictEq);
      skipJump := FBytecode.Emit(opJumpIfFalse, 0);

      CompileExpr(defExpr);
      FBytecode.Emit(opStoreEnv, nameIdx);
      FBytecode.Emit(opPop);

      FBytecode.PatchJump(skipJump, FBytecode.CurrentIP());
    end;

    if (AParams.Strings[i] = '') and (paramObj <> nil) then
    begin
      nameIdx := FBytecode.AddStringConstant(pName);
      FBytecode.Emit(opLoadEnv, nameIdx);
      if paramObj is TFloriaJSAssignExpr then
        CompileDestructuring(TFloriaJSAssignExpr(paramObj).Target)
      else
        CompileDestructuring(paramObj);
    end;
  end;
end;


// `class Name [extends Base] { ... }`
//
// Lowered to an ordinary constructor function plus prototype wiring, which is
// exactly what ECMAScript's class semantics are defined in terms of:
//
//   - The constructor function is the class. Without a `constructor` method an
//     implicit one forwards to the base (or does nothing).
//   - Instance methods are installed on `Name.prototype` as **non-enumerable**
//     properties, so `for…in` and `Object.keys` skip them.
//   - `static` members are installed on the function itself.
//   - `extends Base` sets `Name.prototype`'s prototype to `Base.prototype` and
//     the function's own prototype to `Base`, which is what makes `instanceof`
//     work for both the instance and the class.
//
// `super` is bound as a hidden local: the base constructor inside the derived
// constructor, and the base prototype inside instance methods. `super(...)` then
// compiles as an ordinary call through it.

// `tag`a${b}c`` lowers to `tag(strings, b)`, where `strings` is an array of the
// cooked parts carrying a `raw` array of the raw text. The tag is invoked with
// `undefined` as the receiver, as ECMAScript specifies for a plain call.

{ `yield* iterable` — iterate the operand and yield each value in turn, so the
  delegation is observationally the same as yielding them one by one. }
procedure TFloriaJSCompiler.CompileYieldStar(AIterable: TFloriaJSExprNode; ALine: Int32);
var
  iterLoc, sentLoc, nextLoc, loopStart, exitJump, doneJump: Int32;
begin
  iterLoc := FBytecode.AddNewLocal('$yieldstar');

  if FBytecode.IsAsyncGenerator then
  begin
    { `yield*` in an async generator delegates through the async iteration
      protocol: each step is awaited before it is re-yielded, and the value
      sent to the outer yield is forwarded to the inner `next`. }
    sentLoc := FBytecode.AddNewLocal('$sent');
    nextLoc := FBytecode.AddNewLocal('$yieldstarNext');
    CompileExpr(AIterable);
    FBytecode.Emit(opForAwaitInit);
    FBytecode.Emit(opSetLoc, iterLoc);
    FBytecode.Emit(opLoadLoc, iterLoc);
    FBytecode.Emit(opSetYieldStar);
    FBytecode.Emit(opLoadLoc, iterLoc);
    FBytecode.Emit(opGetPropNamed, FBytecode.AddStringConstant('next'));
    FBytecode.Emit(opSetLoc, nextLoc);
    FBytecode.Emit(opUndefined);
    FBytecode.Emit(opSetLoc, sentLoc);

    loopStart := FBytecode.CurrentIP();
    FBytecode.Emit(opLoadLoc, nextLoc);
    FBytecode.Emit(opLoadLoc, iterLoc);
    FBytecode.Emit(opLoadLoc, sentLoc);
    FBytecode.Emit(opCall, 1, ALine);
    FBytecode.Emit(opAwait, 0, ALine);
    FBytecode.Emit(opDup);
    FBytecode.Emit(opGetPropNamed, FBytecode.AddStringConstant('done'));
    exitJump := FBytecode.Emit(opJumpIfTrue, 0, ALine);
    FBytecode.Emit(opGetPropNamed, FBytecode.AddStringConstant('value'));
    FBytecode.Emit(opAwait, 0, ALine);
    FBytecode.Emit(opYield, 0, ALine);
    FBytecode.Emit(opSetLoc, sentLoc);
    FBytecode.Emit(opLoadLoc, sentLoc);
    doneJump := FBytecode.Emit(opYieldStarDoneJump, 0, ALine);
    FBytecode.Emit(opPop);
    FBytecode.Emit(opJump, loopStart);
    FBytecode.PatchJump(exitJump, FBytecode.CurrentIP());
    FBytecode.Emit(opGetPropNamed, FBytecode.AddStringConstant('value'));
    FBytecode.Emit(opAwait, 0, ALine);
    FBytecode.PatchJump(doneJump, FBytecode.CurrentIP());
    FBytecode.Emit(opClearYieldStar);
    Exit;
  end;

  CompileExpr(AIterable);
  FBytecode.Emit(opForOfInit);
  FBytecode.Emit(opSetLoc, iterLoc);

  loopStart := FBytecode.CurrentIP();
  FBytecode.Emit(opLoadLoc, iterLoc);
  exitJump := FBytecode.Emit(opForOfNext, 0, ALine);

  FBytecode.Emit(opYield, 0, ALine);
  FBytecode.Emit(opPop);

  FBytecode.Emit(opJump, loopStart);
  FBytecode.PatchJump(exitJump, FBytecode.CurrentIP());

  { The delegation result is undefined. }
  FBytecode.Emit(opUndefined);
end;

procedure TFloriaJSCompiler.CompileTaggedTemplate(ATmpl: TFloriaJSTaggedTemplateExpr);
var
  i, count, rawLoc, strLoc: Int32;
begin
  { Build the strings array and its `raw` companion in locals so both survive
    while the arguments are evaluated. }
  rawLoc := FBytecode.AddNewLocal('$raw');
  strLoc := FBytecode.AddNewLocal('$strings');

  { raw = [...] — NEW_ARRAY takes the element count and pops that many values. }
  for i := 0 to ATmpl.Raw.Count - 1 do
    FBytecode.Emit(opConst, FBytecode.AddStringConstant(ATmpl.Raw[i]));
  FBytecode.Emit(opNewArray, ATmpl.Raw.Count, ATmpl.Line);
  FBytecode.Emit(opSetLoc, rawLoc);

  { strings = [...] with a `raw` property }
  for i := 0 to ATmpl.Cooked.Count - 1 do
    FBytecode.Emit(opConst, FBytecode.AddStringConstant(ATmpl.Cooked[i]));
  FBytecode.Emit(opNewArray, ATmpl.Cooked.Count, ATmpl.Line);
  FBytecode.Emit(opDup);
  FBytecode.Emit(opLoadLoc, rawLoc);
  FBytecode.Emit(opSetPropNamed, FBytecode.AddStringConstant('raw'));
  FBytecode.Emit(opPop);
  FBytecode.Emit(opSetLoc, strLoc);

  { tag(strings, ...exprs) }
  CompileExpr(ATmpl.Tag);
  FBytecode.Emit(opUndefined);   { receiver }
  FBytecode.Emit(opLoadLoc, strLoc);
  count := ATmpl.GetExpressionCount();
  for i := 0 to count - 1 do
    CompileExpr(ATmpl.GetExpression(i));
  FBytecode.Emit(opCall, count + 1, ATmpl.Line);
end;

// An anonymous function or class in `export default` position is named
// `default`, per SetFunctionName in the export semantics. A parenthesised
// expression is unwrapped first, because `export default (function() {})` is an
// anonymous function definition too.
procedure TFloriaJSCompiler.InferDefaultExportName(AExpr: TFloriaJSExprNode);
var
  inner: TFloriaJSExprNode;
begin
  inner := AExpr;
  while inner is TFloriaJSGroupExpr do
    inner := TFloriaJSGroupExpr(inner).Expression;
  if inner is TFloriaJSFunctionExpr then
  begin
    if TFloriaJSFunctionExpr(inner).Name = '' then
      TFloriaJSFunctionExpr(inner).Name := 'default';
  end
  else if inner is TFloriaJSClassNode then
  begin
    if TFloriaJSClassNode(inner).Name = '' then
      TFloriaJSClassNode(inner).Name := 'default';
  end;
end;

{ Appends the field initializers of a class to a constructor body, in source
  order, after the base constructor has run. A field without an initializer is
  still defined, with the value undefined. }
procedure BuildFieldInitializers(ACls: TFloriaJSClassNode;
  const ABrand: string; AIncludeStatic: Boolean; AInto: TFloriaJSBlockStmt);
var
  i: Int32;
  member: TFloriaJSClassMember;
  target, init, keyExpr: TFloriaJSExprNode;
  assignExpr: TFloriaJSAssignExpr;
  stmt: TFloriaJSStmtNode;
begin
  if (ACls = nil) or (AInto = nil) then Exit;

  { Instance private methods and private accessors are installed on the instance
    before any field initializer runs, so field initializers may call them. }
  if not AIncludeStatic then
  begin
    for i := 0 to ACls.GetMemberCount() - 1 do
    begin
      member := ACls.GetMember(i);
      if member.IsStatic or (not member.IsPrivate) then Continue;
      if not (member.Kind in [fjcmMethod, fjcmGetter, fjcmSetter]) then Continue;
      target := TFloriaJSMemberExpr.CreateNamed(
        TFloriaJSIdentifierExpr.Create('this', member.Line, member.Column),
        member.Name, member.Line, member.Column);
      TFloriaJSMemberExpr(target).IsPrivate := True;
      init := TFloriaJSIdentifierExpr.Create(PrivateSlotName(ABrand, i),
        member.Line, member.Column);
      assignExpr := TFloriaJSAssignExpr.Create(target, tkAssign, init,
        member.Line, member.Column);
      case member.Kind of
        fjcmGetter: assignExpr.PrivateDefineKind := 3;
        fjcmSetter: assignExpr.PrivateDefineKind := 4;
      else
        assignExpr.PrivateDefineKind := 2;
      end;
      AInto.AddStatement(TFloriaJSExprStmt.Create(assignExpr, member.Line,
        member.Column));
    end;
  end;

  for i := 0 to ACls.GetMemberCount() - 1 do
  begin
    member := ACls.GetMember(i);
    if member.Kind <> fjcmField then Continue;
    if member.IsStatic <> AIncludeStatic then Continue;
    { An accessor's initializer stores into its backing slot. A private
      accessor's private name is itself that slot, so it is written directly. }
    if member.IsAccessor then
    begin
      if member.IsPrivate then
        target := TFloriaJSMemberExpr.CreateNamed(
          TFloriaJSIdentifierExpr.Create('this', member.Line, member.Column),
          member.Name, member.Line, member.Column)
      else
        target := TFloriaJSMemberExpr.CreateNamed(
          TFloriaJSIdentifierExpr.Create('this', member.Line, member.Column),
          AccessorSlot(AccessorSlotBase(member, i, ABrand)),
          member.Line, member.Column);
      TFloriaJSMemberExpr(target).IsPrivate := True;
      if member.Initializer <> nil then
      begin
        member.Initializer.Retain();
        init := member.Initializer;
      end
      else
        init := TFloriaJSLiteralExpr.CreateUndefined(member.Line, member.Column);
      assignExpr := TFloriaJSAssignExpr.Create(target, tkAssign, init, member.Line,
        member.Column);
      assignExpr.PrivateDefineKind := 1;
      stmt := TFloriaJSExprStmt.Create(assignExpr, member.Line, member.Column);
      AInto.AddStatement(stmt);
      Continue;
    end;
    if member.Computed then
    begin
      { A computed field key is evaluated once per instance, in source order.
        `this[key] = initializer` does exactly that. }
      keyExpr := TFloriaJSMemberExpr.CreateComputed(
        TFloriaJSIdentifierExpr.Create('this', member.Line, member.Column),
        TFloriaJSIdentifierExpr.Create(ComputedKeyName(ABrand, i),
          member.Line, member.Column),
        member.Line, member.Column);
      if member.Initializer <> nil then
      begin
        member.Initializer.Retain();
        init := member.Initializer;
      end
      else
        init := TFloriaJSLiteralExpr.CreateUndefined(member.Line, member.Column);
      stmt := TFloriaJSExprStmt.Create(
        TFloriaJSAssignExpr.Create(keyExpr, tkAssign, init, member.Line, member.Column),
        member.Line, member.Column);
      AInto.AddStatement(stmt);
      Continue;
    end;

    target := TFloriaJSMemberExpr.CreateNamed(
      TFloriaJSIdentifierExpr.Create('this', member.Line, member.Column),
      member.Name, member.Line, member.Column);
    if member.IsPrivate then
      TFloriaJSMemberExpr(target).IsPrivate := True;

    if member.Initializer <> nil then
    begin
      { The initializer node belongs to the class member. The statement built
        here shares it, so it takes a reference that the statement releases in
        its own destructor. Because the AST's Connect/Release is reference
        counted, both owners can free independently. }
      member.Initializer.Retain();
      init := member.Initializer;
    end
    else
      init := TFloriaJSLiteralExpr.CreateUndefined(member.Line, member.Column);

    assignExpr := TFloriaJSAssignExpr.Create(target, tkAssign, init, member.Line, member.Column);
    if member.IsPrivate then
      assignExpr.PrivateDefineKind := 1;
    stmt := TFloriaJSExprStmt.Create(assignExpr, member.Line, member.Column);
    AInto.AddStatement(stmt);
  end;
end;

{ Places the field initializers in a constructor body. A base constructor runs
  them directly; a derived one runs them after the explicit `super(...)` call,
  which is where the specification puts InitializeInstanceElements. The splice
  is textual in the AST, so a constructor that calls super() in a nested
  position still gets the fields after that call's statement. }
{ True when a statement begins with a `super(...)` call, which is what a derived
  constructor must do before instance elements exist. }
function StmtCallsSuper(AStmt: TFloriaJSStmtNode): Boolean;
var
  call: TFloriaJSCallExpr;
  target: TFloriaJSExprNode;
  member: TFloriaJSMemberExpr;
begin
  Result := False;
  if AStmt is TFloriaJSExprStmt then
  begin
    target := TFloriaJSExprStmt(AStmt).Expression;
    while target is TFloriaJSGroupExpr do
      target := TFloriaJSGroupExpr(target).Expression;
    if target is TFloriaJSCallExpr then
    begin
      call := TFloriaJSCallExpr(target);
      if call.Callee is TFloriaJSIdentifierExpr then
        Exit(TFloriaJSIdentifierExpr(call.Callee).Name = 'super');
      { `super.method()` is not a constructor call. }
      if call.Callee is TFloriaJSMemberExpr then
        Exit(False);
    end;
  end
  else if AStmt is TFloriaJSVarStmt then
    Exit(False);
  { A call nested in a larger statement, e.g. `const x = (super(), 1)`, is
    covered by the statement-level search the caller performs. }
  member := nil;
  if member <> nil then Exit;
end;

{ A static field: `Cls.name = value`. A private one goes to the private table of
  the constructor function, so it is still invisible to string access. }
procedure TFloriaJSCompiler.CompileStaticField(AMember: TFloriaJSClassMember;
  AClsLoc, AMemberIndex: Int32);
var
  init: TFloriaJSExprNode;
  keyIdx: Int32;
begin
  { An accessor's initializer stores into the hidden slot on the class. A
    private accessor's private name is itself that slot. }
  if AMember.IsAccessor then
  begin
    FBytecode.Emit(opLoadLoc, AClsLoc);
    if AMember.Initializer <> nil then
      CompileExpr(AMember.Initializer)
    else
      FBytecode.Emit(opUndefined);
    if AMember.IsPrivate then
      FBytecode.Emit(opDefinePrivate,
        FBytecode.AddStringConstant(PrivateKey(FClassBrand, AMember.Name)),
        AMember.Line)
    else
      FBytecode.Emit(opDefinePrivate,
        FBytecode.AddStringConstant(PrivateKey(FClassBrand,
          AccessorSlot(AccessorSlotBase(AMember, AMemberIndex, FClassBrand)))),
        AMember.Line);
    Exit;
  end;

  { A computed static key was evaluated up front with the others. }
  if AMember.Computed then
  begin
    FBytecode.Emit(opLoadLoc, AClsLoc);
    FBytecode.Emit(opLoadEnv,
      FBytecode.AddStringConstant(ComputedKeyName(FClassBrand, AMemberIndex)));
    if AMember.Initializer <> nil then
      CompileExpr(AMember.Initializer)
    else
      FBytecode.Emit(opUndefined);
    FBytecode.Emit(opDefineFieldKey, 0, AMember.Line);
    Exit;
  end;

  FBytecode.Emit(opLoadLoc, AClsLoc);
  if AMember.Initializer <> nil then
    CompileExpr(AMember.Initializer)
  else
    FBytecode.Emit(opUndefined);

  if AMember.IsPrivate then
  begin
    keyIdx := FBytecode.AddStringConstant(
      PrivateKey(FClassBrand, AMember.Name));
    FBytecode.Emit(opDefinePrivate, keyIdx, AMember.Line);
  end
  else
    FBytecode.Emit(opDefineField,
      FBytecode.AddStringConstant(AMember.Name), AMember.Line);
end;

{ A static block: an immediately-invoked function body. The block's own
  function scope is what gives its `var`/`let` declarations a private home. }
procedure TFloriaJSCompiler.CompileStaticBlock(AMember: TFloriaJSClassMember;
  AClsLoc: Int32);
var
  blockFn: TFloriaJSFunctionExpr;
begin
  blockFn := TFloriaJSFunctionExpr.Create('#static-block', False,
    AMember.Line, AMember.Column);
  blockFn.SetBody(AMember.Function_.Body);
  { `opCall` pops the receiver, then the callee, so the callee must be pushed
    first and the receiver second: the stack reads [callee, undefined] from the
    bottom. `CompileCallExpr` gets this order from its `opSwap`. }
  CompileFunctionExpr(blockFn);
  { A static block's `this` is the class itself. }
  FBytecode.Emit(opLoadLoc, AClsLoc);
  FBytecode.Emit(opCall, 0, AMember.Line);
  FBytecode.Emit(opPop);
end;

procedure TFloriaJSCompiler.SpliceFieldInitializers(
  ACtor: TFloriaJSFunctionExpr; AFields: TFloriaJSBlockStmt; ADerived: Boolean);
var
  body: TFloriaJSBlockStmt;
  i, insertAt: Int32;
begin
  if (ACtor = nil) or (AFields = nil) or (AFields.GetStatementCount() = 0) then
    Exit;
  if not (ACtor.Body is TFloriaJSBlockStmt) then
    Exit;
  body := TFloriaJSBlockStmt(ACtor.Body);

  insertAt := 0;
  if ADerived then
  begin
    { After the statement that calls super(). A constructor with no super()
      call is a syntax error the parser already reports. }
    insertAt := body.GetStatementCount();
    for i := 0 to body.GetStatementCount() - 1 do
      if StmtCallsSuper(body.GetStatement(i)) then
      begin
        insertAt := i + 1;
        Break;
      end;
  end;

  for i := 0 to AFields.GetStatementCount() - 1 do
    body.Statements.Insert(insertAt + i, AFields.GetStatement(i));
  { The statements now belong to the constructor body, which frees them. The
    field block is a scratch list and gives up its pointers without freeing. }
  AFields.Statements.Clear();
end;

{ Builds the getter or setter an `accessor x` field installs. The body reads or
  writes the hidden slot on `this`, which is what the proposal's backing field
  does. }
function BuildAccessorFunction(const AName: string; AIsSetter: Boolean;
  ALine, ACol: Int32): TFloriaJSFunctionExpr;
var
  body: TFloriaJSBlockStmt;
  target: TFloriaJSExprNode;
begin
  Result := TFloriaJSFunctionExpr.Create('', False, ALine, ACol);
  body := TFloriaJSBlockStmt.Create(ALine, ACol);
  if AIsSetter then
  begin
    Result.AddParameter('v');
    target := TFloriaJSMemberExpr.CreateNamed(
      TFloriaJSIdentifierExpr.Create('this', ALine, ACol),
      AccessorSlot(AName), ALine, ACol);
    TFloriaJSMemberExpr(target).IsPrivate := True;
    body.AddStatement(TFloriaJSExprStmt.Create(
      TFloriaJSAssignExpr.Create(target, tkAssign,
        TFloriaJSIdentifierExpr.Create('v', ALine, ACol), ALine, ACol),
      ALine, ACol));
  end
  else
  begin
    target := TFloriaJSMemberExpr.CreateNamed(
      TFloriaJSIdentifierExpr.Create('this', ALine, ACol),
      AccessorSlot(AName), ALine, ACol);
    TFloriaJSMemberExpr(target).IsPrivate := True;
    body.AddStatement(TFloriaJSReturnStmt.Create(target, ALine, ACol));
  end;
  Result.SetBody(body);
end;

procedure TFloriaJSCompiler.CompileClassExpr(ACls: TFloriaJSClassNode);
var
  i, clsLoc, protoLoc, superLoc, nameIdx, memberCount: Int32;
  member: TFloriaJSClassMember;
  ctorFn: TFloriaJSFunctionExpr;
  fieldBlock: TFloriaJSBlockStmt;
  isDerived: Boolean;
  savedStrict: Boolean;
  savedBrand, savedPrivateNames: string;
  savedScopeCount: Int32;
  hasStaticWork: Boolean;
  syntheticBody: TFloriaJSBlockStmt;
  savedMethod: Boolean;
  accessorFn: TFloriaJSFunctionExpr;
  superCall: TFloriaJSCallExpr;
  slotName: string;
begin
  memberCount := ACls.GetMemberCount();
  isDerived := ACls.SuperClass <> nil;
  CheckStrictRestrictedName(ACls.Name, True);

  { `super` is an ordinary name in this runtime, resolved through the
    environment chain like `this`. Each member is compiled inside a scope that
    binds it — to the base constructor in a constructor (so `super(...)` is a
    plain call) and to the base prototype in a method (so `super.m()` is a
    plain method call on that prototype). The closure captures the binding. }
  clsLoc := FBytecode.AddNewLocal('$class');
  protoLoc := FBytecode.AddNewLocal('$proto');
  superLoc := FBytecode.AddNewLocal('$super');

  { 1. Bind the base. }
  if isDerived then
  begin
    CompileExpr(ACls.SuperClass);
    FBytecode.Emit(opSetLoc, superLoc);
  end
  else
  begin
    FBytecode.Emit(opUndefined);
    FBytecode.Emit(opSetLoc, superLoc);
  end;

  { 2. The prototype object. It is always a *fresh* object; for a derived class
        its prototype is the base prototype. Sharing the base object instead
        would overwrite the base's methods. }
  FBytecode.Emit(opNewObject);
  if isDerived then
  begin
    FBytecode.Emit(opDup);
    FBytecode.Emit(opLoadLoc, superLoc);
    FBytecode.Emit(opGetPropNamed, FBytecode.AddStringConstant('prototype'));
    FBytecode.Emit(opSetProto, 0, ACls.Line);
  end;
  FBytecode.Emit(opSetLoc, protoLoc);

  // 3. The constructor. A derived class without an explicit one forwards its
  //    arguments to the base, which is what an implicit
  //    `constructor(...args) { super(...args) }` does.
  ctorFn := nil;
  for i := 0 to memberCount - 1 do
  begin
    member := ACls.GetMember(i);
    if (not member.IsStatic) and (member.Name = 'constructor') and
       (member.Kind = fjcmMethod) then
      ctorFn := member.Function_;
  end;

  { Class bodies are always strict. Set this around the method compiles only;
    the heritage expression is evaluated in the enclosing context. }
  savedStrict := FIsStrictMode;
  FIsStrictMode := True;

  { Each class body gets a unique brand so two classes may each declare `#x`.
    The brand also scopes the private-name table, which is what makes a private
    member invisible to other classes. }
  Inc(FNextClassId);
  savedBrand := FClassBrand;
  savedPrivateNames := FClassPrivateNames;
  savedScopeCount := FPrivateScopeCount;
  FClassBrand := '$cls' + IntToStr(FNextClassId);
  FClassPrivateNames := '';
  for i := 0 to memberCount - 1 do
    if ACls.GetMember(i).IsPrivate then
    begin
      FClassPrivateNames := FClassPrivateNames + ' ' + ACls.GetMember(i).Name;
      PushPrivateScope(ACls.GetMember(i).Name, FClassBrand);
    end;

  { Compile the constructor inside a scope binding `super` to the base
    constructor, or to undefined for a base class. }
  FBytecode.Emit(opPushEnv);
  if isDerived then
    FBytecode.Emit(opLoadLoc, superLoc)
  else
    FBytecode.Emit(opUndefined);
  FBytecode.Emit(opDefineLet, FBytecode.AddStringConstant('super'), ACls.Line);
  { `super.prop` reads the base prototype even inside a field initializer, where
    `super` itself is the base constructor (for `super()`). }
  if isDerived then
  begin
    FBytecode.Emit(opLoadLoc, superLoc);
    FBytecode.Emit(opGetPropNamed, FBytecode.AddStringConstant('prototype'));
  end
  else
    FBytecode.Emit(opUndefined);
  FBytecode.Emit(opDefineLet, FBytecode.AddStringConstant('$superProto'), ACls.Line);

  { Every computed member key is evaluated once here, in source order, before
    any member is installed. The constructor closure captures this environment,
    so a computed field key is evaluated at class-definition time rather than
    once per instance — which is also why a `yield` in such a key suspends the
    enclosing generator exactly once. }
  for i := 0 to memberCount - 1 do
  begin
    member := ACls.GetMember(i);
    if member.Kind = fjcmStaticBlock then Continue;
    if not member.Computed then Continue;
    CompileExpr(member.NameExpr);
    FBytecode.Emit(opToPropertyKey, 0, member.Line);
    { A lexical binding in the class environment, not a global var: the key is
      an implementation detail and must not appear anywhere observable. }
    FBytecode.Emit(opDefineLet,
      FBytecode.AddStringConstant(ComputedKeyName(FClassBrand, i)), member.Line);
  end;

  { Instance fields are initialised in source order when the base constructor
    has finished, which is what the specification's InitializeInstanceElements
    does. For a derived class the field code runs after super(), so it is
    spliced in after the user constructor's super() call has executed: the
    simplest correct placement is at the end of the constructor body, after any
    explicit super(). }
  fieldBlock := TFloriaJSBlockStmt.Create(ACls.Line, ACls.Column);
  try
    BuildFieldInitializers(ACls, FClassBrand, False, fieldBlock);

    if ctorFn = nil then
    begin
      ctorFn := TFloriaJSFunctionExpr.Create(ACls.Name, False, ACls.Line, ACls.Column);
      syntheticBody := TFloriaJSBlockStmt.Create(ACls.Line, ACls.Column);
      try
        // An implicit derived constructor forwards its arguments to the base,
        // which is `constructor(...args) { super(...args) }`. Without it the
        // base constructor never ran and no base field was initialised.
        if isDerived then
        begin
          superCall := TFloriaJSCallExpr.Create(
            TFloriaJSIdentifierExpr.Create('super', ACls.Line, ACls.Column),
            ACls.Line, ACls.Column);
          superCall.AddArgument(TFloriaJSSpreadExpr.Create(
            TFloriaJSIdentifierExpr.Create('arguments', ACls.Line, ACls.Column),
            ACls.Line, ACls.Column));
          syntheticBody.AddStatement(TFloriaJSExprStmt.Create(superCall,
            ACls.Line, ACls.Column));
        end;
        ctorFn.SetBody(syntheticBody);
        ctorFn.SourceText := ACls.SourceText;
        SpliceFieldInitializers(ctorFn, fieldBlock, isDerived);
        CompileFunctionExpr(ctorFn);
        { The synthetic constructor owns the statements, but they are the class's
          own field nodes. Detach them before the constructor is released so the
          class keeps sole ownership. }
        syntheticBody.Statements.Clear();
      finally
        ctorFn := nil;
      end;
    end
    else
    begin
      SpliceFieldInitializers(ctorFn, fieldBlock, isDerived);
      { A class constructor reports the whole class definition. }
      ctorFn.SourceText := ACls.SourceText;
      CompileFunctionExpr(ctorFn);
    end;
  finally
    fieldBlock := nil;
  end;
  FBytecode.Emit(opSetLoc, clsLoc);

  { 4. Link the class to its prototype and, for a derived class, to the base
        function so statics are inherited too. Both are non-enumerable. The
        class name is installed as `name`, which is what `A.name` reads. }
  FBytecode.Emit(opLoadLoc, clsLoc);
  FBytecode.Emit(opLoadLoc, protoLoc);
  FBytecode.Emit(opDefineHidden, FBytecode.AddStringConstant('prototype'), ACls.Line);

  { The prototype's `constructor` back-reference, as a real own property. }
  FBytecode.Emit(opLoadLoc, protoLoc);
  FBytecode.Emit(opLoadLoc, clsLoc);
  FBytecode.Emit(opDefineHidden, FBytecode.AddStringConstant('constructor'), ACls.Line);

  if ACls.Name <> '' then
  begin
    FBytecode.Emit(opLoadLoc, clsLoc);
    FBytecode.Emit(opConst, FBytecode.AddStringConstant(ACls.Name));
    FBytecode.Emit(opDefineHidden, FBytecode.AddStringConstant('name'), ACls.Line);
  end;

  if isDerived then
  begin
    FBytecode.Emit(opLoadLoc, clsLoc);
    FBytecode.Emit(opLoadLoc, superLoc);
    FBytecode.Emit(opSetProto, 0, ACls.Line);
  end;

  { 5. Install the remaining members as non-enumerable properties, each inside
        a scope that binds `super` appropriately. }
  for i := 0 to memberCount - 1 do
  begin
    member := ACls.GetMember(i);
    if (not member.IsStatic) and (member.Name = 'constructor') and
       (member.Kind = fjcmMethod) then
      Continue;
    { A static block is not a property; it runs at class definition time. }
    if member.Kind = fjcmStaticBlock then
      Continue;
    { An accessor field publishes a getter and a setter over its hidden slot.
      A private accessor is not a property at all: its private name is the
      backing slot, which the field initializer writes directly. }
    if member.IsAccessor then
    begin
      if member.IsPrivate then
        Continue;
      slotName := AccessorSlotBase(member, i, FClassBrand);
      FBytecode.Emit(opPushEnv);
      if isDerived then
      begin
        if member.IsStatic then
          FBytecode.Emit(opLoadLoc, superLoc)
        else
        begin
          FBytecode.Emit(opLoadLoc, superLoc);
          FBytecode.Emit(opGetPropNamed, FBytecode.AddStringConstant('prototype'));
        end;
      end
      else
        FBytecode.Emit(opUndefined);
      FBytecode.Emit(opDefineLet, FBytecode.AddStringConstant('super'), member.Line);
      if isDerived then
        FBytecode.Emit(opLoadLoc, superLoc)
      else
        FBytecode.Emit(opUndefined);
      FBytecode.Emit(opDefineLet, FBytecode.AddStringConstant('$superProto'), member.Line);

      if member.IsStatic then
        FBytecode.Emit(opLoadLoc, clsLoc)
      else
        FBytecode.Emit(opLoadLoc, protoLoc);
      accessorFn := BuildAccessorFunction(slotName, False, member.Line, member.Column);
      try
        savedMethod := FIsMethodCompile;
        FIsMethodCompile := True;
        try
          CompileFunctionExpr(accessorFn);
        finally
          FIsMethodCompile := savedMethod;
        end;
      finally
        accessorFn := nil;
      end;
      if member.Computed then
      begin
        FBytecode.Emit(opLoadEnv,
          FBytecode.AddStringConstant(ComputedKeyName(FClassBrand, i)));
        FBytecode.Emit(opSwap);
        FBytecode.Emit(opDefineGetterKey, 0, member.Line);
      end
      else
        FBytecode.Emit(opDefineGetterHidden,
          FBytecode.AddStringConstant(member.Name), member.Line);

      if member.IsStatic then
        FBytecode.Emit(opLoadLoc, clsLoc)
      else
        FBytecode.Emit(opLoadLoc, protoLoc);
      accessorFn := BuildAccessorFunction(slotName, True, member.Line, member.Column);
      try
        savedMethod := FIsMethodCompile;
        FIsMethodCompile := True;
        try
          CompileFunctionExpr(accessorFn);
        finally
          FIsMethodCompile := savedMethod;
        end;
      finally
        accessorFn := nil;
      end;
      if member.Computed then
      begin
        FBytecode.Emit(opLoadEnv,
          FBytecode.AddStringConstant(ComputedKeyName(FClassBrand, i)));
        FBytecode.Emit(opSwap);
        FBytecode.Emit(opDefineSetterKey, 0, member.Line);
      end
      else
        FBytecode.Emit(opDefineSetterHidden,
          FBytecode.AddStringConstant(member.Name), member.Line);
      FBytecode.Emit(opPopEnv);
      Continue;
    end;
    if member.Kind = fjcmField then
      Continue;
    { Private methods and accessors belong exclusively to Step 6, never as
      own properties on C or C.prototype. }
    if member.IsPrivate then
      Continue;

    FBytecode.Emit(opPushEnv);
    if isDerived then
    begin
      if member.IsStatic then
        { A static method's `super` is the base class itself. }
        FBytecode.Emit(opLoadLoc, superLoc)
      else
      begin
        FBytecode.Emit(opLoadLoc, superLoc);
        FBytecode.Emit(opGetPropNamed, FBytecode.AddStringConstant('prototype'));
      end;
    end
    else
      FBytecode.Emit(opUndefined);
    FBytecode.Emit(opDefineLet, FBytecode.AddStringConstant('super'), member.Line);
    { The same binding `super.prop` uses: the base prototype for an instance
      member, the base constructor for a static one. }
    if isDerived then
    begin
      if member.IsStatic then
        FBytecode.Emit(opLoadLoc, superLoc)
      else
      begin
        FBytecode.Emit(opLoadLoc, superLoc);
        FBytecode.Emit(opGetPropNamed, FBytecode.AddStringConstant('prototype'));
      end;
    end
    else
      FBytecode.Emit(opUndefined);
    FBytecode.Emit(opDefineLet, FBytecode.AddStringConstant('$superProto'), member.Line);

    if member.IsStatic then
      FBytecode.Emit(opLoadLoc, clsLoc)
    else
      FBytecode.Emit(opLoadLoc, protoLoc);
    savedMethod := FIsMethodCompile;
    FIsMethodCompile := True;
    try
      CompileFunctionExpr(member.Function_);
    finally
      FIsMethodCompile := savedMethod;
    end;
    if member.Computed then
    begin
      { The key was evaluated up front; load it and install the member under
        it. `opDefine*Key` pops the key, the value, then the object. }
      FBytecode.Emit(opLoadEnv,
        FBytecode.AddStringConstant(ComputedKeyName(FClassBrand, i)));
      FBytecode.Emit(opSwap);
      case member.Kind of
        fjcmGetter: FBytecode.Emit(opDefineGetterKey, 0, member.Line);
        fjcmSetter: FBytecode.Emit(opDefineSetterKey, 0, member.Line);
      else
        FBytecode.Emit(opDefineHiddenKey, 0, member.Line);
      end;
      FBytecode.Emit(opPopEnv);
      Continue;
    end;
    nameIdx := FBytecode.AddStringConstant(member.Name);
    { A getter/setter installs an accessor; a method installs a data property. }
    case member.Kind of
      fjcmGetter: FBytecode.Emit(opDefineGetterHidden, nameIdx, member.Line);
      fjcmSetter: FBytecode.Emit(opDefineSetterHidden, nameIdx, member.Line);
    else
      FBytecode.Emit(opDefineHidden, nameIdx, member.Line);
    end;
    FBytecode.Emit(opPopEnv);
  end;

  { 6. Private methods and accessors are not properties on C or C.prototype:
        static ones attach to clsLoc's private table before static fields/blocks
        run; instance ones bind into the class environment so constructors
        install them on `this` before instance field initializers run. }
  for i := 0 to memberCount - 1 do
  begin
    member := ACls.GetMember(i);
    if not member.IsPrivate then Continue;
    if member.Kind = fjcmField then Continue;
    if member.Kind = fjcmStaticBlock then Continue;
    if (not member.IsStatic) and (member.Name = 'constructor') then Continue;

    FBytecode.Emit(opPushEnv);
    if isDerived then
    begin
      if member.IsStatic then
        FBytecode.Emit(opLoadLoc, superLoc)
      else
      begin
        FBytecode.Emit(opLoadLoc, superLoc);
        FBytecode.Emit(opGetPropNamed, FBytecode.AddStringConstant('prototype'));
      end;
    end
    else
      FBytecode.Emit(opUndefined);
    FBytecode.Emit(opDefineLet, FBytecode.AddStringConstant('super'), member.Line);
    if isDerived then
    begin
      if member.IsStatic then
        FBytecode.Emit(opLoadLoc, superLoc)
      else
      begin
        FBytecode.Emit(opLoadLoc, superLoc);
        FBytecode.Emit(opGetPropNamed, FBytecode.AddStringConstant('prototype'));
      end;
    end
    else
      FBytecode.Emit(opUndefined);
    FBytecode.Emit(opDefineLet, FBytecode.AddStringConstant('$superProto'), member.Line);

    if member.IsStatic then
      FBytecode.Emit(opLoadLoc, clsLoc);

    savedMethod := FIsMethodCompile;
    FIsMethodCompile := True;
    try
      CompileFunctionExpr(member.Function_);
    finally
      FIsMethodCompile := savedMethod;
    end;

    if member.IsStatic then
    begin
      nameIdx := FBytecode.AddStringConstant(
        PrivateKey(FClassBrand, member.Name));
      case member.Kind of
        fjcmGetter: FBytecode.Emit(opDefinePrivateGetter, nameIdx, member.Line);
        fjcmSetter: FBytecode.Emit(opDefinePrivateSetter, nameIdx, member.Line);
      else
        FBytecode.Emit(opDefinePrivateMethod, nameIdx, member.Line);
      end;
      FBytecode.Emit(opPopEnv);
    end
    else
    begin
      FBytecode.Emit(opPopEnv);
      FBytecode.Emit(opDefineLet,
        FBytecode.AddStringConstant(PrivateSlotName(FClassBrand, i)), member.Line);
    end;
  end;

  { 7. Static fields and static blocks run at class definition time, in source
        order, with `super` bound to the base class. The scope is only created
        when there is static work: an empty scope would shadow the `super` the
        method closures resolve through. }
  hasStaticWork := False;
  for i := 0 to memberCount - 1 do
  begin
    member := ACls.GetMember(i);
    if member.IsStatic and
       ((member.Kind = fjcmField) or (member.Kind = fjcmStaticBlock)) then
      hasStaticWork := True;
  end;

  // A class declaration's own name is bound before its static elements run, so
  // `class C { static { use(C) } }` can read it. The binding is replaced by the
  // enclosing declaration once the whole class expression has finished.
  if hasStaticWork and (ACls.Name <> '') then
  begin
    FBytecode.Emit(opLoadLoc, clsLoc);
    FBytecode.Emit(opDefineLet, FBytecode.AddStringConstant(ACls.Name), ACls.Line);
  end;

  if hasStaticWork then
  begin
    FBytecode.Emit(opPushEnv);
    if isDerived then
      FBytecode.Emit(opLoadLoc, superLoc)
    else
      FBytecode.Emit(opUndefined);
    FBytecode.Emit(opDefineLet, FBytecode.AddStringConstant('super'), ACls.Line);
    if isDerived then
      FBytecode.Emit(opLoadLoc, superLoc)
    else
      FBytecode.Emit(opUndefined);
    FBytecode.Emit(opDefineLet, FBytecode.AddStringConstant('$superProto'), ACls.Line);

    for i := 0 to memberCount - 1 do
    begin
      member := ACls.GetMember(i);
      if not member.IsStatic then Continue;
      if member.Kind = fjcmField then
        CompileStaticField(member, clsLoc, i)
      else if member.Kind = fjcmStaticBlock then
        CompileStaticBlock(member, clsLoc);
    end;

    FBytecode.Emit(opPopEnv);
  end;

  { The class environment closes here: every member is installed and every
    static element has run, so nothing else needs `super` or the computed keys. }
  FBytecode.Emit(opPopEnv);

  FIsStrictMode := savedStrict;
  FClassBrand := savedBrand;
  FClassPrivateNames := savedPrivateNames;
  FPrivateScopeCount := savedScopeCount;
  FBytecode.Emit(opLoadLoc, clsLoc);
end;

procedure TFloriaJSCompiler.CompileFunctionExpr(AFunc: TFloriaJSFunctionExpr);
var
  subCode: TFloriaJSBytecode;
  fnIdx: Int32;
begin
  { A method's name is a property key, not a binding, so `static` and `get` are
    legal method names even in strict code. }
  if not FIsMethodCompile then
    CheckStrictRestrictedName(AFunc.Name, FIsStrictMode);
  subCode := CompileFunctionBody(AFunc.Name, AFunc.Parameters, AFunc.Body, AFunc.IsAsync, AFunc.IsArrow, FIsStrictMode, AFunc.IsAsync and AFunc.IsGenerator);
  subCode.SourceText := AFunc.SourceText;
  subCode.IsNamedExpression := (AFunc.Name <> '') and (not AFunc.IsArrow);
  if AFunc.IsGenerator or AFunc.IsAsync then
    subCode.IsGenerator := True;
  fnIdx := FBytecode.AddSubFunction(subCode);
  FBytecode.Emit(opClosure, fnIdx, AFunc.Line);
end;

procedure TFloriaJSCompiler.CompileDestructuring(APattern: TFloriaJSExprNode; AKind: TFloriaJSTokenKind);
var
  objExpr: TFloriaJSObjectExpr;
  arrExpr: TFloriaJSArrayExpr;
  ident: TFloriaJSIdentifierExpr;
  assignExpr: TFloriaJSAssignExpr;
  spreadExpr: TFloriaJSSpreadExpr;
  member: TFloriaJSMemberExpr;
  propValNode, elemNode, valNode: TFloriaJSExprNode;
  propKey: string;
  nameIdx, i, j, count, skipJump, locIdx, valLoc: Int32;
  extractedList: TStringList;
begin
  if APattern = nil then Exit;

  if APattern is TFloriaJSIdentifierExpr then
  begin
    ident := TFloriaJSIdentifierExpr(APattern);
    if AKind = tkAssign then
    begin
      locIdx := SlotIndex(ident.Name);
      if (IsSlotName(ident.Name)) and (locIdx >= 0) then
        FBytecode.Emit(opSetLoc, locIdx, ident.Line)
      else
      begin
        nameIdx := FBytecode.AddStringConstant(ident.Name);
        FBytecode.Emit(opStoreEnv, nameIdx, ident.Line);
        FBytecode.Emit(opPop);
      end;
    end
    else
    begin
      if (AKind = tkVar) and IsSlotName(ident.Name) then
        FBytecode.Emit(opSetLoc, SlotIndex(ident.Name), ident.Line)
      else
      begin
        nameIdx := FBytecode.AddStringConstant(ident.Name);
        case AKind of
          tkConst: FBytecode.Emit(opDefineConst, nameIdx, ident.Line);
          tkLet:   FBytecode.Emit(opDefineLet, nameIdx, ident.Line);
        else
          FBytecode.Emit(opDefineEnv, nameIdx, ident.Line);
        end;
      end;
    end;
  end
  else if APattern is TFloriaJSMemberExpr then
  begin
    member := TFloriaJSMemberExpr(APattern);
    valLoc := FBytecode.AddNewLocal('$destruct_val');
    FBytecode.Emit(opSetLoc, valLoc);
    CompileExpr(member.Target);
    if member.Computed then
    begin
      CompileExpr(member.PropertyExpr);
      FBytecode.Emit(opLoadLoc, valLoc);
      FBytecode.Emit(opSetProp, 0, member.Line);
      FBytecode.Emit(opPop);
    end
    else
    begin
      nameIdx := FBytecode.AddStringConstant(member.PropertyName);
      FBytecode.Emit(opLoadLoc, valLoc);
      FBytecode.Emit(opSetPropNamed, nameIdx, member.Line);
      FBytecode.Emit(opPop);
    end;
  end
  else if APattern is TFloriaJSAssignExpr then
  begin
    assignExpr := TFloriaJSAssignExpr(APattern);
    FBytecode.Emit(opDup);
    FBytecode.Emit(opUndefined);
    FBytecode.Emit(opStrictEq);
    skipJump := FBytecode.Emit(opJumpIfFalse, 0);
    FBytecode.Emit(opPop);
    CompileExpr(assignExpr.Value);
    FBytecode.PatchJump(skipJump, FBytecode.CurrentIP());
    CompileDestructuring(assignExpr.Target, AKind);
  end
  else if APattern is TFloriaJSObjectExpr then
  begin
    objExpr := TFloriaJSObjectExpr(APattern);
    count := objExpr.GetPropertyCount();
    extractedList := TStringList.Create();
    try
      for i := 0 to count - 1 do
      begin
        if objExpr.GetPropertyKind(i) = fjpkSpread then
        begin
          valNode := objExpr.GetPropertyValue(i);
          if valNode is TFloriaJSSpreadExpr then
            valNode := TFloriaJSSpreadExpr(valNode).Expression;
          FBytecode.Emit(opDup);
          for j := 0 to extractedList.Count - 1 do
            FBytecode.Emit(opConst, FBytecode.AddStringConstant(extractedList[j]));
          FBytecode.Emit(opObjectRest, extractedList.Count, APattern.Line);
          CompileDestructuring(valNode, AKind);
        end
        else if objExpr.GetPropertyKind(i) = fjpkComputed then
        begin
          propValNode := objExpr.GetPropertyValue(i);
          FBytecode.Emit(opDup);
          CompileExpr(objExpr.GetPropertyKeyExpr(i));
          FBytecode.Emit(opGetProp, 0, APattern.Line);
          CompileDestructuring(propValNode, AKind);
        end
        else
        begin
          propKey := objExpr.GetPropertyKey(i);
          extractedList.Add(propKey);
          propValNode := objExpr.GetPropertyValue(i);
          FBytecode.Emit(opDup);
          FBytecode.Emit(opGetPropNamed, FBytecode.AddStringConstant(propKey));
          CompileDestructuring(propValNode, AKind);
        end;
      end;
    finally
      extractedList := nil;
    end;
    FBytecode.Emit(opPop);
  end
  else if APattern is TFloriaJSArrayExpr then
  begin
    FBytecode.Emit(opAssertIterable, 0, APattern.Line);
    arrExpr := TFloriaJSArrayExpr(APattern);
    count := arrExpr.GetElementCount();
    for i := 0 to count - 1 do
    begin
      elemNode := arrExpr.GetElement(i);
      if elemNode = nil then Continue;
      if elemNode is TFloriaJSSpreadExpr then
      begin
        spreadExpr := TFloriaJSSpreadExpr(elemNode);
        FBytecode.Emit(opDup);
        FBytecode.Emit(opGetPropNamed, FBytecode.AddStringConstant('slice'));
        FBytecode.Emit(opSwap);
        FBytecode.Emit(opConst, FBytecode.AddNumberConstant(i));
        FBytecode.Emit(opCall, 1);
        CompileDestructuring(spreadExpr.Expression, AKind);
        Break;
      end
      else
      begin
        FBytecode.Emit(opDup);
        FBytecode.Emit(opConst, FBytecode.AddNumberConstant(i));
        FBytecode.Emit(opGetProp);
        CompileDestructuring(elemNode, AKind);
      end;
    end;
    FBytecode.Emit(opPop);
  end;
end;

procedure TFloriaJSCompiler.CompileVarStmt(AVar: TFloriaJSVarStmt);
var
  i, count, nameIdx: Int32;
  declName: string;
  declInit: TFloriaJSExprNode;
  declPattern: TFloriaJSExprNode;
begin
  count := AVar.GetDeclaratorCount();
  for i := 0 to count - 1 do
  begin
    declName := AVar.GetDeclaratorName(i);
    declPattern := AVar.GetDeclaratorPattern(i);
    declInit := AVar.GetDeclaratorInit(i);
    CheckStrictRestrictedName(declName, FIsStrictMode);

    if AVar.Kind = tkVar then
    begin
      // var bindings were already hoisted at function/program entry.
      // A declaration without an initializer is a no-op at statement position.
      if declInit <> nil then
      begin
        if declPattern <> nil then
        begin
          CompileExpr(declInit);
          FBytecode.Emit(opDup);
          CompileDestructuring(declPattern, tkAssign);
          FBytecode.Emit(opPop);
        end
        else
        begin
          CompileExpr(declInit);
          if IsSlotName(declName) then
            FBytecode.Emit(opStoreLoc, SlotIndex(declName), AVar.Line)
          else
          begin
            nameIdx := FBytecode.AddStringConstant(declName);
            FBytecode.Emit(opStoreEnv, nameIdx, AVar.Line);
          end;
          FBytecode.Emit(opPop);
        end;
      end;
    end
    else
    begin
      if declInit <> nil then
        CompileExpr(declInit)
      else
        FBytecode.Emit(opUndefined);

      if declPattern <> nil then
        CompileDestructuring(declPattern, AVar.Kind)
      else
      begin
        nameIdx := FBytecode.AddStringConstant(declName);
        case AVar.Kind of
          tkConst: FBytecode.Emit(opDefineConst, nameIdx, AVar.Line);
          tkLet:   FBytecode.Emit(opDefineLet, nameIdx, AVar.Line);
        end;
      end;
    end;
  end;
end;

function HasBlockScopedDecls(ABlock: TFloriaJSBlockStmt): Boolean;
var
  i: Int32;
  stmt: TFloriaJSStmtNode;
begin
  Result := False;
  for i := 0 to ABlock.GetStatementCount() - 1 do
  begin
    stmt := ABlock.GetStatement(i);
    if (stmt is TFloriaJSVarStmt) and (TFloriaJSVarStmt(stmt).Kind in [tkLet, tkConst]) then
      Exit(True);
    if stmt is TFloriaJSFunctionDecl then
      Exit(True);
  end;
end;

procedure TFloriaJSCompiler.HoistLexicalDecl(AStmt: TFloriaJSStmtNode);
var
  varStmt: TFloriaJSVarStmt;
  declNames: TStringList;
  i, nameIdx: Int32;
begin
  if not (AStmt is TFloriaJSVarStmt) then
    Exit;
  varStmt := TFloriaJSVarStmt(AStmt);
  if not (varStmt.Kind in [tkLet, tkConst]) then
    Exit;

  declNames := TStringList.Create();
  declNames.CaseSensitive := True;
  try
    for i := 0 to varStmt.GetDeclaratorCount() - 1 do
    begin
      declNames.Clear();
      if varStmt.GetDeclaratorPattern(i) <> nil then
        CollectPatternNames(varStmt.GetDeclaratorPattern(i), declNames)
      else if varStmt.GetDeclaratorName(i) <> '' then
        declNames.Add(varStmt.GetDeclaratorName(i));

      for nameIdx := 0 to declNames.Count - 1 do
        if varStmt.Kind = tkConst then
          FBytecode.Emit(opDeclareConst,
            FBytecode.AddStringConstant(declNames[nameIdx]), varStmt.Line)
        else
          FBytecode.Emit(opDeclareLet,
            FBytecode.AddStringConstant(declNames[nameIdx]), varStmt.Line);
    end;
  finally
    declNames := nil;
  end;
end;

procedure TFloriaJSCompiler.CompileBlockStmt(ABlock: TFloriaJSBlockStmt; AHoistFuncs: Boolean = True);
var
  i, count: Int32;
  needsScope: Boolean;
begin
  count := ABlock.GetStatementCount();
  needsScope := HasBlockScopedDecls(ABlock);
  if needsScope then
  begin
    Inc(FEnvDepth);
    FBytecode.Emit(opPushEnv);

    { Let/const bindings exist from block entry but stay uninitialized until
      their declaration runs, which is the temporal dead zone. }
    for i := 0 to count - 1 do
      HoistLexicalDecl(ABlock.GetStatement(i));
  end;

  if AHoistFuncs then
    for i := 0 to count - 1 do
      if ABlock.GetStatement(i) is TFloriaJSFunctionDecl then
        CompileFunctionDecl(TFloriaJSFunctionDecl(ABlock.GetStatement(i)));

  for i := 0 to count - 1 do
    if not (ABlock.GetStatement(i) is TFloriaJSFunctionDecl) then
      CompileStmt(ABlock.GetStatement(i));

  if needsScope then
  begin
    Dec(FEnvDepth);
    FBytecode.Emit(opPopEnv);
  end;
end;

procedure TFloriaJSCompiler.CompileIfStmt(AIf: TFloriaJSIfStmt);
var
  elseJump, endJump: Int32;
begin
  { An IfStatement's completion value is undefined when neither branch
    produces a value; it does not preserve the previous statement's value. }
  if FIsTopLevel then
  begin
    FBytecode.Emit(opUndefined);
    FBytecode.Emit(opSetLoc, FResultLoc);
  end;

  CompileExpr(AIf.Condition);
  elseJump := FBytecode.Emit(opJumpIfFalse, 0, AIf.Line);

  CompileStmt(AIf.Consequent);

  if AIf.Alternate <> nil then
  begin
    endJump := FBytecode.Emit(opJump, 0);
    FBytecode.PatchJump(elseJump, FBytecode.CurrentIP());
    CompileStmt(AIf.Alternate);
    FBytecode.PatchJump(endJump, FBytecode.CurrentIP());
  end
  else
    FBytecode.PatchJump(elseJump, FBytecode.CurrentIP());
end;

procedure TFloriaJSCompiler.CompileWhileStmt(AWhile: TFloriaJSWhileStmt);
var
  loopStart, exitJump: Int32;
begin
  loopStart := FBytecode.CurrentIP();
  PushLoopContext();
  FLoopStack[FLoopDepth - 1].ContinueTarget := loopStart;

  CompileExpr(AWhile.Condition);
  exitJump := FBytecode.Emit(opJumpIfFalse, 0, AWhile.Line);
  AddBreakJump(exitJump);

  CompileStmt(AWhile.Body);
  FBytecode.Emit(opJump, loopStart);

  PopLoopContext(FBytecode.CurrentIP());
end;

procedure TFloriaJSCompiler.CompileForStmt(AFor: TFloriaJSForStmt);
var
  i, loopStart, exitJump, contTarget: Int32;
  initVar: TFloriaJSVarStmt;
  hasBlockScopedInit: Boolean;
  copyNames: TStringList;
  normalExitIP, afterLoopJump, breakCleanupIP: Int32;
  nameIdx: Int32;
begin
  initVar := nil;
  if (AFor.Init <> nil) and (AFor.Init is TFloriaJSVarStmt) then
    initVar := TFloriaJSVarStmt(AFor.Init);
  hasBlockScopedInit := (initVar <> nil) and (initVar.Kind in [tkLet, tkConst]);
  copyNames := nil;
  exitJump := -1;

  try
    { The for-loop lexical scope contains the loop bindings for the initial
      test/update and is the parent of the per-iteration body environments. }
    if hasBlockScopedInit then
    begin
      Inc(FEnvDepth);
      FBytecode.Emit(opPushEnv);
      HoistLexicalDecl(TFloriaJSStmtNode(initVar));
      CompileVarStmt(initVar);

      if initVar.Kind = tkLet then
      begin
        copyNames := TStringList.Create();
        for i := 0 to initVar.GetDeclaratorCount() - 1 do
          copyNames.Add(initVar.GetDeclaratorName(i));
      end;
    end
    else if AFor.Init <> nil then
    begin
      if AFor.Init is TFloriaJSStmtNode then
        CompileStmt(TFloriaJSStmtNode(AFor.Init))
      else if AFor.Init is TFloriaJSExprNode then
      begin
        CompileExpr(TFloriaJSExprNode(AFor.Init));
        FBytecode.Emit(opPop);
      end;
    end;

    loopStart := FBytecode.CurrentIP();
    PushLoopContext(AFor.LabelName);

    if AFor.Test <> nil then
    begin
      CompileExpr(AFor.Test);
      exitJump := FBytecode.Emit(opJumpIfFalse, 0, AFor.Line);
    end;

    { Each iteration gets a fresh binding for let/const loop variables. The
      update expression runs after this environment is popped, so closures
      created by the body keep the value from their own iteration. }
    if hasBlockScopedInit then
    begin
      Inc(FEnvDepth);
      FBytecode.Emit(opPushEnv);

      for i := 0 to initVar.GetDeclaratorCount() - 1 do
      begin
        nameIdx := FBytecode.AddStringConstant(initVar.GetDeclaratorName(i));
        FBytecode.Emit(opLoadEnv, nameIdx);
        if initVar.Kind = tkConst then
          FBytecode.Emit(opDefineConst, nameIdx, initVar.Line)
        else
          FBytecode.Emit(opDefineLet, nameIdx, initVar.Line);
      end;

      { break/continue must not pop this per-iteration environment themselves;
        the compiler-generated copy/pop and break-cleanup paths do that. }
      FLoopStack[FLoopDepth - 1].EnvDepth := FEnvDepth;
    end;

    CompileStmt(AFor.Body);

    { A continue arrives here with the per-iteration environment still active. }
    contTarget := FBytecode.CurrentIP();
    FLoopStack[FLoopDepth - 1].ContinueTarget := contTarget;
    for i := 0 to High(FLoopStack[FLoopDepth - 1].ContinueJumps) do
      FBytecode.PatchJump(FLoopStack[FLoopDepth - 1].ContinueJumps[i], contTarget);
    SetLength(FLoopStack[FLoopDepth - 1].ContinueJumps, 0);

    if hasBlockScopedInit then
    begin
      if (copyNames <> nil) and (copyNames.Count > 0) then
      begin
        { Preserve body modifications (including calls through closures) in the
          loop binding, then destroy/detach this iteration's environment. }
        for i := 0 to copyNames.Count - 1 do
          FBytecode.Emit(opLoadEnv, FBytecode.AddStringConstant(copyNames[i]));

        Dec(FEnvDepth);
        FBytecode.Emit(opPopEnv);

        for i := copyNames.Count - 1 downto 0 do
        begin
          FBytecode.Emit(opStoreEnv, FBytecode.AddStringConstant(copyNames[i]));
          FBytecode.Emit(opPop);
        end;
      end
      else
      begin
        Dec(FEnvDepth);
        FBytecode.Emit(opPopEnv);
      end;
    end;

    if AFor.Update <> nil then
    begin
      CompileExpr(AFor.Update);
      FBytecode.Emit(opPop);
    end;

    FBytecode.Emit(opJump, loopStart);

    if hasBlockScopedInit then
    begin
      { Test-false exit: only the outer loop environment remains. }
      normalExitIP := FBytecode.CurrentIP();
      if exitJump >= 0 then
        FBytecode.PatchJump(exitJump, normalExitIP);
      Dec(FEnvDepth);
      FBytecode.Emit(opPopEnv);

      afterLoopJump := FBytecode.Emit(opJump, 0);

      { Break exit: the body's per-iteration environment is still active, then
        the outer loop environment. }
      breakCleanupIP := FBytecode.CurrentIP();
      FBytecode.Emit(opPopEnv);
      FBytecode.Emit(opPopEnv);

      FBytecode.PatchJump(afterLoopJump, FBytecode.CurrentIP());
      PopLoopContext(breakCleanupIP);
    end
    else
    begin
      if exitJump >= 0 then
        FBytecode.PatchJump(exitJump, FBytecode.CurrentIP());
      PopLoopContext(FBytecode.CurrentIP());
    end;
  finally
    copyNames := nil;
  end;
end;


{ `for…of` over the iteration protocol.

  Shape: the iterator lives in a local slot. Each iteration peeks it and asks
  for the next value; when exhausted the opcode jumps past the loop. The value
  is left on the stack as the loop binding, so a `let`/`const` binding can be
  defined from it and a `var` binding stored from it. }
procedure TFloriaJSCompiler.CompileForOfStmt(AForInOf: TFloriaJSForInOfStmt; AIterLoc: Int32);
var
  i, nameIdx, loopStart, exitJump, contTarget: Int32;
  isBlockScoped: Boolean;
begin
  CompileExpr(AForInOf.Iterable);
  FBytecode.Emit(opForOfInit);
  FBytecode.Emit(opSetLoc, AIterLoc);

  loopStart := FBytecode.CurrentIP();
  PushLoopContext(AForInOf.LabelName);

  { Pushes the next value, or jumps past the loop when done. }
  FBytecode.Emit(opLoadLoc, AIterLoc);
  exitJump := FBytecode.Emit(opForOfNext, 0, AForInOf.Line);
  AddBreakJump(exitJump, AForInOf.LabelName);

  isBlockScoped := AForInOf.VarKind in [tkLet, tkConst];
  if isBlockScoped then
  begin
    Inc(FEnvDepth);
    FBytecode.Emit(opPushEnv);
  end;

  { A destructuring target consumes the value from the stack and binds every
    name in the pattern. }
  if AForInOf.Pattern <> nil then
  begin
    CompileDestructuring(AForInOf.Pattern, AForInOf.VarKind);
    CompileStmt(AForInOf.Body);
    if isBlockScoped then
    begin
      Dec(FEnvDepth);
      FBytecode.Emit(opPopEnv);
    end;

    contTarget := FBytecode.CurrentIP();
    FLoopStack[FLoopDepth - 1].ContinueTarget := contTarget;
    for i := 0 to High(FLoopStack[FLoopDepth - 1].ContinueJumps) do
      FBytecode.PatchJump(FLoopStack[FLoopDepth - 1].ContinueJumps[i], contTarget);
    SetLength(FLoopStack[FLoopDepth - 1].ContinueJumps, 0);

    FBytecode.Emit(opJump, loopStart);
    PopLoopContext(FBytecode.CurrentIP());
    Exit;
  end;

  nameIdx := FBytecode.AddStringConstant(AForInOf.VarName);
  if AForInOf.VarKind = tkConst then
    FBytecode.Emit(opDefineConst, nameIdx, AForInOf.Line)
  else if AForInOf.VarKind = tkLet then
    FBytecode.Emit(opDefineLet, nameIdx, AForInOf.Line)
  else
  begin
    { The value is on the stack; store it and drop it. }
    if IsSlotName(AForInOf.VarName) then
      FBytecode.Emit(opStoreLoc, SlotIndex(AForInOf.VarName), AForInOf.Line)
    else
      FBytecode.Emit(opStoreEnv, nameIdx, AForInOf.Line);
    FBytecode.Emit(opPop);
  end;

  CompileStmt(AForInOf.Body);

  if isBlockScoped then
  begin
    Dec(FEnvDepth);
    FBytecode.Emit(opPopEnv);
  end;

  contTarget := FBytecode.CurrentIP();
  FLoopStack[FLoopDepth - 1].ContinueTarget := contTarget;
  for i := 0 to High(FLoopStack[FLoopDepth - 1].ContinueJumps) do
    FBytecode.PatchJump(FLoopStack[FLoopDepth - 1].ContinueJumps[i], contTarget);
  SetLength(FLoopStack[FLoopDepth - 1].ContinueJumps, 0);

  FBytecode.Emit(opJump, loopStart);
  PopLoopContext(FBytecode.CurrentIP());
end;

procedure TFloriaJSCompiler.CompileForAwaitOfStmt(AForInOf: TFloriaJSForInOfStmt;
  AIterLoc: Int32);
var
  i, nameIdx, loopStart, doneJump, doneTarget, afterLoop: Int32;
  isBlockScoped: Boolean;
begin
  CompileExpr(AForInOf.Iterable);
  FBytecode.Emit(opForAwaitInit);
  FBytecode.Emit(opSetLoc, AIterLoc);

  loopStart := FBytecode.CurrentIP();
  PushLoopContext(AForInOf.LabelName);

  { step = await iterator.next() }
  FBytecode.Emit(opLoadLoc, AIterLoc);
  FBytecode.Emit(opGetPropNamed, FBytecode.AddStringConstant('next'));
  FBytecode.Emit(opLoadLoc, AIterLoc);
  FBytecode.Emit(opCall, 0, AForInOf.Line);
  FBytecode.Emit(opAwait, 0, AForInOf.Line);

  { Keep the step on the stack for the exit path while inspecting done. }
  FBytecode.Emit(opDup);
  FBytecode.Emit(opGetPropNamed, FBytecode.AddStringConstant('done'));
  doneJump := FBytecode.Emit(opJumpIfTrue, 0, AForInOf.Line);

  { value = await step.value }
  FBytecode.Emit(opGetPropNamed, FBytecode.AddStringConstant('value'));
  FBytecode.Emit(opAwait, 0, AForInOf.Line);

  isBlockScoped := AForInOf.VarKind in [tkLet, tkConst];
  if isBlockScoped then
  begin
    Inc(FEnvDepth);
    FBytecode.Emit(opPushEnv);
  end;

  if AForInOf.Pattern <> nil then
    CompileDestructuring(AForInOf.Pattern, AForInOf.VarKind)
  else
  begin
    nameIdx := FBytecode.AddStringConstant(AForInOf.VarName);
    if AForInOf.VarKind = tkConst then
      FBytecode.Emit(opDefineConst, nameIdx, AForInOf.Line)
    else if AForInOf.VarKind = tkLet then
      FBytecode.Emit(opDefineLet, nameIdx, AForInOf.Line)
    else
    begin
      if IsSlotName(AForInOf.VarName) then
        FBytecode.Emit(opStoreLoc, SlotIndex(AForInOf.VarName), AForInOf.Line)
      else
        FBytecode.Emit(opStoreEnv, nameIdx, AForInOf.Line);
      FBytecode.Emit(opPop);
    end;
  end;

  CompileStmt(AForInOf.Body);

  if isBlockScoped then
  begin
    Dec(FEnvDepth);
    FBytecode.Emit(opPopEnv);
  end;

  FLoopStack[FLoopDepth - 1].ContinueTarget := loopStart;
  for i := 0 to High(FLoopStack[FLoopDepth - 1].ContinueJumps) do
    FBytecode.PatchJump(FLoopStack[FLoopDepth - 1].ContinueJumps[i], loopStart);
  SetLength(FLoopStack[FLoopDepth - 1].ContinueJumps, 0);

  FBytecode.Emit(opJump, loopStart);

  { The done branch still has the step object on the stack. Breaks jump past
    that cleanup because they never leave a step on the stack. }
  doneTarget := FBytecode.CurrentIP();
  FBytecode.PatchJump(doneJump, doneTarget);
  FBytecode.Emit(opPop);
  afterLoop := FBytecode.CurrentIP();
  PopLoopContext(afterLoop);
end;

procedure TFloriaJSCompiler.CompileForInOfStmt(AForInOf: TFloriaJSForInOfStmt);
var
  i, iterLoc, idxLoc, lenLoc, varLoc, nameIdx: Int32;
  loopStart, exitJump, contTarget: Int32;
  isBlockScoped: Boolean;
begin
  iterLoc := FBytecode.AddNewLocal('$iter');
  idxLoc := FBytecode.AddNewLocal('$idx');
  lenLoc := FBytecode.AddNewLocal('$len');

  { `for…of` walks the iteration protocol; `for…in` keeps the array-of-keys
    shape below because it enumerates property names. }
  if AForInOf.IsOf then
  begin
    if AForInOf.IsAwait then
      CompileForAwaitOfStmt(AForInOf, iterLoc)
    else
      CompileForOfStmt(AForInOf, iterLoc);
    Exit;
  end;

  // Evaluate iterable
  CompileExpr(AForInOf.Iterable);
  FBytecode.Emit(opForInInit);
  FBytecode.Emit(opSetLoc, iterLoc);

  // Initialize index to 0
  FBytecode.Emit(opZero);
  FBytecode.Emit(opSetLoc, idxLoc);

  // Get length
  FBytecode.Emit(opLoadLoc, iterLoc);
  FBytecode.Emit(opGetPropNamed, FBytecode.AddStringConstant('length'));
  FBytecode.Emit(opSetLoc, lenLoc);

  // Loop test: idx < len
  loopStart := FBytecode.CurrentIP();
  PushLoopContext(AForInOf.LabelName);

  FBytecode.Emit(opLoadLoc, idxLoc);
  FBytecode.Emit(opLoadLoc, lenLoc);
  FBytecode.Emit(opLt);
  exitJump := FBytecode.Emit(opJumpIfFalse, 0);
  AddBreakJump(exitJump, AForInOf.LabelName);

  // Fetch current element/key: iter[idx]
  FBytecode.Emit(opLoadLoc, iterLoc);
  FBytecode.Emit(opLoadLoc, idxLoc);
  FBytecode.Emit(opGetProp);

  // Bind to loop variable
  isBlockScoped := AForInOf.VarKind in [tkLet, tkConst];
  if isBlockScoped then
  begin
    Inc(FEnvDepth);
    FBytecode.Emit(opPushEnv);
  end;

  if AForInOf.Pattern <> nil then
    CompileDestructuring(AForInOf.Pattern, AForInOf.VarKind)
  else
  begin
    nameIdx := FBytecode.AddStringConstant(AForInOf.VarName);
    if AForInOf.VarKind in [tkLet, tkConst] then
    begin
      case AForInOf.VarKind of
        tkConst: FBytecode.Emit(opDefineConst, nameIdx, AForInOf.Line);
        tkLet:   FBytecode.Emit(opDefineLet, nameIdx, AForInOf.Line);
      end;
    end
    else
    begin
      if IsSlotName(AForInOf.VarName) then
        FBytecode.Emit(opStoreLoc, SlotIndex(AForInOf.VarName), AForInOf.Line)
      else
        FBytecode.Emit(opStoreEnv, nameIdx, AForInOf.Line);
      FBytecode.Emit(opPop);
    end;
  end;

  // Compile body
  CompileStmt(AForInOf.Body);

  if isBlockScoped then
  begin
    Dec(FEnvDepth);
    FBytecode.Emit(opPopEnv);
  end;

  // Continue target: increment idx
  contTarget := FBytecode.CurrentIP();
  FLoopStack[FLoopDepth - 1].ContinueTarget := contTarget;
  for i := 0 to High(FLoopStack[FLoopDepth - 1].ContinueJumps) do
    FBytecode.PatchJump(FLoopStack[FLoopDepth - 1].ContinueJumps[i], contTarget);
  SetLength(FLoopStack[FLoopDepth - 1].ContinueJumps, 0);

  FBytecode.Emit(opLoadLoc, idxLoc);
  FBytecode.Emit(opOne);
  FBytecode.Emit(opAdd);
  FBytecode.Emit(opSetLoc, idxLoc);

  FBytecode.Emit(opJump, loopStart);
  PopLoopContext(FBytecode.CurrentIP());
end;

procedure TFloriaJSCompiler.CompileSwitchStmt(ASwitch: TFloriaJSSwitchStmt);
var
  discLoc, i, s, count, defaultIdx, defaultJump, endJump, clauseIP, endIP: Int32;
  testJumps: array of Int32;
  caseClause: TFloriaJSSwitchCase;
  needsScope: Boolean;
  stmt: TFloriaJSStmtNode;
begin
  count := ASwitch.GetCaseCount();

  needsScope := False;
  for i := 0 to count - 1 do
  begin
    caseClause := ASwitch.GetCase(i);
    for s := 0 to caseClause.GetStatementCount() - 1 do
    begin
      stmt := caseClause.GetStatement(s);
      if (stmt is TFloriaJSVarStmt) and (TFloriaJSVarStmt(stmt).Kind in [tkLet, tkConst]) then
        needsScope := True
      else if stmt is TFloriaJSFunctionDecl then
        needsScope := True;
    end;
  end;

  discLoc := FBytecode.AddNewLocal('$disc');
  CompileExpr(ASwitch.Discriminant);
  FBytecode.Emit(opSetLoc, discLoc);

  if needsScope then
  begin
    Inc(FEnvDepth);
    FBytecode.Emit(opPushEnv);

    for i := 0 to count - 1 do
    begin
      caseClause := ASwitch.GetCase(i);
      for s := 0 to caseClause.GetStatementCount() - 1 do
        HoistLexicalDecl(caseClause.GetStatement(s));
    end;
  end;

  PushLoopContext('', False); // For unlabelled break

  // Hoist function declarations from all case clauses
  for i := 0 to count - 1 do
  begin
    caseClause := ASwitch.GetCase(i);
    for s := 0 to caseClause.GetStatementCount() - 1 do
      if caseClause.GetStatement(s) is TFloriaJSFunctionDecl then
        CompileFunctionDecl(TFloriaJSFunctionDecl(caseClause.GetStatement(s)));
  end;

  SetLength(testJumps, count);
  defaultIdx := -1;
  defaultJump := -1;
  endJump := -1;

  // Test clauses
  for i := 0 to count - 1 do
  begin
    caseClause := ASwitch.GetCase(i);
    if not caseClause.IsDefault then
    begin
      FBytecode.Emit(opLoadLoc, discLoc);
      CompileExpr(caseClause.Test);
      FBytecode.Emit(opStrictEq);
      testJumps[i] := FBytecode.Emit(opJumpIfTrue, 0);
    end
    else
    begin
      defaultIdx := i;
      testJumps[i] := -1;
    end;
  end;

  // Jump to default clause or end
  if defaultIdx >= 0 then
    defaultJump := FBytecode.Emit(opJump, 0)
  else
    endJump := FBytecode.Emit(opJump, 0);

  // Emit case bodies in order
  for i := 0 to count - 1 do
  begin
    caseClause := ASwitch.GetCase(i);
    clauseIP := FBytecode.CurrentIP();
    if not caseClause.IsDefault then
      FBytecode.PatchJump(testJumps[i], clauseIP)
    else
      FBytecode.PatchJump(defaultJump, clauseIP);

    for s := 0 to caseClause.GetStatementCount() - 1 do
      if not (caseClause.GetStatement(s) is TFloriaJSFunctionDecl) then
        CompileStmt(caseClause.GetStatement(s));
  end;

  endIP := FBytecode.CurrentIP();
  if defaultIdx < 0 then
    FBytecode.PatchJump(endJump, endIP);

  PopLoopContext(endIP);

  if needsScope then
  begin
    Dec(FEnvDepth);
    FBytecode.Emit(opPopEnv);
  end;
end;

procedure TFloriaJSCompiler.CompileLabeledStmt(ALabeled: TFloriaJSLabeledStmt);
begin
  PushLoopContext(ALabeled.LabelName, False);
  CompileStmt(ALabeled.Body);
  PopLoopContext(FBytecode.CurrentIP());
end;

procedure TFloriaJSCompiler.CompileReturnStmt(ARet: TFloriaJSReturnStmt);
var
  k, tmpRet: Int32;
begin
  if ARet.Argument <> nil then
    CompileExpr(ARet.Argument)
  else
    FBytecode.Emit(opUndefined);

  { An async generator awaits an explicit return value before completing. }
  if FBytecode.IsAsyncGenerator and (ARet.Argument <> nil) then
    FBytecode.Emit(opAwait, 0, ARet.Line);

  if FTryDepth > 0 then
  begin
    tmpRet := FBytecode.AddLocal('$return');
    FBytecode.Emit(opSetLoc, tmpRet);
    for k := FTryDepth - 1 downto 0 do
    begin
      if FTryStack[k] <> nil then
        CompileStmt(FTryStack[k]);
      FBytecode.Emit(opPopTry);
    end;
    FBytecode.Emit(opLoadLoc, tmpRet);
  end;

  for k := FEnvDepth - 1 downto 0 do
    FBytecode.Emit(opPopEnv);

  FBytecode.Emit(opReturn, 0, ARet.Line);
end;

procedure TFloriaJSCompiler.CompileTryStmt(ATry: TFloriaJSTryStmt);
var
  tryIdx, endJump, nameIdx, tmpErr: Int32;
begin
  if ATry.CatchBlock <> nil then
  begin
    if FTryDepth >= Length(FTryStack) then
      SetLength(FTryStack, Length(FTryStack) * 2);
    FTryStack[FTryDepth] := ATry.FinallyBlock;
    Inc(FTryDepth);

    tryIdx := FBytecode.Emit(opPushTry, 0, ATry.Line);
    CompileStmt(ATry.Block);
    FBytecode.Emit(opPopTry);
    Dec(FTryDepth);

    endJump := FBytecode.Emit(opJump, 0);

    FBytecode.PatchJump(tryIdx, FBytecode.CurrentIP());
    if ATry.CatchParam <> '' then
    begin
      CheckStrictRestrictedName(ATry.CatchParam, FIsStrictMode);
      FBytecode.Emit(opPushEnv);
      nameIdx := FBytecode.AddStringConstant(ATry.CatchParam);
      { The catch parameter belongs to the new catch environment, not to the
        frame's variable environment. }
      FBytecode.Emit(opDefineLet, nameIdx, ATry.Line);
    end
    else
      FBytecode.Emit(opPop);

    FCatchParam := ATry.CatchParam;
    CompileStmt(ATry.CatchBlock);
    FCatchParam := '';

    if ATry.CatchParam <> '' then
      FBytecode.Emit(opPopEnv);

    FBytecode.PatchJump(endJump, FBytecode.CurrentIP());

    if ATry.FinallyBlock <> nil then
      CompileStmt(ATry.FinallyBlock);
  end
  else
  begin
    if FTryDepth >= Length(FTryStack) then
      SetLength(FTryStack, Length(FTryStack) * 2);
    FTryStack[FTryDepth] := ATry.FinallyBlock;
    Inc(FTryDepth);

    tryIdx := FBytecode.Emit(opPushTry, 0, ATry.Line);
    CompileStmt(ATry.Block);
    FBytecode.Emit(opPopTry);
    Dec(FTryDepth);

    if ATry.FinallyBlock <> nil then
      CompileStmt(ATry.FinallyBlock);
    endJump := FBytecode.Emit(opJump, 0);

    FBytecode.PatchJump(tryIdx, FBytecode.CurrentIP());
    tmpErr := FBytecode.AddNewLocal('$finallyErr');
    FBytecode.Emit(opSetLoc, tmpErr);
    if ATry.FinallyBlock <> nil then
      CompileStmt(ATry.FinallyBlock);
    FBytecode.Emit(opLoadLoc, tmpErr);
    FBytecode.Emit(opThrow, 0, ATry.Line);

    FBytecode.PatchJump(endJump, FBytecode.CurrentIP());
  end;
end;

procedure TFloriaJSCompiler.CompileWithStmt(AWith: TFloriaJSWithStmt);
begin
  if FIsStrictMode then
    raise EFloriaJSCompileError.Create('SyntaxError: Strict mode code may not include a with statement');
  CompileExpr(AWith.ObjectExpr);
  FBytecode.Emit(opPushWith, 0, AWith.Line);
  CompileStmt(AWith.Body);
  FBytecode.Emit(opPopEnv, 0, AWith.Line);
end;

procedure TFloriaJSCompiler.CompileThrowStmt(AThrow: TFloriaJSThrowStmt);
begin
  CompileExpr(AThrow.Expression);
  FBytecode.Emit(opThrow, 0, AThrow.Line);
end;

procedure TFloriaJSCompiler.CompileBreakStmt(ABreak: TFloriaJSBreakStmt);
var
  jumpIdx, targetDepth, i, k: Int32;
begin
  targetDepth := -1;
  if ABreak.LabelName <> '' then
  begin
    for i := FLoopDepth - 1 downto 0 do
      if FLoopStack[i].LabelName = ABreak.LabelName then
      begin
        targetDepth := i;
        Break;
      end;
  end
  else if FLoopDepth > 0 then
    targetDepth := FLoopDepth - 1;

  if targetDepth >= 0 then
  begin
    for k := FTryDepth - 1 downto FLoopStack[targetDepth].TryDepth do
    begin
      if FTryStack[k] <> nil then
        CompileStmt(FTryStack[k]);
      FBytecode.Emit(opPopTry);
    end;
    for k := FEnvDepth - 1 downto FLoopStack[targetDepth].EnvDepth do
      FBytecode.Emit(opPopEnv);
  end;

  if targetDepth < 0 then
  begin
    { `break` outside a loop or switch, or with no matching label, is an early
      SyntaxError. Emitting an unpatched jump here used to loop forever. }
    if ABreak.LabelName = '' then
      raise EFloriaJSCompileError.Create('SyntaxError: Illegal break statement')
    else
      raise EFloriaJSCompileError.Create(
        'SyntaxError: Undefined label ''' + ABreak.LabelName + '''');
  end;

  jumpIdx := FBytecode.Emit(opJump, 0, ABreak.Line);
  AddBreakJump(jumpIdx, ABreak.LabelName);
end;

procedure TFloriaJSCompiler.CompileContinueStmt(AContinue: TFloriaJSContinueStmt);
var
  jumpIdx, targetDepth, i, k: Int32;
begin
  targetDepth := -1;
  if AContinue.LabelName <> '' then
  begin
    for i := FLoopDepth - 1 downto 0 do
      if (FLoopStack[i].LabelName = AContinue.LabelName) and FLoopStack[i].IsLoop then
      begin
        targetDepth := i;
        Break;
      end;
  end
  else
  begin
    for i := FLoopDepth - 1 downto 0 do
      if FLoopStack[i].IsLoop then
      begin
        targetDepth := i;
        Break;
      end;
  end;

  if targetDepth >= 0 then
  begin
    for k := FTryDepth - 1 downto FLoopStack[targetDepth].TryDepth do
    begin
      if FTryStack[k] <> nil then
        CompileStmt(FTryStack[k]);
      FBytecode.Emit(opPopTry);
    end;
    for k := FEnvDepth - 1 downto FLoopStack[targetDepth].EnvDepth do
      FBytecode.Emit(opPopEnv);
  end;

  if targetDepth < 0 then
  begin
    if AContinue.LabelName = '' then
      raise EFloriaJSCompileError.Create('SyntaxError: Illegal continue statement')
    else
      raise EFloriaJSCompileError.Create(
        'SyntaxError: Undefined label ''' + AContinue.LabelName + '''');
  end;

  jumpIdx := FBytecode.Emit(opJump, 0, AContinue.Line);
  AddContinueJump(jumpIdx, AContinue.LabelName);
end;

procedure TFloriaJSCompiler.CompileFunctionDecl(AFuncDecl: TFloriaJSFunctionDecl);
var
  subCode: TFloriaJSBytecode;
  fnIdx, nameIdx: Int32;
begin
  CheckStrictRestrictedName(AFuncDecl.Name, FIsStrictMode);
  subCode := CompileFunctionBody(AFuncDecl.Name, AFuncDecl.Parameters, AFuncDecl.Body, AFuncDecl.IsAsync, False, FIsStrictMode, AFuncDecl.IsAsync and AFuncDecl.IsGenerator);
  subCode.SourceText := AFuncDecl.SourceText;
  if AFuncDecl.IsGenerator or AFuncDecl.IsAsync then
    subCode.IsGenerator := True;
  fnIdx := FBytecode.AddSubFunction(subCode);
  nameIdx := FBytecode.AddStringConstant(AFuncDecl.Name);
  FBytecode.Emit(opClosure, fnIdx, AFuncDecl.Line);
  FBytecode.Emit(opDefineEnv, nameIdx, AFuncDecl.Line);
end;

end.

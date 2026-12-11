{ ************************************************************************** }
{                                                                          }
{   Floria JS (floriajs) — Abstract Syntax Tree (AST)                      }
{                                                                          }
{   Defines AST node classes representing JavaScript expressions,          }
{   statements, and declarative FTML component hierarchies.                }
{                                                                          }
{   Copyright (c) 2026 Dio Affriza                                         }
{   SPDX-License-Identifier: MPL-2.0                                       }
{                                                                          }
{ ************************************************************************** }

unit floria.js.ast;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, floria.js.lexer, floria.js.types;

type
  { Forward Declarations }
  TFloriaJSASTNode = class;
  TFloriaJSExprNode = class;
  TFloriaJSStmtNode = class;
  IFloriaJSASTVisitor = interface;

  { Base AST Node }
  TFloriaJSASTNode = class
  private
    FLine: Integer;
    FColumn: Integer;
    FRefCount: Integer;
    FSourceStart: Integer;
    FSourceEnd: Integer;
  public
    constructor Create(ALine, AColumn: Integer);
    destructor Destroy(); override;

    procedure Accept(AVisitor: IFloriaJSASTVisitor); virtual; abstract;

    { Reference counting for nodes that can be shared between several owners.
      A node starts with a single reference, held by the node that owns it.
      Retain adds a reference, Release drops one and destroys the node once its
      last reference is gone. It is used for the body of a function, which is
      shared between the declaration and every closure created from it. }
    procedure Retain;
    procedure Release;

    property Line: Integer read FLine write FLine;
    property Column: Integer read FColumn write FColumn;
    { The byte span of the node in the original source, when the parser recorded
      it. Used by `Function.prototype.toString`. }
    property SourceStart: Integer read FSourceStart write FSourceStart;
    property SourceEnd: Integer read FSourceEnd write FSourceEnd;
    property RefCount: Integer read FRefCount;
  end;

  { Base Expression Node }
  TFloriaJSExprNode = class(TFloriaJSASTNode)
  end;

  { Base Statement Node }
  TFloriaJSStmtNode = class(TFloriaJSASTNode)
  end;

  { ────────────────────────────────────────────────────────────────────────── }
  { Expressions                                                                }
  { ────────────────────────────────────────────────────────────────────────── }

  { Literal: numbers, strings, booleans, null, undefined }
  TFloriaJSLiteralExpr = class(TFloriaJSExprNode)
  private
    FValueType: TFloriaJSType;
    FStringVal: string;
    FNumberVal: Double;
    FBoolVal: Boolean;
    FIsLegacyOctal: Boolean;
    FIsLegacyOctalEscape: Boolean;
  public
    constructor CreateNumber(ANum: Double; ALine, ACol: Integer);
    constructor CreateBigInt(const ADigits: string; ALine, ACol: Integer);
    constructor CreateString(const AStr: string; ALine, ACol: Integer);
    constructor CreateBoolean(ABool: Boolean; ALine, ACol: Integer);
    constructor CreateNull(ALine, ACol: Integer);
    constructor CreateUndefined(ALine, ACol: Integer);

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    property ValueType: TFloriaJSType read FValueType;
    property StringVal: string read FStringVal;
    property NumberVal: Double read FNumberVal;
    property IsLegacyOctal: Boolean read FIsLegacyOctal write FIsLegacyOctal;
    property IsLegacyOctalEscape: Boolean read FIsLegacyOctalEscape write FIsLegacyOctalEscape;
    property BoolVal: Boolean read FBoolVal;
  end;

  { Identifier / Variable Reference }
  TFloriaJSIdentifierExpr = class(TFloriaJSExprNode)
  private
    FName: string;
  public
    constructor Create(const AName: string; ALine, ACol: Integer);

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    property Name: string read FName write FName;
  end;

  { Unary Expression: +x, -x, !x, ~x, ++x, --x, x++, x--, typeof x, delete x }
  TFloriaJSUnaryExpr = class(TFloriaJSExprNode)
  private
    FOperator: TFloriaJSTokenKind;
    FOperand: TFloriaJSExprNode;
    FIsPrefix: Boolean;
  public
    constructor Create(AOp: TFloriaJSTokenKind; AOperand: TFloriaJSExprNode; AIsPrefix: Boolean; ALine, ACol: Integer);
    destructor Destroy(); override;

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    property Op: TFloriaJSTokenKind read FOperator;
    property OpKind: TFloriaJSTokenKind read FOperator;
    property Operand: TFloriaJSExprNode read FOperand;
    property IsPrefix: Boolean read FIsPrefix;
  end;

  { Binary Expression: a + b, a * b, a === b, a && b, etc. }
  TFloriaJSBinaryExpr = class(TFloriaJSExprNode)
  private
    FLeft: TFloriaJSExprNode;
    FOperator: TFloriaJSTokenKind;
    FRight: TFloriaJSExprNode;
  public
    constructor Create(ALeft: TFloriaJSExprNode; AOp: TFloriaJSTokenKind; ARight: TFloriaJSExprNode; ALine, ACol: Integer);
    destructor Destroy(); override;

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    function  ExtractLeft(): TFloriaJSExprNode;
    function  ExtractRight(): TFloriaJSExprNode;

    property Left: TFloriaJSExprNode read FLeft;
    property Op: TFloriaJSTokenKind read FOperator;
    property OpKind: TFloriaJSTokenKind read FOperator;
    property Right: TFloriaJSExprNode read FRight;
  end;

  { Conditional / Ternary Expression: cond ? expr1 : expr2 }
  TFloriaJSConditionalExpr = class(TFloriaJSExprNode)
  private
    FCondition: TFloriaJSExprNode;
    FConsequent: TFloriaJSExprNode;
    FAlternate: TFloriaJSExprNode;
  public
    constructor Create(ACond, AConsequent, AAlternate: TFloriaJSExprNode; ALine, ACol: Integer);
    destructor Destroy(); override;

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    property Condition: TFloriaJSExprNode read FCondition;
    property Consequent: TFloriaJSExprNode read FConsequent;
    property Alternate: TFloriaJSExprNode read FAlternate;
  end;

  { Assignment Expression: a = b, a += b, etc. }
  TFloriaJSAssignExpr = class(TFloriaJSExprNode)
  private
    FTarget: TFloriaJSExprNode;
    FOperator: TFloriaJSTokenKind;
    FValue: TFloriaJSExprNode;
  public
    constructor Create(ATarget: TFloriaJSExprNode; AOp: TFloriaJSTokenKind; AValue: TFloriaJSExprNode; ALine, ACol: Integer);
    destructor Destroy(); override;

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    function  ExtractTarget(): TFloriaJSExprNode;
    function  ExtractValue(): TFloriaJSExprNode;

    property Target: TFloriaJSExprNode read FTarget;
    property Op: TFloriaJSTokenKind read FOperator;
    property OpKind: TFloriaJSTokenKind read FOperator;
    property Value: TFloriaJSExprNode read FValue;
  end;

  { Member Expression: obj.prop or obj[prop] }
  TFloriaJSMemberExpr = class(TFloriaJSExprNode)
  private
    FTarget: TFloriaJSExprNode;
    FPropertyExpr: TFloriaJSExprNode;
    FPropertyName: string;
    FComputed: Boolean;
    FIsOptional: Boolean;
    FIsPrivate: Boolean;
  public
    constructor CreateNamed(ATarget: TFloriaJSExprNode; const APropName: string; ALine, ACol: Integer; AIsOptional: Boolean = False);
    constructor CreateComputed(ATarget, APropExpr: TFloriaJSExprNode; ALine, ACol: Integer; AIsOptional: Boolean = False);
    destructor Destroy(); override;

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    property Target: TFloriaJSExprNode read FTarget;
    property PropertyExpr: TFloriaJSExprNode read FPropertyExpr;
    property PropertyName: string read FPropertyName;
    property Computed: Boolean read FComputed;
    property IsOptional: Boolean read FIsOptional;
    { True for a `this.#x` access, which reads the private table rather than a
      string-keyed property. }
    property IsPrivate: Boolean read FIsPrivate write FIsPrivate;
  end;

  { Call Expression: func(a, b, c) or Construction: new Func(a, b, c) }
  TFloriaJSCallExpr = class(TFloriaJSExprNode)
  private
    FCallee: TFloriaJSExprNode;
    FArguments: TFPList;
    FIsNew: Boolean;
    FIsOptional: Boolean;
  public
    constructor Create(ACallee: TFloriaJSExprNode; ALine, ACol: Integer; AIsNew: Boolean = False; AIsOptional: Boolean = False);
    destructor Destroy(); override;

    procedure AddArgument(AArg: TFloriaJSExprNode);
    function  GetArgumentCount(): Integer;
    function  GetArgument(AIndex: Integer): TFloriaJSExprNode;

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    property Callee: TFloriaJSExprNode read FCallee;
    property Arguments: TFPList read FArguments;
    { True when the call constructs a new object with the new operator. }
    property IsNew: Boolean read FIsNew;
    property IsOptional: Boolean read FIsOptional;
  end;

  { Array Literal: [1, 2, 3] }
  TFloriaJSArrayExpr = class(TFloriaJSExprNode)
  private
    FElements: TFPList;
  public
    constructor Create(ALine, ACol: Integer);
    destructor Destroy(); override;

    procedure AddElement(AElem: TFloriaJSExprNode);
    function  GetElementCount(): Integer;
    function  GetElement(AIndex: Integer): TFloriaJSExprNode;

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    property Elements: TFPList read FElements;
  end;

  { Spread Expression: ...expr }
  TFloriaJSSpreadExpr = class(TFloriaJSExprNode)
  private
    FExpression: TFloriaJSExprNode;
  public
    constructor Create(AExpr: TFloriaJSExprNode; ALine, ACol: Integer);
    destructor Destroy(); override;
    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;
    function  ExtractExpression(): TFloriaJSExprNode;
    property Expression: TFloriaJSExprNode read FExpression;
  end;

  { Grouping Expression: (expr) }
  TFloriaJSGroupExpr = class(TFloriaJSExprNode)
  private
    FExpression: TFloriaJSExprNode;
  public
    constructor Create(AExpr: TFloriaJSExprNode; ALine, ACol: Integer);
    destructor Destroy(); override;
    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;
    function  ExtractExpression(): TFloriaJSExprNode;
    property Expression: TFloriaJSExprNode read FExpression;
  end;

  { Object Literal Property Kind }
  TFloriaJSPropertyKind = (fjpkNormal, fjpkComputed, fjpkSpread, fjpkGetter, fjpkSetter);

  // Object Literal Property Entry
  TFloriaJSPropertyEntry = record
    Key: string;
    KeyExpr: TFloriaJSExprNode;
    Value: TFloriaJSExprNode;
    Kind: TFloriaJSPropertyKind;
  end;

  // Object Literal: { a: 1, b: "hello" }
  TFloriaJSObjectExpr = class(TFloriaJSExprNode)
  private
    FProperties: array of TFloriaJSPropertyEntry;
    FCount: Integer;
  public
    constructor Create(ALine, ACol: Integer);
    destructor Destroy(); override;

    procedure AddProperty(const AKey: string; AValue: TFloriaJSExprNode);
    procedure AddComputedProperty(AKeyExpr: TFloriaJSExprNode; AValue: TFloriaJSExprNode);
    procedure AddSpreadProperty(ASpreadExpr: TFloriaJSExprNode);
    procedure AddGetter(const AKey: string; AGetter: TFloriaJSExprNode; AKeyExpr: TFloriaJSExprNode = nil);
    procedure AddSetter(const AKey: string; ASetter: TFloriaJSExprNode; AKeyExpr: TFloriaJSExprNode = nil);
    function  GetPropertyCount(): Integer;
    function  GetPropertyKey(AIndex: Integer): string;
    function  GetPropertyValue(AIndex: Integer): TFloriaJSExprNode;
    function  GetPropertyKeyExpr(AIndex: Integer): TFloriaJSExprNode;
    function  GetPropertyKind(AIndex: Integer): TFloriaJSPropertyKind;

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;
  end;

  // Function / Arrow Expression: function(a, b) { ... } or (a, b) => expr
  TFloriaJSFunctionExpr = class(TFloriaJSExprNode)
  private
    FName: string;
    FParameters: TStringList;
    FBody: TFloriaJSStmtNode;
    FIsArrow: Boolean;
    FIsAsync: Boolean;
    FIsGenerator: Boolean;
    FSourceText: string;
  public
    constructor Create(const AName: string; AIsArrow: Boolean; ALine, ACol: Integer; AIsAsync: Boolean = False);
    destructor Destroy(); override;

    procedure AddParameter(const AParamName: string; ADefaultExpr: TFloriaJSExprNode = nil);
    procedure AddDestructParameter(APattern: TFloriaJSExprNode; ADefaultExpr: TFloriaJSExprNode = nil);
    procedure SetBody(ABody: TFloriaJSStmtNode);

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    property Name: string read FName write FName;
    property Parameters: TStringList read FParameters;
    property Body: TFloriaJSStmtNode read FBody;
    property IsArrow: Boolean read FIsArrow;
    property IsAsync: Boolean read FIsAsync write FIsAsync;
    property IsGenerator: Boolean read FIsGenerator write FIsGenerator;
    { The exact source spelling, retained for `Function.prototype.toString`. }
    property SourceText: string read FSourceText write FSourceText;
  end;

  { ────────────────────────────────────────────────────────────────────────── }
  { Statements                                                                 }
  { ────────────────────────────────────────────────────────────────────────── }

  { Expression Statement: expr; }
  TFloriaJSExprStmt = class(TFloriaJSStmtNode)
  private
    FExpression: TFloriaJSExprNode;
  public
    constructor Create(AExpr: TFloriaJSExprNode; ALine, ACol: Integer);
    destructor Destroy(); override;

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    property Expression: TFloriaJSExprNode read FExpression;
  end;

  { Variable Declarator: name = init or pattern = init }
  TFloriaJSVarDeclarator = record
    Name: string;
    Pattern: TFloriaJSExprNode;
    Initializer: TFloriaJSExprNode;
  end;

  { Variable Statement: let / const / var a = 1, b = 2; }
  TFloriaJSVarStmt = class(TFloriaJSStmtNode)
  private
    FKind: TFloriaJSTokenKind; { tkLet, tkConst, tkVar }
    FDeclarators: array of TFloriaJSVarDeclarator;
    FCount: Integer;
  public
    constructor Create(AKind: TFloriaJSTokenKind; ALine, ACol: Integer);
    destructor Destroy(); override;

    procedure AddDeclarator(const AName: string; AInit: TFloriaJSExprNode);
    procedure AddDestructDeclarator(APattern: TFloriaJSExprNode; AInit: TFloriaJSExprNode);
    function  GetDeclaratorCount(): Integer;
    function  GetDeclaratorName(AIndex: Integer): string;
    function  GetDeclaratorPattern(AIndex: Integer): TFloriaJSExprNode;
    function  GetDeclaratorInit(AIndex: Integer): TFloriaJSExprNode;

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    property Kind: TFloriaJSTokenKind read FKind;
  end;

  // Block Statement: { stmt1; stmt2; }
  TFloriaJSBlockStmt = class(TFloriaJSStmtNode)
  private
    FStatements: TFPList;
  public
    constructor Create(ALine, ACol: Integer);
    destructor Destroy(); override;

    procedure AddStatement(AStmt: TFloriaJSStmtNode);
    function  GetStatementCount(): Integer;
    function  GetStatement(AIndex: Integer): TFloriaJSStmtNode;

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    property Statements: TFPList read FStatements;
  end;

  { If Statement: if (cond) thenStmt else elseStmt }
  TFloriaJSIfStmt = class(TFloriaJSStmtNode)
  private
    FCondition: TFloriaJSExprNode;
    FConsequent: TFloriaJSStmtNode;
    FAlternate: TFloriaJSStmtNode;
  public
    constructor Create(ACond: TFloriaJSExprNode; AConsequent: TFloriaJSStmtNode; AAlternate: TFloriaJSStmtNode; ALine, ACol: Integer);
    destructor Destroy(); override;

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    property Condition: TFloriaJSExprNode read FCondition;
    property Consequent: TFloriaJSStmtNode read FConsequent;
    property Alternate: TFloriaJSStmtNode read FAlternate;
  end;

  { Return Statement: return expr; }
  TFloriaJSReturnStmt = class(TFloriaJSStmtNode)
  private
    FArgument: TFloriaJSExprNode;
  public
    constructor Create(AArg: TFloriaJSExprNode; ALine, ACol: Integer);
    destructor Destroy(); override;

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    property Argument: TFloriaJSExprNode read FArgument;
  end;

  { While & Do-While Loop: while (cond) stmt; or do stmt while (cond); }
  TFloriaJSWhileStmt = class(TFloriaJSStmtNode)
  private
    FCondition: TFloriaJSExprNode;
    FBody: TFloriaJSStmtNode;
    FIsDoWhile: Boolean;
    FLabel: string;
  public
    constructor Create(ACond: TFloriaJSExprNode; ABody: TFloriaJSStmtNode; AIsDoWhile: Boolean; ALine, ACol: Integer);
    destructor Destroy(); override;

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    property Condition: TFloriaJSExprNode read FCondition;
    property Body: TFloriaJSStmtNode read FBody;
    property IsDoWhile: Boolean read FIsDoWhile;
    property LabelName: string read FLabel write FLabel;
  end;

  { For Loop: for (init; test; update) body }
  TFloriaJSForStmt = class(TFloriaJSStmtNode)
  private
    FInit: TFloriaJSASTNode; { May be VarStmt or ExprStmt or nil }
    FTest: TFloriaJSExprNode;
    FUpdate: TFloriaJSExprNode;
    FBody: TFloriaJSStmtNode;
    FLabel: string;
  public
    constructor Create(AInit: TFloriaJSASTNode; ATest, AUpdate: TFloriaJSExprNode; ABody: TFloriaJSStmtNode; ALine, ACol: Integer);
    destructor Destroy(); override;

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    property Init: TFloriaJSASTNode read FInit;
    property Test: TFloriaJSExprNode read FTest;
    property Update: TFloriaJSExprNode read FUpdate;
    property Body: TFloriaJSStmtNode read FBody;
    property LabelName: string read FLabel write FLabel;
  end;

  { For-In and For-Of Loop: for (var x in obj) or for (const x of arr) }
  TFloriaJSForInOfStmt = class(TFloriaJSStmtNode)
  private
    FVarKind: TFloriaJSTokenKind;
    FVarName: string;
    FIsOf: Boolean;
    FIterable: TFloriaJSExprNode;
    FBody: TFloriaJSStmtNode;
    FLabel: string;
    FIsAwait: Boolean;
    { A destructuring pattern, when the loop binds more than one name:
      `for (const [k, v] of map)`. VarName is empty in that case. }
    FPattern: TFloriaJSExprNode;
  public
    constructor Create(AVarKind: TFloriaJSTokenKind; const AVarName: string; AIsOf: Boolean; AIterable: TFloriaJSExprNode; ABody: TFloriaJSStmtNode; ALine, ACol: Integer);
    destructor Destroy(); override;

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    property VarKind: TFloriaJSTokenKind read FVarKind;
    property VarName: string read FVarName;
    property Pattern: TFloriaJSExprNode read FPattern write FPattern;
    property IsOf: Boolean read FIsOf;
    property IsAwait: Boolean read FIsAwait write FIsAwait;
    property Iterable: TFloriaJSExprNode read FIterable;
    property Body: TFloriaJSStmtNode read FBody;
    property LabelName: string read FLabel write FLabel;
  end;

  { Switch Case Clause: case <expr>: stmts... or default: stmts... }
  TFloriaJSSwitchCase = class
  private
    FTest: TFloriaJSExprNode; { nil for the default clause }
    FBody: TFPList;
    FIsDefault: Boolean;
  public
    constructor Create(ATest: TFloriaJSExprNode; AIsDefault: Boolean);
    destructor Destroy(); override;

    procedure AddStatement(AStmt: TFloriaJSStmtNode);
    function  GetStatementCount(): Integer;
    function  GetStatement(AIndex: Integer): TFloriaJSStmtNode;

    property Test: TFloriaJSExprNode read FTest;
    property IsDefault: Boolean read FIsDefault;
    property Body: TFPList read FBody;
  end;

  { Switch Statement: switch (expr) with case and default clauses }
  TFloriaJSSwitchStmt = class(TFloriaJSStmtNode)
  private
    FDiscriminant: TFloriaJSExprNode;
    FCases: TFPList;
  public
    constructor Create(ADiscriminant: TFloriaJSExprNode; ALine, ACol: Integer);
    destructor Destroy(); override;

    procedure AddCase(ACase: TFloriaJSSwitchCase);
    function  GetCaseCount(): Integer;
    function  GetCase(AIndex: Integer): TFloriaJSSwitchCase;

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    property Discriminant: TFloriaJSExprNode read FDiscriminant;
    property Cases: TFPList read FCases;
  end;

  { Try Statement: try block with an optional catch and finally clause }
  TFloriaJSTryStmt = class(TFloriaJSStmtNode)
  private
    FBlock: TFloriaJSBlockStmt;
    FCatchParam: string;
    FCatchBlock: TFloriaJSBlockStmt;
    FFinallyBlock: TFloriaJSBlockStmt;
  public
    constructor Create(ALine, ACol: Integer);
    destructor Destroy(); override;

    procedure SetBlock(ABlock: TFloriaJSBlockStmt);
    procedure SetCatch(const AParam: string; ABlock: TFloriaJSBlockStmt);
    procedure SetFinally(ABlock: TFloriaJSBlockStmt);

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    property Block: TFloriaJSBlockStmt read FBlock;
    property CatchParam: string read FCatchParam;
    property CatchBlock: TFloriaJSBlockStmt read FCatchBlock;
    property FinallyBlock: TFloriaJSBlockStmt read FFinallyBlock;
  end;

  { Throw Statement: throw expr; }
  TFloriaJSThrowStmt = class(TFloriaJSStmtNode)
  private
    FExpression: TFloriaJSExprNode;
  public
    constructor Create(AExpr: TFloriaJSExprNode; ALine, ACol: Integer);
    destructor Destroy(); override;

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    property Expression: TFloriaJSExprNode read FExpression;
  end;

  { Tagged template: tag`a${b}c`

    The tag receives the cooked strings array (with a `raw` property holding the
    raw text) followed by the substitution values. }
  TFloriaJSTaggedTemplateExpr = class(TFloriaJSExprNode)
  private
    FTag: TFloriaJSExprNode;
    FCooked: TStringList;
    FRaw: TStringList;
    FExprs: TList;
  public
    constructor Create(ATag: TFloriaJSExprNode; ALine, ACol: Integer);
    destructor Destroy(); override;

    procedure AddPart(const ACooked, ARaw: string);
    procedure AddExpression(AExpr: TFloriaJSExprNode);
    function  GetExpressionCount(): Integer;
    function  GetExpression(AIndex: Integer): TFloriaJSExprNode;

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    property Tag: TFloriaJSExprNode read FTag;
    property Cooked: TStringList read FCooked;
    property Raw: TStringList read FRaw;
  end;

  { One member of a class body. }
  TFloriaJSClassMemberKind = (fjcmMethod, fjcmGetter, fjcmSetter, fjcmField,
    { A `static { ... }` initializer block. It has a function body and no name. }
    fjcmStaticBlock);

  TFloriaJSClassMember = class
  private
    FName: string;
    FKind: TFloriaJSClassMemberKind;
    FIsStatic: Boolean;
    FComputed: Boolean;
    FIsPrivate: Boolean;
    { True for the `accessor x = ...` field form: a getter/setter pair over a
      hidden backing slot. }
    FIsAccessor: Boolean;
    FNameExpr: TFloriaJSExprNode;
    FFunction: TFloriaJSFunctionExpr;
    FInitializer: TFloriaJSExprNode;
    FLine: Integer;
    FColumn: Integer;
  public
    constructor Create(const AName: string; AKind: TFloriaJSClassMemberKind;
      AIsStatic: Boolean; AFunc: TFloriaJSFunctionExpr; ALine, ACol: Integer);
    destructor Destroy(); override;

    property Name: string read FName;
    property Kind: TFloriaJSClassMemberKind read FKind;
    property IsStatic: Boolean read FIsStatic;
    property Computed: Boolean read FComputed write FComputed;
    { True for a `#name` member. The Name keeps the `#`. }
    property IsPrivate: Boolean read FIsPrivate write FIsPrivate;
    property IsAccessor: Boolean read FIsAccessor write FIsAccessor;
    property NameExpr: TFloriaJSExprNode read FNameExpr write FNameExpr;
    property Function_: TFloriaJSFunctionExpr read FFunction;
    property Initializer: TFloriaJSExprNode read FInitializer write FInitializer;
    property Line: Integer read FLine write FLine;
    property Column: Integer read FColumn write FColumn;
  end;

  { Class declaration or expression: class Name extends Base { ... } }
  TFloriaJSClassNode = class(TFloriaJSExprNode)
  private
    FName: string;
    FSuperClass: TFloriaJSExprNode;
    FMembers: TList;
    FIsDeclaration: Boolean;
    FSourceText: string;
  public
    constructor Create(const AName: string; ASuperClass: TFloriaJSExprNode;
      ALine, ACol: Integer);
    destructor Destroy(); override;

    procedure AddMember(AMember: TFloriaJSClassMember);
    function  GetMemberCount(): Integer;
    function  GetMember(AIndex: Integer): TFloriaJSClassMember;

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    { Writable so `export default class {}` can infer the name `default`. }
    property Name: string read FName write FName;
    property SuperClass: TFloriaJSExprNode read FSuperClass;
    property IsDeclaration: Boolean read FIsDeclaration write FIsDeclaration;
    { The exact class spelling, retained so the constructor's `toString` reports
      the whole class definition. }
    property SourceText: string read FSourceText write FSourceText;
  end;

  { Debugger Statement: debugger;
    A no-op marker. Recognising it as a statement keeps the undeclared-read
    check from turning it into a ReferenceError. }
  TFloriaJSDebuggerStmt = class(TFloriaJSStmtNode)
  public
    constructor Create(ALine, ACol: Integer);
    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;
  end;

  { With Statement: with (object) statement }
  TFloriaJSWithStmt = class(TFloriaJSStmtNode)
  private
    FObjectExpr: TFloriaJSExprNode;
    FBody: TFloriaJSStmtNode;
  public
    constructor Create(AObjectExpr: TFloriaJSExprNode; ABody: TFloriaJSStmtNode;
      ALine, ACol: Integer);
    destructor Destroy(); override;
    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;
    property ObjectExpr: TFloriaJSExprNode read FObjectExpr;
    property Body: TFloriaJSStmtNode read FBody;
  end;

  { Break Statement: break; }
  TFloriaJSBreakStmt = class(TFloriaJSStmtNode)
  private
    FLabel: string;
  public
    constructor Create(ALine, ACol: Integer; const ALabel: string = '');
    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;
    property LabelName: string read FLabel;
  end;

  { Continue Statement: continue; }
  TFloriaJSContinueStmt = class(TFloriaJSStmtNode)
  private
    FLabel: string;
  public
    constructor Create(ALine, ACol: Integer; const ALabel: string = '');
    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;
    property LabelName: string read FLabel;
  end;

  { Labeled Statement: label: statement }
  TFloriaJSLabeledStmt = class(TFloriaJSStmtNode)
  private
    FLabel: string;
    FBody: TFloriaJSStmtNode;
  public
    constructor Create(const ALabel: string; ABody: TFloriaJSStmtNode; ALine, ACol: Integer);
    destructor Destroy(); override;

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    property LabelName: string read FLabel;
    property Body: TFloriaJSStmtNode read FBody;
  end;

  // Function Declaration: function foo(a, b) { ... }
  TFloriaJSFunctionDecl = class(TFloriaJSStmtNode)
  private
    FName: string;
    FParameters: TStringList;
    FBody: TFloriaJSBlockStmt;
    FIsAsync: Boolean;
    FIsGenerator: Boolean;
    FSourceText: string;
  public
    constructor Create(const AName: string; ALine, ACol: Integer; AIsAsync: Boolean = False);
    destructor Destroy(); override;

    procedure AddParameter(const AParamName: string; ADefaultExpr: TFloriaJSExprNode = nil);
    procedure AddDestructParameter(APattern: TFloriaJSExprNode; ADefaultExpr: TFloriaJSExprNode = nil);
    procedure SetBody(ABody: TFloriaJSBlockStmt);

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    property Name: string read FName;
    property Parameters: TStringList read FParameters;
    property Body: TFloriaJSBlockStmt read FBody;
    property IsAsync: Boolean read FIsAsync;
    property IsGenerator: Boolean read FIsGenerator write FIsGenerator;
    property SourceText: string read FSourceText write FSourceText;
  end;

  { ────────────────────────────────────────────────────────────────────────── }
  { Module declarations (import / export syntax)                              }
  { ────────────────────────────────────────────────────────────────────────── }

  { How an import clause binds a name. }
  TFloriaJSImportKind = (fjikDefault, fjikNamed, fjikNamespace);

  { One entry of an import declaration. ImportName is the name in the exporting
    module ('default', an exported name, or '*' for a namespace import);
    LocalName is the binding created in the importing module. }
  TFloriaJSImportSpecifier = record
    ImportName: string;
    LocalName: string;
    Kind: TFloriaJSImportKind;
  end;

  { Import Declaration: import "m"; import x from "m"; import * as ns from "m";
    import named bindings from "m"; import x, named bindings from "m";
    import x, * as ns from "m". }
  TFloriaJSImportDecl = class(TFloriaJSStmtNode)
  private
    FModuleSpecifier: string;
    FEntries: array of TFloriaJSImportSpecifier;
    FCount: Integer;
    FIsBare: Boolean;
    FAttributeKeys: TStringList;
  public
    constructor Create(const AModuleSpecifier: string; ALine, ACol: Integer);
    destructor Destroy(); override;

    procedure AddEntry(const AImportName, ALocalName: string;
      AKind: TFloriaJSImportKind);
    function  GetEntryCount(): Integer;
    function  GetEntryImportName(AIndex: Integer): string;
    function  GetEntryLocalName(AIndex: Integer): string;
    function  GetEntryKind(AIndex: Integer): TFloriaJSImportKind;

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    { The module specifier text, e.g. './util.js'. }
    property ModuleSpecifier: string read FModuleSpecifier write FModuleSpecifier;
    { True for a side-effect-only import: import "m"; }
    property IsBare: Boolean read FIsBare write FIsBare;
    { The attribute keys of a `with { ... }` clause. The loader decides whether
      they describe a representation it can provide. }
    procedure AddAttributeKey(const AKey: string);
    function  GetAttributeKeyCount(): Integer;
    function  GetAttributeKey(AIndex: Integer): string;
  end;

  { One (LocalName, ExportName) pair of a local export clause. }
  TFloriaJSExportSpecifier = record
    LocalName: string;
    ExportName: string;
  end;

  { One indirect re-export: `export a as b from "m"`. ImportName is the
    name in the source module, ExportName the name this module publishes. }
  TFloriaJSIndirectExportSpecifier = record
    ExportName: string;
    ImportName: string;
    ModuleSpecifier: string;
  end;

  { One star re-export: `export * from "m"` or `export * as ns from "m"`.
    StarName is empty for the plain form. }
  TFloriaJSStarExportSpecifier = record
    ModuleSpecifier: string;
    StarName: string;
  end;

  { Export Declaration: covers every export form.
    - Declaration is set for `export const/let/var/function/class ...`.
    - Expression is set for `export default <expr>`.
    - LocalExports for a local export clause.
    - IndirectExports for a re-export clause with `from`.
    - StarExports for `export * from "m"` / `export * as ns from "m"`.
    - IsDefault is true for any `export default ...` form. }
  TFloriaJSExportDecl = class(TFloriaJSStmtNode)
  private
    FDeclaration: TFloriaJSStmtNode;
    FExpression: TFloriaJSExprNode;
    FLocalExports: array of TFloriaJSExportSpecifier;
    FLocalCount: Integer;
    FIndirectExports: array of TFloriaJSIndirectExportSpecifier;
    FIndirectCount: Integer;
    FStarExports: array of TFloriaJSStarExportSpecifier;
    FStarCount: Integer;
    FIsDefault: Boolean;
  public
    constructor Create(ALine, ACol: Integer);
    destructor Destroy(); override;

    procedure SetDeclaration(ADecl: TFloriaJSStmtNode);
    procedure SetExpression(AExpr: TFloriaJSExprNode);
    procedure AddLocalExport(const ALocalName, AExportName: string);
    procedure AddIndirectExport(const AExportName, AImportName,
      AModuleSpecifier: string);
    procedure AddStarExport(const AModuleSpecifier: string;
      const AStarName: string = '');

    function  GetLocalExportCount(): Integer;
    function  GetLocalExportLocalName(AIndex: Integer): string;
    function  GetLocalExportExportName(AIndex: Integer): string;
    function  GetIndirectExportCount(): Integer;
    function  GetIndirectExportExportName(AIndex: Integer): string;
    function  GetIndirectExportImportName(AIndex: Integer): string;
    function  GetIndirectExportModuleSpecifier(AIndex: Integer): string;
    function  GetStarExportCount(): Integer;
    function  GetStarExportModuleSpecifier(AIndex: Integer): string;
    function  GetStarExportName(AIndex: Integer): string;

    { Alias accessors for consumers that read the clause by role. }
    function  GetLocalExportName(AIndex: Integer): string;
    function  GetLocalExportAsName(AIndex: Integer): string;
    function  GetIndirectExportFrom(AIndex: Integer): string;
    function  GetStarExportFrom(AIndex: Integer): string;

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    property Declaration: TFloriaJSStmtNode read FDeclaration;
    property Expression: TFloriaJSExprNode read FExpression;
    property IsDefault: Boolean read FIsDefault write FIsDefault;
  end;

  { Program / Script Root: Collection of top-level statements }
  TFloriaJSProgram = class(TFloriaJSASTNode)
  private
    FStatements: TFPList;
  public
    constructor Create(ALine, ACol: Integer);
    destructor Destroy(); override;

    procedure AddStatement(AStmt: TFloriaJSStmtNode);
    function  GetStatementCount(): Integer;
    function  GetStatement(AIndex: Integer): TFloriaJSStmtNode;

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    property Statements: TFPList read FStatements;
  end;

  { ────────────────────────────────────────────────────────────────────────── }
  { Declarative / FTML Component Node (Floria Toolkit Markup Language)         }
  { ────────────────────────────────────────────────────────────────────────── }

  TFloriaFTMLPropFlag = (fpfReadOnly, fpfRequired, fpfDefault, fpfAlias);
  TFloriaFTMLPropFlags = set of TFloriaFTMLPropFlag;

  { Declarative Property Binding: width: parent.width - 20 }
  TFloriaFTMLProperty = record
    Name: string;
    PropType: string;
    Flags: TFloriaFTMLPropFlags;
    AliasTargetItem: string;
    AliasTargetProp: string;
    Expression: TFloriaJSExprNode;
  end;

  // Declarative Signal Declaration: signal activated(int index, string label)
  TFloriaFTMLSignalDecl = record
    SignalName: string;
    ParamNames: array of string;
  end;

  // Declarative Signal Handler: onClicked: { count += 1; }
  TFloriaFTMLSignal = record
    SignalName: string;
    Handler: TFloriaJSStmtNode;
  end;

  TFloriaFTMLImportEntry = record
    Specifier: string;
    Alias: string;
    Line: Integer;
    Column: Integer;
  end;

  // Declarative Component: Rectangle { width: 100; ... }
  TFloriaFTMLComponent = class(TFloriaJSASTNode)
  private
    FComponentType: string;
    FId: string;
    FProperties: array of TFloriaFTMLProperty;
    FPropCount: Integer;
    FSignals: array of TFloriaFTMLSignal;
    FSignalCount: Integer;
    FSignalDecls: array of TFloriaFTMLSignalDecl;
    FSignalDeclCount: Integer;
    FFunctions: TFPList;
    FChildren: TFPList;
    FJSImports: TFPList;
    FFTMLImports: array of TFloriaFTMLImportEntry;
    FFTMLImportCount: Integer;
  public
    constructor Create(const AComponentType: string; ALine, ACol: Integer);
    destructor Destroy(); override;

    procedure AddProperty(const AName: string; AExpr: TFloriaJSExprNode);
    procedure AddPropertySpec(const AName, APropType: string; AFlags: TFloriaFTMLPropFlags;
      const AAliasTargetItem, AAliasTargetProp: string; AExpr: TFloriaJSExprNode);
    procedure AddSignal(const ASignalName: string; AHandler: TFloriaJSStmtNode);
    procedure AddSignalDecl(const ASignalName: string; const AParamNames: array of string);
    procedure AddFunction(AFunc: TFloriaJSFunctionDecl);
    procedure AddChild(AChild: TFloriaFTMLComponent);
    procedure AddJSImport(ADecl: TFloriaJSImportDecl);
    procedure AddFTMLImport(const ASpecifier, AAlias: string; ALine: Integer = 0; ACol: Integer = 0);

    function  GetPropertyCount(): Integer;
    function  GetPropertyName(AIndex: Integer): string;
    function  GetPropertySpec(AIndex: Integer): TFloriaFTMLProperty;
    function  GetPropertyExpr(AIndex: Integer): TFloriaJSExprNode;
    function  HasPropertyName(const AName: string): Boolean;

    function  GetSignalCount(): Integer;
    function  GetSignalName(AIndex: Integer): string;
    function  GetSignalHandler(AIndex: Integer): TFloriaJSStmtNode;
    function  GetSignalDeclCount(): Integer;
    function  GetSignalDecl(AIndex: Integer): TFloriaFTMLSignalDecl;

    function  GetFunctionCount(): Integer;
    function  GetFunction(AIndex: Integer): TFloriaJSFunctionDecl;

    function  GetChildCount(): Integer;
    function  GetChild(AIndex: Integer): TFloriaFTMLComponent;

    function  GetJSImportCount(): Integer;
    function  GetJSImport(AIndex: Integer): TFloriaJSImportDecl;
    function  GetFTMLImportCount(): Integer;
    function  GetFTMLImport(AIndex: Integer): TFloriaFTMLImportEntry;

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    property ComponentType: string read FComponentType write FComponentType;
    property Id: string read FId write FId;
  end;

  { ────────────────────────────────────────────────────────────────────────── }
  { Visitor Interface                                                          }
  { ────────────────────────────────────────────────────────────────────────── }

  IFloriaJSASTVisitor = interface
    ['{B9D90618-97F7-410A-9EC2-8E3D78A86CA8}']
    procedure VisitLiteral(ANode: TFloriaJSLiteralExpr);
    procedure VisitIdentifier(ANode: TFloriaJSIdentifierExpr);
    procedure VisitUnary(ANode: TFloriaJSUnaryExpr);
    procedure VisitBinary(ANode: TFloriaJSBinaryExpr);
    procedure VisitConditional(ANode: TFloriaJSConditionalExpr);
    procedure VisitAssign(ANode: TFloriaJSAssignExpr);
    procedure VisitMember(ANode: TFloriaJSMemberExpr);
    procedure VisitCall(ANode: TFloriaJSCallExpr);
    procedure VisitArray(ANode: TFloriaJSArrayExpr);
    procedure VisitObject(ANode: TFloriaJSObjectExpr);
    procedure VisitGroup(ANode: TFloriaJSGroupExpr);
    procedure VisitFunctionExpr(ANode: TFloriaJSFunctionExpr);

    procedure VisitExprStmt(ANode: TFloriaJSExprStmt);
    procedure VisitVarStmt(ANode: TFloriaJSVarStmt);
    procedure VisitBlockStmt(ANode: TFloriaJSBlockStmt);
    procedure VisitIfStmt(ANode: TFloriaJSIfStmt);
    procedure VisitReturnStmt(ANode: TFloriaJSReturnStmt);
    procedure VisitWhileStmt(ANode: TFloriaJSWhileStmt);
    procedure VisitForStmt(ANode: TFloriaJSForStmt);
    procedure VisitForInOfStmt(ANode: TFloriaJSForInOfStmt);
    procedure VisitSwitchStmt(ANode: TFloriaJSSwitchStmt);
    procedure VisitTryStmt(ANode: TFloriaJSTryStmt);
    procedure VisitThrowStmt(ANode: TFloriaJSThrowStmt);
    procedure VisitDebuggerStmt(ANode: TFloriaJSDebuggerStmt);
    procedure VisitWithStmt(ANode: TFloriaJSWithStmt);
    procedure VisitClass(ANode: TFloriaJSClassNode);
    procedure VisitTaggedTemplate(ANode: TFloriaJSTaggedTemplateExpr);
    procedure VisitBreakStmt(ANode: TFloriaJSBreakStmt);
    procedure VisitContinueStmt(ANode: TFloriaJSContinueStmt);
    procedure VisitLabeledStmt(ANode: TFloriaJSLabeledStmt);
    procedure VisitFunctionDecl(ANode: TFloriaJSFunctionDecl);
    procedure VisitImportDecl(ANode: TFloriaJSImportDecl);
    procedure VisitExportDecl(ANode: TFloriaJSExportDecl);
    procedure VisitProgram(ANode: TFloriaJSProgram);
    procedure VisitFTMLComponent(ANode: TFloriaFTMLComponent);
  end;

function ContainsOptionalChain(ANode: TFloriaJSExprNode): Boolean;

implementation

{ TFloriaJSASTNode }

constructor TFloriaJSASTNode.Create(ALine, AColumn: Integer);
begin
  inherited Create();
  FLine := ALine;
  FColumn := AColumn;
  FRefCount := 1;
end;

destructor TFloriaJSASTNode.Destroy();
begin
  inherited Destroy();
end;

procedure TFloriaJSASTNode.Retain();
begin
  if Self = nil then
    Exit;
  Inc(FRefCount);
end;

procedure TFloriaJSASTNode.Release();
begin
  if Self = nil then
    Exit;
  Dec(FRefCount);
  if FRefCount <= 0 then
    Free;
end;

{ TFloriaJSLiteralExpr }

constructor TFloriaJSLiteralExpr.CreateBigInt(const ADigits: string; ALine, ACol: Integer);
begin
  inherited Create(ALine, ACol);
  FValueType := fjstBigInt;
  FStringVal := ADigits;
  FNumberVal := 0;
  FBoolVal := ADigits <> '0';
end;

constructor TFloriaJSLiteralExpr.CreateNumber(ANum: Double; ALine, ACol: Integer);
begin
  inherited Create(ALine, ACol);
  FValueType := fjstNumber;
  FNumberVal := ANum;
  FStringVal := '';
  FBoolVal := False;
end;

constructor TFloriaJSLiteralExpr.CreateString(const AStr: string; ALine, ACol: Integer);
begin
  inherited Create(ALine, ACol);
  FValueType := fjstString;
  FStringVal := AStr;
  FNumberVal := 0.0;
  FBoolVal := False;
end;

constructor TFloriaJSLiteralExpr.CreateBoolean(ABool: Boolean; ALine, ACol: Integer);
begin
  inherited Create(ALine, ACol);
  FValueType := fjstBoolean;
  FBoolVal := ABool;
  FNumberVal := 0.0;
  FStringVal := '';
end;

constructor TFloriaJSLiteralExpr.CreateNull(ALine, ACol: Integer);
begin
  inherited Create(ALine, ACol);
  FValueType := fjstNull;
  FStringVal := '';
  FNumberVal := 0.0;
  FBoolVal := False;
end;

constructor TFloriaJSLiteralExpr.CreateUndefined(ALine, ACol: Integer);
begin
  inherited Create(ALine, ACol);
  FValueType := fjstUndefined;
  FStringVal := '';
  FNumberVal := 0.0;
  FBoolVal := False;
end;

procedure TFloriaJSLiteralExpr.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitLiteral(Self);
end;

{ TFloriaJSIdentifierExpr }

constructor TFloriaJSIdentifierExpr.Create(const AName: string; ALine, ACol: Integer);
begin
  inherited Create(ALine, ACol);
  FName := AName;
end;

procedure TFloriaJSIdentifierExpr.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitIdentifier(Self);
end;

{ TFloriaJSUnaryExpr }

constructor TFloriaJSUnaryExpr.Create(AOp: TFloriaJSTokenKind; AOperand: TFloriaJSExprNode; AIsPrefix: Boolean; ALine, ACol: Integer);
begin
  inherited Create(ALine, ACol);
  FOperator := AOp;
  FOperand := AOperand;
  FIsPrefix := AIsPrefix;
end;

destructor TFloriaJSUnaryExpr.Destroy();
begin
  FreeAndNil(FOperand);
  inherited Destroy();
end;

procedure TFloriaJSUnaryExpr.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitUnary(Self);
end;

{ TFloriaJSBinaryExpr }

constructor TFloriaJSBinaryExpr.Create(ALeft: TFloriaJSExprNode; AOp: TFloriaJSTokenKind; ARight: TFloriaJSExprNode; ALine, ACol: Integer);
begin
  inherited Create(ALine, ACol);
  FLeft := ALeft;
  FOperator := AOp;
  FRight := ARight;
end;

destructor TFloriaJSBinaryExpr.Destroy();
begin
  FreeAndNil(FLeft);
  FreeAndNil(FRight);
  inherited Destroy();
end;

procedure TFloriaJSBinaryExpr.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitBinary(Self);
end;

function TFloriaJSBinaryExpr.ExtractLeft(): TFloriaJSExprNode;
begin
  Result := FLeft;
  FLeft := nil;
end;

function TFloriaJSBinaryExpr.ExtractRight(): TFloriaJSExprNode;
begin
  Result := FRight;
  FRight := nil;
end;

{ TFloriaJSConditionalExpr }

constructor TFloriaJSConditionalExpr.Create(ACond, AConsequent, AAlternate: TFloriaJSExprNode; ALine, ACol: Integer);
begin
  inherited Create(ALine, ACol);
  FCondition := ACond;
  FConsequent := AConsequent;
  FAlternate := AAlternate;
end;

destructor TFloriaJSConditionalExpr.Destroy();
begin
  FreeAndNil(FCondition);
  FreeAndNil(FConsequent);
  FreeAndNil(FAlternate);
  inherited Destroy();
end;

procedure TFloriaJSConditionalExpr.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitConditional(Self);
end;

{ TFloriaJSAssignExpr }

constructor TFloriaJSAssignExpr.Create(ATarget: TFloriaJSExprNode; AOp: TFloriaJSTokenKind; AValue: TFloriaJSExprNode; ALine, ACol: Integer);
begin
  inherited Create(ALine, ACol);
  FTarget := ATarget;
  FOperator := AOp;
  FValue := AValue;
end;

destructor TFloriaJSAssignExpr.Destroy();
begin
  { Release, not Free: the value may be shared with a field initializer that
    the class still owns, so its reference count decides when it dies. }
  if FTarget <> nil then
  begin
    FTarget.Release();
    FTarget := nil;
  end;
  if FValue <> nil then
  begin
    FValue.Release();
    FValue := nil;
  end;
  inherited Destroy();
end;

procedure TFloriaJSAssignExpr.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitAssign(Self);
end;

function TFloriaJSAssignExpr.ExtractTarget(): TFloriaJSExprNode;
begin
  Result := FTarget;
  FTarget := nil;
end;

function TFloriaJSAssignExpr.ExtractValue(): TFloriaJSExprNode;
begin
  Result := FValue;
  FValue := nil;
end;

{ TFloriaJSMemberExpr }

constructor TFloriaJSMemberExpr.CreateNamed(ATarget: TFloriaJSExprNode; const APropName: string; ALine, ACol: Integer; AIsOptional: Boolean);
begin
  inherited Create(ALine, ACol);
  FTarget := ATarget;
  FPropertyName := APropName;
  FIsPrivate := False;
  FPropertyExpr := nil;
  FComputed := False;
  FIsOptional := AIsOptional;
end;

constructor TFloriaJSMemberExpr.CreateComputed(ATarget, APropExpr: TFloriaJSExprNode; ALine, ACol: Integer; AIsOptional: Boolean);
begin
  inherited Create(ALine, ACol);
  FTarget := ATarget;
  FPropertyName := '';
  FPropertyExpr := APropExpr;
  FComputed := True;
  FIsPrivate := False;
  FIsOptional := AIsOptional;
end;

destructor TFloriaJSMemberExpr.Destroy();
begin
  FreeAndNil(FTarget);
  FreeAndNil(FPropertyExpr);
  inherited Destroy();
end;

procedure TFloriaJSMemberExpr.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitMember(Self);
end;

{ TFloriaJSCallExpr }

constructor TFloriaJSCallExpr.Create(ACallee: TFloriaJSExprNode; ALine, ACol: Integer; AIsNew: Boolean; AIsOptional: Boolean);
begin
  inherited Create(ALine, ACol);
  FCallee := ACallee;
  FArguments := TFPList.Create();
  FIsNew := AIsNew;
  FIsOptional := AIsOptional;
end;

destructor TFloriaJSCallExpr.Destroy();
var
  i: Integer;
begin
  FreeAndNil(FCallee);
  if FArguments <> nil then
  begin
    for i := FArguments.Count - 1 downto 0 do
      TFloriaJSExprNode(FArguments[i]).Free();
    FreeAndNil(FArguments);
  end;
  inherited Destroy();
end;

procedure TFloriaJSCallExpr.AddArgument(AArg: TFloriaJSExprNode);
begin
  if (AArg <> nil) and (FArguments <> nil) then
    FArguments.Add(AArg);
end;

function TFloriaJSCallExpr.GetArgumentCount(): Integer;
begin
  if FArguments <> nil then
    Result := FArguments.Count
  else
    Result := 0;
end;

function TFloriaJSCallExpr.GetArgument(AIndex: Integer): TFloriaJSExprNode;
begin
  if (FArguments <> nil) and (AIndex >= 0) and (AIndex < FArguments.Count) then
    Result := TFloriaJSExprNode(FArguments[AIndex])
  else
    Result := nil;
end;

procedure TFloriaJSCallExpr.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitCall(Self);
end;

{ TFloriaJSArrayExpr }

constructor TFloriaJSArrayExpr.Create(ALine, ACol: Integer);
begin
  inherited Create(ALine, ACol);
  FElements := TFPList.Create();
end;

destructor TFloriaJSArrayExpr.Destroy();
var
  i: Integer;
begin
  if FElements <> nil then
  begin
    for i := FElements.Count - 1 downto 0 do
      TFloriaJSExprNode(FElements[i]).Free();
    FreeAndNil(FElements);
  end;
  inherited Destroy();
end;

procedure TFloriaJSArrayExpr.AddElement(AElem: TFloriaJSExprNode);
begin
  if FElements <> nil then
    FElements.Add(AElem);
end;

function TFloriaJSArrayExpr.GetElementCount(): Integer;
begin
  if FElements <> nil then
    Result := FElements.Count
  else
    Result := 0;
end;

function TFloriaJSArrayExpr.GetElement(AIndex: Integer): TFloriaJSExprNode;
begin
  if (FElements <> nil) and (AIndex >= 0) and (AIndex < FElements.Count) then
    Result := TFloriaJSExprNode(FElements[AIndex])
  else
    Result := nil;
end;

procedure TFloriaJSArrayExpr.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitArray(Self);
end;

{ TFloriaJSSpreadExpr }

constructor TFloriaJSSpreadExpr.Create(AExpr: TFloriaJSExprNode; ALine, ACol: Integer);
begin
  inherited Create(ALine, ACol);
  FExpression := AExpr;
end;

destructor TFloriaJSSpreadExpr.Destroy();
begin
  if FExpression <> nil then
    FreeAndNil(FExpression);
  inherited Destroy();
end;

procedure TFloriaJSSpreadExpr.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if (AVisitor <> nil) and (FExpression <> nil) then
    FExpression.Accept(AVisitor);
end;

function TFloriaJSSpreadExpr.ExtractExpression(): TFloriaJSExprNode;
begin
  Result := FExpression;
  FExpression := nil;
end;

{ TFloriaJSGroupExpr }

constructor TFloriaJSGroupExpr.Create(AExpr: TFloriaJSExprNode; ALine, ACol: Integer);
begin
  inherited Create(ALine, ACol);
  FExpression := AExpr;
end;

destructor TFloriaJSGroupExpr.Destroy();
begin
  if FExpression <> nil then
    FreeAndNil(FExpression);
  inherited Destroy();
end;

procedure TFloriaJSGroupExpr.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then
    AVisitor.VisitGroup(Self);
end;

function TFloriaJSGroupExpr.ExtractExpression(): TFloriaJSExprNode;
begin
  Result := FExpression;
  FExpression := nil;
end;

{ TFloriaJSObjectExpr }

constructor TFloriaJSObjectExpr.Create(ALine, ACol: Integer);
begin
  inherited Create(ALine, ACol);
  FCount := 0;
  SetLength(FProperties, 0);
end;

destructor TFloriaJSObjectExpr.Destroy();
var
  i: Integer;
begin
  for i := 0 to FCount - 1 do
  begin
    if FProperties[i].Value <> nil then
      FreeAndNil(FProperties[i].Value);
    if FProperties[i].KeyExpr <> nil then
      FreeAndNil(FProperties[i].KeyExpr);
  end;
  SetLength(FProperties, 0);
  inherited Destroy();
end;

procedure TFloriaJSObjectExpr.AddProperty(const AKey: string; AValue: TFloriaJSExprNode);
begin
  if FCount >= Length(FProperties) then
    SetLength(FProperties, (FCount + 1) * 2);
  FProperties[FCount].Key := AKey;
  FProperties[FCount].KeyExpr := nil;
  FProperties[FCount].Value := AValue;
  FProperties[FCount].Kind := fjpkNormal;
  Inc(FCount);
end;

procedure TFloriaJSObjectExpr.AddComputedProperty(AKeyExpr: TFloriaJSExprNode; AValue: TFloriaJSExprNode);
begin
  if FCount >= Length(FProperties) then
    SetLength(FProperties, (FCount + 1) * 2);
  FProperties[FCount].Key := '';
  FProperties[FCount].KeyExpr := AKeyExpr;
  FProperties[FCount].Value := AValue;
  FProperties[FCount].Kind := fjpkComputed;
  Inc(FCount);
end;

procedure TFloriaJSObjectExpr.AddSpreadProperty(ASpreadExpr: TFloriaJSExprNode);
begin
  if FCount >= Length(FProperties) then
    SetLength(FProperties, (FCount + 1) * 2);
  FProperties[FCount].Key := '';
  FProperties[FCount].KeyExpr := nil;
  FProperties[FCount].Value := ASpreadExpr;
  FProperties[FCount].Kind := fjpkSpread;
  Inc(FCount);
end;

procedure TFloriaJSObjectExpr.AddGetter(const AKey: string; AGetter: TFloriaJSExprNode; AKeyExpr: TFloriaJSExprNode = nil);
begin
  if FCount >= Length(FProperties) then
    SetLength(FProperties, (FCount + 1) * 2);
  FProperties[FCount].Key := AKey;
  FProperties[FCount].KeyExpr := AKeyExpr;
  FProperties[FCount].Value := AGetter;
  FProperties[FCount].Kind := fjpkGetter;
  Inc(FCount);
end;

procedure TFloriaJSObjectExpr.AddSetter(const AKey: string; ASetter: TFloriaJSExprNode; AKeyExpr: TFloriaJSExprNode = nil);
begin
  if FCount >= Length(FProperties) then
    SetLength(FProperties, (FCount + 1) * 2);
  FProperties[FCount].Key := AKey;
  FProperties[FCount].KeyExpr := AKeyExpr;
  FProperties[FCount].Value := ASetter;
  FProperties[FCount].Kind := fjpkSetter;
  Inc(FCount);
end;

function TFloriaJSObjectExpr.GetPropertyCount(): Integer;
begin
  Result := FCount;
end;

function TFloriaJSObjectExpr.GetPropertyKey(AIndex: Integer): string;
begin
  if (AIndex >= 0) and (AIndex < FCount) then
    Result := FProperties[AIndex].Key
  else
    Result := '';
end;

function TFloriaJSObjectExpr.GetPropertyValue(AIndex: Integer): TFloriaJSExprNode;
begin
  if (AIndex >= 0) and (AIndex < FCount) then
    Result := FProperties[AIndex].Value
  else
    Result := nil;
end;

function TFloriaJSObjectExpr.GetPropertyKeyExpr(AIndex: Integer): TFloriaJSExprNode;
begin
  if (AIndex >= 0) and (AIndex < FCount) then
    Result := FProperties[AIndex].KeyExpr
  else
    Result := nil;
end;

function TFloriaJSObjectExpr.GetPropertyKind(AIndex: Integer): TFloriaJSPropertyKind;
begin
  if (AIndex >= 0) and (AIndex < FCount) then
    Result := FProperties[AIndex].Kind
  else
    Result := fjpkNormal;
end;

procedure TFloriaJSObjectExpr.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitObject(Self);
end;

{ TFloriaJSFunctionExpr }

constructor TFloriaJSFunctionExpr.Create(const AName: string; AIsArrow: Boolean; ALine, ACol: Integer; AIsAsync: Boolean);
begin
  inherited Create(ALine, ACol);
  FName := AName;
  FIsArrow := AIsArrow;
  FIsAsync := AIsAsync;
  FIsGenerator := False;
  FParameters := TStringList.Create();
  FBody := nil;
end;

destructor TFloriaJSFunctionExpr.Destroy();
var
  i: Integer;
begin
  if FParameters <> nil then
  begin
    for i := 0 to FParameters.Count - 1 do
      if FParameters.Objects[i] <> nil then
        TFloriaJSASTNode(FParameters.Objects[i]).Release();
    FreeAndNil(FParameters);
  end;
  { The body is shared with every closure created from this expression, so it
    is released instead of being freed: a closure keeps a valid body even
    after the script that declared it has been discarded. }
  if FBody <> nil then
  begin
    FBody.Release();
    FBody := nil;
  end;
  inherited Destroy();
end;

procedure TFloriaJSFunctionExpr.AddParameter(const AParamName: string; ADefaultExpr: TFloriaJSExprNode = nil);
begin
  if FParameters <> nil then
    FParameters.AddObject(AParamName, ADefaultExpr);
end;

procedure TFloriaJSFunctionExpr.AddDestructParameter(APattern: TFloriaJSExprNode; ADefaultExpr: TFloriaJSExprNode = nil);
begin
  if FParameters <> nil then
  begin
    if ADefaultExpr <> nil then
      FParameters.AddObject('', TFloriaJSAssignExpr.Create(APattern, tkAssign, ADefaultExpr, APattern.Line, APattern.Column))
    else
      FParameters.AddObject('', APattern);
  end;
end;

procedure TFloriaJSFunctionExpr.SetBody(ABody: TFloriaJSStmtNode);
begin
  if FBody <> nil then
  begin
    FBody.Release;
    FBody := nil;
  end;
  FBody := ABody;
end;

procedure TFloriaJSFunctionExpr.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitFunctionExpr(Self);
end;

{ TFloriaJSExprStmt }

constructor TFloriaJSExprStmt.Create(AExpr: TFloriaJSExprNode; ALine, ACol: Integer);
begin
  inherited Create(ALine, ACol);
  FExpression := AExpr;
end;

destructor TFloriaJSExprStmt.Destroy();
begin
  FreeAndNil(FExpression);
  inherited Destroy();
end;

procedure TFloriaJSExprStmt.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitExprStmt(Self);
end;

{ TFloriaJSVarStmt }

constructor TFloriaJSVarStmt.Create(AKind: TFloriaJSTokenKind; ALine, ACol: Integer);
begin
  inherited Create(ALine, ACol);
  FKind := AKind;
  FCount := 0;
  SetLength(FDeclarators, 0);
end;

destructor TFloriaJSVarStmt.Destroy();
var
  i: Integer;
begin
  for i := 0 to FCount - 1 do
  begin
    if FDeclarators[i].Pattern <> nil then
      FreeAndNil(FDeclarators[i].Pattern);
    if FDeclarators[i].Initializer <> nil then
      FreeAndNil(FDeclarators[i].Initializer);
  end;
  SetLength(FDeclarators, 0);
  inherited Destroy();
end;

procedure TFloriaJSVarStmt.AddDeclarator(const AName: string; AInit: TFloriaJSExprNode);
begin
  if FCount >= Length(FDeclarators) then
    SetLength(FDeclarators, (FCount + 1) * 2);
  FDeclarators[FCount].Name := AName;
  FDeclarators[FCount].Pattern := nil;
  FDeclarators[FCount].Initializer := AInit;
  Inc(FCount);
end;

procedure TFloriaJSVarStmt.AddDestructDeclarator(APattern: TFloriaJSExprNode; AInit: TFloriaJSExprNode);
begin
  if FCount >= Length(FDeclarators) then
    SetLength(FDeclarators, (FCount + 1) * 2);
  FDeclarators[FCount].Name := '';
  FDeclarators[FCount].Pattern := APattern;
  FDeclarators[FCount].Initializer := AInit;
  Inc(FCount);
end;

function TFloriaJSVarStmt.GetDeclaratorCount(): Integer;
begin
  Result := FCount;
end;

function TFloriaJSVarStmt.GetDeclaratorName(AIndex: Integer): string;
begin
  if (AIndex >= 0) and (AIndex < FCount) then
    Result := FDeclarators[AIndex].Name
  else
    Result := '';
end;

function TFloriaJSVarStmt.GetDeclaratorPattern(AIndex: Integer): TFloriaJSExprNode;
begin
  if (AIndex >= 0) and (AIndex < FCount) then
    Result := FDeclarators[AIndex].Pattern
  else
    Result := nil;
end;

function TFloriaJSVarStmt.GetDeclaratorInit(AIndex: Integer): TFloriaJSExprNode;
begin
  if (AIndex >= 0) and (AIndex < FCount) then
    Result := FDeclarators[AIndex].Initializer
  else
    Result := nil;
end;

procedure TFloriaJSVarStmt.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitVarStmt(Self);
end;

{ TFloriaJSBlockStmt }

constructor TFloriaJSBlockStmt.Create(ALine, ACol: Integer);
begin
  inherited Create(ALine, ACol);
  FStatements := TFPList.Create();
end;

destructor TFloriaJSBlockStmt.Destroy();
var
  i: Integer;
begin
  if FStatements <> nil then
  begin
    for i := FStatements.Count - 1 downto 0 do
      TFloriaJSStmtNode(FStatements[i]).Free();
    FreeAndNil(FStatements);
  end;
  inherited Destroy();
end;

procedure TFloriaJSBlockStmt.AddStatement(AStmt: TFloriaJSStmtNode);
begin
  if (AStmt <> nil) and (FStatements <> nil) then
    FStatements.Add(AStmt);
end;

function TFloriaJSBlockStmt.GetStatementCount(): Integer;
begin
  if FStatements <> nil then
    Result := FStatements.Count
  else
    Result := 0;
end;

function TFloriaJSBlockStmt.GetStatement(AIndex: Integer): TFloriaJSStmtNode;
begin
  if (FStatements <> nil) and (AIndex >= 0) and (AIndex < FStatements.Count) then
    Result := TFloriaJSStmtNode(FStatements[AIndex])
  else
    Result := nil;
end;

procedure TFloriaJSBlockStmt.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitBlockStmt(Self);
end;

{ TFloriaJSIfStmt }

constructor TFloriaJSIfStmt.Create(ACond: TFloriaJSExprNode; AConsequent: TFloriaJSStmtNode; AAlternate: TFloriaJSStmtNode; ALine, ACol: Integer);
begin
  inherited Create(ALine, ACol);
  FCondition := ACond;
  FConsequent := AConsequent;
  FAlternate := AAlternate;
end;

destructor TFloriaJSIfStmt.Destroy();
begin
  FreeAndNil(FCondition);
  FreeAndNil(FConsequent);
  FreeAndNil(FAlternate);
  inherited Destroy();
end;

procedure TFloriaJSIfStmt.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitIfStmt(Self);
end;

{ TFloriaJSReturnStmt }

constructor TFloriaJSReturnStmt.Create(AArg: TFloriaJSExprNode; ALine, ACol: Integer);
begin
  inherited Create(ALine, ACol);
  FArgument := AArg;
end;

destructor TFloriaJSReturnStmt.Destroy();
begin
  FreeAndNil(FArgument);
  inherited Destroy();
end;

procedure TFloriaJSReturnStmt.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitReturnStmt(Self);
end;

{ TFloriaJSWhileStmt }

constructor TFloriaJSWhileStmt.Create(ACond: TFloriaJSExprNode; ABody: TFloriaJSStmtNode; AIsDoWhile: Boolean; ALine, ACol: Integer);
begin
  inherited Create(ALine, ACol);
  FCondition := ACond;
  FBody := ABody;
  FIsDoWhile := AIsDoWhile;
end;

destructor TFloriaJSWhileStmt.Destroy();
begin
  FreeAndNil(FCondition);
  FreeAndNil(FBody);
  inherited Destroy();
end;

procedure TFloriaJSWhileStmt.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitWhileStmt(Self);
end;

{ TFloriaJSForStmt }

constructor TFloriaJSForStmt.Create(AInit: TFloriaJSASTNode; ATest, AUpdate: TFloriaJSExprNode; ABody: TFloriaJSStmtNode; ALine, ACol: Integer);
begin
  inherited Create(ALine, ACol);
  FInit := AInit;
  FTest := ATest;
  FUpdate := AUpdate;
  FBody := ABody;
end;

destructor TFloriaJSForStmt.Destroy();
begin
  FreeAndNil(FInit);
  FreeAndNil(FTest);
  FreeAndNil(FUpdate);
  FreeAndNil(FBody);
  inherited Destroy();
end;

procedure TFloriaJSForStmt.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitForStmt(Self);
end;

{ TFloriaJSForInOfStmt }

constructor TFloriaJSForInOfStmt.Create(AVarKind: TFloriaJSTokenKind; const AVarName: string; AIsOf: Boolean; AIterable: TFloriaJSExprNode; ABody: TFloriaJSStmtNode; ALine, ACol: Integer);
begin
  inherited Create(ALine, ACol);
  FVarKind := AVarKind;
  FVarName := AVarName;
  FIsOf := AIsOf;
  FIterable := AIterable;
  FBody := ABody;
  FPattern := nil;
end;

destructor TFloriaJSForInOfStmt.Destroy();
begin
  FreeAndNil(FIterable);
  FreeAndNil(FBody);
  FreeAndNil(FPattern);
  inherited Destroy();
end;

procedure TFloriaJSForInOfStmt.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitForInOfStmt(Self);
end;

{ TFloriaJSSwitchCase }

constructor TFloriaJSSwitchCase.Create(ATest: TFloriaJSExprNode; AIsDefault: Boolean);
begin
  inherited Create();
  FTest := ATest;
  FIsDefault := AIsDefault;
  FBody := TFPList.Create();
end;

destructor TFloriaJSSwitchCase.Destroy();
var
  i: Integer;
begin
  if FBody <> nil then
  begin
    for i := FBody.Count - 1 downto 0 do
      TFloriaJSStmtNode(FBody[i]).Free();
    FreeAndNil(FBody);
  end;
  FreeAndNil(FTest);
  inherited Destroy();
end;

procedure TFloriaJSSwitchCase.AddStatement(AStmt: TFloriaJSStmtNode);
begin
  if (AStmt <> nil) and (FBody <> nil) then
    FBody.Add(AStmt);
end;

function TFloriaJSSwitchCase.GetStatementCount(): Integer;
begin
  if FBody <> nil then
    Result := FBody.Count
  else
    Result := 0;
end;

function TFloriaJSSwitchCase.GetStatement(AIndex: Integer): TFloriaJSStmtNode;
begin
  if (FBody <> nil) and (AIndex >= 0) and (AIndex < FBody.Count) then
    Result := TFloriaJSStmtNode(FBody[AIndex])
  else
    Result := nil;
end;

{ TFloriaJSSwitchStmt }

constructor TFloriaJSSwitchStmt.Create(ADiscriminant: TFloriaJSExprNode; ALine, ACol: Integer);
begin
  inherited Create(ALine, ACol);
  FDiscriminant := ADiscriminant;
  FCases := TFPList.Create();
end;

destructor TFloriaJSSwitchStmt.Destroy();
var
  i: Integer;
begin
  if FCases <> nil then
  begin
    for i := FCases.Count - 1 downto 0 do
      TFloriaJSSwitchCase(FCases[i]).Free();
    FreeAndNil(FCases);
  end;
  FreeAndNil(FDiscriminant);
  inherited Destroy();
end;

procedure TFloriaJSSwitchStmt.AddCase(ACase: TFloriaJSSwitchCase);
begin
  if (ACase <> nil) and (FCases <> nil) then
    FCases.Add(ACase);
end;

function TFloriaJSSwitchStmt.GetCaseCount(): Integer;
begin
  if FCases <> nil then
    Result := FCases.Count
  else
    Result := 0;
end;

function TFloriaJSSwitchStmt.GetCase(AIndex: Integer): TFloriaJSSwitchCase;
begin
  if (FCases <> nil) and (AIndex >= 0) and (AIndex < FCases.Count) then
    Result := TFloriaJSSwitchCase(FCases[AIndex])
  else
    Result := nil;
end;

procedure TFloriaJSSwitchStmt.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitSwitchStmt(Self);
end;

{ TFloriaJSTryStmt }

constructor TFloriaJSTryStmt.Create(ALine, ACol: Integer);
begin
  inherited Create(ALine, ACol);
  FBlock := nil;
  FCatchParam := '';
  FCatchBlock := nil;
  FFinallyBlock := nil;
end;

destructor TFloriaJSTryStmt.Destroy();
begin
  FreeAndNil(FBlock);
  FreeAndNil(FCatchBlock);
  FreeAndNil(FFinallyBlock);
  inherited Destroy();
end;

procedure TFloriaJSTryStmt.SetBlock(ABlock: TFloriaJSBlockStmt);
begin
  FreeAndNil(FBlock);
  FBlock := ABlock;
end;

procedure TFloriaJSTryStmt.SetCatch(const AParam: string; ABlock: TFloriaJSBlockStmt);
begin
  FreeAndNil(FCatchBlock);
  FCatchParam := AParam;
  FCatchBlock := ABlock;
end;

procedure TFloriaJSTryStmt.SetFinally(ABlock: TFloriaJSBlockStmt);
begin
  FreeAndNil(FFinallyBlock);
  FFinallyBlock := ABlock;
end;

procedure TFloriaJSTryStmt.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitTryStmt(Self);
end;

{ TFloriaJSThrowStmt }

constructor TFloriaJSThrowStmt.Create(AExpr: TFloriaJSExprNode; ALine, ACol: Integer);
begin
  inherited Create(ALine, ACol);
  FExpression := AExpr;
end;

destructor TFloriaJSThrowStmt.Destroy();
begin
  FreeAndNil(FExpression);
  inherited Destroy();
end;

procedure TFloriaJSThrowStmt.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitThrowStmt(Self);
end;



{ TFloriaJSTaggedTemplateExpr }

constructor TFloriaJSTaggedTemplateExpr.Create(ATag: TFloriaJSExprNode;
  ALine, ACol: Integer);
begin
  inherited Create(ALine, ACol);
  FTag := ATag;
  FCooked := TStringList.Create();
  FRaw := TStringList.Create();
  FExprs := TList.Create();
end;

destructor TFloriaJSTaggedTemplateExpr.Destroy();
var
  i: Integer;
begin
  FreeAndNil(FTag);
  FreeAndNil(FCooked);
  FreeAndNil(FRaw);
  for i := 0 to FExprs.Count - 1 do
    TFloriaJSExprNode(FExprs[i]).Free();
  FreeAndNil(FExprs);
  inherited Destroy();
end;

procedure TFloriaJSTaggedTemplateExpr.AddPart(const ACooked, ARaw: string);
begin
  FCooked.Add(ACooked);
  FRaw.Add(ARaw);
end;

procedure TFloriaJSTaggedTemplateExpr.AddExpression(AExpr: TFloriaJSExprNode);
begin
  FExprs.Add(AExpr);
end;

function TFloriaJSTaggedTemplateExpr.GetExpressionCount(): Integer;
begin
  Result := FExprs.Count;
end;

function TFloriaJSTaggedTemplateExpr.GetExpression(AIndex: Integer): TFloriaJSExprNode;
begin
  Result := TFloriaJSExprNode(FExprs[AIndex]);
end;

procedure TFloriaJSTaggedTemplateExpr.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitTaggedTemplate(Self);
end;

{ TFloriaJSClassMember }

constructor TFloriaJSClassMember.Create(const AName: string;
  AKind: TFloriaJSClassMemberKind; AIsStatic: Boolean;
  AFunc: TFloriaJSFunctionExpr; ALine, ACol: Integer);
begin
  inherited Create();
  FName := AName;
  FKind := AKind;
  FIsStatic := AIsStatic;
  FFunction := AFunc;
  FComputed := False;
  FIsPrivate := False;
  FIsAccessor := False;
  FNameExpr := nil;
  FInitializer := nil;
  FLine := ALine;
  FColumn := ACol;
end;

destructor TFloriaJSClassMember.Destroy();
begin
  FreeAndNil(FFunction);
  FreeAndNil(FNameExpr);
  FreeAndNil(FInitializer);
  inherited Destroy();
end;

{ TFloriaJSClassNode }

constructor TFloriaJSClassNode.Create(const AName: string;
  ASuperClass: TFloriaJSExprNode; ALine, ACol: Integer);
begin
  inherited Create(ALine, ACol);
  FName := AName;
  FSuperClass := ASuperClass;
  FMembers := TList.Create();
  FIsDeclaration := False;
end;

destructor TFloriaJSClassNode.Destroy();
var
  i: Integer;
begin
  for i := 0 to FMembers.Count - 1 do
    TFloriaJSClassMember(FMembers[i]).Free();
  FreeAndNil(FMembers);
  FreeAndNil(FSuperClass);
  inherited Destroy();
end;

procedure TFloriaJSClassNode.AddMember(AMember: TFloriaJSClassMember);
begin
  FMembers.Add(AMember);
end;

function TFloriaJSClassNode.GetMemberCount(): Integer;
begin
  Result := FMembers.Count;
end;

function TFloriaJSClassNode.GetMember(AIndex: Integer): TFloriaJSClassMember;
begin
  Result := TFloriaJSClassMember(FMembers[AIndex]);
end;

procedure TFloriaJSClassNode.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitClass(Self);
end;

{ TFloriaJSDebuggerStmt }

constructor TFloriaJSWithStmt.Create(AObjectExpr: TFloriaJSExprNode;
  ABody: TFloriaJSStmtNode; ALine, ACol: Integer);
begin
  inherited Create(ALine, ACol);
  FObjectExpr := AObjectExpr;
  FBody := ABody;
end;

destructor TFloriaJSWithStmt.Destroy();
begin
  FObjectExpr.Free();
  FBody.Free();
  inherited Destroy();
end;

procedure TFloriaJSWithStmt.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  AVisitor.VisitWithStmt(Self);
end;

constructor TFloriaJSDebuggerStmt.Create(ALine, ACol: Integer);
begin
  inherited Create(ALine, ACol);
end;

procedure TFloriaJSDebuggerStmt.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  AVisitor.VisitDebuggerStmt(Self);
end;

{ TFloriaJSBreakStmt }

constructor TFloriaJSBreakStmt.Create(ALine, ACol: Integer; const ALabel: string = '');
begin
  inherited Create(ALine, ACol);
  FLabel := ALabel;
end;

procedure TFloriaJSBreakStmt.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitBreakStmt(Self);
end;

{ TFloriaJSContinueStmt }

constructor TFloriaJSContinueStmt.Create(ALine, ACol: Integer; const ALabel: string = '');
begin
  inherited Create(ALine, ACol);
  FLabel := ALabel;
end;

procedure TFloriaJSContinueStmt.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitContinueStmt(Self);
end;

{ TFloriaJSLabeledStmt }

constructor TFloriaJSLabeledStmt.Create(const ALabel: string; ABody: TFloriaJSStmtNode; ALine, ACol: Integer);
begin
  inherited Create(ALine, ACol);
  FLabel := ALabel;
  FBody := ABody;
end;

destructor TFloriaJSLabeledStmt.Destroy();
begin
  FreeAndNil(FBody);
  inherited Destroy();
end;

procedure TFloriaJSLabeledStmt.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitLabeledStmt(Self);
end;

{ TFloriaJSFunctionDecl }

constructor TFloriaJSFunctionDecl.Create(const AName: string; ALine, ACol: Integer; AIsAsync: Boolean);
begin
  inherited Create(ALine, ACol);
  FName := AName;
  FIsAsync := AIsAsync;
  FIsGenerator := False;
  FParameters := TStringList.Create();
  FBody := nil;
end;

destructor TFloriaJSFunctionDecl.Destroy();
var
  i: Integer;
begin
  if FParameters <> nil then
  begin
    for i := 0 to FParameters.Count - 1 do
      if FParameters.Objects[i] <> nil then
        TFloriaJSASTNode(FParameters.Objects[i]).Release();
    FreeAndNil(FParameters);
  end;
  { The body is shared with every closure created from this declaration, so it
    is released instead of being freed: a closure keeps a valid body even
    after the script that declared it has been discarded. }
  if FBody <> nil then
  begin
    FBody.Release();
    FBody := nil;
  end;
  inherited Destroy();
end;

procedure TFloriaJSFunctionDecl.AddParameter(const AParamName: string; ADefaultExpr: TFloriaJSExprNode = nil);
begin
  if FParameters <> nil then
    FParameters.AddObject(AParamName, ADefaultExpr);
end;

procedure TFloriaJSFunctionDecl.AddDestructParameter(APattern: TFloriaJSExprNode; ADefaultExpr: TFloriaJSExprNode = nil);
begin
  if FParameters <> nil then
  begin
    if ADefaultExpr <> nil then
      FParameters.AddObject('', TFloriaJSAssignExpr.Create(APattern, tkAssign, ADefaultExpr, APattern.Line, APattern.Column))
    else
      FParameters.AddObject('', APattern);
  end;
end;

procedure TFloriaJSFunctionDecl.SetBody(ABody: TFloriaJSBlockStmt);
begin
  if FBody <> nil then
  begin
    FBody.Release;
    FBody := nil;
  end;
  FBody := ABody;
end;

procedure TFloriaJSFunctionDecl.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitFunctionDecl(Self);
end;

{ TFloriaJSImportDecl }

constructor TFloriaJSImportDecl.Create(const AModuleSpecifier: string; ALine, ACol: Integer);
begin
  inherited Create(ALine, ACol);
  FModuleSpecifier := AModuleSpecifier;
  FCount := 0;
  SetLength(FEntries, 0);
  FIsBare := False;
  FAttributeKeys := TStringList.Create();
  FAttributeKeys.CaseSensitive := True;
end;

destructor TFloriaJSImportDecl.Destroy();
begin
  FreeAndNil(FAttributeKeys);
  SetLength(FEntries, 0);
  inherited Destroy();
end;

procedure TFloriaJSImportDecl.AddAttributeKey(const AKey: string);
begin
  if (FAttributeKeys <> nil) and (AKey <> '') and
     (FAttributeKeys.IndexOf(AKey) < 0) then
    FAttributeKeys.Add(AKey);
end;

function TFloriaJSImportDecl.GetAttributeKeyCount(): Integer;
begin
  if FAttributeKeys <> nil then
    Result := FAttributeKeys.Count
  else
    Result := 0;
end;

function TFloriaJSImportDecl.GetAttributeKey(AIndex: Integer): string;
begin
  if (FAttributeKeys <> nil) and (AIndex >= 0) and
     (AIndex < FAttributeKeys.Count) then
    Result := FAttributeKeys[AIndex]
  else
    Result := '';
end;

procedure TFloriaJSImportDecl.AddEntry(const AImportName, ALocalName: string;
  AKind: TFloriaJSImportKind);
begin
  if FCount >= Length(FEntries) then
    SetLength(FEntries, (FCount + 1) * 2);
  FEntries[FCount].ImportName := AImportName;
  FEntries[FCount].LocalName := ALocalName;
  FEntries[FCount].Kind := AKind;
  Inc(FCount);
end;

function TFloriaJSImportDecl.GetEntryCount(): Integer;
begin
  Result := FCount;
end;

function TFloriaJSImportDecl.GetEntryImportName(AIndex: Integer): string;
begin
  if (AIndex >= 0) and (AIndex < FCount) then
    Result := FEntries[AIndex].ImportName
  else
    Result := '';
end;

function TFloriaJSImportDecl.GetEntryLocalName(AIndex: Integer): string;
begin
  if (AIndex >= 0) and (AIndex < FCount) then
    Result := FEntries[AIndex].LocalName
  else
    Result := '';
end;

function TFloriaJSImportDecl.GetEntryKind(AIndex: Integer): TFloriaJSImportKind;
begin
  if (AIndex >= 0) and (AIndex < FCount) then
    Result := FEntries[AIndex].Kind
  else
    Result := fjikNamed;
end;

procedure TFloriaJSImportDecl.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitImportDecl(Self);
end;

{ TFloriaJSExportDecl }

constructor TFloriaJSExportDecl.Create(ALine, ACol: Integer);
begin
  inherited Create(ALine, ACol);
  FDeclaration := nil;
  FExpression := nil;
  FLocalCount := 0;
  SetLength(FLocalExports, 0);
  FIndirectCount := 0;
  SetLength(FIndirectExports, 0);
  FStarCount := 0;
  SetLength(FStarExports, 0);
  FIsDefault := False;
end;

destructor TFloriaJSExportDecl.Destroy();
begin
  FreeAndNil(FDeclaration);
  FreeAndNil(FExpression);
  SetLength(FLocalExports, 0);
  SetLength(FIndirectExports, 0);
  SetLength(FStarExports, 0);
  inherited Destroy();
end;

procedure TFloriaJSExportDecl.SetDeclaration(ADecl: TFloriaJSStmtNode);
begin
  FreeAndNil(FDeclaration);
  FDeclaration := ADecl;
end;

procedure TFloriaJSExportDecl.SetExpression(AExpr: TFloriaJSExprNode);
begin
  FreeAndNil(FExpression);
  FExpression := AExpr;
end;

procedure TFloriaJSExportDecl.AddLocalExport(const ALocalName, AExportName: string);
begin
  if FLocalCount >= Length(FLocalExports) then
    SetLength(FLocalExports, (FLocalCount + 1) * 2);
  FLocalExports[FLocalCount].LocalName := ALocalName;
  FLocalExports[FLocalCount].ExportName := AExportName;
  Inc(FLocalCount);
end;

procedure TFloriaJSExportDecl.AddIndirectExport(const AExportName, AImportName,
  AModuleSpecifier: string);
begin
  if FIndirectCount >= Length(FIndirectExports) then
    SetLength(FIndirectExports, (FIndirectCount + 1) * 2);
  FIndirectExports[FIndirectCount].ExportName := AExportName;
  FIndirectExports[FIndirectCount].ImportName := AImportName;
  FIndirectExports[FIndirectCount].ModuleSpecifier := AModuleSpecifier;
  Inc(FIndirectCount);
end;

procedure TFloriaJSExportDecl.AddStarExport(const AModuleSpecifier: string;
  const AStarName: string);
begin
  if FStarCount >= Length(FStarExports) then
    SetLength(FStarExports, (FStarCount + 1) * 2);
  FStarExports[FStarCount].ModuleSpecifier := AModuleSpecifier;
  FStarExports[FStarCount].StarName := AStarName;
  Inc(FStarCount);
end;

function TFloriaJSExportDecl.GetLocalExportCount(): Integer;
begin
  Result := FLocalCount;
end;

function TFloriaJSExportDecl.GetLocalExportLocalName(AIndex: Integer): string;
begin
  if (AIndex >= 0) and (AIndex < FLocalCount) then
    Result := FLocalExports[AIndex].LocalName
  else
    Result := '';
end;

function TFloriaJSExportDecl.GetLocalExportExportName(AIndex: Integer): string;
begin
  if (AIndex >= 0) and (AIndex < FLocalCount) then
    Result := FLocalExports[AIndex].ExportName
  else
    Result := '';
end;

function TFloriaJSExportDecl.GetIndirectExportCount(): Integer;
begin
  Result := FIndirectCount;
end;

function TFloriaJSExportDecl.GetIndirectExportExportName(AIndex: Integer): string;
begin
  if (AIndex >= 0) and (AIndex < FIndirectCount) then
    Result := FIndirectExports[AIndex].ExportName
  else
    Result := '';
end;

function TFloriaJSExportDecl.GetIndirectExportImportName(AIndex: Integer): string;
begin
  if (AIndex >= 0) and (AIndex < FIndirectCount) then
    Result := FIndirectExports[AIndex].ImportName
  else
    Result := '';
end;

function TFloriaJSExportDecl.GetIndirectExportModuleSpecifier(AIndex: Integer): string;
begin
  if (AIndex >= 0) and (AIndex < FIndirectCount) then
    Result := FIndirectExports[AIndex].ModuleSpecifier
  else
    Result := '';
end;

function TFloriaJSExportDecl.GetStarExportCount(): Integer;
begin
  Result := FStarCount;
end;

function TFloriaJSExportDecl.GetStarExportModuleSpecifier(AIndex: Integer): string;
begin
  if (AIndex >= 0) and (AIndex < FStarCount) then
    Result := FStarExports[AIndex].ModuleSpecifier
  else
    Result := '';
end;

function TFloriaJSExportDecl.GetStarExportName(AIndex: Integer): string;
begin
  if (AIndex >= 0) and (AIndex < FStarCount) then
    Result := FStarExports[AIndex].StarName
  else
    Result := '';
end;

function TFloriaJSExportDecl.GetLocalExportName(AIndex: Integer): string;
begin
  Result := GetLocalExportLocalName(AIndex);
end;

function TFloriaJSExportDecl.GetLocalExportAsName(AIndex: Integer): string;
begin
  Result := GetLocalExportExportName(AIndex);
end;

function TFloriaJSExportDecl.GetIndirectExportFrom(AIndex: Integer): string;
begin
  Result := GetIndirectExportModuleSpecifier(AIndex);
end;

function TFloriaJSExportDecl.GetStarExportFrom(AIndex: Integer): string;
begin
  Result := GetStarExportModuleSpecifier(AIndex);
end;

procedure TFloriaJSExportDecl.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitExportDecl(Self);
end;

{ TFloriaJSProgram }

constructor TFloriaJSProgram.Create(ALine, ACol: Integer);
begin
  inherited Create(ALine, ACol);
  FStatements := TFPList.Create();
end;

destructor TFloriaJSProgram.Destroy();
var
  i: Integer;
begin
  if FStatements <> nil then
  begin
    for i := FStatements.Count - 1 downto 0 do
      TFloriaJSStmtNode(FStatements[i]).Free();
    FreeAndNil(FStatements);
  end;
  inherited Destroy();
end;

procedure TFloriaJSProgram.AddStatement(AStmt: TFloriaJSStmtNode);
begin
  if (AStmt <> nil) and (FStatements <> nil) then
    FStatements.Add(AStmt);
end;

function TFloriaJSProgram.GetStatementCount(): Integer;
begin
  if FStatements <> nil then
    Result := FStatements.Count
  else
    Result := 0;
end;

function TFloriaJSProgram.GetStatement(AIndex: Integer): TFloriaJSStmtNode;
begin
  if (FStatements <> nil) and (AIndex >= 0) and (AIndex < FStatements.Count) then
    Result := TFloriaJSStmtNode(FStatements[AIndex])
  else
    Result := nil;
end;

procedure TFloriaJSProgram.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitProgram(Self);
end;

{ TFloriaFTMLComponent }

constructor TFloriaFTMLComponent.Create(const AComponentType: string; ALine, ACol: Integer);
begin
  inherited Create(ALine, ACol);
  FComponentType := AComponentType;
  FId := '';
  FPropCount := 0;
  SetLength(FProperties, 0);
  FSignalCount := 0;
  SetLength(FSignals, 0);
  FSignalDeclCount := 0;
  SetLength(FSignalDecls, 0);
  FFunctions := TFPList.Create();
  FChildren := TFPList.Create();
  FJSImports := TFPList.Create();
  FFTMLImportCount := 0;
  SetLength(FFTMLImports, 0);
end;

destructor TFloriaFTMLComponent.Destroy();
var
  i: Integer;
begin
  for i := 0 to FPropCount - 1 do
    if FProperties[i].Expression <> nil then
      FProperties[i].Expression.Free();
  SetLength(FProperties, 0);

  for i := 0 to FSignalCount - 1 do
    FSignals[i].Handler.Free();
  SetLength(FSignals, 0);
  SetLength(FSignalDecls, 0);

  if FFunctions <> nil then
  begin
    for i := FFunctions.Count - 1 downto 0 do
      TFloriaJSFunctionDecl(FFunctions[i]).Free();
    FreeAndNil(FFunctions);
  end;

  if FChildren <> nil then
  begin
    for i := FChildren.Count - 1 downto 0 do
      TFloriaFTMLComponent(FChildren[i]).Free();
    FreeAndNil(FChildren);
  end;

  if FJSImports <> nil then
  begin
    for i := FJSImports.Count - 1 downto 0 do
      TFloriaJSImportDecl(FJSImports[i]).Free();
    FreeAndNil(FJSImports);
  end;
  SetLength(FFTMLImports, 0);
  inherited Destroy();
end;

procedure TFloriaFTMLComponent.AddProperty(const AName: string; AExpr: TFloriaJSExprNode);
begin
  AddPropertySpec(AName, '', [], '', '', AExpr);
end;

procedure TFloriaFTMLComponent.AddPropertySpec(const AName, APropType: string;
  AFlags: TFloriaFTMLPropFlags; const AAliasTargetItem, AAliasTargetProp: string;
  AExpr: TFloriaJSExprNode);
begin
  if FPropCount >= Length(FProperties) then
    SetLength(FProperties, (FPropCount + 1) * 2);
  FProperties[FPropCount].Name := AName;
  FProperties[FPropCount].PropType := APropType;
  FProperties[FPropCount].Flags := AFlags;
  FProperties[FPropCount].AliasTargetItem := AAliasTargetItem;
  FProperties[FPropCount].AliasTargetProp := AAliasTargetProp;
  FProperties[FPropCount].Expression := AExpr;
  Inc(FPropCount);
end;

procedure TFloriaFTMLComponent.AddSignal(const ASignalName: string; AHandler: TFloriaJSStmtNode);
begin
  if FSignalCount >= Length(FSignals) then
    SetLength(FSignals, (FSignalCount + 1) * 2);
  FSignals[FSignalCount].SignalName := ASignalName;
  FSignals[FSignalCount].Handler := AHandler;
  Inc(FSignalCount);
end;

procedure TFloriaFTMLComponent.AddSignalDecl(const ASignalName: string;
  const AParamNames: array of string);
var
  k: Integer;
begin
  if FSignalDeclCount >= Length(FSignalDecls) then
    SetLength(FSignalDecls, (FSignalDeclCount + 1) * 2);
  FSignalDecls[FSignalDeclCount].SignalName := ASignalName;
  SetLength(FSignalDecls[FSignalDeclCount].ParamNames, Length(AParamNames));
  for k := 0 to High(AParamNames) do
    FSignalDecls[FSignalDeclCount].ParamNames[k] := AParamNames[k];
  Inc(FSignalDeclCount);
end;

procedure TFloriaFTMLComponent.AddChild(AChild: TFloriaFTMLComponent);
begin
  if (AChild <> nil) and (FChildren <> nil) then
    FChildren.Add(AChild);
end;

procedure TFloriaFTMLComponent.AddJSImport(ADecl: TFloriaJSImportDecl);
begin
  if (ADecl <> nil) and (FJSImports <> nil) then
    FJSImports.Add(ADecl);
end;

procedure TFloriaFTMLComponent.AddFTMLImport(const ASpecifier, AAlias: string;
  ALine: Integer; ACol: Integer);
begin
  if ASpecifier = '' then Exit;
  if FFTMLImportCount >= Length(FFTMLImports) then
    SetLength(FFTMLImports, (FFTMLImportCount + 1) * 2);
  FFTMLImports[FFTMLImportCount].Specifier := ASpecifier;
  FFTMLImports[FFTMLImportCount].Alias := AAlias;
  FFTMLImports[FFTMLImportCount].Line := ALine;
  FFTMLImports[FFTMLImportCount].Column := ACol;
  Inc(FFTMLImportCount);
end;

function TFloriaFTMLComponent.HasPropertyName(const AName: string): Boolean;
var
  i: Integer;
begin
  for i := 0 to FPropCount - 1 do
  begin
    if FProperties[i].Name = AName then
      Exit(True);
  end;
  Result := False;
end;

function TFloriaFTMLComponent.GetJSImportCount(): Integer;
begin
  if FJSImports <> nil then
    Result := FJSImports.Count
  else
    Result := 0;
end;

function TFloriaFTMLComponent.GetJSImport(AIndex: Integer): TFloriaJSImportDecl;
begin
  if (FJSImports <> nil) and (AIndex >= 0) and (AIndex < FJSImports.Count) then
    Result := TFloriaJSImportDecl(FJSImports[AIndex])
  else
    Result := nil;
end;

function TFloriaFTMLComponent.GetFTMLImportCount(): Integer;
begin
  Result := FFTMLImportCount;
end;

function TFloriaFTMLComponent.GetFTMLImport(AIndex: Integer): TFloriaFTMLImportEntry;
begin
  if (AIndex >= 0) and (AIndex < FFTMLImportCount) then
    Result := FFTMLImports[AIndex]
  else
    FillChar(Result, SizeOf(Result), 0);
end;

function TFloriaFTMLComponent.GetPropertyCount(): Integer;
begin
  Result := FPropCount;
end;

function TFloriaFTMLComponent.GetPropertyName(AIndex: Integer): string;
begin
  if (AIndex >= 0) and (AIndex < FPropCount) then
    Result := FProperties[AIndex].Name
  else
    Result := '';
end;

function TFloriaFTMLComponent.GetPropertySpec(AIndex: Integer): TFloriaFTMLProperty;
begin
  if (AIndex >= 0) and (AIndex < FPropCount) then
    Result := FProperties[AIndex]
  else
    FillChar(Result, SizeOf(Result), 0);
end;

function TFloriaFTMLComponent.GetPropertyExpr(AIndex: Integer): TFloriaJSExprNode;
begin
  if (AIndex >= 0) and (AIndex < FPropCount) then
    Result := FProperties[AIndex].Expression
  else
    Result := nil;
end;

function TFloriaFTMLComponent.GetSignalCount(): Integer;
begin
  Result := FSignalCount;
end;

function TFloriaFTMLComponent.GetSignalName(AIndex: Integer): string;
begin
  if (AIndex >= 0) and (AIndex < FSignalCount) then
    Result := FSignals[AIndex].SignalName
  else
    Result := '';
end;

function TFloriaFTMLComponent.GetSignalHandler(AIndex: Integer): TFloriaJSStmtNode;
begin
  if (AIndex >= 0) and (AIndex < FSignalCount) then
    Result := FSignals[AIndex].Handler
  else
    Result := nil;
end;

function TFloriaFTMLComponent.GetSignalDeclCount(): Integer;
begin
  Result := FSignalDeclCount;
end;

function TFloriaFTMLComponent.GetSignalDecl(AIndex: Integer): TFloriaFTMLSignalDecl;
begin
  if (AIndex >= 0) and (AIndex < FSignalDeclCount) then
    Result := FSignalDecls[AIndex]
  else
    FillChar(Result, SizeOf(Result), 0);
end;

function TFloriaFTMLComponent.GetChildCount(): Integer;
begin
  if FChildren <> nil then
    Result := FChildren.Count
  else
    Result := 0;
end;

function TFloriaFTMLComponent.GetChild(AIndex: Integer): TFloriaFTMLComponent;
begin
  if (FChildren <> nil) and (AIndex >= 0) and (AIndex < FChildren.Count) then
    Result := TFloriaFTMLComponent(FChildren[AIndex])
  else
    Result := nil;
end;

procedure TFloriaFTMLComponent.AddFunction(AFunc: TFloriaJSFunctionDecl);
begin
  if (AFunc <> nil) and (FFunctions <> nil) then
    FFunctions.Add(AFunc);
end;

function TFloriaFTMLComponent.GetFunctionCount(): Integer;
begin
  if FFunctions <> nil then
    Result := FFunctions.Count
  else
    Result := 0;
end;

function TFloriaFTMLComponent.GetFunction(AIndex: Integer): TFloriaJSFunctionDecl;
begin
  if (FFunctions <> nil) and (AIndex >= 0) and (AIndex < FFunctions.Count) then
    Result := TFloriaJSFunctionDecl(FFunctions[AIndex])
  else
    Result := nil;
end;

procedure TFloriaFTMLComponent.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then
  begin
    AVisitor.VisitFTMLComponent(Self);
  end;
end;

function ContainsOptionalChain(ANode: TFloriaJSExprNode): Boolean;
begin
  if ANode = nil then
    Exit(False);

  if ANode is TFloriaJSGroupExpr then
    Exit(False);

  if ANode is TFloriaJSMemberExpr then
  begin
    if TFloriaJSMemberExpr(ANode).IsOptional then
      Exit(True);
    Exit(ContainsOptionalChain(TFloriaJSMemberExpr(ANode).Target));
  end;

  if ANode is TFloriaJSCallExpr then
  begin
    if TFloriaJSCallExpr(ANode).IsNew then
      Exit(False);
    if TFloriaJSCallExpr(ANode).IsOptional then
      Exit(True);
    Exit(ContainsOptionalChain(TFloriaJSCallExpr(ANode).Callee));
  end;

  Result := False;
end;

end.

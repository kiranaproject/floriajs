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


interface

uses
  Classes, SysUtils, Generics.Collections, floria.js.lexer, floria.js.types;

type
  { Forward Declarations }
  TFloriaJSASTNode = class;
  TFloriaJSExprNode = class;
  TFloriaJSStmtNode = class;
  IFloriaJSASTVisitor = interface;

  { Base AST Node }
  TFloriaJSASTNode = class
  private
    FLine: Int32;
    FColumn: Int32;
    FRefCount: Int32;
    FSourceStart: Int32;
    FSourceEnd: Int32;
  public
    constructor Create(ALine, AColumn: Int32);
    destructor Destroy(); override;

    procedure Accept(AVisitor: IFloriaJSASTVisitor); virtual; abstract;

    { Reference counting for nodes that can be shared between several owners.
      A node starts with a single reference, held by the node that owns it.
      Retain adds a reference, Release drops one and destroys the node once its
      last reference is gone. It is used for the body of a function, which is
      shared between the declaration and every closure created from it. }
    procedure Retain;
    procedure Release;

    property Line: Int32 read FLine write FLine;
    property Column: Int32 read FColumn write FColumn;
    { The byte span of the node in the original source, when the parser recorded
      it. Used by `Function.prototype.toString`. }
    property SourceStart: Int32 read FSourceStart write FSourceStart;
    property SourceEnd: Int32 read FSourceEnd write FSourceEnd;
    property RefCount: Int32 read FRefCount;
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
    FNumberVal: Float64;
    FBoolVal: Boolean;
    FIsLegacyOctal: Boolean;
    FIsLegacyOctalEscape: Boolean;
  public
    constructor CreateNumber(ANum: Float64; ALine, ACol: Int32);
    constructor CreateBigInt(const ADigits: string; ALine, ACol: Int32);
    constructor CreateString(const AStr: string; ALine, ACol: Int32);
    constructor CreateBoolean(ABool: Boolean; ALine, ACol: Int32);
    constructor CreateNull(ALine, ACol: Int32);
    constructor CreateUndefined(ALine, ACol: Int32);

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    property ValueType: TFloriaJSType read FValueType;
    property StringVal: string read FStringVal;
    property NumberVal: Float64 read FNumberVal;
    property IsLegacyOctal: Boolean read FIsLegacyOctal write FIsLegacyOctal;
    property IsLegacyOctalEscape: Boolean read FIsLegacyOctalEscape write FIsLegacyOctalEscape;
    property BoolVal: Boolean read FBoolVal;
  end;

  { Identifier / Variable Reference }
  TFloriaJSIdentifierExpr = class(TFloriaJSExprNode)
  private
    FName: string;
  public
    constructor Create(const AName: string; ALine, ACol: Int32);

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
    constructor Create(AOp: TFloriaJSTokenKind; AOperand: TFloriaJSExprNode; AIsPrefix: Boolean; ALine, ACol: Int32);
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
    constructor Create(ALeft: TFloriaJSExprNode; AOp: TFloriaJSTokenKind; ARight: TFloriaJSExprNode; ALine, ACol: Int32);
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
    constructor Create(ACond, AConsequent, AAlternate: TFloriaJSExprNode; ALine, ACol: Int32);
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
    constructor Create(ATarget: TFloriaJSExprNode; AOp: TFloriaJSTokenKind; AValue: TFloriaJSExprNode; ALine, ACol: Int32);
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
    constructor CreateNamed(ATarget: TFloriaJSExprNode; const APropName: string; ALine, ACol: Int32; AIsOptional: Boolean = False);
    constructor CreateComputed(ATarget, APropExpr: TFloriaJSExprNode; ALine, ACol: Int32; AIsOptional: Boolean = False);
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
    FArguments: TList<TFloriaJSExprNode>;
    FIsNew: Boolean;
    FIsOptional: Boolean;
  public
    constructor Create(ACallee: TFloriaJSExprNode; ALine, ACol: Int32; AIsNew: Boolean = False; AIsOptional: Boolean = False);
    destructor Destroy(); override;

    procedure AddArgument(AArg: TFloriaJSExprNode);
    function  GetArgumentCount(): Int32;
    function  GetArgument(AIndex: Int32): TFloriaJSExprNode;

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    property Callee: TFloriaJSExprNode read FCallee;
    property Arguments: TList<TFloriaJSExprNode> read FArguments;
    { True when the call constructs a new object with the new operator. }
    property IsNew: Boolean read FIsNew;
    property IsOptional: Boolean read FIsOptional;
  end;

  { Array Literal: [1, 2, 3] }
  TFloriaJSArrayExpr = class(TFloriaJSExprNode)
  private
    FElements: TList<TFloriaJSExprNode>;
  public
    constructor Create(ALine, ACol: Int32);
    destructor Destroy(); override;

    procedure AddElement(AElem: TFloriaJSExprNode);
    function  GetElementCount(): Int32;
    function  GetElement(AIndex: Int32): TFloriaJSExprNode;

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    property Elements: TList<TFloriaJSExprNode> read FElements;
  end;

  { Spread Expression: ...expr }
  TFloriaJSSpreadExpr = class(TFloriaJSExprNode)
  private
    FExpression: TFloriaJSExprNode;
  public
    constructor Create(AExpr: TFloriaJSExprNode; ALine, ACol: Int32);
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
    constructor Create(AExpr: TFloriaJSExprNode; ALine, ACol: Int32);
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
    FCount: Int32;
  public
    constructor Create(ALine, ACol: Int32);
    destructor Destroy(); override;

    procedure AddProperty(const AKey: string; AValue: TFloriaJSExprNode);
    procedure AddComputedProperty(AKeyExpr: TFloriaJSExprNode; AValue: TFloriaJSExprNode);
    procedure AddSpreadProperty(ASpreadExpr: TFloriaJSExprNode);
    procedure AddGetter(const AKey: string; AGetter: TFloriaJSExprNode; AKeyExpr: TFloriaJSExprNode = nil);
    procedure AddSetter(const AKey: string; ASetter: TFloriaJSExprNode; AKeyExpr: TFloriaJSExprNode = nil);
    function  GetPropertyCount(): Int32;
    function  GetPropertyKey(AIndex: Int32): string;
    function  GetPropertyValue(AIndex: Int32): TFloriaJSExprNode;
    function  GetPropertyKeyExpr(AIndex: Int32): TFloriaJSExprNode;
    function  GetPropertyKind(AIndex: Int32): TFloriaJSPropertyKind;

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;
  end;

  // Function / Arrow Expression: function(a, b) { ... } or (a, b) => expr
  TFloriaJSFunctionExpr = class(TFloriaJSExprNode)
  private
    FName: string;
    FParameters: TStringList;
    FParamDefaults: TList<TFloriaJSExprNode>;
    FBody: TFloriaJSStmtNode;
    FIsArrow: Boolean;
    FIsAsync: Boolean;
    FIsGenerator: Boolean;
    FSourceText: string;
  public
    constructor Create(const AName: string; AIsArrow: Boolean; ALine, ACol: Int32; AIsAsync: Boolean = False);
    destructor Destroy(); override;

    procedure AddParameter(const AParamName: string; ADefaultExpr: TFloriaJSExprNode = nil);
    procedure AddDestructParameter(APattern: TFloriaJSExprNode; ADefaultExpr: TFloriaJSExprNode = nil);
    procedure SetBody(ABody: TFloriaJSStmtNode);

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    property Name: string read FName write FName;
    property Parameters: TStringList read FParameters;
    property ParamDefaults: TList<TFloriaJSExprNode> read FParamDefaults;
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
    constructor Create(AExpr: TFloriaJSExprNode; ALine, ACol: Int32);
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
    FCount: Int32;
  public
    constructor Create(AKind: TFloriaJSTokenKind; ALine, ACol: Int32);
    destructor Destroy(); override;

    procedure AddDeclarator(const AName: string; AInit: TFloriaJSExprNode);
    procedure AddDestructDeclarator(APattern: TFloriaJSExprNode; AInit: TFloriaJSExprNode);
    function  GetDeclaratorCount(): Int32;
    function  GetDeclaratorName(AIndex: Int32): string;
    function  GetDeclaratorPattern(AIndex: Int32): TFloriaJSExprNode;
    function  GetDeclaratorInit(AIndex: Int32): TFloriaJSExprNode;

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    property Kind: TFloriaJSTokenKind read FKind;
  end;

  // Block Statement: { stmt1; stmt2; }
  TFloriaJSBlockStmt = class(TFloriaJSStmtNode)
  private
    FStatements: TList<TFloriaJSStmtNode>;
  public
    constructor Create(ALine, ACol: Int32);
    destructor Destroy(); override;

    procedure AddStatement(AStmt: TFloriaJSStmtNode);
    function  GetStatementCount(): Int32;
    function  GetStatement(AIndex: Int32): TFloriaJSStmtNode;

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    property Statements: TList<TFloriaJSStmtNode> read FStatements;
  end;

  { If Statement: if (cond) thenStmt else elseStmt }
  TFloriaJSIfStmt = class(TFloriaJSStmtNode)
  private
    FCondition: TFloriaJSExprNode;
    FConsequent: TFloriaJSStmtNode;
    FAlternate: TFloriaJSStmtNode;
  public
    constructor Create(ACond: TFloriaJSExprNode; AConsequent: TFloriaJSStmtNode; AAlternate: TFloriaJSStmtNode; ALine, ACol: Int32);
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
    constructor Create(AArg: TFloriaJSExprNode; ALine, ACol: Int32);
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
    constructor Create(ACond: TFloriaJSExprNode; ABody: TFloriaJSStmtNode; AIsDoWhile: Boolean; ALine, ACol: Int32);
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
    constructor Create(AInit: TFloriaJSASTNode; ATest, AUpdate: TFloriaJSExprNode; ABody: TFloriaJSStmtNode; ALine, ACol: Int32);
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
    constructor Create(AVarKind: TFloriaJSTokenKind; const AVarName: string; AIsOf: Boolean; AIterable: TFloriaJSExprNode; ABody: TFloriaJSStmtNode; ALine, ACol: Int32);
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
    FBody: TList<TFloriaJSStmtNode>;
    FIsDefault: Boolean;
  public
    constructor Create(ATest: TFloriaJSExprNode; AIsDefault: Boolean);
    destructor Destroy(); override;

    procedure AddStatement(AStmt: TFloriaJSStmtNode);
    function  GetStatementCount(): Int32;
    function  GetStatement(AIndex: Int32): TFloriaJSStmtNode;

    property Test: TFloriaJSExprNode read FTest;
    property IsDefault: Boolean read FIsDefault;
    property Body: TList<TFloriaJSStmtNode> read FBody;
  end;

  { Switch Statement: switch (expr) with case and default clauses }
  TFloriaJSSwitchStmt = class(TFloriaJSStmtNode)
  private
    FDiscriminant: TFloriaJSExprNode;
    FCases: TList<TFloriaJSSwitchCase>;
  public
    constructor Create(ADiscriminant: TFloriaJSExprNode; ALine, ACol: Int32);
    destructor Destroy(); override;

    procedure AddCase(ACase: TFloriaJSSwitchCase);
    function  GetCaseCount(): Int32;
    function  GetCase(AIndex: Int32): TFloriaJSSwitchCase;

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    property Discriminant: TFloriaJSExprNode read FDiscriminant;
    property Cases: TList<TFloriaJSSwitchCase> read FCases;
  end;

  { Try Statement: try block with an optional catch and finally clause }
  TFloriaJSTryStmt = class(TFloriaJSStmtNode)
  private
    FBlock: TFloriaJSBlockStmt;
    FCatchParam: string;
    FCatchBlock: TFloriaJSBlockStmt;
    FFinallyBlock: TFloriaJSBlockStmt;
  public
    constructor Create(ALine, ACol: Int32);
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
    constructor Create(AExpr: TFloriaJSExprNode; ALine, ACol: Int32);
    destructor Destroy(); override;

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    property Expression: TFloriaJSExprNode read FExpression;
  end;

  // Tagged template: tag`a${b}c`
  // The tag receives the cooked strings array (with a `raw` property holding the
  // raw text) followed by the substitution values.
  TFloriaJSTaggedTemplateExpr = class(TFloriaJSExprNode)
  private
    FTag: TFloriaJSExprNode;
    FCooked: TStringList;
    FRaw: TStringList;
    FExprs: TList<TFloriaJSExprNode>;
  public
    constructor Create(ATag: TFloriaJSExprNode; ALine, ACol: Int32);
    destructor Destroy(); override;

    procedure AddPart(const ACooked, ARaw: string);
    procedure AddExpression(AExpr: TFloriaJSExprNode);
    function  GetExpressionCount(): Int32;
    function  GetExpression(AIndex: Int32): TFloriaJSExprNode;

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    property Tag: TFloriaJSExprNode read FTag;
    property Cooked: TStringList read FCooked;
    property Raw: TStringList read FRaw;
  end;

  { One member of a class body. }
  TFloriaJSClassMemberKind = (fjcmMethod, fjcmGetter, fjcmSetter, fjcmField,
    // A `static { ... }` initializer block. It has a function body and no name.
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
    FLine: Int32;
    FColumn: Int32;
  public
    constructor Create(const AName: string; AKind: TFloriaJSClassMemberKind;
      AIsStatic: Boolean; AFunc: TFloriaJSFunctionExpr; ALine, ACol: Int32);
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
    property Line: Int32 read FLine write FLine;
    property Column: Int32 read FColumn write FColumn;
  end;

  // Class declaration or expression: class Name extends Base { ... }
  TFloriaJSClassNode = class(TFloriaJSExprNode)
  private
    FName: string;
    FSuperClass: TFloriaJSExprNode;
    FMembers: TList<TFloriaJSClassMember>;
    FIsDeclaration: Boolean;
    FSourceText: string;
  public
    constructor Create(const AName: string; ASuperClass: TFloriaJSExprNode;
      ALine, ACol: Int32);
    destructor Destroy(); override;

    procedure AddMember(AMember: TFloriaJSClassMember);
    function  GetMemberCount(): Int32;
    function  GetMember(AIndex: Int32): TFloriaJSClassMember;

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    // Writable so `export default class {}` can infer the name `default`.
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
    constructor Create(ALine, ACol: Int32);
    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;
  end;

  { With Statement: with (object) statement }
  TFloriaJSWithStmt = class(TFloriaJSStmtNode)
  private
    FObjectExpr: TFloriaJSExprNode;
    FBody: TFloriaJSStmtNode;
  public
    constructor Create(AObjectExpr: TFloriaJSExprNode; ABody: TFloriaJSStmtNode;
      ALine, ACol: Int32);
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
    constructor Create(ALine, ACol: Int32; const ALabel: string = '');
    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;
    property LabelName: string read FLabel;
  end;

  { Continue Statement: continue; }
  TFloriaJSContinueStmt = class(TFloriaJSStmtNode)
  private
    FLabel: string;
  public
    constructor Create(ALine, ACol: Int32; const ALabel: string = '');
    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;
    property LabelName: string read FLabel;
  end;

  { Labeled Statement: label: statement }
  TFloriaJSLabeledStmt = class(TFloriaJSStmtNode)
  private
    FLabel: string;
    FBody: TFloriaJSStmtNode;
  public
    constructor Create(const ALabel: string; ABody: TFloriaJSStmtNode; ALine, ACol: Int32);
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
    FParamDefaults: TList<TFloriaJSExprNode>;
    FBody: TFloriaJSBlockStmt;
    FIsAsync: Boolean;
    FIsGenerator: Boolean;
    FSourceText: string;
  public
    constructor Create(const AName: string; ALine, ACol: Int32; AIsAsync: Boolean = False);
    destructor Destroy(); override;

    procedure AddParameter(const AParamName: string; ADefaultExpr: TFloriaJSExprNode = nil);
    procedure AddDestructParameter(APattern: TFloriaJSExprNode; ADefaultExpr: TFloriaJSExprNode = nil);
    procedure SetBody(ABody: TFloriaJSBlockStmt);

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    property Name: string read FName;
    property Parameters: TStringList read FParameters;
    property ParamDefaults: TList<TFloriaJSExprNode> read FParamDefaults;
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
    FCount: Int32;
    FIsBare: Boolean;
    FAttributeKeys: TStringList;
  public
    constructor Create(const AModuleSpecifier: string; ALine, ACol: Int32);
    destructor Destroy(); override;

    procedure AddEntry(const AImportName, ALocalName: string;
      AKind: TFloriaJSImportKind);
    function  GetEntryCount(): Int32;
    function  GetEntryImportName(AIndex: Int32): string;
    function  GetEntryLocalName(AIndex: Int32): string;
    function  GetEntryKind(AIndex: Int32): TFloriaJSImportKind;

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    { The module specifier text, e.g. './util.js'. }
    property ModuleSpecifier: string read FModuleSpecifier write FModuleSpecifier;
    { True for a side-effect-only import: import "m"; }
    property IsBare: Boolean read FIsBare write FIsBare;
    // The attribute keys of a `with { ... }` clause. The loader decides whether
    // they describe a representation it can provide.
    procedure AddAttributeKey(const AKey: string);
    function  GetAttributeKeyCount(): Int32;
    function  GetAttributeKey(AIndex: Int32): string;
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
    FLocalCount: Int32;
    FIndirectExports: array of TFloriaJSIndirectExportSpecifier;
    FIndirectCount: Int32;
    FStarExports: array of TFloriaJSStarExportSpecifier;
    FStarCount: Int32;
    FIsDefault: Boolean;
  public
    constructor Create(ALine, ACol: Int32);
    destructor Destroy(); override;

    procedure SetDeclaration(ADecl: TFloriaJSStmtNode);
    procedure SetExpression(AExpr: TFloriaJSExprNode);
    procedure AddLocalExport(const ALocalName, AExportName: string);
    procedure AddIndirectExport(const AExportName, AImportName,
      AModuleSpecifier: string);
    procedure AddStarExport(const AModuleSpecifier: string;
      const AStarName: string = '');

    function  GetLocalExportCount(): Int32;
    function  GetLocalExportLocalName(AIndex: Int32): string;
    function  GetLocalExportExportName(AIndex: Int32): string;
    function  GetIndirectExportCount(): Int32;
    function  GetIndirectExportExportName(AIndex: Int32): string;
    function  GetIndirectExportImportName(AIndex: Int32): string;
    function  GetIndirectExportModuleSpecifier(AIndex: Int32): string;
    function  GetStarExportCount(): Int32;
    function  GetStarExportModuleSpecifier(AIndex: Int32): string;
    function  GetStarExportName(AIndex: Int32): string;

    { Alias accessors for consumers that read the clause by role. }
    function  GetLocalExportName(AIndex: Int32): string;
    function  GetLocalExportAsName(AIndex: Int32): string;
    function  GetIndirectExportFrom(AIndex: Int32): string;
    function  GetStarExportFrom(AIndex: Int32): string;

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    property Declaration: TFloriaJSStmtNode read FDeclaration;
    property Expression: TFloriaJSExprNode read FExpression;
    property IsDefault: Boolean read FIsDefault write FIsDefault;
  end;

  { Program / Script Root: Collection of top-level statements }
  TFloriaJSProgram = class(TFloriaJSASTNode)
  private
    FStatements: TList<TFloriaJSStmtNode>;
  public
    constructor Create(ALine, ACol: Int32);
    destructor Destroy(); override;

    procedure AddStatement(AStmt: TFloriaJSStmtNode);
    function  GetStatementCount(): Int32;
    function  GetStatement(AIndex: Int32): TFloriaJSStmtNode;

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    property Statements: TList<TFloriaJSStmtNode> read FStatements;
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
    Line: Int32;
    Column: Int32;
  end;

  // Declarative Component: Rectangle { width: 100; ... }
  TFloriaFTMLComponent = class(TFloriaJSASTNode)
  private
    FComponentType: string;
    FId: string;
    FProperties: array of TFloriaFTMLProperty;
    FPropCount: Int32;
    FSignals: array of TFloriaFTMLSignal;
    FSignalCount: Int32;
    FSignalDecls: array of TFloriaFTMLSignalDecl;
    FSignalDeclCount: Int32;
    FFunctions: TList<TFloriaJSFunctionDecl>;
    FChildren: TList<TFloriaFTMLComponent>;
    FJSImports: TList<TFloriaJSImportDecl>;
    FFTMLImports: array of TFloriaFTMLImportEntry;
    FFTMLImportCount: Int32;
  public
    constructor Create(const AComponentType: string; ALine, ACol: Int32);
    destructor Destroy(); override;

    procedure AddProperty(const AName: string; AExpr: TFloriaJSExprNode);
    procedure AddPropertySpec(const AName, APropType: string; AFlags: TFloriaFTMLPropFlags;
      const AAliasTargetItem, AAliasTargetProp: string; AExpr: TFloriaJSExprNode);
    procedure AddSignal(const ASignalName: string; AHandler: TFloriaJSStmtNode);
    procedure AddSignalDecl(const ASignalName: string; const AParamNames: array of string);
    procedure AddFunction(AFunc: TFloriaJSFunctionDecl);
    procedure AddChild(AChild: TFloriaFTMLComponent);
    procedure AddJSImport(ADecl: TFloriaJSImportDecl);
    procedure AddFTMLImport(const ASpecifier, AAlias: string; ALine: Int32 = 0; ACol: Int32 = 0);

    function  GetPropertyCount(): Int32;
    function  GetPropertyName(AIndex: Int32): string;
    function  GetPropertySpec(AIndex: Int32): TFloriaFTMLProperty;
    function  GetPropertyExpr(AIndex: Int32): TFloriaJSExprNode;
    function  HasPropertyName(const AName: string): Boolean;

    function  GetSignalCount(): Int32;
    function  GetSignalName(AIndex: Int32): string;
    function  GetSignalHandler(AIndex: Int32): TFloriaJSStmtNode;
    function  GetSignalDeclCount(): Int32;
    function  GetSignalDecl(AIndex: Int32): TFloriaFTMLSignalDecl;

    function  GetFunctionCount(): Int32;
    function  GetFunction(AIndex: Int32): TFloriaJSFunctionDecl;

    function  GetChildCount(): Int32;
    function  GetChild(AIndex: Int32): TFloriaFTMLComponent;

    function  GetJSImportCount(): Int32;
    function  GetJSImport(AIndex: Int32): TFloriaJSImportDecl;
    function  GetFTMLImportCount(): Int32;
    function  GetFTMLImport(AIndex: Int32): TFloriaFTMLImportEntry;

    procedure Accept(AVisitor: IFloriaJSASTVisitor); override;

    property ComponentType: string read FComponentType write FComponentType;
    property Id: string read FId write FId;
  end;

  { ────────────────────────────────────────────────────────────────────────── }
  { Visitor Interface                                                          }
  { ────────────────────────────────────────────────────────────────────────── }

  IFloriaJSASTVisitor = interface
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

constructor TFloriaJSASTNode.Create(ALine, AColumn: Int32);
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
end;

{ TFloriaJSLiteralExpr }

constructor TFloriaJSLiteralExpr.CreateBigInt(const ADigits: string; ALine, ACol: Int32);
begin
  inherited Create(ALine, ACol);
  FValueType := fjstBigInt;
  FStringVal := ADigits;
  FNumberVal := 0;
  FBoolVal := ADigits <> '0';
end;

constructor TFloriaJSLiteralExpr.CreateNumber(ANum: Float64; ALine, ACol: Int32);
begin
  inherited Create(ALine, ACol);
  FValueType := fjstNumber;
  FNumberVal := ANum;
  FStringVal := '';
  FBoolVal := False;
end;

constructor TFloriaJSLiteralExpr.CreateString(const AStr: string; ALine, ACol: Int32);
begin
  inherited Create(ALine, ACol);
  FValueType := fjstString;
  FStringVal := AStr;
  FNumberVal := 0.0;
  FBoolVal := False;
end;

constructor TFloriaJSLiteralExpr.CreateBoolean(ABool: Boolean; ALine, ACol: Int32);
begin
  inherited Create(ALine, ACol);
  FValueType := fjstBoolean;
  FBoolVal := ABool;
  FNumberVal := 0.0;
  FStringVal := '';
end;

constructor TFloriaJSLiteralExpr.CreateNull(ALine, ACol: Int32);
begin
  inherited Create(ALine, ACol);
  FValueType := fjstNull;
  FStringVal := '';
  FNumberVal := 0.0;
  FBoolVal := False;
end;

constructor TFloriaJSLiteralExpr.CreateUndefined(ALine, ACol: Int32);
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

constructor TFloriaJSIdentifierExpr.Create(const AName: string; ALine, ACol: Int32);
begin
  inherited Create(ALine, ACol);
  FName := AName;
end;

procedure TFloriaJSIdentifierExpr.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitIdentifier(Self);
end;

{ TFloriaJSUnaryExpr }

constructor TFloriaJSUnaryExpr.Create(AOp: TFloriaJSTokenKind; AOperand: TFloriaJSExprNode; AIsPrefix: Boolean; ALine, ACol: Int32);
begin
  inherited Create(ALine, ACol);
  FOperator := AOp;
  FOperand := AOperand;
  FIsPrefix := AIsPrefix;
end;

destructor TFloriaJSUnaryExpr.Destroy();
begin
  FOperand := nil;
  inherited Destroy();
end;

procedure TFloriaJSUnaryExpr.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitUnary(Self);
end;

{ TFloriaJSBinaryExpr }

constructor TFloriaJSBinaryExpr.Create(ALeft: TFloriaJSExprNode; AOp: TFloriaJSTokenKind; ARight: TFloriaJSExprNode; ALine, ACol: Int32);
begin
  inherited Create(ALine, ACol);
  FLeft := ALeft;
  FOperator := AOp;
  FRight := ARight;
end;

destructor TFloriaJSBinaryExpr.Destroy();
begin
  FLeft := nil;
  FRight := nil;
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

constructor TFloriaJSConditionalExpr.Create(ACond, AConsequent, AAlternate: TFloriaJSExprNode; ALine, ACol: Int32);
begin
  inherited Create(ALine, ACol);
  FCondition := ACond;
  FConsequent := AConsequent;
  FAlternate := AAlternate;
end;

destructor TFloriaJSConditionalExpr.Destroy();
begin
  FCondition := nil;
  FConsequent := nil;
  FAlternate := nil;
  inherited Destroy();
end;

procedure TFloriaJSConditionalExpr.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitConditional(Self);
end;

{ TFloriaJSAssignExpr }

constructor TFloriaJSAssignExpr.Create(ATarget: TFloriaJSExprNode; AOp: TFloriaJSTokenKind; AValue: TFloriaJSExprNode; ALine, ACol: Int32);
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

constructor TFloriaJSMemberExpr.CreateNamed(ATarget: TFloriaJSExprNode; const APropName: string; ALine, ACol: Int32; AIsOptional: Boolean);
begin
  inherited Create(ALine, ACol);
  FTarget := ATarget;
  FPropertyName := APropName;
  FIsPrivate := False;
  FPropertyExpr := nil;
  FComputed := False;
  FIsOptional := AIsOptional;
end;

constructor TFloriaJSMemberExpr.CreateComputed(ATarget, APropExpr: TFloriaJSExprNode; ALine, ACol: Int32; AIsOptional: Boolean);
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
  FTarget := nil;
  FPropertyExpr := nil;
  inherited Destroy();
end;

procedure TFloriaJSMemberExpr.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitMember(Self);
end;

{ TFloriaJSCallExpr }

constructor TFloriaJSCallExpr.Create(ACallee: TFloriaJSExprNode; ALine, ACol: Int32; AIsNew: Boolean; AIsOptional: Boolean);
begin
  inherited Create(ALine, ACol);
  FCallee := ACallee;
  FArguments := TList<TFloriaJSExprNode>.Create();
  FIsNew := AIsNew;
  FIsOptional := AIsOptional;
end;

destructor TFloriaJSCallExpr.Destroy();
begin
  FCallee := nil;
  FArguments := nil;
  inherited Destroy();
end;

procedure TFloriaJSCallExpr.AddArgument(AArg: TFloriaJSExprNode);
begin
  if (AArg <> nil) and (FArguments <> nil) then
    FArguments.Add(AArg);
end;

function TFloriaJSCallExpr.GetArgumentCount(): Int32;
begin
  if FArguments <> nil then
    Result := FArguments.Count
  else
    Result := 0;
end;

function TFloriaJSCallExpr.GetArgument(AIndex: Int32): TFloriaJSExprNode;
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

constructor TFloriaJSArrayExpr.Create(ALine, ACol: Int32);
begin
  inherited Create(ALine, ACol);
  FElements := TList<TFloriaJSExprNode>.Create();
end;

destructor TFloriaJSArrayExpr.Destroy();
begin
  FElements := nil;
  inherited Destroy();
end;

procedure TFloriaJSArrayExpr.AddElement(AElem: TFloriaJSExprNode);
begin
  if FElements <> nil then
    FElements.Add(AElem);
end;

function TFloriaJSArrayExpr.GetElementCount(): Int32;
begin
  if FElements <> nil then
    Result := FElements.Count
  else
    Result := 0;
end;

function TFloriaJSArrayExpr.GetElement(AIndex: Int32): TFloriaJSExprNode;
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

constructor TFloriaJSSpreadExpr.Create(AExpr: TFloriaJSExprNode; ALine, ACol: Int32);
begin
  inherited Create(ALine, ACol);
  FExpression := AExpr;
end;

destructor TFloriaJSSpreadExpr.Destroy();
begin
  if FExpression <> nil then
    FExpression := nil;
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

constructor TFloriaJSGroupExpr.Create(AExpr: TFloriaJSExprNode; ALine, ACol: Int32);
begin
  inherited Create(ALine, ACol);
  FExpression := AExpr;
end;

destructor TFloriaJSGroupExpr.Destroy();
begin
  if FExpression <> nil then
    FExpression := nil;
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

constructor TFloriaJSObjectExpr.Create(ALine, ACol: Int32);
begin
  inherited Create(ALine, ACol);
  FCount := 0;
  SetLength(FProperties, 0);
end;

destructor TFloriaJSObjectExpr.Destroy();
var
  i: Int32;
begin
  for i := 0 to FCount - 1 do
  begin
    if FProperties[i].Value <> nil then
      FProperties[i].Value := nil;
    if FProperties[i].KeyExpr <> nil then
      FProperties[i].KeyExpr := nil;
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

function TFloriaJSObjectExpr.GetPropertyCount(): Int32;
begin
  Result := FCount;
end;

function TFloriaJSObjectExpr.GetPropertyKey(AIndex: Int32): string;
begin
  if (AIndex >= 0) and (AIndex < FCount) then
    Result := FProperties[AIndex].Key
  else
    Result := '';
end;

function TFloriaJSObjectExpr.GetPropertyValue(AIndex: Int32): TFloriaJSExprNode;
begin
  if (AIndex >= 0) and (AIndex < FCount) then
    Result := FProperties[AIndex].Value
  else
    Result := nil;
end;

function TFloriaJSObjectExpr.GetPropertyKeyExpr(AIndex: Int32): TFloriaJSExprNode;
begin
  if (AIndex >= 0) and (AIndex < FCount) then
    Result := FProperties[AIndex].KeyExpr
  else
    Result := nil;
end;

function TFloriaJSObjectExpr.GetPropertyKind(AIndex: Int32): TFloriaJSPropertyKind;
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

constructor TFloriaJSFunctionExpr.Create(const AName: string; AIsArrow: Boolean; ALine, ACol: Int32; AIsAsync: Boolean);
begin
  inherited Create(ALine, ACol);
  FName := AName;
  FIsArrow := AIsArrow;
  FIsAsync := AIsAsync;
  FIsGenerator := False;
  FParameters := TStringList.Create();
  FParamDefaults := TList<TFloriaJSExprNode>.Create();
  FBody := nil;
end;

destructor TFloriaJSFunctionExpr.Destroy();
begin
  FParameters := nil;
  FParamDefaults := nil;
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
  begin
    FParamDefaults.Add(ADefaultExpr);
    FParameters.AddObject(AParamName, ADefaultExpr);
  end;
end;

procedure TFloriaJSFunctionExpr.AddDestructParameter(APattern: TFloriaJSExprNode; ADefaultExpr: TFloriaJSExprNode = nil);
var
  node: TFloriaJSExprNode;
begin
  if FParameters <> nil then
  begin
    if ADefaultExpr <> nil then
      node := TFloriaJSAssignExpr.Create(APattern, tkAssign, ADefaultExpr, APattern.Line, APattern.Column)
    else
      node := APattern;
    FParamDefaults.Add(node);
    FParameters.AddObject('', node);
  end;
end;

procedure TFloriaJSFunctionExpr.SetBody(ABody: TFloriaJSStmtNode);
begin
  if FBody <> nil then
  begin
    FBody.Release();
    FBody := nil;
  end;
  FBody := ABody;
end;

procedure TFloriaJSFunctionExpr.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitFunctionExpr(Self);
end;

{ TFloriaJSExprStmt }

constructor TFloriaJSExprStmt.Create(AExpr: TFloriaJSExprNode; ALine, ACol: Int32);
begin
  inherited Create(ALine, ACol);
  FExpression := AExpr;
end;

destructor TFloriaJSExprStmt.Destroy();
begin
  FExpression := nil;
  inherited Destroy();
end;

procedure TFloriaJSExprStmt.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitExprStmt(Self);
end;

{ TFloriaJSVarStmt }

constructor TFloriaJSVarStmt.Create(AKind: TFloriaJSTokenKind; ALine, ACol: Int32);
begin
  inherited Create(ALine, ACol);
  FKind := AKind;
  FCount := 0;
  SetLength(FDeclarators, 0);
end;

destructor TFloriaJSVarStmt.Destroy();
var
  i: Int32;
begin
  for i := 0 to FCount - 1 do
  begin
    if FDeclarators[i].Pattern <> nil then
      FDeclarators[i].Pattern := nil;
    if FDeclarators[i].Initializer <> nil then
      FDeclarators[i].Initializer := nil;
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

function TFloriaJSVarStmt.GetDeclaratorCount(): Int32;
begin
  Result := FCount;
end;

function TFloriaJSVarStmt.GetDeclaratorName(AIndex: Int32): string;
begin
  if (AIndex >= 0) and (AIndex < FCount) then
    Result := FDeclarators[AIndex].Name
  else
    Result := '';
end;

function TFloriaJSVarStmt.GetDeclaratorPattern(AIndex: Int32): TFloriaJSExprNode;
begin
  if (AIndex >= 0) and (AIndex < FCount) then
    Result := FDeclarators[AIndex].Pattern
  else
    Result := nil;
end;

function TFloriaJSVarStmt.GetDeclaratorInit(AIndex: Int32): TFloriaJSExprNode;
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

constructor TFloriaJSBlockStmt.Create(ALine, ACol: Int32);
begin
  inherited Create(ALine, ACol);
  FStatements := TList<TFloriaJSStmtNode>.Create();
end;

destructor TFloriaJSBlockStmt.Destroy();
begin
  FStatements := nil;
  inherited Destroy();
end;

procedure TFloriaJSBlockStmt.AddStatement(AStmt: TFloriaJSStmtNode);
begin
  if (AStmt <> nil) and (FStatements <> nil) then
    FStatements.Add(AStmt);
end;

function TFloriaJSBlockStmt.GetStatementCount(): Int32;
begin
  if FStatements <> nil then
    Result := FStatements.Count
  else
    Result := 0;
end;

function TFloriaJSBlockStmt.GetStatement(AIndex: Int32): TFloriaJSStmtNode;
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

constructor TFloriaJSIfStmt.Create(ACond: TFloriaJSExprNode; AConsequent: TFloriaJSStmtNode; AAlternate: TFloriaJSStmtNode; ALine, ACol: Int32);
begin
  inherited Create(ALine, ACol);
  FCondition := ACond;
  FConsequent := AConsequent;
  FAlternate := AAlternate;
end;

destructor TFloriaJSIfStmt.Destroy();
begin
  FCondition := nil;
  FConsequent := nil;
  FAlternate := nil;
  inherited Destroy();
end;

procedure TFloriaJSIfStmt.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitIfStmt(Self);
end;

{ TFloriaJSReturnStmt }

constructor TFloriaJSReturnStmt.Create(AArg: TFloriaJSExprNode; ALine, ACol: Int32);
begin
  inherited Create(ALine, ACol);
  FArgument := AArg;
end;

destructor TFloriaJSReturnStmt.Destroy();
begin
  FArgument := nil;
  inherited Destroy();
end;

procedure TFloriaJSReturnStmt.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitReturnStmt(Self);
end;

{ TFloriaJSWhileStmt }

constructor TFloriaJSWhileStmt.Create(ACond: TFloriaJSExprNode; ABody: TFloriaJSStmtNode; AIsDoWhile: Boolean; ALine, ACol: Int32);
begin
  inherited Create(ALine, ACol);
  FCondition := ACond;
  FBody := ABody;
  FIsDoWhile := AIsDoWhile;
end;

destructor TFloriaJSWhileStmt.Destroy();
begin
  FCondition := nil;
  FBody := nil;
  inherited Destroy();
end;

procedure TFloriaJSWhileStmt.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitWhileStmt(Self);
end;

{ TFloriaJSForStmt }

constructor TFloriaJSForStmt.Create(AInit: TFloriaJSASTNode; ATest, AUpdate: TFloriaJSExprNode; ABody: TFloriaJSStmtNode; ALine, ACol: Int32);
begin
  inherited Create(ALine, ACol);
  FInit := AInit;
  FTest := ATest;
  FUpdate := AUpdate;
  FBody := ABody;
end;

destructor TFloriaJSForStmt.Destroy();
begin
  FInit := nil;
  FTest := nil;
  FUpdate := nil;
  FBody := nil;
  inherited Destroy();
end;

procedure TFloriaJSForStmt.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitForStmt(Self);
end;

{ TFloriaJSForInOfStmt }

constructor TFloriaJSForInOfStmt.Create(AVarKind: TFloriaJSTokenKind; const AVarName: string; AIsOf: Boolean; AIterable: TFloriaJSExprNode; ABody: TFloriaJSStmtNode; ALine, ACol: Int32);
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
  FIterable := nil;
  FBody := nil;
  FPattern := nil;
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
  FBody := TList<TFloriaJSStmtNode>.Create();
end;

destructor TFloriaJSSwitchCase.Destroy();
begin
  FBody := nil;
  FTest := nil;
  inherited Destroy();
end;

procedure TFloriaJSSwitchCase.AddStatement(AStmt: TFloriaJSStmtNode);
begin
  if (AStmt <> nil) and (FBody <> nil) then
    FBody.Add(AStmt);
end;

function TFloriaJSSwitchCase.GetStatementCount(): Int32;
begin
  if FBody <> nil then
    Result := FBody.Count
  else
    Result := 0;
end;

function TFloriaJSSwitchCase.GetStatement(AIndex: Int32): TFloriaJSStmtNode;
begin
  if (FBody <> nil) and (AIndex >= 0) and (AIndex < FBody.Count) then
    Result := TFloriaJSStmtNode(FBody[AIndex])
  else
    Result := nil;
end;

{ TFloriaJSSwitchStmt }

constructor TFloriaJSSwitchStmt.Create(ADiscriminant: TFloriaJSExprNode; ALine, ACol: Int32);
begin
  inherited Create(ALine, ACol);
  FDiscriminant := ADiscriminant;
  FCases := TList<TFloriaJSSwitchCase>.Create();
end;

destructor TFloriaJSSwitchStmt.Destroy();
begin
  FCases := nil;
  FDiscriminant := nil;
  inherited Destroy();
end;

procedure TFloriaJSSwitchStmt.AddCase(ACase: TFloriaJSSwitchCase);
begin
  if (ACase <> nil) and (FCases <> nil) then
    FCases.Add(ACase);
end;

function TFloriaJSSwitchStmt.GetCaseCount(): Int32;
begin
  if FCases <> nil then
    Result := FCases.Count
  else
    Result := 0;
end;

function TFloriaJSSwitchStmt.GetCase(AIndex: Int32): TFloriaJSSwitchCase;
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

constructor TFloriaJSTryStmt.Create(ALine, ACol: Int32);
begin
  inherited Create(ALine, ACol);
  FBlock := nil;
  FCatchParam := '';
  FCatchBlock := nil;
  FFinallyBlock := nil;
end;

destructor TFloriaJSTryStmt.Destroy();
begin
  FBlock := nil;
  FCatchBlock := nil;
  FFinallyBlock := nil;
  inherited Destroy();
end;

procedure TFloriaJSTryStmt.SetBlock(ABlock: TFloriaJSBlockStmt);
begin
  FBlock := nil;
  FBlock := ABlock;
end;

procedure TFloriaJSTryStmt.SetCatch(const AParam: string; ABlock: TFloriaJSBlockStmt);
begin
  FCatchBlock := nil;
  FCatchParam := AParam;
  FCatchBlock := ABlock;
end;

procedure TFloriaJSTryStmt.SetFinally(ABlock: TFloriaJSBlockStmt);
begin
  FFinallyBlock := nil;
  FFinallyBlock := ABlock;
end;

procedure TFloriaJSTryStmt.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitTryStmt(Self);
end;

{ TFloriaJSThrowStmt }

constructor TFloriaJSThrowStmt.Create(AExpr: TFloriaJSExprNode; ALine, ACol: Int32);
begin
  inherited Create(ALine, ACol);
  FExpression := AExpr;
end;

destructor TFloriaJSThrowStmt.Destroy();
begin
  FExpression := nil;
  inherited Destroy();
end;

procedure TFloriaJSThrowStmt.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitThrowStmt(Self);
end;



{ TFloriaJSTaggedTemplateExpr }

constructor TFloriaJSTaggedTemplateExpr.Create(ATag: TFloriaJSExprNode;
  ALine, ACol: Int32);
begin
  inherited Create(ALine, ACol);
  FTag := ATag;
  FCooked := TStringList.Create();
  FRaw := TStringList.Create();
  FExprs := TList<TFloriaJSExprNode>.Create();
end;

destructor TFloriaJSTaggedTemplateExpr.Destroy();
begin
  FTag := nil;
  FCooked := nil;
  FRaw := nil;
  FExprs := nil;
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

function TFloriaJSTaggedTemplateExpr.GetExpressionCount(): Int32;
begin
  Result := FExprs.Count;
end;

function TFloriaJSTaggedTemplateExpr.GetExpression(AIndex: Int32): TFloriaJSExprNode;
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
  AFunc: TFloriaJSFunctionExpr; ALine, ACol: Int32);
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
  FFunction := nil;
  FNameExpr := nil;
  FInitializer := nil;
  inherited Destroy();
end;

{ TFloriaJSClassNode }

constructor TFloriaJSClassNode.Create(const AName: string;
  ASuperClass: TFloriaJSExprNode; ALine, ACol: Int32);
begin
  inherited Create(ALine, ACol);
  FName := AName;
  FSuperClass := ASuperClass;
  FMembers := TList<TFloriaJSClassMember>.Create();
  FIsDeclaration := False;
end;

destructor TFloriaJSClassNode.Destroy();
begin
  FMembers := nil;
  FSuperClass := nil;
  inherited Destroy();
end;

procedure TFloriaJSClassNode.AddMember(AMember: TFloriaJSClassMember);
begin
  FMembers.Add(AMember);
end;

function TFloriaJSClassNode.GetMemberCount(): Int32;
begin
  Result := FMembers.Count;
end;

function TFloriaJSClassNode.GetMember(AIndex: Int32): TFloriaJSClassMember;
begin
  Result := TFloriaJSClassMember(FMembers[AIndex]);
end;

procedure TFloriaJSClassNode.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitClass(Self);
end;

{ TFloriaJSDebuggerStmt }

constructor TFloriaJSWithStmt.Create(AObjectExpr: TFloriaJSExprNode;
  ABody: TFloriaJSStmtNode; ALine, ACol: Int32);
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

constructor TFloriaJSDebuggerStmt.Create(ALine, ACol: Int32);
begin
  inherited Create(ALine, ACol);
end;

procedure TFloriaJSDebuggerStmt.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  AVisitor.VisitDebuggerStmt(Self);
end;

{ TFloriaJSBreakStmt }

constructor TFloriaJSBreakStmt.Create(ALine, ACol: Int32; const ALabel: string = '');
begin
  inherited Create(ALine, ACol);
  FLabel := ALabel;
end;

procedure TFloriaJSBreakStmt.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitBreakStmt(Self);
end;

{ TFloriaJSContinueStmt }

constructor TFloriaJSContinueStmt.Create(ALine, ACol: Int32; const ALabel: string = '');
begin
  inherited Create(ALine, ACol);
  FLabel := ALabel;
end;

procedure TFloriaJSContinueStmt.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitContinueStmt(Self);
end;

{ TFloriaJSLabeledStmt }

constructor TFloriaJSLabeledStmt.Create(const ALabel: string; ABody: TFloriaJSStmtNode; ALine, ACol: Int32);
begin
  inherited Create(ALine, ACol);
  FLabel := ALabel;
  FBody := ABody;
end;

destructor TFloriaJSLabeledStmt.Destroy();
begin
  FBody := nil;
  inherited Destroy();
end;

procedure TFloriaJSLabeledStmt.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitLabeledStmt(Self);
end;

{ TFloriaJSFunctionDecl }

constructor TFloriaJSFunctionDecl.Create(const AName: string; ALine, ACol: Int32; AIsAsync: Boolean);
begin
  inherited Create(ALine, ACol);
  FName := AName;
  FIsAsync := AIsAsync;
  FIsGenerator := False;
  FParameters := TStringList.Create();
  FParamDefaults := TList<TFloriaJSExprNode>.Create();
  FBody := nil;
end;

destructor TFloriaJSFunctionDecl.Destroy();
begin
  FParameters := nil;
  FParamDefaults := nil;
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
  begin
    FParamDefaults.Add(ADefaultExpr);
    FParameters.AddObject(AParamName, ADefaultExpr);
  end;
end;

procedure TFloriaJSFunctionDecl.AddDestructParameter(APattern: TFloriaJSExprNode; ADefaultExpr: TFloriaJSExprNode = nil);
var
  node: TFloriaJSExprNode;
begin
  if FParameters <> nil then
  begin
    if ADefaultExpr <> nil then
      node := TFloriaJSAssignExpr.Create(APattern, tkAssign, ADefaultExpr, APattern.Line, APattern.Column)
    else
      node := APattern;
    FParamDefaults.Add(node);
    FParameters.AddObject('', node);
  end;
end;

procedure TFloriaJSFunctionDecl.SetBody(ABody: TFloriaJSBlockStmt);
begin
  if FBody <> nil then
  begin
    FBody.Release();
    FBody := nil;
  end;
  FBody := ABody;
end;

procedure TFloriaJSFunctionDecl.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitFunctionDecl(Self);
end;

{ TFloriaJSImportDecl }

constructor TFloriaJSImportDecl.Create(const AModuleSpecifier: string; ALine, ACol: Int32);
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
  FAttributeKeys := nil;
  SetLength(FEntries, 0);
  inherited Destroy();
end;

procedure TFloriaJSImportDecl.AddAttributeKey(const AKey: string);
begin
  if (FAttributeKeys <> nil) and (AKey <> '') and
     (FAttributeKeys.IndexOf(AKey) < 0) then
    FAttributeKeys.Add(AKey);
end;

function TFloriaJSImportDecl.GetAttributeKeyCount(): Int32;
begin
  if FAttributeKeys <> nil then
    Result := FAttributeKeys.Count
  else
    Result := 0;
end;

function TFloriaJSImportDecl.GetAttributeKey(AIndex: Int32): string;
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

function TFloriaJSImportDecl.GetEntryCount(): Int32;
begin
  Result := FCount;
end;

function TFloriaJSImportDecl.GetEntryImportName(AIndex: Int32): string;
begin
  if (AIndex >= 0) and (AIndex < FCount) then
    Result := FEntries[AIndex].ImportName
  else
    Result := '';
end;

function TFloriaJSImportDecl.GetEntryLocalName(AIndex: Int32): string;
begin
  if (AIndex >= 0) and (AIndex < FCount) then
    Result := FEntries[AIndex].LocalName
  else
    Result := '';
end;

function TFloriaJSImportDecl.GetEntryKind(AIndex: Int32): TFloriaJSImportKind;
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

constructor TFloriaJSExportDecl.Create(ALine, ACol: Int32);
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
  FDeclaration := nil;
  FExpression := nil;
  SetLength(FLocalExports, 0);
  SetLength(FIndirectExports, 0);
  SetLength(FStarExports, 0);
  inherited Destroy();
end;

procedure TFloriaJSExportDecl.SetDeclaration(ADecl: TFloriaJSStmtNode);
begin
  FDeclaration := nil;
  FDeclaration := ADecl;
end;

procedure TFloriaJSExportDecl.SetExpression(AExpr: TFloriaJSExprNode);
begin
  FExpression := nil;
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

function TFloriaJSExportDecl.GetLocalExportCount(): Int32;
begin
  Result := FLocalCount;
end;

function TFloriaJSExportDecl.GetLocalExportLocalName(AIndex: Int32): string;
begin
  if (AIndex >= 0) and (AIndex < FLocalCount) then
    Result := FLocalExports[AIndex].LocalName
  else
    Result := '';
end;

function TFloriaJSExportDecl.GetLocalExportExportName(AIndex: Int32): string;
begin
  if (AIndex >= 0) and (AIndex < FLocalCount) then
    Result := FLocalExports[AIndex].ExportName
  else
    Result := '';
end;

function TFloriaJSExportDecl.GetIndirectExportCount(): Int32;
begin
  Result := FIndirectCount;
end;

function TFloriaJSExportDecl.GetIndirectExportExportName(AIndex: Int32): string;
begin
  if (AIndex >= 0) and (AIndex < FIndirectCount) then
    Result := FIndirectExports[AIndex].ExportName
  else
    Result := '';
end;

function TFloriaJSExportDecl.GetIndirectExportImportName(AIndex: Int32): string;
begin
  if (AIndex >= 0) and (AIndex < FIndirectCount) then
    Result := FIndirectExports[AIndex].ImportName
  else
    Result := '';
end;

function TFloriaJSExportDecl.GetIndirectExportModuleSpecifier(AIndex: Int32): string;
begin
  if (AIndex >= 0) and (AIndex < FIndirectCount) then
    Result := FIndirectExports[AIndex].ModuleSpecifier
  else
    Result := '';
end;

function TFloriaJSExportDecl.GetStarExportCount(): Int32;
begin
  Result := FStarCount;
end;

function TFloriaJSExportDecl.GetStarExportModuleSpecifier(AIndex: Int32): string;
begin
  if (AIndex >= 0) and (AIndex < FStarCount) then
    Result := FStarExports[AIndex].ModuleSpecifier
  else
    Result := '';
end;

function TFloriaJSExportDecl.GetStarExportName(AIndex: Int32): string;
begin
  if (AIndex >= 0) and (AIndex < FStarCount) then
    Result := FStarExports[AIndex].StarName
  else
    Result := '';
end;

function TFloriaJSExportDecl.GetLocalExportName(AIndex: Int32): string;
begin
  Result := GetLocalExportLocalName(AIndex);
end;

function TFloriaJSExportDecl.GetLocalExportAsName(AIndex: Int32): string;
begin
  Result := GetLocalExportExportName(AIndex);
end;

function TFloriaJSExportDecl.GetIndirectExportFrom(AIndex: Int32): string;
begin
  Result := GetIndirectExportModuleSpecifier(AIndex);
end;

function TFloriaJSExportDecl.GetStarExportFrom(AIndex: Int32): string;
begin
  Result := GetStarExportModuleSpecifier(AIndex);
end;

procedure TFloriaJSExportDecl.Accept(AVisitor: IFloriaJSASTVisitor);
begin
  if AVisitor <> nil then AVisitor.VisitExportDecl(Self);
end;

{ TFloriaJSProgram }

constructor TFloriaJSProgram.Create(ALine, ACol: Int32);
begin
  inherited Create(ALine, ACol);
  FStatements := TList<TFloriaJSStmtNode>.Create();
end;

destructor TFloriaJSProgram.Destroy();
begin
  FStatements := nil;
  inherited Destroy();
end;

procedure TFloriaJSProgram.AddStatement(AStmt: TFloriaJSStmtNode);
begin
  if (AStmt <> nil) and (FStatements <> nil) then
    FStatements.Add(AStmt);
end;

function TFloriaJSProgram.GetStatementCount(): Int32;
begin
  if FStatements <> nil then
    Result := FStatements.Count
  else
    Result := 0;
end;

function TFloriaJSProgram.GetStatement(AIndex: Int32): TFloriaJSStmtNode;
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

constructor TFloriaFTMLComponent.Create(const AComponentType: string; ALine, ACol: Int32);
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
  FFunctions := TList<TFloriaJSFunctionDecl>.Create();
  FChildren := TList<TFloriaFTMLComponent>.Create();
  FJSImports := TList<TFloriaJSImportDecl>.Create();
  FFTMLImportCount := 0;
  SetLength(FFTMLImports, 0);
end;

destructor TFloriaFTMLComponent.Destroy();
begin
  SetLength(FProperties, 0);
  SetLength(FSignals, 0);
  SetLength(FSignalDecls, 0);
  FFunctions := nil;
  FChildren := nil;
  FJSImports := nil;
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
  k: Int32;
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
  ALine: Int32; ACol: Int32);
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
  i: Int32;
begin
  for i := 0 to FPropCount - 1 do
  begin
    if FProperties[i].Name = AName then
      Exit(True);
  end;
  Result := False;
end;

function TFloriaFTMLComponent.GetJSImportCount(): Int32;
begin
  if FJSImports <> nil then
    Result := FJSImports.Count
  else
    Result := 0;
end;

function TFloriaFTMLComponent.GetJSImport(AIndex: Int32): TFloriaJSImportDecl;
begin
  if (FJSImports <> nil) and (AIndex >= 0) and (AIndex < FJSImports.Count) then
    Result := TFloriaJSImportDecl(FJSImports[AIndex])
  else
    Result := nil;
end;

function TFloriaFTMLComponent.GetFTMLImportCount(): Int32;
begin
  Result := FFTMLImportCount;
end;

function TFloriaFTMLComponent.GetFTMLImport(AIndex: Int32): TFloriaFTMLImportEntry;
begin
  if (AIndex >= 0) and (AIndex < FFTMLImportCount) then
    Result := FFTMLImports[AIndex]
  else
  begin
    Result.Specifier := '';
    Result.Alias := '';
    Result.Line := 0;
    Result.Column := 0;
  end;
end;

function TFloriaFTMLComponent.GetPropertyCount(): Int32;
begin
  Result := FPropCount;
end;

function TFloriaFTMLComponent.GetPropertyName(AIndex: Int32): string;
begin
  if (AIndex >= 0) and (AIndex < FPropCount) then
    Result := FProperties[AIndex].Name
  else
    Result := '';
end;

function TFloriaFTMLComponent.GetPropertySpec(AIndex: Int32): TFloriaFTMLProperty;
begin
  if (AIndex >= 0) and (AIndex < FPropCount) then
    Result := FProperties[AIndex]
  else
  begin
    Result.Name := '';
    Result.PropType := '';
    Result.Flags := [];
    Result.AliasTargetItem := '';
    Result.AliasTargetProp := '';
    Result.Expression := nil;
  end;
end;

function TFloriaFTMLComponent.GetPropertyExpr(AIndex: Int32): TFloriaJSExprNode;
begin
  if (AIndex >= 0) and (AIndex < FPropCount) then
    Result := FProperties[AIndex].Expression
  else
    Result := nil;
end;

function TFloriaFTMLComponent.GetSignalCount(): Int32;
begin
  Result := FSignalCount;
end;

function TFloriaFTMLComponent.GetSignalName(AIndex: Int32): string;
begin
  if (AIndex >= 0) and (AIndex < FSignalCount) then
    Result := FSignals[AIndex].SignalName
  else
    Result := '';
end;

function TFloriaFTMLComponent.GetSignalHandler(AIndex: Int32): TFloriaJSStmtNode;
begin
  if (AIndex >= 0) and (AIndex < FSignalCount) then
    Result := FSignals[AIndex].Handler
  else
    Result := nil;
end;

function TFloriaFTMLComponent.GetSignalDeclCount(): Int32;
begin
  Result := FSignalDeclCount;
end;

function TFloriaFTMLComponent.GetSignalDecl(AIndex: Int32): TFloriaFTMLSignalDecl;
begin
  if (AIndex >= 0) and (AIndex < FSignalDeclCount) then
    Result := FSignalDecls[AIndex]
  else
  begin
    Result.SignalName := '';
    SetLength(Result.ParamNames, 0);
  end;
end;

function TFloriaFTMLComponent.GetChildCount(): Int32;
begin
  if FChildren <> nil then
    Result := FChildren.Count
  else
    Result := 0;
end;

function TFloriaFTMLComponent.GetChild(AIndex: Int32): TFloriaFTMLComponent;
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

function TFloriaFTMLComponent.GetFunctionCount(): Int32;
begin
  if FFunctions <> nil then
    Result := FFunctions.Count
  else
    Result := 0;
end;

function TFloriaFTMLComponent.GetFunction(AIndex: Int32): TFloriaJSFunctionDecl;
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

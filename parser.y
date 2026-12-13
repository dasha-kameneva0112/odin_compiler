%code requires {
#include "ast.h"          // положить в заголовочный файл parser.tab.h
}

%{
#include <cstdio>
#include <cstdlib>
#include <iostream>
#include <string>
#include <vector>
#include "ast.h"

using namespace std;

int yylex(void);
void yyerror(const char *s);

// --------  Прототипы вспомогательных функций  -----------
static int nl_enter(void);      // связь с лексером: переводы строк внутри скобок
static void nl_leave(int old);
static  string str(char *s);    /* char* от лексера ->  string (память освобождается) */
template <class T> static  vector<T> take( vector<T> *p);   // забрать содержимое списка
template <class T> static  vector<T> *new_list(T x);  // новый список из одного элемента
template <class T> static  vector<T> *add( vector<T> *v, T x); // добавить элемент в список
static bool is_stmt_expr(Expr *e);    // проверка, что выражение может быть оператором
static bool exprs_to_names(ExprList *l, NameList &out); // проверка, что слева от := :: стоят одни имена
static Stmt *compound(const char *op, Expr *l, Expr *r);  // x += y -> AssignStmt
static bool attach_else(StmtList *l, Stmt *els);   // else на новой строке -> к if

// --------  Макросы  -----------
// записываем в узел, где он находится 
#define LOC(n) at((n), yyloc.first_line, yyloc.first_column)

// превращает список выражений слева от := в список имён или останавливает разбор с ошибкой
#define NAMES(var, list)                                                        \
    NameList var;                                                               \
    if (!exprs_to_names((list), var)) {                                         \
        yyerror("identifier expected on the left side of a declaration");       \
        YYERROR;                                                                \
    }
%}

%union {
    long long    int_val;     /* целочисленный литерал   */
    double       float_val;   /* вещественный литерал    */
    char        *str_val;     /* ID, строки, директивы   */
    unsigned int rune_val;    /* символьный (rune) литерал */
    struct {
            double value;
            char unit;
            } imag_val;       /* 3.5i -> {3.5, 'i'} */

    /* узлы синтаксического дерева */
    Expr        *expr;
    ExprList    *exprs;
    Stmt        *stmt;
    StmtList    *stmts;
    BlockStmt   *block;
    IfStmt      *ifs;
    TypeNode    *type;
    BaseType    *base;
    Field       *field;
    std::vector<Field *>      *fields;
    EnumItem    *eitem;
    std::vector<EnumItem *>   *eitems;
    LitElem     *lelem;
    std::vector<LitElem *>    *lelems;
    CaseClause  *cclause;
    std::vector<CaseClause *> *cclauses;
    Decl        *decl;
    std::vector<Decl *>       *decls;
    NameList    *names;
    std::vector<TypeNode *>   *types;
}

%locations
%define parse.error verbose
%start program

%type <expr>     expr expr_opt init_item elem
%type <exprs>    expr_list init_list elem_list elem_list_opt arg_list arg_list_opt
%type <lelem>    lit_elem
%type <lelems>   lit_elem_list lit_elem_list_opt
%type <stmt>     stmt line_stmt brace_stmt simple_stmt simple_stmt_opt else_clause
%type <stmt>     for_brace_stmt for_do_stmt switch_stmt
%type <ifs>      if_head if_stmt
%type <block>    block
%type <stmts>    stmt_list stmts_end_line stmts_end_braced stmt_list_opt
%type <cclause>  case_clause case_body
%type <cclauses> case_list switch_body
%type <type>     type_expr type_core array_type array_lit_type
%type <base>     base_type
%type <field>    param field_decl
%type <fields>   params param_list_opt param_list field_list_opt field_list
%type <eitem>    enum_item
%type <eitems>   enum_body_opt enum_body
%type <names>    id_list proc_group
%type <types>    return_type ret_tuple return_type_list
%type <decl>     top_item import_decl base_decl var_decl const_decl proc_decl
%type <decls>    top_list
%type <str_val>  package_clause
%type <int_val>  lparen lbrace lbrack llit

// Ключевые слова языка
%token AUTO_CAST BREAK CASE CAST
%token CONTINUE DEFER DO DYNAMIC ELSE ENUM FALLTHROUGH USING
%token FOR IF IMPORT IN OR_BREAK OR_CONTINUE
%token OR_ELSE OR_RETURN PACKAGE PROC RETURN STRUCT SWITCH

%token BOOL INT F32 F64 STRING RUNE

%token <int_val>   INT_LIT BOOL_LIT
%token <float_val> FLOAT_LIT
%token <str_val>   ID STRING_LIT RAW_STRING_LIT
%token <imag_val>  IMAGINARY_LIT
%token <rune_val>  RUNE_LIT
%token NIL UNDEFINED      //отсутствия значения;   неопределённое значение

%token OP_ADD_ASSIGN OP_SUB_ASSIGN OP_MUL_ASSIGN OP_DIV_ASSIGN   // +=   -=  *=  /=
%token OP_MOD_ASSIGN OP_MOD2_ASSIGN        // %=   %%=
%token OP_LOG_AND_ASSIGN OP_LOG_OR_ASSIGN       // &&=   ||=
%token OP_LOG_AND OP_LOG_OR            // &&    ||
%token OP_EQ OP_NE OP_LE OP_GE       // ==   !=   <=   >=
%token OP_EXPAND OP_RANGE_INCLUSIVE OP_RANGE_EXCLUSIVE   // expand    ..=    ..<
%token OP_ARROW OP_DECL_TYPED OP_DECL_INFERRED OP_MOD2      // ->    ::    :=     %%

%token LEX_ERROR
%token NL                // перевод строки \n
%token LIT_LBRACE                /* { составного литерала Pair{...} (отличаем от { блока в лексере) */

%right '?' IF OR_ELSE
%left OP_RANGE OP_RANGE_INCLUSIVE OP_RANGE_EXCLUSIVE
%left OP_LOG_OR
%left OP_LOG_AND
%left OP_EQ OP_NE '<' '>' OP_LE OP_GE
%left '+' '-'
%left '*' '/' '%' OP_MOD2
%precedence UNARY
%precedence '(' '[' '.' OR_RETURN OR_BREAK OR_CONTINUE

%%
lparen: '('        { $$ = nl_enter(); }
      ;
lbrace: '{'        { $$ = nl_enter(); }
      ;
lbrack: '['        { $$ = nl_enter(); }
      ;
llit: LIT_LBRACE   { $$ = nl_enter(); }
    ;

// общий разделитель операторов
stmt_terminator: ';'
               | NL
               ;

// один или несколько разделителей подряд
terms: stmt_terminator
     | terms stmt_terminator
     ;

opt_terms: %empty
         | terms
         ;

// перевод строки \n
nl_list: NL
       | nl_list NL
       ;

opt_nl: %empty
      | NL
      ;

nl_list_opt:%empty
           | nl_list
           ;


// Верхний уровень (программа)
//  package main
//  import "core:fmt"
//  main :: proc() { }
program: nl_list_opt package_clause opt_terms                   { root = LOC(new Program(str($2),  vector<Decl *>())); }
       | nl_list_opt package_clause terms top_list opt_terms    { root = LOC(new Program(str($2), take($4))); }
       ;

package_clause: PACKAGE nl_list_opt ID      { $$ = $3; }
              ;

top_list: top_item                          { $$ = new_list<Decl *>($1); }
        | top_list terms top_item           { $$ = add<Decl *>($1, $3); }
        ;

top_item: import_decl                       { $$ = $1; }
        | base_decl                         { $$ = $1; }
        ;

// import fmt "core:fmt"   /    import "core:fmt"
import_decl: IMPORT nl_list_opt STRING_LIT        { $$ = LOC(new ImportDecl("", str($3))); }
           | IMPORT nl_list_opt ID STRING_LIT     { $$ = LOC(new ImportDecl(str($3), str($4))); }
           ;

base_decl: var_decl                         { $$ = $1; }
        | const_decl                        { $$ = $1; }
        | proc_decl                         { $$ = $1; }
        ;

// Процедуры
proc_decl: id_list OP_DECL_TYPED nl_list_opt PROC nl_list_opt params return_type opt_nl block       { $$ = LOC(new ProcDecl(take($1), take($6), take($7), $9)); }
         | id_list OP_DECL_TYPED nl_list_opt PROC lbrace proc_group '}'                             { nl_leave($5); $$ = LOC(new ProcGroupDecl(take($1), take($6))); }
         ;

// Опциональный список параметров
params: lparen param_list_opt ')'   { nl_leave($1); $$ = $2; }
      ;

param_list_opt: nl_list_opt                              { $$ = new  vector<Field *>(); }
              | nl_list_opt param_list ',' nl_list_opt   { $$ = $2; }
              | nl_list_opt param_list nl_list_opt       { $$ = $2; }
              ;

param_list: param                              { $$ = new_list<Field *>($1); }
          | param_list ',' nl_list_opt param   { $$ = add<Field *>($1, $4); }
          ;

param: id_list ':' nl_list_opt type_expr                    { $$ = LOC(new Field(false, take($1), $4)); }
     | USING nl_list_opt id_list ':' nl_list_opt type_expr  { $$ = LOC(new Field(true, take($3), $6)); }
     ;

proc_group: nl_list_opt id_list nl_list_opt        { $$ = $2; }
          | nl_list_opt id_list ',' nl_list_opt    { $$ = $2; }
          ;

// Список имен
id_list: ID                          { $$ = new NameList(); $$->push_back(str($1)); }
       | id_list ',' nl_list_opt ID  { $1->push_back(str($4)); $$ = $1; }
       ;

// Тип возвращаемого значения
return_type: %empty                              { $$ = new  vector<TypeNode *>(); }
           | OP_ARROW nl_list_opt type_expr      { $$ = new_list<TypeNode *>($3); }
           | OP_ARROW nl_list_opt ret_tuple      { $$ = $3; }
           ;

ret_tuple: lparen nl_list_opt return_type_list nl_list_opt ')'       { nl_leave($1); $$ = $3; }
         | lparen nl_list_opt return_type_list ',' nl_list_opt ')'   { nl_leave($1); $$ = $3; }
         ;

return_type_list: type_expr                                { $$ = new_list<TypeNode *>($1); }
                | return_type_list ',' nl_list_opt type_expr   { $$ = add<TypeNode *>($1, $4); }
                ;

// Переменные
//  x: int = 5   x: int   x := 5   x, y := 1, 2   MAX: int : 100  a: [3]int = {1, 2, 3}
var_decl: id_list ':' nl_list_opt type_expr '=' nl_list_opt init_list   { $$ = LOC(new VarDecl(take($1), $4, take($7), false)); }
        | id_list ':' nl_list_opt type_expr                             { $$ = LOC(new VarDecl(take($1), $4, ExprList(), false)); }
        | id_list OP_DECL_INFERRED nl_list_opt expr_list                { $$ = LOC(new VarDecl(take($1), nullptr, take($4), true)); }
        ;

// Константа
const_decl: id_list OP_DECL_TYPED nl_list_opt expr_list                   { $$ = LOC(new ConstDecl(take($1), nullptr, take($4), nullptr)); }
          | id_list OP_DECL_TYPED nl_list_opt type_core                   { $$ = LOC(new ConstDecl(take($1), nullptr, ExprList(), $4)); }
          | id_list ':' nl_list_opt type_expr ':' nl_list_opt expr_list   { $$ = LOC(new ConstDecl(take($1), $4, take($7), nullptr)); }
          ;

// Тип - имя или составной
type_expr: ID                       { $$ = LOC(new NamedType(str($1))); }
         | type_core                { $$ = $1; }
         ;

// Составные типы
type_core: base_type                { $$ = $1; }
         | array_type               { $$ = $1; }
         | STRUCT nl_list_opt lbrace field_list_opt '}'   { nl_leave($3); $$ = LOC(new StructType(take($4))); }
         | ENUM nl_list_opt lbrace enum_body_opt '}'      { nl_leave($3); $$ = LOC(new EnumType(take($4))); }
         ;

/* [N]T   [?]T   []T (срез)   [dynamic]T */
array_type: lbrack nl_list_opt expr ']' type_expr                   { nl_leave($1); $$ = LOC(new ArrayType(ArrayType::Fixed, $3, $5)); }
          | lbrack nl_list_opt '?' ']' type_expr                    { nl_leave($1); $$ = LOC(new ArrayType(ArrayType::Inferred, nullptr, $5)); }
          | lbrack nl_list_opt ']' type_expr                        { nl_leave($1); $$ = LOC(new ArrayType(ArrayType::Slice, nullptr, $4)); }
          | lbrack nl_list_opt DYNAMIC nl_list_opt ']' type_expr    { nl_leave($1); $$ = LOC(new ArrayType(ArrayType::Dynamic, nullptr, $6)); }
          ;

/* arr := [
    3
     ] int {1,3,5}  */
array_lit_type: array_type          { $$ = $1; }
              | lbrack nl_list_opt expr nl_list ']' type_expr       { nl_leave($1); $$ = LOC(new ArrayType(ArrayType::Fixed, $3, $6)); }
              ;

base_type: BOOL                     { $$ = LOC(new BaseType("bool")); }
         | INT                      { $$ = LOC(new BaseType("int")); }
         | F32                      { $$ = LOC(new BaseType("f32")); }
         | F64                      { $$ = LOC(new BaseType("f64")); }
         | STRING                   { $$ = LOC(new BaseType("string")); }
         | RUNE                     { $$ = LOC(new BaseType("rune")); }
         ;

/* правая часть инициализации: выражения или {a, b, c} */
init_list: init_item                          { $$ = new_list<Expr *>($1); }
         | init_list ',' nl_list_opt init_item   { $$ = add<Expr *>($1, $4); }
         ;

init_item: expr                               { $$ = $1; }
         | lbrace elem_list_opt '}'           { nl_leave($1); $$ = LOC(new InitList(take($2))); }
         ;

// Поля структуры
field_list_opt: nl_list_opt                           { $$ = new  vector<Field *>(); }
              | nl_list_opt field_list nl_list_opt            { $$ = $2; }
              | nl_list_opt field_list ',' nl_list_opt        { $$ = $2; }
              ;

field_list: field_decl                        { $$ = new_list<Field *>($1); }
          | field_list ',' nl_list_opt field_decl   { $$ = add<Field *>($1, $4); }
          ;

// a : int     /    using entity: Entity
field_decl: id_list ':' nl_list_opt type_expr                   { $$ = LOC(new Field(false, take($1), $4)); }
          | USING nl_list_opt id_list ':' nl_list_opt type_expr { $$ = LOC(new Field(true, take($3), $6)); }
          ;

// Поля enum
enum_body_opt: nl_list_opt                             { $$ = new  vector<EnumItem *>(); }
             | nl_list_opt enum_body nl_list_opt       { $$ = $2; }
             | nl_list_opt enum_body ',' nl_list_opt   { $$ = $2; }
             ;

enum_body: enum_item                                   { $$ = new_list<EnumItem *>($1); }
         | enum_body ',' nl_list_opt enum_item         { $$ = add<EnumItem *>($1, $4); }
         ;

enum_item: ID                                { $$ = LOC(new EnumItem(str($1), nullptr)); }
         | ID '=' nl_list_opt expr           { $$ = LOC(new EnumItem(str($1), $4)); }
         ;


block: lbrace stmt_list_opt '}'  { nl_leave($1); $$ = LOC(new BlockStmt(take($2))); }
     ;

// Список операторов
stmt_list_opt: opt_terms                     { $$ = new StmtList(); }
             | opt_terms stmt_list opt_terms { $$ = $2; }
             ;

else_clause: ELSE nl_list_opt block      { $$ = $3; }
           | ELSE nl_list_opt if_stmt    { $$ = $3; }
           ;

stmt_list: stmts_end_line                { $$ = $1; }
         | stmts_end_braced              { $$ = $1; }
         ;

// список, у которого последний оператор обычный (line_stmt)
stmts_end_line: line_stmt                 { $$ = new_list<Stmt *>($1); }
     | stmt_list terms line_stmt          { $$ = add<Stmt *>($1, $3); }
     | stmts_end_braced line_stmt         { $$ = add<Stmt *>($1, $2); }
     ;

// список, у которого последний оператор заканчивается на } (brace_stmt)
stmts_end_braced: brace_stmt              { $$ = new_list<Stmt *>($1); }
     | stmt_list terms brace_stmt         { $$ = add<Stmt *>($1, $3); }
     | stmts_end_braced brace_stmt        { $$ = add<Stmt *>($1, $2); }
     | stmt_list NL else_clause           { if (!attach_else($1, $3)) { yyerror("'else' without a matching 'if'"); YYERROR; } $$ = $1; }
     ;

// один оператор (для DEFER и DO)
stmt: line_stmt                           { $$ = $1; }
    | brace_stmt                          { $$ = $1; }
    ;

// заканчивается на }, разделитель не нужен
brace_stmt: if_stmt                       { $$ = $1; }
          | for_brace_stmt                { $$ = $1; }
          | switch_stmt                   { $$ = $1; }
          | block                         { $$ = $1; }
          ;

line_stmt: simple_stmt                   { $$ = $1; }
         | for_do_stmt                   { $$ = $1; }
         | RETURN                        { $$ = LOC(new ReturnStmt(ExprList())); }
         | RETURN expr_list              { $$ = LOC(new ReturnStmt(take($2))); }
         | DEFER nl_list_opt stmt        { $$ = LOC(new DeferStmt($3)); }
         | BREAK                         { $$ = LOC(new BreakStmt()); }
         | CONTINUE                      { $$ = LOC(new ContinueStmt()); }
         | USING nl_list_opt expr        { $$ = LOC(new UsingStmt($3)); }
         | expr_list OP_DECL_TYPED nl_list_opt type_core               { NAMES(n, $1) $$ = LOC(new ConstDecl(n, nullptr, ExprList(), $4)); }
         | expr_list OP_DECL_TYPED nl_list_opt PROC nl_list_opt params return_type opt_nl block         { NAMES(n, $1) $$ = LOC(new ProcDecl(n, take($6), take($7), $9)); }
         | expr_list OP_DECL_TYPED nl_list_opt PROC lbrace proc_group '}'         { NAMES(n, $1) nl_leave($5); $$ = LOC(new ProcGroupDecl(n, take($6))); }
         ;

// Простые операторы-выражения
//    x = 5   /   x, y = 1, 2
//    x := 5    /    x: int    /    x: int = 5
//    x: int : 5 (const)    /    x += 1   /    f()
simple_stmt: expr_list '=' nl_list_opt expr_list    { $$ = LOC(new AssignStmt("=", take($1), take($4))); }
           | expr_list OP_DECL_INFERRED nl_list_opt expr_list   { NAMES(n, $1) $$ = LOC(new VarDecl(n, nullptr, take($4), true)); }
           | expr_list OP_DECL_TYPED nl_list_opt expr_list       { NAMES(n, $1) $$ = LOC(new ConstDecl(n, nullptr, take($4), nullptr)); }
           | expr_list ':' nl_list_opt type_expr              { NAMES(n, $1) $$ = LOC(new VarDecl(n, $4, ExprList(), false)); }
           | expr_list ':' nl_list_opt type_expr '=' nl_list_opt init_list    { NAMES(n, $1) $$ = LOC(new VarDecl(n, $4, take($7), false)); }
           | expr_list ':' nl_list_opt type_expr ':' nl_list_opt expr_list          { NAMES(n, $1) $$ = LOC(new ConstDecl(n, $4, take($7), nullptr)); }
           | expr OP_ADD_ASSIGN nl_list_opt expr         { $$ = LOC(compound("+=", $1, $4)); }
           | expr OP_SUB_ASSIGN nl_list_opt expr         { $$ = LOC(compound("-=", $1, $4)); }
           | expr OP_MUL_ASSIGN nl_list_opt expr         { $$ = LOC(compound("*=", $1, $4)); }
           | expr OP_DIV_ASSIGN nl_list_opt expr         { $$ = LOC(compound("/=", $1, $4)); }
           | expr OP_MOD_ASSIGN nl_list_opt expr         { $$ = LOC(compound("%=", $1, $4)); }
           | expr OP_MOD2_ASSIGN nl_list_opt expr        { $$ = LOC(compound("%%=", $1, $4)); }
           | expr OP_LOG_AND_ASSIGN nl_list_opt expr     { $$ = LOC(compound("&&=", $1, $4)); }
           | expr OP_LOG_OR_ASSIGN nl_list_opt expr      { $$ = LOC(compound("||=", $1, $4)); }
           | expr { if (!is_stmt_expr($1)) { yyerror("Expression is not used"); YYERROR; } $$ = LOC(new ExprStmt($1)); }
           ;

// Необязательный простой оператор
simple_stmt_opt: %empty                  { $$ = nullptr; }
               | simple_stmt             { $$ = $1; }
               ;

// Необязательное выражение
expr_opt: %empty                         { $$ = nullptr; }
        | expr                           { $$ = $1; }
        ;

// Условные операторы if
//  if x > 0 { }
//    if x > 0 { } else { }
//    if x > 0 { } else if y > 0 { } else { }
//    if x := f(); x > 0 { }
if_head: IF nl_list_opt expr
              { $$ = LOC(new IfStmt(nullptr, $3, nullptr, nullptr)); }
       | IF nl_list_opt simple_stmt ';' nl_list_opt expr
              { $$ = LOC(new IfStmt($3, $6, nullptr, nullptr)); }
       ;

if_stmt: if_head nl_list_opt block                           { $1->thenBlock = $3; $$ = $1; }
       | if_head nl_list_opt block ELSE nl_list_opt block    { $1->thenBlock = $3; $1->elseStmt = $6; $$ = $1; }
       | if_head nl_list_opt block ELSE nl_list_opt if_stmt  { $1->thenBlock = $3; $1->elseStmt = $6; $$ = $1; }
       ;

for_brace_stmt: FOR block   { $$ = LOC(new ForStmt(nullptr, nullptr, nullptr, $2)); }
              | FOR nl_list block    { $$ = LOC(new ForStmt(nullptr, nullptr, nullptr, $3)); }
        /* без переносов */
              | FOR expr nl_list_opt block     { $$ = LOC(new ForStmt(nullptr, $2, nullptr, $4)); }
              | FOR expr_list IN expr nl_list_opt block  { $$ = LOC(new ForInStmt(take($2), $4, $6)); }
              | FOR simple_stmt_opt ';' expr_opt ';' nl_list_opt block   { $$ = LOC(new ForStmt($2, $4, nullptr, $7)); }
              | FOR simple_stmt_opt ';' expr_opt ';' simple_stmt nl_list_opt block     { $$ = LOC(new ForStmt($2, $4, $6, $8)); }
        /* первый перенос после IN */
              | FOR expr_list IN nl_list expr nl_list_opt block    { $$ = LOC(new ForInStmt(take($2), $5, $7)); }
        /* первый перенос после второй ';' */
              | FOR simple_stmt_opt ';' expr_opt ';' nl_list simple_stmt nl_list_opt block     { $$ = LOC(new ForStmt($2, $4, $7, $9)); }
        /* первый перенос после первой ';' */
              | FOR simple_stmt_opt ';' nl_list expr_opt ';' nl_list_opt block    { $$ = LOC(new ForStmt($2, $5, nullptr, $8)); }
              | FOR simple_stmt_opt ';' nl_list expr_opt ';' nl_list_opt simple_stmt nl_list_opt block   { $$ = LOC(new ForStmt($2, $5, $8, $10)); }
        /* первый перенос сразу после FOR */
              | FOR nl_list expr nl_list_opt block         { $$ = LOC(new ForStmt(nullptr, $3, nullptr, $5)); }
              | FOR nl_list expr_list IN nl_list_opt expr nl_list_opt block     { $$ = LOC(new ForInStmt(take($3), $6, $8)); }
              | FOR nl_list simple_stmt_opt ';' nl_list_opt expr_opt ';' nl_list_opt block      { $$ = LOC(new ForStmt($3, $6, nullptr, $9)); }
              | FOR nl_list simple_stmt_opt ';' nl_list_opt expr_opt ';' nl_list_opt simple_stmt nl_list_opt block     { $$ = LOC(new ForStmt($3, $6, $9, $11)); }
              ;

for_do_stmt: FOR expr DO stmt  { $$ = LOC(new ForStmt(nullptr, $2, nullptr, $4)); }
           | FOR expr_list IN expr DO stmt  { $$ = LOC(new ForInStmt(take($2), $4, $6)); }
           | FOR simple_stmt_opt ';' expr_opt ';' simple_stmt_opt DO stmt   { $$ = LOC(new ForStmt($2, $4, $6, $8)); }
           ;

// switch x { }
//    switch { }
//    switch y := f(); y { }
//    switch y := f(); { }    */
switch_stmt: SWITCH nl_list_opt switch_body     { $$ = LOC(new SwitchStmt(nullptr, nullptr, take($3))); }
           | SWITCH nl_list_opt expr nl_list_opt switch_body  { $$ = LOC(new SwitchStmt(nullptr, $3, take($5))); }
           | SWITCH nl_list_opt simple_stmt ';' nl_list_opt expr nl_list_opt switch_body   { $$ = LOC(new SwitchStmt($3, $6, take($8))); }
           | SWITCH nl_list_opt simple_stmt ';' nl_list_opt switch_body  { $$ = LOC(new SwitchStmt($3, nullptr, take($6))); }
           ;

// Тело оператора switch
switch_body: lbrace nl_list_opt case_list '}'      { nl_leave($1); $$ = $3; }
           ;

// Список ветвей case
case_list: %empty                    { $$ = new  vector<CaseClause *>(); }
         | case_list case_clause     { $$ = add<CaseClause *>($1, $2); }
         ;

case_clause: CASE nl_list_opt expr_list ':' case_body  { $5->values = take($3); $$ = LOC($5); }
           | CASE nl_list_opt ':' case_body  { $$ = LOC($4); }
           ;

// значения в CaseClause подставляет case_clause
case_body: stmt_list_opt   { $$ = new CaseClause(ExprList(), take($1), false); }
         | opt_terms fall_tail  { $$ = new CaseClause(ExprList(), StmtList(), true); }
         | opt_terms stmt_list terms fall_tail { $$ = new CaseClause(ExprList(), take($2), true); }
         ;

fall_tail: FALLTHROUGH opt_terms
         ;



// Список выражений
expr_list: expr                                   { $$ = new_list<Expr *>($1); }
         | expr_list ',' nl_list_opt expr         { $$ = add<Expr *>($1, $4); }
         ;

// Выражения
expr: ID                               { $$ = LOC(new IdExpr(str($1))); }
    | INT_LIT                          { $$ = LOC(new IntLit($1)); }
    | FLOAT_LIT                        { $$ = LOC(new FloatLit($1)); }
    | STRING_LIT                       { $$ = LOC(new StringLit(str($1), false)); }
    | RAW_STRING_LIT                   { $$ = LOC(new StringLit(str($1), true)); }
    | IMAGINARY_LIT                    { $$ = LOC(new ImagLit($1.value, $1.unit)); }
    | RUNE_LIT                         { $$ = LOC(new RuneLit($1)); }
    | NIL                              { $$ = LOC(new NilLit()); }
    | UNDEFINED                        { $$ = LOC(new UndefLit()); }
    | BOOL_LIT                         { $$ = LOC(new BoolLit($1 != 0)); }
    | '(' expr ')'                     { $$ = $2; }

// унарные (приоритет UNARY)
    | '+' nl_list_opt  expr %prec UNARY            { $$ = LOC(new UnaryExpr("+", $3)); }
    | '-' nl_list_opt  expr %prec UNARY            { $$ = LOC(new UnaryExpr("-", $3)); }
    | '!'  nl_list_opt  expr %prec UNARY           { $$ = LOC(new UnaryExpr("!", $3)); }
    | AUTO_CAST  nl_list_opt  expr %prec UNARY     { $$ = LOC(new UnaryExpr("auto_cast", $3)); }

// бинарные: логика
    | expr OP_LOG_OR nl_list_opt expr              { $$ = LOC(new BinaryExpr("||", $1, $4)); }
    | expr OP_LOG_AND nl_list_opt expr             { $$ = LOC(new BinaryExpr("&&", $1, $4)); }

// сравнения
    | expr OP_EQ nl_list_opt expr    { $$ = LOC(new BinaryExpr("==", $1, $4)); }
    | expr OP_NE nl_list_opt expr    { $$ = LOC(new BinaryExpr("!=", $1, $4)); }
    | expr '<' nl_list_opt expr      { $$ = LOC(new BinaryExpr("<", $1, $4)); }
    | expr '>' nl_list_opt expr      { $$ = LOC(new BinaryExpr(">", $1, $4)); }
    | expr OP_LE nl_list_opt expr    { $$ = LOC(new BinaryExpr("<=", $1, $4)); }
    | expr OP_GE nl_list_opt expr    { $$ = LOC(new BinaryExpr(">=", $1, $4)); }

// арифметика и битовые
    | expr '+' nl_list_opt expr      { $$ = LOC(new BinaryExpr("+", $1, $4)); }
    | expr '-' nl_list_opt expr      { $$ = LOC(new BinaryExpr("-", $1, $4)); }
    | expr '*' nl_list_opt expr      { $$ = LOC(new BinaryExpr("*", $1, $4)); }
    | expr '/' nl_list_opt expr      { $$ = LOC(new BinaryExpr("/", $1, $4)); }
    | expr '%' nl_list_opt expr      { $$ = LOC(new BinaryExpr("%", $1, $4)); }
    | expr OP_MOD2 nl_list_opt expr  { $$ = LOC(new BinaryExpr("%%", $1, $4)); }

// or_else и диапазоны
    | expr OR_ELSE nl_list_opt expr               { $$ = LOC(new BinaryExpr("or_else", $1, $4)); }
    | expr OP_RANGE nl_list_opt expr              { $$ = LOC(new BinaryExpr("..", $1, $4)); }
    | expr OP_RANGE_INCLUSIVE nl_list_opt expr    { $$ = LOC(new BinaryExpr("..=", $1, $4)); }
    | expr OP_RANGE_EXCLUSIVE nl_list_opt expr    { $$ = LOC(new BinaryExpr("..<", $1, $4)); }

// тернарные формы
    | expr '?' expr ':' nl_list_opt expr  %prec '?'              { $$ = LOC(new TernaryExpr($1, $3, $6, false)); }
    | expr IF nl_list_opt expr ELSE nl_list_opt expr %prec IF    { $$ = LOC(new TernaryExpr($4, $1, $7, true)); }

// постфиксные
    | expr OR_RETURN                                { $$ = LOC(new PostfixExpr("or_return", $1)); }
    | expr OR_BREAK                                 { $$ = LOC(new PostfixExpr("or_break", $1)); }
    | expr OR_CONTINUE                              { $$ = LOC(new PostfixExpr("or_continue", $1)); }
    | expr lparen arg_list_opt ')'                  { nl_leave($2); $$ = LOC(new CallExpr($1, take($3))); }
    | base_type lparen arg_list_opt ')'             { nl_leave($2); $$ = LOC(new ConvExpr($1, take($3))); }   /* int(x), f64(x) */
    | expr '[' nl_list_opt  expr  nl_list_opt ']'   { $$ = LOC(new IndexExpr($1, $4)); }
    | expr '.' nl_list_opt ID                       { $$ = LOC(new SelectorExpr($1, str($4))); }
    | '.' ID                                        { $$ = LOC(new ImplicitSelExpr(str($2))); }

// приведение типа
    | CAST '(' type_expr ')' expr %prec UNARY       { $$ = LOC(new CastExpr($3, $5)); }

/* литерал массива: [3]int{1, 2, 3}   []int{}   [dynamic]int{} */
    | array_lit_type llit elem_list_opt '}'         { nl_leave($2); $$ = LOC(new ArrayLit($1, take($3))); }

/* литерал структуры: Pair{x = 1, y = 2}   Pair{1, 2}   pkg.Pair{} */
    | ID llit lit_elem_list_opt '}'                          { nl_leave($2); $$ = LOC(new StructLit(LOC(new IdExpr(str($1))), take($3))); }
    | expr '.' nl_list_opt ID llit lit_elem_list_opt '}'     { nl_leave($5); $$ = LOC(new StructLit(LOC(new SelectorExpr($1, str($4))), take($6))); }
    ;

arg_list_opt: nl_list_opt                              { $$ = new ExprList(); }
           | nl_list_opt arg_list  nl_list_opt         { $$ = $2; }
           | nl_list_opt arg_list ',' nl_list_opt      { $$ = $2; }
           ;

arg_list: expr                         { $$ = new_list<Expr *>($1); }
        | arg_list ',' nl_list_opt expr   { $$ = add<Expr *>($1, $4); }
        ;

elem_list_opt: nl_list_opt                             { $$ = new ExprList(); }
             | nl_list_opt elem_list nl_list_opt       { $$ = $2; }
             | nl_list_opt elem_list ',' nl_list_opt   { $$ = $2; }
             ;

elem_list: elem                        { $$ = new_list<Expr *>($1); }
         | elem_list ',' nl_list_opt elem   { $$ = add<Expr *>($1, $4); }
         ;

elem: expr                             { $$ = $1; }
    | '{' elem_list_opt '}'            { $$ = LOC(new InitList(take($2))); }
    ;

// элементы литерала структуры: значение или имя = значение
lit_elem_list_opt: nl_list_opt                             { $$ = new  vector<LitElem *>(); }
                 | nl_list_opt lit_elem_list nl_list_opt   { $$ = $2; }
                 | nl_list_opt lit_elem_list ',' nl_list_opt   { $$ = $2; }
                 ;

lit_elem_list: lit_elem                        { $$ = new_list<LitElem *>($1); }
             | lit_elem_list ',' nl_list_opt lit_elem   { $$ = add<LitElem *>($1, $4); }
             ;

lit_elem: expr                         { $$ = LOC(new LitElem("", $1)); }
        | ID '=' nl_list_opt expr      { $$ = LOC(new LitElem(str($1), $4)); }
        ;

%%

extern FILE *yyin;


//-------  Реализация вспомогательных функций  --------
extern int ss_bracket_level;
extern int ss_bracket_nl_level;

// ставит порог равным текущему уровню, возвращает старый
static int nl_enter(void) {
    int old = ss_bracket_nl_level;
    ss_bracket_nl_level = ss_bracket_level;
    return old;
}

// восстанавливает порог
static void nl_leave(int old) {
    ss_bracket_nl_level = old;
}

// ------- строки и списки -------- 
static  string str(char *s) { 
    string r(s); 
    free(s); 
    return r;
}

template <class T> static  vector<T> take( vector<T> *p) {
    vector<T> r;
    if (p) { 
        r.swap(*p); 
        delete p;
    }
    return r;
}

template <class T> static  vector<T> *new_list(T x) {
     vector<T> *v = new  vector<T>();
    v->push_back(x);
    return v;
}

template <class T> static  vector<T> *add( vector<T> *v, T x) {
    v->push_back(x);
    return v;
}

// ------- проверки и сборка узлов -------- 
// выражение может быть оператором, только если это вызов или or_return/or_break/or_continue 
static bool is_stmt_expr(Expr *e) {
    return dynamic_cast<CallExpr *>(e) || dynamic_cast<PostfixExpr *>(e);
}

// слева от := :: и ':' в объявлении должны стоять одни идентификаторы 
static bool exprs_to_names(ExprList *l, NameList &out) {
    bool ok = true;
    for (Expr *e : *l) {
        IdExpr *id = dynamic_cast<IdExpr *>(e);
        if (id) out.push_back(id->name); else ok = false;
        delete e;
    }
    delete l;
    return ok;
}

// x += y  ->  AssignStmt("+=", [x], [y]) 
static Stmt *compound(const char *op, Expr *l, Expr *r) {
    ExprList a, b;
    a.push_back(l);
    b.push_back(r);
    return new AssignStmt(op, a, b);
}

// 'else' на новой строке после '}' присоединяется к ближайшему if без else.
// Возвращает false, если предыдущий оператор - не if или у него уже есть else.
static bool attach_else(StmtList *l, Stmt *els) {
    if (l->empty()) return false;
    IfStmt *i = dynamic_cast<IfStmt *>(l->back());
    if (!i) return false;
    while (i->elseStmt) {
        IfStmt *n = dynamic_cast<IfStmt *>(i->elseStmt);
        if (!n) return false;          // else уже стоит
        i = n;
    }
    i->elseStmt = els;
    return true;
}


void yyerror(const char *s) {
    fprintf(stderr, "Syntax error at line %d: %s\n", yylloc.first_line, s);
}

int main(int argc, char **argv) {
    Format fmt = Format::Tree;           // по умолчанию - дерево в терминале 
    const char *file = nullptr;

    for (int i = 1; i < argc; i++) {
         string a = argv[i];
        if (a == "-x")      fmt = Format::Xml;     // XML
        else if (a == "-d") fmt = Format::Dot;     // DOT для Graphviz
        else if (a == "-t") fmt = Format::Tree;    // дерево в терминале
        else                file = argv[i];
    }
    if (!file) {
        fprintf(stderr, "Usage: %s [-t | -x | -d] <file>\n"
                        "  -t  tree in terminal (default)\n"
                        "  -x  XML\n"
                        "  -d  DOT (Graphviz)\n", argv[0]);
        return 1;
    }

    yyin = fopen(file, "r");
    if (!yyin) {
        perror(file);
        return 1;
    }

    int r = yyparse();
    fclose(yyin);
    if (r == 0) {
        print_tree( cout, root, fmt);
        fprintf(stderr, "Good\n");
    }

    return r;
}

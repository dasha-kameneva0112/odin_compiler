%{
#include <stdio.h>
#include <stdlib.h>

int yylex(void);
void yyerror(const char *s);

extern int ss_bracket_level;
extern int ss_bracket_nl_level;

// ставит порог равным текущему уровню  
static int nl_enter(void) { 
    int old = ss_bracket_nl_level;
    ss_bracket_nl_level = ss_bracket_level; 
    return old; 
}
// восстанавливает порог  
static void nl_leave(int old) { 
    ss_bracket_nl_level = old; 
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
}

%locations
%define parse.error verbose
%start program
%type <int_val> expr                      /* 1 = выражение может быть оператором (вызов, or_return...) */
%type <int_val> line_stmt brace_stmt stmt_list stmts_end_line stmts_end_braced if_stmt else_clause for_do_brace_stmt    /* 1 = это 'if' без else */
%type <int_val> expr_list simple_stmt
%type <int_val> lparen lbrace lbrack llit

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
program: nl_list_opt package_clause opt_terms
       | nl_list_opt package_clause terms top_list opt_terms
       ;

package_clause: PACKAGE nl_list_opt ID 
              ;

top_list: top_item
        | top_list terms top_item
        ;

top_item: import_decl
        | base_decl
        ;

// import fmt "core:fmt"   /    import "core:fmt"
import_decl: IMPORT nl_list_opt STRING_LIT 
           | IMPORT nl_list_opt  ID STRING_LIT 
           ;

base_decl: var_decl
        | const_decl
        | proc_decl
        ;

// Процедуры 
/*   main :: proc() { }
     add  :: proc(a: int, b: int) -> int { }
     divm :: proc(a, b: int) -> (int, int) { }
     foo  :: proc { foo_int, foo_str }          (группа перегрузок)   
     a    :: proc(using e: Entity)                   */    
proc_decl: id_list OP_DECL_TYPED nl_list_opt PROC nl_list_opt params return_type opt_nl block
         | id_list OP_DECL_TYPED nl_list_opt PROC lbrace proc_group '}'         { nl_leave($5); }
         ;

// Опциональный список параметров  
params: lparen param_list_opt ')'   { nl_leave($1); } 
      ;

param_list_opt: nl_list_opt             
              | nl_list_opt param_list ',' nl_list_opt
              | nl_list_opt param_list nl_list_opt
              ;

param_list: param                    
          | param_list ',' nl_list_opt param       
          ;

param: id_list ':' nl_list_opt type_expr
     | USING nl_list_opt id_list ':' nl_list_opt type_expr
     ;

proc_group: nl_list_opt id_list nl_list_opt
          | nl_list_opt id_list ',' nl_list_opt
          ;

// Список имен                       
id_list: ID                  
       | id_list ',' nl_list_opt ID          
       ;
       
// Тип возвращаемого значения 
return_type: %empty                               
           | OP_ARROW nl_list_opt  type_expr                     
           | OP_ARROW nl_list_opt ret_tuple
           ;

ret_tuple: lparen nl_list_opt return_type_list nl_list_opt ')'       { nl_leave($1); }
         | lparen nl_list_opt return_type_list ',' nl_list_opt ')'   { nl_leave($1); }
         ;

return_type_list: type_expr
                | return_type_list ',' nl_list_opt type_expr
                ;

// Переменные 
//  x: int = 5   x: int   x := 5   x, y := 1, 2   MAX: int : 100  a: [3]int = {1, 2, 3}
var_decl: id_list ':' nl_list_opt type_expr '=' nl_list_opt init_list 
        | id_list ':' nl_list_opt type_expr
        | id_list OP_DECL_INFERRED nl_list_opt expr_list  
        ;

// Константа 
//   MAX   :: 100   /   NAME  :: "hello"
//   MyMyInt :: MyInt   /   MAX: int : 100   
//   C, D, E: f32 : 1.0, 2.0, 3.0   /   A, B :: 10, 20                
const_decl: id_list OP_DECL_TYPED  nl_list_opt expr_list   
          | id_list OP_DECL_TYPED nl_list_opt type_core
          | id_list  ':'nl_list_opt  type_expr ':' nl_list_opt expr_list
          ;

// Тип - имя или составной  
type_expr: ID                                           
         | type_core                              
         ;

// Составные типы  
type_core: base_type                                
         | array_type                       
         | STRUCT nl_list_opt lbrace field_list_opt '}'   { nl_leave($3); }
         | ENUM nl_list_opt lbrace enum_body_opt '}'      { nl_leave($3); }    
         ;

/* [N]T   [?]T   []T (срез)   [dynamic]T 
    arr1 : [
    3]int      */   
array_type: lbrack nl_list_opt  expr ']' type_expr                  { nl_leave($1); }
          | lbrack nl_list_opt '?' ']' type_expr                    { nl_leave($1); }
          | lbrack nl_list_opt ']' type_expr                        { nl_leave($1); }
          | lbrack nl_list_opt DYNAMIC nl_list_opt ']' type_expr    { nl_leave($1); }
          ;

/* arr := [
    3
     ] int {1,3,5}  */ 
array_lit_type: array_type
              | lbrack nl_list_opt expr nl_list ']' type_expr       { nl_leave($1); }
              ;

base_type: BOOL                          
         | INT                            
         | F32                            
         | F64                    
         | STRING                            
         | RUNE                           
         ;

/* правая часть инициализации: выражения или {a, b, c} */
init_list: init_item
         | init_list ',' nl_list_opt init_item
         ;

init_item: expr
         | lbrace elem_list_opt '}'
         ;

// Поля структуры 
field_list_opt: nl_list_opt               
              | nl_list_opt field_list nl_list_opt           
              | nl_list_opt field_list ',' nl_list_opt             
              ;

field_list: field_decl                   
          | field_list ',' nl_list_opt field_decl      
          ;

// a : int     /    using entity: Entity
field_decl: id_list ':' nl_list_opt type_expr
          | USING nl_list_opt id_list ':' nl_list_opt type_expr
          ;

// Поля enum 
enum_body_opt: nl_list_opt                              
             | nl_list_opt enum_body  nl_list_opt                      
             | nl_list_opt enum_body ',' nl_list_opt                        
             ;

enum_body: enum_item                                  
         | enum_body ',' nl_list_opt  enum_item                 
         ;

enum_item: ID                                        
         | ID '=' nl_list_opt expr                            
         ;


block: lbrace stmt_list_opt '}'  { nl_leave($1); } 
     ;

// Список операторов
stmt_list_opt: opt_terms
             | opt_terms stmt_list opt_terms
             ;

else_clause: ELSE nl_list_opt block      { $$ = 2; }
           | ELSE nl_list_opt if_stmt    { $$ = $3; }
           ;
   
stmt_list: stmts_end_line                { $$ = 0; }
         | stmts_end_braced              { $$ = $1; }
         ;

// список, у которого последний оператор обычный (line_stmt)
stmts_end_line: line_stmt                 { $$ = 0; }
     | stmt_list terms line_stmt          { $$ = 0; }
     | stmts_end_braced line_stmt         { $$ = 0; }
     ;

// список, у которого последний оператор заканчивается на } (brace_stmt)
stmts_end_braced: brace_stmt              { $$ = $1; }
     | stmt_list terms brace_stmt         { $$ = $3; }
     | stmts_end_braced brace_stmt        { $$ = $2; }
     | stmt_list NL else_clause           { if (!($1 & 1)) { yyerror("'else' without a matching 'if'"); YYERROR; } $$ = $3; }
     ;

// заканчивается на }, разделитель не нужен
brace_stmt: if_stmt                       { $$ = $1; }
          | for_brace_stmt                { $$ = 0; }
          | switch_stmt                   { $$ = 0; }
          | block                         { $$ = 0; }
          | for_do_brace_stmt             { $$ = $1; }   /* for ... do if x { } — заканчивается на } */
          | DEFER nl_list_opt brace_stmt  { $$ = $3; }   /* defer { } / defer if x { } */
          ;

line_stmt: simple_stmt                   { $$ = 0; }
         | for_do_line_stmt              { $$ = 0; }
         | RETURN                        { $$ = 0; }
         | RETURN expr_list              { $$ = 0; }
         | DEFER nl_list_opt line_stmt   { $$ = 0; }
         | BREAK                         { $$ = 0; }
         | CONTINUE                      { $$ = 0; }
         | USING nl_list_opt expr        { $$ = 0; }
         | expr_list OP_DECL_TYPED nl_list_opt type_core    { $$ = 0; }
         | expr_list OP_DECL_TYPED nl_list_opt PROC nl_list_opt params return_type opt_nl block   { $$ = 0; }
         | expr_list OP_DECL_TYPED nl_list_opt PROC lbrace proc_group '}'   { nl_leave($5); $$ = 0; }
         ;   

// Простые операторы-выражения 
//    x = 5   /   x, y = 1, 2
//    x := 5    /    x: int    /    x: int = 5
//    x: int : 5 (const)    /    x += 1   /    f()             
simple_stmt: expr_list '=' nl_list_opt expr_list                 { $$ = $4 & 2; }
           | expr_list OP_DECL_INFERRED nl_list_opt expr_list    { $$ = $4 & 2; }
           | expr_list OP_DECL_TYPED nl_list_opt expr_list       { $$ = $4 & 2; }
           | expr_list ':' nl_list_opt  type_expr                             { $$ = 0; }
           | expr_list ':' nl_list_opt  type_expr '=' nl_list_opt init_list   { $$ = 0; }
           | expr_list ':' nl_list_opt type_expr ':' nl_list_opt expr_list   { $$ = $7 & 2; }
           | expr OP_ADD_ASSIGN nl_list_opt expr                 { $$ = $4 & 2; }
           | expr OP_SUB_ASSIGN nl_list_opt expr                 { $$ = $4 & 2; }
           | expr OP_MUL_ASSIGN nl_list_opt expr                 { $$ = $4 & 2; }
           | expr OP_DIV_ASSIGN nl_list_opt expr                 { $$ = $4 & 2; }
           | expr OP_MOD_ASSIGN nl_list_opt expr                 { $$ = $4 & 2; }
           | expr OP_MOD2_ASSIGN nl_list_opt expr                { $$ = $4 & 2; }
           | expr OP_LOG_AND_ASSIGN nl_list_opt expr             { $$ = $4 & 2; }
           | expr OP_LOG_OR_ASSIGN nl_list_opt expr              { $$ = $4 & 2; }
           | expr { if (!($1 & 1)) { yyerror("Expression is not used"); YYERROR; } $$ = 0; }
           ;

// Необязательный простой оператор 
simple_stmt_opt: %empty
               | simple_stmt
               ;

// Необязательное выражение 
expr_opt: %empty
        | expr
        ;

// Условные операторы if 
//  if x > 0 { } 
//    if x > 0 { } else { } 
//    if x > 0 { } else if y > 0 { } else { }
//    if x := f(); x > 0 { }      
if_head: IF nl_list_opt expr
       | IF nl_list_opt simple_stmt ';' nl_list_opt expr
       ;

if_stmt: if_head nl_list_opt block                           { $$ = 3; }
       | if_head nl_list_opt block ELSE nl_list_opt block    { $$ = 2; }
       | if_head nl_list_opt block ELSE nl_list_opt if_stmt  { $$ = $6; }
       ;

// тело — обычный оператор: после него нужен разделитель (как у любого line_stmt)
for_do_line_stmt: for_do_head line_stmt     
                ;

// тело заканчивается на '}': разделитель не нужен (как у if/for-блока)
for_do_brace_stmt: for_do_head brace_stmt   { $$ = $2; }
                 ;

for_do_head: FOR expr DO
           | FOR expr_list IN expr DO
           | FOR simple_stmt_opt ';' expr_opt ';' simple_stmt_opt DO
           ;

for_brace_stmt: FOR nl_list_opt block
        /* без переносов */
              | FOR expr nl_list_opt block
              | FOR expr_list IN expr nl_list_opt block
              | FOR simple_stmt_opt ';' expr_opt ';' nl_list_opt block
              | FOR simple_stmt_opt ';' expr_opt ';' simple_stmt nl_list_opt block
        /* первый перенос после IN */
              | FOR expr_list IN nl_list expr nl_list_opt block
        /* первый перенос после второй ';' */
              | FOR simple_stmt_opt ';' expr_opt ';' nl_list simple_stmt nl_list_opt block
        /* первый перенос после первой ';' */
              | FOR simple_stmt_opt ';' nl_list expr_opt ';' nl_list_opt block
              | FOR simple_stmt_opt ';' nl_list expr_opt ';' nl_list_opt simple_stmt nl_list_opt block
        /* первый перенос сразу после FOR */
              | FOR nl_list expr nl_list_opt block
              | FOR nl_list expr_list IN nl_list_opt expr nl_list_opt block
              | FOR nl_list simple_stmt_opt ';' nl_list_opt expr_opt ';' nl_list_opt block
              | FOR nl_list simple_stmt_opt ';' nl_list_opt expr_opt ';' nl_list_opt simple_stmt nl_list_opt block
              ;

// switch x { } 
//    switch { } 
//    switch y := f(); y { } 
//    switch y := f(); { }    */
switch_stmt: SWITCH nl_list_opt switch_body
           | SWITCH nl_list_opt expr nl_list_opt switch_body
           | SWITCH nl_list_opt simple_stmt ';' nl_list_opt expr nl_list_opt switch_body
           | SWITCH nl_list_opt simple_stmt ';' nl_list_opt switch_body
           ;

// Тело оператора switch 
switch_body: lbrace nl_list_opt case_list '}'      { nl_leave($1); }
           ;

// Список ветвей case 
case_list: %empty
         | case_list case_clause
         ;

case_clause: CASE nl_list_opt expr_list ':' case_body
           | CASE nl_list_opt ':' case_body
           ;

// switvh (x) { case 1: if (1) { fallthrough} fjskjflsj case 2: kfsj 
case_body: stmt_list_opt
         | opt_terms fall_tail
         | opt_terms stmt_list terms fall_tail
         ;

fall_tail: FALLTHROUGH opt_terms
         ;



// Список выражений(передаём значение последнего выражения)
expr_list: expr                                   { $$ = $1; }
         | expr_list ',' nl_list_opt expr         { $$ = $4; }
         ;

// Выражения 
expr: ID                               { $$ = 0; }       
    | INT_LIT                          { $$ = 0; } 
    | FLOAT_LIT                        { $$ = 0; }
    | STRING_LIT                       { $$ = 0; }
    | RAW_STRING_LIT                   { $$ = 0; }
    | IMAGINARY_LIT                    { $$ = 0; }
    | RUNE_LIT                         { $$ = 0; }
    | NIL                              { $$ = 0; }
    | UNDEFINED                        { $$ = 0; }
    | BOOL_LIT                         { $$ = 0; }
    | '(' expr ')'                     { $$ = 0; }

// унарные (приоритет UNARY) 
    | '+' nl_list_opt  expr %prec UNARY            { $$ = 0; }   
    | '-' nl_list_opt  expr %prec UNARY            { $$ = 0; }        
    | '!'  nl_list_opt  expr %prec UNARY           { $$ = 0; }         
    | AUTO_CAST  nl_list_opt  expr %prec UNARY      { $$ = 0; }

// бинарные: логика 
    | expr OP_LOG_OR nl_list_opt expr              { $$ = 0; }
    | expr OP_LOG_AND nl_list_opt expr             { $$ = 0; }

// сравнения 
    | expr OP_EQ nl_list_opt expr    { $$ = 0; }        
    | expr OP_NE nl_list_opt expr    { $$ = 0; }             
    | expr '<' nl_list_opt expr      { $$ = 0; }            
    | expr '>' nl_list_opt expr      { $$ = 0; }             
    | expr OP_LE nl_list_opt expr    { $$ = 0; }             
    | expr OP_GE nl_list_opt expr    { $$ = 0; }        

// арифметика и битовые 
    | expr '+' nl_list_opt expr      { $$ = 0; }          
    | expr '-' nl_list_opt expr      { $$ = 0; }        
    | expr '*' nl_list_opt expr      { $$ = 0; }        
    | expr '/' nl_list_opt expr      { $$ = 0; }    
    | expr '%' nl_list_opt expr      { $$ = 0; }      
    | expr OP_MOD2 nl_list_opt expr  { $$ = 0; }       

// or_else и диапазоны 
    | expr OR_ELSE nl_list_opt expr               { $$ = 0; }
    | expr OP_RANGE nl_list_opt expr              { $$ = 0; } 
    | expr OP_RANGE_INCLUSIVE nl_list_opt expr    { $$ = 0; } 
    | expr OP_RANGE_EXCLUSIVE nl_list_opt expr    { $$ = 0; } 

// тернарные формы 
    | expr '?' expr ':' nl_list_opt expr  %prec '?' { $$ = 0; }
    | expr IF nl_list_opt expr ELSE nl_list_opt expr %prec IF  { $$ = 0; }

// постфиксные 
    | expr OR_RETURN                                { $$ = 1; }  
    | expr OR_BREAK                                 { $$ = 1; } 
    | expr OR_CONTINUE                              { $$ = 1; }
    | expr lparen arg_list_opt ')'                  { nl_leave($2); $$ = 1; }   
    | base_type lparen arg_list_opt ')'             { nl_leave($2); $$ = 0; }   /* int(x), f64(x) — явное приведение */
    | expr '[' nl_list_opt  expr  nl_list_opt ']'   { $$ = 0; }      
    | expr '.' nl_list_opt ID                       { $$ = 0; }       
    | '.' ID                                        { $$ = 0; }     

// приведение типа 
    | cast_head expr %prec UNARY       { $$ = 0; }

/* литерал массива: [3]int{1, 2, 3}   []int{}   [dynamic]int{} */
    | array_lit_type llit elem_list_opt '}'                  { nl_leave($2); $$ = 2; }

/* литерал структуры: Pair{x = 1, y = 2}   Pair{1, 2}   pkg.Pair{} */
    | ID llit lit_elem_list_opt '}'                          { nl_leave($2); $$ = 2; }         
    | expr '.' nl_list_opt ID llit lit_elem_list_opt '}'     { nl_leave($5); $$ = 2; } 
    ;

cast_head: CAST nl_list_opt lparen nl_list_opt type_expr ')'   { nl_leave($3); }
         ;

arg_list_opt: nl_list_opt                     
           | nl_list_opt arg_list  nl_list_opt                   
           | nl_list_opt arg_list ',' nl_list_opt
           ;

arg_list: expr
        | arg_list ',' nl_list_opt expr
        ;

elem_list_opt: nl_list_opt
             | nl_list_opt elem_list nl_list_opt 
             | nl_list_opt elem_list ',' nl_list_opt
             ;

elem_list: elem
         | elem_list ',' nl_list_opt elem
         ;

elem: expr
    | '{' elem_list_opt '}'
    ;

// элементы литерала структуры: значение или имя = значение
lit_elem_list_opt: nl_list_opt
                 | nl_list_opt lit_elem_list nl_list_opt
                 | nl_list_opt lit_elem_list ',' nl_list_opt
                 ;

lit_elem_list: lit_elem
             | lit_elem_list ',' nl_list_opt lit_elem
             ;

lit_elem: expr
        | ID '=' nl_list_opt expr
        ;

%%

extern FILE *yyin;

void yyerror(const char *s) {
    fprintf(stderr, "Syntax error at line %d: %s\n", yylloc.first_line, s);
}

int main(int argc, char **argv) {
    if (argc < 2) { 
        fprintf(stderr, "Usage: %s <file>\n", argv[0]); 
        return 1; 
    }

    yyin = fopen(argv[1], "r");
    if (!yyin) { 
        perror(argv[1]); 
        return 1; 
    }

    int r = yyparse();
    fclose(yyin);
    if (r == 0) 
        printf("Good\n");

    return r;
}

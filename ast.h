#ifndef AST_H
#define AST_H

#include <iosfwd>
#include <string>
#include <utility>
#include <vector>

class Xml; // предварительное объявление

// Базовые классы
class Node {
public:
    int line = 0, col = 0;                 // начало узла
    virtual ~Node() = default;             // виртуальный деструктор
    virtual void print(Xml &x) const = 0;  // добавить поддерево в сборщик Xml
};

// Различам вид узла по типу указателя  
class TypeNode : public Node {};           // типы: int, [3]int, struct {...} 
class Expr     : public Node {};           // выражения
class Stmt     : public Node {};           // операторы
class Decl     : public Stmt {};           // объявления 

// Записывает в узел строку и столбец и возвращает тот же указатель.
template <class T> T *at(T *n, int line, int col) { 
    n->line = line; 
    n->col = col; 
    return n; 
}

// Короткие имена для часто используемых списков
typedef std::vector<std::string> NameList;
typedef std::vector<Expr *>      ExprList;
typedef std::vector<Stmt *>      StmtList;



//----------------  Типы  ------------------
// Пользовательский тип 
class NamedType : public TypeNode {              
public:
    std::string name;
    explicit NamedType(std::string n) {
        name = std::move(n);
    }
    void print(Xml &x) const override;
};

// Встроенный тип:int, f32, f64, bool, string, rune 
class BaseType : public TypeNode {     
public:
    std::string name;
    explicit BaseType(std::string n) {
        name = std::move(n);
    }
    void print(Xml &x) const override;
};

// [N]T - фиксированная длина (Fixed)
// [?]T - длину считается по элементам (Inferred)
// []T - срез (Slice)
// [dynamic]T - растущий массив (Dynamic)
class ArrayType : public TypeNode {              
public:
    enum Kind { Fixed, Inferred, Slice, Dynamic };  
    Kind kind;
    Expr *len;                                  
    TypeNode *elem;
    ArrayType(Kind k, Expr *l, TypeNode *e) {
        kind = k;
        len = l;
        elem = e;
    }
    void print(Xml &x) const override;
};

// Поле структуры или параметр процедуры: a, b: int  /  using e: Entity
class Field : public Node {                      
public: 
    bool usingField;
    NameList names;
    TypeNode *type;
    Field(bool u, NameList n, TypeNode *t) {
        usingField = u;
        names = std::move(n);
        type = t;
    }
    void print(Xml &x) const override;
};

// struct { ... }
class StructType : public TypeNode {
public:
    std::vector<Field *> fields;
    explicit StructType(std::vector<Field *> f) { 
        fields = std::move(f);
    }
    void print(Xml &x) const override;
};

// Один элемент enum: Green  /  Green = 2
class EnumItem : public Node {                   
public:
    std::string name;
    Expr *value;                                 
    EnumItem(std::string n, Expr *v) {
        name = std::move(n);
        value = v;
    } 
    void print(Xml &x) const override;
};

// enum { ... }
class EnumType : public TypeNode {
public:
    std::vector<EnumItem *> items;
    explicit EnumType(std::vector<EnumItem *> i) { 
        items = std::move(i);
    }
    void print(Xml &x) const override;
};


// Выражения
class IdExpr : public Expr {
public:
    std::string name;
    explicit IdExpr(std::string n) {
        name = std::move(n);
    }
    void print(Xml &x) const override;
};

// ----- Литералы  -----
class IntLit : public Expr {
public:
    long long value;
    explicit IntLit(long long v) {
        value = v; 
    }
    void print(Xml &x) const override;
};

class FloatLit : public Expr {
public:
    double value;
    explicit FloatLit(double v) { 
        value = v; 
    }
    void print(Xml &x) const override;
};

// мнимые: 3.5i, 2j, 1k
class ImagLit : public Expr {                    
public:
    double value;
    char unit;
    ImagLit(double v, char u) {
        value = v;
        unit = u;
    }
    void print(Xml &x) const override;
};

class StringLit : public Expr {
public:
    std::string value;
    bool raw;   //true для `...` (без экранирования)
    StringLit(std::string v, bool r) {
        value = std::move(v);
        raw = r; 
    }
    void print(Xml &x) const override;
};

class RuneLit : public Expr {    // 'a'
public:
    unsigned value;  // код символа
    explicit RuneLit(unsigned v) { 
        value = v; 
    }
    void print(Xml &x) const override;
};

class BoolLit : public Expr {
public:
    bool value;
    explicit BoolLit(bool v) {
        value = v; 
    }
    void print(Xml &x) const override;
};

class NilLit : public Expr   { public: void print(Xml &x) const override; };
class UndefLit : public Expr { public: void print(Xml &x) const override; };   // --- 

// ----- Операции -----
// один операнд: + - ! auto_cast 
class UnaryExpr : public Expr {                  
public:
    std::string op;
    Expr *operand;
    UnaryExpr(std::string o, Expr *e) {
        op = std::move(o); 
        operand = e; 
    }
    void print(Xml &x) const override;
};

// Два операнда: + - * / % %% < > == != <= >= && || or_else .. ..< ..=
class BinaryExpr : public Expr {                
public:
    std::string op;
    Expr *left, *right;
    BinaryExpr(std::string o, Expr *l, Expr *r) {
        op = std::move(o);
        left = l; 
        right = r; 
    }
    void print(Xml &x) const override;
};

// Три операнда: c ? a : b   /   a if c else b
class TernaryExpr : public Expr {               
public:
    Expr *cond, *thenExpr, *elseExpr;
    bool ifStyle;
    TernaryExpr(Expr *c, Expr *t, Expr *e, bool s) {
        cond = c; 
        thenExpr = t;
        elseExpr = e;
        ifStyle = s; 
    }
    void print(Xml &x) const override;
};

// Операция после выражения: e or_return / or_break / or_continue
class PostfixExpr : public Expr {                
public:
    std::string op;
    Expr *operand;
    PostfixExpr(std::string o, Expr *e) {
        op = std::move(o);
        operand = e; 
    }
    void print(Xml &x) const override;
};

// вызов f(a, b) 
class CallExpr : public Expr {                   
public:
    Expr *callee;  // что вызываем
    ExprList args;   // аргументы
    CallExpr(Expr *c, ExprList a) {
        callee = c;
        args = std::move(a); 
    }
    void print(Xml &x) const override;
};

// int(x), f64(x) - приведение базовым типом 
class ConvExpr : public Expr {                   
public:
    BaseType *type;
    ExprList args;
    ConvExpr(BaseType *t, ExprList a) {
        type = t; 
        args = std::move(a); 
    }
    void print(Xml &x) const override;
};

// явного приведения типа cast(f32) e - значение i как f32
class CastExpr : public Expr {                   
public:
    TypeNode *type;
    Expr *operand;
    CastExpr(TypeNode *t, Expr *e)  {
        type = t; 
        operand = e; 
    }
    void print(Xml &x) const override;
};

// доступ к элементу по индексу: a[i]
class IndexExpr : public Expr {                 
public:
    Expr *base, *index;
    IndexExpr(Expr *b, Expr *i) {
        base = b; 
        index = i;
    }
    void print(Xml &x) const override;
};

// доступ по имени после точки: a.b
class SelectorExpr : public Expr {               
public:
    Expr *base;
    std::string name;
    SelectorExpr(Expr *b, std::string n) {
        base = b; 
        name = std::move(n);
    }
    void print(Xml &x) const override;
};

// неявный селектор .Red: тип enum определяется по контексту
class ImplicitSelExpr : public Expr {           
public:
    std::string name;
    explicit ImplicitSelExpr(std::string n) {
        name = std::move(n); 
    }
    void print(Xml &x) const override;
};

// {1, 2, 3} - вложенный/безымянный список значений 
class InitList : public Expr {                  
public:
    ExprList elems;
    explicit InitList(ExprList e) {
        elems = std::move(e);
    }
    void print(Xml &x) const override;
};

// [3]int{1, 2, 3} 
class ArrayLit : public Expr {                   
public:
    TypeNode *type;
    ExprList elems;
    ArrayLit(TypeNode *t, ExprList e) {
        type = t; 
        elems = std::move(e); 
    }
    void print(Xml &x) const override;
};

// Элемент литерала структуры: x = 1  или просто 1
class LitElem : public Node {                    
public:
    std::string name; // будет пусто, если элемент без имени 
    Expr *value;
    LitElem(std::string n, Expr *v) {
        name = std::move(n); 
        value = v; 
    }
    void print(Xml &x) const override;
};

// Pair{x = 1, y = 2}, pkg.Pair{} 
class StructLit : public Expr {                  
public:
    Expr *type;       // IdExpr или SelectorExpr 
    std::vector<LitElem *> elems;
    StructLit(Expr *t, std::vector<LitElem *> e) { 
        type = t; 
        elems = std::move(e); 
    }
    void print(Xml &x) const override;
};


// -------------- Операторы ----------
// блок в фигурных скобках
class BlockStmt : public Stmt {
public:
    StmtList stmts;
    explicit BlockStmt(StmtList s) {
        stmts = std::move(s); 
    }
    void print(Xml &x) const override;
};

 // выражение отдельной строкой: f()
class ExprStmt : public Stmt {
public:
    Expr *expr;
    explicit ExprStmt(Expr *e) {
        expr = e; 
    }
    void print(Xml &x) const override;
};

// =  +=  -=  *=  /=  %=  %%=  &&=  ||= 
class AssignStmt : public Stmt {                 
public:
    std::string op;
    ExprList left, right;
    AssignStmt(std::string o, ExprList l, ExprList r) {
        op = std::move(o); 
        left = std::move(l);
        right = std::move(r);
    }
    void print(Xml &x) const override;
};

class IfStmt : public Stmt {
public:
    Stmt *init;   // if x := f(); x > 0 - может быть nullptr 
    Expr *cond;   // условие
    BlockStmt *thenBlock;     // ветка "да"
    Stmt *elseStmt;   // BlockStmt, IfStmt или nullptr 
    IfStmt(Stmt *i, Expr *c, BlockStmt *t, Stmt *e) {
        init = i; 
        cond = c; 
        thenBlock = t; 
        elseStmt = e; 
    }
    void print(Xml &x) const override;
};

// for init; cond; post  /  for cond  /  for 
class ForStmt : public Stmt {                    
public:
    Stmt *init;   // до цикла i := 0
    Expr *cond;   // условие продолжения
    Stmt *post;   // после каждой итерации
    Stmt *body;   // BlockStmt или одиночный оператор после do 
    ForStmt(Stmt *i, Expr *c, Stmt *p, Stmt *b) {
        init = i; 
        cond = c; 
        post = p; 
        body = b; 
    }
    void print(Xml &x) const override;
};

 // for a, b in expr 
class ForInStmt : public Stmt {                 
public:
    ExprList vars;   // переменные цикла
    Expr *iterable;    // по чему идём
    Stmt *body;
    ForInStmt(ExprList v, Expr *it, Stmt *b) {
        vars = std::move(v); 
        iterable = it;
        body = b; 
    }
    void print(Xml &x) const override;
};

// одна ветка case
class CaseClause : public Node {
public:
    ExprList values;   // пусто = ветка по умолчанию (case:)
    StmtList body;
    bool fallsThrough;   // есть ли fallthrough в конце
    CaseClause(ExprList v, StmtList b, bool f) {
        values = std::move(v); 
        body = std::move(b); 
        fallsThrough = f; 
    }
    void print(Xml &x) const override;
};

class SwitchStmt : public Stmt {
public:
    Stmt *init;
    Expr *tag;  // что сравниваем, может быть nullptr 
    std::vector<CaseClause *> cases;
    SwitchStmt(Stmt *i, Expr *t, std::vector<CaseClause *> c) {
        init = i; 
        tag = t; 
        cases = std::move(c); 
    }
    void print(Xml &x) const override;
};

 // return a, b
class ReturnStmt : public Stmt {
public:
    ExprList values; // пусто для "return"
    explicit ReturnStmt(ExprList v) {
        values = std::move(v);
    }
    void print(Xml &x) const override;
};

// defer: выполнить при выходе из блока : defer print("3")
class DeferStmt : public Stmt {
public:
    Stmt *stmt;
    explicit DeferStmt(Stmt *s) {
        stmt = s; 
    }
    void print(Xml &x) const override;
};

// using x
class UsingStmt : public Stmt {
public:
    Expr *expr;
    explicit UsingStmt(Expr *e) {
        expr = e; 
    }
    void print(Xml &x) const override;
};

class BreakStmt       : public Stmt { public: void print(Xml &x) const override; };
class ContinueStmt    : public Stmt { public: void print(Xml &x) const override; };
class FallthroughStmt : public Stmt { public: void print(Xml &x) const override; };


// ----------   Объявления   -----------
// x: int = 5 ; x := 5 ; a, b := 1, 2 
class VarDecl : public Decl {                    
public:
    NameList names;
    TypeNode *type;    // nullptr при := 
    ExprList values;   
    bool inferred;     // true для := 
    VarDecl(NameList n, TypeNode *t, ExprList v, bool inf) {
        names = std::move(n);
        type = t;
        values = std::move(v);
        inferred = inf; 
    }
    void print(Xml &x) const override;
};

// A :: 1 ; A: int : 1 ; Vec :: struct {...} 
class ConstDecl : public Decl {                  
public:
    NameList names;
    TypeNode *type;   // явный тип константы (A: int : 1) или nullptr 
    ExprList values;  
    TypeNode *typeValue;  // Vec :: struct {...} - константа-тип, иначе nullptr 
    ConstDecl(NameList n, TypeNode *t, ExprList v, TypeNode *tv) {
        names = std::move(n);
        type = t; 
        values = std::move(v); 
        typeValue = tv; 
    }
    void print(Xml &x) const override;
};

// main :: proc() {...} 
class ProcDecl : public Decl {                   
public:
    NameList names;
    std::vector<Field *> params;
    std::vector<TypeNode *> results;   / типы результатов
    BlockStmt *body;
    ProcDecl(NameList n, std::vector<Field *> p, std::vector<TypeNode *> r, BlockStmt *b) {
        names = std::move(n);
        params = std::move(p);
        results = std::move(r);
        body = b;
    }
    void print(Xml &x) const override;
};

// Группа процедур (перегрузка): foo :: proc { foo_int, foo_str }
class ProcGroupDecl : public Decl {              
public:
    NameList names;
    NameList members;
    ProcGroupDecl(NameList n, NameList m) {
        names = std::move(n);
        members = std::move(m);
    }
    void print(Xml &x) const override;
};

// import fmt "core:fmt" 
class ImportDecl : public Decl {                 
public:
    std::string alias;    // пусто, если нет 
    std::string path;
    ImportDecl(std::string a, std::string p) {
        alias = std::move(a);
        path = std::move(p); 
    }
    void print(Xml &x) const override;
};

// Корень дерева: вся программа
class Program : public Node {
public:
    std::string package;
    std::vector<Decl *> decls; // объявления верхнего уровня
    Program(std::string p, std::vector<Decl *> d) {
        package = std::move(p); 
        decls = std::move(d); 
    }
    void print(Xml &x) const override;
};



// ------------ Вывод дерева в DOT ----------------
/* Класс-«сборщик»: узлы при печати вызывают open/leaf/close, а Xml запоминает
   получившееся дерево. Потом оно выводится в формате DOT */
class Xml {
public:
    typedef std::vector<std::pair<std::string, std::string> > Attrs;
    struct TNode {
        std::string tag;   // название узла
        std::string edgeLabel; // подпись на стрелке от родителя
        Attrs attrs;
        bool group = false;   // служебная группа (names, args ...)
        std::vector<TNode *> kids;   // дети
    };

    Xml();
    ~Xml();
    Xml(const Xml &) = delete;   // копирование запрещено,
    Xml &operator=(const Xml &) = delete; // чтобы не освободить узлы дважды
     // open: начать узел с детьми; close: закончить его; leaf: узел без детей
    void open(const std::string &tag, const Node *n = nullptr, const Attrs &a = Attrs(), const std::string &edge = "");
    void leaf(const std::string &tag, const Node *n = nullptr, const Attrs &a = Attrs(), const std::string &edge = "");
    void close();
    void write(std::ostream &out) const;   // вывод в формате DOT
    void nextEdge(const std::string &e) { pendingEdge = e; } // подпись для следующей стрелки

    private:
        std::string pendingEdge;
        TNode *super;    // служебный самый верхний узел
        std::vector<TNode *> stack;    // открытые узлы; верхний - текущий родитель
        TNode *add(const std::string &tag, const Attrs &a, const std::string &edge = "");
};

// Напечатать дерево, начиная с root
void print_tree(std::ostream &out, const Node *root);

extern Program *root;   // корень дерева, заполняется парсером 

#endif

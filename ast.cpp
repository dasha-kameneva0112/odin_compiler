#include "ast.h"

#include <ostream>
#include <sstream>

Program *root = nullptr; //корень, объявленный в ast.h через extern

// Xml - сборка дерева и вывод в разных форматах
Xml::Xml() : super(new TNode()) { 
    stack.push_back(super); 
}

// освобождение памяти потомков, а после самого узла
static void free_tree(Xml::TNode *n){
    for (Xml::TNode *k : n->kids) free_tree(k);
    delete n;
}

//Деструктор: освобождение памяти дерева
Xml::~Xml() { 
    free_tree(super); 
}

// Добавление узла в дерево и добавление к родителю
Xml::TNode *Xml::add(const std::string &tag, const Attrs &a, const std::string &edge){
    TNode *t = new TNode(); 
    t->tag = tag;    
    if (!edge.empty()) {   // подпись стрелки 
        t->edgeLabel = edge;
    } else if (!pendingEdge.empty()) {  // (отложенная подпись стрелки) подпись стрелки, идущей от родителя к дочернему узлу
        t->edgeLabel = pendingEdge;
        pendingEdge.clear();
    }
    t->attrs = a;
	stack.back()->kids.push_back(t); // добавление к родителю детей
    return t;
}

// Открыть узел, у которого будут дети
void Xml::open(const std::string &tag, const Node *n, const Attrs &a, const std::string &edge)
{
    TNode *t = add(tag, a, edge);
    t->group = (n == nullptr);   // open без узла - служебная группа (как «папка» для args - ее не рисует)
	stack.push_back(t);  // последний элемент стека - текущий родитель для последующих детей
}

// Добавить узел без детей: в стек он не кладётся
void Xml::leaf(const std::string &tag, const Node *, const Attrs &a, const std::string &edge)
{
    add(tag, a, edge);
}

// Закрыть текущий узел: вернуться к его родителю
void Xml::close() { 
    stack.pop_back(); 
}


// Функция экранирования - позволяет правильно разбирать строку n3 [label="\"hi\""];   
static std::string dot_esc(const std::string &s)
{
    std::string r;
    for (char c : s) {
        if (c == '"' || c == '\\') { 
            r += '\\'; 
            r += c;
        }
        else if (c == '\n') r += "\\n";
        else r += c;
    }
    return r;
}

// Поиск значение свойства по названию; если его нет, вернуть ""
static std::string attr(const Xml::TNode *t, const char *key)
{
    for (const auto &p : t->attrs) 
        if (p.first == key) 
            return p.second;
    return "";
}

// короткая подпись узла в DOT
static std::string dot_text(const Xml::TNode *t)
{
    const std::string &g = t->tag;
    if (g == "Id" || g == "NamedType" || g == "BaseType") return attr(t, "name");
    if (g == "name")      return attr(t, "text");
    if (g == "Int" || g == "Float" || g == "Rune" || g == "Bool") return attr(t, "value");
    if (g == "Imag")      return attr(t, "value") + attr(t, "unit");
    if (g == "String")    return attr(t, "raw") == "true" ? "`" + attr(t, "value") + "`"
                                                          : "\"" + attr(t, "value") + "\"";
    if (g == "Nil")       return "nil";
    if (g == "Undef")     return "---";
    if (g == "Unary" || g == "Binary" || g == "Postfix" || g == "Assign") return attr(t, "op");
    if (g == "Selector")  return "." + attr(t, "name");
    if (g == "ImplicitSel") return "." + attr(t, "name");
    if (g == "Ternary")   return attr(t, "style") == "if" ? "if else" : "?:";
    if (g == "Call")      return "Call";
    if (g == "Conv")      return "Conversion";
    if (g == "Named")     return attr(t, "name") + " =";
    if (g == "EnumItem")  return attr(t, "name");
    if (g == "VarDecl")   return attr(t, "inferred") == "true" ? "Var :=" : "Var";
    if (g == "ConstDecl") return "Const";
    if (g == "Import")    return "import " + attr(t, "alias") + (attr(t, "alias").empty() ? "" : " ") + attr(t, "path");
    if (g == "If") {
        for (const Xml::TNode *k : t->kids) if (k->tag == "else") return "If else";
        return "If";
    }
    if (g == "Case")      return attr(t, "default") == "true" ? "default" : "case";
    if (g == "ArrayType") return "[" + attr(t, "kind") + "]";
    return g;
}

//нарисовать узел, стрелку и всех детей
static void write_dot(std::ostream &out, const Xml::TNode *t, int &counter, int parent, const std::string &edge)
{
    int id = counter++; // взять текущий номер родителя, потом увеличить счётчик
    out << "  n" << id << " [label=\"" << dot_esc(dot_text(t)) << "\", shape=ellipse];\n";
    if (parent >= 0) {
        out << "  n" << parent << " -> n" << id;
        if (!edge.empty()) out << " [label=\"" << dot_esc(edge) << "\"]";
        out << ";\n";
    }
    for (const Xml::TNode *k : t->kids) {
        if (!k->group) {                       // обычный потомок: подпись - его собственная
            write_dot(out, k, counter, id, k->edgeLabel);
            continue;
        }
        // служебная группа не рисуется: её элементы цепляются прямо к родителю
        const std::string &role = k->edgeLabel.empty() ? k->tag : k->edgeLabel;
        for (const Xml::TNode *gk : k->kids) {
            std::string e = role;
            if (k->kids.size() > 1 && !gk->edgeLabel.empty()) e += "[" + gk->edgeLabel + "]";
            write_dot(out, gk, counter, id, e);
        }
    }
}

// Вывод дерева в формате DOT
void Xml::write(std::ostream &out) const
{
    out << "digraph AST {\n  node [shape=box, fontname=\"Helvetica\"];\n";
    int counter = 0;
    for (const TNode *k : super->kids) write_dot(out, k, counter, -1, "");
    out << "}\n";
}

void print_tree(std::ostream &out, const Node *r)
{
    Xml x;
    if (r) r->print(x);
    x.write(out);
}

// Вспомогательные функции вывода
static void opt(Xml &x, const Node *n, const std::string &edge = "")
{
    if (!n) return;
    if (!edge.empty()) x.nextEdge(edge);
    n->print(x);
}

// вложенная секция: <name> ... </name>, пропускается, если список пуст 
template <class T>
static void group(Xml &x, const char *name, const std::vector<T *> &v, const std::string &edge = "")
{
    if (v.empty()) return;
    x.open(name, nullptr, {}, edge);
    for (size_t i = 0; i < v.size(); i++) {
        opt(x, v[i], std::to_string(i));
    }
    x.close();
}

static void group1(Xml &x, const char *name, const Node *n, const std::string &edge = "")
{
    if (!n) return;
    x.open(name, nullptr, {}, edge);
    n->print(x);
    x.close();
}

static void names(Xml &x, const char *tag, const NameList &v)
{
    for (size_t i = 0; i < v.size(); i++) {
        x.leaf(tag, nullptr, {{"text", v[i]}}, std::to_string(i));
    }
}

static void namegroup(Xml &x, const char *name, const NameList &v, const std::string &edge = "")
{
    if (v.empty()) return;
    x.open(name, nullptr, {}, edge);
    names(x, "name", v);
    x.close();
}

// Типы
void NamedType::print(Xml &x) const { x.leaf("NamedType", this, {{"name", name}}); }
void BaseType::print(Xml &x) const  { x.leaf("BaseType", this, {{"name", name}}); }

void ArrayType::print(Xml &x) const
{
    static const char *k[] = {"fixed", "inferred", "slice", "dynamic"};
    x.open("ArrayType", this, {{"kind", k[kind]}});
    group1(x, "len", len);
    group1(x, "elem", elem);
    x.close();
}

void Field::print(Xml &x) const
{
    x.open("Field", this, {{"using", usingField ? "true" : "false"}});
    namegroup(x, "names", names);
    group1(x, "type", type);
    x.close();
}

void StructType::print(Xml &x) const
{
    x.open("StructType", this);
    for (const Field *f : fields) opt(x, f);
    x.close();
}

void EnumItem::print(Xml &x) const
{
    if (!value) { x.leaf("EnumItem", this, {{"name", name}}); return; }
    x.open("EnumItem", this, {{"name", name}});
    opt(x, value);
    x.close();
}

void EnumType::print(Xml &x) const
{
    x.open("EnumType", this);
    for (const EnumItem *i : items) opt(x, i);
    x.close();
}


// Выражения
void IdExpr::print(Xml &x) const    { x.leaf("Id", this, {{"name", name}}); }
void IntLit::print(Xml &x) const    { x.leaf("Int", this, {{"value", std::to_string(value)}}); }
void RuneLit::print(Xml &x) const   { x.leaf("Rune", this, {{"value", std::to_string(value)}}); }
void BoolLit::print(Xml &x) const   { x.leaf("Bool", this, {{"value", value ? "true" : "false"}}); }
void NilLit::print(Xml &x) const    { x.leaf("Nil", this); }
void UndefLit::print(Xml &x) const  { x.leaf("Undef", this); }

void FloatLit::print(Xml &x) const
{
    std::ostringstream s; s.precision(17); s << value;
    x.leaf("Float", this, {{"value", s.str()}});
}

void ImagLit::print(Xml &x) const
{
    std::ostringstream s; s.precision(17); s << value;
    x.leaf("Imag", this, {{"value", s.str()}, {"unit", std::string(1, unit)}});
}

void StringLit::print(Xml &x) const
{
    x.leaf("String", this, {{"value", value}, {"raw", raw ? "true" : "false"}});
}

void UnaryExpr::print(Xml &x) const
{
    x.open("Unary", this, {{"op", op}});
    opt(x, operand, "operand");
    x.close();
}

void BinaryExpr::print(Xml &x) const
{
    x.open("Binary", this, {{"op", op}});
    opt(x, left, "left");
    opt(x, right, "right");
    x.close();
}

void TernaryExpr::print(Xml &x) const
{
    x.open("Ternary", this, {{"style", ifStyle ? "if" : "?:"}});
    group1(x, "cond", cond);
    group1(x, "then", thenExpr);
    group1(x, "else", elseExpr);
    x.close();
}

void PostfixExpr::print(Xml &x) const
{
    x.open("Postfix", this, {{"op", op}});
    opt(x, operand);
    x.close();
}

void CallExpr::print(Xml &x) const
{
    x.open("Call", this);
    group1(x, "callee", callee);
    group(x, "args", args);
    x.close();
}

void ConvExpr::print(Xml &x) const
{
    x.open("Conv", this);
    opt(x, type);
    group(x, "args", args);
    x.close();
}

void CastExpr::print(Xml &x) const
{
    x.open("Cast", this);
    group1(x, "type", type);
    group1(x, "operand", operand);
    x.close();
}

void IndexExpr::print(Xml &x) const
{
    x.open("Index", this);
    group1(x, "base", base);
    group1(x, "index", index);
    x.close();
}

void SelectorExpr::print(Xml &x) const
{
    x.open("Selector", this, {{"name", name}});
    opt(x, base);
    x.close();
}

void ImplicitSelExpr::print(Xml &x) const { x.leaf("ImplicitSel", this, {{"name", name}}); }

void InitList::print(Xml &x) const
{
    x.open("InitList", this);
    for (const Expr *e : elems) opt(x, e);
    x.close();
}

void ArrayLit::print(Xml &x) const
{
    x.open("ArrayLit", this);
    group1(x, "type", type);
    group(x, "elems", elems);
    x.close();
}

void LitElem::print(Xml &x) const
{
    if (name.empty()) { 
        opt(x, value); 
        return; 
    }  // безымянный элемент - просто значение 

    x.open("Named", this, {{"name", name}});
    opt(x, value);
    x.close();
}

void StructLit::print(Xml &x) const
{
    x.open("StructLit", this);
    group1(x, "type", type);
    group(x, "elems", elems);
    x.close();
}


// Операторы
void BlockStmt::print(Xml &x) const
{
    x.open("Block", this);
    for (size_t i = 0; i < stmts.size(); i++) opt(x, stmts[i], std::to_string(i));
    x.close();
}

void ExprStmt::print(Xml &x) const
{
    x.open("ExprStmt", this);
    opt(x, expr);
    x.close();
}

void AssignStmt::print(Xml &x) const
{
    x.open("Assign", this, {{"op", op}});
    group(x, "lhs", lhs);
    group(x, "rhs", rhs);
    x.close();
}

void IfStmt::print(Xml &x) const
{
    x.open("If", this);
    group1(x, "init", init, "init");
    group1(x, "cond", cond, "cond");
    group1(x, "then", thenBlock, "then");
    group1(x, "else", elseStmt, "else");
    x.close();
}

void ForStmt::print(Xml &x) const
{
    x.open("For", this);
    group1(x, "init", init);
    group1(x, "cond", cond);
    group1(x, "post", post);
    group1(x, "body", body);
    x.close();
}

void ForInStmt::print(Xml &x) const
{
    x.open("ForIn", this);
    group(x, "vars", vars);
    group1(x, "iterable", iterable);
    group1(x, "body", body);
    x.close();
}

void CaseClause::print(Xml &x) const
{
    x.open("Case", this, {{"default", values.empty() ? "true" : "false"}, {"fallthrough", fallsThrough ? "true" : "false"}});
    group(x, "values", values);
    group(x, "body", body);
    x.close();
}

void SwitchStmt::print(Xml &x) const
{
    x.open("Switch", this);
    group1(x, "init", init);
    group1(x, "tag", tag);
    for (const CaseClause *c : cases) opt(x, c);
    x.close();
}

void ReturnStmt::print(Xml &x) const
{
    if (values.empty()) { 
        x.leaf("Return", this); 
        return; 
    }
    x.open("Return", this);
    for (const Expr *e : values) opt(x, e);
    x.close();
}

void DeferStmt::print(Xml &x) const
{
    x.open("Defer", this);
    opt(x, stmt);
    x.close();
}

void UsingStmt::print(Xml &x) const
{
    x.open("Using", this);
    opt(x, expr);
    x.close();
}

void BreakStmt::print(Xml &x) const       { x.leaf("Break", this); }
void ContinueStmt::print(Xml &x) const    { x.leaf("Continue", this); }
void FallthroughStmt::print(Xml &x) const { x.leaf("Fallthrough", this); }


// Объявления
void VarDecl::print(Xml &x) const
{
    x.open("VarDecl", this, {{"inferred", inferred ? "true" : "false"}});
    namegroup(x, "names", names, "names");
    group1(x, "type", type, "type");
    group(x, "values", values, "values");
    x.close();
}

void ConstDecl::print(Xml &x) const
{
    x.open("ConstDecl", this);
    namegroup(x, "names", names);
    group1(x, "type", type);
    group(x, "values", values);
    group1(x, "typeValue", typeValue);
    x.close();
}

void ProcDecl::print(Xml &x) const
{
    x.open("ProcDecl", this);
    namegroup(x, "names", names);
    group(x, "params", params);
    group(x, "results", results);
    opt(x, body);
    x.close();
}

void ProcGroupDecl::print(Xml &x) const
{
    x.open("ProcGroup", this);
    namegroup(x, "names", names);
    namegroup(x, "members", members);
    x.close();
}

void ImportDecl::print(Xml &x) const
{
    x.leaf("Import", this, {{"alias", alias}, {"path", path}});
}

void Program::print(Xml &x) const
{
    x.open("Program", this, {{"package", package}});
    for (const Decl *d : decls) opt(x, d);
    x.close();
}

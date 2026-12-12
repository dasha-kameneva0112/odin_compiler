#include "ast.h"

#include <iostream>
#include <sstream>

Program *root = nullptr;

/* ============================================================
 *  Xml - сборка дерева и вывод в разных форматах
 * ============================================================ */

Xml::Xml() : super(new TNode()) { stack.push_back(super); }

static void free_tree(Xml::TNode *n)
{
    for (Xml::TNode *k : n->kids) free_tree(k);
    delete n;
}

Xml::~Xml() { free_tree(super); }

Xml::TNode *Xml::add(const std::string &tag, const Node *n, const Attrs &a)
{
    TNode *t = new TNode();
    t->tag = tag;
    t->attrs = a;
    t->line = n ? n->line : 0;
    stack.back()->kids.push_back(t);
    return t;
}

void Xml::open(const std::string &tag, const Node *n, const Attrs &a)
{
    stack.push_back(add(tag, n, a));
}

void Xml::leaf(const std::string &tag, const Node *n, const Attrs &a)
{
    add(tag, n, a);
}

void Xml::close() { stack.pop_back(); }

/* ---------- экранирование ---------- */

static std::string esc(const std::string &s)
{
    std::string r;
    for (char c : s) {
        switch (c) {
        case '<':  r += "&lt;";   break;
        case '>':  r += "&gt;";   break;
        case '&':  r += "&amp;";  break;
        case '"':  r += "&quot;"; break;
        case '\n': r += "&#10;";  break;
        case '\t': r += "&#9;";   break;
        default:   r += c;
        }
    }
    return r;
}

/* подпись узла для текстового дерева и DOT: Tag key=value key=value */
static std::string label(const Xml::TNode *t)
{
    std::string r = t->tag;
    for (const auto &p : t->attrs) {
        if (p.second == "false") continue;          /* булевы "нет" - шум */
        std::string v;
        for (char c : p.second) {
            if (c == '\n') v += "\\n";
            else if (c == '\t') v += "\\t";
            else v += c;
        }
        r += ' ' + p.first + '=' + v;
    }
    return r;
}

/* ---------- XML ---------- */

static void write_xml(std::ostream &out, const Xml::TNode *t, int depth)
{
    std::string pad(depth * 2, ' ');
    out << pad << '<' << t->tag;
    for (const auto &p : t->attrs) out << ' ' << p.first << "=\"" << esc(p.second) << '"';
    if (t->line) out << " line=\"" << t->line << '"';
    if (t->kids.empty()) { out << "/>\n"; return; }
    out << ">\n";
    for (const Xml::TNode *k : t->kids) write_xml(out, k, depth + 1);
    out << pad << "</" << t->tag << ">\n";
}

/* ---------- дерево в терминале ---------- */

static void write_tree(std::ostream &out, const Xml::TNode *t, const std::string &prefix, bool isLast, bool isRoot)
{
    if (isRoot) {
        out << label(t) << '\n';
    } else {
        out << prefix << (isLast ? "\xE2\x94\x94\xE2\x94\x80\xE2\x94\x80 "     /* └── */
                                 : "\xE2\x94\x9C\xE2\x94\x80\xE2\x94\x80 ")    /* ├── */
            << label(t) << '\n';
    }
    std::string childPrefix = isRoot ? "" : prefix + (isLast ? "    " : "\xE2\x94\x82   ");  /* │   */
    for (size_t i = 0; i < t->kids.size(); i++)
        write_tree(out, t->kids[i], childPrefix, i + 1 == t->kids.size(), false);
}

/* ---------- DOT (Graphviz) ---------- */

static std::string dot_esc(const std::string &s)
{
    std::string r;
    for (char c : s) {
        if (c == '"' || c == '\\') { r += '\\'; r += c; }
        else if (c == '\n') r += "\\n";
        else r += c;
    }
    return r;
}

static void write_dot(std::ostream &out, const Xml::TNode *t, int &counter, int parent)
{
    int id = counter++;
    out << "  n" << id << " [label=\"" << dot_esc(label(t)) << "\"";
    if (!t->line) out << ", style=dashed, shape=ellipse";      /* служебные группы */
    out << "];\n";
    if (parent >= 0) out << "  n" << parent << " -> n" << id << ";\n";
    for (const Xml::TNode *k : t->kids) write_dot(out, k, counter, id);
}

void Xml::write(std::ostream &out, Format fmt) const
{
    switch (fmt) {
    case Format::Xml:
        out << "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n";
        for (const TNode *k : super->kids) write_xml(out, k, 0);
        break;
    case Format::Tree:
        for (const TNode *k : super->kids) write_tree(out, k, "", true, true);
        break;
    case Format::Dot: {
        out << "digraph AST {\n  node [shape=box, fontname=\"Helvetica\"];\n";
        int counter = 0;
        for (const TNode *k : super->kids) write_dot(out, k, counter, -1);
        out << "}\n";
        break;
    }
    }
}

void print_tree(std::ostream &out, const Node *r, Format fmt)
{
    Xml x;
    if (r) r->print(x);
    x.write(out, fmt);
}

/* ============================================================
 *  Вспомогательные функции вывода
 * ============================================================ */

static void opt(Xml &x, const Node *n) { if (n) n->print(x); }

/* вложенная секция: <name> ... </name>, пропускается, если список пуст */
template <class T>
static void group(Xml &x, const char *name, const std::vector<T *> &v)
{
    if (v.empty()) return;
    x.open(name);
    for (const T *p : v) opt(x, p);
    x.close();
}

static void group1(Xml &x, const char *name, const Node *n)
{
    if (!n) return;
    x.open(name);
    n->print(x);
    x.close();
}

static void names(Xml &x, const char *tag, const NameList &v)
{
    for (const auto &s : v) x.leaf(tag, nullptr, {{"text", s}});
}

static void namegroup(Xml &x, const char *name, const NameList &v)
{
    if (v.empty()) return;
    x.open(name);
    names(x, "name", v);
    x.close();
}

/* ============================================================
 *  Типы
 * ============================================================ */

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

/* ============================================================
 *  Выражения
 * ============================================================ */

void IdExpr::print(Xml &x) const    { x.leaf("Id", this, {{"name", name}}); }
void IntLit::print(Xml &x) const    { x.leaf("Int", this, {{"value", std::to_string(value)}}); }
void RuneLit::print(Xml &x) const   { x.leaf("Rune", this, {{"value", std::to_string(value)}}); }
void BoolLit::print(Xml &x) const   { x.leaf("Bool", this, {{"value", value ? "true" : "false"}}); }
void NilLit::print(Xml &x) const    { x.leaf("Nil", this); }
void UndefLit::print(Xml &x) const  { x.leaf("Undef", this); }

void FloatLit::print(Xml &x) const
{
    std::ostringstream s; s << value;
    x.leaf("Float", this, {{"value", s.str()}});
}

void ImagLit::print(Xml &x) const
{
    std::ostringstream s; s << value;
    x.leaf("Imag", this, {{"value", s.str()}, {"unit", std::string(1, unit)}});
}

void StringLit::print(Xml &x) const
{
    x.leaf("String", this, {{"value", value}, {"raw", raw ? "true" : "false"}});
}

void UnaryExpr::print(Xml &x) const
{
    x.open("Unary", this, {{"op", op}});
    opt(x, operand);
    x.close();
}

void BinaryExpr::print(Xml &x) const
{
    x.open("Binary", this, {{"op", op}});
    opt(x, left);
    opt(x, right);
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
    if (name.empty()) { opt(x, value); return; }     /* безымянный элемент - просто значение */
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

/* ============================================================
 *  Операторы
 * ============================================================ */

void BlockStmt::print(Xml &x) const
{
    x.open("Block", this);
    for (const Stmt *s : stmts) opt(x, s);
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
    group1(x, "init", init);
    group1(x, "cond", cond);
    group1(x, "then", thenBlock);
    group1(x, "else", elseStmt);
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
    x.open("Case", this, {{"default", values.empty() ? "true" : "false"},
                          {"fallthrough", fallsThrough ? "true" : "false"}});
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
    if (values.empty()) { x.leaf("Return", this); return; }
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

/* ============================================================
 *  Объявления
 * ============================================================ */

void VarDecl::print(Xml &x) const
{
    x.open("VarDecl", this, {{"inferred", inferred ? "true" : "false"}});
    namegroup(x, "names", names);
    group1(x, "type", type);
    group(x, "values", values);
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

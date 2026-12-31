#include "openscad_ast.hpp"

#include "sx/variables.hpp"

#include <cctype>
#include <cmath>
#include <cstdlib>
#include <map>
#include <set>
#include <sstream>
#include <stdexcept>
#include <string_view>

namespace sx::oscad {
namespace {

enum class Tok {
    Eof,
    Ident,
    Number,
    String,
    LParen,
    RParen,
    LBrack,
    RBrack,
    LBrace,
    RBrace,
    Comma,
    Semicolon,
    Equals,
    Plus,
    Minus,
    Star,
    Slash,
    Percent,
    Caret,
    EqEq,
    Ne,
    Lt,
    Gt,
    Le,
    Ge,
    AndAnd,
    OrOr,
    Not,
    Question,
    Colon,
};

struct Token {
    Tok kind = Tok::Eof;
    std::string text;
    double num = 0;
    int line = 1;
};

struct Lexer {
    std::string_view s;
    size_t i = 0;
    int line = 1;
    std::string pending_comment;

    explicit Lexer(const std::string& src) : s(src) {}

    void skip_ws_and_comments() {
        pending_comment.clear();
        for (;;) {
            while (i < s.size() && std::isspace(static_cast<unsigned char>(s[i]))) {
                if (s[i] == '\n') ++line;
                ++i;
            }
            if (i + 1 < s.size() && s[i] == '/' && s[i + 1] == '/') {
                i += 2;
                size_t start = i;
                while (i < s.size() && s[i] != '\n') ++i;
                pending_comment = s.substr(start, i - start);
                continue;
            }
            if (i + 1 < s.size() && s[i] == '/' && s[i + 1] == '*') {
                i += 2;
                while (i + 1 < s.size() && !(s[i] == '*' && s[i + 1] == '/')) {
                    if (s[i] == '\n') ++line;
                    ++i;
                }
                if (i + 1 < s.size()) i += 2;
                continue;
            }
            if (i < s.size() && s[i] == '#') {  // CSG debug modifier (not an operator)
                ++i;
                continue;
            }
            break;
        }
    }

    Token next() {
        skip_ws_and_comments();
        Token t;
        t.line = line;
        if (i >= s.size()) {
            t.kind = Tok::Eof;
            return t;
        }
        char c = s[i];
        auto eat = [&](Tok k, size_t n, const char* tx = nullptr) {
            t.kind = k;
            t.text = tx ? tx : s.substr(i, n);
            i += n;
            return t;
        };
        if (c == '(') return eat(Tok::LParen, 1);
        if (c == ')') return eat(Tok::RParen, 1);
        if (c == '[') return eat(Tok::LBrack, 1);
        if (c == ']') return eat(Tok::RBrack, 1);
        if (c == '{') return eat(Tok::LBrace, 1);
        if (c == '}') return eat(Tok::RBrace, 1);
        if (c == ',') return eat(Tok::Comma, 1);
        if (c == ';') return eat(Tok::Semicolon, 1);
        if (c == '?') return eat(Tok::Question, 1);
        if (c == ':') return eat(Tok::Colon, 1);
        if (c == '+') return eat(Tok::Plus, 1);
        if (c == '-') return eat(Tok::Minus, 1);
        if (c == '*') return eat(Tok::Star, 1);
        if (c == '/') return eat(Tok::Slash, 1);
        if (c == '%') return eat(Tok::Percent, 1);
        if (c == '^') return eat(Tok::Caret, 1);
        if (c == '!' && i + 1 < s.size() && s[i + 1] == '=') return eat(Tok::Ne, 2, "!=");
        if (c == '!') return eat(Tok::Not, 1);
        if (c == '=' && i + 1 < s.size() && s[i + 1] == '=') return eat(Tok::EqEq, 2, "==");
        if (c == '=') return eat(Tok::Equals, 1);
        if (c == '<' && i + 1 < s.size() && s[i + 1] == '=') return eat(Tok::Le, 2, "<=");
        if (c == '<') return eat(Tok::Lt, 1);
        if (c == '>' && i + 1 < s.size() && s[i + 1] == '=') return eat(Tok::Ge, 2, ">=");
        if (c == '>') return eat(Tok::Gt, 1);
        if (c == '&' && i + 1 < s.size() && s[i + 1] == '&') return eat(Tok::AndAnd, 2, "&&");
        if (c == '|' && i + 1 < s.size() && s[i + 1] == '|') return eat(Tok::OrOr, 2, "||");
        if (c == '"' || c == '\'') {
            char q = c;
            ++i;
            std::string out;
            while (i < s.size() && s[i] != q) {
                if (s[i] == '\\' && i + 1 < s.size()) {
                    ++i;
                    out.push_back(s[i++]);
                } else {
                    if (s[i] == '\n') ++line;
                    out.push_back(s[i++]);
                }
            }
            if (i < s.size()) ++i;
            t.kind = Tok::String;
            t.text = out;
            return t;
        }
        if (std::isdigit(static_cast<unsigned char>(c)) ||
            (c == '.' && i + 1 < s.size() && std::isdigit(static_cast<unsigned char>(s[i + 1])))) {
            size_t start = i;
            while (i < s.size() && (std::isdigit(static_cast<unsigned char>(s[i])) || s[i] == '.'))
                ++i;
            if (i < s.size() && (s[i] == 'e' || s[i] == 'E')) {
                ++i;
                if (i < s.size() && (s[i] == '+' || s[i] == '-')) ++i;
                while (i < s.size() && std::isdigit(static_cast<unsigned char>(s[i]))) ++i;
            }
            t.kind = Tok::Number;
            t.text = s.substr(start, i - start);
            t.num = std::strtod(t.text.c_str(), nullptr);
            return t;
        }
        if (std::isalpha(static_cast<unsigned char>(c)) || c == '_' || c == '$') {
            size_t start = i;
            ++i;
            while (i < s.size() && (std::isalnum(static_cast<unsigned char>(s[i])) || s[i] == '_' ||
                                    s[i] == '$'))
                ++i;
            t.kind = Tok::Ident;
            t.text = s.substr(start, i - start);
            return t;
        }
        // skip unknown
        ++i;
        return next();
    }
};

std::string expr_to_formula(const json& j);

struct Parser {
    Lexer lex;
    Token tok;
    Script script;
    std::string error;
    int err_line = 0;

    explicit Parser(const std::string& src) : lex(src) { tok = lex.next(); }

    [[noreturn]] void fail(const std::string& m) {
        err_line = tok.line;
        throw std::runtime_error(m);
    }

    bool eat(Tok k) {
        if (tok.kind != k) return false;
        tok = lex.next();
        return true;
    }

    void expect(Tok k, const char* what) {
        if (!eat(k)) fail(std::string("expected ") + what);
    }

    bool is_ident(const char* w) const { return tok.kind == Tok::Ident && tok.text == w; }

    std::string expr_text_from(const std::string& /*unused*/) { return {}; }

    json parse_expr() { return parse_ternary(); }

    json parse_ternary() {
        json c = parse_or();
        if (tok.kind == Tok::Question) {
            tok = lex.next();
            json a = parse_ternary();
            expect(Tok::Colon, "':'");
            json b = parse_ternary();
            return json{{"op", "?"}, {"a", c}, {"b", a}, {"c", b}};
        }
        return c;
    }

    json parse_or() {
        json v = parse_and();
        while (tok.kind == Tok::OrOr) {
            tok = lex.next();
            v = json{{"op", "||"}, {"a", v}, {"b", parse_and()}};
        }
        return v;
    }

    json parse_and() {
        json v = parse_cmp();
        while (tok.kind == Tok::AndAnd) {
            tok = lex.next();
            v = json{{"op", "&&"}, {"a", v}, {"b", parse_cmp()}};
        }
        return v;
    }

    json parse_cmp() {
        json v = parse_add();
        if (tok.kind == Tok::EqEq || tok.kind == Tok::Ne || tok.kind == Tok::Lt ||
            tok.kind == Tok::Gt || tok.kind == Tok::Le || tok.kind == Tok::Ge) {
            std::string op = tok.text;
            tok = lex.next();
            v = json{{"op", op}, {"a", v}, {"b", parse_add()}};
        }
        return v;
    }

    json parse_add() {
        json v = parse_mul();
        while (tok.kind == Tok::Plus || tok.kind == Tok::Minus) {
            std::string op = tok.kind == Tok::Plus ? "+" : "-";
            tok = lex.next();
            v = json{{"op", op}, {"a", v}, {"b", parse_mul()}};
        }
        return v;
    }

    json parse_mul() {
        json v = parse_pow();
        while (tok.kind == Tok::Star || tok.kind == Tok::Slash || tok.kind == Tok::Percent) {
            std::string op = tok.kind == Tok::Star ? "*" : (tok.kind == Tok::Slash ? "/" : "%");
            tok = lex.next();
            v = json{{"op", op}, {"a", v}, {"b", parse_pow()}};
        }
        return v;
    }

    json parse_pow() {
        json v = parse_unary();
        if (tok.kind == Tok::Caret) {
            tok = lex.next();
            v = json{{"op", "^"}, {"a", v}, {"b", parse_pow()}};
        }
        return v;
    }

    json parse_unary() {
        if (tok.kind == Tok::Minus) {
            tok = lex.next();
            return json{{"op", "neg"}, {"a", parse_unary()}};
        }
        if (tok.kind == Tok::Plus) {
            tok = lex.next();
            return parse_unary();
        }
        if (tok.kind == Tok::Not) {
            tok = lex.next();
            return json{{"op", "!"}, {"a", parse_unary()}};
        }
        return parse_primary();
    }

    json parse_primary() {
        if (tok.kind == Tok::Number) {
            json v = tok.num;
            tok = lex.next();
            return v;
        }
        if (tok.kind == Tok::String) {
            json v = tok.text;
            tok = lex.next();
            return v;
        }
        if (tok.kind == Tok::LBrack) return parse_list();
        if (tok.kind == Tok::LParen) {
            tok = lex.next();
            json v = parse_expr();
            expect(Tok::RParen, "')'");
            return v;
        }
        if (tok.kind == Tok::Ident) {
            std::string name = tok.text;
            tok = lex.next();
            if (name == "true") return true;
            if (name == "false") return false;
            if (name == "undef") return nullptr;
            if (name == "PI" || name == "pi") return 3.14159265358979323846;
            if (tok.kind == Tok::LParen) {
                auto args = parse_arglist();
                json call = {{"call", name}, {"args", args.second}, {"named", args.first}};
                return call;
            }
            if (tok.kind == Tok::LBrack) {
                tok = lex.next();
                json idx = parse_expr();
                expect(Tok::RBrack, "']'");
                return json{{"index", name}, {"i", idx}};
            }
            return json{{"id", name}};
        }
        fail("unexpected expression");
    }

    std::pair<json, json> parse_arglist() {
        json named = json::object();
        json pos = json::array();
        expect(Tok::LParen, "'('");
        if (tok.kind != Tok::RParen) {
            for (;;) {
                if (tok.kind == Tok::Ident) {
                    Token look = tok;
                    // named arg: ident '=' expr
                    Lexer saved = lex;
                    Token saved_tok = tok;
                    tok = lex.next();
                    if (tok.kind == Tok::Equals) {
                        tok = lex.next();
                        named[look.text] = parse_expr();
                    } else {
                        lex = saved;
                        tok = saved_tok;
                        pos.push_back(parse_expr());
                    }
                } else {
                    pos.push_back(parse_expr());
                }
                if (!eat(Tok::Comma)) break;
            }
        }
        expect(Tok::RParen, "')'");
        return {named, pos};
    }

    json parse_list() {
        expect(Tok::LBrack, "'['");
        json items = json::array();
        json start, step, end;
        int colons = 0;
        if (tok.kind != Tok::RBrack) {
            json first = parse_expr();
            if (tok.kind == Tok::Colon) {
                start = first;
                tok = lex.next();
                json second = parse_expr();
                ++colons;
                if (tok.kind == Tok::Colon) {
                    step = second;
                    tok = lex.next();
                    end = parse_expr();
                    ++colons;
                } else {
                    step = 1;
                    end = second;
                }
                expect(Tok::RBrack, "']'");
                return json{{"range", true}, {"start", start}, {"step", step}, {"end", end}};
            }
            items.push_back(first);
            while (eat(Tok::Comma)) {
                if (tok.kind == Tok::RBrack) break;
                items.push_back(parse_expr());
            }
        }
        expect(Tok::RBrack, "']'");
        (void)colons;
        return items;
    }

    Node parse_call_node(const std::string& name, int line) {
        auto args = parse_arglist();
        Node n;
        n.kind = kind_from(name);
        n.name = name;
        n.line = line;
        n.args = args.first;
        if (!args.second.empty()) n.args["_pos"] = args.second;
        if (tok.kind == Tok::LBrace) {
            n.children = parse_block();
        } else if (tok.kind == Tok::Ident || tok.kind == Tok::LBrace || is_ident("if") ||
                   is_ident("for") || is_ident("let") || is_ident("intersection_for")) {
            n.children.push_back(parse_statement(false));
        } else {
            eat(Tok::Semicolon);
        }
        return n;
    }

    std::vector<Node> parse_block() {
        expect(Tok::LBrace, "'{'");
        std::vector<Node> body;
        while (tok.kind != Tok::RBrace && tok.kind != Tok::Eof) {
            Node n = parse_statement(false);
            if (n.kind != Kind::Empty || !n.children.empty()) body.push_back(std::move(n));
        }
        expect(Tok::RBrace, "'}'");
        return body;
    }

    Node parse_if() {
        int line = tok.line;
        tok = lex.next();  // if
        expect(Tok::LParen, "'('");
        json cond = parse_expr();
        expect(Tok::RParen, "')'");
        Node n;
        n.kind = Kind::If;
        n.line = line;
        n.condition = expr_to_formula(cond);
        n.children.push_back(parse_statement(false));  // then
        if (is_ident("else")) {
            tok = lex.next();
            n.children.push_back(parse_statement(false));
        }
        return n;
    }

    Node parse_for() {
        int line = tok.line;
        bool is_inter = is_ident("intersection_for");
        tok = lex.next();
        expect(Tok::LParen, "'('");
        Node n;
        n.kind = Kind::For;
        n.line = line;
        if (is_inter) n.args["combine"] = "intersection";
        if (tok.kind == Tok::Ident) {
            n.var = tok.text;
            tok = lex.next();
            expect(Tok::Equals, "'='");
            json rng = parse_expr();
            n.range = rng;
        }
        expect(Tok::RParen, "')'");
        n.children.push_back(parse_statement(false));
        return n;
    }

    Node parse_statement(bool top = false) {
        // OpenSCAD object modifiers: * disable, % background, ! root. Skip at
        // statement start only so `2*wall` / `a%b` stay multiplication/modulo.
        while (tok.kind == Tok::Star || tok.kind == Tok::Percent || tok.kind == Tok::Not) {
            tok = lex.next();
        }
        if (tok.kind == Tok::LBrace) {
            Node n;
            n.kind = Kind::Group;
            n.line = tok.line;
            n.children = parse_block();
            return n;
        }
        if (is_ident("if")) return parse_if();
        if (is_ident("for") || is_ident("intersection_for")) return parse_for();
        if (is_ident("let")) {
            int line = tok.line;
            tok = lex.next();
            auto args = parse_arglist();
            Node n;
            n.kind = Kind::Let;
            n.line = line;
            n.args = args.first;
            if (!args.second.empty()) n.args["_pos"] = args.second;
            n.children.push_back(parse_statement(false));
            return n;
        }
        if (tok.kind == Tok::Ident) {
            std::string name = tok.text;
            int line = tok.line;
            Lexer saved = lex;
            Token saved_tok = tok;
            tok = lex.next();
            if (tok.kind == Tok::Equals) {
                tok = lex.next();
                json val = parse_expr();
                expect(Tok::Semicolon, "';'");
                if (top) {
                    CustomizerVar v;
                    v.name = name;
                    v.expr = expr_to_formula(val);
                    v.comment = lex.pending_comment;
                    v.meta = parse_customizer_meta(v.comment, v.expr);
                    script.variables.push_back(std::move(v));
                }
                Node empty;
                empty.kind = Kind::Empty;
                empty.line = line;
                return empty;
            }
            if (tok.kind == Tok::LParen) {
                return parse_call_node(name, line);
            }
            lex = saved;
            tok = saved_tok;
            fail("unexpected identifier");
        }
        if (tok.kind == Tok::Semicolon) {
            tok = lex.next();
            Node empty;
            empty.kind = Kind::Empty;
            return empty;
        }
        fail("unexpected statement");
    }

    json parse_customizer_meta(const std::string& comment, const std::string& expr) {
        json m = json::object();
        std::string c = comment;
        auto trim = [](std::string s) {
            size_t a = 0;
            while (a < s.size() && std::isspace(static_cast<unsigned char>(s[a]))) ++a;
            size_t b = s.size();
            while (b > a && std::isspace(static_cast<unsigned char>(s[b - 1]))) --b;
            return s.substr(a, b - a);
        };
        c = trim(c);
        if (!c.empty() && c[0] == '[') {
            auto rb = c.find(']');
            if (rb != std::string::npos) {
                std::string inside = c.substr(1, rb - 1);
                if (inside.find(':') != std::string::npos) {
                    // [min:step:max] or [min:max]
                    std::vector<std::string> parts;
                    std::string cur;
                    for (char ch : inside) {
                        if (ch == ':') {
                            parts.push_back(trim(cur));
                            cur.clear();
                        } else
                            cur.push_back(ch);
                    }
                    parts.push_back(trim(cur));
                    try {
                        if (parts.size() == 2) {
                            m["min"] = std::stod(parts[0]);
                            m["max"] = std::stod(parts[1]);
                        } else if (parts.size() >= 3) {
                            m["min"] = std::stod(parts[0]);
                            m["step"] = std::stod(parts[1]);
                            m["max"] = std::stod(parts[2]);
                        }
                    } catch (...) {
                    }
                } else if (inside.find(',') != std::string::npos) {
                    json choices = json::array();
                    std::string cur;
                    for (char ch : inside) {
                        if (ch == ',') {
                            auto t = trim(cur);
                            if (!t.empty()) choices.push_back(t);
                            cur.clear();
                        } else
                            cur.push_back(ch);
                    }
                    auto t = trim(cur);
                    if (!t.empty()) choices.push_back(t);
                    m["choices"] = choices;
                }
            }
        }
        (void)expr;
        return m;
    }

    void parse_module() {
        tok = lex.next();  // module
        if (tok.kind != Tok::Ident) fail("module name");
        ModuleDef m;
        m.name = tok.text;
        m.line = tok.line;
        tok = lex.next();
        expect(Tok::LParen, "'('");
        if (tok.kind != Tok::RParen) {
            for (;;) {
                if (tok.kind != Tok::Ident) fail("parameter name");
                std::string pn = tok.text;
                json def = nullptr;
                tok = lex.next();
                if (eat(Tok::Equals)) def = parse_expr();
                m.params.emplace_back(pn, def);
                if (!eat(Tok::Comma)) break;
            }
        }
        expect(Tok::RParen, "')'");
        Node body = parse_statement(false);
        if (body.kind == Kind::Group)
            m.body = std::move(body.children);
        else
            m.body.push_back(std::move(body));
        script.modules.push_back(std::move(m));
    }

    void parse_function() {
        tok = lex.next();
        if (tok.kind != Tok::Ident) fail("function name");
        FunctionDef f;
        f.name = tok.text;
        f.line = tok.line;
        tok = lex.next();
        expect(Tok::LParen, "'('");
        if (tok.kind != Tok::RParen) {
            for (;;) {
                if (tok.kind != Tok::Ident) fail("parameter name");
                f.params.push_back(tok.text);
                tok = lex.next();
                if (eat(Tok::Equals)) (void)parse_expr();
                if (!eat(Tok::Comma)) break;
            }
        }
        expect(Tok::RParen, "')'");
        expect(Tok::Equals, "'='");
        json e = parse_expr();
        f.ast = e;
        f.expr = expr_to_formula(e);
        expect(Tok::Semicolon, "';'");
        if (f.expr.find(f.name + "(") != std::string::npos) f.recursive = true;
        script.functions.push_back(std::move(f));
    }

    void parse_script() {
        while (tok.kind != Tok::Eof) {
            if (is_ident("include") || is_ident("use")) {
                tok = lex.next();
                if (tok.kind == Tok::String || tok.kind == Tok::Lt) {
                    if (tok.kind == Tok::String)
                        tok = lex.next();
                    else {
                        while (tok.kind != Tok::Gt && tok.kind != Tok::Eof) tok = lex.next();
                        eat(Tok::Gt);
                    }
                }
                eat(Tok::Semicolon);
                script.warnings.push_back("include/use skipped");
                continue;
            }
            if (is_ident("module")) {
                parse_module();
                continue;
            }
            if (is_ident("function")) {
                parse_function();
                continue;
            }
            Node n = parse_statement(true);
            if (n.kind != Kind::Empty) script.body.push_back(std::move(n));
        }
    }
};

std::string json_to_formula(const json& j);

std::string expr_to_formula(const json& j) {
    if (j.is_number()) {
        std::ostringstream os;
        os << j.get<double>();
        return os.str();
    }
    if (j.is_boolean()) return j.get<bool>() ? "1" : "0";
    if (j.is_string()) return j.get<std::string>();
    if (j.is_null()) return "0";
    if (j.is_array()) {
        std::ostringstream os;
        os << "[";
        for (size_t i = 0; i < j.size(); ++i) {
            if (i) os << ",";
            os << expr_to_formula(j[i]);
        }
        os << "]";
        return os.str();
    }
    if (j.is_object()) {
        if (j.contains("id")) return j["id"].get<std::string>();
        if (j.contains("op")) {
            std::string op = j["op"].get<std::string>();
            if (op == "neg") return "-(" + expr_to_formula(j["a"]) + ")";
            if (op == "!") return "!(" + expr_to_formula(j["a"]) + ")";
            if (op == "?")
                return "(" + expr_to_formula(j["a"]) + ")?(" + expr_to_formula(j["b"]) + "):(" +
                       expr_to_formula(j["c"]) + ")";
            return "(" + expr_to_formula(j["a"]) + op + expr_to_formula(j["b"]) + ")";
        }
        if (j.contains("call")) {
            std::ostringstream os;
            os << j["call"].get<std::string>() << "(";
            const json& args = j.value("args", json::array());
            for (size_t i = 0; i < args.size(); ++i) {
                if (i) os << ",";
                os << expr_to_formula(args[i]);
            }
            os << ")";
            return os.str();
        }
        if (j.contains("range")) {
            return expr_to_formula(j["start"]) + ":" + expr_to_formula(j["step"]) + ":" +
                   expr_to_formula(j["end"]);
        }
        if (j.contains("index"))
            return j["index"].get<std::string>() + "[" + expr_to_formula(j["i"]) + "]";
    }
    return "0";
}

std::string json_to_formula(const json& j) { return expr_to_formula(j); }

Node subst_node(const Node& n, const std::map<std::string, json>& env);

json subst_json(const json& j, const std::map<std::string, json>& env) {
    if (j.is_object() && j.contains("id") && j["id"].is_string()) {
        auto it = env.find(j["id"].get<std::string>());
        if (it != env.end()) return it->second;
        return j;
    }
    if (j.is_array()) {
        json o = json::array();
        for (const auto& x : j) o.push_back(subst_json(x, env));
        return o;
    }
    if (j.is_object()) {
        json o = json::object();
        for (auto it = j.begin(); it != j.end(); ++it) o[it.key()] = subst_json(it.value(), env);
        return o;
    }
    if (j.is_string()) {
        auto it = env.find(j.get<std::string>());
        if (it != env.end()) return it->second;
    }
    return j;
}

Node subst_node(const Node& n, const std::map<std::string, json>& env) {
    Node o = n;
    o.args = subst_json(n.args, env);
    o.range = subst_json(n.range, env);
    o.condition = n.condition;
    for (auto& kv : env) {
        // crude identifier replace in condition formula
        std::string pat = kv.first;
        if (o.condition.find(pat) != std::string::npos && kv.second.is_number()) {
            std::ostringstream os;
            os << kv.second.get<double>();
            // leave as-is; emit evaluates via P30c env
        }
    }
    o.children.clear();
    for (const auto& c : n.children) o.children.push_back(subst_node(c, env));
    return o;
}

const ModuleDef* find_mod(const Script& s, const std::string& name) {
    for (const auto& m : s.modules)
        if (m.name == name) return &m;
    return nullptr;
}

const FunctionDef* find_fn(const Script& s, const std::string& name) {
    for (const auto& f : s.functions)
        if (f.name == name) return &f;
    return nullptr;
}

json inline_calls(json j, const Script& script, int depth);

json inline_calls(json j, const Script& script, int depth) {
    if (depth > 24) return j;
    if (j.is_object() && j.contains("call") && j["call"].is_string()) {
        const FunctionDef* f = find_fn(script, j["call"].get<std::string>());
        if (f && !f->recursive && !f->ast.is_null()) {
            std::map<std::string, json> env;
            json args = j.value("args", json::array());
            json named = j.value("named", json::object());
            for (size_t i = 0; i < f->params.size(); ++i) {
                const std::string& pn = f->params[i];
                if (named.is_object() && named.contains(pn))
                    env[pn] = named[pn];
                else if (args.is_array() && i < args.size())
                    env[pn] = args[i];
            }
            json body = subst_json(f->ast, env);
            return inline_calls(std::move(body), script, depth + 1);
        }
    }
    if (j.is_array()) {
        for (auto& x : j) x = inline_calls(x, script, depth);
        return j;
    }
    if (j.is_object()) {
        for (auto it = j.begin(); it != j.end(); ++it)
            it.value() = inline_calls(it.value(), script, depth);
        return j;
    }
    return j;
}

Node inline_node(Node n, const Script& script) {
    n.args = inline_calls(n.args, script, 0);
    n.range = inline_calls(n.range, script, 0);
    for (auto& c : n.children) c = inline_node(std::move(c), script);
    return n;
}

std::vector<Node> expand_nodes(const std::vector<Node>& nodes, Script& script, int depth);

std::vector<Node> expand_call(const Node& n, Script& script, int depth) {
    if (depth > 32) {
        script.warnings.push_back("module recursion depth exceeded at line " +
                                  std::to_string(n.line));
        return {};
    }
    const ModuleDef* m = find_mod(script, n.name);
    if (!m) return {n};
    std::map<std::string, json> env;
    for (const auto& p : m->params) env[p.first] = p.second;
    json pos = n.args.value("_pos", json::array());
    size_t pi = 0;
    for (const auto& p : m->params) {
        if (n.args.contains(p.first))
            env[p.first] = n.args[p.first];
        else if (pi < pos.size())
            env[p.first] = pos[pi++];
    }
    std::vector<Node> body;
    for (const auto& c : m->body) {
        if (c.kind == Kind::ModuleCall && c.name == "children") {
            body.insert(body.end(), n.children.begin(), n.children.end());
            continue;
        }
        body.push_back(subst_node(c, env));
    }
    return expand_nodes(body, script, depth + 1);
}

std::vector<Node> expand_nodes(const std::vector<Node>& nodes, Script& script, int depth) {
    std::vector<Node> out;
    for (const auto& n : nodes) {
        if (n.kind == Kind::ModuleCall && find_mod(script, n.name)) {
            auto e = expand_call(n, script, depth);
            out.insert(out.end(), e.begin(), e.end());
            continue;
        }
        Node c = n;
        c.children = expand_nodes(n.children, script, depth);
        out.push_back(std::move(c));
    }
    return out;
}

}  // namespace

std::string expr_to_formula_public(const json& j) { return expr_to_formula(j); }

ParseResult parse_openscad(const std::string& src) {
    ParseResult r;
    Parser p(src);
    try {
        p.parse_script();
        r.ok = true;
        r.script = std::move(p.script);
    } catch (const std::exception& e) {
        r.ok = false;
        r.error = e.what();
        r.line = p.err_line ? p.err_line : p.tok.line;
        r.script = std::move(p.script);
    }
    return r;
}

void flatten_modules(Script& script) {
    for (auto& f : script.functions) {
        if (f.recursive)
            script.warnings.push_back("parameter-dependent recursion in function " + f.name +
                                      " at line " + std::to_string(f.line));
    }
    script.body = expand_nodes(script.body, script, 0);
    for (auto& n : script.body) n = inline_node(std::move(n), script);
}

std::string formula_of(const json& j) { return expr_to_formula(j); }

json as_param(const json& j) {
    if (j.is_number() || j.is_boolean() || j.is_null()) return j;
    if (j.is_array()) {
        json out = json::array();
        for (const auto& x : j) out.push_back(as_param(x));
        return out;
    }
    std::string f = formula_of(j);
    if (f.empty()) return 0.0;
    bool num = true;
    try {
        size_t idx = 0;
        std::stod(f, &idx);
        if (idx != f.size()) num = false;
    } catch (...) {
        num = false;
    }
    if (num && j.is_number()) return j;
    if (j.is_number()) return j;
    return "=" + f;
}

}  // namespace sx::oscad

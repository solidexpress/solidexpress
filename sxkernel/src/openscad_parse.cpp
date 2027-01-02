#include "openscad_ast.hpp"

#include "sx/variables.hpp"

#include <algorithm>
#include <cctype>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <filesystem>
#include <fstream>
#include <functional>
#include <limits>
#include <map>
#include <memory>
#include <optional>
#include <set>
#include <sstream>
#include <stdexcept>
#include <string_view>
#include <vector>

namespace sx::oscad {
namespace {

namespace fs = std::filesystem;

thread_local const std::map<std::string, json>* g_fold_constants = nullptr;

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
    Dot,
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
            // OpenSCAD: longest of NUMBER vs IDENT. `1e-3`/`1E5` stay numbers;
            // `8bit_polyfont` is an identifier (digit-leading + letter).
            const size_t start = i;
            auto is_dig = [&](size_t k) {
                return k < s.size() && std::isdigit(static_cast<unsigned char>(s[k]));
            };
            auto is_idc = [&](size_t k) {
                if (k >= s.size()) return false;
                unsigned char ch = static_cast<unsigned char>(s[k]);
                return std::isalnum(ch) || s[k] == '_' || s[k] == '$';
            };
            size_t j = start;
            if (s[j] == '.') {
                ++j;
                while (is_dig(j)) ++j;
            } else {
                while (is_dig(j)) ++j;
                if (j < s.size() && s[j] == '.') {
                    ++j;
                    while (is_dig(j)) ++j;
                }
            }
            if (j < s.size() && (s[j] == 'e' || s[j] == 'E')) {
                size_t e = j + 1;
                if (e < s.size() && (s[e] == '+' || s[e] == '-')) ++e;
                if (is_dig(e)) {
                    ++e;
                    while (is_dig(e)) ++e;
                    j = e;
                }
            }
            const size_t num_end = j;
            size_t id_end = start;
            size_t k = start;
            while (is_dig(k)) ++k;
            if (k < s.size() && (std::isalpha(static_cast<unsigned char>(s[k])) || s[k] == '_' ||
                                 s[k] == '$')) {
                ++k;
                while (is_idc(k)) ++k;
                id_end = k;
            }
            if (id_end > num_end) {
                t.kind = Tok::Ident;
                t.text = s.substr(start, id_end - start);
                i = id_end;
                return t;
            }
            t.kind = Tok::Number;
            t.text = s.substr(start, num_end - start);
            t.num = std::strtod(t.text.c_str(), nullptr);
            i = num_end;
            return t;
        }
        if (c == '.') return eat(Tok::Dot, 1);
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
    std::string source;  // Lexer views this; must outlive every tok.text use
    Lexer lex;
    Token tok;
    Script script;
    std::string error;
    int err_line = 0;
    std::string source_path;
    std::string source_dir;
    std::set<std::string>* visited = nullptr;
    std::unique_ptr<std::set<std::string>> owned_visited;

    std::vector<ModuleDef*> module_stack;

    explicit Parser(const std::string& src, const std::string& path = {},
                    std::set<std::string>* vis = nullptr)
        : source(src), lex(source), source_path(path), visited(vis) {
        tok = lex.next();
        if (!path.empty()) {
            fs::path p(path);
            source_dir = p.parent_path().string();
            if (source_dir.empty()) source_dir = ".";
        }
        if (!visited) {
            owned_visited = std::make_unique<std::set<std::string>>();
            visited = owned_visited.get();
        }
        if (!path.empty()) visited->insert(canonical_key(path).string());
    }

    std::vector<ModuleDef>& dest_modules() {
        return module_stack.empty() ? script.modules : module_stack.back()->locals;
    }
    std::vector<FunctionDef>& dest_functions() {
        return module_stack.empty() ? script.functions : module_stack.back()->local_fns;
    }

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

    json parse_atom() {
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
            if (name == "let" && tok.kind == Tok::LParen) {
                auto args = parse_arglist();
                json body = parse_expr();
                return json{{"let", true}, {"named", args.first}, {"body", body}};
            }
            if (tok.kind == Tok::LParen) {
                auto args = parse_arglist();
                if (name == "assert" || name == "echo") {
                    if (tok.kind != Tok::Semicolon && tok.kind != Tok::RParen &&
                        tok.kind != Tok::RBrack && tok.kind != Tok::RBrace &&
                        tok.kind != Tok::Comma && tok.kind != Tok::Colon &&
                        tok.kind != Tok::Eof && tok.kind != Tok::Equals) {
                        return parse_expr();
                    }
                    return name == "assert" ? json(true) : json(0);
                }
                return json{{"call", name}, {"args", args.second}, {"named", args.first}};
            }
            return json{{"id", name}};
        }
        fail("unexpected expression");
    }

    json parse_primary() {
        json v = parse_atom();
        for (;;) {
            if (tok.kind == Tok::LBrack) {
                tok = lex.next();
                json idx = parse_expr();
                expect(Tok::RBrack, "']'");
                v = json{{"index", v}, {"i", idx}};
                continue;
            }
            if (tok.kind == Tok::Dot) {
                tok = lex.next();
                if (tok.kind != Tok::Ident) fail("expected .x / .y / .z");
                int axis = -1;
                if (tok.text == "x" || tok.text == "r")
                    axis = 0;
                else if (tok.text == "y")
                    axis = 1;
                else if (tok.text == "z")
                    axis = 2;
                else
                    fail("expected .x / .y / .z");
                tok = lex.next();
                v = json{{"index", v}, {"i", axis}};
                continue;
            }
            break;
        }
        return v;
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
                if (tok.kind == Tok::RParen) break;
            }
        }
        expect(Tok::RParen, "')'");
        return {named, pos};
    }

    bool is_comp_start() const {
        return is_ident("for") || is_ident("let") || is_ident("if") || is_ident("each");
    }

    json parse_c() {
        if (is_ident("for")) {
            tok = lex.next();
            expect(Tok::LParen, "'('");
            json binds = json::array();
            while (tok.kind == Tok::Ident) {
                std::string var = tok.text;
                tok = lex.next();
                expect(Tok::Equals, "'='");
                json rng = parse_expr();
                binds.push_back(json{{"var", var}, {"range", rng}});
                if (!eat(Tok::Comma)) break;
            }
            expect(Tok::RParen, "')'");
            return json{{"comp", "for"}, {"binds", std::move(binds)}, {"body", parse_c()}};
        }
        if (is_ident("let")) {
            tok = lex.next();
            auto args = parse_arglist();
            return json{{"comp", "let"}, {"named", args.first}, {"body", parse_c()}};
        }
        if (is_ident("if")) {
            tok = lex.next();
            expect(Tok::LParen, "'('");
            json cond = parse_expr();
            expect(Tok::RParen, "')'");
            json th = parse_c();
            json o = json{{"comp", "if"}, {"cond", cond}, {"then", th}};
            if (is_ident("else")) {
                tok = lex.next();
                o["else"] = parse_c();
            }
            return o;
        }
        if (is_ident("each")) {
            tok = lex.next();
            return json{{"comp", "each"}, {"expr", parse_c()}};
        }
        return parse_expr();
    }

    json parse_list() {
        expect(Tok::LBrack, "'['");
        json items = json::array();
        json start, step, end;
        int colons = 0;
        if (tok.kind == Tok::RBrack) {
            tok = lex.next();
            return items;
        }
        if (is_comp_start()) {
            json only = parse_c();
            while (eat(Tok::Comma)) {
                if (tok.kind == Tok::RBrack) break;
                if (items.empty()) {
                    items.push_back(std::move(only));
                    only = json();
                }
                if (is_comp_start())
                    items.push_back(parse_c());
                else
                    items.push_back(parse_expr());
            }
            expect(Tok::RBrack, "']'");
            if (items.empty()) return json::array({std::move(only)});
            return items;
        }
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
            if (is_comp_start())
                items.push_back(parse_c());
            else
                items.push_back(parse_expr());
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
        if (name == "assert" || name == "echo") {
            if (n.children.empty()) {
                Node empty;
                empty.kind = Kind::Empty;
                empty.line = line;
                return empty;
            }
            if (n.children.size() == 1) return n.children[0];
            n.kind = Kind::Group;
            n.name.clear();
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
        n.args["_cond"] = cond;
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
        std::vector<std::pair<std::string, json>> binds;
        while (tok.kind == Tok::Ident) {
            std::string var = tok.text;
            tok = lex.next();
            expect(Tok::Equals, "'='");
            json rng = parse_expr();
            binds.emplace_back(std::move(var), std::move(rng));
            if (!eat(Tok::Comma)) break;
        }
        expect(Tok::RParen, "')'");
        Node body = parse_statement(false);
        if (binds.empty()) {
            Node n;
            n.kind = Kind::For;
            n.line = line;
            if (is_inter) n.args["combine"] = "intersection";
            n.children.push_back(std::move(body));
            return n;
        }
        Node acc = std::move(body);
        for (int i = static_cast<int>(binds.size()) - 1; i >= 0; --i) {
            Node n;
            n.kind = Kind::For;
            n.line = line;
            if (is_inter) n.args["combine"] = "intersection";
            n.var = binds[static_cast<size_t>(i)].first;
            n.range = binds[static_cast<size_t>(i)].second;
            n.children.push_back(std::move(acc));
            acc = std::move(n);
        }
        return acc;
    }

    Node parse_statement(bool top = false) {
        // OpenSCAD object modifiers: * disable, % background, ! root, # debug.
        // Skip at statement start only so `2*wall` / `a%b` stay multiplication/modulo.
        bool disable = false, background = false, isolate = false;
        while (tok.kind == Tok::Star || tok.kind == Tok::Percent || tok.kind == Tok::Not) {
            if (tok.kind == Tok::Star) disable = true;
            if (tok.kind == Tok::Percent) background = true;
            if (tok.kind == Tok::Not) isolate = true;
            tok = lex.next();
        }
        auto finish = [&](Node n) -> Node {
            if (disable || background) {
                Node empty;
                empty.kind = Kind::Empty;
                empty.line = n.line;
                return empty;
            }
            if (isolate) n.root = true;
            return n;
        };
        if (tok.kind == Tok::LBrace) {
            Node n;
            n.kind = Kind::Group;
            n.line = tok.line;
            n.children = parse_block();
            return finish(std::move(n));
        }
        if (is_ident("include") || is_ident("use")) {
            apply_include_or_use(is_ident("use"));
            Node empty;
            empty.kind = Kind::Empty;
            return empty;
        }
        if (is_ident("if")) return finish(parse_if());
        if (is_ident("for") || is_ident("intersection_for")) return finish(parse_for());
        if (is_ident("module")) {
            parse_module();
            Node empty;
            empty.kind = Kind::Empty;
            return empty;
        }
        if (is_ident("function")) {
            parse_function();
            Node empty;
            empty.kind = Kind::Empty;
            return empty;
        }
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
            return finish(std::move(n));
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
                    v.comment = lex.pending_comment;
                    if (val.is_string()) {
                        v.is_string = true;
                        v.string_value = val.get<std::string>();
                        v.expr = v.string_value;
                        v.value = val;
                        v.meta["type"] = "string";
                    } else if (val.is_array()) {
                        v.value = val;
                        v.expr = expr_to_formula(val);
                        v.meta["type"] = "array";
                    } else if (val.is_null() || (val.is_object() && val.contains("undef"))) {
                        v.value = json{{"undef", true}};
                        v.expr = "undef";
                    } else {
                        v.expr = expr_to_formula(val);
                        v.value = val;
                    }
                    json extra = parse_customizer_meta(v.comment, v.expr);
                    for (auto it = extra.begin(); it != extra.end(); ++it) v.meta[it.key()] = it.value();
                    script.variables.push_back(std::move(v));
                    Node empty;
                    empty.kind = Kind::Empty;
                    empty.line = line;
                    return empty;
                }
                Node a;
                a.kind = Kind::Assign;
                a.name = name;
                a.line = line;
                a.args["value"] = val;
                return a;
            }
            if (tok.kind == Tok::LParen) {
                return finish(parse_call_node(name, line));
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
                if (tok.kind == Tok::RParen) break;
            }
        }
        expect(Tok::RParen, "')'");
        module_stack.push_back(&m);
        Node body = parse_statement(false);
        module_stack.pop_back();
        if (body.kind == Kind::Group)
            m.body = std::move(body.children);
        else
            m.body.push_back(std::move(body));
        dest_modules().push_back(std::move(m));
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
                if (tok.kind == Tok::RParen) break;
            }
        }
        expect(Tok::RParen, "')'");
        expect(Tok::Equals, "'='");
        json e = parse_expr();
        f.ast = e;
        f.expr = expr_to_formula(e);
        expect(Tok::Semicolon, "';'");
        if (f.expr.find(f.name + "(") != std::string::npos) f.recursive = true;
        dest_functions().push_back(std::move(f));
    }

    std::string parse_include_spec() {
        if (tok.kind == Tok::String) {
            std::string p = tok.text;
            tok = lex.next();
            return p;
        }
        if (tok.kind == Tok::Lt) {
            tok = lex.next();
            std::string p;
            while (tok.kind != Tok::Gt && tok.kind != Tok::Eof) {
                p += tok.text;
                tok = lex.next();
            }
            eat(Tok::Gt);
            return p;
        }
        fail("include path");
    }

    fs::path canonical_key(const fs::path& p) const {
        std::error_code ec;
        fs::path abs = fs::absolute(p, ec);
        if (ec) abs = p;
        fs::path can = fs::weakly_canonical(abs, ec);
        return ec ? abs : can;
    }

    fs::path resolve_include_path(const std::string& spec) const {
        fs::path rel(spec);
        std::error_code ec;
        auto exists_file = [&](const fs::path& p) {
            std::error_code e2;
            return fs::exists(p, e2) && fs::is_regular_file(p, e2);
        };
        if (rel.is_absolute() && exists_file(rel)) return canonical_key(rel);
        if (!source_dir.empty()) {
            fs::path cand = fs::path(source_dir) / rel;
            if (exists_file(cand)) return canonical_key(cand);
            fs::path lib = fs::path(source_dir) / "libraries" / rel;
            if (exists_file(lib)) return canonical_key(lib);
        }
        fs::path cwd = fs::current_path(ec) / rel;
        if (!ec && exists_file(cwd)) return canonical_key(cwd);
        const fs::path system_lib = fs::path("/usr/share/openscad/libraries") / rel;
        if (exists_file(system_lib)) return canonical_key(system_lib);
        return {};
    }

    void merge_included(Script&& src, bool geometry) {
        script.modules.insert(script.modules.end(), src.modules.begin(), src.modules.end());
        script.functions.insert(script.functions.end(), src.functions.begin(), src.functions.end());
        if (geometry) {
            script.variables.insert(script.variables.end(), src.variables.begin(),
                                    src.variables.end());
            script.body.insert(script.body.end(), src.body.begin(), src.body.end());
        }
        script.warnings.insert(script.warnings.end(), src.warnings.begin(), src.warnings.end());
    }

    void apply_include_or_use(bool is_use) {
        tok = lex.next();
        std::string spec;
        try {
            spec = parse_include_spec();
        } catch (...) {
            script.warnings.push_back(std::string(is_use ? "use" : "include") +
                                      " missing path");
            return;
        }
        eat(Tok::Semicolon);
        fs::path resolved = resolve_include_path(spec);
        if (resolved.empty()) {
            script.warnings.push_back(std::string(is_use ? "use" : "include") + " <" + spec +
                                      "> not found");
            return;
        }
        std::string key = resolved.string();
        if (visited && visited->count(key)) {
            script.warnings.push_back("include cycle skipped: " + spec);
            return;
        }
        std::ifstream in(resolved);
        if (!in) {
            script.warnings.push_back(std::string(is_use ? "use" : "include") + " <" + spec +
                                      "> not found");
            return;
        }
        std::ostringstream os;
        os << in.rdbuf();
        Parser nested(os.str(), resolved.string(), visited);
        try {
            nested.parse_script();
            merge_included(std::move(nested.script), !is_use);
        } catch (const std::exception& e) {
            script.warnings.push_back(std::string(is_use ? "use" : "include") + " <" + spec +
                                      "> parse: " + e.what());
        }
    }

    void collect_root_nodes(const std::vector<Node>& nodes, std::vector<Node>& out) {
        for (const auto& n : nodes) {
            if (n.root) {
                out.push_back(n);
                continue;
            }
            if (!n.children.empty()) collect_root_nodes(n.children, out);
        }
    }

    void parse_script() {
        while (tok.kind != Tok::Eof) {
            if (is_ident("include") || is_ident("use")) {
                apply_include_or_use(is_ident("use"));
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
        std::vector<Node> roots;
        collect_root_nodes(script.body, roots);
        if (!roots.empty()) script.body = std::move(roots);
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
    if (j.is_null()) return "undef";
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
            json args = j.value("args", json::array());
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
        if (j.contains("index")) {
            const json& base = j["index"];
            json idx = j.contains("i") ? j["i"] : json(0);
            int k = 0;
            bool have_k = false;
            if (idx.is_number()) {
                k = static_cast<int>(idx.get<double>());
                have_k = true;
            }
            if (base.is_array() && have_k && k >= 0 && k < static_cast<int>(base.size()))
                return expr_to_formula(base[static_cast<size_t>(k)]);
            if (base.is_string())
                return base.get<std::string>() + "[" + expr_to_formula(idx) + "]";
            return expr_to_formula(base) + "[" + expr_to_formula(idx) + "]";
        }
        if (j.contains("let") && j.contains("body")) return expr_to_formula(j["body"]);
        if (j.contains("undef")) return "undef";
        if (j.contains("comp")) return "0";
    }
    return "0";
}

std::string json_to_formula(const json& j) { return expr_to_formula(j); }

json subst_json(const json& j, const std::map<std::string, json>& env);
json eval_comp(const json& j, const std::map<std::string, json>& env);

std::map<std::string, json> env_with_constants(const std::map<std::string, json>& env) {
    std::map<std::string, json> out = env;
    if (g_fold_constants) {
        for (const auto& kv : *g_fold_constants) {
            if (!out.count(kv.first)) out[kv.first] = kv.second;
        }
    }
    return out;
}

json fold_expr(json j, const std::map<std::string, json>& env, const Script* script = nullptr,
               int depth = 0);

bool json_as_double(const json& j, double* out);

bool json_as_int(const json& j, int* out) {
    if (!out) return false;
    if (j.is_number_integer()) {
        *out = static_cast<int>(j.get<int64_t>());
        return true;
    }
    if (j.is_number()) {
        double d = j.get<double>();
        if (std::abs(d - std::round(d)) > 1e-9) return false;
        *out = static_cast<int>(std::lround(d));
        return true;
    }
    return false;
}

double apply_binop(const std::string& op, double a, double b) {
    if (op == "+") return a + b;
    if (op == "-") return a - b;
    if (op == "*") return a * b;
    if (op == "/") return b != 0.0 ? a / b : 0.0;
    if (op == "%") return b != 0.0 ? std::fmod(a, b) : 0.0;
    if (op == "^") return std::pow(a, b);
    if (op == "==") return a == b ? 1.0 : 0.0;
    if (op == "!=") return a != b ? 1.0 : 0.0;
    if (op == "<") return a < b ? 1.0 : 0.0;
    if (op == ">") return a > b ? 1.0 : 0.0;
    if (op == "<=") return a <= b ? 1.0 : 0.0;
    if (op == ">=") return a >= b ? 1.0 : 0.0;
    if (op == "&&") return (a != 0.0 && b != 0.0) ? 1.0 : 0.0;
    if (op == "||") return (a != 0.0 || b != 0.0) ? 1.0 : 0.0;
    return 0.0;
}

json vec_binop(const std::string& op, const json& a, const json& b) {
    const bool a_arr = a.is_array();
    const bool b_arr = b.is_array();
    if (!a_arr && !b_arr) return json();
    const size_t na = a_arr ? a.size() : 1;
    const size_t nb = b_arr ? b.size() : 1;
    const size_t n = std::max(na, nb);
    json out = json::array();
    for (size_t i = 0; i < n; ++i) {
        json ai = a_arr ? (i < a.size() ? a[i] : json(0.0)) : a;
        json bi = b_arr ? (i < b.size() ? b[i] : json(0.0)) : b;
        if (ai.is_number() && bi.is_number())
            out.push_back(apply_binop(op, ai.get<double>(), bi.get<double>()));
        else
            out.push_back(json{{"op", op}, {"a", ai}, {"b", bi}});
    }
    return out;
}

std::string json_to_str(const json& j);

json eval_builtin_call(const std::string& name, json args, const json& named) {
    if (!args.is_array()) args = json::array();
    auto num_at = [&](size_t i, double* o) -> bool {
        return i < args.size() && json_as_double(args[i], o);
    };
    const double deg = 3.14159265358979323846 / 180.0;
    double x = 0, y = 0;
    if (name == "sin" && num_at(0, &x)) return std::sin(x * deg);
    if (name == "cos" && num_at(0, &x)) return std::cos(x * deg);
    if (name == "tan" && num_at(0, &x)) return std::tan(x * deg);
    if (name == "asin" && num_at(0, &x)) return std::asin(x) / deg;
    if (name == "acos" && num_at(0, &x)) return std::acos(x) / deg;
    if (name == "atan" && num_at(0, &x)) return std::atan(x) / deg;
    if (name == "atan2" && num_at(0, &x) && num_at(1, &y)) return std::atan2(x, y) / deg;
    if (name == "abs" && num_at(0, &x)) return std::fabs(x);
    if (name == "sign" && num_at(0, &x)) return x < 0 ? -1.0 : (x > 0 ? 1.0 : 0.0);
    if (name == "floor" && num_at(0, &x)) return std::floor(x);
    if (name == "ceil" && num_at(0, &x)) return std::ceil(x);
    if (name == "round" && num_at(0, &x)) return std::round(x);
    if (name == "sqrt" && num_at(0, &x)) return std::sqrt(x);
    if (name == "pow" && num_at(0, &x) && num_at(1, &y)) return std::pow(x, y);
    if (name == "exp" && num_at(0, &x)) return std::exp(x);
    if ((name == "ln" || name == "log") && num_at(0, &x)) return std::log(x);
    if (name == "log10" && num_at(0, &x)) return std::log10(x);
    if (name == "hypot" && num_at(0, &x) && num_at(1, &y)) return std::hypot(x, y);
    if (name == "min" || name == "max") {
        if (args.empty()) return json();
        double m = 0;
        if (!json_as_double(args[0], &m)) return json();
        for (size_t i = 1; i < args.size(); ++i) {
            double v = 0;
            if (!json_as_double(args[i], &v)) return json();
            m = (name == "min") ? std::min(m, v) : std::max(m, v);
        }
        return m;
    }
    if (name == "lookup" && args.size() >= 2 && args[1].is_array()) {
        double key = 0;
        if (!json_as_double(args[0], &key)) return json();
        struct KV {
            double k, v;
        };
        std::vector<KV> tab;
        for (const auto& row : args[1]) {
            if (!row.is_array() || row.size() < 2) continue;
            double rk = 0, rv = 0;
            if (!json_as_double(row[0], &rk) || !json_as_double(row[1], &rv)) continue;
            tab.push_back({rk, rv});
        }
        if (tab.empty()) return json();
        std::sort(tab.begin(), tab.end(), [](const KV& a, const KV& b) { return a.k < b.k; });
        if (key <= tab.front().k) return tab.front().v;
        if (key >= tab.back().k) return tab.back().v;
        for (size_t i = 1; i < tab.size(); ++i) {
            if (key <= tab[i].k) {
                const double t = (key - tab[i - 1].k) / (tab[i].k - tab[i - 1].k);
                return tab[i - 1].v + t * (tab[i].v - tab[i - 1].v);
            }
        }
        return tab.back().v;
    }
    if (name == "str") {
        std::string out;
        for (const auto& a : args) out += json_to_str(a);
        return out;
    }
    if (name == "is_list") {
        if (args.empty()) return 0.0;
        if (args[0].is_object() && (args[0].contains("id") || args[0].contains("op") ||
                                    args[0].contains("call") || args[0].contains("index")))
            return json();
        return args[0].is_array() ? 1.0 : 0.0;
    }
    if (name == "is_string") {
        if (args.empty()) return 0.0;
        if (args[0].is_object() && (args[0].contains("id") || args[0].contains("call"))) return json();
        return args[0].is_string() ? 1.0 : 0.0;
    }
    if (name == "is_num" || name == "is_number") {
        if (args.empty()) return 0.0;
        if (args[0].is_object() && (args[0].contains("id") || args[0].contains("call"))) return json();
        return args[0].is_number() ? 1.0 : 0.0;
    }
    if (name == "len") {
        if (args.empty()) return json();
        if (args[0].is_array()) return static_cast<double>(args[0].size());
        if (args[0].is_string()) return static_cast<double>(args[0].get<std::string>().size());
        return json();
    }
    if (name == "search") {
        auto search_eq = [](const json& a, const json& b) {
            if (a.is_number() && b.is_number())
                return std::abs(a.get<double>() - b.get<double>()) < 1e-12;
            if (a.is_string() && b.is_string()) return a.get<std::string>() == b.get<std::string>();
            if (a.is_boolean() && b.is_boolean()) return a.get<bool>() == b.get<bool>();
            return a == b;
        };
        auto col_of = [](const json& row, int col) {
            if (row.is_array()) {
                if (col >= 0 && col < static_cast<int>(row.size())) return row[static_cast<size_t>(col)];
                return json();
            }
            return row;
        };
        auto find_hits = [&](const json& needle, const json& table, int num_ret, int col) {
            json hits = json::array();
            const int cap = num_ret <= 0 ? 100000 : num_ret;
            if (table.is_string()) {
                const std::string t = table.get<std::string>();
                std::string n;
                if (needle.is_string())
                    n = needle.get<std::string>();
                else if (needle.is_number() || needle.is_boolean())
                    n = json_to_str(needle);
                else
                    return hits;
                if (n.empty()) return hits;
                for (size_t i = 0; i + n.size() <= t.size(); ++i) {
                    if (t.compare(i, n.size(), n) != 0) continue;
                    hits.push_back(static_cast<double>(i));
                    if (static_cast<int>(hits.size()) >= cap) break;
                    if (n.size() > 1) continue;
                }
            } else if (table.is_array()) {
                for (size_t i = 0; i < table.size(); ++i) {
                    json cell = col_of(table[i], col);
                    bool hit = search_eq(cell, needle);
                    if (!hit && cell.is_string() && needle.is_string()) {
                        const std::string& cs = cell.get<std::string>();
                        const std::string& ns = needle.get<std::string>();
                        hit = (cs == ns) || (ns.size() == 1 && cs.find(ns) != std::string::npos);
                    }
                    if (!hit) continue;
                    hits.push_back(static_cast<double>(i));
                    if (static_cast<int>(hits.size()) >= cap) break;
                }
            }
            return hits;
        };
        if (args.size() < 2) return json::array();
        json match = args[0];
        json table = args[1];
        int num_ret = 1;
        int col = 0;
        double tmp = 0;
        if (args.size() > 2 && json_as_double(args[2], &tmp)) num_ret = static_cast<int>(std::lround(tmp));
        if (args.size() > 3 && json_as_double(args[3], &tmp)) col = static_cast<int>(std::lround(tmp));
        if (named.is_object()) {
            if (named.contains("num_returns_per_match") && json_as_double(named["num_returns_per_match"], &tmp))
                num_ret = static_cast<int>(std::lround(tmp));
            if (named.contains("index_col_num") && json_as_double(named["index_col_num"], &tmp))
                col = static_cast<int>(std::lround(tmp));
        }
        auto pack_one = [&](const json& needle) {
            json hits = find_hits(needle, table, num_ret, col);
            if (num_ret == 1) return hits;
            return hits;
        };
        if (match.is_string()) {
            // OpenSCAD treats a string match as a vector of characters even
            // when `table` is an array of rows (example023 / 8bit_polyfont).
            const std::string m = match.get<std::string>();
            json out = json::array();
            if (m.empty()) return out;
            if (table.is_string() && num_ret == 0 && m.size() == 1)
                return find_hits(match, table, 0, col);
            for (unsigned char uc : m) {
                json hits = find_hits(std::string(1, static_cast<char>(uc)), table,
                                      num_ret == 0 ? 0 : (table.is_string() ? 1 : num_ret), col);
                if (num_ret == 1) {
                    if (hits.is_array() && !hits.empty()) out.push_back(hits[0]);
                } else {
                    out.push_back(std::move(hits));
                }
            }
            return out;
        }
        if (match.is_array()) {
            json out = json::array();
            for (const auto& item : match) {
                json hits = find_hits(item, table, num_ret == 0 ? 0 : num_ret, col);
                if (num_ret == 1) {
                    if (hits.is_array() && !hits.empty())
                        out.push_back(hits[0]);
                    else
                        out.push_back(json::array());
                } else {
                    out.push_back(std::move(hits));
                }
            }
            return out;
        }
        return pack_one(match);
    }
    return json();
}

std::string json_to_str(const json& j) {
    if (j.is_string()) return j.get<std::string>();
    if (j.is_boolean()) return j.get<bool>() ? "true" : "false";
    if (j.is_null() || (j.is_object() && j.contains("undef"))) return "undef";
    if (j.is_number()) {
        double x = j.get<double>();
        if (std::isfinite(x) && std::abs(x - std::round(x)) < 1e-12 && std::abs(x) < 1e15) {
            return std::to_string(static_cast<long long>(std::llround(x)));
        }
        char buf[64];
        std::snprintf(buf, sizeof(buf), "%g", x);
        return buf;
    }
    if (j.is_array()) {
        std::string s = "[";
        for (size_t i = 0; i < j.size(); ++i) {
            if (i) s += ", ";
            s += json_to_str(j[i]);
        }
        s += "]";
        return s;
    }
    if (j.is_object() && j.contains("call")) return expr_to_formula(j);
    return expr_to_formula(j);
}

bool json_truthy(const json& j) {
    if (j.is_null()) return false;
    if (j.is_boolean()) return j.get<bool>();
    if (j.is_number()) return j.get<double>() != 0.0;
    if (j.is_string()) return !j.get<std::string>().empty();
    if (j.is_array()) return !j.empty();
    if (j.is_object() && j.contains("undef")) return false;
    return true;
}

bool json_as_double(const json& j, double* out) {
    if (!out) return false;
    if (j.is_number()) {
        *out = j.get<double>();
        return true;
    }
    if (j.is_boolean()) {
        *out = j.get<bool>() ? 1.0 : 0.0;
        return true;
    }
    return false;
}

std::vector<json> iterate_values(const json& rng) {
    std::vector<json> out;
    if (rng.is_object() && rng.value("range", false)) {
        double start = 0, step = 1, end = 0;
        if (!json_as_double(rng.value("start", json(0)), &start)) return out;
        if (!json_as_double(rng.value("step", json(1)), &step)) return out;
        if (!json_as_double(rng.value("end", json(0)), &end)) return out;
        if (std::abs(step) < 1e-15) return out;
        for (int n = 0; n < 10002; ++n) {
            const double v = start + step * static_cast<double>(n);
            if (step > 0.0 && v > end + 1e-12) break;
            if (step < 0.0 && v < end - 1e-12) break;
            out.push_back(v);
            if (out.size() > 10000) break;
        }
        return out;
    }
    if (rng.is_array()) {
        for (const auto& x : rng) out.push_back(x);
        return out;
    }
    if (rng.is_number() || rng.is_boolean() || rng.is_string()) {
        out.push_back(rng);
        return out;
    }
    return out;
}

void splice_comp_result(json& acc, json v) {
    if (v.is_object() && v.value("comp", "") == "skip") return;
    if (v.is_array()) {
        for (auto& x : v) acc.push_back(std::move(x));
        return;
    }
    acc.push_back(std::move(v));
}

json eval_comp(const json& j, const std::map<std::string, json>& env) {
    std::map<std::string, json> inner = env;
    if (g_fold_constants) {
        for (const auto& kv : *g_fold_constants) {
            if (!inner.count(kv.first)) inner[kv.first] = kv.second;
        }
    }
    const std::string kind = j.value("comp", "");
    if (kind == "skip") return json{{"comp", "skip"}};
    if (kind == "let") {
        json named = j.value("named", json::object());
        if (named.is_object()) {
            for (auto it = named.begin(); it != named.end(); ++it)
                inner[it.key()] = subst_json(it.value(), inner);
        }
        return subst_json(j.value("body", json()), inner);
    }
    if (kind == "if") {
        json cond = subst_json(j.value("cond", json()), inner);
        if (json_truthy(cond)) return subst_json(j.value("then", json()), inner);
        if (j.contains("else")) return subst_json(j["else"], inner);
        return json{{"comp", "skip"}};
    }
    if (kind == "each") {
        json v = subst_json(j.value("expr", json()), inner);
        if (v.is_array()) return v;
        if (v.is_object() && v.value("comp", "") == "skip") return json::array();
        return json::array({v});
    }
    if (kind == "for") {
        json acc = json::array();
        json binds = j.value("binds", json::array());
        bool failed = false;
        std::function<void(size_t, std::map<std::string, json>)> iter_binds =
            [&](size_t idx, std::map<std::string, json> cur) {
                if (failed) return;
                if (idx >= binds.size()) {
                    const json& body = j.value("body", json());
                    json v = subst_json(body, cur);
                    const std::string ck =
                        body.is_object() ? body.value("comp", std::string()) : std::string();
                    if ((ck == "for" || ck == "each") && v.is_array())
                        splice_comp_result(acc, std::move(v));
                    else if (!(v.is_object() && v.value("comp", "") == "skip"))
                        acc.push_back(std::move(v));
                    return;
                }
                const json& b = binds[idx];
                std::string var = b.value("var", "i");
                json rng = subst_json(b.value("range", json()), cur);
                auto vals = iterate_values(rng);
                if (vals.empty() && !(rng.is_array())) {
                    failed = true;
                    return;
                }
                for (const auto& val : vals) {
                    auto nxt = cur;
                    nxt[var] = val;
                    iter_binds(idx + 1, std::move(nxt));
                }
            };
        iter_binds(0, inner);
        if (failed) return j;
        return acc;
    }
    return j;
}

json fold_index(json base, json idx, const std::map<std::string, json>& env) {
    if (base.is_string()) {
        auto it = env.find(base.get<std::string>());
        if (it != env.end()) base = it->second;
    }
    if (base.is_object() && base.contains("id") && base["id"].is_string()) {
        auto it = env.find(base["id"].get<std::string>());
        if (it != env.end()) base = it->second;
    }
    int k = 0;
    if (base.is_array() && json_as_int(idx, &k)) {
        if (k < 0) k += static_cast<int>(base.size());
        if (k >= 0 && k < static_cast<int>(base.size())) return base[static_cast<size_t>(k)];
    }
    return json{{"index", std::move(base)}, {"i", std::move(idx)}};
}

json subst_json(const json& j, const std::map<std::string, json>& env) {
    if (j.is_object() && j.contains("comp")) return eval_comp(j, env);
    if (j.is_object() && j.contains("call") && j["call"].is_string()) {
        json args = j.value("args", json::array());
        json named = j.value("named", json::object());
        if (args.is_array())
            for (auto& a : args) a = subst_json(a, env);
        if (named.is_object())
            for (auto it = named.begin(); it != named.end(); ++it)
                it.value() = subst_json(it.value(), env);
        json folded = eval_builtin_call(j["call"].get<std::string>(), args, named);
        if (!folded.is_null() && !folded.is_discarded()) return folded;
        return json{{"call", j["call"]}, {"args", std::move(args)}, {"named", std::move(named)}};
    }
    if (j.is_object() && j.contains("id") && j["id"].is_string()) {
        auto it = env.find(j["id"].get<std::string>());
        if (it != env.end()) return it->second;
        return j;
    }
    if (j.is_object() && j.contains("index")) {
        json base = subst_json(j["index"], env);
        json idx = subst_json(j.value("i", json(0)), env);
        return fold_index(std::move(base), std::move(idx), env);
    }
    if (j.is_object() && j.contains("let") && j.contains("body")) {
        std::map<std::string, json> inner = env;
        json named = j.value("named", json::object());
        if (named.is_object()) {
            for (auto it = named.begin(); it != named.end(); ++it)
                inner[it.key()] = subst_json(it.value(), inner);
        }
        return subst_json(j["body"], inner);
    }
    if (j.is_object() && j.contains("op") && j["op"].is_string()) {
        std::string op = j["op"].get<std::string>();
        json a = j.contains("a") ? subst_json(j["a"], env) : json();
        json b = j.contains("b") ? subst_json(j["b"], env) : json();
        json c = j.contains("c") ? subst_json(j["c"], env) : json();
        auto is_undef = [](const json& x) {
            return x.is_null() || (x.is_object() && x.contains("undef"));
        };
        if (op == "neg" && a.is_number()) return -a.get<double>();
        if (op == "neg" && a.is_array()) {
            json o = json::array();
            for (const auto& x : a) {
                if (x.is_number())
                    o.push_back(-x.get<double>());
                else
                    o.push_back(json{{"op", "neg"}, {"a", x}});
            }
            return o;
        }
        if (op == "!") {
            if (is_undef(a)) return 1.0;
            if (a.is_boolean()) return a.get<bool>() ? 0.0 : 1.0;
            if (a.is_number()) return a.get<double>() == 0.0 ? 1.0 : 0.0;
        }
        if (op == "?" ) {
            if (a.is_number() || a.is_boolean() || is_undef(a)) {
                if (json_truthy(a)) return b;
                return c;
            }
        }
        if (op == "==" && (is_undef(a) || is_undef(b)))
            return (is_undef(a) && is_undef(b)) ? json(1.0) : json(0.0);
        if (op == "!=" && (is_undef(a) || is_undef(b)))
            return (is_undef(a) && is_undef(b)) ? json(0.0) : json(1.0);
        if ((op == "==" || op == "!=") && a.is_string() && b.is_string()) {
            const bool eq = a.get<std::string>() == b.get<std::string>();
            return (op == "==") ? json(eq ? 1.0 : 0.0) : json(eq ? 0.0 : 1.0);
        }
        if ((op == "==" || op == "!=") && a.is_string() && b.is_number())
            return op == "==" ? json(0.0) : json(1.0);
        if ((op == "==" || op == "!=") && a.is_number() && b.is_string())
            return op == "==" ? json(0.0) : json(1.0);
        if ((op == "&&" || op == "||") && (a.is_number() || a.is_boolean() || is_undef(a)) &&
            (b.is_number() || b.is_boolean() || is_undef(b))) {
            bool ta = json_truthy(a);
            bool tb = json_truthy(b);
            return (op == "&&") ? json(ta && tb ? 1.0 : 0.0) : json(ta || tb ? 1.0 : 0.0);
        }
        if (a.is_number() && b.is_number()) return apply_binop(op, a.get<double>(), b.get<double>());
        if (a.is_array() || b.is_array()) {
            json v = vec_binop(op, a, b);
            if (v.is_array()) return v;
        }
        json o = {{"op", op}, {"a", a}};
        if (!b.is_null() && !b.is_discarded()) o["b"] = b;
        if (!c.is_null() && !c.is_discarded()) o["c"] = c;
        return o;
    }
    if (j.is_array()) {
        json o = json::array();
        for (const auto& x : j) {
            json y = subst_json(x, env);
            const std::string ck =
                x.is_object() ? x.value("comp", std::string()) : std::string();
            if ((ck == "for" || ck == "each") && y.is_array())
                splice_comp_result(o, std::move(y));
            else if (y.is_object() && y.value("comp", "") == "skip")
                continue;
            else
                o.push_back(std::move(y));
        }
        return o;
    }
    if (j.is_object()) {
        json o = json::object();
        for (auto it = j.begin(); it != j.end(); ++it) o[it.key()] = subst_json(it.value(), env);
        return o;
    }
    // JSON strings are OpenSCAD string values, not identifiers.
    return j;
}

Node subst_node(const Node& n, const std::map<std::string, json>& env) {
    Node o = n;
    o.args = subst_json(n.args, env);
    o.range = subst_json(n.range, env);
    if (o.args.contains("_cond")) {
        o.condition = expr_to_formula(o.args["_cond"]);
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
    if (depth > 64) return json(0.0);
    if (j.is_object() && j.contains("call") && j["call"].is_string()) {
        json args = j.value("args", json::array());
        json named = j.value("named", json::object());
        if (args.is_array())
            for (auto& a : args) a = inline_calls(std::move(a), script, depth + 1);
        if (named.is_object())
            for (auto it = named.begin(); it != named.end(); ++it)
                it.value() = inline_calls(it.value(), script, depth + 1);
        const FunctionDef* f = find_fn(script, j["call"].get<std::string>());
        if (f && !f->ast.is_null()) {
            std::map<std::string, json> env;
            if (g_fold_constants) {
                for (const auto& kv : *g_fold_constants) env[kv.first] = kv.second;
            }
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
        json folded = eval_builtin_call(j["call"].get<std::string>(), args, named);
        if (!folded.is_null() && !folded.is_discarded()) return folded;
        return json{{"call", j["call"]}, {"args", std::move(args)}, {"named", std::move(named)}};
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

json fold_expr(json j, const std::map<std::string, json>& env, const Script* script, int depth) {
    if (depth > 32) return j;
    auto folded_env = env_with_constants(env);
    j = subst_json(std::move(j), folded_env);
    if (script) j = inline_calls(std::move(j), *script, 0);
    j = subst_json(std::move(j), folded_env);
    return j;
}

struct ExpandCtx {
    Script& script;
    const std::vector<Node>* call_children = nullptr;
    std::map<std::string, json> env;
    int depth = 0;       // recursive module depth only
    int rec_calls = 0;   // recursive module invocations
    int nodes = 0;
    bool budget_warned = false;
    std::vector<std::string> stack;
    static constexpr int kMaxRecDepth = 16;
    static constexpr int kMaxRecCalls = 500;
    static constexpr int kMaxNodes = 64000;

    bool budget_ok() {
        if (depth >= kMaxRecDepth) {
            if (!budget_warned) {
                script.warnings.push_back("module recursion depth exceeded");
                budget_warned = true;
            }
            return false;
        }
        if (rec_calls >= kMaxRecCalls) {
            if (!budget_warned) {
                script.warnings.push_back("module recursion depth exceeded");
                budget_warned = true;
            }
            return false;
        }
        if (nodes >= kMaxNodes) {
            if (!budget_warned) {
                script.warnings.push_back("module expansion exceeded " + std::to_string(kMaxNodes) +
                                          " nodes");
                budget_warned = true;
            }
            return false;
        }
        return true;
    }

    bool is_recursive(const std::string& name) const {
        return std::find(stack.begin(), stack.end(), name) != stack.end();
    }
};

std::vector<Node> expand_body(const std::vector<Node>& nodes, ExpandCtx& ctx);

bool is_children_call(const Node& n) { return n.kind == Kind::ModuleCall && n.name == "children"; }

std::vector<Node> resolve_children_call(const Node& n, const std::vector<Node>& kids) {
    json pos = n.args.value("_pos", json::array());
    if (n.args.contains("i")) pos = json::array({n.args["i"]});
    if (pos.empty()) return kids;
    int k = 0;
    json idx = pos[0];
    if (!json_as_int(idx, &k)) {
        try {
            std::map<std::string, double> denv;
            double v = eval_expression(expr_to_formula(idx), denv);
            if (!std::isfinite(v)) return {};
            k = static_cast<int>(std::lround(v));
        } catch (...) {
            return {};
        }
    }
    if (k < 0) k += static_cast<int>(kids.size());
    if (k < 0 || k >= static_cast<int>(kids.size())) return {};
    return {kids[static_cast<size_t>(k)]};
}

bool node_contains_children(const Node& n) {
    if (is_children_call(n)) return true;
    for (const auto& c : n.children)
        if (node_contains_children(c)) return true;
    return false;
}

void splice_children_calls(Node& n, const std::vector<Node>& kids) {
    std::vector<Node> next;
    next.reserve(n.children.size());
    for (auto& c : n.children) {
        if (is_children_call(c)) {
            auto repl = resolve_children_call(c, kids);
            next.insert(next.end(), repl.begin(), repl.end());
            continue;
        }
        splice_children_calls(c, kids);
        next.push_back(std::move(c));
    }
    n.children = std::move(next);
}

std::optional<bool> const_if_value(const Node& n, const std::map<std::string, json>& env) {
    json cond = n.args.contains("_cond") ? subst_json(n.args["_cond"], env) : json();
    if (cond.is_boolean()) return cond.get<bool>();
    if (cond.is_number()) return cond.get<double>() != 0.0;
    std::map<std::string, double> denv;
    for (const auto& kv : env) {
        if (kv.second.is_number()) denv[kv.first] = kv.second.get<double>();
        else if (kv.second.is_boolean()) denv[kv.first] = kv.second.get<bool>() ? 1.0 : 0.0;
    }
    try {
        std::string f = n.condition;
        if (f.empty() && !cond.is_null()) f = expr_to_formula(cond);
        if (f.empty()) return std::nullopt;
        double v = eval_expression(f, denv);
        return v != 0.0;
    } catch (...) {
        return std::nullopt;
    }
}

std::vector<Node> expand_call(const Node& n, ExpandCtx& ctx);

bool range_values_const(const json& rng, const std::map<std::string, json>& env,
                        std::vector<json>* vals) {
    json folded = subst_json(rng, env);
    auto got = iterate_values(folded);
    if (got.empty() && !folded.is_array()) return false;
    if (vals) *vals = std::move(got);
    return true;
}

std::vector<Node> expand_body(const std::vector<Node>& nodes, ExpandCtx& ctx) {
    std::vector<Node> out;
    std::map<std::string, json> saved = ctx.env;
    // OpenSCAD assignments are scope-wide last-assignment-wins: later
    // bindings are visible to earlier geometry (and to earlier RHS).
    {
        std::map<std::string, json> last;
        for (const auto& n : nodes) {
            if (n.kind == Kind::Assign && !n.name.empty())
                last[n.name] = n.args.contains("value") ? n.args["value"] : json();
        }
        for (int pass = 0; pass < 8; ++pass) {
            bool progress = false;
            for (auto& kv : last) {
                json val = subst_json(kv.second, ctx.env);
                val = inline_calls(std::move(val), ctx.script, 0);
                val = subst_json(val, ctx.env);
                auto it = ctx.env.find(kv.first);
                if (it == ctx.env.end() || it->second.dump() != val.dump()) {
                    ctx.env[kv.first] = val;
                    progress = true;
                }
            }
            if (!progress) break;
        }
    }
    for (const auto& n : nodes) {
        if (!ctx.budget_ok()) break;
        if (n.kind == Kind::Empty) continue;
        if (n.kind == Kind::Assign) continue;
        if (n.kind == Kind::Let) {
            std::map<std::string, json> inner = ctx.env;
            for (auto it = n.args.begin(); it != n.args.end(); ++it) {
                if (it.key().empty() || it.key()[0] == '_') continue;
                inner[it.key()] = subst_json(it.value(), inner);
            }
            std::map<std::string, json> prev = ctx.env;
            ctx.env = std::move(inner);
            auto e = expand_body(n.children, ctx);
            ctx.env = std::move(prev);
            out.insert(out.end(), e.begin(), e.end());
            continue;
        }
        if (n.kind == Kind::If) {
            auto cv = const_if_value(n, ctx.env);
            if (cv.has_value()) {
                if (*cv && !n.children.empty()) {
                    auto e = expand_body(n.children[0].kind == Kind::Group ? n.children[0].children
                                                                          : std::vector<Node>{n.children[0]},
                                         ctx);
                    out.insert(out.end(), e.begin(), e.end());
                } else if (!*cv && n.children.size() > 1) {
                    auto e = expand_body(n.children[1].kind == Kind::Group ? n.children[1].children
                                                                          : std::vector<Node>{n.children[1]},
                                         ctx);
                    out.insert(out.end(), e.begin(), e.end());
                }
                continue;
            }
        }
        if (n.kind == Kind::For) {
            const std::string combine = n.args.value("combine", std::string("union"));
            std::vector<json> vals;
            auto json_needs_fold = [](auto&& self, const json& j) -> bool {
                if (j.is_object()) {
                    if (j.contains("call") || j.contains("index")) return true;
                    for (auto it = j.begin(); it != j.end(); ++it)
                        if (self(self, it.value())) return true;
                } else if (j.is_array()) {
                    for (const auto& x : j)
                        if (self(self, x)) return true;
                }
                return false;
            };
            auto node_needs_fold = [&](auto&& self, const Node& nd) -> bool {
                if (is_children_call(nd)) return true;
                if (json_needs_fold(json_needs_fold, nd.args)) return true;
                if (json_needs_fold(json_needs_fold, nd.range)) return true;
                for (const auto& c : nd.children)
                    if (self(self, c)) return true;
                return false;
            };
            auto json_mentions_id = [&](auto&& self, const json& j, const std::string& var) -> bool {
                if (var.empty()) return false;
                if (j.is_object()) {
                    if (j.contains("id") && j["id"].is_string() && j["id"].get<std::string>() == var)
                        return true;
                    for (auto it = j.begin(); it != j.end(); ++it)
                        if (self(self, it.value(), var)) return true;
                } else if (j.is_array()) {
                    for (const auto& x : j)
                        if (self(self, x, var)) return true;
                }
                return false;
            };
            auto is_xform = [](Kind k) {
                return k == Kind::Rotate || k == Kind::Translate || k == Kind::Scale ||
                       k == Kind::Mirror || k == Kind::Multmatrix;
            };
            auto xform_uses_var = [&](auto&& self, const Node& nd, const std::string& var) -> bool {
                if (is_xform(nd.kind) && json_mentions_id(json_mentions_id, nd.args, var)) return true;
                for (const auto& c : nd.children)
                    if (self(self, c, var)) return true;
                return false;
            };
            auto if_uses_var = [&](auto&& self, const Node& nd, const std::string& var) -> bool {
                if (var.empty()) return false;
                if (nd.kind == Kind::If) {
                    if (json_mentions_id(json_mentions_id, nd.args, var)) return true;
                    if (!nd.condition.empty() && nd.condition.find(var) != std::string::npos)
                        return true;
                }
                for (const auto& c : nd.children)
                    if (self(self, c, var)) return true;
                return false;
            };
            auto invokes_children_mod = [&](auto&& self, const Node& nd, int depth) -> bool {
                if (depth > 16) return false;
                if (is_children_call(nd)) return true;
                if (nd.kind == Kind::ModuleCall) {
                    if (!nd.children.empty() && find_mod(ctx.script, nd.name)) return true;
                    const ModuleDef* m = find_mod(ctx.script, nd.name);
                    if (m) {
                        for (const auto& b : m->body)
                            if (self(self, b, depth + 1)) return true;
                    }
                }
                for (const auto& c : nd.children)
                    if (self(self, c, depth)) return true;
                return false;
            };
            auto range_non_scalar = [](const std::vector<json>& vs) {
                for (const auto& v : vs) {
                    if (v.is_array() || v.is_object() || v.is_string()) return true;
                }
                return false;
            };
            // Keep a native ForBlock when the range is parametric or the body
            // is already numeric (F-09). Unroll const ranges that still contain
            // function calls / vector indexing so lookup(i) and rot[axis] fold.
            // Always unroll intersection_for, vector-valued lists, and bodies
            // that invoke children() (including via a module). Scalar
            // `for (a=[0,180]) rotate(a)` stays a ForBlock so F-09 regen works.
            const bool const_range = range_values_const(n.range, ctx.env, &vals) && !vals.empty();
            json folded_range = subst_json(n.range, ctx.env);
            const bool list_range = folded_range.is_array();
            const bool unroll =
                const_range &&
                (combine == "intersection" || combine == "common" || combine == "difference" ||
                 node_needs_fold(node_needs_fold, n) ||
                 invokes_children_mod(invokes_children_mod, n, 0) || range_non_scalar(vals) ||
                 if_uses_var(if_uses_var, n, n.var) ||
                 (list_range && xform_uses_var(xform_uses_var, n, n.var)));
            if (unroll) {
                std::vector<Node> parts;
                for (const auto& val : vals) {
                    if (!ctx.budget_ok()) break;
                    auto prev = ctx.env;
                    if (!n.var.empty()) ctx.env[n.var] = val;
                    auto e = expand_body(n.children, ctx);
                    ctx.env = std::move(prev);
                    parts.insert(parts.end(), e.begin(), e.end());
                }
                if (combine == "intersection" || combine == "common") {
                    Node acc;
                    acc.kind = Kind::Intersection;
                    acc.line = n.line;
                    acc.children = std::move(parts);
                    out.push_back(std::move(acc));
                } else if (combine == "difference") {
                    Node acc;
                    acc.kind = Kind::Difference;
                    acc.line = n.line;
                    acc.children = std::move(parts);
                    out.push_back(std::move(acc));
                } else if (parts.size() == 1) {
                    out.push_back(std::move(parts[0]));
                } else if (!parts.empty()) {
                    Node acc;
                    acc.kind = Kind::Union;
                    acc.line = n.line;
                    acc.children = std::move(parts);
                    out.push_back(std::move(acc));
                }
                continue;
            }
        }
        if (is_children_call(n) && ctx.call_children) {
            Node call = subst_node(n, ctx.env);
            auto repl = resolve_children_call(call, *ctx.call_children);
            auto e = expand_body(repl, ctx);
            out.insert(out.end(), e.begin(), e.end());
            continue;
        }
        if (n.kind == Kind::ModuleCall) {
            if (find_mod(ctx.script, n.name)) {
                Node call = subst_node(n, ctx.env);
                if (ctx.call_children) splice_children_calls(call, *ctx.call_children);
                auto e = expand_call(call, ctx);
                out.insert(out.end(), e.begin(), e.end());
                continue;
            }
            ctx.script.warnings.push_back("unknown module '" + n.name + "'");
        }
        Node c = subst_node(n, ctx.env);
        c = inline_node(std::move(c), ctx.script);
        if ((c.kind == Kind::Circle || c.kind == Kind::Cylinder || c.kind == Kind::Sphere) &&
            !c.args.contains("$fn")) {
            auto it = ctx.env.find("$fn");
            if (it != ctx.env.end()) c.args["$fn"] = it->second;
        }
        if (ctx.call_children) splice_children_calls(c, *ctx.call_children);
        auto kids_env = ctx.env;
        const std::vector<Node>* prev_kids = ctx.call_children;
        c.children = expand_body(c.children, ctx);
        ctx.call_children = prev_kids;
        ctx.env = std::move(kids_env);
        out.push_back(std::move(c));
        ctx.nodes += 1;
    }
    ctx.env = std::move(saved);
    return out;
}

struct ScopeInject {
    Script& script;
    size_t nmod = 0;
    size_t nfn = 0;
    ScopeInject(Script& s, const ModuleDef& m) : script(s) {
        nmod = m.locals.size();
        nfn = m.local_fns.size();
        script.modules.insert(script.modules.begin(), m.locals.begin(), m.locals.end());
        script.functions.insert(script.functions.begin(), m.local_fns.begin(), m.local_fns.end());
    }
    ~ScopeInject() {
        if (nmod > 0 && nmod <= script.modules.size())
            script.modules.erase(script.modules.begin(), script.modules.begin() + static_cast<long>(nmod));
        if (nfn > 0 && nfn <= script.functions.size())
            script.functions.erase(script.functions.begin(),
                                   script.functions.begin() + static_cast<long>(nfn));
    }
};

std::vector<Node> expand_call(const Node& n, ExpandCtx& ctx) {
    ctx.nodes += 1;
    const bool recursive = ctx.is_recursive(n.name);
    if (recursive && (ctx.depth + 1 >= ExpandCtx::kMaxRecDepth ||
                      ctx.rec_calls + 1 >= ExpandCtx::kMaxRecCalls)) {
        if (!ctx.budget_warned) {
            ctx.script.warnings.push_back("module recursion depth exceeded at line " +
                                          std::to_string(n.line));
            ctx.budget_warned = true;
        }
        return {};
    }
    if (!ctx.budget_ok()) return {};
    const ModuleDef* found = find_mod(ctx.script, n.name);
    if (!found) return {n};
    ModuleDef m = *found;  // copy: ScopeInject may reallocate script.modules
    // Module parameters must shadow top-level customizer ids. Fold call
    // arguments against customizer constants, then bind those values so
    // `sphere(r=radius)` inside `module rounded_box(..., radius)` uses the
    // argument (not the customizer) and minkowski lowering sees a number.
    auto fold_env = env_with_constants(ctx.env);
    std::map<std::string, json> env = ctx.env;
    json pos = n.args.value("_pos", json::array());
    size_t pi = 0;
    for (const auto& p : m.params) {
        json raw = p.second;
        if (n.args.contains(p.first) && p.first != "_pos")
            raw = n.args[p.first];
        else if (pi < pos.size())
            raw = pos[pi++];
        env[p.first] = fold_expr(std::move(raw), fold_env, &ctx.script, 0);
    }
    env["$children"] = static_cast<double>(n.children.size());
    ScopeInject inject(ctx.script, m);
    ExpandCtx inner = ctx;
    inner.env = std::move(env);
    inner.call_children = &n.children;
    inner.stack.push_back(n.name);
    if (recursive) {
        inner.depth = ctx.depth + 1;
        inner.rec_calls = ctx.rec_calls + 1;
    }
    auto body = expand_body(m.body, inner);
    for (auto& bn : body) bn = inline_node(std::move(bn), ctx.script);
    ctx.nodes = inner.nodes;
    ctx.budget_warned = inner.budget_warned;
    ctx.rec_calls = inner.rec_calls;
    // A module call is one CSG object: OpenSCAD unions the body. Do not wrap
    // recursive expansions (F14b5 rec(12) must stay sibling features). Cap at
    // 32 so a flat dump cannot become one giant fuse.
    if (!recursive && body.size() >= 2 && body.size() <= 32) {
        Node u;
        u.kind = Kind::Union;
        u.line = n.line;
        u.children = std::move(body);
        return {std::move(u)};
    }
    return body;
}

}  // namespace

std::string expr_to_formula_public(const json& j) { return expr_to_formula(j); }

ParseResult parse_openscad(const std::string& src, const std::string& path) {
    ParseResult r;
    Parser p(src, path);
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
    std::map<std::string, json> literals;
    std::map<std::string, json> constants;
    constants["$t"] = 0.0;
    constants["$preview"] = 1.0;
    constants["$fn"] = 0.0;
    constants["$fa"] = 12.0;
    constants["$fs"] = 2.0;
    g_fold_constants = &constants;
    std::map<std::string, json> computed;
    auto bind_var = [&](CustomizerVar& v) {
        if (v.is_string) {
            json s = v.string_value;
            literals[v.name] = s;
            constants[v.name] = s;
            computed[v.name] = s;
            return;
        }
        const bool simple_num = v.value.is_number() || v.value.is_boolean();
        json val = v.value;
        if (val.is_null() && v.expr == "undef") val = json{{"undef", true}};
        val = subst_json(val, constants);
        val = inline_calls(std::move(val), script, 0);
        val = subst_json(val, constants);
        v.value = val;
        if (val.is_number() || val.is_boolean()) {
            constants[v.name] = val;
            v.expr = expr_to_formula(val);
            if (!simple_num) computed[v.name] = val;
        } else if (val.is_string()) {
            literals[v.name] = val;
            constants[v.name] = val;
            computed[v.name] = val;
        } else if (val.is_array()) {
            literals[v.name] = val;
            constants[v.name] = val;
            computed[v.name] = val;
            v.expr = expr_to_formula(val);
        } else if (val.is_object() && val.contains("undef")) {
            constants[v.name] = val;
            computed[v.name] = val;
            v.expr = "undef";
        } else if (v.expr == "undef") {
            constants[v.name] = json{{"undef", true}};
            computed[v.name] = constants[v.name];
        }
    };
    for (int pass = 0; pass < 8; ++pass) {
        for (auto& v : script.variables) bind_var(v);
    }
    if (!literals.empty()) {
        for (auto& n : script.body) n = subst_node(n, literals);
    }
    ExpandCtx ctx{script};
    ctx.env = computed;
    for (const auto& kv : literals) ctx.env[kv.first] = kv.second;
    for (const char* key : {"$t", "$preview", "$fn", "$fa", "$fs"}) {
        if (!ctx.env.count(key) && constants.count(key)) ctx.env[key] = constants[key];
    }
    script.body = expand_body(script.body, ctx);
    for (auto& n : script.body) n = inline_node(std::move(n), script);
    std::function<void(const Node&, std::map<std::string, json>, std::vector<Node>*)> unroll_for =
        [&](const Node& n, std::map<std::string, json> env, std::vector<Node>* out) {
            if (n.kind == Kind::Empty) return;
            if (n.kind == Kind::Group || n.kind == Kind::Union) {
                for (const auto& c : n.children) unroll_for(c, env, out);
                return;
            }
            if (n.kind == Kind::For) {
                json folded = subst_json(n.range, env);
                auto vals = iterate_values(folded);
                if (vals.empty() && !folded.is_array()) {
                    out->push_back(subst_node(n, env));
                    return;
                }
                for (const auto& val : vals) {
                    auto inner = env;
                    if (!n.var.empty()) inner[n.var] = val;
                    for (const auto& c : n.children) unroll_for(c, inner, out);
                }
                return;
            }
            out->push_back(subst_node(n, env));
        };
    std::function<void(Node&, const std::map<std::string, json>&)> unroll_hulls =
        [&](Node& n, const std::map<std::string, json>& env) {
            for (auto& c : n.children) unroll_hulls(c, env);
            if (n.kind != Kind::Hull) return;
            std::vector<Node> kids;
            for (const auto& c : n.children) unroll_for(c, env, &kids);
            n.children = std::move(kids);
        };
    for (auto& n : script.body) unroll_hulls(n, ctx.env);
    std::map<std::string, json> geom_env = ctx.env;
    for (const auto& kv : constants) {
        if (!geom_env.count(kv.first)) geom_env[kv.first] = kv.second;
    }
    std::function<void(Node&)> fold_geom = [&](Node& n) {
        // Fold customizer constants into primitive/transform args so minkowski
        // and cylinder(d1,d2) see numbers, but leave If/For parametric (F-09).
        if (n.kind != Kind::If && n.kind != Kind::For) n.args = subst_json(n.args, geom_env);
        for (auto& c : n.children) fold_geom(c);
    };
    for (auto& n : script.body) fold_geom(n);
    g_fold_constants = nullptr;
}

std::string formula_of(const json& j) { return expr_to_formula(j); }

json as_param(const json& j) {
    if (j.is_number() || j.is_boolean()) return j;
    if (j.is_null() || (j.is_object() && j.contains("undef"))) return 0.0;
    if (j.is_array()) {
        json out = json::array();
        for (const auto& x : j) out.push_back(as_param(x));
        return out;
    }
    std::string f = formula_of(j);
    if (f.empty() || f == "undef") return 0.0;
    if (f == "true") return 1.0;
    if (f == "false") return 0.0;
    bool num = true;
    try {
        size_t idx = 0;
        std::stod(f, &idx);
        if (idx != f.size()) num = false;
    } catch (...) {
        num = false;
    }
    if (num) {
        try {
            return std::stod(f);
        } catch (...) {
        }
    }
    // P30c cannot parse JSON arrays, comments, or modifier tokens.
    if (f.find('[') != std::string::npos || f.find('#') != std::string::npos ||
        f.find('{') != std::string::npos || f.find('"') != std::string::npos)
        return 0.0;
    return "=" + f;
}

}  // namespace sx::oscad

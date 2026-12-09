%option noyywrap yylineno

%{
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <ctype.h>
#include <sys/stat.h>
#include "symtab.h"
#include "tokens.h"
#include "ll1.h"

#ifndef PROJECT_DIR
#define PROJECT_DIR "."
#endif
#define DATA_DIR PROJECT_DIR "/data/"

extern const Grammar MINIDSL;

#define LEN        64
#define MAX        128
#define CODE_ID    0
#define CODE_CONST 1

static const struct { const char *text; int tok; } ttab[] = {
    {"friend", FRIEND}, {"treats", TREATS}, {"adopt", ADOPT}, {"paw", PAW},
    {"cuddle", CUDDLE}, {"scratch", SCRATCH}, {"purr", PURR}, {"baby", BABY},
    {"zoomies", ZOOMIES}, {"meow", MEOW}, {"sniff", SNIFF}, {"hiss", HISS},
    {"biscuits", BISCUITS}, {"made", MADE}, {"up", UP}, {"down", DOWN},
    {"chunky", CHUNKY}, {"and", AND}, {"or", OR}, {"not", NOT},
    {"+", PLUS}, {"-", MINUS}, {"*", TIMES}, {"/", DIV}, {"%", MOD},
    {"==", EQ}, {"!=", NE}, {"<", LT}, {"<=", LE}, {">", GT}, {">=", GE},
    {"=", ASSIGN}, {"=>", ARROW},
    {"(", LPAREN}, {")", RPAREN}, {"[", LBRACKET}, {"]", RBRACKET},
    {"{", LBRACE}, {"}", RBRACE}, {";", SEMI}, {",", COMMA}
};

 typedef struct { char text[LEN]; int code; int tok; } Token;

static Token tokens[MAX];
static int ntokens;

static int load_tokens(const char *path) {
    FILE *f = fopen(path, "r");
    if (!f) { perror(path); return -1; }
    char line[256];
    while (fgets(line, sizeof line, f) && ntokens < MAX) {
        char text[LEN];
        if (sscanf(line, "%63s", text) != 1 || text[0] == '#') continue;
        Token *t = &tokens[ntokens];
        strcpy(t->text, text);
        t->code = ntokens + 2;
        t->tok = UNKNOWN;
        for (size_t i = 0; i < sizeof ttab / sizeof ttab[0]; i++)
            if (strcmp(ttab[i].text, text) == 0) t->tok = ttab[i].tok;
        ntokens++;
    }
    fclose(f);
    return 0;
}

static const Token *find_token(const char *text) {
    for (int i = 0; i < ntokens; i++)
        if (strcmp(tokens[i].text, text) == 0) return &tokens[i];
    return NULL;
}

typedef struct { char from[LEN], sym[LEN], to[LEN]; } Trans;

typedef struct {
    char initial[LEN];
    char finals[MAX][LEN]; int nf;
    Trans t[MAX];          int nt;
} FA;

static FA fa_id, fa_num, fa_str;

static int read_fa(const char *path, FA *fa) {
    FILE *f = fopen(path, "r");
    if (!f) { perror(path); return -1; }
    char line[256], *p;
    int in_trans = 0;
    while (fgets(line, sizeof line, f)) {
        if (line[0] == '#' || line[0] == '\n') continue;
        if (in_trans) {
            Trans *t = &fa->t[fa->nt];
            if (fa->nt < MAX && sscanf(line, "%63s %63s %63s", t->from, t->sym, t->to) == 3)
                fa->nt++;
            continue;
        }
        p = strtok(line, " \t\r\n");
        if (!p) continue;
        if (strcmp(p, "initial") == 0) {
            if ((p = strtok(NULL, " \t\r\n"))) strcpy(fa->initial, p);
        } else if (strcmp(p, "final") == 0) {
            while ((p = strtok(NULL, " \t\r\n")) && fa->nf < MAX)
                strcpy(fa->finals[fa->nf++], p);
        } else if (strcmp(p, "transitions") == 0) {
            in_trans = 1;
        }
    }
    fclose(f);
    return 0;
}

static int symbol_matches(const char *sym, char c) {
    if (strcmp(sym, "PRINTABLE") == 0) return c >= 32 && c <= 126;
    if (sym[0] != '[') return sym[0] == c && sym[1] == '\0';

    const char *p = sym + 1;
    int negate = (*p == '^'), found = 0;
    if (negate) p++;
    while (*p && *p != ']') {
        if (p[1] == '-' && p[2] && p[2] != ']') {
            if (c >= p[0] && c <= p[2]) found = 1;
            p += 3;
        } else {
            if (c == p[0]) found = 1;
            p++;
        }
    }
    return negate ? (!found && c >= 32 && c <= 126) : found;
}

static const char *next_state(const FA *fa, const char *state, char c) {
    for (int i = 0; i < fa->nt; i++)
        if (strcmp(fa->t[i].from, state) == 0 && symbol_matches(fa->t[i].sym, c))
            return fa->t[i].to;
    return NULL;
}

static int is_final(const FA *fa, const char *state) {
    for (int i = 0; i < fa->nf; i++)
        if (strcmp(fa->finals[i], state) == 0) return 1;
    return 0;
}

typedef struct { char token[LEN]; int code, bucket, index, tok, line; } PifEntry;

static PifEntry *pif;
static int pif_len, pif_cap;
static SymTab st;
static FILE *errf;
static int error_count;

static void pif_add(const char *token, int code, int bucket, int index, int tok) {
    if (pif_len == pif_cap) {
        pif_cap = pif_cap ? pif_cap * 2 : 128;
        pif = realloc(pif, pif_cap * sizeof *pif);
        if (!pif) { fprintf(stderr, "out of memory\n"); exit(1); }
    }
    PifEntry *e = &pif[pif_len++];
    snprintf(e->token, LEN, "%s", token);
    e->code = code;
    e->bucket = bucket;
    e->index = index;
    e->tok = tok;
    e->line = yylineno;
}

static void add_symbol(const char *kind, int code, StType type, const char *text) {
    StPos p = st_insert(&st, text, type);
    int tok = type == ST_ID ? ID : type == ST_NUMBER ? NUMBER : STRING;
    pif_add(kind, code, p.bucket, p.index, tok);
}

static void lex_error(int line, const char *msg, const char *text, int n) {
    error_count++;
    fprintf(errf,   "Lexical error at line %d: %s '%.*s'\n", line, msg, n, text);
    fprintf(stderr, "Lexical error at line %d: %s '%.*s'\n", line, msg, n, text);
}

static int fa_token(void);
%}

%%

[ \t\r\n]+      { }
"//".*          { }

[A-Za-z0-9\"]   { int t = fa_token(); if (t) return t; }

[=!<>]=|"=>"|[=<>+\-*/%()\[\]{};,]   {
                    const Token *t = find_token(yytext);
                    if (t) {
                        pif_add(yytext, t->code, -1, -1, t->tok);
                        return t->tok;
                    }
                    lex_error(yylineno, "symbol not in the token list:", yytext, yyleng);
                }

.               { lex_error(yylineno, "invalid character:", yytext, 1); }

%%


static int fa_token(void) {
    char buf[4096];
    int len = 0, last = 0;
    int c = (unsigned char)yytext[0];
    int line = yylineno;
    const FA *fa = isalpha(c) ? &fa_id : isdigit(c) ? &fa_num : &fa_str;
    const char *state = fa->initial;

    for (;;) {
        const char *next = next_state(fa, state, (char)c);
        if (!next || len == (int)sizeof buf - 1) break;
        state = next;
        buf[len++] = (char)c;
        if (is_final(fa, state)) last = len;
        c = input();
        if (c <= 0) { c = 0; break; }
    }

    if (len == 0) {
        lex_error(line, "invalid character:", yytext, 1);
        return 0;
    }

    int used = last ? last : len;
    if (c) unput(c);
    for (int i = len - 1; i >= used; i--) unput(buf[i]);
    buf[used] = '\0';

    if (fa == &fa_id) {
        const Token *t = find_token(buf);
        if (t) { pif_add(buf, t->code, -1, -1, t->tok); return t->tok; }
        add_symbol("id", CODE_ID, ST_ID, buf);
        return ID;
    }

    if (fa == &fa_num) {
        int next = input();
        if (next > 0) unput(next);
        int bad_word = next > 0 && (isalpha(next) || next == '_');
        int bad_zero = next > 0 && buf[0] == '0' && isdigit(next);
        if (!bad_word && !bad_zero) {
            add_symbol("const", CODE_CONST, ST_NUMBER, buf);
            return NUMBER;
        }
        while ((c = input()) > 0 && used < (int)sizeof buf - 1 &&
               (bad_word ? (isalnum(c) || c == '_') : isdigit(c)))
            buf[used++] = (char)c;
        if (c > 0) unput(c);
        lex_error(line, bad_word ? "identifier cannot start with a digit:"
                                 : "number cannot have leading zeros:", buf, used);
        return 0;
    }

    if (last == 0) {
        lex_error(line, "unterminated string:", buf, used);
        return 0;
    }
    add_symbol("const", CODE_CONST, ST_STRING, buf);
    return STRING;
}

static void write_pif(FILE *f) {
    fprintf(f, "%-6s %-12s %s\n", "code", "token", "ST position");
    for (int i = 0; i < pif_len; i++) {
        if (pif[i].bucket < 0)
            fprintf(f, "%-6d %-12s -\n", pif[i].code, pif[i].token);
        else
            fprintf(f, "%-6d %-12s %d:%d\n", pif[i].code, pif[i].token,
                    pif[i].bucket, pif[i].index);
    }
}

static FILE *open_result(const char *dir, const char *name) {
    char path[600];
    snprintf(path, sizeof path, "%s/%s", dir, name);
    return fopen(path, "w");
}

static void syntax_error(int line, const char *msg, const char *text) {
    fprintf(errf,   "Syntax error at line %d: %s%s\n", line, msg, text);
    fprintf(stderr, "Syntax error at line %d: %s%s\n", line, msg, text);
}

static int parse_pif(const char *dir, const char *source) {
    static ParseTable table;
    static ParseResult result;

    if (!ll1_build_table(&MINIDSL, table)) {
        fprintf(stderr, "the Meow grammar is not LL(1)\n");
        return 4;
    }

    int *input = malloc((pif_len + 1) * sizeof *input);
    if (!input) { fprintf(stderr, "out of memory\n"); return 1; }
    for (int i = 0; i < pif_len; i++) input[i] = pif[i].tok;
    int ok = ll1_parse(&MINIDSL, table, input, pif_len, &result);
    free(input);

    FILE *gf = open_result(dir, "grammar.out");
    FILE *prodf = open_result(dir, "productions.out");
    FILE *treef = ok ? open_result(dir, "tree.out") : NULL;
    if (!gf || !prodf || (ok && !treef)) { perror("output files"); return 1; }

    ll1_print_grammar(gf, &MINIDSL);
    ll1_print_productions(prodf, &result);
    if (ok) ll1_print_tree(treef, &MINIDSL, &result);
    fclose(gf); fclose(prodf);
    if (treef) fclose(treef);

    if (ok) {
        printf("%s: parsing OK, %d productions applied (see %s/productions.out)\n",
               source, result.num_productions, dir);
        return 0;
    }

    int at = result.error_position;
    if (at < pif_len) {
        char text[LEN + 16];
        snprintf(text, sizeof text, "unexpected '%s'", pif[at].token);
        syntax_error(pif[at].line, "", text);
    } else {
        syntax_error(yylineno, "", "unexpected end of program");
    }
    printf("%s: parsing FAILED (syntax error), %d productions applied before the error\n",
           source, result.num_productions);
    return 3;
}

int main(int argc, char **argv) {
    if (argc != 2) {
        fprintf(stderr, "usage: %s <program.meow>\n", argv[0]);
        return 1;
    }

    if (load_tokens(DATA_DIR "tokens.in") < 0 ||
        read_fa(DATA_DIR "fa_identifier.in", &fa_id) < 0 ||
        read_fa(DATA_DIR "fa_number.in", &fa_num) < 0 ||
        read_fa(DATA_DIR "fa_string.in", &fa_str) < 0)
        return 1;

    char name[256], dir[600];
    const char *base = strrchr(argv[1], '/');
    snprintf(name, sizeof name, "%s", base ? base + 1 : argv[1]);
    char *dot = strrchr(name, '.');
    if (dot) *dot = '\0';
    snprintf(dir, sizeof dir, "%s/results/%s", PROJECT_DIR, name);
    mkdir(PROJECT_DIR "/results", 0777);
    mkdir(dir, 0777);

    yyin = fopen(argv[1], "r");
    errf = open_result(dir, "errors.out");
    if (!yyin || !errf) { perror("opening files"); return 1; }
    st_init(&st);

    while (yylex() != 0) { }

    FILE *pf = open_result(dir, "pif.out");
    FILE *sf = open_result(dir, "st.out");
    if (!pf || !sf) { perror("output files"); return 1; }
    write_pif(pf);
    st_print(&st, sf);

    int status = parse_pif(dir, argv[1]);
    fprintf(errf, error_count ? "%d lexical error(s).\n" : "No lexical errors.\n", error_count);
    fclose(pf); fclose(sf); fclose(errf); fclose(yyin);

    return status ? status : (error_count ? 2 : 0);
}

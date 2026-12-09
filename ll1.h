#ifndef LAB3_LL1_H
#define LAB3_LL1_H

#include <stdbool.h>
#include <stdio.h>

enum { END = 0, EPS = -1 };
enum { MAX_SYMBOLS = 128, MAX_TERMINALS = 64, MAX_RHS = 16, MAX_NODES = 65536 };

typedef struct {
    int lhs;
    int length;
    int rhs[MAX_RHS];
} Production;

typedef struct {
    const char *const *names;
    int num_terminals;
    int start;
    const Production *productions;
    int num_productions;
} Grammar;

typedef int ParseTable[MAX_SYMBOLS][MAX_TERMINALS];

typedef struct {
    int symbol, father, sibling;
} Node;

typedef struct {
    int productions[MAX_NODES];
    int num_productions;
    Node nodes[MAX_NODES + 1];
    int num_nodes;
    int error_position;
} ParseResult;

bool ll1_build_table(const Grammar *g, ParseTable table);
bool ll1_parse(const Grammar *g, ParseTable table, const int *input, int length,
               ParseResult *r);
void ll1_print_grammar(FILE *out, const Grammar *g);
void ll1_print_productions(FILE *out, const ParseResult *r);
void ll1_print_tree(FILE *out, const Grammar *g, const ParseResult *r);

#endif

#include "ll1.h"

#include <stdint.h>
#include <stdio.h>
#include <string.h>

typedef uint64_t Set;

typedef struct {
    bool nullable[MAX_SYMBOLS];
    Set first[MAX_SYMBOLS], follow[MAX_SYMBOLS];
} Sets;

static bool merge(Set *target, Set source)
{
    Set old = *target;
    *target |= source;
    return *target != old;
}

static Set first_of(const Sets *s, const int *sym, int n, bool *nullable)
{
    Set result = 0;
    for (int i = 0; i < n; i++) {
        result |= s->first[sym[i]];
        if (!s->nullable[sym[i]]) {
            *nullable = false;
            return result;
        }
    }
    *nullable = true;
    return result;
}

static void compute_sets(const Grammar *g, Sets *s)
{
    memset(s, 0, sizeof *s);
    for (int t = 0; t < g->num_terminals; t++) {
        s->first[t] = (Set)1 << t;
    }
    s->follow[g->start] = (Set)1 << END;

    for (bool changed = true; changed;) {
        changed = false;
        for (int p = 0; p < g->num_productions; p++) {
            const Production *pr = &g->productions[p];
            bool nullable;

            changed |= merge(&s->first[pr->lhs], first_of(s, pr->rhs, pr->length, &nullable));
            if (nullable && !s->nullable[pr->lhs]) {
                s->nullable[pr->lhs] = changed = true;
            }
            for (int i = 0; i < pr->length; i++) {
                if (pr->rhs[i] < g->num_terminals) {
                    continue;
                }
                Set follow = first_of(s, pr->rhs + i + 1, pr->length - i - 1, &nullable);
                if (nullable) {
                    follow |= s->follow[pr->lhs];
                }
                changed |= merge(&s->follow[pr->rhs[i]], follow);
            }
        }
    }
}

bool ll1_build_table(const Grammar *g, ParseTable table)
{
    Sets s;
    bool is_ll1 = true;

    compute_sets(g, &s);
    memset(table, -1, sizeof(ParseTable));
    for (int p = 0; p < g->num_productions; p++) {
        const Production *pr = &g->productions[p];
        bool nullable;
        Set select = first_of(&s, pr->rhs, pr->length, &nullable);
        if (nullable) {
            select |= s.follow[pr->lhs];
        }
        for (int t = 0; t < g->num_terminals; t++) {
            if (select >> t & 1) {
                is_ll1 &= table[pr->lhs][t] == -1;
                table[pr->lhs][t] = p;
            }
        }
    }
    return is_ll1;
}

static int add_node(ParseResult *r, int symbol, int father)
{
    r->nodes[++r->num_nodes] = (Node){ symbol, father, 0 };
    return r->num_nodes;
}

bool ll1_parse(const Grammar *g, ParseTable table, const int *input, int length,
               ParseResult *r)
{
    int stack[MAX_NODES], top = 0, pos = 0;

    r->num_nodes = r->num_productions = 0;
    r->error_position = -1;
    stack[top++] = add_node(r, g->start, 0);

    while (top > 0) {
        int node = stack[--top], symbol = r->nodes[node].symbol;
        int next = pos < length ? input[pos] : END;

        if (symbol < g->num_terminals) {
            if (symbol != next) {
                r->error_position = pos;
                return false;
            }
            pos++;
            continue;
        }
        int p = table[symbol][next];
        if (p == -1) {
            r->error_position = pos;
            return false;
        }
        const Production *pr = &g->productions[p];
        if (r->num_nodes + (pr->length ? pr->length : 1) > MAX_NODES) {
            r->error_position = pos;
            return false;
        }
        r->productions[r->num_productions++] = p;

        if (pr->length == 0) {
            add_node(r, EPS, node);
        }
        int first_child = r->num_nodes + 1;
        for (int i = 0; i < pr->length; i++) {
            int child = add_node(r, pr->rhs[i], node);
            if (i > 0) {
                r->nodes[child - 1].sibling = child;
            }
        }
        for (int i = pr->length - 1; i >= 0; i--) {
            stack[top++] = first_child + i;
        }
    }
    if (pos != length) {
        r->error_position = pos;
        return false;
    }
    return true;
}

void ll1_print_grammar(FILE *out, const Grammar *g)
{
    for (int p = 0; p < g->num_productions; p++) {
        const Production *pr = &g->productions[p];
        fprintf(out, "%d. %s ->", p + 1, g->names[pr->lhs]);
        for (int i = 0; i < pr->length; i++) {
            fprintf(out, " %s", g->names[pr->rhs[i]]);
        }
        fprintf(out, pr->length ? "\n" : " eps\n");
    }
}

void ll1_print_productions(FILE *out, const ParseResult *r)
{
    for (int i = 0; i < r->num_productions; i++) {
        fprintf(out, "%d ", r->productions[i] + 1);
    }
    fprintf(out, "\n");
}

void ll1_print_tree(FILE *out, const Grammar *g, const ParseResult *r)
{
    fprintf(out, "index  symbol       father  sibling\n");
    for (int i = 1; i <= r->num_nodes; i++) {
        const Node *n = &r->nodes[i];
        fprintf(out, "%-6d %-12s %-7d %d\n", i, n->symbol == EPS ? "eps" : g->names[n->symbol],
                n->father, n->sibling);
    }
}

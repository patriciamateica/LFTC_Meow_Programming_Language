#include "ll1.h"

#include <string.h>

static bool nullable[MAX_SYMBOLS];
static bool first[MAX_SYMBOLS][MAX_TERMINALS];
static bool follow[MAX_SYMBOLS][MAX_TERMINALS];

static bool add_all(bool to[], const bool from[], int count)
{
    bool changed = false;
    for (int t = 0; t < count; t++) {
        if (from[t] && !to[t]) {
            to[t] = true;
            changed = true;
        }
    }
    return changed;
}

static bool first_of_sequence(const int symbols[], int count, bool result[], int num_terminals)
{
    for (int i = 0; i < count; i++) {
        add_all(result, first[symbols[i]], num_terminals);
        if (!nullable[symbols[i]]) {
            return false;
        }
    }
    return true;
}

static void compute_first(const Grammar *g)
{
    int nt = g->num_terminals;

    for (int t = 0; t < nt; t++) {
        first[t][t] = true;
    }

    bool changed = true;
    while (changed) {
        changed = false;
        for (int p = 0; p < g->num_productions; p++) {
            const Production *pr = &g->productions[p];
            bool temp[MAX_TERMINALS] = { false };

            bool can_vanish = first_of_sequence(pr->rhs, pr->length, temp, nt);
            changed |= add_all(first[pr->lhs], temp, nt);
            if (can_vanish && !nullable[pr->lhs]) {
                nullable[pr->lhs] = true;
                changed = true;
            }
        }
    }
}

static void compute_follow(const Grammar *g)
{
    int nt = g->num_terminals;

    follow[g->start][END] = true;

    bool changed = true;
    while (changed) {
        changed = false;
        for (int p = 0; p < g->num_productions; p++) {
            const Production *pr = &g->productions[p];

            for (int i = 0; i < pr->length; i++) {
                int b = pr->rhs[i];
                if (b < nt) {
                    continue;
                }
                bool temp[MAX_TERMINALS] = { false };

                bool can_vanish = first_of_sequence(pr->rhs + i + 1, pr->length - i - 1, temp, nt);
                changed |= add_all(follow[b], temp, nt);
                if (can_vanish) {
                    changed |= add_all(follow[b], follow[pr->lhs], nt);
                }
            }
        }
    }
}

bool ll1_build_table(const Grammar *g, ParseTable table)
{
    int nt = g->num_terminals;
    bool is_ll1 = true;

    memset(nullable, 0, sizeof nullable);
    memset(first, 0, sizeof first);
    memset(follow, 0, sizeof follow);
    compute_first(g);
    compute_follow(g);

    for (int row = 0; row < MAX_SYMBOLS; row++) {
        for (int col = 0; col < MAX_TERMINALS; col++) {
            table[row][col] = -1;
        }
    }

    for (int p = 0; p < g->num_productions; p++) {
        const Production *pr = &g->productions[p];
        bool select[MAX_TERMINALS] = { false };

        if (first_of_sequence(pr->rhs, pr->length, select, nt)) {
            add_all(select, follow[pr->lhs], nt);
        }
        for (int t = 0; t < nt; t++) {
            if (!select[t]) {
                continue;
            }
            if (table[pr->lhs][t] != -1) {
                is_ll1 = false;
            }
            table[pr->lhs][t] = p;
        }
    }
    return is_ll1;
}

static int new_node(ParseResult *r, int symbol, int father)
{
    r->num_nodes++;
    r->nodes[r->num_nodes].symbol = symbol;
    r->nodes[r->num_nodes].father = father;
    r->nodes[r->num_nodes].sibling = 0;
    return r->num_nodes;
}

static bool fail(ParseResult *r, int position)
{
    r->error_position = position;
    return false;
}

bool ll1_parse(const Grammar *g, ParseTable table, const int *input, int length,
               ParseResult *r)
{
    int stack[MAX_NODES];
    int top = 0;
    int pos = 0;

    r->num_nodes = 0;
    r->num_productions = 0;
    r->error_position = -1;
    stack[top++] = new_node(r, g->start, 0);

    while (top > 0) {
        int node = stack[--top];
        int symbol = r->nodes[node].symbol;
        int next = (pos < length) ? input[pos] : END;

        if (symbol < g->num_terminals) {
            if (symbol != next) {
                return fail(r, pos);
            }
            pos++;
            continue;
        }

        int p = table[symbol][next];
        if (p == -1) {
            return fail(r, pos);
        }
        const Production *pr = &g->productions[p];
        if (r->num_nodes + pr->length + 1 > MAX_NODES) {
            return fail(r, pos);
        }
        r->productions[r->num_productions++] = p;

        if (pr->length == 0) {
            new_node(r, EPS, node);
        }

        int children[MAX_RHS];
        for (int i = 0; i < pr->length; i++) {
            children[i] = new_node(r, pr->rhs[i], node);
        }
        for (int i = 0; i + 1 < pr->length; i++) {
            r->nodes[children[i]].sibling = children[i + 1];
        }
        for (int i = pr->length - 1; i >= 0; i--) {
            stack[top++] = children[i];
        }
    }

    if (pos != length) {
        return fail(r, pos);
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

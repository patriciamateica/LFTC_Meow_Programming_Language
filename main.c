#include <stdio.h>

#include "ll1.h"
#include "tokens.h"

extern const Grammar MINIDSL;

enum { END_MARK, PLUS_SIGN, STAR, LPAR, RPAR, LETTER_A, S, A, B, C, D, SEMINAR_SYMBOLS };

static const char *const SEMINAR_NAMES[SEMINAR_SYMBOLS] = {
    "$", "+", "*", "(", ")", "a", "S", "A", "B", "C", "D"
};

static const Production SEMINAR_PRODUCTIONS[] = {
    { S, 2, { B, A } },
    { A, 3, { PLUS_SIGN, B, A } },
    { A, 0, { 0 } },
    { B, 2, { D, C } },
    { C, 3, { STAR, D, C } },
    { C, 0, { 0 } },
    { D, 3, { LPAR, S, RPAR } },
    { D, 1, { LETTER_A } }
};

static const Grammar SEMINAR = {
    .names = SEMINAR_NAMES,
    .num_terminals = S,
    .start = S,
    .productions = SEMINAR_PRODUCTIONS,
    .num_productions = sizeof SEMINAR_PRODUCTIONS / sizeof SEMINAR_PRODUCTIONS[0]
};

static int run(const char *title, const Grammar *g, const int *input, int length)
{
    static ParseTable table;
    static ParseResult result;

    printf("==== %s ====\n\n", title);
    ll1_print_grammar(stdout, g);

    if (!ll1_build_table(g, table)) {
        printf("\nthe grammar is not LL(1)\n\n");
        return 1;
    }
    if (!ll1_parse(g, table, input, length, &result)) {
        printf("\nsyntax error at token %d\n\n", result.error_position);
        return 1;
    }

    printf("\nstring of productions:\n");
    ll1_print_productions(stdout, &result);
    printf("\nparse tree (father / sibling table):\n");
    ll1_print_tree(stdout, g, &result);
    printf("\n");
    return 0;
}

int main(void)
{
    const int seminar_input[] = { LETTER_A, STAR, LPAR, LETTER_A, PLUS_SIGN, LETTER_A, RPAR };

    // friend xs = [1, 2]; biscuits x made xs { meow x; }
    const int meow_input[] = {
        FRIEND, ID, ASSIGN, LBRACKET, NUMBER, COMMA, NUMBER, RBRACKET, SEMI,
        BISCUITS, ID, MADE, ID, LBRACE, MEOW, ID, SEMI, RBRACE
    };

    int status = 0;
    status |= run("Requirement 1: seminar grammar, input: a * ( a + a )",
                  &SEMINAR, seminar_input, sizeof seminar_input / sizeof seminar_input[0]);
    status |= run("Requirement 2: miniDSL grammar, input: friend xs = [1, 2]; biscuits x made xs { meow x; }",
                  &MINIDSL, meow_input, sizeof meow_input / sizeof meow_input[0]);
    return status;
}

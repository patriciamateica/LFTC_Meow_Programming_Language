#!/bin/bash
# run_lexer.sh - builds meowparse and runs it on one or more .meow files.
#
# Usage (in the folder with lexer.l, parser.y, symtab.c/h, tokens.in, fa_*.in):
#   ./run_lexer.sh                  runs p1.meow, p2.meow and errors.meow (those that exist)
#   ./run_lexer.sh p1.meow          runs only the files you give
#
# The outputs of each program are copied to results/<program>/ so the
# next run does not overwrite them.

# 1. build: bison makes the parser, flex makes the scanner, gcc links them
bison -d -o parser.tab.c parser.y || exit 1
flex lexer.l || exit 1
gcc -Wall -Wextra lex.yy.c parser.tab.c symtab.c -o meowparse || exit 1

# 2. which programs to run
if [ $# -gt 0 ]; then
    programs="$@"
else
    programs=""
    for f in p1.meow p2.meow errors.meow; do
        [ -f "$f" ] && programs="$programs $f"
    done
fi

# 3. run each program and keep its outputs
for src in $programs; do
    name=$(basename "$src" .meow)
    echo "===== $src ====="
    ./meowparse "$src"
    echo "exit code: $? (0 OK, 2 lexical errors, 3 syntax error)"
    echo "PIF entries: $(($(wc -l < pif.out) - 1)),  symbols: $(($(wc -l < st.out) - 1))"
    tail -n 1 errors.out
    mkdir -p "results/$name"
    cp pif.out st.out errors.out productions.out "results/$name/"
    echo "outputs saved in results/$name/"
    echo
done

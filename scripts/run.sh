#!/bin/bash

cd "$(dirname "$0")/.." || exit 1

mkdir -p build
flex -o build/lex.yy.c lexer.l || exit 1
gcc -Wall -Wextra -I. -DPROJECT_DIR="\"$PWD\"" build/lex.yy.c symtab.c grammar.c ll1.c -o build/meow || exit 1
gcc -Wall -Wextra -I. main.c grammar.c ll1.c -o build/seminar || exit 1

if [ $# -gt 0 ]; then
    programs="$@"
else
    programs=$(ls programs/*.meow)
fi

for src in $programs; do
    name=$(basename "$src" .meow)
    echo "===== $src ====="
    ./build/meow "$src"
    echo "exit code: $? (0 OK, 2 lexical errors, 3 syntax error, 4 grammar not LL(1))"
    tail -n 1 "results/$name/errors.out"
    echo "outputs in results/$name/"
    echo
done

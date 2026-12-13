#!/bin/bash
# Сборка и запуск: bash run.sh файл.odin [-t | -x | -d]
#   -t  дерево в терминале (по умолчанию)
#   -x  XML
#   -d  DOT (для картинки)

# 1. проверяем, что нужные программы установлены
for p in bison flex g++; do
    if ! command -v $p >/dev/null 2>&1; then
        echo "Не найдена программа: $p"
        echo "Установите: pacman -S bison flex   (g++ ставится вместе с mingw-w64-ucrt-x86_64-gcc)"
        exit 1
    fi
done

# 2. сборка (останавливаемся на первой же ошибке)
set -e
bison -d parser.y
flex -o lex.yy.c lexer.l
g++ -std=c++17 -Wall -g -x c++ parser.tab.c lex.yy.c -x none ast.cpp -o odinc

# 3. запуск, если указан файл
if [ $# -eq 0 ]; then
    echo "Собрано: ./odinc. Для запуска: bash run.sh test.odin [-x|-d]"
    exit 0
fi
file="$1"; shift
./odinc "$@" "$file"
cmake_minimum_required(VERSION 3.28.3)
project(Lab3 C)

set(CMAKE_C_STANDARD 11)

find_package(FLEX REQUIRED)
FLEX_TARGET(Lexer lexer.l ${CMAKE_CURRENT_BINARY_DIR}/lex.yy.c)

add_executable(Lab3 symtab.c grammar.c ll1.c ${FLEX_Lexer_OUTPUTS})
target_include_directories(Lab3 PRIVATE ${CMAKE_CURRENT_SOURCE_DIR})
target_compile_definitions(Lab3 PRIVATE PROJECT_DIR="${CMAKE_CURRENT_SOURCE_DIR}")

add_executable(seminar main.c grammar.c ll1.c)
target_include_directories(seminar PRIVATE ${CMAKE_CURRENT_SOURCE_DIR})

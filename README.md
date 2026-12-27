# x86-64 calculator

A signed 64-bit integer expression evaluator written in x86-64 assembly for Linux and WSL. This is a fresh implementation for the portfolio. The program starts at `_start`, reads a single expression from the argument vector and uses Linux system calls for output and exit. It has no C runtime dependency.

## Build and run

Use GNU binutils on x86-64 Linux or Ubuntu under WSL. Quote the expression so the shell passes operators and spaces unchanged.

~~~sh
as --64 -o calc.o calc.s
ld -o calc calc.o
./calc '2 + 3 * (10 - 4)'
# 20
./calc '-17 / 5'
# -3
./calc '-17 % 5'
# -2
./calc '9223372036854775807 + 1'
# error: signed 64-bit overflow
~~~

## How the parser works

~~~mermaid
flowchart TD
    Input[Quoted argument] --> Expr[Expression · add and subtract]
    Expr --> Term[Term · multiply, divide and remainder]
    Term --> Factor[Factor · unary signs]
    Factor --> Literal[Decimal literal]
    Factor -->|Parenthesized group| Expr
    Expr -->|End of input| Format[Format signed decimal]
    Format --> Stdout[Standard output]
~~~

The parser evaluates each level as it consumes the input. Operators at the same precedence associate left to right. The shared cursor lives in RSI. RAX holds each partial result. The stack keeps the left operand and operator while the next operand is evaluated.

- Unary signs are processed as a chain. Parentheses can nest up to 128 levels.
- The literal reader accumulates a negative value so it can represent −9223372036854775808.
- Division truncates toward zero. A nonzero remainder has the sign of the dividend.
- Every arithmetic step is checked for overflow. The special case INT64_MIN % -1 returns zero without executing a trapping division.

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | Decimal result on standard output |
| 2 | Invalid input, usage or nesting limit |
| 3 | Division or remainder by zero |
| 4 | Signed integer overflow |
| 5 | Output write failure |

Diagnostics go to standard error. Only decimal integers are supported.

## Local verification

The initial WSL build passed 20 expected-value examples, 23 error cases and 500 seeded two-operand comparisons against Python integer arithmetic adjusted for truncation toward zero.

## License

[MIT](LICENSE)

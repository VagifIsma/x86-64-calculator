# x86-64 Linux, GNU assembler, Intel syntax.
# Private calling convention: RSI is the shared input cursor, EDI the
# parenthesis depth. Parsing routines return the signed result in RAX.
# Errors terminate the process, so they may jump out of nested calls.
.intel_syntax noprefix
.global _start
.section .text
_start:
    cmp qword ptr [rsp], 2
    jne usage
    mov rsi, [rsp+16]
    xor edi, edi
    call expression
    call spaces
    cmp byte ptr [rsi], 0
    jne syntax_error
    jmp print_value

# Skip space, tab, CR, LF, VT and FF. Preserve the accumulator.
spaces:
    movzx ecx, byte ptr [rsi]
    cmp cl, ' '
    je .Lskip
    sub ecx, 9
    cmp ecx, 4
    ja .Ldone
.Lskip:
    inc rsi
    jmp spaces
.Ldone:
    ret

# expression = term { ('+' | '-') term }
expression:
    call term
.Lsum:
    call spaces
    movzx ecx, byte ptr [rsi]
    cmp cl, '+'
    je .Lsum_rhs
    cmp cl, '-'
    jne .Ldone
.Lsum_rhs:
    inc rsi
    push rax
    push rcx
    call term
    pop rcx
    pop rdx
    cmp cl, '-'
    je .Lsubtract
    add rax, rdx
    jo overflow
    jmp .Lsum
.Lsubtract:
    sub rdx, rax
    jo overflow
    mov rax, rdx
    jmp .Lsum

# term = factor { ('*' | '/' | '%') factor }
term:
    call factor
.Lproduct:
    call spaces
    movzx ecx, byte ptr [rsi]
    cmp cl, '*'
    je .Lproduct_rhs
    cmp cl, '/'
    je .Lproduct_rhs
    cmp cl, '%'
    jne .Ldone
.Lproduct_rhs:
    inc rsi
    push rax
    push rcx
    call factor
    mov r8, rax
    pop rcx
    pop rax
    cmp cl, '*'
    jne .Ldivide
    imul rax, r8
    jo overflow
    jmp .Lproduct
.Ldivide:
    test r8, r8
    jz zero_divisor
    # IDIV would trap on INT64_MIN / -1, even for a remainder.
    cmp r8, -1
    jne .Lidiv
    cmp cl, '%'
    je .Lexact
    neg rax
    jo overflow
    jmp .Lproduct
.Lexact:
    xor eax, eax
    jmp .Lproduct
.Lidiv:
    cqo
    idiv r8
    cmp cl, '%'
    cmove rax, rdx
    jmp .Lproduct

# factor = { '+' | '-' } ( digits | '(' expression ')' )
# Consume sign chains iteratively so only parentheses use recursion.
factor:
    xor r9d, r9d
.Lsign:
    call spaces
    cmp byte ptr [rsi], '+'
    je .Lnext_sign
    cmp byte ptr [rsi], '-'
    jne .Latom
    xor r9d, 1
.Lnext_sign:
    inc rsi
    jmp .Lsign
.Latom:
    cmp byte ptr [rsi], '('
    jne .Lnumber
    inc edi
    cmp edi, 128
    ja too_deep
    inc rsi
    push r9
    call expression
    pop r9
    call spaces
    cmp byte ptr [rsi], ')'
    jne syntax_error
    inc rsi
    dec edi
    test r9d, r9d
    jz .Ldone
    neg rax
    jo overflow
    ret

# Accumulate negatively so -9223372036854775808 is representable.
.Lnumber:
    xor eax, eax
    movzx ecx, byte ptr [rsi]
    sub ecx, '0'
    cmp ecx, 9
    ja syntax_error
.Ldigit:
    imul rax, rax, 10
    jo overflow
    sub rax, rcx
    jo overflow
    inc rsi
    movzx ecx, byte ptr [rsi]
    sub ecx, '0'
    cmp ecx, 9
    jbe .Ldigit
    test r9d, r9d
    jnz .Ldone
    neg rax
    jo overflow
    ret

# Build decimal digits backwards. Unsigned division handles |INT64_MIN|.
print_value:
    lea rsi, [rip+buffer+31]
    mov byte ptr [rsi], 10
    mov r8, rax
    test rax, rax
    jns .Lformat
    neg rax
.Lformat:
    mov ecx, 10
.Ldecimal:
    xor edx, edx
    div rcx
    add dl, '0'
    dec rsi
    mov [rsi], dl
    test rax, rax
    jnz .Ldecimal
    test r8, r8
    jns .Lwrite
    dec rsi
    mov byte ptr [rsi], '-'
.Lwrite:
    lea rdx, [rip+buffer+32]
    sub rdx, rsi
    mov edi, 1
    xor r8d, r8d
    jmp write_all

.macro fail name, message, code
.section .rodata
.Lmsg\@:
    .ascii "\message\n"
    .set len\@, . - .Lmsg\@
.section .text
\name:
    lea rsi, [rip+.Lmsg\@]
    mov edx, OFFSET FLAT:len\@
    mov edi, 2
    mov r8d, \code
    jmp write_all
.endm

fail usage, "usage: calc 'EXPRESSION'", 2
fail syntax_error, "error: invalid expression", 2
fail too_deep, "error: more than 128 nested parentheses", 2
fail zero_divisor, "error: division by zero", 3
fail overflow, "error: signed 64-bit overflow", 4

write_all:
    mov eax, 1
    syscall
    cmp rax, -4
    je write_all
    test rax, rax
    jle .Lio
    add rsi, rax
    sub rdx, rax
    jnz write_all
    mov edi, r8d
    jmp .Lexit
.Lio:
    mov edi, 5
.Lexit:
    mov eax, 60
    syscall

.section .bss
buffer: .skip 32
.section .note.GNU-stack,"",@progbits

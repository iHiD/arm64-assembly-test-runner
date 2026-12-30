.text
.globl solution

solution:
        .warning "the stack is not checked"
        stp     x29, x30, [sp, #-16]!
        bl      move
        ldp     x29, x30, [sp], #16
        ret

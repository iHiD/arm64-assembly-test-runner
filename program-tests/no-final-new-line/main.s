.text
.globl solution

solution:
        stp     x29, x30, [sp, #-16]!
        bl      move
        ldp     x29, x30, [sp], #16
        ret
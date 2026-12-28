.text
.globl solution

solution:
        stp     x29, x30, [sp, #-16]!
        bl      fly
        ldp     x29, x30, [sp], #16
        ret

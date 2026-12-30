.text
.globl solution

solution:
        stp     x29, x30, [sp, #-16]!
        mov     x29, sp
        bl      move
        bl      read_nothing
        ldp     x29, x30, [sp], #16
        ret

read_nothing:
        mov     x0, #0
        ldr     x1, [x0]
        ret

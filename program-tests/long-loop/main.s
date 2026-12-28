.text
.globl solution

solution:
        stp     x29, x30, [sp, #-16]!
        mov     w19, #0
again:  add     w19, w19, #1
        cmp     w19, #4000
        b.lt    again
        bl      move
        ldp     x29, x30, [sp], #16
        ret

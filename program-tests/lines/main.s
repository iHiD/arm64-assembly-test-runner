.data
counter:  .word 0
pair:     .quad 1, 2

.text
.globl solution

/* solution walks until it can't move,
   counting its steps. */
solution:
        stp     x29, x30, [sp, #-16]!
        str     x19, [sp, #-16]!
        mov     w19, #0
loop:   bl      can_move
        cbz     w0, done
        bl      move
        mov     w0, w19
        bl      double          // w0 is twice w19
        add     w19, w19, #1
        cmp     w19, #3; b.lt loop
done:
        adrp    x1, counter
        add     x1, x1, :lo12:counter
        str     w19, [x1]
        mov     x2, #5
        str     x2, [x1, #12]
        ldr     x19, [sp], #16
        ldp     x29, x30, [sp], #16
        ret

double:
        add     w0, w0, w0
        ret

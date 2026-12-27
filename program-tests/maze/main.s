.section .rodata
finished: .string "Finished"

.text
.globl solution

/* extern void solution(void); */
solution:
        stp     x29, x30, [sp, #-16]!
        bl      move
        bl      can_move
        cbz     w0, .finish
        bl      turn_left

.finish:
        adrp    x0, finished
        add     x0, x0, :lo12:finished
        bl      puts
        ldp     x29, x30, [sp], #16
        ret

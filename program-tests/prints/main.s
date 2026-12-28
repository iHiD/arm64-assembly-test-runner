.section .rodata
one:      .string "one %d\n"
two:      .string "two\tlines\nand a back\\slash"
bang:     .string "!"
written:  .string "written\n"

.text
.globl solution

solution:
        stp     x29, x30, [sp, #-16]!
        adrp    x0, one
        add     x0, x0, :lo12:one
        mov     w1, #1
        bl      printf
        adrp    x0, two
        add     x0, x0, :lo12:two
        bl      puts
        mov     w0, #'q'
        bl      putchar
        bl      move
        adrp    x0, bang
        add     x0, x0, :lo12:bang
        bl      puts
        mov     x0, #1
        adrp    x1, written
        add     x1, x1, :lo12:written
        mov     x2, #8
        bl      write
        ldp     x29, x30, [sp], #16
        ret

.text
.globl solution

// puts reads a string from address 8, which isn't mapped.
solution:
        stp     x29, x30, [sp, #-16]!
        mov     x0, #8
        bl      puts
        ldp     x29, x30, [sp], #16
        ret

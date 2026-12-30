.text
.globl solution

// The assembler stops reading at .end, so the traced copy loses the tables that come after it.
solution:
        stp     x29, x30, [sp, #-16]!
        bl      move
        ldp     x29, x30, [sp], #16
        ret
.end

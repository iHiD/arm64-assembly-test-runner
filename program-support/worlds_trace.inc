// bin/trace_lines.awk puts `__worlds_line <line>;` in front of each instruction in main.s, on the same line.
// It saves x0 and x30, calls __worlds_trace_entry with the line in x0, and puts them back,
// so the student's code sees every register and flag as it left them.
// It uses the 16 bytes below sp while it runs.
.macro __worlds_line line
        stp     x0, x30, [sp, #-16]!
        mov     x0, #\line
        bl      __worlds_trace_entry
        ldp     x0, x30, [sp], #16
.endm

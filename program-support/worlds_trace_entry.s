// __worlds_line calls this with the line in x0, after pushing the student's x0 and x30.
// It saves every register and the flags in a frame, calls __worlds_trace (in worlds_trace.c)
// with the line and the saved registers, and then puts everything back.
//
// The frame holds, from sp up:
//   0 to 240    x0 to x30 as the student's code had them
//   248         the student's sp
//   256         the flags (NZCV)
//   264         FPSR
//   272         the return address into __worlds_line
//   288 to 799  q0 to q31
// Above it are the student's x0 and x30, which __worlds_line pushed.

        .text
        .globl  __worlds_trace_entry
        .type   __worlds_trace_entry, %function
        .p2align 2
__worlds_trace_entry:
        sub     sp, sp, #800
        stp     x1, x2, [sp, #8]
        stp     x3, x4, [sp, #24]
        stp     x5, x6, [sp, #40]
        stp     x7, x8, [sp, #56]
        stp     x9, x10, [sp, #72]
        stp     x11, x12, [sp, #88]
        stp     x13, x14, [sp, #104]
        stp     x15, x16, [sp, #120]
        stp     x17, x18, [sp, #136]
        stp     x19, x20, [sp, #152]
        stp     x21, x22, [sp, #168]
        stp     x23, x24, [sp, #184]
        stp     x25, x26, [sp, #200]
        stp     x27, x28, [sp, #216]
        str     x29, [sp, #232]
        str     x30, [sp, #272]
        mrs     x9, nzcv
        str     x9, [sp, #256]
        mrs     x9, fpsr
        str     x9, [sp, #264]
        add     x9, sp, #288
        stp     q0, q1, [x9], #32
        stp     q2, q3, [x9], #32
        stp     q4, q5, [x9], #32
        stp     q6, q7, [x9], #32
        stp     q8, q9, [x9], #32
        stp     q10, q11, [x9], #32
        stp     q12, q13, [x9], #32
        stp     q14, q15, [x9], #32
        stp     q16, q17, [x9], #32
        stp     q18, q19, [x9], #32
        stp     q20, q21, [x9], #32
        stp     q22, q23, [x9], #32
        stp     q24, q25, [x9], #32
        stp     q26, q27, [x9], #32
        stp     q28, q29, [x9], #32
        stp     q30, q31, [x9], #32
        add     x9, sp, #800
        ldp     x10, x11, [x9]
        str     x10, [sp, #0]
        str     x11, [sp, #240]
        add     x10, x9, #16
        str     x10, [sp, #248]
        mov     x1, sp
        bl      __worlds_trace
        add     x9, sp, #288
        ldp     q0, q1, [x9], #32
        ldp     q2, q3, [x9], #32
        ldp     q4, q5, [x9], #32
        ldp     q6, q7, [x9], #32
        ldp     q8, q9, [x9], #32
        ldp     q10, q11, [x9], #32
        ldp     q12, q13, [x9], #32
        ldp     q14, q15, [x9], #32
        ldp     q16, q17, [x9], #32
        ldp     q18, q19, [x9], #32
        ldp     q20, q21, [x9], #32
        ldp     q22, q23, [x9], #32
        ldp     q24, q25, [x9], #32
        ldp     q26, q27, [x9], #32
        ldp     q28, q29, [x9], #32
        ldp     q30, q31, [x9], #32
        ldr     x9, [sp, #264]
        msr     fpsr, x9
        ldr     x9, [sp, #256]
        msr     nzcv, x9
        ldp     x1, x2, [sp, #8]
        ldp     x3, x4, [sp, #24]
        ldp     x5, x6, [sp, #40]
        ldp     x7, x8, [sp, #56]
        ldp     x9, x10, [sp, #72]
        ldp     x11, x12, [sp, #88]
        ldp     x13, x14, [sp, #104]
        ldp     x15, x16, [sp, #120]
        ldp     x17, x18, [sp, #136]
        ldp     x19, x20, [sp, #152]
        ldp     x21, x22, [sp, #168]
        ldp     x23, x24, [sp, #184]
        ldp     x25, x26, [sp, #200]
        ldp     x27, x28, [sp, #216]
        ldr     x29, [sp, #232]
        ldr     x30, [sp, #272]
        add     sp, sp, #800
        ret
        .size   __worlds_trace_entry, . - __worlds_trace_entry

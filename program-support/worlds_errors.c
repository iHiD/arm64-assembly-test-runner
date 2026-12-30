// Linked into every program that bin/build-program.sh builds.
// If the program crashes, this writes what happened to the file named by PROGRAM_CRASH_REPORT,
// and bin/run-program.sh turns the report into error events for the caller.
//
// The report has one fact on each line:
//   signal SIGSEGV
//   message Segmentation fault at address 0x0
//   line 16           (the traced line that was running, when the program traces its lines)
//   pc 0x400778       (the instruction that crashed)
//   lr 0x4008e0       (x30, the return address of the last call)
//   frame 0x400a10    (a return address from each frame record that x29 links)
//   stack 0x400a10    (a word on the stack that could be a return address into the program's code)
//
// bin/program-errors.sh reads the stack's words only if no other address is in main.s,
// for example after a bad pointer passed to puts crashes inside the C library.
//
// The handler ends the program itself with _exit.
// qemu-aarch64 under Rosetta waits forever after a crash that it handles itself.

#define _GNU_SOURCE

#include <fcntl.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <ucontext.h>
#include <unistd.h>

// When the program traces its lines, these come from the tracer.
extern int __worlds_current_line __attribute__((weak));
extern void __worlds_trace_flush(void) __attribute__((weak));

extern char __executable_start[], etext[];

static const char *report_path;
static int report = -1;
static char alternate_stack[65536];
// Writing a frame record into this pipe tells whether it can be read, without a second crash.
static int probe[2] = {-1, -1};

static const struct {
   int number;
   const char *name;
   const char *message;
} signals[] = {
   {SIGSEGV, "SIGSEGV", "Segmentation fault"},
   {SIGBUS, "SIGBUS", "Bus error"},
   {SIGILL, "SIGILL", "Illegal instruction"},
   {SIGTRAP, "SIGTRAP", "Trace or breakpoint trap"},
   {SIGFPE, "SIGFPE", "Floating point exception"},
};

static void put(const char *text)
{
   size_t length = strlen(text);
   while (length > 0) {
      ssize_t written = write(report, text, length);
      if (written <= 0)
         return;
      text += written;
      length -= (size_t)written;
   }
}

static void put_hex(const char *name, uintptr_t value)
{
   char text[64];
   snprintf(text, sizeof text, "%s %#lx\n", name, (unsigned long)value);
   put(text);
}

// The C library signs the return addresses it saves (pointer authentication), which sets their top bits.
// Program addresses fit in 48 bits.
static uintptr_t unsigned_address(uintptr_t address)
{
   return address & (((uintptr_t)1 << 48) - 1);
}

static int readable(const void *address, size_t size)
{
   char copy[16];
   if (probe[0] < 0 || write(probe[1], address, size) != (ssize_t)size)
      return 0;
   return read(probe[0], copy, size) == (ssize_t)size;
}

// Each frame record is further up the stack than the last.
static void put_frames(uintptr_t fp, uintptr_t sp)
{
   for (int count = 0; count < 64 && fp >= sp && fp % 16 == 0; count++) {
      uintptr_t *record = (uintptr_t *)fp;
      if (!readable(record, 16) || !record[1])
         return;
      put_hex("frame", unsigned_address(record[1]));
      if (record[0] <= fp)
         return;
      fp = record[0];
   }
}

static void put_stack(uintptr_t sp)
{
   int found = 0;
   for (uintptr_t *word = (uintptr_t *)sp; found < 32 && word < (uintptr_t *)sp + 1024; word++) {
      if (!readable(word, sizeof *word))
         return;
      uintptr_t address = unsigned_address(*word);
      if (address > (uintptr_t)__executable_start && address < (uintptr_t)etext) {
         put_hex("stack", address);
         found++;
      }
   }
}

static void on_crash(int number, siginfo_t *info, void *context)
{
   const ucontext_t *machine = context;
   const char *name = "signal", *message = "The program crashed";
   char text[160];

   if (__worlds_trace_flush)
      __worlds_trace_flush();

   // The report is made here, so a program that doesn't crash leaves no file for bin/run-program.sh to remove.
   report = open(report_path, O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0600);

   for (size_t i = 0; i < sizeof signals / sizeof signals[0]; i++) {
      if (signals[i].number == number) {
         name = signals[i].name;
         message = signals[i].message;
      }
   }
   snprintf(text, sizeof text, "signal %s\n", name);
   put(text);
   if (number == SIGSEGV || number == SIGBUS)
      snprintf(text, sizeof text, "message %s at address 0x%lx\n", message, (unsigned long)info->si_addr);
   else
      snprintf(text, sizeof text, "message %s\n", message);
   put(text);
   if (&__worlds_current_line && __worlds_current_line > 0) {
      snprintf(text, sizeof text, "line %d\n", __worlds_current_line);
      put(text);
   }
   put_hex("pc", machine->uc_mcontext.pc);
   put_hex("lr", machine->uc_mcontext.regs[30]);
   put_frames(machine->uc_mcontext.regs[29], machine->uc_mcontext.sp);
   put_stack(machine->uc_mcontext.sp);
   _exit(128 + number);
}

__attribute__((constructor)) static void catch_crashes(void)
{
   report_path = getenv("PROGRAM_CRASH_REPORT");
   if (!report_path)
      return;

   if (pipe2(probe, O_CLOEXEC | O_NONBLOCK) < 0)
      probe[0] = probe[1] = -1;

   // A crash from a stack that has run out needs a stack of its own.
   stack_t stack = {.ss_sp = alternate_stack, .ss_size = sizeof alternate_stack};
   sigaltstack(&stack, NULL);

   struct sigaction action;
   memset(&action, 0, sizeof action);
   action.sa_sigaction = on_crash;
   action.sa_flags = SA_SIGINFO | SA_ONSTACK;
   sigemptyset(&action.sa_mask);
   for (size_t i = 0; i < sizeof signals / sizeof signals[0]; i++)
      sigaction(signals[i].number, &action, NULL);
}

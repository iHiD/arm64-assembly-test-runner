// Linked into the traced copy of the student's program that bin/build-program.sh builds.
// __worlds_trace_entry calls __worlds_trace before each instruction line of main.s runs,
// with a copy of every register.
//
// The tracer sends @line_started for the line, after @variable_changed for each register and data label
// that the line before it changed. So a change is sent with the line that made it,
// before the next line is announced.
//
// Events wait in a buffer, which is sent before each line that calls out of main.s
// (a world function, the C library or a system call), so the caller reads lines and calls in order.
// It is also sent when the program exits, and by program-support/worlds_errors.c when it crashes.

#define _GNU_SOURCE

#include <fcntl.h>
#include <inttypes.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

// The registers that the step-through shows when a line changes them.
// The choice is provisional, and this list is the one place to change it.
// A name is x0 to x30, sp or flags (N, Z, C and V).
// If a line names a register as wN, its change is shown as wN, with the 32-bit value.
static const char *const shown_registers[] = {
   "x0",  "x1",  "x2",  "x3",  "x4",  "x5",  "x6",  "x7",  "x8",  "x9",
   "x10", "x11", "x12", "x13", "x14", "x15", "x16", "x17", "x18", "x19",
   "x20", "x21", "x22", "x23", "x24", "x25", "x26", "x27", "x28",
   "flags",
};

// A call out of main.s changes x0 to x18 and the flags as it likes,
// so after one only its result is shown: nothing for a world function that returns void,
// w0 for one that returns a number or a boolean, and x0 for the C library and system calls.
enum call { NO_CALL, CALL_WITHOUT_RESULT, CALL_WITH_RESULT_IN_W0, CALL_WITH_RESULT_IN_X0 };

#define LINE_LIMIT 10000

// One entry for each instruction line of main.s, written by bin/trace_lines.awk at the end of the traced copy.
struct line_info {
   int32_t line;
   uint32_t w_registers;
   int32_t call;
   int32_t sets_flags;
};

// One entry for each label in a data section that has numbers after it, such as `counter: .word 0`.
struct data_label {
   const unsigned char *address;
   const char *name;
   int32_t width;
   int32_t count;
   int32_t is_float;
   int32_t unused;
};

extern const struct line_info __worlds_lines[];
extern const struct data_label __worlds_data[];

// The frame that __worlds_trace_entry saves: x0 to x30, then sp and the flags.
enum { SP = 31, FLAGS = 32, SAVED = 33 };

int __worlds_current_line;

static FILE *calls;
static int started, stopped, lines_run;
static uint64_t shown;
static const struct line_info **info_by_line;
static int largest_line;
static int last_line;
static uint64_t last_registers[SAVED];
// The flags are sent after each line that sets them (such as cmp), if they differ from the last ones sent.
// After a call out of main.s, the next line that sets them sends them whatever they are.
static uint64_t last_flags;
static int flags_known;
static unsigned char *last_data;
static size_t data_size;

void __worlds_trace_flush(void)
{
   if (calls)
      fflush(calls);
}

static int register_number(const char *name)
{
   if (strcmp(name, "sp") == 0)
      return SP;
   if (strcmp(name, "flags") == 0)
      return FLAGS;
   if (name[0] == 'x' && name[1] >= '0' && name[1] <= '9') {
      int number = atoi(name + 1);
      if (number <= 30)
         return number;
   }
   return -1;
}

static size_t label_size(const struct data_label *label)
{
   return (size_t)label->width * (size_t)label->count;
}

static void copy_data(void)
{
   unsigned char *copy = last_data;
   for (const struct data_label *label = __worlds_data; label->address; label++) {
      memcpy(copy, label->address, label_size(label));
      copy += label_size(label);
   }
}

static int start(void)
{
   const char *path = getenv("INTEROP_CALLS");
   started = 1;
   if (!path || !(calls = fopen(path, "we")))
      return 0;
   setvbuf(calls, NULL, _IOFBF, 1 << 16);

   for (size_t i = 0; i < sizeof shown_registers / sizeof shown_registers[0]; i++) {
      int number = register_number(shown_registers[i]);
      if (number >= 0)
         shown |= (uint64_t)1 << number;
   }

   for (const struct line_info *info = __worlds_lines; info->line; info++)
      if (info->line > largest_line)
         largest_line = info->line;
   info_by_line = calloc((size_t)largest_line + 1, sizeof *info_by_line);
   if (!info_by_line)
      return 0;
   for (const struct line_info *info = __worlds_lines; info->line; info++)
      info_by_line[info->line] = info;

   for (const struct data_label *label = __worlds_data; label->address; label++)
      data_size += label_size(label);
   last_data = malloc(data_size + 1);
   if (!last_data)
      return 0;
   copy_data();
   return 1;
}

static void send_number(const struct data_label *label, const unsigned char *value)
{
   if (label->is_float && label->width == 4) {
      float number;
      memcpy(&number, value, 4);
      fprintf(calls, "%g", (double)number);
   } else if (label->is_float) {
      double number;
      memcpy(&number, value, 8);
      fprintf(calls, "%g", number);
   } else {
      int64_t number = 0;
      switch (label->width) {
      case 1: number = *(const int8_t *)value; break;
      case 2: { int16_t n; memcpy(&n, value, 2); number = n; break; }
      case 4: { int32_t n; memcpy(&n, value, 4); number = n; break; }
      default: memcpy(&number, value, 8); break;
      }
      fprintf(calls, "%" PRId64, number);
   }
}

// A label with several numbers after it is shown as a list, such as {1, 2, 3}.
static void send_data_changes(void)
{
   unsigned char *copy = last_data;
   for (const struct data_label *label = __worlds_data; label->address; label++) {
      size_t size = label_size(label);
      if (memcmp(copy, label->address, size) != 0) {
         fprintf(calls, "@variable_changed\t%d\t%s\t", last_line, label->name);
         if (label->count > 1)
            fputc('{', calls);
         for (int i = 0; i < label->count; i++) {
            if (i > 0)
               fputs(", ", calls);
            send_number(label, label->address + (size_t)i * (size_t)label->width);
         }
         if (label->count > 1)
            fputc('}', calls);
         fputc('\n', calls);
         memcpy(copy, label->address, size);
      }
      copy += size;
   }
}

static const struct line_info *info_for(int line)
{
   return line >= 1 && line <= largest_line ? info_by_line[line] : NULL;
}

static void send_register_changes(const uint64_t *registers)
{
   const struct line_info *last = info_for(last_line);
   uint64_t changes = shown;

   if (last && last->call == CALL_WITHOUT_RESULT)
      changes = 0;
   else if (last && last->call != NO_CALL)
      changes &= 1;

   // A call's result is sent even when it is the value the register already had.
   int result = last && (last->call == CALL_WITH_RESULT_IN_W0 || last->call == CALL_WITH_RESULT_IN_X0);
   for (int number = 0; number < FLAGS; number++) {
      if (!(changes >> number & 1) || (registers[number] == last_registers[number] && !(result && number == 0)))
         continue;
      int as_w = number < 31 && last && (last->w_registers >> number & 1);
      if (last && last->call == CALL_WITH_RESULT_IN_W0)
         as_w = 1;
      if (number == SP)
         fprintf(calls, "@variable_changed\t%d\tsp\t%" PRIu64 "\n", last_line, registers[number]);
      else if (as_w)
         fprintf(calls, "@variable_changed\t%d\tw%d\t%" PRId32 "\n", last_line, number, (int32_t)registers[number]);
      else
         fprintf(calls, "@variable_changed\t%d\tx%d\t%" PRId64 "\n", last_line, number, (int64_t)registers[number]);
   }

   uint64_t flags = registers[FLAGS] >> 28 & 15;
   if ((shown >> FLAGS & 1) && last && last->sets_flags && (!flags_known || flags != last_flags)) {
      fprintf(calls, "@variable_changed\t%d\tflags\t%c%c%c%c\n", last_line, flags & 8 ? 'N' : '-',
              flags & 4 ? 'Z' : '-', flags & 2 ? 'C' : '-', flags & 1 ? 'V' : '-');
      last_flags = flags;
      flags_known = 1;
   }
   if (last && last->call != NO_CALL)
      flags_known = 0;
}

void __worlds_trace(int line, const uint64_t *registers)
{
   if (!started && !start())
      stopped = 1;
   if (stopped)
      return;

   if (last_line) {
      send_register_changes(registers);
      send_data_changes();
   }

   if (++lines_run > LINE_LIMIT) {
      stopped = 1;
      __worlds_current_line = 0;
      fprintf(calls, "@lines_stopped\t%d\n", line);
      fflush(calls);
      return;
   }

   fprintf(calls, "@line_started\t%d\n", line);
   const struct line_info *info = info_for(line);
   if (info && info->call != NO_CALL)
      fflush(calls);

   memcpy(last_registers, registers, sizeof last_registers);
   last_line = __worlds_current_line = line;
}

#!/usr/bin/env sh

# Synopsis:
# Build the program in a folder once, so bin/run-program.sh can run it any number of times.

# Arguments:
# $1: path to the folder that holds the program's .s and .c files

# Output:
# The assembler's and compiler's output, error output and exit code.
# The built program is left in the folder as `program`.

# Example:
# ./bin/build-program.sh path/to/program/folder/

if [ -z "$1" ]; then
    echo "usage: ./bin/build-program.sh path/to/program/folder/" >&2
    exit 1
fi

if [ -n "${INTEROP_CALLS:-}" ]; then
    printf '@launched\ttests.results_per_test\tprograms.stdout\tprograms.stdout_per_line\n' > "${INTEROP_CALLS}"
fi

runner_dir=$(cd "$(dirname "$0")/.." && pwd)
support_dir="${runner_dir}/program-support"

cd "$1" || exit 1

# -g keeps each instruction's line number in the program.
# A static program needs no Arm64 libraries when it runs.
# The student's calls to printf, puts, putchar and write go to program-support/worlds_stdout.c,
# which sends what they print to the caller with the line of the call.
exec aarch64-linux-gnu-gcc -g -Wall -Wextra -static \
    -Wl,--wrap=printf,--wrap=puts,--wrap=putchar,--wrap=write \
    -o program *.s *.c "${support_dir}/worlds_stdout.o"

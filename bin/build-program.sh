#!/usr/bin/env sh

# Synopsis:
# Build the program in a folder once, so bin/run-program.sh can run it any number of times.

# Arguments:
# $1: path to the folder that holds the program's .s and .c files, with main.s as the student's file

# Output:
# The assembler's and compiler's output, error output and exit code.
# The built program is left in the folder as `program`,
# and the features it adds to the runner's are listed in `program.features`.

# Example:
# ./bin/build-program.sh path/to/program/folder/

if [ -z "$1" ]; then
    echo "usage: ./bin/build-program.sh path/to/program/folder/" >&2
    exit 1
fi

if [ -n "${INTEROP_CALLS:-}" ]; then
    printf '@launched\ttests.results_per_test\tprograms.stdout\n' > "${INTEROP_CALLS}"
fi

runner_dir=$(cd "$(dirname "$0")/.." && pwd)
support_dir="${runner_dir}/program-support"

cd "$1" || exit 1

: > program.features

# The student's own code is built first, so the assembler's errors and warnings describe it.
# -g keeps each instruction's line number in the program.
# A static program needs no Arm64 libraries when it runs.
aarch64-linux-gnu-gcc -g -Wall -Wextra -static -o program *.s *.c || exit

if [ ! -f main.s ]; then
    exit 0
fi

# Then the program is built again from a copy of main.s that sends each line as it starts,
# and the registers and data each line changed. Every line stays where it was.
mkdir -p .worlds
other_files=$(ls *.s *.c | grep -vx main.s)
# shellcheck disable=SC2086
awk -f "${runner_dir}/bin/world_results.awk" $(ls *.c 2> /dev/null) > .worlds/results
awk -v include="${support_dir}/worlds_trace.inc" -v results=.worlds/results \
    -f "${runner_dir}/bin/trace_lines.awk" main.s main.s > .worlds/main.s || exit 0

# If the copy doesn't build, the program built from the student's code is kept, and no lines are sent.
# shellcheck disable=SC2086
if aarch64-linux-gnu-gcc -g -w -static -o .worlds/program .worlds/main.s ${other_files} \
    "${support_dir}/worlds_trace.o" "${support_dir}/worlds_trace_entry.s" > /dev/null 2>&1; then
    mv .worlds/program program
    printf 'programs.executed_lines\n' >> program.features
fi

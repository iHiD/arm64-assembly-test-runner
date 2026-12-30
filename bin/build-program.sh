#!/usr/bin/env sh

# Synopsis:
# Build the program in a folder once, so bin/run-program.sh can run it any number of times.

# Arguments:
# $1: path to the folder that holds the program's .s and .c files, with main.s as the student's file

# Output:
# The assembler's and compiler's output, error output and exit code.
# The built program is left in the folder as `program`.
# If the program doesn't build, the script also sends an error_raised event to the caller for each error.

# Example:
# ./bin/build-program.sh path/to/program/folder/

if [ -z "$1" ]; then
    echo "usage: ./bin/build-program.sh path/to/program/folder/" >&2
    exit 1
fi

if [ -n "${INTEROP_CALLS:-}" ]; then
    printf '@launched\ttests.results_per_test\tprograms.stdout\tprograms.structured_errors\n' > "${INTEROP_CALLS}"
fi

runner_dir=$(cd "$(dirname "$0")/.." && pwd)
support_dir="${runner_dir}/program-support"

cd "$1" || exit 1

# -g keeps each instruction's line number in the program.
# A static program needs no Arm64 libraries when it runs.
# program-support/worlds_errors.c reports a crash, so bin/run-program.sh can send it as an error.
# The compiler's error output is kept in build_output, and its output goes to the script's output.
{ build_output=$(aarch64-linux-gnu-gcc -g -Wall -Wextra -static -o program *.s *.c "${support_dir}/worlds_errors.o" 2>&1 >&3); } 3>&1
exit_code=$?
if [ -n "${build_output}" ]; then
    printf '%s\n' "${build_output}" >&2
fi

if [ "${exit_code}" -ne 0 ]; then
    printf '%s\n' "${build_output}" | "${runner_dir}/bin/program-errors.sh" compile -
fi
exit "${exit_code}"

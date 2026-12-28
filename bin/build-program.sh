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
build_output=$(mktemp)
aarch64-linux-gnu-gcc -g -Wall -Wextra -static -o program *.s *.c "${support_dir}/worlds_errors.o" 2> "${build_output}"
exit_code=$?
cat "${build_output}" >&2

if [ "${exit_code}" -ne 0 ]; then
    "${runner_dir}/bin/program-errors.sh" compile "${build_output}"
else
    "${runner_dir}/bin/program-errors.sh" functions .
fi
rm "${build_output}"
exit "${exit_code}"

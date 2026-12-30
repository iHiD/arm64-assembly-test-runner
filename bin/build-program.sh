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

# The program is built from a copy of main.s that sends each line as it starts,
# and the registers and data each line changed. Every line stays where it was.
# -g keeps each instruction's line number in the program.
# A static program needs no Arm64 libraries when it runs.
traced=false
if [ -f main.s ]; then
    mkdir -p .worlds
    other_files=""
    c_files=""
    for file in *.s *.c; do
        case "${file}" in
            main.s | '*.s' | '*.c') ;;
            *.c) other_files="${other_files} ${file}"; c_files="${c_files} ${file}" ;;
            *) other_files="${other_files} ${file}" ;;
        esac
    done
    # shellcheck disable=SC2086
    awk -f "${runner_dir}/bin/world_results.awk" ${c_files} < /dev/null > .worlds/results
    # shellcheck disable=SC2086
    if awk -v include="${support_dir}/worlds_trace.inc" -v results=.worlds/results \
        -f "${runner_dir}/bin/trace_lines.awk" main.s main.s > .worlds/main.s \
        && aarch64-linux-gnu-gcc -g -Wall -Wextra -static -o .worlds/program .worlds/main.s ${other_files} \
            "${support_dir}/worlds_trace.o" "${support_dir}/worlds_trace_entry.s" > .worlds/build-output 2>&1; then
        traced=true
    fi
fi

# If the copy built without a word from the assembler, compiler or linker, the student's code builds the same way, and the copy is the program.
if [ "${traced}" = true ] && [ ! -s .worlds/build-output ]; then
    mv .worlds/program program
    printf 'programs.executed_lines\n' >> program.features
    exit 0
fi

# Otherwise the student's own code is built, so its errors and warnings name the lines of main.s.
# If the copy built with warnings, it's still the program.
# If it didn't build, the program built from the student's code is kept, and no lines are sent.
aarch64-linux-gnu-gcc -g -Wall -Wextra -static -o program *.s *.c || exit
if [ "${traced}" = true ]; then
    mv .worlds/program program
    printf 'programs.executed_lines\n' >> program.features
fi

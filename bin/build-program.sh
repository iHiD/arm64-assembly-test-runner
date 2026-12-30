#!/usr/bin/env sh

# Synopsis:
# Build the program in a folder once, so bin/run-program.sh can run it any number of times.

# Arguments:
# $1: path to the folder that holds the program's .s and .c files, with main.s as the student's file

# Output:
# The assembler's and compiler's output, error output and exit code.
# The built program is left in the folder as `program`,
# and the features it adds to the runner's are listed in `program.features`.
# If the program doesn't build, the script also sends an error_raised event to the caller for each error.

# Example:
# ./bin/build-program.sh path/to/program/folder/

if [ -z "$1" ]; then
    echo "usage: ./bin/build-program.sh path/to/program/folder/" >&2
    exit 1
fi

if [ -n "${INTEROP_CALLS:-}" ]; then
    printf '@launched\ttests.results_per_test\tprograms.stdout\tprograms.structured_errors\tprograms.stdout_per_line\n' > "${INTEROP_CALLS}"
fi

runner_dir=$(cd "$(dirname "$0")/.." && pwd)
support_dir="${runner_dir}/program-support"

cd "$1" || exit 1

: > program.features

# The student's calls to printf, puts, putchar and write go to program-support/worlds_stdout.c,
# which sends what they print to the caller with the line of the call.
# program-support/worlds_errors.c reports a crash, so bin/run-program.sh can send it as an error.
wrap_prints="-Wl,--wrap=printf,--wrap=puts,--wrap=putchar,--wrap=write"
support_objects="${support_dir}/worlds_errors.o ${support_dir}/worlds_stdout.o"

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
        && aarch64-linux-gnu-gcc -g -Wall -Wextra -static ${wrap_prints} -o .worlds/program .worlds/main.s ${other_files} \
            ${support_objects} "${support_dir}/worlds_trace.o" "${support_dir}/worlds_trace_entry.s" > .worlds/build-output 2>&1; then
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
# The compiler's error output is kept in build_output, and its output goes to the script's output.
# shellcheck disable=SC2086
{ build_output=$(aarch64-linux-gnu-gcc -g -Wall -Wextra -static ${wrap_prints} -o program *.s *.c ${support_objects} 2>&1 >&3); } 3>&1
exit_code=$?
if [ -n "${build_output}" ]; then
    printf '%s\n' "${build_output}" >&2
fi

if [ "${exit_code}" -ne 0 ]; then
    printf '%s\n' "${build_output}" | "${runner_dir}/bin/program-errors.sh" compile -
    exit "${exit_code}"
fi

# If the copy built with warnings, it's still the program.
# If it didn't build, the program built from the student's code is kept, and no lines are sent.
if [ "${traced}" = true ]; then
    mv .worlds/program program
    printf 'programs.executed_lines\n' >> program.features
fi

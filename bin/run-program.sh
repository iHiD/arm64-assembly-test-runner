#!/usr/bin/env sh

# Synopsis:
# Run the program in a folder once, after bin/build-program.sh has built it.

# Arguments:
# $1: path to the folder that holds the program

# Environment:
# INTEROP_CALLS and INTEROP_REPLIES are the paths of two named pipes, set by the caller.
# The program inherits them, and its library uses them to talk to the caller.

# Output:
# The program's output, error output and exit code.
# If the program crashes, the script also sends an error_raised event to the caller,
# then an error_frame_added event for each place in main.s that was running.

# Example:
# INTEROP_CALLS=/tmp/calls INTEROP_REPLIES=/tmp/replies ./bin/run-program.sh path/to/program/folder/

if [ -z "$1" ]; then
    echo "usage: ./bin/run-program.sh path/to/program/folder/" >&2
    exit 1
fi

# The program inherits this open end of the calls pipe, so a caller that reads
# the pipe until it closes also reads the program's calls.
# The build lists the features it added, one on each line, in program.features.
if [ -n "${INTEROP_CALLS:-}" ]; then
    exec 9> "${INTEROP_CALLS}"
    {
        printf '@launched\ttests.results_per_test\tprograms.stdout\tprograms.structured_errors\tprograms.stdout_per_line'
        if [ -f "$1/program.features" ]; then
            while IFS= read -r feature; do printf '\t%s' "${feature}"; done < "$1/program.features"
        fi
        printf '\n'
    } >&9
fi

start_dir=$PWD

cd "$1" || exit 1

if [ ! -x program ]; then
    echo "$1 has no built program. Run bin/build-program.sh first." >&2
    exit 1
fi

# program-support/worlds_errors.c writes the crash report only if the program crashes.
crash_report="${TMPDIR:-/tmp}/program-crash.$$"
trap 'if [ -e "${crash_report}" ]; then rm "${crash_report}"; fi; exit 143' TERM

if [ "$(uname -m)" = aarch64 ]; then
    PROGRAM_CRASH_REPORT="${crash_report}" ./program
else
    PROGRAM_CRASH_REPORT="${crash_report}" qemu-aarch64 ./program
fi
exit_code=$?

if [ -e "${crash_report}" ]; then
    if [ -s "${crash_report}" ]; then
        runner_dir=$(cd "${start_dir}" && cd "$(dirname "$0")/.." && pwd)
        "${runner_dir}/bin/program-errors.sh" crash . "${crash_report}"
    fi
    rm "${crash_report}"
fi
exit "${exit_code}"

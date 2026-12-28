#!/usr/bin/env sh

# Synopsis:
# Send a program's errors to the caller as error_raised and error_frame_added events.

# Usage:
# program-errors.sh compile <build-output-file>
#   Sends one event for each error from the assembler, the compiler or the linker.
# program-errors.sh functions <program-dir>
#   Writes program.functions, which names the function that each line of main.s is in.
# program-errors.sh crash <program-dir> <crash-report-file>
#   Sends the signal that stopped the program, and the places in main.s that were running.
#   program-support/worlds_errors.c writes the report.

# Environment:
# INTEROP_CALLS is the path of the pipe the events are written to.

# Each field of an event has its tabs, new lines, carriage returns and backslashes escaped.
escape='
function escape(field) {
    gsub(/\\/, "\\\\", field)
    gsub(/\t/, "\\t", field)
    gsub(/\r/, "\\r", field)
    gsub(/\n/, "\\n", field)
    return field
}
'

send() {
    if [ -n "${INTEROP_CALLS:-}" ]; then
        cat >> "${INTEROP_CALLS}"
    else
        cat > /dev/null
    fi
}

# gas writes `main.s:5: Error: <message>`, and then `main.s:5: Info: ...` lines that belong to it.
# gcc writes `maze.c:3:7: error: <message>`.
# The linker writes `main.s:9:(.text+0x8): undefined reference to 'bar'` when it knows the line,
# and `<path>/ld: <message>` when it doesn't.
compile_errors() {
    awk "${escape}"'
    function finish() {
        if (message == "") return
        printf "@error_raised\tcompile\t%s\t\t%s", line, escape(message)
        if (file != "") printf "\tfile\t%s", escape(file)
        if (column != "") printf "\tstart_column\t%s", column
        printf "\traw\t%s\n", escape(raw)
        sent = 1
        message = ""
    }
    function place(text,    parts, count, name) {
        count = split(text, parts, ":")
        name = parts[1]
        sub(/.*\//, "", name)
        return name
    }
    { all = all (NR > 1 ? "\n" : "") $0 }
    / Assembler messages:$/ || /^collect2: / || /: in function [`'"'"']/ || /: warning: / || /: Warning: / { finish(); next }
    match($0, /^[^: ]+:[0-9]+: Info: /) { if (message != "") raw = raw "\n" $0; next }
    match($0, /^[^: ]+:[0-9]+: (Error|Fatal error): /) {
        finish()
        file = place($0); column = ""
        split($0, parts, ":"); line = parts[2]
        message = substr($0, RLENGTH + 1); raw = $0; sub(/^[^ :]*\//, "", raw)
        next
    }
    match($0, /^[^: ]+:[0-9]+:[0-9]+: (fatal )?error: /) {
        finish()
        file = place($0)
        split($0, parts, ":"); line = parts[2]; column = parts[3]
        message = substr($0, RLENGTH + 1); raw = $0; sub(/^[^ :]*\//, "", raw)
        next
    }
    match($0, /^[^: ]+:[0-9]+:\([^)]*\): /) {
        finish()
        file = place($0); column = ""
        split($0, parts, ":"); line = parts[2]
        message = substr($0, RLENGTH + 1); raw = $0; sub(/^[^ :]*\//, "", raw)
        next
    }
    match($0, /^[^ ]*ld: /) {
        finish()
        file = ""; line = ""; column = ""
        message = substr($0, RLENGTH + 1); raw = $0; sub(/^[^ :]*\//, "", raw)
        sub(/^[^ ]*\.o: /, "", message)
        next
    }
    END {
        finish()
        if (!sent && all != "") printf "@error_raised\tcompile\t\t\t%s\traw\t%s\n", escape(all), escape(all)
    }' "$1" | send
}

# A label starts a function if the file makes it global, gives it the type %function, or calls it with bl.
# Each line of program.functions is the line a function starts on, and its name.
functions() {
    if [ ! -f "$1/main.s" ]; then
        : > "$1/program.functions"
        return
    fi
    awk '
    function code(text) { sub(/\/\/.*/, "", text); return text }
    FNR == NR {
        text = code($0)
        if (match(text, /^[ \t]*\.(globl|global)[ \t]+[A-Za-z_.$][A-Za-z0-9_.$]*/)) {
            name = substr(text, RSTART, RLENGTH); sub(/^[ \t]*\.[a-z]+[ \t]+/, "", name)
            is_function[name] = 1
        }
        if (text ~ /^[ \t]*\.type[ \t]/ && text ~ /function/) {
            name = text; sub(/^[ \t]*\.type[ \t]+/, "", name); sub(/[ \t,].*/, "", name)
            is_function[name] = 1
        }
        if (match(text, /(^|[ \t:;])bl[ \t]+[A-Za-z_.$][A-Za-z0-9_.$]*/)) {
            name = substr(text, RSTART, RLENGTH); sub(/^.*bl[ \t]+/, "", name)
            is_function[name] = 1
        }
        next
    }
    {
        text = code($0)
        while (match(text, /^[ \t]*[A-Za-z_.$][A-Za-z0-9_.$]*:/)) {
            name = substr(text, RSTART, RLENGTH); sub(/^[ \t]*/, "", name); sub(/:$/, "", name)
            if (name in is_function) print FNR "\t" name
            text = substr(text, RLENGTH + 1)
        }
    }' "$1/main.s" "$1/main.s" > "$1/program.functions"
}

# Each address in the report becomes a place: its line in main.s and the function it is in.
# A return address is one instruction past the call, so the call's own place is looked up.
crash_errors() {
    program_dir=$1
    report=$2
    addresses=$(awk '
        $1 == "pc" { print $2 }
        $1 == "lr" || $1 == "frame" || $1 == "stack" { printf "%#x\n", strtonum_hex($2) - 4 }
        function strtonum_hex(text,    value, i, digit) {
            text = tolower(text); sub(/^0x/, "", text); value = 0
            for (i = 1; i <= length(text); i++) value = value * 16 + index("0123456789abcdef", substr(text, i, 1)) - 1
            return value
        }' "${report}")
    places=$(mktemp)
    if [ -n "${addresses}" ]; then
        # shellcheck disable=SC2086
        aarch64-linux-gnu-addr2line -e "${program_dir}/program" ${addresses} > "${places}" 2> /dev/null ||
            addr2line -e "${program_dir}/program" ${addresses} > "${places}" 2> /dev/null
    fi
    touch "${program_dir}/program.functions"
    awk "${escape}"'
    FILENAME == ARGV[1] { function_at[$1] = $2; next }
    FILENAME == ARGV[2] {
        if ($1 == "signal") signal = $2
        else if ($1 == "message") { message = $0; sub(/^message /, "", message) }
        else if ($1 == "line") traced_line = $2
        else kinds[++count] = $1
        next
    }
    {
        file = $0; sub(/:[^:]*$/, "", file); sub(/.*\//, "", file)
        line = $0; sub(/.*:/, "", line); sub(/ .*/, "", line)
        place = ++places
        if (file == "main.s" && line + 0 > 0) place_line[place] = line + 0
    }
    function function_of(line,    l) {
        for (l = line; l > 0; l--) if (l in function_at) return function_at[l]
        return ""
    }
    END {
        # The crashing instruction comes first. The return address in x30 is the caller only if it is in another function.
        for (i = 1; i <= places; i++) {
            if (!(i in place_line) || kinds[i] == "stack") continue
            name = function_of(place_line[i])
            if (kinds[i] == "lr" && frames > 0 && name == frame_function[frames]) continue
            if (frames > 0 && place_line[i] == frame_line[frames]) continue
            frames++
            frame_line[frames] = place_line[i]
            frame_function[frames] = name
        }
        # A word on the stack is used only when nothing else is in main.s, and only the first one.
        for (i = 1; i <= places && frames == 0; i++) {
            if (!(i in place_line) || kinds[i] != "stack") continue
            frames = 1
            frame_line[1] = place_line[i]
            frame_function[1] = function_of(place_line[i])
        }
        line = traced_line != "" ? traced_line : (frames > 0 ? frame_line[1] : "")
        printf "@error_raised\truntime\t%s\t%s\t%s", line, signal, escape(message)
        if (line != "") printf "\tfile\tmain.s"
        printf "\n"
        for (i = 1; i <= frames; i++) printf "@error_frame_added\t%s\tmain.s\t%s\n", frame_line[i], escape(frame_function[i])
    }' "${program_dir}/program.functions" "${report}" "${places}" | send
    rm "${places}"
}

case "$1" in
    compile) compile_errors "$2" ;;
    functions) functions "$2" ;;
    crash) crash_errors "$2" "$3" ;;
    *)
        echo "usage: bin/program-errors.sh compile <build-output-file> | functions <program-dir> | crash <program-dir> <crash-report-file>" >&2
        exit 1
        ;;
esac

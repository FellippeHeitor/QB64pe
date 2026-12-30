' Tests stepping into $INCLUDE files with the $DEBUG protocol. As in protocol.bas,
' the program starts copies of itself and plays the part of the IDE. Which file and
' line a number stands for comes from the symbol file, see includes.flags.
$CONSOLE:ONLY
$DEBUG

DIM SHARED AS LONG host, client, port, total, nested, mainLines, highest
DIM SHARED AS STRING buffer, symbols
'$INCLUDE:'includes_defs.bi'
'$INCLUDE:'includes_defs.bi'

IF COMMAND$(1) = "debuggee" THEN
    total = 1 '@start
    '$INCLUDE:'includes_inline.bi'
    total = 2 '@between
    Twice 3 '@call
    '$INCLUDE:'includes_inline.bi'
    Unchecked '@unchecked
    InProcedure '@procedure
    Fails '@fails
    SYSTEM '@end
END IF

CHDIR _STARTDIR$
symbols = _READFILE$("includes.json")
KILL "includes.json"
mainLines = LineOf&("last")
highest = 1000

port = 28600
DO
    port = port + 1
    host = _OPENHOST("TCP/IP:" + _TOSTR$(port))
LOOP UNTIL host <> 0 OR port = 28700
IF host = 0 THEN PRINT "No free port": SYSTEM 1
ENVIRON "QB64DEBUGPORT=" + _TOSTR$(port)
ENVIRON "QB64PE_NOPROMPT=continue"

Try "Step into", "", 32, "step"
Try "Step over", "", 12, "step over"
Try "Step out of nested includes", "", 1, "step,step,step,step out,step out"
Try "Step out of a procedure in an include", "", 1, "run to line:call,step,step out"
Try "Step out of an include in a procedure", "", 1, "run to line:inprocedure,step,step out,step out"
Try "Breakpoint while stepping over", "includes_inline.bi:5", 1, "step over,step over"
Try "Breakpoints in each copy of a file", "includes_inline.bi:1", 5, "run"
Try "Set next line in an include", "", 1, "set next line:includes_inline.bi:5,step"
Try "Skip a line", "", 1, "set skip line:includes_inline.bi:1,step"
highest = mainLines + 10
Try "An IDE that doesn't know about includes", "", 14, "step"
SYSTEM

SUB InProcedure
    total = 3 '@inprocedure
    '$INCLUDE:'includes_inline.bi'
    total = 4 '@afterinclude
END SUB

' Runs a debuggee from the line @start and repeats the commands, separated by
' commas, printing where it stops
SUB Try (title AS STRING, breakpoints AS STRING, times AS LONG, commands AS STRING)
    DIM AS LONG i, j
    DIM AS STRING remaining, commandText, where, packed

    PRINT title; ":"
    $IF WIN THEN
        SHELL _DONTWAIT CHR$(34) + CHR$(34) + COMMAND$(0) + CHR$(34) + " debuggee >nul 2>&1" + CHR$(34)
    $ELSE
        SHELL _DONTWAIT CHR$(34) + COMMAND$(0) + CHR$(34) + " debuggee >/dev/null 2>&1"
    $END IF
    buffer = ""
    FOR i = 1 TO 2000
        client = _OPENCONNECTION(host)
        IF client THEN EXIT FOR
        _LIMIT 100
    NEXT
    IF client = 0 THEN PRINT "The debuggee did not connect": SYSTEM 1

    Send "vwatch:ok"
    Send "line count:" + MKL$(highest)
    IF LEN(breakpoints) THEN packed = NumbersOf$(breakpoints)
    packed = packed + MKL$(LineOf&("start"))
    Send "breakpoint count:" + MKL$(LEN(packed) \ 4)
    Send "breakpoint list:" + packed
    Send "run"
    where = NextStop$
    FOR i = 1 TO times
        remaining = commands
        DO WHILE LEN(remaining)
            j = INSTR(remaining + ",", ",")
            commandText = LEFT$(remaining, j - 1)
            remaining = MID$(remaining, j + 1)
            j = INSTR(commandText, ":")
            IF j THEN commandText = LEFT$(commandText, j) + LEFT$(NumbersOf$(MID$(commandText, j + 1)), 4)
            Send commandText
            IF INSTR(commandText, "skip line") = 0 THEN
                where = NextStop$
                PRINT "  "; where
                IF LEFT$(where, 4) = "quit" OR LEFT$(where, 7) = "nothing" THEN i = times: EXIT DO
            END IF
        LOOP
    NEXT
    Send "free"
    CLOSE #client
END SUB

' The numbers of a line in every copy of an include, or of a marker in this file
FUNCTION NumbersOf$ (where AS STRING)
    DIM AS LONG i, position
    DIM result AS STRING
    i = INSTR(where, ":")
    IF i = 0 THEN NumbersOf$ = MKL$(LineOf&(where)): EXIT FUNCTION
    position = INSTR(symbols, LEFT$(where, i - 1))
    DO WHILE position
        result = result + MKL$(FieldOf&(position, "firstLine") + VAL(MID$(where, i + 1)) - 1)
        position = INSTR(position + 1, symbols, LEFT$(where, i - 1))
    LOOP
    NumbersOf$ = result
END FUNCTION

FUNCTION FieldOf& (position AS LONG, fieldName AS STRING)
    FieldOf& = VAL(MID$(symbols, INSTR(position, symbols, fieldName) + LEN(fieldName) + 2, 10))
END FUNCTION

FUNCTION Describe$ (number AS LONG)
    DIM AS LONG position, first, f, count
    DIM text AS STRING
    IF number <= mainLines THEN
        f = FREEFILE
        OPEN "includes.bas" FOR INPUT AS #f
        FOR count = 1 TO number: LINE INPUT #f, text: NEXT
        CLOSE #f
        IF INSTR(text, "'@") THEN Describe$ = MID$(text, _INSTRREV(text, "'@") + 1) ELSE Describe$ = _TRIM$(text)
        EXIT FUNCTION
    END IF
    position = INSTR(symbols, CHR$(34) + "path")
    DO WHILE position
        first = FieldOf&(position, "firstLine")
        IF number >= first AND number < first + FieldOf&(position, "lineCount") THEN
            text = MID$(symbols, position, INSTR(position, symbols, CHR$(34) + ",") - position)
            text = MID$(text, _INSTRREV(text, "includes_"))
            Describe$ = text + ":" + _TOSTR$(number - first + 1)
            EXIT FUNCTION
        END IF
        position = INSTR(position + 1, symbols, CHR$(34) + "path")
    LOOP
    Describe$ = "unknown line" + STR$(number)
END FUNCTION

SUB Send (message AS STRING)
    DIM packet AS STRING
    packet = MKL$(LEN(message)) + message
    PUT #client, , packet
END SUB

FUNCTION NextStop$
    DIM AS STRING chunk, message, kind
    DIM AS DOUBLE started
    DIM size AS LONG
    started = TIMER(.001)
    DO
        GET #client, , chunk
        buffer = buffer + chunk
        size = -1
        IF LEN(buffer) >= 4 THEN size = CVL(LEFT$(buffer, 4))
        IF size >= 0 AND LEN(buffer) >= size + 4 THEN
            message = MID$(buffer, 5, size)
            buffer = MID$(buffer, size + 5)
            kind = LEFT$(message, INSTR(message + ":", ":") - 1)
            SELECT CASE kind
                CASE "line number": NextStop$ = Describe$(CVL(RIGHT$(message, 4))): EXIT FUNCTION
                CASE "breakpoint", "error": NextStop$ = Describe$(CVL(RIGHT$(message, 4))) + ", " + kind: EXIT FUNCTION
                CASE "quit": NextStop$ = message: EXIT FUNCTION
            END SELECT
        ELSE
            _LIMIT 200
        END IF
    LOOP UNTIL ABS(TIMER(.001) - started) > 10
    NextStop$ = "nothing received"
END FUNCTION

FUNCTION LineOf& (marker AS STRING)
    DIM AS LONG f, count
    DIM text AS STRING
    f = FREEFILE
    OPEN "includes.bas" FOR INPUT AS #f
    DO UNTIL EOF(f)
        LINE INPUT #f, text
        count = count + 1
        IF RIGHT$(text, LEN(marker) + 2) = "'@" + marker THEN LineOf& = count: EXIT DO
    LOOP
    CLOSE #f
END FUNCTION

'$INCLUDE:'includes_subs.bm'
' '@last

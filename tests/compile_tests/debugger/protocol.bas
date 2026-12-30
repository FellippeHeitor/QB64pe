' Tests the $DEBUG protocol without the IDE. The program starts copies of itself
' to be debugged, and plays the part of the IDE over the debugger's TCP connection.
'
' The parent runs detached, as QB64DEBUGPORT isn't set when it starts. Lines are
' found through their '@name markers, so this file can be edited freely.
$CONSOLE:ONLY
$DEBUG

DIM SHARED AS LONG host, client, port, n, lastStop, statement
DIM SHARED AS STRING buffer, text, value, errorText
DIM start AS DOUBLE, doneFile AS STRING
DIM SHARED ranges(2 TO 5, -1 TO 1) AS LONG 'number 12 in the list of global variables, see ArrayBounds$
REDIM SHARED later(1) AS LONG: ERASE later
DIM SHARED changes AS STRING

IF COMMAND$(1) = "debuggee" THEN
    CHDIR _STARTDIR$
    start = TIMER(.001)
    SELECT CASE COMMAND$(2)
        CASE "oneline"
            DO: _LIMIT 1000: LOOP UNTIL ABS(TIMER(.001) - start) > 5 '@oneline
        CASE "detach"
            DO
                n = n + 1
                _LIMIT 1000
            LOOP UNTIL ABS(TIMER(.001) - start) > 1
            OPEN COMMAND$(3) FOR OUTPUT AS #1
            CLOSE #1
        CASE "handled"
            ON ERROR GOTO handler
            ERROR 5
            n = 2 '@afterhandled
        CASE "unhandled"
            host = 1234 'the first global variable, see ReadHost$
            n = Same&(1) + ASC("") '@unhandled
            n = 1 '@afterunhandled
        CASE "runto"
            n = 1
            n = 2 '@ontheway
            n = 3
            n = 4 '@target
        CASE "statements"
            n = 0 '@before
            n = 1: n = 2: IF n = 2 THEN n = 3 '@several
            n = 4 '@after
        CASE "watch"
            n = 1 '@watchstart
            n = 1
            n = 5
            n = 5 '@changed
            n = 6
            n = 7 '@changedagain
        CASE "names"
            n = 0 '@start
            text = "a:b": IF n = 0 THEN n = 1 ELSE n = 2: REM x: y '@if
            here: n = 3: SELECT CASE n: CASE 1: n = 5: CASE ELSE: n = 6: END SELECT: '@case
            n = 7: n = _
                8: n = 9 '@continued
            n = 10
            DO: n = n + 1: LOOP UNTIL n > 11 '@loop
            n = 0
    END SELECT
    SYSTEM
END IF

' Paths are relative to the folder we were started from. The test script gives a
' folder for files.
CHDIR _STARTDIR$
doneFile = COMMAND$(1) + "/" + COMMAND$(2) + "-detached.txt"
IF _FILEEXISTS(doneFile) THEN KILL doneFile

port = 28500
DO
    port = port + 1
    host = _OPENHOST("TCP/IP:" + _TOSTR$(port))
LOOP UNTIL host <> 0 OR port = 28600
IF host = 0 THEN PRINT "No free port": SYSTEM 1
ENVIRON "QB64DEBUGPORT=" + _TOSTR$(port)
ENVIRON "QB64PE_NOPROMPT=y"

PRINT "Pause a loop that fits in one line: ";
Launch "oneline", "", "", "run"
_DELAY .5
Send "break"
PRINT NextStop$(2, "oneline")
Send "free"
CLOSE #client

PRINT "Detach from a running program: ";
Launch "detach", doneFile, "", "run"
_DELAY .3
Send "free"
PRINT NextStop$(.6, "");
start = TIMER(.001)
DO UNTIL _FILEEXISTS(doneFile) OR ABS(TIMER(.001) - start) > 5
    _LIMIT 50
LOOP
IF _FILEEXISTS(doneFile) THEN PRINT ", ran to the end" ELSE PRINT ", did not finish"
CLOSE #client
IF _FILEEXISTS(doneFile) THEN KILL doneFile

PRINT "Error caught by ON ERROR: ";
Launch "handled", "", "afterhandled", "run"
PRINT NextStop$(5, "afterhandled")
Send "run"
PRINT "Then: "; NextStop$(5, "")
CLOSE #client

PRINT "Error that is not caught: ";
Launch "unhandled", "", "", "run"
PRINT NextStop$(5, "unhandled"); ", "; errorText
PRINT "Read a variable after the error: "; ReadHost$
PRINT "Bounds of an array: "; ArrayBounds$(12, 2)
PRINT "Bounds of an erased array: "; ArrayBounds$(13, 1)
PRINT "Set next line after an error: "; Failure$("set next line:" + MKL$(LineOf&("afterunhandled")))
PRINT "Go on after the error: ";
Send "run"
PRINT NextStop$(5, "")
CLOSE #client

PRINT "The IDE is gone while the program is paused: ";
Launch "detach", doneFile, "", "break"
text = NextStop$(5, "")
CLOSE #client
start = TIMER(.001)
DO UNTIL _FILEEXISTS(doneFile) OR ABS(TIMER(.001) - start) > 5
    _LIMIT 50
LOOP
IF _FILEEXISTS(doneFile) THEN PRINT "ran to the end" ELSE PRINT "did not finish"

PRINT "Run to line with a breakpoint on the way: ";
Launch "runto", "", "ontheway", "break"
text = NextStop$(5, "")
Send "run to line:" + MKL$(LineOf&("target"))
PRINT NextStop$(5, "ontheway")

PRINT "Command split across two packets: ";
text = "run to line:" + MKL$(LineOf&("target"))
text = MKL$(LEN(text)) + text
value = LEFT$(text, LEN(text) - 2)
PUT #client, , value
_DELAY .2
value = RIGHT$(text, 2)
PUT #client, , value
PRINT NextStop$(5, "target")
Send "run"
CLOSE #client

PRINT "Step through the statements of a line: ";
Launch "statements", "", "before", "run"
text = NextStop$(5, "before")
FOR n = 1 TO 5
    Send "step"
    IF n > 1 THEN PRINT ", ";
    PRINT NextStop$(5, "");
    IF lastStop = LineOf&("after") THEN EXIT FOR
NEXT
PRINT " after"; n; "steps"
Send "run"
CLOSE #client

PRINT "Step over goes by whole lines: ";
Launch "statements", "", "several", "run"
text = NextStop$(5, "several")
Send "step over"
PRINT NextStop$(5, "after")
Send "run"
CLOSE #client

PRINT "Step past a skipped line: ";
Launch "statements", "", "before", "run"
text = NextStop$(5, "before")
Send "set skip line:" + MKL$(LineOf&("several"))
Send "step"
PRINT NextStop$(5, "after")
Send "run"
CLOSE #client

PRINT "Pause when a value changes: ";
Launch "watch", "", "watchstart", "run"
text = NextStop$(5, "watchstart")
Send "set global watchpoint:" + WatchedN$
Send "step over"
PRINT NextStop$(5, ""); ", then "; NextChange$("changed"); ", then "; NextChange$("changedagain")
Send "clear last watchpoint"
Send "run"
PRINT "Without the watchpoint: "; NextStop$(5, "")
CLOSE #client

PRINT "Requests that can't be done:"
Launch "watch", "", "watchstart", "run"
text = NextStop$(5, "watchstart")
PRINT "  Unknown command: "; Failure$("make coffee")
PRINT "  Element: "; Failure$("get global var:" + Place$(12, MKL$(6) + MKL$(0), 4, "", 0))
PRINT "  Change an element: "; Failure$("set global address:" + Place$(12, MKL$(2) + MKL$(2), 4, "", -1) + MKI$(4) + MKL$(1))
PRINT "  Erased array: "; Failure$("get global var:" + Place$(13, MKL$(0), 4, "", 0))
PRINT "  Another procedure: "; Failure$("get local var:" + Place$(0, "", 4, "SUB_OTHER", 0))
PRINT "  Change it there: "; Failure$("set local address:" + Place$(0, "", 4, "SUB_OTHER", -1) + MKI$(4) + MKL$(1))
PRINT "  Its bounds: "; Failure$("get local bounds:" + MKL$(55) + MKL$(0) + MKL$(1) + "SUB_OTHER")
PRINT "  No size: "; Failure$("get global var:" + Place$(0, "", 0, "", 0))
PRINT "  Cut short: "; Failure$("get global var:" + LEFT$(Place$(0, "", 4, "", 0), 40))
PRINT "  Without anything: "; Failure$("get global var")
PRINT "  Line: "; Failure$("set breakpoint:" + MKL$(1000000))
PRINT "  Watchpoint: "; Failure$("clear last watchpoint")
PRINT "  A good one after them: "; ReadHost$
Send "run"
CLOSE #client

PRINT "Ask a running program: ";
Launch "detach", doneFile, "", "run"
PRINT Failure$("get global var:" + Place$(0, "", 4, "", 0))
Send "free"
CLOSE #client

PRINT "Name each statement:"
Launch "names", "", "start", "run"
text = NextStop$(5, "start")
DO
    Send "step"
    text = NextStop$(5, "")
    IF lastStop > LineOf&("loop") OR LEFT$(text, 11) <> "line number" THEN EXIT DO
    PRINT "  "; StatementText$
LOOP
PRINT "End: "; text
Send "run"
CLOSE #client

CLOSE #host
IF _FILEEXISTS(doneFile) THEN KILL doneFile
SYSTEM

handler:
RESUME NEXT

' Starts a debuggee and does the handshake. breakAt$ is the marker of a line to
' set a breakpoint on, and mode$ is either "run" or "break".
SUB Launch (test$, argument$, breakAt$, mode$)
    DIM cmd AS STRING, started AS DOUBLE

    cmd = CHR$(34) + COMMAND$(0) + CHR$(34) + " debuggee " + test$
    IF LEN(argument$) THEN cmd = cmd + " " + CHR$(34) + argument$ + CHR$(34)
    ' keep what the debuggee prints out of this program's output
    $IF WIN THEN
        cmd = CHR$(34) + cmd + " >nul 2>&1" + CHR$(34)
    $ELSE
        cmd = cmd + " >/dev/null 2>&1"
    $END IF
    SHELL _DONTWAIT cmd

    buffer = ""
    started = TIMER(.001)
    DO
        client = _OPENCONNECTION(host)
        _LIMIT 100
    LOOP UNTIL client <> 0 OR ABS(TIMER(.001) - started) > 20
    IF client = 0 THEN PRINT "The debuggee did not connect": SYSTEM 1

    Send "vwatch:ok"
    Send "line count:" + MKL$(1000)
    IF LEN(breakAt$) THEN
        Send "breakpoint count:" + MKL$(1)
        Send "breakpoint list:" + MKL$(LineOf&(breakAt$))
    END IF
    Send mode$
END SUB

' Being in a function makes its last line the most recent one
FUNCTION Same& (number AS LONG)
    Same& = number
END FUNCTION

' Reads the debuggee's variable "host", number 0 in the list of global variables
FUNCTION ReadHost$
    DIM message AS STRING, started AS DOUBLE
    ' index, is array, line, index in the list, size of array indexes, size of
    ' array elements, element, offset, size, storage slot, scope and type
    Send "get global var:" + MKL$(1) + CHR$(0) + MKL$(0) + MKL$(0) + MKL$(0) + MKL$(0) + MKL$(0) + MKL$(0) + _
        MKL$(4) + MKL$(1) + MKI$(0) + MKI$(4) + "LONG"
    started = TIMER(.001)
    DO
        IF Receive%%(message) THEN
            IF LEFT$(message, 13) = "address read:" THEN ReadHost$ = _TOSTR$(CVL(RIGHT$(message, 4))): EXIT FUNCTION
        ELSE
            _LIMIT 200
        END IF
    LOOP UNTIL ABS(TIMER(.001) - started) > 5
    ReadHost$ = "nothing received"
END FUNCTION

' The variable "n", number 3 in the list of global variables, watched for changes.
' It's as in ReadHost$, with one more number after the size of array elements.
FUNCTION WatchedN$
    WatchedN$ = MKL$(1) + CHR$(0) + MKL$(0) + MKL$(3) + MKL$(0) + MKL$(0) + MKL$(0) + MKL$(0) + MKL$(0) + _
        MKL$(4) + MKL$(1) + MKI$(0) + MKI$(4) + "LONG" + MKI$(7) + "changed"
END FUNCTION

FUNCTION NextChange$ (expected$)
    DIM where AS STRING
    changes = ""
    Send "run"
    where = NextStop$(5, expected$)
    NextChange$ = changes + where
END FUNCTION

' Where a LONG is, for the request number 55. The indexes are the ones of an array's
' element. Changing a variable takes one more number than reading it.
FUNCTION Place$ (slot AS LONG, indexes AS STRING, size AS LONG, scope AS STRING, changing AS LONG)
    DIM extra AS STRING
    IF changing THEN extra = MKL$(0)
    Place$ = MKL$(1) + CHR$(-(LEN(indexes) > 0)) + MKL$(0) + MKL$(slot) + MKL$(LEN(indexes)) + indexes + MKL$(0) + extra + _
        MKL$(0) + MKL$(0) + MKL$(size) + MKL$(55) + MKI$(LEN(scope)) + scope + MKI$(4) + "LONG"
END FUNCTION

' Sends a request and says why it's refused, with its number and command
FUNCTION Failure$ (request$)
    DIM message AS STRING, started AS DOUBLE, i AS LONG
    Send request$
    started = TIMER(.001)
    DO
        IF Receive%%(message) THEN
            IF LEFT$(message, 15) = "request failed:" THEN
                i = INSTR(20, message, CHR$(0))
                Failure$ = _TOSTR$(CVL(MID$(message, 16, 4))) + ", " + MID$(message, 20, i - 20) + ", " + MID$(message, i + 1)
                EXIT FUNCTION
            END IF
        ELSE
            _LIMIT 200
        END IF
    LOOP UNTIL ABS(TIMER(.001) - started) > 5
    Failure$ = "nothing received"
END FUNCTION

FUNCTION ArrayBounds$ (slot AS LONG, dimensions AS LONG)
    DIM message AS STRING, started AS DOUBLE, i AS LONG, result AS STRING
    Send "get global bounds:" + MKL$(77) + MKL$(slot) + MKL$(dimensions)
    started = TIMER(.001)
    DO
        IF Receive%%(message) THEN
            IF LEFT$(message, 17) = "array bounds:" + MKL$(77) THEN
                FOR i = 18 TO LEN(message) STEP 16
                    IF LEN(result) THEN result = result + ", "
                    result = result + _TOSTR$(_CV(_INTEGER64, MID$(message, i, 8))) + " TO " + _TOSTR$(_CV(_INTEGER64, MID$(message, i + 8, 8)))
                NEXT
                IF LEN(result) = 0 THEN result = "none"
                ArrayBounds$ = result
                EXIT FUNCTION
            END IF
        ELSE
            _LIMIT 200
        END IF
    LOOP UNTIL ABS(TIMER(.001) - started) > 5
    ArrayBounds$ = "nothing received"
END FUNCTION

SUB Send (message$)
    DIM packet AS STRING
    packet = MKL$(LEN(message$)) + message$
    PUT #client, , packet
END SUB

' Reads one message, FALSE if there isn't a complete one yet
FUNCTION Receive%% (message AS STRING)
    DIM chunk AS STRING, size AS LONG
    GET #client, , chunk
    buffer = buffer + chunk
    IF LEN(buffer) < 4 THEN EXIT FUNCTION
    size = CVL(LEFT$(buffer, 4))
    IF LEN(buffer) < size + 4 THEN EXIT FUNCTION
    message = MID$(buffer, 5, size)
    buffer = MID$(buffer, size + 5)
    Receive%% = _TRUE
END FUNCTION

' Waits for the debuggee to pause, fail or quit, and says where it was compared
' to the line with the marker expected$
FUNCTION NextStop$ (timeout!, expected$)
    DIM message AS STRING, kind AS STRING, started AS DOUBLE, stoppedAt AS LONG

    started = TIMER(.001)
    DO
        IF Receive%%(message) THEN
            kind = LEFT$(message, INSTR(message + ":", ":") - 1)
            SELECT CASE kind
                CASE "value changed"
                    'watchpoint's number, size of the old value, old value and new value
                    changes = changes + _TOSTR$(CVL(MID$(message, 23, 4))) + " to " + _TOSTR$(CVL(MID$(message, 27, 4))) + " "
                CASE "line number", "breakpoint", "watchpoint", "error"
                    stoppedAt = CVL(RIGHT$(message, 4))
                    lastStop = stoppedAt
                    IF expected$ = "" THEN
                        NextStop$ = kind
                    ELSEIF stoppedAt = LineOf&(expected$) THEN
                        NextStop$ = kind + " at " + expected$
                    ELSE
                        NextStop$ = kind + " at the wrong line," + STR$(stoppedAt)
                    END IF
                    EXIT FUNCTION
                CASE "error text"
                    errorText = MID$(message, INSTR(message, ":") + 1)
                CASE "statement"
                    statement = CVL(RIGHT$(message, 4))
                CASE "quit"
                    NextStop$ = message
                    EXIT FUNCTION
            END SELECT
        ELSE
            IF _CONNECTED(client) = 0 THEN NextStop$ = "disconnected": EXIT FUNCTION
            _LIMIT 200
        END IF
    LOOP UNTIL ABS(TIMER(.001) - started) > timeout!
    NextStop$ = "nothing received"
END FUNCTION

FUNCTION LineOf& (marker$)
    DIM sourceLine AS STRING, count AS LONG, f AS LONG
    f = FREEFILE
    OPEN "protocol.bas" FOR INPUT AS #f
    DO UNTIL EOF(f)
        LINE INPUT #f, sourceLine
        count = count + 1
        IF RIGHT$(sourceLine, LEN(marker$) + 2) = "'@" + marker$ THEN LineOf& = count: EXIT DO
    LOOP
    CLOSE #f
END FUNCTION

' The source of the statement the debuggee is about to run
FUNCTION StatementText$
    DIM AS STRING sourceLine, whole
    DIM AS LONG f, count, firstChar, lastChar
    f = FREEFILE
    OPEN "protocol.bas" FOR INPUT AS #f
    DO
        LINE INPUT #f, sourceLine
        count = count + 1
        IF RIGHT$(sourceLine, 2) = " _" THEN
            whole = whole + LEFT$(sourceLine, LEN(sourceLine) - 1)
        ELSE
            whole = whole + sourceLine
            IF count >= lastStop THEN EXIT DO
            whole = ""
        END IF
    LOOP UNTIL EOF(f)
    CLOSE #f
    FindStatement whole, statement, firstChar, lastChar
    IF firstChar THEN StatementText$ = MID$(whole, firstChar, lastChar - firstChar + 1) ELSE StatementText$ = "not found"
END FUNCTION

'$INCLUDE:'../../../source/utilities/statement_position.bas'

' Tests the -d option: this program is compiled with it (see symbols.flags), and
' prints what the compiler wrote. The lines left out depend on the platform or
' on where this file is.
$CONSOLE:ONLY
$DEBUG

TYPE Point
    x AS INTEGER
    y AS LONG
END TYPE
TYPE Shape
    label AS STRING * 5
    centre AS Point
    corner(1 TO 2, 0 TO 3) AS Point
    weight(3) AS DOUBLE
END TYPE

DIM SHARED total AS LONG, words$(4)
DIM shape AS Shape, shapes(9) AS Shape
DIM a.name AS _UNSIGNED _BIT * 3
CHDIR _STARTDIR$

OPEN "symbols.json" FOR INPUT AS #1
DO UNTIL EOF(1)
    LINE INPUT #1, text$
    IF INSTR(text$, CHR$(34) + "source" + CHR$(34)) THEN _CONTINUE
    IF INSTR(text$, "pointerSize") THEN _CONTINUE
    IF INSTR(text$, "include") THEN _CONTINUE
    IF INSTR(text$, "_MEM") THEN inMem = 1
    IF INSTR(text$, "Point") THEN inMem = 0
    IF inMem = 0 THEN PRINT text$
LOOP
CLOSE #1
KILL "symbols.json"
Measure shape, 2
SYSTEM

SUB Measure (s AS Shape, factor AS SINGLE)
    STATIC count AS LONG
    count = count + 1
    total = s.weight(0) * factor
END SUB

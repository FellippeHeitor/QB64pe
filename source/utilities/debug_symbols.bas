' Writes what a debugger other than the IDE needs to know about a $DEBUG program:
' the lines it can stop at, and where its variables and TYPE members are.
' See the -d command line option.
'
' The file is JSON. All offsets and sizes are in bytes. "slot" and "scope" are
' the values that the "get global var" and "get local var" messages expect.

SUB WriteDebugSymbols (fileName AS STRING)
    DIM AS LONG f, i, udt, member, offset, elementSize
    DIM separator AS STRING, bounds AS STRING

    f = FREEFILE
    OPEN fileName FOR OUTPUT AS #f

    PRINT #f, "{"
    PRINT #f, JsonString$("version") + ": 1,"
    PRINT #f, JsonString$("source") + ": " + JsonString$(sourcefile$) + ","
    PRINT #f, JsonString$("pointerSize") + ": " + _TOSTR$(TARGET_BITS \ 8) + ","

    PRINT #f, JsonString$("lines") + ": [";
    FOR i = 1 TO LEN(vWatchUsedLabels)
        IF ASC(vWatchUsedLabels, i) = 1 THEN
            PRINT #f, separator + _TOSTR$(i);
            separator = ","
        END IF
    NEXT
    PRINT #f, "],"

    'files that are included, whose lines are numbered after those of the main one.
    'A file included more than once has an entry for each time.
    PRINT #f, JsonString$("files") + ": [";
    separator = CHR$(10)
    FOR i = 1 TO debugFileCount
        PRINT #f, separator + "{" + JsonField$("path", JsonString$(debugFiles(i).path));
        PRINT #f, "," + JsonField$("firstLine", _TOSTR$(debugFiles(i).firstLine));
        PRINT #f, "," + JsonField$("lineCount", _TOSTR$(debugFiles(i).lineCount));
        PRINT #f, "," + JsonField$("includedAt", _TOSTR$(debugFiles(i).includedAt)) + "}";
        separator = "," + CHR$(10)
    NEXT
    PRINT #f, "],"

    PRINT #f, JsonString$("types") + ": [";
    separator = CHR$(10)
    FOR udt = 1 TO lasttype
        PRINT #f, separator + "{" + JsonField$("name", JsonString$(RTRIM$(udtxcname(udt))));
        PRINT #f, "," + JsonField$("size", _TOSTR$(DebugTypeSize&(udt))) + "," + JsonString$("members") + ":[";
        separator = CHR$(10) + "  "
        offset = 0
        member = udtxnext(udt)
        DO WHILE member
            'the same rules as udtreference$
            IF GetUDTCanonMode&(udt) THEN offset = UDTDynMemberOffset&(member)
            PRINT #f, separator + "{" + JsonField$("name", JsonString$(RTRIM$(udtecname(member))));
            PRINT #f, "," + JsonField$("type", JsonString$(DebugMemberType$(member)));
            PRINT #f, "," + JsonField$("offset", _TOSTR$(offset \ 8));
            IF udtetype(member) AND ISUDT THEN
                PRINT #f, "," + JsonField$("udt", _TOSTR$((udtetype(member) AND UDTMASK) - 1));
            END IF
            IF udtearrayelements(member) THEN
                'pairs of lower bound and number of elements, as in "1,10;0,5"
                bounds = "[[" + StrReplace$(udtearraydesc(member), ";", "],[") + "]]"
                PRINT #f, "," + JsonField$("bounds", bounds);
                IF UDTMemberDynDesc%(member) THEN
                    PRINT #f, "," + JsonField$("dynamic", "true");
                ELSE
                    IF udtetype(member) AND ISUDT THEN
                        elementSize = DebugTypeSize&(udtetype(member) AND UDTMASK)
                    ELSE
                        elementSize = (udtesize(member) \ 8) \ udtearrayelements(member)
                    END IF
                    PRINT #f, "," + JsonField$("elementSize", _TOSTR$(elementSize));
                END IF
            END IF
            PRINT #f, "}";
            separator = "," + CHR$(10) + "  "
            offset = offset + udtesize(member)
            member = udtenext(member)
        LOOP
        PRINT #f, "]}";
        separator = "," + CHR$(10)
    NEXT
    PRINT #f, "],"

    PRINT #f, JsonString$("variables") + ": [";
    separator = CHR$(10)
    FOR i = 1 TO totalVariablesCreated
        PRINT #f, separator + "{" + JsonField$("name", JsonString$(usedVariableList(i).name));
        PRINT #f, "," + JsonField$("type", JsonString$(usedVariableList(i).varType));
        PRINT #f, "," + JsonField$("scope", JsonString$(usedVariableList(i).subfunc));
        PRINT #f, "," + JsonField$("slot", _TOSTR$(usedVariableList(i).localIndex));
        PRINT #f, "," + JsonField$("line", _TOSTR$(usedVariableList(i).linenumber));
        IF ids(usedVariableList(i).id).share THEN PRINT #f, "," + JsonField$("shared", "true");
        udt = DebugVariableType&(usedVariableList(i).id)
        IF udt THEN PRINT #f, "," + JsonField$("udt", _TOSTR$(udt - 1));
        IF ids(usedVariableList(i).id).arraytype THEN
            'not known (-1) for an array parameter that is never indexed
            PRINT #f, "," + JsonField$("dimensions", _TOSTR$(ids(usedVariableList(i).id).arrayelements));
        END IF
        IF usedVariableList(i).includedLine THEN
            PRINT #f, "," + JsonField$("include", JsonString$(usedVariableList(i).includedFile));
        END IF
        PRINT #f, "}";
        separator = "," + CHR$(10)
    NEXT
    PRINT #f, "]"
    PRINT #f, "}"
    CLOSE #f
END SUB

' Size of a whole TYPE in bytes
FUNCTION DebugTypeSize& (udt AS LONG)
    IF GetUDTCanonMode&(udt) THEN
        DebugTypeSize& = UDTDynLayoutSize&(udt) \ 8
    ELSE
        DebugTypeSize& = udtxsize(udt) \ 8
    END IF
END FUNCTION

' Number of the TYPE a variable or array is made of, 0 if it isn't one
FUNCTION DebugVariableType& (variable AS LONG)
    DIM typ AS LONG
    typ = ids(variable).t
    IF typ = 0 THEN typ = ids(variable).arraytype
    IF typ AND ISUDT THEN DebugVariableType& = typ AND UDTMASK
END FUNCTION

FUNCTION DebugMemberType$ (member AS LONG)
    DIM AS LONG savedType, savedSize
    savedType = id.t: savedSize = id.tsize
    id.t = udtetype(member)
    id.tsize = udtetypesize(member)
    DebugMemberType$ = id2fulltypename$
    id.t = savedType: id.tsize = savedSize
END FUNCTION

FUNCTION JsonField$ (fieldName AS STRING, value AS STRING)
    JsonField$ = JsonString$(fieldName) + ":" + value
END FUNCTION

FUNCTION JsonString$ (text AS STRING)
    DIM i AS LONG, char AS STRING, result AS STRING, source AS STRING
    source = StrReplace$(text, fix046$, ".") 'how the compiler keeps names with periods
    FOR i = 1 TO LEN(source)
        char = MID$(source, i, 1)
        SELECT CASE ASC(char)
            CASE 34, 92: result = result + "\" + char
            CASE IS < 32: result = result + "\u00" + RIGHT$("0" + HEX$(ASC(char)), 2)
            CASE ELSE: result = result + char
        END SELECT
    NEXT
    JsonString$ = CHR$(34) + result + CHR$(34)
END FUNCTION

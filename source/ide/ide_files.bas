' The files that can be edited: the program, and the $INCLUDE files opened from it.
'
' Only one is on screen, and the usual variables (idet$, iden, idecx, IdeBreakpoints
' and so on) always belong to that one, so most of the IDE doesn't need to know
' about the others. Those are kept in ideFiles(). Number 0 is the program.
'
' ideprogname$ and idepath$ are always the program's. It's what gets compiled, no
' matter which file is on screen, and the compiler reads the $INCLUDE files that are
' open from here, so that it sees changes that aren't saved yet.

' The number of an open $INCLUDE file, or 0 if it isn't open
FUNCTION IdeFileNumber& (path AS STRING)
    DIM AS LONG i
    DIM AS STRING wanted, candidate

    IF ideFileCount = 0 OR LEN(path) = 0 THEN EXIT FUNCTION
    wanted = _FULLPATH$(path)
    IF os$ = "WIN" OR MacOSX = 1 THEN wanted = LCASE$(wanted)
    FOR i = 1 TO ideFileCount
        candidate = ideFiles(i).path
        IF os$ = "WIN" OR MacOSX = 1 THEN candidate = LCASE$(candidate)
        IF candidate = wanted THEN IdeFileNumber& = i: EXIT FUNCTION
    NEXT
END FUNCTION

' What the compiler should read for an $INCLUDE file
FUNCTION IdeIncludeText$ (path AS STRING)
    DIM AS LONG number
    number = IdeFileNumber&(path)
    IF number THEN
        IdeIncludeText$ = IdePlainText$(number)
    ELSE
        IdeIncludeText$ = _READFILE$(path)
    END IF
END FUNCTION

' The text of an open file as it would be saved, except for the line endings
FUNCTION IdePlainText$ (number AS LONG)
    DIM AS LONG position, size, outPosition
    DIM AS STRING text, result

    IF number = ideCurrentFile THEN text = idet$ ELSE text = ideFiles(number).text
    result = SPACE$(LEN(text))
    position = 1: outPosition = 1
    DO WHILE position < LEN(text)
        size = CVL(MID$(text, position, 4))
        MID$(result, outPosition, size + 1) = MID$(text, position + 4, size) + CHR$(10)
        outPosition = outPosition + size + 1
        position = position + size + 8
    LOOP
    IdePlainText$ = LEFT$(result, outPosition - 1)
END FUNCTION

' Turns a file's contents into the format of idet$
SUB IdeSplitLines (contents AS STRING, text AS STRING, lineCount AS LONG)
    DIM AS LONG position, lineEnd, tabAt, outPosition
    DIM AS STRING a

    lineCount = 0
    text = SPACE$(LEN(contents) * 2 + 1000)
    position = 1: outPosition = 1
    DO WHILE position <= LEN(contents)
        lineEnd = INSTR(position, contents, CHR$(10))
        IF lineEnd = 0 THEN lineEnd = LEN(contents) + 1
        a = MID$(contents, position, lineEnd - position)
        position = lineEnd + 1
        IF RIGHT$(a, 1) = CHR$(13) THEN a = LEFT$(a, LEN(a) - 1)
        tabAt = INSTR(a, CHR$(9))
        DO WHILE tabAt
            a = LEFT$(a, tabAt - 1) + SPACE$(4 - (tabAt - 1) MOD 4) + MID$(a, tabAt + 1)
            tabAt = INSTR(tabAt, a, CHR$(9))
        LOOP
        IF outPosition + LEN(a) + 8 > LEN(text) THEN text = text + SPACE$(LEN(text) + LEN(a))
        MID$(text, outPosition) = MKL$(LEN(a)) + a + MKL$(LEN(a))
        outPosition = outPosition + LEN(a) + 8
        lineCount = lineCount + 1
    LOOP
    text = LEFT$(text, outPosition - 1)
    IF lineCount = 0 THEN text = MKL$(0) + MKL$(0): lineCount = 1
END SUB

' Puts away the file on screen
SUB IdeStoreFile
    DIM AS LONG i, n
    DIM AS STRING packed

    'the line being edited is only formatted once the cursor leaves it, as it does now
    IF idecurrentlinelayouti THEN
        idesetline idecurrentlinelayouti, idecurrentlinelayout$
        idecurrentlinelayouti = 0
    END IF

    n = ideCurrentFile
    ideFiles(n).text = idet$
    ideFiles(n).lineCount = iden
    ideFiles(n).currentLine = idel
    ideFiles(n).currentOffset = ideli
    ideFiles(n).cursorX = idecx: ideFiles(n).cursorY = idecy
    ideFiles(n).scrollX = idesx: ideFiles(n).scrollY = idesy
    ideFiles(n).selecting = ideselect
    ideFiles(n).selectX = ideselectx1: ideFiles(n).selectY = ideselecty1
    ideFiles(n).unsaved = ideunsaved
    ideFiles(n).undoFile = UndoFile$
    ideFiles(n).undoPosition = ideundopos
    ideFiles(n).undoBase = ideundobase

    packed = ""
    FOR i = 1 TO IdeBmkN: packed = packed + MKL$(IdeBmk(i).y) + MKL$(IdeBmk(i).x): NEXT
    ideFiles(n).bookmarks = packed
    ideFiles(n).breakpoints = IdeMarkedLines$(IdeBreakpoints())
    ideFiles(n).skipLines = IdeMarkedLines$(IdeSkipLines())
END SUB

' Puts a file on screen, as it was left
SUB IdeShowFile (number AS LONG)
    DIM AS LONG i, n
    DIM AS STRING packed

    IF number = ideCurrentFile THEN EXIT SUB
    'a change that wasn't dealt with yet belongs to the file being left
    IF idechangemade THEN ideunsaved = _IIF(ideunsaved = -1, 0, 1)
    IdeStoreFile
    ideCurrentFile = number

    n = number
    idet$ = ideFiles(n).text
    iden = ideFiles(n).lineCount
    idel = ideFiles(n).currentLine
    ideli = ideFiles(n).currentOffset
    idecx = ideFiles(n).cursorX: idecy = ideFiles(n).cursorY
    idesx = ideFiles(n).scrollX: idesy = ideFiles(n).scrollY
    ideselect = ideFiles(n).selecting
    ideselectx1 = ideFiles(n).selectX: ideselecty1 = ideFiles(n).selectY
    ideunsaved = ideFiles(n).unsaved
    UndoFile$ = ideFiles(n).undoFile
    ideundopos = ideFiles(n).undoPosition
    ideundobase = ideFiles(n).undoBase

    packed = ideFiles(n).bookmarks
    IdeBmkN = LEN(packed) \ 8
    REDIM IdeBmk(IdeBmkN + 1) AS IdeBmkType
    FOR i = 1 TO IdeBmkN
        IdeBmk(i).y = CVL(MID$(packed, i * 8 - 7, 4))
        IdeBmk(i).x = CVL(MID$(packed, i * 8 - 3, 4))
    NEXT
    REDIM IdeBreakpoints(iden) AS _BYTE
    REDIM IdeSkipLines(iden) AS _BYTE
    IdeMarkLines IdeBreakpoints(), ideFiles(n).breakpoints
    IdeMarkLines IdeSkipLines(), ideFiles(n).skipLines

    IF idechangemade THEN IdeRecheck

    idefocusline = 0
    IF IdeDebugMode <> 0 AND number = debugFileNumber THEN debugnextline = debugFileLine ELSE debugnextline = 0
END SUB

' The lines that have a breakpoint, or are skipped, as MKL$
FUNCTION IdeMarkedLines$ (marks() AS _BYTE)
    DIM AS LONG i
    DIM AS STRING result
    FOR i = 1 TO UBOUND(marks)
        IF marks(i) THEN result = result + MKL$(i)
    NEXT
    IdeMarkedLines$ = result
END FUNCTION

SUB IdeMarkLines (marks() AS _BYTE, packed AS STRING)
    DIM AS LONG i, y
    FOR i = 1 TO LEN(packed) STEP 4
        y = CVL(MID$(packed, i, 4))
        IF y <= UBOUND(marks) THEN marks(y) = -1
    NEXT
END SUB

' Puts an $INCLUDE file on screen, loading it the first time. If y is over 0, the
' cursor goes to that line. FALSE if the file can't be opened.
FUNCTION IdeOpenInclude%% (path AS STRING, y AS LONG)
    DIM AS LONG number, lineCount
    DIM AS STRING contents, text, folder, fileName

    number = IdeFileNumber&(path)
    IF number = 0 THEN
        IF _FILEEXISTS(path) = 0 THEN EXIT FUNCTION
        fileName = _FULLPATH$(path)
        folder = ideztakepath$(fileName)
        IF BinaryFormatCheck%(folder, idepathsep$, fileName) > 0 THEN EXIT FUNCTION
        contents = _READFILE$(path)

        number = ideFileCount + 1
        IF number > UBOUND(ideFiles) THEN REDIM _PRESERVE ideFiles(0 TO number + 20) AS ideFileType
        IdeSplitLines contents, text, lineCount
        ideFiles(number).path = _FULLPATH$(path)
        ideFiles(number).text = text
        ideFiles(number).lineCount = lineCount
        ideFiles(number).currentLine = 1
        ideFiles(number).currentOffset = 1
        ideFiles(number).cursorX = 1: ideFiles(number).cursorY = 1
        ideFiles(number).scrollX = 1: ideFiles(number).scrollY = 1
        ideFiles(number).selecting = 0
        ideFiles(number).unsaved = 0
        ideFiles(number).undoFile = IdeIncludeUndoFile$(number)
        ideFiles(number).undoPosition = 0
        ideFiles(number).undoBase = 0
        ideFiles(number).bookmarks = ""
        ideFiles(number).breakpoints = ""
        ideFiles(number).skipLines = ""
        ideFiles(number).diskHash = _MD5$(contents)
        ideFiles(number).openedFrom = ideCurrentFile
        ideFileCount = number
        IdeWriteFileList

        IdeShowFile number
        IdeImportBookmarks ideFiles(number).path
        IdeStartUndo
        startPausedPending = 0
        IF IdeDebugMode = 0 THEN IdeRecheck 'which also formats it
    ELSE
        IF IdeDebugMode = 0 THEN IdeRefreshFile number, _TRUE
        IdeShowFile number
    END IF

    IF y > 0 THEN
        idecy = y
        IF idecy > iden THEN idecy = iden
        idecx = 1: idesx = 1
        ideselect = 0
        idecentercurrentline
    END IF
    IdeOpenInclude%% = _TRUE
END FUNCTION

' Where the path of an $INCLUDE in the file on screen starts from
FUNCTION IdeCurrentFolder$
    DIM AS STRING path
    IF ideCurrentFile = 0 THEN
        IdeCurrentFolder$ = idepath$ + idepathsep$
    ELSE
        path = ideFiles(ideCurrentFile).path
        IdeCurrentFolder$ = getfilepath$(path)
    END IF
END FUNCTION

' The file that line y of the one on screen includes, or an empty string
FUNCTION IdeIncludeOnLine$ (y AS LONG)
    DIM AS LONG found, first, last
    DIM AS STRING a, path

    IF y > iden THEN EXIT FUNCTION
    a = idegetline$(y)
    found = _INSTRREV(UCASE$(a), "$INCLUDE")
    IF found = 0 THEN EXIT FUNCTION
    first = INSTR(found + 8, a, "'")
    IF first = 0 THEN EXIT FUNCTION
    last = INSTR(first + 1, a, "'")
    IF last = 0 THEN EXIT FUNCTION
    path = MID$(a, first + 1, last - first - 1)
    IF LEN(path) = 0 THEN EXIT FUNCTION
    IF _FILEEXISTS(IdeCurrentFolder$ + path) THEN
        IdeIncludeOnLine$ = IdeCurrentFolder$ + path
    ELSEIF _FILEEXISTS(path) THEN
        IdeIncludeOnLine$ = path
    END IF
END FUNCTION

' Checks the program again, though the file on screen didn't change
SUB IdeRecheck
    IF ideunsaved = 0 THEN ideunsaved = -1
    idechangemade = 1
    idenoundo = 1
END SUB

' Begins the undo history of the file on screen with its current state, in the format
' that ide2 uses
SUB IdeStartUndo
    DIM AS LONG i, size
    DIM AS STRING state, packedText

    state = MKL$(idesx) + MKL$(idesy) + MKL$(idecx) + MKL$(idecy)
    state = state + MKL$(ideselect) + MKL$(ideselectx1) + MKL$(ideselecty1)
    state = state + MKL$(iden) + MKL$(idel) + MKL$(ideli) + MKL$(IdeBmkN)
    FOR i = 1 TO IdeBmkN: state = state + MKL$(IdeBmk(i).y) + MKL$(IdeBmk(i).x): NEXT
    packedText = _DEFLATE$(idet$)
    state = state + MKL$(LEN(packedText)) + MKL$(LEN(idet$)) + packedText
    size = LEN(state)
    _WRITEFILE UndoFile$, MKL$(13) + MKL$(13) + MKL$(0) + MKL$(size) + state + MKL$(size)
    ideundopos = 13
    ideundobase = 13
END SUB

' $DEBUG belongs in the program, even if a breakpoint is being set in another file
SUB IdeAddDebugCommand
    DIM AS LONG number
    number = ideCurrentFile
    IdeShowFile 0
    ideselect = 0
    ideinsline 1, SCase$("$Debug")
    idecy = idecy + 1
    IF number THEN
        ideunsaved = 1
        IdeShowFile number
        IdeRecheck
    ELSE
        idechangemade = 1
    END IF
END SUB

' The back button, and Ctrl+F2
SUB IdeNavigateBack
    ideselect = 0
    IdeShowFile QuickNavHistory(QuickNavTotal).ideFile
    idecy = QuickNavHistory(QuickNavTotal).idecy
    idecx = QuickNavHistory(QuickNavTotal).idecx
    idesy = QuickNavHistory(QuickNavTotal).idesy
    idesx = QuickNavHistory(QuickNavTotal).idesx
    QuickNavTotal = QuickNavTotal - 1
END SUB

' The backup size was reduced, which starts the undo history again
SUB IdeResetUndo
    DIM AS LONG number
    _WRITEFILE UndoFile$, ""
    ideundobase = 0: ideundopos = 0
    FOR number = 0 TO ideFileCount
        IF number <> ideCurrentFile THEN
            _WRITEFILE ideFiles(number).undoFile, ""
            ideFiles(number).undoBase = 0: ideFiles(number).undoPosition = 0
        END IF
    NEXT
END SUB

' Ctrl+E: opens the file included by the current line. On any other line, goes back
' to the file that this one was opened from.
SUB IdeFollowInclude
    DIM AS LONG y
    DIM AS STRING path
    DIM AS _BYTE done

    path = IdeIncludeOnLine$(idecy)
    IF LEN(path) THEN
        AddQuickNavHistory
        'if that's where the error is, go there
        IF idefocusline = idecy AND LEN(ideErrorFile$) THEN
            IF LCASE$(_FULLPATH$(ideErrorFile$)) = LCASE$(_FULLPATH$(path)) THEN y = ideErrorFileLine
        END IF
        done = IdeOpenInclude%%(path, y)
    ELSEIF ideCurrentFile THEN
        AddQuickNavHistory
        IdeShowFile ideFiles(ideCurrentFile).openedFrom
    END IF
END SUB

' Goes to the line with the compiler's error, in whichever file it is
SUB IdeGoToError
    DIM AS _BYTE done
    AddQuickNavHistory
    IF LEN(ideErrorFile$) THEN
        done = IdeOpenInclude%%(ideErrorFile$, ideErrorFileLine)
    ELSE
        IdeShowFile 0
        idecx = 1
        idecy = ideErrorMainLine
        ideselect = 0
    END IF
END SUB

' How a file is called on screen
FUNCTION IdeFileName$ (number AS LONG)
    IF number = 0 THEN
        IF LEN(ideprogname$) THEN IdeFileName$ = ideprogname$ ELSE IdeFileName$ = "Untitled" + tempfolderindexstr$
        EXIT FUNCTION
    END IF
    IdeFileName$ = IdeShortName$(ideFiles(number).path)
END FUNCTION

FUNCTION IdeShortName$ (path AS STRING)
    DIM AS STRING folder
    folder = _FULLPATH$(idepath$)
    IF RIGHT$(folder, 1) <> idepathsep$ THEN folder = folder + idepathsep$
    IF LCASE$(LEFT$(path, LEN(folder))) = LCASE$(folder) THEN
        IdeShortName$ = MID$(path, LEN(folder) + 1)
    ELSE
        IdeShortName$ = MID$(path, _INSTRREV(path, idepathsep$) + 1)
    END IF
END FUNCTION

' Lists the open files at the end of the View menu
SUB IdeListFiles
    DIM AS LONG i, number
    DIM AS STRING item

    IF ViewMenuFirstFile = 0 THEN EXIT SUB
    i = ViewMenuFirstFile
    IF ideFileCount THEN
        menu$(ViewMenuID, i - 1) = "-"
        FOR number = 0 TO ideFileCount
            IF i > UBOUND(menu$, 2) THEN EXIT FOR
            item = IdeFileName$(number)
            IF number = ideCurrentFile THEN item = CHR$(7) + item
            menu$(ViewMenuID, i) = item
            menuDesc$(ViewMenuID, i) = "Shows this file, which is part of the program"
            i = i + 1
        NEXT
        menusize(ViewMenuID) = i - 1
    ELSE
        menusize(ViewMenuID) = i - 2
    END IF
END SUB

' Before the program is closed: offers to save the $INCLUDE files that were changed,
' and leaves the program on screen. FALSE if the user cancels.
FUNCTION IdeSaveIncludes%%
    DIM AS LONG number, answer

    FOR number = 1 TO ideFileCount
        IdeShowFile number
        IF ideunsaved > 0 THEN
            ideshowtext
            UpdateTitleOfMainWindow
            PCOPY 3, 0
            answer = idemessagebox("", IdeFileName$(number) + " is not saved. Save it now?", "#Yes;#No;#Cancel")
            PCOPY 3, 0: SCREEN , , 3, 0
            IF answer = 0 OR answer = 3 THEN EXIT FUNCTION
            IF answer = 1 THEN idesave ideFiles(number).path
            IF ideerror > 1 THEN EXIT FUNCTION
        END IF
    NEXT
    IdeShowFile 0
    IdeSaveIncludes%% = _TRUE
END FUNCTION

' Forgets the $INCLUDE files, once the program they belong to is closed
SUB IdeDropIncludes
    DIM AS LONG number
    IdeShowFile 0
    FOR number = 1 TO ideFileCount
        IF _FILEEXISTS(ideFiles(number).undoFile) THEN KILL ideFiles(number).undoFile
    NEXT
    ideFileCount = 0
    QuickNavTotal = 0
    IdeWriteFileList
END SUB

' Another program may have changed an open $INCLUDE file. If it also has changes that
' aren't saved, only asks what to do if mayAsk is set, as it isn't while typing.
SUB IdeRefreshFile (number AS LONG, mayAsk AS _BYTE)
    DIM AS LONG lineCount, answer
    DIM AS _BYTE changed
    DIM AS STRING contents, hash, text

    IF _FILEEXISTS(ideFiles(number).path) = 0 THEN EXIT SUB
    contents = _READFILE$(ideFiles(number).path)
    hash = _MD5$(contents)
    IF hash = ideFiles(number).diskHash THEN EXIT SUB
    IF number = ideCurrentFile THEN changed = ideunsaved > 0 ELSE changed = ideFiles(number).unsaved > 0
    IF changed AND NOT mayAsk THEN EXIT SUB
    ideFiles(number).diskHash = hash 'so as to ask only once
    IF changed THEN
        answer = idemessagebox("File changed", IdeFileName$(number) + " was changed by another program.\nLoad it, and lose the changes that aren't saved?", "#Keep mine;#Load it")
        PCOPY 3, 0: SCREEN , , 3, 0
        IF answer <> 2 THEN EXIT SUB
    END IF

    IdeSplitLines contents, text, lineCount
    IF number = ideCurrentFile THEN
        idet$ = text: iden = lineCount: idel = 1: ideli = 1
        IF idecy > iden THEN idecy = iden
        IF idesy > iden THEN idesy = iden
        ideselect = 0
        ideunsaved = 0
        idecurrentlinelayouti = 0
        REDIM _PRESERVE IdeBreakpoints(iden) AS _BYTE
        REDIM _PRESERVE IdeSkipLines(iden) AS _BYTE
    ELSE
        ideFiles(number).text = text
        ideFiles(number).lineCount = lineCount
        ideFiles(number).currentLine = 1
        ideFiles(number).currentOffset = 1
        IF ideFiles(number).cursorY > lineCount THEN ideFiles(number).cursorY = lineCount
        IF ideFiles(number).scrollY > lineCount THEN ideFiles(number).scrollY = lineCount
        ideFiles(number).selecting = 0
        ideFiles(number).unsaved = 0
    END IF
END SUB

SUB IdeRefreshFiles (mayAsk AS _BYTE)
    DIM AS LONG number
    FOR number = 1 TO ideFileCount
        IdeRefreshFile number, mayAsk
    NEXT
END SUB

' ---- the program, which may not be on screen

FUNCTION IdeMainLines&
    IF ideCurrentFile = 0 THEN IdeMainLines& = iden ELSE IdeMainLines& = ideFiles(0).lineCount
END FUNCTION

FUNCTION IdeMainLine$ (y AS LONG)
    DIM AS LONG size
    IF ideCurrentFile = 0 THEN
        IdeMainLine$ = idegetline$(y)
    ELSE
        IdeSeekMainLine y
        size = CVL(MID$(ideFiles(0).text, ideFiles(0).currentOffset, 4))
        IdeMainLine$ = MID$(ideFiles(0).text, ideFiles(0).currentOffset + 4, size)
    END IF
END FUNCTION

SUB IdeSetMainLine (y AS LONG, a AS STRING)
    DIM AS LONG offset, size
    IF ideCurrentFile = 0 THEN
        idesetline y, a
    ELSE
        IdeSeekMainLine y
        a = RTRIM$(a)
        offset = ideFiles(0).currentOffset
        size = CVL(MID$(ideFiles(0).text, offset, 4))
        ideFiles(0).text = LEFT$(ideFiles(0).text, offset - 1) + MKL$(LEN(a)) + a + MKL$(LEN(a)) + MID$(ideFiles(0).text, offset + size + 8)
    END IF
END SUB

' The same as idegotoline, for when the program isn't on screen
SUB IdeSeekMainLine (y AS LONG)
    DO WHILE ideFiles(0).currentLine > y AND ideFiles(0).currentLine > 1
        ideFiles(0).currentOffset = ideFiles(0).currentOffset - CVL(MID$(ideFiles(0).text, ideFiles(0).currentOffset - 4, 4)) - 8
        ideFiles(0).currentLine = ideFiles(0).currentLine - 1
    LOOP
    DO WHILE ideFiles(0).currentLine < y AND ideFiles(0).currentLine < ideFiles(0).lineCount
        ideFiles(0).currentOffset = ideFiles(0).currentOffset + CVL(MID$(ideFiles(0).text, ideFiles(0).currentOffset, 4)) + 8
        ideFiles(0).currentLine = ideFiles(0).currentLine + 1
    LOOP
END SUB

' Called by the compiler after each line of the $INCLUDE file on screen, with layout$
' ready, to format it like the lines of the program
SUB IdeFormatIncludeLine (y AS LONG)
    DIM AS STRING original, formatted
    IF y > iden THEN EXIT SUB
    original = idegetline$(y)
    formatted = apply_layout_indent$(original)
    IF LEN(formatted) = 0 OR formatted = original THEN EXIT SUB
    IF y = idecy THEN
        idecurrentlinelayout$ = formatted 'see where the IDE uses it
        idecurrentlinelayouti = y
    ELSE
        idesetline y, formatted
    END IF
END SUB

' ---- debugging. See DebugLine& about how lines are numbered: each time that a file is
' included, its lines get other numbers, which are in debugFiles().

FUNCTION IdeDebugLineCount&
    IF debugFileCount THEN
        IdeDebugLineCount& = debugFiles(debugFileCount).firstLine + debugFiles(debugFileCount).lineCount - 1
    ELSE
        IdeDebugLineCount& = IdeMainLines&
    END IF
END FUNCTION

' The entry of debugFiles() that has a line, or 0 if it's in the program itself
FUNCTION IdeFindDebugFile& (number AS LONG)
    DIM AS LONG i
    FOR i = 1 TO debugFileCount
        IF number >= debugFiles(i).firstLine AND number < debugFiles(i).firstLine + debugFiles(i).lineCount THEN
            IdeFindDebugFile& = i
            EXIT FUNCTION
        END IF
    NEXT
END FUNCTION

' All the numbers of a line of the file on screen, as MKL$. None if it isn't a part of
' the program that can be debugged.
FUNCTION IdeDebugNumbers$ (y AS LONG)
    DIM AS LONG i
    DIM AS STRING result
    IF ideCurrentFile = 0 THEN IdeDebugNumbers$ = MKL$(y): EXIT FUNCTION
    FOR i = 1 TO debugFileCount
        IF y <= debugFiles(i).lineCount _ANDALSO IdeFileNumber&(debugFiles(i).path) = ideCurrentFile THEN
            result = result + MKL$(debugFiles(i).firstLine + y - 1)
        END IF
    NEXT
    IdeDebugNumbers$ = result
END FUNCTION

' Only one of them: in the place where the program is paused, if that's in this file
FUNCTION IdeDebugNumber& (y AS LONG)
    DIM AS LONG i, number
    DIM AS STRING numbers
    numbers = IdeDebugNumbers$(y)
    IF LEN(numbers) = 0 THEN EXIT FUNCTION
    IdeDebugNumber& = CVL(LEFT$(numbers, 4))
    FOR i = 1 TO LEN(numbers) STEP 4
        number = CVL(MID$(numbers, i, 4))
        IF IdeFindDebugFile&(number) = IdeFindDebugFile&(debugNumber) THEN IdeDebugNumber& = number: EXIT FUNCTION
    NEXT
END FUNCTION

' Shows the file that has a line, and returns the line in that file
FUNCTION IdeGoToDebugLine& (number AS LONG)
    DIM AS LONG i, y
    i = IdeFindDebugFile&(number)
    IF i THEN
        IF IdeOpenInclude%%(debugFiles(i).path, 0) THEN
            y = number - debugFiles(i).firstLine + 1
        ELSE
            i = IdeFindDebugFile&(debugFiles(i).includedAt)
            IF i = 0 THEN IdeShowFile 0
            y = 1
        END IF
    ELSE
        IdeShowFile 0
        y = number
    END IF
    IF y > iden THEN y = iden
    IF y < 1 THEN y = 1
    IdeGoToDebugLine& = y
END FUNCTION

' The same, for the line where the program is paused
FUNCTION IdeShowDebugLine& (number AS LONG)
    debugNumber = number
    debugFileLine = IdeGoToDebugLine&(number)
    debugFileNumber = ideCurrentFile
    IdeShowDebugLine& = debugFileLine
END FUNCTION

' To complete "line 5"
FUNCTION IdeOfFile$
    IF ideCurrentFile THEN IdeOfFile$ = " of " + IdeFileName$(ideCurrentFile)
END FUNCTION

' The lines of the whole program that have a breakpoint or are skipped, as MKL$
FUNCTION IdeAllMarks$ (skipped AS _BYTE)
    DIM AS LONG i, j, y, number, firstLine, lineCount
    DIM AS STRING marks, result

    FOR i = 0 TO debugFileCount
        IF i = 0 THEN
            number = 0: firstLine = 1: lineCount = IdeMainLines&
        ELSE
            number = IdeFileNumber&(debugFiles(i).path)
            firstLine = debugFiles(i).firstLine: lineCount = debugFiles(i).lineCount
        END IF
        IF i > 0 AND number = 0 THEN
            marks = IdeSavedMarks$(debugFiles(i).path, skipped)
        ELSEIF number = ideCurrentFile THEN
            IF skipped THEN marks = IdeMarkedLines$(IdeSkipLines()) ELSE marks = IdeMarkedLines$(IdeBreakpoints())
        ELSE
            IF skipped THEN marks = ideFiles(number).skipLines ELSE marks = ideFiles(number).breakpoints
        END IF
        FOR j = 1 TO LEN(marks) STEP 4
            y = CVL(MID$(marks, j, 4))
            IF y <= lineCount THEN result = result + MKL$(firstLine + y - 1)
        NEXT
    NEXT
    IdeAllMarks$ = result
END FUNCTION

' The ones of an $INCLUDE file that isn't open, see IdeSaveBookmarks
FUNCTION IdeSavedMarks$ (path AS STRING, skipped AS _BYTE)
    DIM AS LONG i, y
    DIM AS STRING result, item
    IF skipped THEN item = "skip" ELSE item = "breakpoint"
    FOR i = 1 TO VAL(ReadSetting$(DebugFile$, path, "total " + item + "s"))
        y = VAL(ReadSetting$(DebugFile$, path, item + STR$(i)))
        IF y > 0 THEN result = result + MKL$(y)
    NEXT
    IdeSavedMarks$ = result
END FUNCTION

' Removes all breakpoints, or unskips all lines, in every file
SUB IdeClearMarks (skipped AS _BYTE)
    DIM AS LONG i
    IF skipped THEN REDIM IdeSkipLines(iden) AS _BYTE ELSE REDIM IdeBreakpoints(iden) AS _BYTE
    FOR i = 0 TO ideFileCount
        IF skipped THEN ideFiles(i).skipLines = "" ELSE ideFiles(i).breakpoints = ""
    NEXT
    FOR i = 1 TO debugFileCount
        IF IdeFileNumber&(debugFiles(i).path) = 0 _ANDALSO LEN(IdeSavedMarks$(debugFiles(i).path, skipped)) THEN
            IF skipped THEN
                WriteSetting DebugFile$, debugFiles(i).path, "total skips", "0"
            ELSE
                WriteSetting DebugFile$, debugFiles(i).path, "total breakpoints", "0"
            END IF
        END IF
    NEXT
END SUB

' Stores the call stack, with the names of the $INCLUDE files
SUB IdeReadCallStack (received AS STRING)
    DIM AS LONG first, last, found, number, i
    DIM AS STRING entry

    callstacklist$ = "": callStackNumbers$ = ""
    first = 1
    DO
        last = INSTR(first, received, CHR$(0))
        IF last = 0 THEN last = LEN(received) + 1
        entry = MID$(received, first, last - first)
        found = _INSTRREV(entry, ", line ")
        number = VAL(MID$(entry, found + 7))
        i = IdeFindDebugFile&(number)
        IF found > 0 AND i > 0 THEN
            entry = LEFT$(entry, found + 1) + IdeShortName$(debugFiles(i).path) + ":" + _TOSTR$(number - debugFiles(i).firstLine + 1)
        END IF
        IF first > 1 THEN callstacklist$ = callstacklist$ + CHR$(0)
        callstacklist$ = callstacklist$ + entry
        callStackNumbers$ = callStackNumbers$ + MKL$(number)
        first = last + 1
    LOOP WHILE first <= LEN(received)
END SUB

' ---- recovery of changes after a crash

FUNCTION IdeIncludeUndoFile$ (number AS LONG)
    IdeIncludeUndoFile$ = ConfigFolder$ + pathsep$ + "undo3" + tempfolderindexstr$ + "-" + _TOSTR$(number) + ".bin"
END FUNCTION

FUNCTION IdeFileList$
    IdeFileList$ = ConfigFolder$ + pathsep$ + "includes" + tempfolderindexstr$ + ".txt"
END FUNCTION

SUB IdeWriteFileList
    DIM AS LONG number
    DIM AS STRING text
    IF ideFileCount = 0 THEN
        IF _FILEEXISTS(IdeFileList$) THEN KILL IdeFileList$
        EXIT SUB
    END IF
    text = idepath$ + CHR$(10)
    FOR number = 1 TO ideFileCount
        text = text + ideFiles(number).path + CHR$(10)
    NEXT
    _WRITEFILE IdeFileList$, text
END SUB

' Opens again the $INCLUDE files that had changes when the IDE was interrupted.
' They're listed in the View menu.
SUB IdeRestoreIncludes
    DIM AS LONG f, position, lineEnd, number, listed, newest, size, fullSize, bookmarkCount, lineCount
    DIM AS STRING fileList, path, stored, text
    DIM AS STRING recovered(1 TO 50), recoveredPath(1 TO 50), recoveredUndo(1 TO 50)
    DIM AS LONG recoveredLines(1 TO 50)

    IF _FILEEXISTS(IdeFileList$) = 0 THEN EXIT SUB
    fileList = _READFILE$(IdeFileList$)
    'the program itself is recovered as untitled, but it needs its folder to find them
    lineEnd = INSTR(fileList, CHR$(10))
    IF _DIREXISTS(LEFT$(fileList, lineEnd - 1)) THEN idepath$ = LEFT$(fileList, lineEnd - 1)
    position = lineEnd + 1
    DO
        lineEnd = INSTR(position, fileList, CHR$(10))
        IF lineEnd = 0 THEN EXIT DO
        path = MID$(fileList, position, lineEnd - position)
        position = lineEnd + 1
        listed = listed + 1
        text = "": stored = ""
        IF _FILEEXISTS(IdeIncludeUndoFile$(listed)) AND _FILEEXISTS(path) THEN
            stored = _READFILE$(IdeIncludeUndoFile$(listed))
            IF LEN(stored) > 12 THEN
                'the same format as in the main undo file, see where it's written
                newest = CVL(MID$(stored, 5, 4))
                bookmarkCount = CVL(MID$(stored, newest + 44, 4))
                f = newest + 48 + bookmarkCount * 8
                size = CVL(MID$(stored, f, 4))
                fullSize = CVL(MID$(stored, f + 4, 4))
                text = _INFLATE$(MID$(stored, f + 8, size), fullSize)
                lineCount = CVL(MID$(stored, newest + 32, 4))
            END IF
        END IF
        recovered(listed) = text
        recoveredUndo(listed) = stored
        recoveredPath(listed) = path
        recoveredLines(listed) = lineCount
    LOOP UNTIL listed = 50

    FOR number = 1 TO listed
        IF LEN(recovered(number)) THEN
            IdeSplitLines _READFILE$(recoveredPath(number)), text, lineCount
            IF text <> recovered(number) THEN
                IF IdeOpenInclude%%(recoveredPath(number), 0) THEN
                    idet$ = recovered(number)
                    iden = recoveredLines(number)
                    idel = 1: ideli = 1
                    ideunsaved = 1
                    _WRITEFILE UndoFile$, recoveredUndo(number)
                    ideundopos = CVL(MID$(recoveredUndo(number), 5, 4))
                    ideundobase = -1
                END IF
            END IF
        END IF
    NEXT
    IdeShowFile 0
END SUB

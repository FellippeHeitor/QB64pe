total = total + ten
IF total > 0 THEN
    '$INCLUDE:'includes_nested.bi'
    total = total + _
        1
END IF

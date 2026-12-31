#pragma rtGlobals=3

// Examples (run in the Command Window):
// DivideQANorBy607("Sess1")
// DivideQANorBy607("Sess6")
// DivideQANorBy607("Sess")
// Only QA_Nor_ori followed by digits is selected.
// Includes subfolders within matching session folders.
// Changes the waves in place: run only ONCE on each dataset.

Function DivideQANorBy607(folderContains)
    String folderContains

    if (strlen(folderContains) == 0)
        Abort "Supply a folder filter, e.g. Sess1, Sess6 or Sess."
    endif
    Variable changed = Q607_Walk("root:", folderContains, 0)
    Print "QA_Nor waves divided by 6.07:", changed
    return changed
End

Function Q607_Walk(folderPath, folderContains, selectedParent)
    String folderPath, folderContains
    Variable selectedParent

    DFREF dfr = $folderPath
    String folderName = GetDataFolder(0, dfr)
    Variable selected = selectedParent || StringMatch(folderName, "*" + folderContains + "*")
    Variable i = 0, changed = 0
    String objectName, wavePath, childPath

    if (selected)
        do
            objectName = GetIndexedObjName(folderPath, 1, i)
            if (strlen(objectName) == 0)
                break
            endif
            if (GrepString(objectName, "^QA_Nor_ori[0-9]+$"))
                wavePath = folderPath + PossiblyQuoteName(objectName)
                Wave/Z w = $wavePath
                if (WaveExists(w) && WaveType(w) != 0)
                    w /= 6.07
                    Print "Divided: " + wavePath
                    changed += 1
                endif
            endif
            i += 1
        while (1)
    endif

    i = 0
    do
        objectName = GetIndexedObjName(folderPath, 4, i)
        if (strlen(objectName) == 0)
            break
        endif
        childPath = folderPath + PossiblyQuoteName(objectName) + ":"
        changed += Q607_Walk(childPath, folderContains, selected)
        i += 1
    while (1)
    return changed
End

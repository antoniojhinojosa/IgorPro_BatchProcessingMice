#pragma TextEncoding = "UTF-8"
#pragma rtGlobals=3

// Run GatherResponsivityPop(). Count the selected responsivity class per FOV.
Function GatherResponsivityPop()
    String basePath = "root:", folderFilter = ""
    String countClass = "POS" // Set to "POS" to count positively responsive cells.
    Variable secondSession = 7
    Prompt secondSession, "Compare S1 with session (6 or 7)"
    Prompt basePath, "Source data folder (full Igor path)"
    Prompt folderFilter, "Session folder must contain (blank = all)"
    DoPrompt "Gather paired responsivity per FOV", basePath, folderFilter, secondSession
    if (V_flag)
        return -1
    endif
    if (secondSession != 6 && secondSession != 7)
        Abort "Choose session 6 or 7."
    endif
    basePath = TrimString(basePath)
    if (strlen(basePath) == 0)
        Abort "Supply a source  data folder."
    endif
    if (cmpstr(basePath[strlen(basePath)-1], ":") != 0)
        basePath += ":"
    endif
    DFREF sourceDF = $basePath
    if (!DataFolderRefStatus(sourceDF))
        Abort "Source folder does not exist."
    endif
    countClass = UpperStr(TrimString(countClass))
    if (cmpstr(countClass, "POS") != 0 && cmpstr(countClass, "NEG") != 0)
        Abort "Set countClass to POS or NEG."
    endif

    String oldDF = GetDataFolder(1)
    String sessionLabel = "S" + num2istr(secondSession)
    String suffix = "_" + sessionLabel
    String outputFolder = "root:ResponsivityPerFOVPaired"
    if (secondSession == 7)
        outputFolder += "_S1S7"
    endif
    NewDataFolder/O/S $outputFolder
    Make/O/T/N=0 MouseID_S1, $("MouseID" + suffix)
    Make/O/D/N=0 FOV_S1, $("FOV" + suffix), ResponsiveN_S1, $("ResponsiveN" + suffix)
    Wave laterCounts = $("ResponsiveN" + suffix)
    // Summary waves: point 0 = S1, point 1 = comparison session. NaN FOV counts are ignored.
    Make/O/D/N=2 AvgCellsPerFOV, SEMCellsPerFOV
    SetDimLabel 0, 0, S1, AvgCellsPerFOV
    SetDimLabel 0, 0, S1, SEMCellsPerFOV
    SetDimLabel 0, 1, $sessionLabel, AvgCellsPerFOV
    SetDimLabel 0, 1, $sessionLabel, SEMCellsPerFOV
    AvgCellsPerFOV = NaN
    SEMCellsPerFOV = NaN
    RPF_Walk(basePath, folderFilter, countClass, secondSession)
    if (RPF_PairByOrder(secondSession) < 0)
        ResponsiveN_S1 = NaN
        laterCounts = NaN
        SetDataFolder $oldDF
        Abort "FOV pairing failed. See the mouse and session counts in Igor History."
    endif
    if (numpnts(ResponsiveN_S1) == 0)
        SetDataFolder $oldDF
        Abort "No valid paired fields."
    endif
    WaveStats/Q ResponsiveN_S1
    if (V_npnts > 0)
        AvgCellsPerFOV[0] = V_avg
        if (V_npnts > 1)
            SEMCellsPerFOV[0] = V_sdev / sqrt(V_npnts)
        endif
    endif
    WaveStats/Q laterCounts
    if (V_npnts > 0)
        AvgCellsPerFOV[1] = V_avg
        if (V_npnts > 1)
            SEMCellsPerFOV[1] = V_sdev / sqrt(V_npnts)
        endif
    endif
    Print "Per-FOV " + countClass + " counts and IDs: " + outputFolder
    Print "S1 fields:", numpnts(ResponsiveN_S1), sessionLabel + " fields:", numpnts(laterCounts)
    Variable pairedFields = numpnts(ResponsiveN_S1)
    SetDataFolder $oldDF
    return pairedFields
End

// Supports an optional _Pos suffix on all session folder formats.
// Supports Sess1A_B20260923, Sess1_B20260923,
// Sess1S_mouse_1234, Sess1_mouse_1234 and session1_mouse_1234.
Function/S RPF_ParseSession(folderName, sessionNumber)
    String folderName
    Variable &sessionNumber
    String sn = "", condition = "", mouse = "", dateText = ""
    sessionNumber = NaN
    SplitString/E="(?i)^(?:session|sess)([0-9]+)(?:S)?_mouse_([0-9]+)(?:_Pos)?$" folderName, sn, mouse
    if (V_flag == 2)
        sessionNumber = str2num(sn)
        return "animal_" + mouse
    endif
    SplitString/E="(?i)^Sess([0-9]+)([A-Z])_([A-Z])([0-9]{8})(?:_Pos)?$" folderName, sn, condition, mouse, dateText
    if (V_flag == 4)
        sessionNumber = str2num(sn)
        return UpperStr(condition + "_" + mouse)
    endif
    SplitString/E="(?i)^Sess([0-9]+)_([A-Z])([0-9]{8})(?:_Pos)?$" folderName, sn, mouse, dateText
    if (V_flag == 3)
        sessionNumber = str2num(sn)
        return UpperStr(mouse)
    endif
    return ""
End

Function RPF_Walk(folderPath, folderFilter, countClass, secondSession)
    String folderPath, folderFilter, countClass
    Variable secondSession
    DFREF folder = $folderPath
    String folderName = GetDataFolder(0, folder)
    if (cmpstr(folderName, "ResponsivityPerFOV") == 0 || cmpstr(folderName, "ResponsivityPerFOVPaired") == 0 || cmpstr(folderName, "ResponsivityPerFOVPaired_S1S7") == 0 || cmpstr(folderName, "ResponsivityPop") == 0 || cmpstr(folderName, "MatchedROITraces") == 0)
        return 0
    endif

    Variable session, i, j, row, valid, responsive, fov, n = 0
    String mouse = RPF_ParseSession(folderName, session)
    String objectName, wavePath, label, suffix, childPath
    if (strlen(mouse) > 0 && (session == 1 || session == secondSession) && StringMatch(folderName, "*" + folderFilter + "*"))
        suffix = "_S" + num2istr(session)
        Wave/T mice = $("MouseID" + suffix)
        Wave fields = $("FOV" + suffix)
        Wave counts = $("ResponsiveN" + suffix)
        for (i = 0; i < CountObjects(folderPath, 1); i += 1)
            objectName = GetIndexedObjName(folderPath, 1, i)
            if (strlen(objectName) == 0)
                break
            endif
            if (!GrepString(objectName, "^Responsivity_ori[0-9]+$"))
                continue
            endif
            fov = str2num(objectName[strlen("Responsivity_ori"), strlen(objectName)-1])
            row = numpnts(counts)
            Redimension/N=(row+1) mice, fields, counts
            mice[row] = mouse
            fields[row] = fov
            counts[row] = NaN
            wavePath = folderPath + PossiblyQuoteName(objectName)
            Wave/Z labelsAny = $wavePath
            if (!WaveExists(labelsAny))
                continue
            endif
            if (WaveType(labelsAny, 1) != 2 || WaveDims(labelsAny) > 1)
                Print "Invalid label wave: " + wavePath
                continue
            endif
            Wave/T labels = $wavePath
            valid = 0
            responsive = 0
            for (j = 0; j < numpnts(labels); j += 1)
                label = UpperStr(TrimString(labels[j]))
                valid += (cmpstr(label, "POS") == 0 || cmpstr(label, "NEG") == 0 || cmpstr(label, "NS") == 0)
                responsive += (cmpstr(label, countClass) == 0)
            endfor
            counts[row] = valid > 0 ? responsive : NaN
            n += 1
        endfor
    endif
    for (i = 0; i < CountObjects(folderPath, 4); i += 1)
        objectName = GetIndexedObjName(folderPath, 4, i)
        if (strlen(objectName) == 0)
            break
        endif
        childPath = folderPath + PossiblyQuoteName(objectName) + ":"
        n += RPF_Walk(childPath, folderFilter, countClass, secondSession)
    endfor
    return n
End

// Pair within mouse by numeric FOV rank, before excluding invalid counts.
// Original FOV IDs are preserved; output rows are aligned across sessions.
Function RPF_PairByOrder(secondSession)
    Variable secondSession
    String secondLabel = "S" + num2istr(secondSession)
    String suffix = "_" + secondLabel
    Wave/T MouseID_S1
    Wave/T MouseID_S6 = $("MouseID" + suffix)
    Wave FOV_S1, ResponsiveN_S1
    Wave FOV_S6 = $("FOV" + suffix)
    Wave ResponsiveN_S6 = $("ResponsiveN" + suffix)
    Variable i, j, k, rank1, rank6, n1, n6, hit, out=0
    String mouse
    Make/FREE/T/N=(numpnts(FOV_S1)) m1, m6
    Make/FREE/D/N=(numpnts(FOV_S1)) f1, f6, c1, c6
    // Check for S6-only mice and duplicate IDs.
    for (i=0; i<numpnts(FOV_S6); i+=1)
        mouse=MouseID_S6[i]
        n1=0
        for (j=0; j<numpnts(FOV_S1); j+=1)
            n1 += (cmpstr(mouse, MouseID_S1[j]) == 0)
        endfor
        if (n1 == 0)
            Print "FOV pairing failed for " + mouse + ": no S1 fields, but fields exist in " + secondLabel
            return -1
        endif
        for (j=0; j<i; j+=1)
            if (cmpstr(mouse, MouseID_S6[j]) == 0 && FOV_S6[i] == FOV_S6[j])
                Print "Duplicate " + secondLabel + " field for " + mouse, FOV_S6[i]
                return -1
            endif
        endfor
    endfor
    for (i=0; i<numpnts(FOV_S1); i+=1)
        mouse=MouseID_S1[i]
        rank1=0
        n1=0
        n6=0
        for (j=0; j<numpnts(FOV_S1); j+=1)
            if (cmpstr(mouse, MouseID_S1[j]) == 0)
                n1+=1
                rank1 += (FOV_S1[j] < FOV_S1[i])
                if (j != i && FOV_S1[j] == FOV_S1[i])
                    Print "Duplicate S1 field for " + mouse, FOV_S1[i]
                    return -1
                endif
            endif
        endfor
        for (j=0; j<numpnts(FOV_S6); j+=1)
            n6 += (cmpstr(mouse, MouseID_S6[j]) == 0)
        endfor
        if (n1 != n6)
            Print "Unequal FOV counts for " + mouse + ": S1 =", n1, secondLabel + " =", n6
            return -1
        endif
        hit=-1
        for (j=0; j<numpnts(FOV_S6); j+=1)
            if (cmpstr(mouse, MouseID_S6[j]) != 0)
                continue
            endif
            rank6=0
            for (k=0; k<numpnts(FOV_S6); k+=1)
                if (cmpstr(mouse, MouseID_S6[k]) == 0)
                    rank6 += (FOV_S6[k] < FOV_S6[j])
                endif
            endfor
            if (rank1 == rank6)
                hit=j
                break
            endif
        endfor
        if (hit < 0)
            return -1
        endif
        if (numtype(ResponsiveN_S1[i]) != 0 || numtype(ResponsiveN_S6[hit]) != 0)
            Print "Excluded pair: " + mouse, FOV_S1[i], FOV_S6[hit]
            continue
        endif
        m1[out]=mouse
        m6[out]=mouse
        f1[out]=FOV_S1[i]
        f6[out]=FOV_S6[hit]
        c1[out]=ResponsiveN_S1[i]
        c6[out]=ResponsiveN_S6[hit]
        out+=1
    endfor
    Redimension/N=(out) MouseID_S1, MouseID_S6, FOV_S1, FOV_S6, ResponsiveN_S1, ResponsiveN_S6
    MouseID_S1=m1[p]
    MouseID_S6=m6[p]
    FOV_S1=f1[p]
    FOV_S6=f6[p]
    ResponsiveN_S1=c1[p]
    ResponsiveN_S6=c6[p]
    return out
End

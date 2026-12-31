#pragma TextEncoding = "UTF-8"
#pragma rtGlobals=3

// Select the folder containing the imported matched-cell CSV waves,
// then run SummarizeMatchedResponsivity(). Detects session numbers automatically.
// If more than two classifications exist, prompts for the pair to compare.
// Output: ResponsivitySummary:S<first>_vs_S<second> within the input folder.
// Saves PosPercent_*, NegPercent_* and NSPercent_* together; no folder-name assumptions.
// Uses ALL matched cells, NOT the Pos-in-either trace subset.
// Denominator per mouse: valid Pos/Neg/NS labels in BOTH sessions.
// If extraction_status exists, only rows marked "ok" are used.
// Percentages are 0..100. Means and SEM weight each mouse equally.
// This procedure does not calculate a P value or rerun the mixed model.
Function SummarizeMatchedResponsivity()
    String inputDF = GetDataFolder(1)
    String prefix = "responsivity_class_session"
    String candidates = WaveList(prefix + "*", ";", "DIMS:1")
    String waveName, suffix
    Variable k, sessionNumber, nSessions = 0
    Make/FREE/D/N=0 sessions
    for (k = 0; k < ItemsInList(candidates); k += 1)
        waveName = StringFromList(k, candidates)
        suffix = waveName[strlen(prefix), strlen(waveName)-1]
        sessionNumber = str2num(suffix)
        if (numtype(sessionNumber) != 0)
            continue
        endif
        if (sessionNumber < 1 || sessionNumber != round(sessionNumber))
            continue
        endif
        if (cmpstr(suffix, num2istr(sessionNumber)) != 0)
            continue
        endif
        Redimension/N=(nSessions + 1) sessions
        sessions[nSessions] = sessionNumber
        nSessions += 1
    endfor
    if (nSessions < 2)
        Abort "Need at least two responsivity_class_session<number> waves in the CURRENT folder."
    endif
    Sort sessions, sessions
    Variable firstSession = sessions[0], secondSession = sessions[nSessions-1]
    if (nSessions > 2)
        Print "Detected session numbers: ", sessions
        Prompt firstSession, "First session number"
        Prompt secondSession, "Second session number"
        DoPrompt "Select sessions to summarize", firstSession, secondSession
        if (V_flag)
            return -1
        endif
    endif
    if (numtype(firstSession) != 0 || numtype(secondSession) != 0)
        Abort "Choose valid session numbers."
    endif
    if (firstSession == secondSession || firstSession < 1 || secondSession < 1 || firstSession != round(firstSession) || secondSession != round(secondSession))
        Abort "Choose two different positive integer session numbers."
    endif
    String firstLabel = "Session" + num2istr(firstSession)
    String secondLabel = "Session" + num2istr(secondSession)
    String parentDF = inputDF + "ResponsivitySummary"
    String outputDF = parentDF + ":S" + num2istr(firstSession) + "_vs_S" + num2istr(secondSession)
    String oldDF = GetDataFolder(1)
    Wave/Z animalSource = $(inputDF + "animal")
    Wave/T/Z s1 = $(inputDF + prefix + num2istr(firstSession))
    Wave/T/Z s6 = $(inputDF + prefix + num2istr(secondSession))
    Wave/T/Z status = $(inputDF + "extraction_status")
    if (!WaveExists(animalSource) || !WaveExists(s1) || !WaveExists(s6))
        Abort "Missing animal wave or classification waves for the selected sessions in the current folder."
    endif
    // CSV import may store purely numeric mouse IDs as a numeric wave.
    // Work on an internal text copy; leave the imported animal wave unchanged.
    Variable nRows = numpnts(animalSource)
    Make/FREE/T/N=(nRows) mice = ""
    Variable mouseRow
    if (WaveType(animalSource, 1) == 2)
        Wave/T animalText = $(inputDF + "animal")
        mice[] = animalText[p]
    else
        Wave animalNumeric = $(inputDF + "animal")
        for (mouseRow = 0; mouseRow < nRows; mouseRow += 1)
            if (numtype(animalNumeric[mouseRow]) == 0)
                mice[mouseRow] = "animal_" + num2istr(animalNumeric[mouseRow])
            endif
        endfor
    endif
    if (numpnts(s1) != nRows || numpnts(s6) != nRows)
        Abort "Mouse and classification waves must have the same length."
    endif
    if (WaveExists(status))
        if (numpnts(status) != nRows)
            Abort "extraction_status length does not match the classification waves."
        endif
    endif

    NewDataFolder/O $parentDF
    NewDataFolder/O $outputDF
    SetDataFolder $outputDF
    Make/O/T/N=0 MouseID
    Make/O/D/N=0 MatchedN, PosCount_First, PosCount_Second
    Make/O/D/N=0 NegCount_First, NegCount_Second, NSCount_First, NSCount_Second
    Variable i, j, found, nMice = 0, excluded = 0
    for (i = 0; i < nRows; i += 1)
        if (!MRSumValidClass(s1[i]) || !MRSumValidClass(s6[i]) || strlen(mice[i]) == 0)
            excluded += 1
            continue
        endif
        if (WaveExists(status))
            if (cmpstr(status[i], "ok") != 0)
                excluded += 1
                continue
            endif
        endif
        found = -1
        for (j = 0; j < nMice; j += 1)
            if (cmpstr(MouseID[j], mice[i]) == 0)
                found = j
                break
            endif
        endfor
        if (found < 0)
            found = nMice
            nMice += 1
            Redimension/N=(nMice) MouseID, MatchedN, PosCount_First, PosCount_Second
            Redimension/N=(nMice) NegCount_First, NegCount_Second, NSCount_First, NSCount_Second
            MouseID[found] = mice[i]
            MatchedN[found] = 0
            PosCount_First[found] = 0
            PosCount_Second[found] = 0
            NegCount_First[found] = 0
            NegCount_Second[found] = 0
            NSCount_First[found] = 0
            NSCount_Second[found] = 0
        endif
        MatchedN[found] += 1
        PosCount_First[found] += (cmpstr(s1[i], "Pos") == 0)
        PosCount_Second[found] += (cmpstr(s6[i], "Pos") == 0)
        NegCount_First[found] += (cmpstr(s1[i], "Neg") == 0)
        NegCount_Second[found] += (cmpstr(s6[i], "Neg") == 0)
        NSCount_First[found] += (cmpstr(s1[i], "NS") == 0)
        NSCount_Second[found] += (cmpstr(s6[i], "NS") == 0)
    endfor

    Make/O/D/N=(nMice) PosPercent_First, PosPercent_Second
    PosPercent_First[] = 100 * PosCount_First[p] / MatchedN[p]
    PosPercent_Second[] = 100 * PosCount_Second[p] / MatchedN[p]
    Make/O/D/N=2 PosPercent_Mean = NaN, PosPercent_SEM = NaN
    Make/O/D/N=2 PosPercent_MouseN = nMice
    Make/O/D/N=2 SessionNumbers
    SessionNumbers[0] = firstSession
    SessionNumbers[1] = secondSession
    // Session-specific aliases for direct plotting, e.g. PosPercent_S1/S7.
    Duplicate/O PosPercent_First, $("PosPercent_S" + num2istr(firstSession))
    Duplicate/O PosPercent_Second, $("PosPercent_S" + num2istr(secondSession))
    Duplicate/O PosCount_First, $("PosCount_S" + num2istr(firstSession))
    Duplicate/O PosCount_Second, $("PosCount_S" + num2istr(secondSession))
    SetDimLabel 0, 0, $firstLabel, PosPercent_Mean, PosPercent_SEM, PosPercent_MouseN
    SetDimLabel 0, 1, $secondLabel, PosPercent_Mean, PosPercent_SEM, PosPercent_MouseN
    if (nMice > 0)
        WaveStats/Q PosPercent_First
        PosPercent_Mean[0] = V_avg
        if (nMice > 1)
            PosPercent_SEM[0] = V_sdev / sqrt(nMice)
        endif
        WaveStats/Q PosPercent_Second
        PosPercent_Mean[1] = V_avg
        if (nMice > 1)
            PosPercent_SEM[1] = V_sdev / sqrt(nMice)
        endif
    endif
    Make/O/D/N=(nMice) NegPercent_First, NegPercent_Second
    NegPercent_First[] = 100 * NegCount_First[p] / MatchedN[p]
    NegPercent_Second[] = 100 * NegCount_Second[p] / MatchedN[p]
    Make/O/D/N=2 NegPercent_Mean = NaN, NegPercent_SEM = NaN
    Make/O/D/N=2 NegPercent_MouseN = nMice
    // Session-specific aliases for direct plotting, e.g. NegPercent_S1/S7.
    Duplicate/O NegPercent_First, $("NegPercent_S" + num2istr(firstSession))
    Duplicate/O NegPercent_Second, $("NegPercent_S" + num2istr(secondSession))
    Duplicate/O NegCount_First, $("NegCount_S" + num2istr(firstSession))
    Duplicate/O NegCount_Second, $("NegCount_S" + num2istr(secondSession))
    SetDimLabel 0, 0, $firstLabel, NegPercent_Mean, NegPercent_SEM, NegPercent_MouseN
    SetDimLabel 0, 1, $secondLabel, NegPercent_Mean, NegPercent_SEM, NegPercent_MouseN
    if (nMice > 0)
        WaveStats/Q NegPercent_First
        NegPercent_Mean[0] = V_avg
        if (nMice > 1)
            NegPercent_SEM[0] = V_sdev / sqrt(nMice)
        endif
        WaveStats/Q NegPercent_Second
        NegPercent_Mean[1] = V_avg
        if (nMice > 1)
            NegPercent_SEM[1] = V_sdev / sqrt(nMice)
        endif
    endif
    Make/O/D/N=(nMice) NSPercent_First, NSPercent_Second
    NSPercent_First[] = 100 * NSCount_First[p] / MatchedN[p]
    NSPercent_Second[] = 100 * NSCount_Second[p] / MatchedN[p]
    Make/O/D/N=2 NSPercent_Mean = NaN, NSPercent_SEM = NaN
    Make/O/D/N=2 NSPercent_MouseN = nMice
    // Session-specific aliases for direct plotting, e.g. NSPercent_S1/S7.
    Duplicate/O NSPercent_First, $("NSPercent_S" + num2istr(firstSession))
    Duplicate/O NSPercent_Second, $("NSPercent_S" + num2istr(secondSession))
    Duplicate/O NSCount_First, $("NSCount_S" + num2istr(firstSession))
    Duplicate/O NSCount_Second, $("NSCount_S" + num2istr(secondSession))
    SetDimLabel 0, 0, $firstLabel, NSPercent_Mean, NSPercent_SEM, NSPercent_MouseN
    SetDimLabel 0, 1, $secondLabel, NSPercent_Mean, NSPercent_SEM, NSPercent_MouseN
    if (nMice > 0)
        WaveStats/Q NSPercent_First
        NSPercent_Mean[0] = V_avg
        if (nMice > 1)
            NSPercent_SEM[0] = V_sdev / sqrt(nMice)
        endif
        WaveStats/Q NSPercent_Second
        NSPercent_Mean[1] = V_avg
        if (nMice > 1)
            NSPercent_SEM[1] = V_sdev / sqrt(nMice)
        endif
    endif
    Print "Mice included: ", nMice, "; matched cells included: ", sum(MatchedN), "; excluded rows: ", excluded
    Print firstLabel + " mean +/- SEM (%): ", PosPercent_Mean[0], PosPercent_SEM[0]
    Print secondLabel + " mean +/- SEM (%): ", PosPercent_Mean[1], PosPercent_SEM[1]
    Print "Negative " + firstLabel + " mean +/- SEM (%): ", NegPercent_Mean[0], NegPercent_SEM[0]
    Print "Negative " + secondLabel + " mean +/- SEM (%): ", NegPercent_Mean[1], NegPercent_SEM[1]
    Print "NS " + firstLabel + " mean +/- SEM (%): ", NSPercent_Mean[0], NSPercent_SEM[0]
    Print "NS " + secondLabel + " mean +/- SEM (%): ", NSPercent_Mean[1], NSPercent_SEM[1]
    Print "Outputs: " + outputDF
    SetDataFolder oldDF
End

Function MRSumValidClass(String label)
    return cmpstr(label, "Pos") == 0 || cmpstr(label, "Neg") == 0 || cmpstr(label, "NS") == 0
End

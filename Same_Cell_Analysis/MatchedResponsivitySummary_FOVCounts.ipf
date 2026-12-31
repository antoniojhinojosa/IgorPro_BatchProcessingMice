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
// Adds FOVCounts below the session-pair output folder: counts of matched Pos,
// Neg and NS cells, paired differences and percentage changes, plus FOV means/SEM.
// Counts are proportional to density only when FOV areas are equal.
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

    // Use the actual paired FOV numbers, which may differ between sessions.
    Wave/Z fovFirst = $(inputDF + "field_number_session" + num2istr(firstSession))
    Wave/Z fovSecond = $(inputDF + "field_number_session" + num2istr(secondSession))
    if (!WaveExists(fovFirst) || !WaveExists(fovSecond))
        Abort "Need field_number_session<first> and field_number_session<second> waves from the full matched-cell CSV."
    endif
    if (numpnts(fovFirst)!=nRows || numpnts(fovSecond)!=nRows)
        Abort "FOV-number and classification waves must have the same length."
    endif
    Wave/T/Z foldersFirst = $(inputDF + "session" + num2istr(firstSession) + "_folder")
    Wave/T/Z foldersSecond = $(inputDF + "session" + num2istr(secondSession) + "_folder")
    if (WaveExists(foldersFirst))
        if (numpnts(foldersFirst)!=nRows)
            Abort "First-session folder names have the wrong length."
        endif
    endif
    if (WaveExists(foldersSecond))
        if (numpnts(foldersSecond)!=nRows)
            Abort "Second-session folder names have the wrong length."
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
    MRSumFOVCounts(mice,s1,s6,status,fovFirst,fovSecond,foldersFirst,foldersSecond,firstSession,secondSession)
    SetDataFolder $oldDF
End

Function MRSumValidClass(String label)
    return cmpstr(label, "Pos") == 0 || cmpstr(label, "Neg") == 0 || cmpstr(label, "NS") == 0
End

// Called from the selected session-pair output folder. Optional source wave
// references may be null; they are accessed only after WaveExists checks.
Function MRSumFOVCounts(Wave/T mice,Wave/T first,Wave/T second,Wave/T status,Wave f1,Wave f2,Wave/T folders1,Wave/T folders2,Variable session1,Variable session2)
    String parentDF=GetDataFolder(1)
    NewDataFolder/O FOVCounts
    SetDataFolder FOVCounts
    Make/O/T/N=0 MouseID,Folder_First,Folder_Second,FOVPairID
    Make/O/D/N=0 FOV_First,FOV_Second,MatchedRows,MatchedN,ExcludedN
    Make/O/D/N=0 PosCount_First,PosCount_Second,NegCount_First,NegCount_Second,NSCount_First,NSCount_Second
    Variable i,j,idx,nFOV=0,unassigned=0,excluded=0,n=numpnts(mice),ok
    String folder1,folder2
    for (i=0; i<n; i+=1)
        if (strlen(mice[i])==0 || numtype(f1[i])!=0 || numtype(f2[i])!=0)
            unassigned+=1
            continue
        endif
        if (f1[i]<1 || f2[i]<1 || f1[i]!=round(f1[i]) || f2[i]!=round(f2[i]))
            unassigned+=1
            continue
        endif
        folder1=""; folder2=""
        if (WaveExists(folders1))
            folder1=folders1[i]
        endif
        if (WaveExists(folders2))
            folder2=folders2[i]
        endif
        idx=-1
        for (j=0; j<nFOV; j+=1)
            if (cmpstr(MouseID[j],mice[i])==0 && cmpstr(Folder_First[j],folder1)==0 && cmpstr(Folder_Second[j],folder2)==0)
                if ((FOV_First[j]==f1[i] && FOV_Second[j]!=f2[i]) || (FOV_Second[j]==f2[i] && FOV_First[j]!=f1[i]))
                    SetDataFolder $parentDF
                    Abort "Conflicting FOV pairings for mouse "+mice[i]+"; check the imported match table."
                endif
                if (FOV_First[j]==f1[i] && FOV_Second[j]==f2[i])
                    idx=j
                    break
                endif
            endif
        endfor
        if (idx<0)
            idx=nFOV
            nFOV+=1
            Redimension/N=(nFOV) MouseID,Folder_First,Folder_Second,FOVPairID
            Redimension/N=(nFOV) FOV_First,FOV_Second,MatchedRows,MatchedN,ExcludedN
            Redimension/N=(nFOV) PosCount_First,PosCount_Second,NegCount_First,NegCount_Second,NSCount_First,NSCount_Second
            MouseID[idx]=mice[i]
            Folder_First[idx]=folder1; Folder_Second[idx]=folder2
            FOV_First[idx]=f1[i]; FOV_Second[idx]=f2[i]
            FOVPairID[idx]=mice[i]+":"+folder1+":ori"+num2istr(f1[i])+"->"+folder2+":ori"+num2istr(f2[i])
            MatchedRows[idx]=0; MatchedN[idx]=0; ExcludedN[idx]=0
            PosCount_First[idx]=0; PosCount_Second[idx]=0
            NegCount_First[idx]=0; NegCount_Second[idx]=0
            NSCount_First[idx]=0; NSCount_Second[idx]=0
        endif
        MatchedRows[idx]+=1
        ok=MRSumValidClass(first[i]) && MRSumValidClass(second[i])
        if (WaveExists(status))
            ok=ok && cmpstr(status[i],"ok")==0
        endif
        if (!ok)
            ExcludedN[idx]+=1
            excluded+=1
            continue
        endif
        MatchedN[idx]+=1
        PosCount_First[idx]+=(cmpstr(first[i],"Pos")==0)
        PosCount_Second[idx]+=(cmpstr(second[i],"Pos")==0)
        NegCount_First[idx]+=(cmpstr(first[i],"Neg")==0)
        NegCount_Second[idx]+=(cmpstr(second[i],"Neg")==0)
        NSCount_First[idx]+=(cmpstr(first[i],"NS")==0)
        NSCount_Second[idx]+=(cmpstr(second[i],"NS")==0)
    endfor
    // All-invalid FOVs have no usable observation: distinguish them from a true
    // zero Pos count in a FOV containing valid Neg or NS matched cells.
    for (j=0; j<nFOV; j+=1)
        if (MatchedN[j]==0)
            PosCount_First[j]=NaN; PosCount_Second[j]=NaN
            NegCount_First[j]=NaN; NegCount_Second[j]=NaN
            NSCount_First[j]=NaN; NSCount_Second[j]=NaN
        endif
    endfor
    Make/O/D/N=2 SessionNumbers
    SessionNumbers[0]=session1; SessionNumbers[1]=session2
    MRSumCountChanges("Pos",session1,session2)
    MRSumCountChanges("Neg",session1,session2)
    MRSumCountChanges("NS",session1,session2)
    String/G CountDefinition="Counts of the same matched cells with valid Pos/Neg/NS in both sessions; extraction_status must be ok when present. Not full-population density."
    String/G SummaryDefinition="FOV means and SEM weight each valid paired FOV equally; descriptive SEM does not adjust for clustering within mice."
    String/G RelativeDefinition="RelChangePct: 100*(second-first)/first per FOV. Baseline zero is undefined (NaN). MeanRelChangePct averages finite per-FOV changes; MeanCountRelChangePct is the percent change of the FOV means."
    Variable/G RowsWithoutFOV=unassigned
    Variable/G RowsExcludedByLabels=excluded
    Wave pm=PosCount_Mean,ps=PosCount_SEM
    Print "FOV counts saved in "+GetDataFolder(1)+"; paired FOVs:",nFOV,"; rows without valid FOV identity:",unassigned
    Print "Pos cells/FOV, first and second means:",pm[0],pm[1],"; SEM:",ps[0],ps[1]
    SetDataFolder $parentDF
End

// Uses current FOVCounts folder. Saves all statistics for one label class.
Function MRSumCountChanges(String group,Variable session1,Variable session2)
    Wave first=$(group+"Count_First"),second=$(group+"Count_Second")
    Variable n=numpnts(first),i
    Duplicate/O first,$(group+"Count_S"+num2istr(session1))
    Duplicate/O second,$(group+"Count_S"+num2istr(session2))
    Make/O/D/N=(n) $(group+"AbsChange")=NaN,$(group+"RelChangePct")=NaN,$(group+"FoldChange")=NaN
    Make/O/B/U/N=(n) $(group+"BaselineZero")=0
    Wave delta=$(group+"AbsChange"),relative=$(group+"RelChangePct"),fold=$(group+"FoldChange"),zero=$(group+"BaselineZero")
    for (i=0; i<n; i+=1)
        if (numtype(first[i])==0 && numtype(second[i])==0)
            delta[i]=second[i]-first[i]
            zero[i]=(first[i]==0)
            if (first[i]>0)
                relative[i]=100*delta[i]/first[i]
                fold[i]=second[i]/first[i]
            endif
        endif
    endfor
    Make/O/D/N=2 $(group+"Count_Mean")=NaN,$(group+"Count_SEM")=NaN,$(group+"Count_FOVN")=0
    Wave means=$(group+"Count_Mean"),sems=$(group+"Count_SEM"),sizes=$(group+"Count_FOVN")
    SetDimLabel 0,0,$("Session"+num2istr(session1)),means,sems,sizes
    SetDimLabel 0,1,$("Session"+num2istr(session2)),means,sems,sizes
    WaveStats/Q first
    sizes[0]=V_npnts
    if (V_npnts>0)
        means[0]=V_avg
    endif
    if (V_npnts>1)
        sems[0]=V_sdev/sqrt(V_npnts)
    endif
    WaveStats/Q second
    sizes[1]=V_npnts
    if (V_npnts>0)
        means[1]=V_avg
    endif
    if (V_npnts>1)
        sems[1]=V_sdev/sqrt(V_npnts)
    endif
    // Single-point waves for convenient plotting or manuscript summaries.
    Make/O/D/N=1 $(group+"MeanRelChangePct")=NaN,$(group+"SEMRelChangePct")=NaN,$(group+"RelChangeN")=0
    Make/O/D/N=1 $(group+"MeanCountRelChangePct")=NaN
    Wave avgRel=$(group+"MeanRelChangePct"),semRel=$(group+"SEMRelChangePct"),nRel=$(group+"RelChangeN"),changeMeans=$(group+"MeanCountRelChangePct")
    WaveStats/Q relative
    nRel[0]=V_npnts
    if (V_npnts>0)
        avgRel[0]=V_avg
    endif
    if (V_npnts>1)
        semRel[0]=V_sdev/sqrt(V_npnts)
    endif
    if (numtype(means[0])==0 && means[0]>0 && numtype(means[1])==0)
        changeMeans[0]=100*(means[1]-means[0])/means[0]
    endif
End

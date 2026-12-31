#pragma TextEncoding = "UTF-8"
#pragma rtGlobals=3

// Open the source PXP; run GatherMatchedOptoTracesAmp(). Select the notebook's
// matched_cell_opto_effects.csv when prompted. No matching is rerun.
// This procedure accepts amplitude-only CSVs and imports AI when all three AI columns are present.
StrConstant kMROA_TraceWavePrefix = "QA_Norx2_AvgLoco"
Constant kMROA_SamplesPerCondition = 183 //183 or 122

// ===== RESPONSIVITY SELECTION (EDIT THIS) =====
// "CSV"      = original Python inclusion flags (e.g. PV pos_either).
// "Pos"      = Pos in S1, regardless of S6.
// "Neg"      = Neg in S1, regardless of S6.
// "NS"       = NS in S1, regardless of S6.
// "All"      = all valid matched cells, independent of responsivity.
// "PosNeg"   = Pos or Neg in S1, pooled.
// "PosEither" = Pos in S1 or S6 (or both).
// "NegEither" = Neg in S1 or S6 (or both).
// Non-CSV modes override the CSV inclusion flags, but still require valid
// classifications, successful extraction and finite paired values.
// CSV output uses the original folder; other modes use a suffixed folder.
StrConstant kMROA_ResponsivitySelection = "CSV"

// 1 auto-detects MLSpike in the CSV path and converts counts/frame to spikes/s.
// Set to 0 if the traces and CSV amplitudes are already in spikes/s.
// Rescale both traces and amplitudes; AI, percentages and counts are unchanged.
Constant kMROA_AutoDetectMLSpike = 1
Constant kMROA_FrameRateHz = 6.07

Function GatherMatchedOptoTracesAmp()
    String oldDF = GetDataFolder(1)
    String selection = LowerStr(TrimString(kMROA_ResponsivitySelection))
    if (WhichListItem(selection,"csv;pos;neg;ns;all;posneg;poseither;negeither;")<0)
        Abort "Invalid responsivity selection. Use CSV, Pos, Neg, NS, All, PosNeg, PosEither or NegEither."
    endif
    String outputFolder = "root:MatchedOptoTracesAmp"
    if (cmpstr(selection,"csv")!=0)
        outputFolder += "_" + selection
    endif
    Variable fileRef
    Open/D/R/F="CSV files (*.csv):.csv;" fileRef
    if (strlen(S_fileName) == 0)
        return -1
    endif
    String csvPath = S_fileName
    NewDataFolder/O $outputFolder
    SetDataFolder $outputFolder
    // Reuse the dedicated folder, overwriting imported/generated waves only.
    LoadWave/O/J/D/W/A/K=0/Q csvPath
    if (V_flag <= 0)
        SetDataFolder $oldDF
        Abort "Could not import the selected CSV."
    endif
    String loadedColumns=S_waveNames
    String requiredColumns="session1_folder;session6_folder;field_number_session1;field_number_session6;roi_data_row_session1;roi_data_row_session6;responsivity_class_session1;responsivity_class_session6;extraction_status;AvgAmp_analysis_included;AvgAmp_delta_session1;AvgAmp_delta_session6;"
    Variable columnIndex
    for (columnIndex=0; columnIndex<ItemsInList(requiredColumns); columnIndex+=1)
        if (WhichListItem(StringFromList(columnIndex,requiredColumns),loadedColumns)<0)
            SetDataFolder $oldDF
            Abort "The selected CSV lacks an Opto column: "+StringFromList(columnIndex,requiredColumns)
        endif
    endfor
    Wave/T/Z folders1 = session1_folder
    Wave/T/Z folders6 = session6_folder
    Wave/Z fields1 = field_number_session1
    Wave/Z fields6 = field_number_session6
    Wave/Z rois1 = roi_data_row_session1
    Wave/Z rois6 = roi_data_row_session6
    Wave/T/Z class1 = responsivity_class_session1
    Wave/T/Z class6 = responsivity_class_session6
    Wave/T/Z status = extraction_status
    // Boolean CSV columns may be imported as numeric OR text waves.
    Variable hasAI = WhichListItem("AI_analysis_included",loadedColumns)>=0 && WhichListItem("AI_delta_session1",loadedColumns)>=0 && WhichListItem("AI_delta_session6",loadedColumns)>=0
    Wave/Z aiFlag = AI_analysis_included
    Wave/Z ampFlag = AvgAmp_analysis_included
    Wave/Z ai1 = AI_delta_session1
    Wave/Z ai6 = AI_delta_session6
    Wave/Z amp1 = AvgAmp_delta_session1
    Wave/Z amp6 = AvgAmp_delta_session6
    if (!WaveExists(folders1) || !WaveExists(folders6) || !WaveExists(fields1) || !WaveExists(fields6) || !WaveExists(rois1) || !WaveExists(rois6) || !WaveExists(class1) || !WaveExists(class6) || !WaveExists(status) || !WaveExists(ampFlag) || !WaveExists(amp1) || !WaveExists(amp6))
        SetDataFolder $oldDF
        Abort "Missing Opto CSV columns. Select matched_cell_opto_effects.csv from the UPDATED notebook."
    endif
    Variable nRows = numpnts(fields1)
    if (nRows == 0)
        SetDataFolder $oldDF
        Abort "CSV has no matched cells."
    endif
    if (numpnts(folders1)!=nRows || numpnts(folders6)!=nRows || numpnts(fields6)!=nRows || numpnts(rois1)!=nRows || numpnts(rois6)!=nRows || numpnts(class1)!=nRows || numpnts(class6)!=nRows || numpnts(status)!=nRows || numpnts(ampFlag)!=nRows || numpnts(amp1)!=nRows || numpnts(amp6)!=nRows)
        SetDataFolder $oldDF
        Abort "CSV column lengths differ."
    endif
    if (hasAI)
        if (!WaveExists(aiFlag) || !WaveExists(ai1) || !WaveExists(ai6) || numpnts(aiFlag)!=nRows || numpnts(ai1)!=nRows || numpnts(ai6)!=nRows)
            SetDataFolder $oldDF
            Abort "Could not import the optional AI columns on the same rows as amplitude."
        endif
        Make/O/B/U/N=(nRows) EligibleForAI = 0
    else
        // Remove optional outputs left by a previous import with AI.
        KillWaves/Z AI_analysis_included, AI_delta_session1, AI_delta_session6, EligibleForAI, MatchedAI_Values, MatchedAI_CSVRow, MatchedAI_Change, MatchedAI_Mean, MatchedAI_SEM, MatchedAI_N
    endif
    Wave/Z EligibleForAI
    Make/O/B/U/N=(nRows) EligibleForAvgAmp = 0
    Variable i, validLabels, selected
    for (i=0; i<nRows; i+=1)
        validLabels = MROA_ValidClass(class1[i]) && MROA_ValidClass(class6[i]) && cmpstr(status[i],"ok")==0
        if (cmpstr(selection,"csv")==0)
            // Preserve exactly the original Python analysis selection.
            if (hasAI)
                EligibleForAI[i] = validLabels && MROA_FlagAt(aiFlag,i)
            endif
            EligibleForAvgAmp[i] = validLabels && MROA_FlagAt(ampFlag,i)
        else
            // Explicit responsivity modes use the full matched-cell CSV,
            // including rows flagged as excluded by the Python cohort.
            selected = MROA_ClassSelected(class1[i],class6[i],selection)
            if (hasAI)
                EligibleForAI[i] = validLabels && selected && numtype(ai1[i])==0 && numtype(ai6[i])==0
            endif
            EligibleForAvgAmp[i] = validLabels && selected && numtype(amp1[i])==0 && numtype(amp6[i])==0
        endif
    endfor
    Print "Responsivity selection / eligible amplitude cells:",kMROA_ResponsivitySelection,sum(EligibleForAvgAmp)
    if (cmpstr(selection,"csv")!=0 && sum(EligibleForAvgAmp)==0)
        SetDataFolder $oldDF
        Abort "No valid matched cells with complete amplitudes for the selected responsivity mode."
    endif
    Variable multiplier=1
    if (kMROA_AutoDetectMLSpike && strsearch(LowerStr(csvPath),"mlspike",0)>=0)
        multiplier=kMROA_FrameRateHz
    endif
    // Convert newly imported amplitude columns before calculating matched effects.
    // The CSV file on disk and the source QA waves are not modified.
    // Optional control/opto amplitudes and amplitude changes are scaled if imported;
    // do not scale flags, percentages, ratios or AI.
    String amplitudeColumns="AvgAmp_delta_session1;AvgAmp_delta_session6;AvgAmp_NoOpto_session1;AvgAmp_Opto_session1;AvgAmp_NoOpto_session6;AvgAmp_Opto_session6;AvgAmp_change;AvgAmp_delta_change;AvgAmp_NoOpto_change;AvgAmp_Opto_change;AvgAmp_delta_change_session6_minus_session1;"
    String ampColumnName
    if (multiplier != 1)
        for (columnIndex=0; columnIndex<ItemsInList(amplitudeColumns); columnIndex+=1)
            ampColumnName = StringFromList(columnIndex,amplitudeColumns)
            if (WhichListItem(ampColumnName,loadedColumns)>=0)
                Wave/Z ampColumn = $ampColumnName
                if (WaveExists(ampColumn))
                    ampColumn *= multiplier
                endif
            endif
        endfor
    endif

    // These are Opto-Control effects within each session, NOT raw AI/amplitude.
    // _Change = S6 effect minus S1 effect. Independent of trace availability.
    if (hasAI)
        MROA_PairedProperty(ai1,ai6,EligibleForAI,"MatchedAI")
    endif
    MROA_PairedProperty(amp1,amp6,EligibleForAvgAmp,"MatchedAvgAmp")

    Variable nTime = kMROA_SamplesPerCondition
    Make/O/D/N=(nTime,nRows) ControlTraces_S1=NaN, OptoTraces_S1=NaN, ControlTraces_S6=NaN, OptoTraces_S6=NaN
    Make/O/B/U/N=(nRows) TraceIncluded=0
    Make/O/T/N=(nRows) TraceImportNote=""
    Variable found1, found6, t, samples, nIncluded=0
    Variable sourceStart=NaN, sourceStep=NaN
    // All four curves use the amplitude-analysis cohort and the same cells.
    for (i=0; i<nRows; i+=1)
        if (!EligibleForAvgAmp[i])
            TraceImportNote[i] = "Excluded by selected responsivity mode, invalid labels/status, or incomplete amplitudes."
            continue
        endif
        found1 = MROA_CopyConditions(folders1[i],fields1[i],rois1[i],i,ControlTraces_S1,OptoTraces_S1,TraceImportNote,sourceStart,sourceStep)
        found6 = MROA_CopyConditions(folders6[i],fields6[i],rois6[i],i,ControlTraces_S6,OptoTraces_S6,TraceImportNote,sourceStart,sourceStep)
        samples = 0
        for (t=0; t<nTime; t+=1)
            if (found1 && found6 && numtype(ControlTraces_S1[t][i])==0 && numtype(OptoTraces_S1[t][i])==0 && numtype(ControlTraces_S6[t][i])==0 && numtype(OptoTraces_S6[t][i])==0)
                samples += 1
            else
                ControlTraces_S1[t][i]=NaN
                OptoTraces_S1[t][i]=NaN
                ControlTraces_S6[t][i]=NaN
                OptoTraces_S6[t][i]=NaN
            endif
        endfor
        if (samples>0)
            TraceIncluded[i]=1
            nIncluded+=1
        else
            TraceImportNote[i]+="No common finite samples across all four traces; "
        endif
    endfor
    Make/O/I/N=(nIncluded) MatchedTrace_CSVRow
    Make/O/T/N=(nIncluded) MatchedResponsivity_Session1="", MatchedResponsivity_Session6=""
    Variable compact=0
    for (i=0; i<nRows; i+=1)
        if (TraceIncluded[i])
            MatchedTrace_CSVRow[compact]=i
            MatchedResponsivity_Session1[compact]=class1[i]
            MatchedResponsivity_Session6[compact]=class6[i]
            compact+=1
        endif
    endfor
    for (i=nRows-1; i>=0; i-=1)
        if (!TraceIncluded[i])
            DeletePoints/M=1 i,1,ControlTraces_S1,OptoTraces_S1,ControlTraces_S6,OptoTraces_S6
        endif
    endfor
    ControlTraces_S1*=multiplier
    OptoTraces_S1*=multiplier
    ControlTraces_S6*=multiplier
    OptoTraces_S6*=multiplier
    if (numtype(sourceStart)==0 && numtype(sourceStep)==0)
        // Opto uses the same relative time axis as Control; no trimming.
        SetScale/P x,sourceStart,sourceStep,"s",ControlTraces_S1,OptoTraces_S1,ControlTraces_S6,OptoTraces_S6
    endif
    MROA_AverageAndSEM(ControlTraces_S1,"MatchedAvg_Control_S1","MatchedSEM_Control_S1","N_Control_S1")
    MROA_AverageAndSEM(OptoTraces_S1,"MatchedAvg_Opto_S1","MatchedSEM_Opto_S1","N_Opto_S1")
    MROA_AverageAndSEM(ControlTraces_S6,"MatchedAvg_Control_S6","MatchedSEM_Control_S6","N_Control_S6")
    MROA_AverageAndSEM(OptoTraces_S6,"MatchedAvg_Opto_S6","MatchedSEM_Opto_S6","N_Opto_S6")
    String/G ImportedCSVPath=csvPath
    String/G ResponsivitySelection=kMROA_ResponsivitySelection
    Variable/G TraceMultiplier=multiplier
    Print "Opto import: CSV rows / cells with all four traces / trace and amplitude multiplier:",nRows,nIncluded,multiplier
    Print "Saved in "+outputFolder+". MatchedAvgAmp contains Opto-Control effects."
    SetDataFolder $oldDF
    return 0
End

Function MROA_FlagAt(Wave flagWave, Variable row)
    if (WaveType(flagWave,1)==2)
        Wave/T textFlag=$GetWavesDataFolder(flagWave,2)
        String value=LowerStr(TrimString(textFlag[row]))
        return cmpstr(value,"true")==0 || cmpstr(value,"1")==0 || cmpstr(value,"1.0")==0
    endif
    return numtype(flagWave[row])==0 && flagWave[row]==1
End

Function MROA_ValidClass(String label)
    return cmpstr(label,"Pos")==0 || cmpstr(label,"Neg")==0 || cmpstr(label,"NS")==0
End

// Valid classifications and finite paired measurements are checked by the caller.
Function MROA_ClassSelected(String first, String sixth, String selection)
    strswitch(selection)
        case "all":
            return 1
        case "pos":
            return cmpstr(first,"Pos")==0
        case "neg":
            return cmpstr(first,"Neg")==0
        case "ns":
            return cmpstr(first,"NS")==0
        case "posneg":
            return cmpstr(first,"Pos")==0 || cmpstr(first,"Neg")==0
        case "poseither":
            return cmpstr(first,"Pos")==0 || cmpstr(sixth,"Pos")==0
        case "negeither":
            return cmpstr(first,"Neg")==0 || cmpstr(sixth,"Neg")==0
    endswitch
    return 0
End

Function MROA_CopyConditions(folderName,field,roiColumn,csvRow,controlOut,optoOut,notes,startTime,timeStep)
    String folderName
    Variable field,roiColumn,csvRow
    Wave controlOut,optoOut
    Wave/T notes
    Variable &startTime,&timeStep
    String tracePath="root:"+PossiblyQuoteName(folderName)+":"+kMROA_TraceWavePrefix+num2istr(round(field))
    Wave/Z sourceTrace=$tracePath
    if (!WaveExists(sourceTrace))
        notes[csvRow]+="Missing "+tracePath+"; "
        return 0
    endif
    if (DimSize(sourceTrace,0)!=2*kMROA_SamplesPerCondition || DimSize(sourceTrace,2)>0)
        notes[csvRow]+="Expected a 366-row, time-by-ROI matrix: "+tracePath+"; "
        return 0
    endif
    if (numtype(roiColumn)!=0 || roiColumn<0 || roiColumn!=round(roiColumn) || roiColumn>=DimSize(sourceTrace,1))
        notes[csvRow]+="ROI column out of range: "+tracePath+"; "
        return 0
    endif
    Variable offset=DimOffset(sourceTrace,0), step=DimDelta(sourceTrace,0)
    if (numtype(startTime)!=0)
        startTime=offset
        timeStep=step
    else
        if (abs(offset-startTime)>1e-8 || abs(step-timeStep)>1e-8)
            notes[csvRow]+="Time-axis mismatch: "+tracePath+"; "
            return 0
        endif
    endif
    controlOut[][csvRow]=sourceTrace[p][roiColumn]
    optoOut[][csvRow]=sourceTrace[p+kMROA_SamplesPerCondition][roiColumn]
    return 1
End

// Cell-level SEM, as in the original importer; LMM statistics remain in Python.
Function MROA_AverageAndSEM(Wave inputWave, String avgName, String semName, String nName)
    Variable nTime = DimSize(inputWave, 0)
    Variable nCells = DimSize(inputWave, 1)
    Make/O/D/N=(nTime) $avgName = NaN
    Make/O/D/N=(nTime) $semName = NaN
    Make/O/I/N=(nTime) $nName = 0
    Wave avgWave = $avgName
    Wave semWave = $semName
    Wave nWave = $nName
    SetScale/P x, DimOffset(inputWave,0), DimDelta(inputWave,0), WaveUnits(inputWave,0), avgWave, semWave, nWave

    Variable pnt, cell, value, total, totalSq, n, variance
    for (pnt = 0; pnt < nTime; pnt += 1)
        total = 0
        totalSq = 0
        n = 0
        for (cell = 0; cell < nCells; cell += 1)
            value = inputWave[pnt][cell]
            if (numtype(value) == 0)
                total += value
                totalSq += value * value
                n += 1
            endif
        endfor

        nWave[pnt] = n
        if (n > 0)
            avgWave[pnt] = total / n
        endif
        if (n > 1)
            variance = (totalSq - total * total / n) / (n - 1)
            semWave[pnt] = sqrt(max(variance, 0) / n)
        endif
    endfor
End


Function MROA_PairedProperty(Wave first, Wave sixth, Wave eligible, String prefix)
    Variable i, j, n = 0, total, totalSq, variance
    for (i = 0; i < numpnts(first); i += 1)
        if (eligible[i] && numtype(first[i]) == 0 && numtype(sixth[i]) == 0)
            n += 1
        endif
    endfor

    Make/O/D/N=(n, 2) $(prefix + "_Values") = NaN
    Make/O/I/N=(n) $(prefix + "_CSVRow")
    Make/O/D/N=(n) $(prefix + "_Change") = NaN
    Make/O/D/N=2 $(prefix + "_Mean") = NaN
    Make/O/D/N=2 $(prefix + "_SEM") = NaN
    Make/O/I/N=2 $(prefix + "_N") = n
    Wave values = $(prefix + "_Values")
    Wave csvRow = $(prefix + "_CSVRow")
    Wave change = $(prefix + "_Change")
    Wave means = $(prefix + "_Mean")
    Wave sems = $(prefix + "_SEM")
    SetDimLabel 1, 0, Session1, values
    SetDimLabel 1, 1, Session6, values
    SetDimLabel 0, 0, Session1, means
    SetDimLabel 0, 1, Session6, means
    SetDimLabel 0, 0, Session1, sems
    SetDimLabel 0, 1, Session6, sems

    j = 0
    for (i = 0; i < numpnts(first); i += 1)
        if (eligible[i] && numtype(first[i]) == 0 && numtype(sixth[i]) == 0)
            values[j][0] = first[i]
            values[j][1] = sixth[i]
            csvRow[j] = i
            change[j] = sixth[i] - first[i]
            j += 1
        endif
    endfor

    for (j = 0; j < 2; j += 1)
        total = 0
        totalSq = 0
        for (i = 0; i < n; i += 1)
            total += values[i][j]
            totalSq += values[i][j]^2
        endfor
        if (n > 0)
            means[j] = total / n
        endif
        if (n > 1)
            variance = max((totalSq - total^2 / n) / (n - 1), 0)
            sems[j] = sqrt(variance / n)
        endif
    endfor
    Print prefix + ": paired cells included = ", n
End



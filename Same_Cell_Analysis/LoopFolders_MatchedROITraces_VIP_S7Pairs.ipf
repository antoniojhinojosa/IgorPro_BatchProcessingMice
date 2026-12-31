// Open the source VIP PXP and run GatherVIPMatchedROITracesS7().
// Select the Python output directory containing S1_vs_S7 and S6_vs_S7.
// Hab and Reward use the same importer. Outputs go under root:MatchedVIPTraces_S7.
// _Pos and _Neg use the first session's class; PairedResponsivity includes all valid pairs.
// AllValidResponsivity includes valid pairs even when individual traces are missing.
// Property means and SEM are across cells. Only traces receive MLSpike scaling.
#pragma TextEncoding = "UTF-8"
#pragma rtGlobals=3

// ============================================================================
// USER CONFIGURATION -- edit values in this block only
// ============================================================================

// CSV expected inside each comparison folder.
StrConstant kV7MRT_CSVFileName = "VIP_matched_cell_states_and_properties.csv"

// Igor trace-wave naming. The FOV number from the CSV is appended to this.
StrConstant kV7MRT_TraceWavePrefix = "QA_Norx2_AvgLoco"

// All imported metadata and generated waves are placed here.
StrConstant kV7MRT_OutputDataFolder = "MatchedVIPTraces_S7"

// Unit conversion. If "MLSpike" occurs in the configured CSV directory or file
// name, spike counts/frame are multiplied by the frame rate to give spikes/s.
// Calcium analyses retain a multiplier of 1.
Constant kV7MRT_AutoDetectMLSpike = 1
StrConstant kV7MRT_MLSpikeNameMarker = "MLSpike"
Constant kV7MRT_FrameRateHz = 6.07
Constant kV7MRT_CalciumMultiplier = 1

// 1 updates existing output waves; 0 stops if the output folder exists.
Constant kV7MRT_OverwriteOutputFolder = 1

// Run from any Igor data folder. Select the parent output directory once.
Function GatherVIPMatchedROITracesS7()
    NewPath/O V7MRTRootPath
    if (V_flag != 0)
        return -1
    endif
    PathInfo V7MRTRootPath
    String diskRoot = S_path
    String outputRoot = "root:" + kV7MRT_OutputDataFolder
    NewDataFolder/O $outputRoot
    Variable status17 = V7MRT_GatherPair(diskRoot, outputRoot, 1)
    Variable status67 = V7MRT_GatherPair(diskRoot, outputRoot, 6)
    if (status17 == 0 && status67 == 0)
        Print "VIP S7 results saved in " + outputRoot
    else
        Print "VIP S7 return codes S1/S7 and S6/S7: ", status17, status67
    endif
    return min(status17, status67)
End

Function V7MRT_GatherPair(String diskRoot, String outputRoot, Variable firstSession)
    String pairName = "S" + num2istr(firstSession) + "_vs_S7"
    String csvDirectory = diskRoot + pairName + ":"
    String basePath = outputRoot + ":" + pairName
    if (DataFolderExists(basePath) && !kV7MRT_OverwriteOutputFolder)
        Print "Stopped: output folder already exists: " + basePath
        return -1
    endif
    NewPath/Q/O V7MRTCSVPath, csvDirectory
    if (V_flag != 0)
        Print "Stopped: CSV directory was not found: " + csvDirectory
        return -1
    endif
    NewDataFolder/O $basePath
    Variable status = V7MRT_GatherVIPGroup(basePath + ":'_Pos'", firstSession, 1, csvDirectory)
    if (status == 0)
        status = V7MRT_GatherVIPGroup(basePath + ":'_Neg'", firstSession, -1, csvDirectory)
    endif
    if (status == 0)
        status = V7MRT_GatherVIPGroup(basePath + ":PairedResponsivity", firstSession, 0, csvDirectory)
    endif
    return status
End

// mode: 1 = starting-session Pos, -1 = starting-session Neg, 0 = all valid pairs for heatmaps.
Function V7MRT_GatherVIPGroup(String outputPath, Variable firstSession, Variable mode, String csvDirectory)
    String firstSuffix = "session" + num2istr(firstSession)
    String firstLabel = "Session" + num2istr(firstSession)
    String firstAllName = "MatchedTraces_" + firstLabel
    String firstAvgName = "MatchedAvg_" + firstLabel
    String firstSEMName = "MatchedSEM_" + firstLabel
    String oldDF = GetDataFolder(1)

    // Reuse folders exactly as in the working S7 procedure.
    NewDataFolder/O $outputPath
    if (!DataFolderExists(outputPath))
        Abort "Could not create destination folder: " + outputPath
    endif
    DFREF destinationDF = $outputPath
    SetDataFolder destinationDF

    SetDataFolder destinationDF
    if (cmpstr(GetDataFolder(1), GetDataFolder(1, destinationDF)) != 0)
        Abort "Destination folder was not selected; CSV import cancelled."
    endif
    LoadWave/Q/O/J/D/W/A/K=0/P=V7MRTCSVPath kV7MRT_CSVFileName
    Variable importedWaveCount = V_flag
    if (importedWaveCount <= 0)
        SetDataFolder oldDF
        Print "Stopped: the CSV could not be imported."
        return -1
    endif

    Wave/T/Z s1Folders = $("" + firstSuffix + "_folder")
    Wave/T/Z s6Folders = session7_folder
    Wave/Z s1FOVs = $("field_number_" + firstSuffix + "")
    Wave/Z s6FOVs = field_number_session7
    Wave/Z s1ROIs = $("roi_data_row_" + firstSuffix + "")
    Wave/Z s6ROIs = roi_data_row_session7

    if (!WaveExists(s1Folders) || !WaveExists(s6Folders) || !WaveExists(s1FOVs) || !WaveExists(s6FOVs) || !WaveExists(s1ROIs) || !WaveExists(s6ROIs))
        SetDataFolder oldDF
        Print "Stopped: one or more required CSV columns were not imported. Check the configuration block."
        return -1
    endif

    Variable nMatches = numpnts(s1FOVs)
    if (nMatches == 0)
        SetDataFolder oldDF
        Print "Stopped: the CSV contains no matched cells."
        return -1
    endif

    Variable nTime = V7MRT_FindTraceLength(s1Folders, s1FOVs, s1ROIs, s6Folders, s6FOVs, s6ROIs)
    if (nTime <= 0)
        SetDataFolder oldDF
        Print "Stopped: no configured trace wave and ROI column could be found."
        return -1
    endif

    Make/O/D/N=(nTime, nMatches) $firstAllName = NaN
    Make/O/D/N=(nTime, nMatches) MatchedTraces_Session7 = NaN
    Make/O/B/U/N=(nMatches) $("TraceFound_" + firstLabel) = 0
    Wave TraceFoundFirst = $("TraceFound_" + firstLabel)
    Make/O/B/U/N=(nMatches) TraceFound_Session7 = 0
    Make/O/T/N=(nMatches) $("TracePath_" + firstLabel) = ""
    Wave/T TracePathFirst = $("TracePath_" + firstLabel)
    Make/O/T/N=(nMatches) TracePath_Session7 = ""
    Make/O/T/N=(nMatches) TraceImportNote = ""

    Wave allS1 = $firstAllName
    Wave allS6 = MatchedTraces_Session7

    // Read explicit labels exported by the updated matching notebook.
    // Main groups use starting-session classification; heatmap includes all valid pairs.
    Wave/T/Z class1 = $("responsivity_class_" + firstSuffix)
    Wave/T/Z class6 = responsivity_class_session7
    Wave/Z ai1 = $("AI_NoOpto_" + firstSuffix)
    Wave/Z amp1 = $("AvgAmp_NoOpto_" + firstSuffix)
    Wave/Z ai6 = AI_NoOpto_session7
    Wave/Z amp6 = AvgAmp_NoOpto_session7

    if (!WaveExists(class1) || !WaveExists(class6))
        SetDataFolder oldDF
        Print "Stopped: required responsivity class columns missing. Use CSV from updated notebook."
        return -1
    endif
    if (!WaveExists(ai1) || !WaveExists(amp1) || !WaveExists(ai6) || !WaveExists(amp6))
        SetDataFolder oldDF
        Print "Stopped: AI or AvgAmp columns are missing."
        return -1
    endif
    if (numpnts(class1) != nMatches || numpnts(class6) != nMatches || numpnts(ai1) != nMatches || numpnts(amp1) != nMatches || numpnts(ai6) != nMatches || numpnts(amp6) != nMatches)
        SetDataFolder oldDF
        Print "Stopped: classification/property columns have inconsistent lengths."
        return -1
    endif

    Make/O/B/U/N=(nMatches) EligibleForTraces = 0
    Make/O/B/U/N=(nMatches) EligibleForAI = 0
    Variable labelRow, validClasses
    for (labelRow = 0; labelRow < nMatches; labelRow += 1)
        validClasses = V7MRT_ValidClass(class1[labelRow]) && V7MRT_ValidClass(class6[labelRow])
        EligibleForTraces[labelRow] = validClasses && (mode == 0 || (mode == 1 && cmpstr(class1[labelRow], "Pos") == 0) || (mode == -1 && cmpstr(class1[labelRow], "Neg") == 0))
        EligibleForAI[labelRow] = EligibleForTraces[labelRow] && cmpstr(class1[labelRow], "NS") != 0 && cmpstr(class6[labelRow], "NS") != 0
        EligibleForAI[labelRow] = EligibleForAI[labelRow] && numtype(ai1[labelRow]) == 0 && numtype(ai6[labelRow]) == 0 && abs(ai1[labelRow]) <= 1 && abs(ai6[labelRow]) <= 1
    endfor

    // AI: starting cohort and responsive S7. Amplitude: starting cohort, including S7 NS.
    // Property eligibility is independent of whether the traces can be loaded.
    if (mode != 0)
        V7MRT_PairedProperty(ai1, ai6, EligibleForAI, "MatchedAI", firstLabel)
        V7MRT_PairedProperty(amp1, amp6, EligibleForTraces, "MatchedAvgAmp", firstLabel)
    endif

    // Responsivity population is independent of trace/property availability.
    // AllValid rows use original CSV row indices, even when a trace is missing.
    Variable nValid = 0, r, c, validIndex = 0
    for (labelRow = 0; labelRow < nMatches; labelRow += 1)
        if (V7MRT_ValidClass(class1[labelRow]) && V7MRT_ValidClass(class6[labelRow]))
            nValid += 1
        endif
    endfor
    Make/O/T/N=(nValid, 2) AllValidResponsivity = ""
    Make/O/I/N=(nValid) AllValidResponsivity_CSVRow
    Make/O/I/N=(3, 3) ResponsivityTransitionCounts = 0
    Make/O/D/N=(3, 2) ResponsivityPercent = NaN
    SetDimLabel 1, 0, $firstLabel, AllValidResponsivity, ResponsivityPercent
    SetDimLabel 1, 1, Session7, AllValidResponsivity, ResponsivityPercent
    for (labelRow = 0; labelRow < nMatches; labelRow += 1)
        if (V7MRT_ValidClass(class1[labelRow]) && V7MRT_ValidClass(class6[labelRow]))
            AllValidResponsivity[validIndex][0] = class1[labelRow]
            AllValidResponsivity[validIndex][1] = class6[labelRow]
            AllValidResponsivity_CSVRow[validIndex] = labelRow
            r = V7MRT_ClassIndex(class1[labelRow])
            c = V7MRT_ClassIndex(class6[labelRow])
            ResponsivityTransitionCounts[r][c] += 1
            validIndex += 1
        endif
    endfor
    SetDimLabel 0, 0, Pos, ResponsivityTransitionCounts, ResponsivityPercent
    SetDimLabel 0, 1, Neg, ResponsivityTransitionCounts, ResponsivityPercent
    SetDimLabel 0, 2, NS, ResponsivityTransitionCounts, ResponsivityPercent
    SetDimLabel 1, 0, Pos, ResponsivityTransitionCounts
    SetDimLabel 1, 1, Neg, ResponsivityTransitionCounts
    SetDimLabel 1, 2, NS, ResponsivityTransitionCounts
    if (nValid > 0)
        for (r = 0; r < 3; r += 1)
            ResponsivityPercent[r][0] = 100 * (ResponsivityTransitionCounts[r][0] + ResponsivityTransitionCounts[r][1] + ResponsivityTransitionCounts[r][2]) / nValid
            ResponsivityPercent[r][1] = 100 * (ResponsivityTransitionCounts[0][r] + ResponsivityTransitionCounts[1][r] + ResponsivityTransitionCounts[2][r]) / nValid
        endfor
    endif

    Make/O/B/U/N=(nMatches) IncludedInAverage = 0
    Variable firstScaleSet = 0
    Variable i, nIncluded = 0, pointIndex, pairedPoints
    for (i = 0; i < nMatches; i += 1)
        if (!EligibleForTraces[i])
            TraceImportNote[i] = "Excluded: Invalid/unknown classification or not in the configured starting cohort."
            continue
        endif

        firstScaleSet = V7MRT_CopyOneTrace(firstSession, i, nTime, s1Folders[i], s1FOVs[i], s1ROIs[i], allS1, TraceFoundFirst, TracePathFirst, TraceImportNote, firstScaleSet)
        firstScaleSet = V7MRT_CopyOneTrace(7, i, nTime, s6Folders[i], s6FOVs[i], s6ROIs[i], allS6, TraceFound_Session7, TracePath_Session7, TraceImportNote, firstScaleSet)

        if (!TraceFoundFirst[i] || !TraceFound_Session7[i])
            allS1[][i] = NaN
            allS6[][i] = NaN
            TraceImportNote[i] += "Excluded from both averages: incomplete trace pair; "
        else
            // At each time point use only values available in BOTH sessions.
            allS1[][i] = (numtype(allS1[p][i]) == 0 && numtype(allS6[p][i]) == 0) ? allS1[p][i] : NaN
            allS6[][i] = (numtype(allS1[p][i]) == 0 && numtype(allS6[p][i]) == 0) ? allS6[p][i] : NaN
            pairedPoints = 0
            for (pointIndex = 0; pointIndex < nTime; pointIndex += 1)
                if (numtype(allS1[pointIndex][i]) == 0 && numtype(allS6[pointIndex][i]) == 0)
                    pairedPoints += 1
                endif
            endfor
            if (pairedPoints > 0)
                IncludedInAverage[i] = 1
                nIncluded += 1
            else
                TraceImportNote[i] += "Excluded: no paired finite trace samples; "
            endif
        endif
    endfor

    // Keep a map from compact trace columns back to original CSV rows.
    Make/O/I/N=(nIncluded) MatchedTrace_CSVRow
    // Compact classification outputs align with retained trace columns.
    Make/O/T/N=(nIncluded, 2) MatchedResponsivity = ""
    Make/O/T/N=(nIncluded) $("MatchedResponsivity_" + firstLabel) = ""
    Wave/T MatchedResponsivityFirst = $("MatchedResponsivity_" + firstLabel)
    Make/O/T/N=(nIncluded) MatchedResponsivity_Session7 = ""
    SetDimLabel 1, 0, $firstLabel, MatchedResponsivity
    SetDimLabel 1, 1, Session7, MatchedResponsivity
    Variable compactIndex = 0
    for (i = 0; i < nMatches; i += 1)
        if (IncludedInAverage[i])
            MatchedTrace_CSVRow[compactIndex] = i
            MatchedResponsivity[compactIndex][0] = class1[i]
            MatchedResponsivity[compactIndex][1] = class6[i]
            MatchedResponsivityFirst[compactIndex] = class1[i]
            MatchedResponsivity_Session7[compactIndex] = class6[i]
            compactIndex += 1
        endif
    endfor

    // Physically remove excluded cell columns, working backwards.
    // Metadata waves retain their original CSV-row indexing.
    for (i = nMatches - 1; i >= 0; i -= 1)
        if (!IncludedInAverage[i])
            DeletePoints/M=1 i, 1, allS1, allS6
        endif
    endfor

    Variable traceMultiplier = V7MRT_GetTraceMultiplier(csvDirectory)
    allS1 *= traceMultiplier
    allS6 *= traceMultiplier

    V7MRT_AverageAndSEM(allS1, firstAvgName, firstSEMName, "N_PerTimepoint_" + firstLabel)
    V7MRT_AverageAndSEM(allS6, "MatchedAvg_Session7", "MatchedSEM_Session7", "N_PerTimepoint_Session7")

    Wave avgS1 = $firstAvgName
    Wave avgS6 = MatchedAvg_Session7
    Wave semS1 = $firstSEMName
    Wave semS6 = MatchedSEM_Session7
    SetScale/P x, DimOffset(allS1, 0), DimDelta(allS1, 0), WaveUnits(allS1, 0), avgS1, semS1
    SetScale/P x, DimOffset(allS6, 0), DimDelta(allS6, 0), WaveUnits(allS6, 0), avgS6, semS6

    String cohortName = SelectString(mode == 0, SelectString(mode == 1, "Neg", "Pos"), "All valid")
    Printf "S%d vs S7, %s: %d paired traces\r", firstSession, cohortName, nIncluded

    SetDataFolder oldDF
    return 0
End


// Chooses the unit conversion from the configured analysis/file name.
Function V7MRT_GetTraceMultiplier(String csvDirectory)
    String configuredName = csvDirectory + kV7MRT_CSVFileName
    if (kV7MRT_AutoDetectMLSpike && strsearch(configuredName, kV7MRT_MLSpikeNameMarker, 0) >= 0)
        return kV7MRT_FrameRateHz
    endif
    return kV7MRT_CalciumMultiplier
End


// Finds the trace length from the first valid starting session or S7 entry.
Function V7MRT_FindTraceLength(Wave/T s1Folders, Wave s1FOVs, Wave s1ROIs, Wave/T s6Folders, Wave s6FOVs, Wave s6ROIs)
    Variable i
    for (i = 0; i < numpnts(s1FOVs); i += 1)
        String path1 = V7MRT_TracePath(s1Folders[i], s1FOVs[i])
        Wave/Z trace1 = $path1
        if (WaveExists(trace1) && s1ROIs[i] >= 0 && s1ROIs[i] < DimSize(trace1, 1))
            return DimSize(trace1, 0)
        endif

        String path6 = V7MRT_TracePath(s6Folders[i], s6FOVs[i])
        Wave/Z trace6 = $path6
        if (WaveExists(trace6) && s6ROIs[i] >= 0 && s6ROIs[i] < DimSize(trace6, 1))
            return DimSize(trace6, 0)
        endif
    endfor
    return -1
End


// Copies one ROI column. Missing waves, invalid columns, and length mismatches
// remain NaN and are documented in TraceImportNote.
Function V7MRT_CopyOneTrace(sessionNumber, matchIndex, nTime, folderName, fovNumber, roiColumn, outputWave, foundWave, pathWave, noteWave, firstScaleSet)
    Variable sessionNumber, matchIndex, nTime, fovNumber, roiColumn, firstScaleSet
    String folderName
    Wave outputWave, foundWave
    Wave/T pathWave, noteWave

    String tracePath = V7MRT_TracePath(folderName, fovNumber)
    pathWave[matchIndex] = tracePath
    Wave/Z sourceTrace = $tracePath

    if (!WaveExists(sourceTrace))
        noteWave[matchIndex] += "S" + num2istr(sessionNumber) + ": wave missing; "
        return firstScaleSet
    endif
    if (DimSize(sourceTrace, 0) != nTime)
        noteWave[matchIndex] += "S" + num2istr(sessionNumber) + ": trace length mismatch; "
        return firstScaleSet
    endif
    if (roiColumn < 0 || roiColumn >= DimSize(sourceTrace, 1))
        noteWave[matchIndex] += "S" + num2istr(sessionNumber) + ": ROI column out of range; "
        return firstScaleSet
    endif

    outputWave[][matchIndex] = sourceTrace[p][roiColumn]
    foundWave[matchIndex] = 1

    if (!firstScaleSet)
        SetScale/P x, DimOffset(sourceTrace, 0), DimDelta(sourceTrace, 0), WaveUnits(sourceTrace, 0), outputWave
        firstScaleSet = 1
    else
        SetScale/P x, DimOffset(sourceTrace, 0), DimDelta(sourceTrace, 0), WaveUnits(sourceTrace, 0), outputWave
    endif
    return firstScaleSet
End


// Calculates the mean and sample SEM at every time point, ignoring NaNs.
Function V7MRT_AverageAndSEM(Wave inputWave, String avgName, String semName, String nName)
    Variable nTime = DimSize(inputWave, 0)
    Variable nCells = DimSize(inputWave, 1)
    Make/O/D/N=(nTime) $avgName = NaN
    Make/O/D/N=(nTime) $semName = NaN
    Make/O/I/N=(nTime) $nName = 0
    Wave avgWave = $avgName
    Wave semWave = $semName
    Wave nWave = $nName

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


Function/S V7MRT_TracePath(String folderName, Variable fovNumber)
    return "root:" + folderName + ":" + kV7MRT_TraceWavePrefix + num2istr(round(fovNumber))
End


// Each property uses its explicit eligibility mask and finite values in BOTH sessions.
// Values: rows = cells, column 0 = starting session, column 1 = S7.
// CSVRow records the original zero-based CSV data-row index.
// Mean, SEM and N: point 0 = starting session, point 1 = S7.
// SEM describes variation across cells, not across animals.
Function V7MRT_PairedProperty(Wave first, Wave sixth, Wave eligible, String prefix, String firstLabel)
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
    SetDimLabel 1, 0, $firstLabel, values
    SetDimLabel 1, 1, Session7, values
    SetDimLabel 0, 0, $firstLabel, means
    SetDimLabel 0, 1, Session7, means
    SetDimLabel 0, 0, $firstLabel, sems
    SetDimLabel 0, 1, Session7, sems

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
End


// Invalid / missing classifications never count as NS.
Function V7MRT_ValidClass(String label)
    return cmpstr(label, "Pos") == 0 || cmpstr(label, "Neg") == 0 || cmpstr(label, "NS") == 0
End

// Index order for counts and percentage waves: Pos, Neg, NS.
Function V7MRT_ClassIndex(String label)
    if (cmpstr(label, "Pos") == 0)
        return 0
    elseif (cmpstr(label, "Neg") == 0)
        return 1
    elseif (cmpstr(label, "NS") == 0)
        return 2
    endif
    return -1
End

#pragma TextEncoding = "UTF-8"
#pragma rtGlobals=3

// Run BuildMatchedRasters(). Originals are never modified.
// Input dimensions: rows=time, columns=matched cells.
// Set kMRS_RewardMode below: reward keeps rows 0..120; habituation keeps 30..150.
// Both retain 121 points and reset x=0.
// Order: S1 Neg, NS, Pos; within each group earliest S1 maximum first.
// smooth 6 is applied separately to each trimmed ROI in each session.
// Both sessions share one divisor: max(abs(S1), abs(S6)) over all 121
// smoothed points. This rescales without subtracting baseline.
// Peak search uses x=6..15 on the TRIMMED, RESET time axis.
// For Neg cells this is the maximum, NOT the suppression minimum.
// Undefined peaks sort last within their category. Ties retain input order.
// S1 and S6 are sorted INDEPENDENTLY by their own class and peak time.
// Rows in the two displayed rasters do NOT correspond to the same cell.
// Shared per-cell S1/S6 normalization is applied BEFORE independent sorting.
// RasterS6_InS1Order preserves the cell-aligned alternative for reference.

// USER SETTING: 1 = reward (skip 0 rows); 0 = habituation (skip 30 rows).
Constant kMRS_RewardMode = 0
// Sessions represented by the first and second trace matrices.
Constant kMRS_FirstSession = 1
Constant kMRS_SecondSession = 6
// Output names use the selected session numbers automatically.
// Actual session numbers are also recorded in RasterSessionNumbers.

Function BuildMatchedRasters()
    String oldDF = GetDataFolder(1)
    String kMRS_SourceFolder = oldDF
    String sourceDF = kMRS_SourceFolder
    String firstLabel = "S" + num2istr(kMRS_FirstSession)
    String secondLabel = "S" + num2istr(kMRS_SecondSession)
    String destDF = sourceDF + "RasterSorted"
    Variable firstRow = kMRS_RewardMode ? 0 : 30
    Variable keepRows = 121
    Variable peakStart = 6, peakEnd = 15
    Variable gapColumns = 8  // Width of each white separation; edit here.

    Wave/Z s1 = $(sourceDF + "MatchedTraces_Session" + num2istr(kMRS_FirstSession))
    Wave/Z s6 = $(sourceDF + "MatchedTraces_Session" + num2istr(kMRS_SecondSession))
    Wave/T/Z labels1 = $(sourceDF + "MatchedResponsivity_Session" + num2istr(kMRS_FirstSession))
    Wave/T/Z labels6 = $(sourceDF + "MatchedResponsivity_Session" + num2istr(kMRS_SecondSession))
    if (!WaveExists(s1) || !WaveExists(s6) || !WaveExists(labels1) || !WaveExists(labels6))
        Abort "Missing traces or classification waves for selected sessions in " + sourceDF
    endif

    Variable nCells = DimSize(s1, 1)
    if (nCells <= 0 || DimSize(s6, 1) != nCells)
        Abort "Trace waves must have the same nonzero number of ROI columns."
    endif
    if (numpnts(labels1) != nCells || numpnts(labels6) != nCells)
        Abort "Classification lengths must equal the number of trace columns."
    endif
    if (DimSize(s1, 0) < firstRow + keepRows || DimSize(s6, 0) < firstRow + keepRows)
        Abort "Trace waves are too short: need " + num2istr(firstRow + keepRows) + " rows for the selected mode."
    endif
    Variable delta = DimDelta(s1, 0)
    if (delta <= 0 || abs(DimDelta(s6, 0) - delta) > 1e-9)
        Abort "S1 and S6 must have the same positive time step."
    endif
    if ((keepRows - 1)*delta < peakEnd)
        Abort "The trimmed time axis does not reach x=15. Check the trace time scaling."
    endif

    Variable i, category
    for (i = 0; i < nCells; i += 1)
        category = min(MRS_Category(labels1[i]), MRS_Category(labels6[i]))
        if (category < 0)
            Abort "Both session classifications must be Neg, NS or Pos for every retained ROI."
        endif
    endfor

    if (kMRS_FirstSession == kMRS_SecondSession)
        Abort "Choose two different sessions."
    endif
    NewDataFolder/O $destDF
    SetDataFolder $destDF
    Make/O/I/N=2 RasterSessionNumbers
    RasterSessionNumbers[0] = kMRS_FirstSession
    RasterSessionNumbers[1] = kMRS_SecondSession
    Duplicate/O/R=[firstRow, firstRow + keepRows - 1][] s1, $MRS_OutputName("RasterTrim_S1")
    Wave RasterTrim_S1 = $MRS_OutputName("RasterTrim_S1")
    Duplicate/O/R=[firstRow, firstRow + keepRows - 1][] s6, $MRS_OutputName("RasterTrim_S6")
    Wave RasterTrim_S6 = $MRS_OutputName("RasterTrim_S6")
    SetScale/P x, 0, delta, "s", RasterTrim_S1, RasterTrim_S6
    SetScale/P y, 0, 1, "", RasterTrim_S1, RasterTrim_S6

    // Smooth each ROI independently; never smooth across the cell axis.
    Duplicate/O RasterTrim_S1, $MRS_OutputName("RasterSmooth_S1")
    Wave RasterSmooth_S1 = $MRS_OutputName("RasterSmooth_S1")
    Duplicate/O RasterTrim_S6, $MRS_OutputName("RasterSmooth_S6")
    Wave RasterSmooth_S6 = $MRS_OutputName("RasterSmooth_S6")
    Duplicate/O RasterTrim_S1, $MRS_OutputName("RasterNorm_S1")
    Wave RasterNorm_S1 = $MRS_OutputName("RasterNorm_S1")
    Duplicate/O RasterTrim_S6, $MRS_OutputName("RasterNorm_S6")
    Wave RasterNorm_S6 = $MRS_OutputName("RasterNorm_S6")
    Make/O/D/N=(nCells) NormFactor_OriginalOrder = NaN
    Make/O/B/U/N=(nCells) NormalizationApplied = 0
    Variable maxAbs1, maxAbs6, normFactor
    for (i = 0; i < nCells; i += 1)
        Duplicate/FREE/R=[][i] RasterTrim_S1, smooth1
        Duplicate/FREE/R=[][i] RasterTrim_S6, smooth6
        Redimension/N=(keepRows) smooth1, smooth6
        SetScale/P x, 0, delta, "s", smooth1, smooth6
        smooth 6, smooth1
        smooth 6, smooth6
        RasterSmooth_S1[][i] = smooth1[p]
        RasterSmooth_S6[][i] = smooth6[p]

        // Absolute maximum means the largest magnitude, preserving signs.
        WaveStats/Q smooth1
        maxAbs1 = (numtype(V_min) == 0) ? max(abs(V_min), abs(V_max)) : NaN
        WaveStats/Q smooth6
        maxAbs6 = (numtype(V_min) == 0) ? max(abs(V_min), abs(V_max)) : NaN
        normFactor = NaN
        if (numtype(maxAbs1) == 0 && numtype(maxAbs6) == 0)
            normFactor = max(maxAbs1, maxAbs6)
        endif
        NormFactor_OriginalOrder[i] = normFactor
        if (numtype(normFactor) == 0 && normFactor > 0)
            RasterNorm_S1[][i] = smooth1[p] / normFactor
            RasterNorm_S6[][i] = smooth6[p] / normFactor
            NormalizationApplied[i] = 1
        else
            // Keep smoothed values if no positive finite divisor exists.
            RasterNorm_S1[][i] = smooth1[p]
            RasterNorm_S6[][i] = smooth6[p]
        endif
    endfor

    Make/O/D/N=(nCells) $MRS_OutputName("PeakTime_S1_OriginalOrder") = NaN
    Wave PeakTime_S1_OriginalOrder = $MRS_OutputName("PeakTime_S1_OriginalOrder")
    Make/O/I/N=(nCells) $MRS_OutputName("SortIndex_S1")
    Wave SortIndex_S1 = $MRS_OutputName("SortIndex_S1")
    Make/FREE/I/N=(nCells) groupKey
    Make/FREE/D/N=(nCells) peakKey
    Variable peakTime
    for (i = 0; i < nCells; i += 1)
        Duplicate/FREE/R=[][i] RasterSmooth_S1, roiTrace
        Redimension/N=(keepRows) roiTrace
        SetScale/P x, 0, delta, "s", roiTrace
        WaveStats/Q/R=(peakStart, peakEnd) roiTrace
        peakTime = V_maxloc
        if (numtype(V_max) != 0 || numtype(peakTime) != 0)
            peakTime = NaN
        endif
        PeakTime_S1_OriginalOrder[i] = peakTime
        groupKey[i] = MRS_Category(labels1[i])
        peakKey[i] = (numtype(peakTime) == 0) ? peakTime : Inf
        SortIndex_S1[i] = i
    endfor

    // Stable insertion sort: category first, peak time second.
    Variable j, moving, previous
    for (i = 1; i < nCells; i += 1)
        moving = SortIndex_S1[i]
        j = i - 1
        do
            if (j < 0)
                break
            endif
            previous = SortIndex_S1[j]
            if (groupKey[previous] < groupKey[moving])
                break
            endif
            if (groupKey[previous] == groupKey[moving] && peakKey[previous] <= peakKey[moving])
                break
            endif
            SortIndex_S1[j + 1] = previous
            j -= 1
        while (1)
        SortIndex_S1[j + 1] = moving
    endfor

    // Build a separate S6 ordering using S6 labels and S6 smoothed peaks.
    Make/O/D/N=(nCells) $MRS_OutputName("PeakTime_S6_OriginalOrder") = NaN
    Wave PeakTime_S6_OriginalOrder = $MRS_OutputName("PeakTime_S6_OriginalOrder")
    Make/O/I/N=(nCells) $MRS_OutputName("SortIndex_S6")
    Wave SortIndex_S6 = $MRS_OutputName("SortIndex_S6")
    Make/FREE/I/N=(nCells) groupKey6
    Make/FREE/D/N=(nCells) peakKey6
    for (i = 0; i < nCells; i += 1)
        Duplicate/FREE/R=[][i] RasterSmooth_S6, roiTrace6
        Redimension/N=(keepRows) roiTrace6
        SetScale/P x, 0, delta, "s", roiTrace6
        WaveStats/Q/R=(peakStart, peakEnd) roiTrace6
        peakTime = V_maxloc
        if (numtype(V_max) != 0 || numtype(peakTime) != 0)
            peakTime = NaN
        endif
        PeakTime_S6_OriginalOrder[i] = peakTime
        groupKey6[i] = MRS_Category(labels6[i])
        peakKey6[i] = (numtype(peakTime) == 0) ? peakTime : Inf
        SortIndex_S6[i] = i
    endfor
    for (i = 1; i < nCells; i += 1)
        moving = SortIndex_S6[i]
        j = i - 1
        do
            if (j < 0)
                break
            endif
            previous = SortIndex_S6[j]
            if (groupKey6[previous] < groupKey6[moving])
                break
            endif
            if (groupKey6[previous] == groupKey6[moving] && peakKey6[previous] <= peakKey6[moving])
                break
            endif
            SortIndex_S6[j + 1] = previous
            j -= 1
        while (1)
        SortIndex_S6[j + 1] = moving
    endfor

    Duplicate/O RasterNorm_S1, $MRS_OutputName("RasterSorted_S1")
    Wave RasterSorted_S1 = $MRS_OutputName("RasterSorted_S1")
    Duplicate/O RasterNorm_S6, $MRS_OutputName("RasterSorted_S6")
    Wave RasterSorted_S6 = $MRS_OutputName("RasterSorted_S6")
    RasterSorted_S1[][] = RasterNorm_S1[p][SortIndex_S1[q]]
    RasterSorted_S6[][] = RasterNorm_S6[p][SortIndex_S6[q]]
    Duplicate/O RasterNorm_S6, $MRS_OutputName("RasterS6_InS1Order")
    Wave RasterS6_InS1Order = $MRS_OutputName("RasterS6_InS1Order")
    RasterS6_InS1Order[][] = RasterNorm_S6[p][SortIndex_S1[q]]

    // RasterResponsivity keeps paired labels in S1 order for compatibility.
    // These two vectors align with each independently sorted raster.
    Make/O/T/N=(nCells) $MRS_OutputName("RasterClass_S1"), $MRS_OutputName("RasterClass_S6")
    Wave/T RasterClass_S1 = $MRS_OutputName("RasterClass_S1")
    Wave/T RasterClass_S6 = $MRS_OutputName("RasterClass_S6")
    RasterClass_S1[] = labels1[SortIndex_S1[p]]
    RasterClass_S6[] = labels6[SortIndex_S6[p]]
    Make/O/D/N=(nCells) $MRS_OutputName("RasterNormFactor_S6"), $MRS_OutputName("RasterPeakTime_S6")
    Wave RasterNormFactor_S6 = $MRS_OutputName("RasterNormFactor_S6")
    Wave RasterPeakTime_S6 = $MRS_OutputName("RasterPeakTime_S6")
    RasterNormFactor_S6[] = NormFactor_OriginalOrder[SortIndex_S6[p]]
    RasterPeakTime_S6[] = PeakTime_S6_OriginalOrder[SortIndex_S6[p]]
    Make/O/T/N=(nCells, 2) RasterResponsivity
    SetDimLabel 1, 0, $firstLabel, RasterResponsivity
    SetDimLabel 1, 1, $secondLabel, RasterResponsivity
    RasterResponsivity[][0] = labels1[SortIndex_S1[p]]
    RasterResponsivity[][1] = labels6[SortIndex_S1[p]]
    Make/O/D/N=(nCells) RasterNormFactor
    RasterNormFactor[] = NormFactor_OriginalOrder[SortIndex_S1[p]]
    Make/O/D/N=(nCells) $MRS_OutputName("RasterPeakTime_S1")
    Wave RasterPeakTime_S1 = $MRS_OutputName("RasterPeakTime_S1")
    RasterPeakTime_S1[] = PeakTime_S1_OriginalOrder[SortIndex_S1[p]]

    // Preserve a link to the original matched-cell CSV, when available.
    Wave/Z csvRows = $(sourceDF + "MatchedTrace_CSVRow")
    // Existing CSV-row waves are updated in place below.
    if (WaveExists(csvRows))
        if (numpnts(csvRows) == nCells)
            Make/O/I/N=(nCells) RasterCSVRow
            RasterCSVRow[] = csvRows[SortIndex_S1[p]]
            Make/O/I/N=(nCells) $MRS_OutputName("RasterCSVRow_S6")
            Wave RasterCSVRow_S6 = $MRS_OutputName("RasterCSVRow_S6")
            RasterCSVRow_S6[] = csvRows[SortIndex_S6[p]]
        endif
    endif

    Make/O/I/N=3 $MRS_OutputName("S1_CategoryCounts") = 0
    Wave S1_CategoryCounts = $MRS_OutputName("S1_CategoryCounts")
    SetDimLabel 0, 0, Neg, S1_CategoryCounts
    SetDimLabel 0, 1, NS, S1_CategoryCounts
    SetDimLabel 0, 2, Pos, S1_CategoryCounts
    for (i = 0; i < nCells; i += 1)
        S1_CategoryCounts[groupKey[i]] += 1
    endfor

    Duplicate/O S1_CategoryCounts, $MRS_OutputName("S6_CategoryCounts")
    Wave S6_CategoryCounts = $MRS_OutputName("S6_CategoryCounts")
    S6_CategoryCounts = 0
    for (i = 0; i < nCells; i += 1)
        S6_CategoryCounts[groupKey6[i]] += 1
    endfor

    // Pos-only overlays: x=peak time (s), y=cell row in the raster.
    Variable nPos1 = S1_CategoryCounts[2], nPos6 = S6_CategoryCounts[2]
    Variable posStart1 = nCells - nPos1, posStart6 = nCells - nPos6
    Make/O/D/N=(nPos1) $MRS_OutputName("PosPeakTime_S1"), $MRS_OutputName("PosRasterRow_S1")
    Wave PosPeakTime_S1 = $MRS_OutputName("PosPeakTime_S1")
    Wave PosRasterRow_S1 = $MRS_OutputName("PosRasterRow_S1")
    Make/O/D/N=(nPos6) $MRS_OutputName("PosPeakTime_S6"), $MRS_OutputName("PosRasterRow_S6")
    Wave PosPeakTime_S6 = $MRS_OutputName("PosPeakTime_S6")
    Wave PosRasterRow_S6 = $MRS_OutputName("PosRasterRow_S6")
    PosPeakTime_S1[] = RasterPeakTime_S1[posStart1 + p]
    PosRasterRow_S1[] = posStart1 + p
    PosPeakTime_S6[] = RasterPeakTime_S6[posStart6 + p]
    PosRasterRow_S6[] = posStart6 + p

    // Keep S1 peak times unchanged; map its relative Pos ranks onto S6 rows.
    // This is a distribution reference, NOT a matched-cell trajectory.
    Duplicate/O PosPeakTime_S1, $MRS_OutputName("PosPeakTime_S1RefOnS6")
    Wave PosPeakTime_S1RefOnS6 = $MRS_OutputName("PosPeakTime_S1RefOnS6")
    Make/O/D/N=(nPos1) $MRS_OutputName("PosRasterRow_S1RefOnS6") = NaN
    Wave PosRasterRow_S1RefOnS6 = $MRS_OutputName("PosRasterRow_S1RefOnS6")
    if (nPos1 > 1 && nPos6 > 0)
        PosRasterRow_S1RefOnS6[] = posStart6 + p * (nPos6 - 1) / (nPos1 - 1)
    elseif (nPos1 == 1 && nPos6 > 0)
        PosRasterRow_S1RefOnS6[0] = posStart6 + (nPos6 - 1) / 2
    endif

    // Display-only copies: insert later gap first to preserve earlier indices.
    // Cell-only sorted waves and metadata remain unchanged.
    Duplicate/O RasterSorted_S1, $MRS_OutputName("RasterDisplay_S1")
    Wave RasterDisplay_S1 = $MRS_OutputName("RasterDisplay_S1")
    Duplicate/O RasterSorted_S6, $MRS_OutputName("RasterDisplay_S6")
    Wave RasterDisplay_S6 = $MRS_OutputName("RasterDisplay_S6")
    InsertPoints/M=1/V=1 (S1_CategoryCounts[0] + S1_CategoryCounts[1]), gapColumns, RasterDisplay_S1
    InsertPoints/M=1/V=1 (S1_CategoryCounts[0]), gapColumns, RasterDisplay_S1
    InsertPoints/M=1/V=1 (S6_CategoryCounts[0] + S6_CategoryCounts[1]), gapColumns, RasterDisplay_S6
    InsertPoints/M=1/V=1 (S6_CategoryCounts[0]), gapColumns, RasterDisplay_S6

    // Every Pos row follows both gaps, including the scaled S1 reference.
    PosRasterRow_S1 += 2 * gapColumns
    PosRasterRow_S6 += 2 * gapColumns
    PosRasterRow_S1RefOnS6 += 2 * gapColumns

    // Display-column maps: -1 denotes a gap, otherwise original trace-column ID.
    Make/O/I/N=(nCells) $MRS_OutputName("DisplayOriginalColumn_S1"), $MRS_OutputName("DisplayOriginalColumn_S6")
    Wave DisplayOriginalColumn_S1 = $MRS_OutputName("DisplayOriginalColumn_S1")
    Wave DisplayOriginalColumn_S6 = $MRS_OutputName("DisplayOriginalColumn_S6")
    DisplayOriginalColumn_S1[] = SortIndex_S1[p]
    DisplayOriginalColumn_S6[] = SortIndex_S6[p]
    Make/O/T/N=(nCells) $MRS_OutputName("DisplayClass_S1"), $MRS_OutputName("DisplayClass_S6")
    Wave/T DisplayClass_S1 = $MRS_OutputName("DisplayClass_S1")
    Wave/T DisplayClass_S6 = $MRS_OutputName("DisplayClass_S6")
    DisplayClass_S1[] = RasterClass_S1[p]
    DisplayClass_S6[] = RasterClass_S6[p]
    InsertPoints/V=-1 (S1_CategoryCounts[0] + S1_CategoryCounts[1]), gapColumns, DisplayOriginalColumn_S1
    InsertPoints/V=-1 (S1_CategoryCounts[0]), gapColumns, DisplayOriginalColumn_S1
    InsertPoints/V=-1 (S6_CategoryCounts[0] + S6_CategoryCounts[1]), gapColumns, DisplayOriginalColumn_S6
    InsertPoints/V=-1 (S6_CategoryCounts[0]), gapColumns, DisplayOriginalColumn_S6
    Variable displayRow, originalColumn
    Redimension/N=(nCells + 2 * gapColumns) DisplayClass_S1, DisplayClass_S6
    for (displayRow = 0; displayRow < nCells + 2 * gapColumns; displayRow += 1)
        originalColumn = DisplayOriginalColumn_S1[displayRow]
        if (originalColumn < 0)
            DisplayClass_S1[displayRow] = "Gap"
        else
            DisplayClass_S1[displayRow] = labels1[originalColumn]
        endif
        originalColumn = DisplayOriginalColumn_S6[displayRow]
        if (originalColumn < 0)
            DisplayClass_S6[displayRow] = "Gap"
        else
            DisplayClass_S6[displayRow] = labels6[originalColumn]
        endif
    endfor

    // Shared intensity limits make the S1/S6 images directly comparable.
    WaveStats/Q RasterSorted_S1
    Variable colorMin = V_min, colorMax = V_max
    WaveStats/Q RasterSorted_S6
    if (numtype(colorMin) != 0)
        colorMin = V_min
        colorMax = V_max
    elseif (numtype(V_min) == 0)
        colorMin = min(colorMin, V_min)
        colorMax = max(colorMax, V_max)
    endif
    if (numtype(colorMin) == 0 && numtype(colorMax) == 0)
        // Normalized values are within [-1,1]. Put 1 at the white endpoint.
        colorMax = 1
        colorMin = min(colorMin, 0)
        DoWindow/K MatchedRasterS1
        Display/N=MatchedRasterS1/W=(50,100,650,420)/K=1
        AppendImage/T RasterDisplay_S1
        ModifyImage $MRS_OutputName("RasterDisplay_S1") ctab={colorMin,colorMax,Grays,0}
        SetAxis/A/R left
        Label top "Time (s)"
        Label left "Matched ROI (" + firstLabel + " order)"
        if (nPos1 > 0)
            AppendToGraph/T PosRasterRow_S1 vs PosPeakTime_S1
            ModifyGraph rgb($MRS_OutputName("PosRasterRow_S1"))=(65535,0,0), lsize($MRS_OutputName("PosRasterRow_S1"))=2
        endif

        DoWindow/K MatchedRasterS6
        Display/N=MatchedRasterS6/W=(680,100,1280,420)/K=1
        AppendImage/T RasterDisplay_S6
        ModifyImage $MRS_OutputName("RasterDisplay_S6") ctab={colorMin,colorMax,Grays,0}
        SetAxis/A/R left
        Label top "Time (s)"
        Label left "Matched ROI (independent " + secondLabel + " order)"
        if (nPos6 > 0)
            AppendToGraph/T PosRasterRow_S6 vs PosPeakTime_S6
            ModifyGraph rgb($MRS_OutputName("PosRasterRow_S6"))=(0,20000,65535), lsize($MRS_OutputName("PosRasterRow_S6"))=2
            if (nPos1 > 0)
                AppendToGraph/T PosRasterRow_S1RefOnS6 vs PosPeakTime_S1RefOnS6
                ModifyGraph rgb($MRS_OutputName("PosRasterRow_S1RefOnS6"))=(65535,0,0), lsize($MRS_OutputName("PosRasterRow_S1RefOnS6"))=2, lstyle($MRS_OutputName("PosRasterRow_S1RefOnS6"))=3
            endif
        endif
    endif

    Print "Reward mode (1=reward, 0=habituation): ", kMRS_RewardMode, "; first retained row: ", firstRow
    Print "Smoothed with smooth 6; shared S1/S6 absolute-maximum normalization over all trimmed points."
    Print "ROIs successfully normalized: ", sum(NormalizationApplied)
    Print "Sorted matched ROIs: ", nCells
    Print firstLabel + " Neg / NS / Pos counts: ", S1_CategoryCounts[0], S1_CategoryCounts[1], S1_CategoryCounts[2]
    Print secondLabel + " Neg / NS / Pos counts: ", S6_CategoryCounts[0], S6_CategoryCounts[1], S6_CategoryCounts[2]
    Print "Displayed rasters are independently sorted; equal row positions do not imply cell identity."
    Print "White gap columns per boundary: ", gapColumns
    Print "Graphs display RasterDisplay_S1/S6; RasterSorted_S1/S6 remain cell-only."
    Print "Selected sessions: ", kMRS_FirstSession, kMRS_SecondSession
    Print "Saved in " + destDF
    SetDataFolder oldDF
End

Function MRS_Category(String label)
    if (cmpstr(label, "Neg") == 0)
        return 0
    elseif (cmpstr(label, "NS") == 0)
        return 1
    elseif (cmpstr(label, "Pos") == 0)
        return 2
    endif
    return -1
End

// Resolve historical internal aliases to actual selected session numbers.
Function/S MRS_OutputName(String baseName)
    String result = ReplaceString("S1", baseName, "FIRSTTOKEN")
    result = ReplaceString("S6", result, "S" + num2istr(kMRS_SecondSession))
    return ReplaceString("FIRSTTOKEN", result, "S" + num2istr(kMRS_FirstSession))
End

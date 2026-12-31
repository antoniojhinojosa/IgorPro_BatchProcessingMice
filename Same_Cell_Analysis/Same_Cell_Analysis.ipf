#pragma TextEncoding = "UTF-8"
#pragma rtGlobals=3				// Use modern global access method and strict wave access
#pragma DefaultTab={3,20,4}		// Set default tab width in Igor Pro 9 and later

// ============================================================
// S1-S6 image alignment tool - Version 3
//
// - S1 = magenta
// - S6 = green, semi-transparent (alpha = 160)
// - Fixed S1 viewport
// - Drag S6 directly with mouse
// - X/Y controls retained for fine adjustment
// ============================================================


Macro StartCellAlignment()

    // --------------------------------------------------------
    // Working copies - originals remain untouched
    // --------------------------------------------------------

    Duplicate/O ori_00001_AvgS1, Align_S1
    Duplicate/O ori_00001_AvgS6, Align_S6

    // Translation in PIXELS
    Variable/G gAlignX = 0
    Variable/G gAlignY = 0

    // Original coordinate scaling of S6
    Variable/G gS6x0  = DimOffset(Align_S6,0)
    Variable/G gS6dx  = DimDelta(Align_S6,0)
    Variable/G gS6y0  = DimOffset(Align_S6,1)
    Variable/G gS6dy  = DimDelta(Align_S6,1)

    // Variables used while dragging
    Variable/G gDragging = 0
    Variable/G gDragStartX
    Variable/G gDragStartY
    Variable/G gDragStartShiftX
    Variable/G gDragStartShiftY

    // --------------------------------------------------------
    // Make S6 RGBA
    // --------------------------------------------------------

    Variable nx = DimSize(Align_S6,0)
    Variable ny = DimSize(Align_S6,1)

    Make/O/B/U/N=(nx,ny,4) Align_S6_RGBA

    WaveStats/Q Align_S6

    Variable zMin = V_min
    Variable zMax = V_max

    Align_S6_RGBA[][][0] = 0

    Align_S6_RGBA[][][1] = \
        255*(Align_S6[p][q]-zMin)/(zMax-zMin)

    Align_S6_RGBA[][][2] = 0

    // Your preferred transparency
    Align_S6_RGBA[][][3] = 160

    // Copy S6 coordinate scaling
    SetScale/P x, gS6x0, gS6dx, "", Align_S6_RGBA
    SetScale/P y, gS6y0, gS6dy, "", Align_S6_RGBA


    // --------------------------------------------------------
    // Display
    // --------------------------------------------------------

    DoWindow/K CellAlignment

    Display/N=CellAlignment
    AppendImage Align_S1
    AppendImage Align_S6_RGBA

    ModifyImage Align_S1 ctab={*,*,Magenta,0}

    // Preserve pixel geometry
    ModifyGraph width={Plan,1,bottom,left}

    // Force graph to update before reading its axis ranges
    DoUpdate

    // --------------------------------------------------------
    // LOCK VIEWPORT TO ORIGINAL S1 IMAGE
    //
    // Important: once S6 moves, Igor must NOT autoscale.
    // --------------------------------------------------------

    GetAxis/Q bottom
    Variable/G gViewXmin = V_min
    Variable/G gViewXmax = V_max

    GetAxis/Q left
    Variable/G gViewYmin = V_min
    Variable/G gViewYmax = V_max

    SetAxis bottom, gViewXmin, gViewXmax
    SetAxis left,   gViewYmin, gViewYmax


    // --------------------------------------------------------
    // Controls
    // --------------------------------------------------------

    ControlBar 60

    SetVariable XShift,pos={10,8},size={150,18},title="X shift (px)"
    SetVariable XShift,limits={-150,150,1},value=gAlignX
    SetVariable XShift,proc=AlignmentShiftProc

    SetVariable YShift,pos={180,8},size={150,18},title="Y shift (px)"
    SetVariable YShift,limits={-150,150,1},value=gAlignY
    SetVariable YShift,proc=AlignmentShiftProc

    Button ResetShift,pos={350,7},size={70,20},title="Reset"
    Button ResetShift,proc=ResetAlignmentProc

    TitleBox DragInfo,pos={10,34},size={300,18}
    TitleBox DragInfo,title="Drag anywhere on image to move S6"

    // --------------------------------------------------------
    // Install mouse hook
    // --------------------------------------------------------

    SetWindow CellAlignment, hook(CellDragHook)=CellAlignmentHook

End



// ============================================================
// Apply current X/Y translation
// ============================================================

Function UpdateAlignmentPosition()

    NVAR gAlignX
    NVAR gAlignY

    NVAR gS6x0
    NVAR gS6dx
    NVAR gS6y0
    NVAR gS6dy

    Wave Align_S6_RGBA

    SetScale/P x, \
        gS6x0 + gAlignX*gS6dx, \
        gS6dx, "", Align_S6_RGBA

    SetScale/P y, \
        gS6y0 + gAlignY*gS6dy, \
        gS6dy, "", Align_S6_RGBA

    ControlUpdate/W=CellAlignment XShift
    ControlUpdate/W=CellAlignment YShift

End



// ============================================================
// Numeric X/Y controls
// ============================================================

Function AlignmentShiftProc(sva) : SetVariableControl
    STRUCT WMSetVariableAction &sva

    if (sva.eventCode == 1 || \
        sva.eventCode == 2 || \
        sva.eventCode == 3)

        UpdateAlignmentPosition()

    endif

    return 0
End



// ============================================================
// Reset
// ============================================================

Function ResetAlignmentProc(ba) : ButtonControl
    STRUCT WMButtonAction &ba

    if (ba.eventCode == 2)

        NVAR gAlignX
        NVAR gAlignY

        gAlignX = 0
        gAlignY = 0

        UpdateAlignmentPosition()

    endif

    return 0
End



// ============================================================
// Mouse dragging
//
// Igor window hook:
//   eventCode 3 = mouse down
//   eventCode 4 = mouse moved
//   eventCode 5 = mouse up
// ============================================================

Function CellAlignmentHook(s)
    STRUCT WMWinHookStruct &s

    NVAR gDragging

    NVAR gAlignX
    NVAR gAlignY

    NVAR gDragStartX
    NVAR gDragStartY

    NVAR gDragStartShiftX
    NVAR gDragStartShiftY

    NVAR gS6dx
    NVAR gS6dy

    Variable mouseX
    Variable mouseY

    Variable dx
    Variable dy


    switch(s.eventCode)


        // ----------------------------------------------------
        // Mouse DOWN
        // ----------------------------------------------------

        case 3:

            mouseX = AxisValFromPixel( \
                        s.winName, \
                        "bottom", \
                        s.mouseLoc.h)

            mouseY = AxisValFromPixel( \
                        s.winName, \
                        "left", \
                        s.mouseLoc.v)

            gDragStartX = mouseX
            gDragStartY = mouseY

            gDragStartShiftX = gAlignX
            gDragStartShiftY = gAlignY

            gDragging = 1

            return 1


        // ----------------------------------------------------
        // Mouse MOVED
        // ----------------------------------------------------

        case 4:

            if (gDragging)

                mouseX = AxisValFromPixel( \
                            s.winName, \
                            "bottom", \
                            s.mouseLoc.h)

                mouseY = AxisValFromPixel( \
                            s.winName, \
                            "left", \
                            s.mouseLoc.v)

                // Convert physical axis movement into pixels
                dx = (mouseX-gDragStartX)/gS6dx
                dy = (mouseY-gDragStartY)/gS6dy

                gAlignX = gDragStartShiftX + dx
                gAlignY = gDragStartShiftY + dy

                UpdateAlignmentPosition()

                return 1

            endif

            break


        // ----------------------------------------------------
        // Mouse UP
        // Snap final position to whole pixels
        // ----------------------------------------------------

        case 5:

            if (gDragging)

                gDragging = 0

                gAlignX = round(gAlignX)
                gAlignY = round(gAlignY)

                UpdateAlignmentPosition()

                return 1

            endif

            break

    endswitch

    return 0
End

Function ApplyAlignmentToROIMask()

    NVAR gAlignX
    NVAR gAlignY

    Wave ROIMask_ori1_S6

    // Keep original untouched
    Duplicate/O ROIMask_ori1_S6, Align_ROIMask_S6

    Variable x0 = DimOffset(ROIMask_ori1_S6,0)
    Variable dx = DimDelta(ROIMask_ori1_S6,0)

    Variable y0 = DimOffset(ROIMask_ori1_S6,1)
    Variable dy = DimDelta(ROIMask_ori1_S6,1)

    // Apply exactly the same translation as the average image
    SetScale/P x, x0 + gAlignX*dx, dx, "", Align_ROIMask_S6
    SetScale/P y, y0 + gAlignY*dy, dy, "", Align_ROIMask_S6

    Print "ROI mask aligned:"
    Print "X displacement =", gAlignX, "pixels"
    Print "Y displacement =", gAlignY, "pixels"

End

// ============================================================
// Calculate ROI centroids from labelled ROI mask
//
// Mask convention:
//    1          = background
//    0          = ROI 0  (displayed conceptually as -0)
//   -1          = ROI 1
//   -2          = ROI 2
//   etc.
// ============================================================

Function CalculateROICentroidsNegative(maskWave, prefix)
    Wave maskWave
    String prefix

    Variable nx = DimSize(maskWave, 0)
    Variable ny = DimSize(maskWave, 1)

    // Most negative ROI determines number of ROIs.
    // e.g. minROI = -56 means IDs 0,-1,...,-56 = 57 ROIs
    WaveStats/Q maskWave
    Variable minROI = round(V_min)

    Variable nROI = abs(minROI) + 1

    String countName = prefix + "_Count"
    String xName     = prefix + "_X"
    String yName     = prefix + "_Y"
    String idName    = prefix + "_ID"

    Make/O/D/N=(nROI) $countName
    Make/O/D/N=(nROI) $xName
    Make/O/D/N=(nROI) $yName
    Make/O/D/N=(nROI) $idName

    Wave counts = $countName
    Wave xCent  = $xName
    Wave yCent  = $yName
    Wave roiID  = $idName

    counts = 0
    xCent = 0
    yCent = 0

    // Actual mask IDs:
    // index 0 -> 0
    // index 1 -> -1
    // index 2 -> -2
    roiID = -p

    Variable i, j
    Variable roiValue
    Variable roiIndex
    Variable xCoord, yCoord

    // --------------------------------------------------------
    // Accumulate coordinates
    // --------------------------------------------------------

    for(i = 0; i < nx; i += 1)

        xCoord = DimOffset(maskWave,0) + i*DimDelta(maskWave,0)

        for(j = 0; j < ny; j += 1)

            roiValue = round(maskWave[i][j])

            // Background is 1.
            // ROI pixels are 0 or negative.
            if(roiValue <= 0)

                //  0 -> index 0
                // -1 -> index 1
                // -2 -> index 2
                roiIndex = -roiValue

                yCoord = DimOffset(maskWave,1) + j*DimDelta(maskWave,1)

                counts[roiIndex] += 1
                xCent[roiIndex] += xCoord
                yCent[roiIndex] += yCoord

            endif

        endfor
    endfor


    // --------------------------------------------------------
    // Convert sums to centroids
    // --------------------------------------------------------

    for(i = 0; i < nROI; i += 1)

        if(counts[i] > 0)

            xCent[i] /= counts[i]
            yCent[i] /= counts[i]

        else

            xCent[i] = NaN
            yCent[i] = NaN

        endif

    endfor

End

// ============================================================
// Match S1 and S6 ROIs by nearest centroid
// and mark mutual nearest neighbours
// ============================================================

Function MatchROIsByCentroidNegative()

    // Use current working data folder
    String df = GetDataFolder(1)

    Wave mask1 = $df + "ROIMask_ori1_S1"
    Wave mask6 = $df + "Align_ROIMask_S6"

    // Calculate centroids in the current folder
    CalculateROICentroidsNegative(mask1, "S1ROI")
    CalculateROICentroidsNegative(mask6, "S6ROI")

    Wave x1  = $df + "S1ROI_X"
    Wave y1  = $df + "S1ROI_Y"
    Wave c1  = $df + "S1ROI_Count"
    Wave id1 = $df + "S1ROI_ID"

    Wave x6  = $df + "S6ROI_X"
    Wave y6  = $df + "S6ROI_Y"
    Wave c6  = $df + "S6ROI_Count"
    Wave id6 = $df + "S6ROI_ID"

    Variable n1 = numpnts(x1)
    Variable n6 = numpnts(x6)

    Make/O/D/N=(n1) Match_S1ROI
    Make/O/D/N=(n1) Match_S6ROI
    Make/O/D/N=(n1) Match_Distance
    Make/O/D/N=(n1) Match_Mutual

    Wave outS1   = Match_S1ROI
    Wave outS6   = Match_S6ROI
    Wave outDist = Match_Distance
    Wave mutual  = Match_Mutual

    outS1 = id1[p]
    outS6 = NaN
    outDist = NaN
    mutual = 0

    Make/O/D/N=(n6) S6NearestS1Index
    Wave s6Nearest = S6NearestS1Index
    s6Nearest = NaN

    Variable i, j
    Variable d
    Variable bestDist
    Variable bestIndex

    // --------------------------------------------------------
    // S1 -> nearest S6
    // --------------------------------------------------------

    for(i = 0; i < n1; i += 1)

        if(c1[i] <= 0)
            continue
        endif

        bestDist = 1e30
        bestIndex = -1

        for(j = 0; j < n6; j += 1)

            if(c6[j] <= 0)
                continue
            endif

            d = sqrt((x1[i]-x6[j])^2 + (y1[i]-y6[j])^2)

            if(d < bestDist)
                bestDist = d
                bestIndex = j
            endif

        endfor

        if(bestIndex >= 0)
            outS6[i] = id6[bestIndex]
            outDist[i] = bestDist
        endif

    endfor

    // --------------------------------------------------------
    // S6 -> nearest S1
    // --------------------------------------------------------

    for(j = 0; j < n6; j += 1)

        if(c6[j] <= 0)
            continue
        endif

        bestDist = 1e30
        bestIndex = -1

        for(i = 0; i < n1; i += 1)

            if(c1[i] <= 0)
                continue
            endif

            d = sqrt((x6[j]-x1[i])^2 + (y6[j]-y1[i])^2)

            if(d < bestDist)
                bestDist = d
                bestIndex = i
            endif

        endfor

        if(bestIndex >= 0)
            s6Nearest[j] = bestIndex
        endif

    endfor

    // --------------------------------------------------------
    // Mutual nearest neighbour?
    // --------------------------------------------------------

    for(i = 0; i < n1; i += 1)

        if(numtype(outS6[i]) == 0)

            // ROI convention: 0, -1, -2...
            j = -round(outS6[i])

            if(j >= 0 && j < n6)

                if(s6Nearest[j] == i)
                    mutual[i] = 1
                endif

            endif

        endif

    endfor

    Edit/K=1 outS1, outS6, outDist, mutual

    Print "ROI matching finished in:"
    Print df

End

Function InspectROIMatches()

    String df = GetDataFolder(1)

    Wave mask1 = $df + "ROIMask_ori1_S1"
    Wave mask6 = $df + "Align_ROIMask_S6"

    // Centroid waves created previously
    Wave x1  = $df + "S1ROI_X"
    Wave y1  = $df + "S1ROI_Y"
    Wave c1  = $df + "S1ROI_Count"
    Wave id1 = $df + "S1ROI_ID"

    Wave x6  = $df + "S6ROI_X"
    Wave y6  = $df + "S6ROI_Y"
    Wave c6  = $df + "S6ROI_Count"
    Wave id6 = $df + "S6ROI_ID"

    Variable nx = DimSize(mask1,0)
    Variable ny = DimSize(mask1,1)

    // ========================================================
    // Make transparent RGBA masks
    //
    // S1 = magenta
    // S6 = green
    // ========================================================

    Make/O/B/U/N=(nx,ny,4) QC_S1_RGBA
    Make/O/B/U/N=(nx,ny,4) QC_S6_RGBA

    Wave rgba1 = QC_S1_RGBA
    Wave rgba6 = QC_S6_RGBA

    rgba1 = 0
    rgba6 = 0

    Variable i,j

    for(i=0; i<nx; i+=1)

        for(j=0; j<ny; j+=1)

            // S1 ROI pixel
            if(mask1[i][j] <= 0)

                rgba1[i][j][0] = 255
                rgba1[i][j][1] = 0
                rgba1[i][j][2] = 255
                rgba1[i][j][3] = 170

            endif

            // S6 ROI pixel
            if(mask6[i][j] <= 0)

                rgba6[i][j][0] = 0
                rgba6[i][j][1] = 255
                rgba6[i][j][2] = 0
                rgba6[i][j][3] = 150

            endif

        endfor

    endfor


    // ========================================================
    // Copy coordinate scaling from masks
    // ========================================================

    SetScale/P x, DimOffset(mask1,0), DimDelta(mask1,0), "", rgba1
    SetScale/P y, DimOffset(mask1,1), DimDelta(mask1,1), "", rgba1

    SetScale/P x, DimOffset(mask6,0), DimDelta(mask6,0), "", rgba6
    SetScale/P y, DimOffset(mask6,1), DimDelta(mask6,1), "", rgba6


    // ========================================================
    // Display overlay
    // ========================================================

    DoWindow/K ROIInspection

    Display/N=ROIInspection
    AppendImage rgba1
    AppendImage rgba6

    // Preserve image proportions
    ModifyGraph width={Plan,1,bottom,left}

    DoUpdate


    // ========================================================
    // Draw ROI numbers
    // ========================================================

    SetDrawLayer/W=ROIInspection UserFront

    Variable n1 = numpnts(x1)
    Variable n6 = numpnts(x6)

    String label


    // --------------------------------------------------------
    // S1 labels: magenta, upper-left
    // --------------------------------------------------------

    for(i=0; i<n1; i+=1)

        if(c1[i] > 0)

            label = num2str(id1[i])

            SetDrawEnv/W=ROIInspection xcoord=bottom,ycoord=left,save
            SetDrawEnv/W=ROIInspection textrgb=(65535,0,65535), fsize=9,textxjust=1,textyjust=1

            DrawText/W=ROIInspection x1[i]-4, y1[i]+4, label

        endif

    endfor


    // --------------------------------------------------------
    // S6 labels: green, lower-right
    // --------------------------------------------------------

    for(i=0; i<n6; i+=1)

        if(c6[i] > 0)

            label = num2str(id6[i])

            SetDrawEnv/W=ROIInspection xcoord=bottom,ycoord=left,save
            SetDrawEnv/W=ROIInspection textrgb=(0,45000,0),fsize=9,textxjust=1,textyjust=1

            DrawText/W=ROIInspection \
                x6[i]+4, y6[i]-4, label

        endif

    endfor


    Print "ROI inspection window created."
    Print "Magenta = S1; Green = S6."

End


// ============================================================
// MANUAL ROI MATCH REVIEWER
//
// Uses CURRENT data folder.
//
// Requires:
// ROIMask_ori1_S1
// Align_ROIMask_S6
//
// S1ROI_X, S1ROI_Y, S1ROI_Count, S1ROI_ID
// S6ROI_X, S6ROI_Y, S6ROI_Count, S6ROI_ID
//
// ROI convention:
// 1 = background
// 0,-1,-2... = ROI IDs
// ============================================================


// ============================================================
// START REVIEWER
// ============================================================

Function StartROIReviewer()

    String df = GetDataFolder(1)

    String/G root:gROIReviewFolder = df

    Wave mask1 = $(df + "ROIMask_ori1_S1")
    Wave mask6 = $(df + "Align_ROIMask_S6")

    Wave x1  = $(df + "S1ROI_X")
    Wave y1  = $(df + "S1ROI_Y")
    Wave c1  = $(df + "S1ROI_Count")
    Wave id1 = $(df + "S1ROI_ID")

    Wave x6  = $(df + "S6ROI_X")
    Wave y6  = $(df + "S6ROI_Y")
    Wave c6  = $(df + "S6ROI_Count")
    Wave id6 = $(df + "S6ROI_ID")

    Variable n1 = numpnts(id1)
    Variable nx = DimSize(mask1,0)
    Variable ny = DimSize(mask1,1)

    // --------------------------------------------------------
    // Output waves
    //
    // Status:
    //  0 = undecided
    //  1 = accepted match
    // -1 = no match
    // --------------------------------------------------------

    if(!WaveExists($(df + "ManualMatch_S1")))

        Make/O/D/N=(n1) $(df + "ManualMatch_S1")
        Make/O/D/N=(n1) $(df + "ManualMatch_S6")
        Make/O/D/N=(n1) $(df + "ManualMatch_Status")

        Wave out1 = $(df + "ManualMatch_S1")
        Wave out6 = $(df + "ManualMatch_S6")
        Wave status = $(df + "ManualMatch_Status")

        out1 = id1[p]
        out6 = NaN
        status = 0

    endif

    // --------------------------------------------------------
    // State variables
    // --------------------------------------------------------

    Variable/G root:gReviewS1Index = 0
    Variable/G root:gReviewCandidateRank = 0
    Variable/G root:gReviewCandidateIndex = -1
    Variable/G root:gManualS6ID = NaN

    // --------------------------------------------------------
    // RGBA display waves
    // --------------------------------------------------------

    Make/O/B/U/N=(nx,ny,4) $(df + "Review_S1_RGBA")
    Make/O/B/U/N=(nx,ny,4) $(df + "Review_S6_RGBA")

    Wave rgba1 = $(df + "Review_S1_RGBA")
    Wave rgba6 = $(df + "Review_S6_RGBA")

    SetScale/P x, DimOffset(mask1,0), DimDelta(mask1,0), "", rgba1
    SetScale/P y, DimOffset(mask1,1), DimDelta(mask1,1), "", rgba1

    SetScale/P x, DimOffset(mask6,0), DimDelta(mask6,0), "", rgba6
    SetScale/P y, DimOffset(mask6,1), DimDelta(mask6,1), "", rgba6

    // --------------------------------------------------------
    // Create graph
    // --------------------------------------------------------

    DoWindow/K ROIReviewer

    Display/N=ROIReviewer
    AppendImage rgba1
    AppendImage rgba6
    
    
	MoveWindow/W=ROIReviewer 50,50,950,850
    ModifyGraph width={Plan,1,bottom,left}

    ControlBar 90

    // --------------------------------------------------------
    // Information
    // --------------------------------------------------------

    TitleBox MatchInfo,pos={10,5},size={470,18},fixedSize=1,title="Starting..."

    // --------------------------------------------------------
    // Controls
    // --------------------------------------------------------

	Button AcceptMatch,pos={10,30},size={80,24},title="Accept (Q)"
	Button AcceptMatch,proc=ROIReviewAcceptProc
	
	Button NoMatch,pos={100,30},size={80,24},title="No match (W)"
	Button NoMatch,proc=ROIReviewNoMatchProc
	
	Button NextCandidate,pos={190,30},size={105,24},title="Next candidate"
	Button NextCandidate,proc=ROIReviewNextCandidateProc
	
	Button PreviousROI,pos={305,30},size={80,24},title="Previous"
	Button PreviousROI,proc=ROIReviewPreviousProc

    SetVariable ManualS6,pos={10,62},size={190,18},title="S6 ROI:"
    SetVariable ManualS6,value=root:gManualS6ID

    Button AcceptManual,pos={215,59},size={100,23},title="Accept typed"
    Button AcceptManual,proc=ROIReviewAcceptProc

    ROIReviewMoveToValidS1(1)

    RefreshROIReviewer()
    
    SetWindow ROIReviewer,hook(ROIKeys)=ROIReviewerKeyHook

End


// ============================================================
// IS AN S6 ROI ALREADY USED?
// ============================================================

Function ROIReviewS6AlreadyUsed(s6Index,currentS1Index)

    Variable s6Index,currentS1Index

    SVAR df = root:gROIReviewFolder

    Wave id6 = $(df + "S6ROI_ID")
    Wave matched6 = $(df + "ManualMatch_S6")
    Wave status = $(df + "ManualMatch_Status")

    Variable targetID = id6[s6Index]

    Variable i

    for(i=0; i<numpnts(status); i+=1)

        if(i != currentS1Index)

            if(status[i] == 1)

                if(matched6[i] == targetID)
                    return 1
                endif

            endif

        endif

    endfor

    return 0

End


// ============================================================
// FIND K-th NEAREST AVAILABLE S6 ROI
//
// rank=0 -> nearest
// rank=1 -> second nearest
// etc.
// ============================================================

Function ROIReviewFindCandidate(s1Index,rank)

    Variable s1Index,rank

    SVAR df = root:gROIReviewFolder

    Wave x1 = $(df + "S1ROI_X")
    Wave y1 = $(df + "S1ROI_Y")

    Wave x6 = $(df + "S6ROI_X")
    Wave y6 = $(df + "S6ROI_Y")
    Wave c6 = $(df + "S6ROI_Count")

    Variable n6 = numpnts(x6)

    Make/FREE/D/N=(n6) selected
    selected = 0

    Variable k,j
    Variable bestIndex = -1
    Variable bestDist
    Variable d

    for(k=0; k<=rank; k+=1)

        bestDist = 1e30
        bestIndex = -1

        for(j=0; j<n6; j+=1)

            if(c6[j] <= 0)
                continue
            endif

            if(selected[j] == 1)
                continue
            endif

            if(ROIReviewS6AlreadyUsed(j,s1Index))
                continue
            endif

            d = sqrt((x1[s1Index]-x6[j])^2 + (y1[s1Index]-y6[j])^2)

            if(d < bestDist)
                bestDist = d
                bestIndex = j
            endif

        endfor

        if(bestIndex < 0)
            return -1
        endif

        selected[bestIndex] = 1

    endfor

    return bestIndex

End


// ============================================================
// FIND ARRAY INDEX FROM ACTUAL S6 ROI ID
// ============================================================

Function ROIReviewFindS6IndexFromID(roiID)

    Variable roiID

    SVAR df = root:gROIReviewFolder

    Wave id6 = $(df + "S6ROI_ID")
    Wave c6 = $(df + "S6ROI_Count")

    Variable i

    for(i=0; i<numpnts(id6); i+=1)

        if(c6[i] > 0 && id6[i] == roiID)
            return i
        endif

    endfor

    return -1

End


// ============================================================
// MOVE TO A VALID S1 ROI
//
// direction:
// +1 forward
// -1 backward
// ============================================================

Function ROIReviewMoveToValidS1(direction)

    Variable direction

    SVAR df = root:gROIReviewFolder
    NVAR current = root:gReviewS1Index

    Wave c1 = $(df + "S1ROI_Count")

    Variable n1 = numpnts(c1)

    if(direction > 0)

        do

            if(current >= n1-1)
                break
            endif

            if(c1[current] > 0)
                break
            endif

            current += 1

        while(1)

    else

        do

            if(current <= 0)
                break
            endif

            if(c1[current] > 0)
                break
            endif

            current -= 1

        while(1)

    endif

End


// ============================================================
// ADVANCE TO NEXT VALID S1 ROI
// ============================================================

Function ROIReviewAdvance()

    SVAR df = root:gROIReviewFolder

    NVAR current = root:gReviewS1Index
    NVAR rank = root:gReviewCandidateRank

    Wave c1 = $(df + "S1ROI_Count")

    Variable n1 = numpnts(c1)

    current += 1

    do

        if(current >= n1)
            break
        endif

        if(c1[current] > 0)
            break
        endif

        current += 1

    while(1)

    if(current >= n1)

        current = n1-1
        Print "Finished reviewing S1 ROIs."

    endif

    rank = 0

End


// ============================================================
// REFRESH GRAPH
// ============================================================

Function RefreshROIReviewer()

    SVAR df = root:gROIReviewFolder

    NVAR current = root:gReviewS1Index
    NVAR rank = root:gReviewCandidateRank
    NVAR candidateIndex = root:gReviewCandidateIndex
    NVAR manualID = root:gManualS6ID

    Wave mask1 = $(df + "ROIMask_ori1_S1")
    Wave mask6 = $(df + "Align_ROIMask_S6")

    Wave id1 = $(df + "S1ROI_ID")
    Wave x1 = $(df + "S1ROI_X")
    Wave y1 = $(df + "S1ROI_Y")
    Wave c1 = $(df + "S1ROI_Count")

    Wave id6 = $(df + "S6ROI_ID")
    Wave x6 = $(df + "S6ROI_X")
    Wave y6 = $(df + "S6ROI_Y")
    Wave c6 = $(df + "S6ROI_Count")

    Wave rgba1 = $(df + "Review_S1_RGBA")
    Wave rgba6 = $(df + "Review_S6_RGBA")

    Wave matched6 = $(df + "ManualMatch_S6")
    Wave status = $(df + "ManualMatch_Status")

    // --------------------------------------------------------
    // Candidate
    // --------------------------------------------------------

    candidateIndex = ROIReviewFindCandidate(current,rank)

    if(candidateIndex >= 0)
        manualID = id6[candidateIndex]
    else
        manualID = NaN
    endif

    // --------------------------------------------------------
    // Clear display waves
    // --------------------------------------------------------

    rgba1 = 0
    rgba6 = 0

    Variable nx = DimSize(mask1,0)
    Variable ny = DimSize(mask1,1)

    Variable i,j
    Variable currentID = id1[current]
    Variable candidateID = NaN

    if(candidateIndex >= 0)
        candidateID = id6[candidateIndex]
    endif

    // --------------------------------------------------------
    // Draw ALL ROIs faintly
    // Highlight current pair strongly
    // --------------------------------------------------------

    for(i=0; i<nx; i+=1)

        for(j=0; j<ny; j+=1)

            // S1
            if(mask1[i][j] <= 0)

                rgba1[i][j][0] = 255
                rgba1[i][j][1] = 0
                rgba1[i][j][2] = 255

                if(mask1[i][j] == currentID)
                    rgba1[i][j][3] = 230
                else
                    rgba1[i][j][3] = 45
                endif

            endif

            // S6
            if(mask6[i][j] <= 0)

                rgba6[i][j][0] = 0
                rgba6[i][j][1] = 255
                rgba6[i][j][2] = 0

                if(candidateIndex >= 0 && mask6[i][j] == candidateID)
                    rgba6[i][j][3] = 220
                else
                    rgba6[i][j][3] = 40
                endif

            endif

        endfor

    endfor

    // --------------------------------------------------------
    // Clear previous labels
    // --------------------------------------------------------

    SetDrawLayer/W=ROIReviewer/K UserFront

    String label1
    String label6

    sprintf label1,"S1 %g",currentID

    SetDrawEnv/W=ROIReviewer xcoord=bottom,ycoord=left,textrgb=(65535,0,65535),fsize=11,textxjust=1,textyjust=1
    DrawText/W=ROIReviewer x1[current]-5,y1[current]+5,label1

    if(candidateIndex >= 0)

        sprintf label6,"S6 %g",candidateID

        SetDrawEnv/W=ROIReviewer xcoord=bottom,ycoord=left,textrgb=(0,50000,0),fsize=11,textxjust=1,textyjust=1
        DrawText/W=ROIReviewer x6[candidateIndex]+5,y6[candidateIndex]-5,label6

    endif

    // --------------------------------------------------------
    // Information text
    // --------------------------------------------------------

    String info

    if(candidateIndex >= 0)

        Variable d = sqrt((x1[current]-x6[candidateIndex])^2 + (y1[current]-y6[candidateIndex])^2)

        sprintf info,"S1 ROI %g -> S6 ROI %g   candidate #%g   distance %.2f",currentID,candidateID,rank+1,d

    else

        sprintf info,"S1 ROI %g -> no more S6 candidates",currentID

    endif

    if(status[current] == 1)

        String oldMatch
        sprintf oldMatch,"   [saved match: %g]",matched6[current]
        info += oldMatch

    elseif(status[current] == -1)

        info += "   [saved: NO MATCH]"

    endif

    TitleBox MatchInfo,win=ROIReviewer,title=info

    ControlUpdate/W=ROIReviewer ManualS6

End


// ============================================================
// ACCEPT
//
// Accepts whatever S6 ROI ID is currently in the box.
// ============================================================

Function ROIReviewAcceptProc(ba) : ButtonControl

    STRUCT WMButtonAction &ba

    if(ba.eventCode != 2)
        return 0
    endif

    ControlUpdate/W=ROIReviewer ManualS6

    SVAR df = root:gROIReviewFolder

    NVAR current = root:gReviewS1Index
    NVAR manualID = root:gManualS6ID

    Wave out6 = $(df + "ManualMatch_S6")
    Wave status = $(df + "ManualMatch_Status")

    Variable s6Index = ROIReviewFindS6IndexFromID(manualID)

    if(s6Index < 0)

        Print "That S6 ROI does not exist: ",manualID
        Beep

        return 0

    endif

    if(ROIReviewS6AlreadyUsed(s6Index,current))

        Print "That S6 ROI is already assigned to another S1 ROI: ",manualID
        Beep

        return 0

    endif

    out6[current] = manualID
    status[current] = 1

    ROIReviewAdvance()

    RefreshROIReviewer()

    return 0

End


// ============================================================
// NEXT CANDIDATE
// ============================================================

Function ROIReviewNextCandidateProc(ba) : ButtonControl

    STRUCT WMButtonAction &ba

    if(ba.eventCode != 2)
        return 0
    endif

    NVAR rank = root:gReviewCandidateRank

    rank += 1

    RefreshROIReviewer()

    return 0

End


// ============================================================
// NO MATCH
// ============================================================

Function ROIReviewNoMatchProc(ba) : ButtonControl

    STRUCT WMButtonAction &ba

    if(ba.eventCode != 2)
        return 0
    endif

    SVAR df = root:gROIReviewFolder

    NVAR current = root:gReviewS1Index

    Wave out6 = $(df + "ManualMatch_S6")
    Wave status = $(df + "ManualMatch_Status")

    out6[current] = NaN
    status[current] = -1

    ROIReviewAdvance()

    RefreshROIReviewer()

    return 0

End


// ============================================================
// PREVIOUS S1 ROI
// ============================================================

Function ROIReviewPreviousProc(ba) : ButtonControl

    STRUCT WMButtonAction &ba

    if(ba.eventCode != 2)
        return 0
    endif

    SVAR df = root:gROIReviewFolder

    NVAR current = root:gReviewS1Index
    NVAR rank = root:gReviewCandidateRank

    Wave c1 = $(df + "S1ROI_Count")

    current -= 1

    if(current < 0)
        current = 0
    endif

    do

        if(current <= 0)
            break
        endif

        if(c1[current] > 0)
            break
        endif

        current -= 1

    while(1)

    rank = 0

    RefreshROIReviewer()

    return 0

End

Function ROIReviewerKeyHook(s)
    STRUCT WMWinHookStruct &s

    // eventCode 26 = earlyKeyboard
    if(s.eventCode == 26)

        // q = Accept
        if(cmpstr(s.keyText,"q") == 0 || cmpstr(s.keyText,"Q") == 0)
            ROIReviewAcceptCurrent()
            return 1
        endif

        // w = No match
        if(cmpstr(s.keyText,"w") == 0 || cmpstr(s.keyText,"W") == 0)
            ROIReviewNoMatchCurrent()
            return 1
        endif

    endif

    return 0
End

Function ROIReviewAcceptCurrent()

    SVAR df = root:gROIReviewFolder
    NVAR current = root:gReviewS1Index
    NVAR manualID = root:gManualS6ID

    Wave out6 = $(df + "ManualMatch_S6")
    Wave status = $(df + "ManualMatch_Status")

    Variable s6Index = ROIReviewFindS6IndexFromID(manualID)

    if(s6Index < 0)
        Beep
        return 0
    endif

    if(ROIReviewS6AlreadyUsed(s6Index,current))
        Beep
        return 0
    endif

    out6[current] = manualID
    status[current] = 1

    ROIReviewAdvance()
    RefreshROIReviewer()

    return 0
End


Function ROIReviewNoMatchCurrent()

    SVAR df = root:gROIReviewFolder
    NVAR current = root:gReviewS1Index

    Wave out6 = $(df + "ManualMatch_S6")
    Wave status = $(df + "ManualMatch_Status")

    out6[current] = NaN
    status[current] = -1

    ROIReviewAdvance()
    RefreshROIReviewer()

    return 0
End
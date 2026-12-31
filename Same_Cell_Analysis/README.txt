LONGITUDINAL ROI MATCHING - QUICK WORKFLOW

Run these commands in Igor Pro in this order:

1. SetDataFolder root:PCs:Sess1_M8086:
   Select the data folder for the FOV. Replace the example path with your own.
   Input: the path to the Igor data folder containing the FOV data.
   Output: makes that folder the current working data folder.

2. StartCellAlignment()
   Open the S1/S6 image overlay and move S6 until it aligns with S1.
   Inputs: ori_00001_AvgS1 and ori_00001_AvgS6 average-image waves.
   Outputs: alignment display and the selected shifts in root:gAlignX and root:gAlignY.

3. ApplyAlignmentToROIMask()
   Apply the selected x-y alignment to a copy of the S6 ROI mask.
   Inputs: ROIMask_ori1_S6 plus root:gAlignX and root:gAlignY.
   Output: Align_ROIMask_S6 (aligned copy; the original mask is unchanged).

4. MatchROIsByCentroidNegative()
   Calculate ROI centroids and propose S1-S6 matches based on distance.
   Inputs: ROIMask_ori1_S1 and Align_ROIMask_S6.
   Outputs: S1ROI_ID/X/Y/Count, S6ROI_ID/X/Y/Count, and
   Match_S1ROI, Match_S6ROI, Match_Distance, and Match_Mutual waves.

5. InspectROIMatches()  [optional]
   Display both labelled ROI masks for a quick visual check of the full FOV.
   Inputs: the S1 mask, aligned S6 mask, and ROI ID/centroid waves.
   Output: a labelled overlay display; it does not create the final match decisions.

6. StartROIReviewer()
   Review each proposed match: accept it, try another candidate, or mark no match.
   Inputs: the aligned masks, ROI centroid waves, and proposed matches.
   Outputs: ManualMatch_S1, ManualMatch_S6, and ManualMatch_Status.
   Status values: 1 = accepted, 0 = not reviewed, and -1 = no match.

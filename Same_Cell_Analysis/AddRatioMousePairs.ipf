#pragma TextEncoding = "UTF-8"
#pragma rtGlobals=3

// Open RatioFigure.pxp, load this procedure, and run AddRatioMousePairs().
// Adds paired mouse values to Graph1_51; does not change the existing bars.
// S1 and S6 rows must be ordered by the same mouse within each condition.
Function AddRatioMousePairs()
    Wave/Z h1 = root:Ratio_Hab_S1
    Wave/Z h6 = root:Ratio_Hab_S6
    Wave/Z r1 = root:Ratio_Rew_S1
    Wave/Z r6 = root:Ratio_Rew_S6
    if (!WaveExists(h1) || !WaveExists(h6) || !WaveExists(r1) || !WaveExists(r6))
        Abort "Expected the four Ratio_Hab/Rew_S1/S6 waves in root."
    endif
    if (WinType("Graph1_51") != 1)
        Abort "Open RatioFigure.pxp and its Graph1_51 graph first."
    endif
    Variable nh=numpnts(h1), nr=numpnts(r1)
    if (nh==0 || nr==0 || nh!=numpnts(h6) || nr!=numpnts(r6))
        Abort "S1 and S6 must have equal, nonzero mouse counts within each condition."
    endif
    String traces=TraceNameList("Graph1_51",";",1)
    if (WhichListItem("HabPairY",traces)>=0 || WhichListItem("RewPairY",traces)>=0)
        Abort "Mouse overlay is already present on Graph1_51."
    endif

    NewDataFolder/O root:RatioMouseOverlay
    Make/O/D/N=(3*nh) root:RatioMouseOverlay:HabPairX=NaN, root:RatioMouseOverlay:HabPairY=NaN
    Make/O/D/N=(3*nr) root:RatioMouseOverlay:RewPairX=NaN, root:RatioMouseOverlay:RewPairY=NaN
    Wave hx=root:RatioMouseOverlay:HabPairX, hy=root:RatioMouseOverlay:HabPairY
    Wave rx=root:RatioMouseOverlay:RewPairX, ry=root:RatioMouseOverlay:RewPairY
    Variable i,offset,invalid=0
    for (i=0; i<nh; i+=1)
        // Equal horizontal offset for the two measurements of each mouse.
        offset=0
        if (nh>1)
            offset=0.24*(i/(nh-1)-0.5)
        endif
        hx[3*i]=0.5+offset; hx[3*i+1]=1.5+offset
        hy[3*i]=h1[i]; hy[3*i+1]=h6[i]
        if (numtype(h1[i])!=0 || numtype(h6[i])!=0)
            invalid+=1
        endif
    endfor
    for (i=0; i<nr; i+=1)
        offset=0
        if (nr>1)
            offset=0.24*(i/(nr-1)-0.5)
        endif
        rx[3*i]=2.5+offset; rx[3*i+1]=3.5+offset
        ry[3*i]=r1[i]; ry[3*i+1]=r6[i]
        if (numtype(r1[i])!=0 || numtype(r6[i])!=0)
            invalid+=1
        endif
    endfor
    // /NCAT overlays numeric x values on the existing categorical bar axis.
    AppendToGraph/W=Graph1_51/NCAT hy vs hx
    AppendToGraph/W=Graph1_51/NCAT ry vs rx
    ModifyGraph/W=Graph1_51 mode(HabPairY)=4,marker(HabPairY)=8,msize(HabPairY)=3
    ModifyGraph/W=Graph1_51 mode(RewPairY)=4,marker(RewPairY)=8,msize(RewPairY)=3
    ModifyGraph/W=Graph1_51 rgb(HabPairY)=(0,0,0),rgb(RewPairY)=(0,0,0)
    ModifyGraph/W=Graph1_51 lSize(HabPairY)=0.75,lSize(RewPairY)=0.75
    Print "Mouse overlay added: Hab pairs / Rew pairs:",nh,nr
    if (invalid>0)
        Print "Pairs containing NaN or infinity:",invalid,"; those points cannot be displayed."
    endif
    Print "Existing axis range is unchanged; points outside it may not be visible."
End

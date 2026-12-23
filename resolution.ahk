#Requires AutoHotkey v2.0

; Nhấn Ctrl + Alt + R để mở Popup
^!r:: {
    ShowResGui()
}

ShowResGui() {
    Global MyGui
    if IsSet(MyGui)
        MyGui.Destroy()

    MyGui := Gui("+AlwaysOnTop -MaximizeBox -MinimizeBox", "Tùy Chỉnh Màn Hình Cao Cấp")

    ; Lấy danh sách độ phân giải
    resList := GetSupportedResolutions()
    if (resList.Length == 0)
        resList := ["1920x1080", "1600x900", "1366x768"]

    displayResList := []
    for index, res in resList {
        displayResList.Push(index ". " res)
    }

    ; Lấy cài đặt hiển thị HIỆN TẠI 
    devModeCurrent := Buffer(220, 0)
    NumPut("UShort", 220, devModeCurrent, 68) 
    DllCall("EnumDisplaySettingsW", "Ptr", 0, "Int", -1, "Ptr", devModeCurrent)

    currentOri := NumGet(devModeCurrent, 84, "UInt") 
    currentW := NumGet(devModeCurrent, 172, "UInt")  
    currentH := NumGet(devModeCurrent, 176, "UInt")  

    baseCurrentW := currentW
    baseCurrentH := currentH
    if (currentOri == 1 || currentOri == 3) { 
        baseCurrentW := currentH
        baseCurrentH := currentW
    }

    currentResStr := baseCurrentW "x" baseCurrentH
    chosenResIndex := 1
    for index, res in resList {
        if (res == currentResStr) {
            chosenResIndex := index
            break
        }
    }
    
    ; Tính toán danh sách DPI ban đầu dựa trên độ phân giải hiện tại
    maxInitialDpi := Floor(baseCurrentH / 150) * 25
    if (maxInitialDpi < 100)
        maxInitialDpi := 100

    stdDpiList := []
    d := 100
    while (d <= maxInitialDpi) {
        stdDpiList.Push(String(d))
        d += 25
    }

    ; ================= SỬA LỖI ĐỌC DPI HIỆN TẠI TẠI ĐÂY =================
    ; 1. Đọc xem máy có đang dùng Custom DPI hay không
    isCustomDPI := 0
    try isCustomDPI := RegRead("HKCU\Control Panel\Desktop", "Win8DpiScaling")

    currentDpiPercent := 100
    if (isCustomDPI == 1) {
        ; Nếu đang Custom, ưu tiên đọc số liệu từ Registry LogPixels
        try {
            logPixels := RegRead("HKCU\Control Panel\Desktop", "LogPixels")
            currentDpiPercent := Round((logPixels / 96) * 100)
        } catch {
            currentDpiPercent := Round((A_ScreenDPI / 96) * 100)
        }
    } else {
        ; ĐÃ FIX: Nếu dùng Standard, dùng biến A_ScreenDPI của AHK đọc thẳng từ phần cứng
        currentDpiPercent := Round((A_ScreenDPI / 96) * 100)
    }

    ; ================= GIAO DIỆN =================
    
    MyGui.Add("Text", "w250", "========== PANEL ĐỘ PHÂN GIẢI ==========")
    MyGui.Add("Text", "w250 y+10", "⚡ Nhập nhanh phím tắt (VD: 1L, 2P, 3l) & Enter:")
    edtQuick := MyGui.Add("Edit", "vQuickInput w250") 
    
    MyGui.Add("Text", "w250 y+10", "🖱️ Hoặc Chọn Bảng Độ phân giải (Chuột):")
    listRows := Min(displayResList.Length, 15)
    lbRes := MyGui.Add("ListBox", "vResChoice w250 Choose" chosenResIndex " r" listRows, displayResList)

    MyGui.Add("Text", "w250 y+10", "🖱️ Chọn Hướng (Orientation):")
    isPortrait := (currentOri == 1 || currentOri == 3)
    MyGui.Add("Radio", "vOriChoice Group Checked" (!isPortrait), "L. Landscape (Ngang)")
    MyGui.Add("Radio", "y+5 Checked" isPortrait, "P. Portrait (Dọc)")

    MyGui.Add("Text", "w250 y+20", "============== PANEL DPI ==============")
    
    optStd := "vDpiMode " . (isCustomDPI ? "" : "Checked")
    radStd := MyGui.Add("Radio", optStd, "1. Mặc định Windows (Standard DPI)")
    
    stdChoice := 1
    if (!isCustomDPI) {
        for idx, val in stdDpiList {
            if (val == String(currentDpiPercent)) {
                stdChoice := idx
                break
            }
        }
    }
    ddlStd := MyGui.Add("DropDownList", "vStdDpiChoice w250 Choose" stdChoice, stdDpiList)

    optCustom := "y+10 " . (isCustomDPI ? "Checked" : "")
    radCustom := MyGui.Add("Radio", optCustom, "2. Custom DPI (Tự do/Nhỏ hơn 100%)")
    edtCustom := MyGui.Add("Edit", "vCustomDpiChoice w250", isCustomDPI ? String(currentDpiPercent) : "80")

    radStd.OnEvent("Click", (*) => radCustom.Value := 0)
    radCustom.OnEvent("Click", (*) => radStd.Value := 0)
    ddlStd.OnEvent("Change", (*) => (radStd.Value := 1, radCustom.Value := 0))
    edtCustom.OnEvent("Change", (*) => (radStd.Value := 0, radCustom.Value := 1))

    lbRes.OnEvent("Change", UpdateDPIList)

    btnApply := MyGui.Add("Button", "w250 y+20 Default", "Áp dụng (Apply)")
    btnApply.OnEvent("Click", ApplySettings)

    MyGui.Show()

    ; --- Cập nhật Dropdown DPI linh hoạt ---
    UpdateDPIList(*) {
        saved := MyGui.Submit(false)
        if (saved.ResChoice == "")
            return
            
        cleanRes := RegExReplace(saved.ResChoice, "^\d+\.\s*", "")
        resParts := StrSplit(Trim(cleanRes), "x")
        
        if (resParts.Length == 2) {
            h := Min(Integer(resParts[1]), Integer(resParts[2])) 
            maxDPI := Floor(h / 150) * 25
            if (maxDPI < 100)
                maxDPI := 100
                
            newDpiList := []
            idxVal := 100
            while (idxVal <= maxDPI) {
                newDpiList.Push(String(idxVal))
                idxVal += 25
            }
            
            currentChoice := ddlStd.Text 
            ddlStd.Delete()
            ddlStd.Add(newDpiList)
            
            found := false
            for idx, val in newDpiList {
                if (val == currentChoice) {
                    ddlStd.Choose(idx)
                    found := true
                    break
                }
            }
            if (!found)
                ddlStd.Choose(newDpiList.Length) 
        }
    }

    ; ================= XỬ LÝ LOGIC ÁP DỤNG =================
    ApplySettings(*) {
        saved := MyGui.Submit(false)
        quick := Trim(saved.QuickInput) 
        
        targetResStr := ""
        targetOriIndex := 0 
        
        if (quick != "") {
            if RegExMatch(quick, "i)^(\d+)\s*([lp])$", &match) {
                resIdx := Integer(match[1])     
                oriChar := StrLower(match[2])   

                if (resIdx < 1 || resIdx > resList.Length) {
                    MsgBox("Số thứ tự độ phân giải (" resIdx ") không tồn tại!", "Lỗi", "Icon!")
                    return
                }
                targetResStr := resList[resIdx] 
                targetOriIndex := (oriChar == "p") ? 1 : 0
            } else {
                MsgBox("Cú pháp không đúng.`nNhập: Số thứ tự + L hoặc P (VD: 1L, 2p)", "Lỗi Cú Pháp", "Icon!")
                return
            }
        } 
        else {
            if (saved.ResChoice == "") {
                MsgBox("Vui lòng chọn một độ phân giải trong danh sách!", "Thông báo", "Iconi")
                return
            }
            cleanRes := RegExReplace(saved.ResChoice, "^\d+\.\s*", "")
            targetResStr := Trim(cleanRes)
            targetOriIndex := (saved.OriChoice == 2) ? 1 : 0
        }
        
        resParts := StrSplit(targetResStr, "x")
        if (resParts.Length != 2)
            return

        baseWidth := Integer(resParts[1])
        baseHeight := Integer(resParts[2])
        baseH_Landscape := Min(baseWidth, baseHeight)

        MyGui.Destroy() 

        ChangeDisplayResolution(baseWidth, baseHeight, targetOriIndex)
        Sleep(200)

        targetDpiPercent := 100

        if (saved.DpiMode == 1) {
            targetDpiPercent := Integer(saved.StdDpiChoice)
            
            maxValidDpi := Floor(baseH_Landscape / 150) * 25
            if (maxValidDpi < 100)
                maxValidDpi := 100
                
            if (targetDpiPercent > maxValidDpi) {
                targetDpiPercent := maxValidDpi
                MsgBox("Lưu ý: Mức DPI đã được hạ xuống " maxValidDpi "% vì độ phân giải mới không hỗ trợ mức cao hơn.", "Cảnh báo DPI", "Icon!")
            }

            RegWrite(0, "REG_DWORD", "HKCU\Control Panel\Desktop", "Win8DpiScaling")
            try RegDelete("HKCU\Control Panel\Desktop", "LogPixels")
            
            Try {
                currentDPI := Round((A_ScreenDPI / 96) * 100)
                
                if (targetDpiPercent != currentDPI) {
                    relIndex := 0
                    DllCall("SystemParametersInfoW", "UInt", 0x009E, "UInt", 0, "Int*", &relIndex, "UInt", 0)
                    
                    stepDiff := GetDpiLevelIndex(targetDpiPercent) - GetDpiLevelIndex(currentDPI)
                    targetRelIndex := relIndex + stepDiff
                    
                    DllCall("SystemParametersInfoW", "UInt", 0x009F, "Int", targetRelIndex, "Ptr", 0, "UInt", 1)
                }
            }
        } 
        else {
            rawDpiStr := Trim(saved.CustomDpiChoice)
            if (!IsNumber(rawDpiStr) || rawDpiStr < 20 || rawDpiStr > 500) {
                MsgBox("Mức DPI Custom không hợp lệ (20-500).", "Lỗi", "Icon!")
                return
            }
            targetDpiPercent := Integer(rawDpiStr)
            logPixels := Round(96 * (targetDpiPercent / 100))
            
            RegWrite(1, "REG_DWORD", "HKCU\Control Panel\Desktop", "Win8DpiScaling")
            RegWrite(logPixels, "REG_DWORD", "HKCU\Control Panel\Desktop", "LogPixels")
        }
        
        DllCall("SendMessageTimeoutW", "Ptr", 0xFFFF, "UInt", 0x001A, "Ptr", 0, "Ptr", StrPtr("Environment"), "UInt", 2, "UInt", 500, "Ptr*", 0)
        
        dpiMsg := ""
        if (saved.DpiMode == 0 || targetDpiPercent < 100) { 
            dpiMsg .= "`n`n(Vui lòng SIGN-OUT hoặc Khởi động lại để DPI Custom hiển thị đẹp nhất)."
        }
    }
}

GetDpiLevelIndex(percent) {
    levels := [100, 125, 150, 175, 200, 225, 250, 300, 350, 400, 450, 500]
    for idx, val in levels {
        if (percent == val)
            return idx
    }
    return 1
}

GetSupportedResolutions() {
    devMode := Buffer(220, 0)
    NumPut("UShort", 220, devMode, 68)
    uniqueRes := Map()
    resArray := []

    i := 0
    while DllCall("EnumDisplaySettingsExW", "Ptr", 0, "Int", i, "Ptr", devMode, "UInt", 2) {
        w := NumGet(devMode, 172, "UInt"), h := NumGet(devMode, 176, "UInt")
        if (w < h) {
            temp := w, w := h, h := temp
        }
        resStr := w "x" h
        if !uniqueRes.Has(resStr) {
            uniqueRes[resStr] := true
            resArray.Push(resStr)
        }
        i++
        NumPut("UShort", 220, devMode, 68)
    }

    Loop resArray.Length - 1 {
        i := A_Index
        Loop resArray.Length - i {
            j := A_Index
            parts1 := StrSplit(resArray[j], "x"), parts2 := StrSplit(resArray[j+1], "x")
            w1 := Integer(parts1[1]), h1 := Integer(parts1[2])
            w2 := Integer(parts2[1]), h2 := Integer(parts2[2])
            if (w2 * h2 > w1 * h1 || (w2 * h2 == w1 * h1 && w2 > w1)) {
                temp := resArray[j]
                resArray[j] := resArray[j+1]
                resArray[j+1] := temp
            }
        }
    }
    return resArray
}

ChangeDisplayResolution(baseW, baseH, targetOri) {
    devMode := Buffer(220, 0)
    NumPut("UShort", 220, devMode, 68)
    bestIndex := -1, bestFreq := 0, bestBits := 0
    i := 0
    while DllCall("EnumDisplaySettingsExW", "Ptr", 0, "Int", i, "Ptr", devMode, "UInt", 2) {
        w := NumGet(devMode, 172, "UInt"), h := NumGet(devMode, 176, "UInt")
        bits := NumGet(devMode, 168, "UInt"), freq := NumGet(devMode, 184, "UInt") 

        if (w < h) {
            temp := w, w := h, h := temp
        }
        if (w == baseW && h == baseH) {
            if (bits > bestBits || (bits == bestBits && freq > bestFreq)) {
                bestBits := bits, bestFreq := freq, bestIndex := i
            }
        }
        i++
        NumPut("UShort", 220, devMode, 68)
    }
    if (bestIndex == -1) {
        MsgBox("Không tìm thấy cấu hình hỗ trợ.", "Lỗi", "Icon!")
        return
    }

    finalDevMode := Buffer(220, 0)
    NumPut("UShort", 220, finalDevMode, 68)
    DllCall("EnumDisplaySettingsExW", "Ptr", 0, "Int", bestIndex, "Ptr", finalDevMode, "UInt", 2)
    currentFields := NumGet(finalDevMode, 72, "UInt")
    NumPut("UInt", currentFields | 0x80 | 0x80000 | 0x100000, finalDevMode, 72)

    if (targetOri == 1) {
        NumPut("UInt", 1, finalDevMode, 84)      
        NumPut("UInt", baseH, finalDevMode, 172) 
        NumPut("UInt", baseW, finalDevMode, 176) 
    } else {
        NumPut("UInt", 0, finalDevMode, 84)      
        NumPut("UInt", baseW, finalDevMode, 172) 
        NumPut("UInt", baseH, finalDevMode, 176) 
    }
    DllCall("ChangeDisplaySettingsW", "Ptr", finalDevMode, "UInt", 1) 
}
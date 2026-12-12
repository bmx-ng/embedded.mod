' Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib
Type TNavigationProfile Extends TUICachedContext
	Field copyUs:UInt
	Method _PreserveOthers(skip:Int,count:Int) Override
		Local t:ULong = MonotonicMicroseconds()
		Super._PreserveOthers(skip,count)
		copyUs = MonotonicMicroseconds()-t
	End Method
End Type

Function ProfileContext:TUICachedContext(panel:TESP32RGBDisplay,theme:TUITheme)
	Local ui:TNavigationProfile = New TNavigationProfile
	ui.Initialize(TEmbedded2DContext.Create(panel.CreateBuffer(),panel),panel,theme)
	Return ui
End Function

' Warm one cycle, then measure whole VSYNC intervals without printing or hashing.
Function ProfileNavigation(ui:TNavigationProfile, cache:TUIRegionCache, deferred:Int, cached:Int, count:Int)
	If Not ui.SetDeferredPreservation(deferred,100000) Then RuntimeError "Cannot defer preservation"
	cache.SetEnabled(cached)
	Local firstHits:Int
	Local sums:Int[28], last:UInt, started:ULong
	Local totals:Int, missed:Int, worst:Int
	For Local i:Int = -3 To count
		Local page:Int = (i+4) Mod 4
		Local before:ULong = MonotonicMicroseconds()
		tabs.SetSelectedIndex(page)
		If Not ui.Render() Then RuntimeError "Missing page"
		Local rendered:ULong = MonotonicMicroseconds()
		If ui.Present() <= 0 Then RuntimeError "Present failed"
		Local copied:Int = ui.copyUs
		If Not deferred Then copied = PreserveUs()
		Local done:ULong = MonotonicMicroseconds()
		Local now:UInt = RefreshCount()
		If i > 0 Then
			Local idx:Int = page*7
			Local n:Int = now-last
			totals :+ n
			missed :+ Max(n-1,0)
			worst = Max(worst,n)
			sums[idx] :+ rendered-before
			sums[idx+1] :+ FrameWaitUs()
			sums[idx+2] :+ copied
			sums[idx+3] :+ done-before
			sums[idx+4] :+ n
			sums[idx+5] = Max(sums[idx+5],Int(rendered-before))
			sums[idx+6] = Max(sums[idx+6],n)
		Else
			started = done
			firstHits = cache.HitCount()
		End If
		last = now
	Next
	Local elapsed:ULong = MonotonicMicroseconds()-started
	Print "SYNC,deferred="+deferred+",cached="+cached+",bytes="+cache.BytesUsed()+",hits="+(cache.HitCount()-firstHits)+ ..
		",n="+count+",elapsed="+elapsed+",refreshes="+totals+",missed="+missed+",worst="+worst
	For Local p:Int = 0 Until 4
		Local k:Int = p*7, reps:Int = count/4
		Print "PAGE,"+p+","+sums[k]/reps+","+sums[k+1]/reps+","+sums[k+2]/reps+ ..
			","+sums[k+3]/reps+","+sums[k+4]+","+sums[k+5]+","+sums[k+6]
	Next
	ui.InvalidateAll()
	If ui.Present() <= 0 Then RuntimeError "Resync failed"
End Function

Function CheckChangedFrame(ui:TUICachedContext)
	If Not ui.Render() Then RuntimeError "Expected changed state"
	Local saved:UInt = FrameHash(ui.Frame().Pixels(),ui.Frame().Size())
	If ui.Present() <= 0 Then RuntimeError "Changed page swap"
	ui.InvalidateAll()
	ui.Render()
	If FrameHash(ui.Frame().Pixels(),ui.Frame().Size()) <> saved Then RuntimeError "Partial update mismatch"
	If ui.Present() <= 0 Then RuntimeError "Full page swap"
End Function

Function VerifyChanges(ui:TUICachedContext)
	tabs.SetSelectedIndex(1)
	If ui.Present() <= 0 Then RuntimeError "Switch failed"
	brightness.SetValue(37)
	LevelChanged(brightness)
	CheckChangedFrame(ui)
	tabs.SetSelectedIndex(0)
	CheckChangedFrame(ui)
	tabs.SetSelectedIndex(2)
	If ui.Present() <= 0 Then RuntimeError "Switch failed"
	tabs.SetSelectedIndex(0)
	If ui.Present() <= 0 Then RuntimeError "Switch failed"
	level.SetValue(37)
	CheckChangedFrame(ui)
	mode.SetSelectedIndex(0)
	SceneChanged(mode)
	level.SetValue(target)
	tabs.SetSelectedIndex(3)
	If ui.Present() <= 0 Then RuntimeError "Switch failed"
	tabs.SetSelectedIndex(0)
	CheckChangedFrame(ui)
	Print "HOME,changes=PASS"
End Function

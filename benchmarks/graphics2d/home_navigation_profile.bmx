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

' Change the hidden page while Audio is selected. Include the ordinary
' brightness callback and the settled bar in the timing of the Home switch.
Function SetVisitBrightness(visit:Int)
	brightness.SetValue(10 + visit Mod 90)
	LevelChanged(brightness)
	level.SetValue(target)
End Function

' Warm one cycle, then measure whole VSYNC intervals without printing or hashing.
Function ProfileNavigation(ui:TNavigationProfile, cache:TUIRegionCache, deferred:Int, cached:Int, count:Int, changing:Int = False)
	If Not ui.SetDeferredPreservation(deferred,100000) Then RuntimeError "Cannot defer preservation"
	cache.SetEnabled(cached)
	Local firstHits:Int, firstMisses:Int, firstOverflows:Int, firstPatches:Int
	Local sums:Int[28], last:UInt, started:ULong
	Local totals:Int, missed:Int, worst:Int
	For Local i:Int = -3 To count
		Local page:Int = (i+4) Mod 4
		Local before:ULong = MonotonicMicroseconds()
		If changing And page = 0 Then SetVisitBrightness(i/4)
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
			firstMisses = cache.MissCount()
			firstPatches = cache.PatchCount()
			firstOverflows = cache.OverflowCount()
		End If
		last = now
	Next
	Local elapsed:ULong = MonotonicMicroseconds()-started
	Print "SYNC,deferred="+deferred+",cached="+cached+",bytes="+cache.BytesUsed()+",hits="+(cache.HitCount()-firstHits)+ ..
		",patches="+(cache.PatchCount()-firstPatches)+",changing="+changing+",misses="+(cache.MissCount()-firstMisses)+",overflows="+(cache.OverflowCount()-firstOverflows)+ ..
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

' Build a reference for each step, then replay without intervening full paints
' so each swap also exercises the previous frame's deferred preservation.
Function VerifyChangingPages(ui:TUICachedContext, cache:TUIRegionCache, count:Int)
	Local expected:UInt[] = New UInt[count]
	For Local passIndex:Int = 0 To 1
		cache.SetEnabled(passIndex)
		If Not ui.SetDeferredPreservation(passIndex,100000) Then RuntimeError "Verification mode"
		SetVisitBrightness(0)
		ui.InvalidateAll()
		If ui.Present() <= 0 Then RuntimeError "Initial Home"
		For Local i:Int = 1 To count
			Local page:Int = i Mod 4
			If page = 0 Then SetVisitBrightness(i/4)
			tabs.SetSelectedIndex(page)
			If Not passIndex Then ui.InvalidateAll()
			If Not ui.Render() Then RuntimeError "Missing changing page"
			Local hash:UInt = FrameHash(ui.Frame().Pixels(),ui.Frame().Size())
			If Not passIndex Then
				expected[i-1] = hash
			Else If hash <> expected[i-1] Then
				RuntimeError "Changing page mismatch at switch "+i
			End If
			If ui.Present() <= 0 Then RuntimeError "Changing page swap"
		Next
	Next
	Print "HOME,changing_verified="+count
End Function

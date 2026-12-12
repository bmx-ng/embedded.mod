' Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib
' Simulated home controls on the S31 Korvo-1. No network or appliances required.
SuperStrict
Framework BRL.StandardIO
Import BRL.System
Import BRL.SystemDefault
Import Embedded.UI.Interactive
Import Embedded.UI.Icons.Home
Import Embedded.System.Time
Import Embedded.Drivers.Display.Fonts.Spleen.Size5x8
Import ESP32.Drivers.Displays.RGB
Import ESP32.Drivers.Touch.GT1151
Import "../benchmarks/graphics2d/korvo_scanout_strip.c"

Import Embedded.UI.Cache
Import "../benchmarks/graphics2d/korvo_vsync_count.c"
Import "../benchmarks/graphics2d/korvo_frame_wait.c"
Extern "C"
	Function RefreshCount:UInt() = "korvo_vsync_count"
	Function FrameWaitUs:UInt() = "korvo_frame_wait_us"
	Function PreserveUs:UInt() = "korvo_preserve_us"
	Function FrameHash:UInt(src:Byte Ptr, bytes:Int) = "korvo_frame_hash"
End Extern

' Enable for touch checks, timing runs and a separate framebuffer verification pass.
Const RunBenchmark:Int = False
Const HomeCacheBytes:Int = 24*1024
Const SelectorCacheBytes:Int = 3*1024
Const NavigationSamples:Int = 240
Const TileIconScale:Int = 2
Const TileIconGap:Int = 14

Global icons:TBitmapFont = TIconsFontAwesome6.Font()
Global tabs:TUITabView
Global lights:TUIButton, heating:TUIButton, audio:TUIButton
Global brightness:TUISlider, volume:TUISlider, degrees:TUIStepper
Global level:TUIProgressBar
Global mode:TUISegmentedControl
Global lightText:TUILabel, soundText:TUILabel
Global target:Int = 80

Function HomeRevision:Long()
	' Include every changing value painted inside the page. Skip transient input.
	If lights.Pressed() Or heating.Pressed() Or audio.Pressed() Or mode.Pressed() Then Return -1
	Return target | (level.Value() Shl 7) | (volume.Value() Shl 14) | ..
		(degrees.Value() Shl 21) | ((mode.SelectedIndex()+1) Shl 26)
End Function

Function HomeTabRevision:Long()
	If tabs.SelectedIndex() <> 0 Then Return -1
	Return 0
End Function

Function PatchHome:Int(entry:TUIRegionCache, previous:Long, current:Long)
	' Only the Lights caption and settled bar can change in these low 14 bits.
	' A different scene, temperature or volume requires a complete repaint.
	If previous Shr 14 <> current Shr 14 Then Return False
	If (previous & 127) <> (current & 127) Then
		Local style:TUIStyle = lights.DefaultStyle()
		Local caption:Int = style.font.LineHeight()*style.fontScale
		Local icon:Int = icons.LineHeight()*TileIconScale
		Local inner:Int = lights.Height()-style.paddingTop-style.paddingBottom
		If inner < icon+TileIconGap+caption Then Return False
		Local top:Int = lights.Y()+style.paddingTop+(inner-icon-TileIconGap-caption)/2+icon+TileIconGap
		entry.PatchRect(lights.X(),top,lights.Width(),caption,lights)
	End If
	If (previous Shr 7) <> (current Shr 7) Then
		' The bar has a solid fill. Include both rounded ends for a narrow fill.
		Local bar:TUIStyle = level.DefaultStyle()
		Local span:Int = level.Width()-bar.paddingLeft-bar.paddingRight
		Local before:Int = ((previous Shr 7) & 127)*span/100
		Local after:Int = level.Fraction(span)
		Local left:Int = Min(before,after)-bar.cornerRadius
		If left < bar.cornerRadius Then left = 0
		If before <> after Then entry.PatchRect(level.X()+bar.paddingLeft+left,level.Y()+bar.paddingTop, ..
			Max(before,after)-left,level.Height()-bar.paddingTop-bar.paddingBottom,level)
	End If
	Return True
End Function

Function CacheHomeTabs(ui:TUICachedContext)
	If SelectorCacheBytes <= 0 Then Return
	For Local i:Int = 0 Until 4
		ui.CacheRegion(tabs.TabButtonAt(i),SelectorCacheBytes,HomeTabRevision)
	Next
End Function

Function OpenRoom(button:TUIButton)
	If button = lights Then tabs.SetSelectedIndex(1)
	If button = heating Then tabs.SetSelectedIndex(2)
	If button = audio Then tabs.SetSelectedIndex(3)
End Function

Function Tile:TUIButton(row:TUIRow, glyph:String, base:UInt, finish:UInt)
	Local button:TUIButton = row.Button()
	button.SetGrow()
	button.SetSurfacePalette(TUISurfacePalette.Create(base,finish,GraphicsGradientVertical))
	button.SetIconGlyph(icons,glyph,UIIconAbove,TileIconGap,$ffffff,TileIconScale)
	button.OnClick(OpenRoom)
	Return button
End Function

Function LevelChanged(slider:TUISlider)
	mode.ClearSelection()
	If slider = brightness Then
		target = slider.Value()
		lights.SetText("Lights  "+target+"%")
		lightText.SetText("Brightness  "+target+"%")
	Else
		audio.SetText("Audio  "+slider.Value()+"%")
		soundText.SetText("Volume  "+slider.Value()+"%")
	End If
End Function

Function HeatChanged(stepper:TUIStepper)
	mode.ClearSelection()
	heating.SetText("Heat  "+stepper.Value()+" C")
End Function

Function SceneChanged(control:TUISegmentedControl)
	Local preset:Int = control.SelectedIndex()
	Select preset
		Case 0
			brightness.SetValue(80)
			degrees.SetValue(21)
			volume.SetValue(40)
		Case 1
			brightness.SetValue(30)
			degrees.SetValue(19)
			volume.SetValue(15)
		Case 2
			brightness.SetValue(0)
			degrees.SetValue(16)
			volume.SetValue(0)
	End Select
	LevelChanged(brightness)
	LevelChanged(volume)
	HeatChanged(degrees)
	control.SetSelectedIndex(preset)
End Function

Function BuildHome(ui:TUIContext)
	Local root:TUIColumn = ui.Root()
	root.SetPaddingEdges(20,16,20,16)
	root.SetGap(12)
	Local heading:TUIRow = root.Row()
	heading.SetHeight(40)
	Local title:TUILabel = heading.Label("My home")
	title.SetGrow()
	title.SetIconGlyph(icons,TIconsFontAwesome6.ICON_HOUSE,UIIconLeading,12,$53e2c3)
	Local link:TUILabel = heading.Label("Demo")
	link.SetIconGlyph(icons,TIconsFontAwesome6.ICON_WIFI,UIIconTrailing,10,$53e2c3)

	tabs = root.TabView()
	tabs.SetGrow()
	tabs.SetGap(12)
	tabs.SetTabsAtBottom(True)
	tabs.SetTabHeight(84)
	Local home:TUITabPage = tabs.Page("Home",icons,TIconsFontAwesome6.ICON_HOUSE)
	Local lighting:TUITabPage = tabs.Page("Lights",icons,TIconsFontAwesome6.ICON_LIGHTBULB)
	Local climate:TUITabPage = tabs.Page("Heating",icons,TIconsFontAwesome6.ICON_TEMPERATURE_HALF)
	Local sound:TUITabPage = tabs.Page("Audio",icons,TIconsFontAwesome6.ICON_VOLUME_HIGH)
	home.SetGap(14)
	Local tiles:TUIRow = home.Row()
	tiles.SetGap(12)
	tiles.SetGrow()
	lights = Tile(tiles,TIconsFontAwesome6.ICON_LIGHTBULB,$ad6427,$713d24)
	heating = Tile(tiles,TIconsFontAwesome6.ICON_TEMPERATURE_HALF,$b74e66,$6b344e)
	audio = Tile(tiles,TIconsFontAwesome6.ICON_VOLUME_HIGH,$5657ae,$343663)
	level = home.ProgressBar(0,100,80)
	level.SetHeight(24)
	mode = home.SegmentedControl()
	mode.SetHeight(80)
	mode.AddItem("Day",icons,TIconsFontAwesome6.ICON_SUN)
	mode.AddItem("Night",icons,TIconsFontAwesome6.ICON_MOON)
	mode.AddItem("Away",icons,TIconsFontAwesome6.ICON_POWER_OFF)
	mode.OnSelectionChanged(SceneChanged)

	For Local page:TUITabPage = EachIn [lighting,climate,sound]
		page.SetPaddingEdges(40,48,40,0)
		page.SetGap(24)
	Next
	lightText = lighting.Label()
	brightness = lighting.Slider(0,100,80)
	brightness.SetHeight(92)
	brightness.OnChange(LevelChanged)
	climate.Label("Target temperature (C)")
	degrees = climate.Stepper(12,30,21)
	degrees.SetHeight(92)
	degrees.OnChange(HeatChanged)
	soundText = sound.Label()
	volume = sound.Slider(0,100,40)
	volume.SetHeight(92)
	volume.OnChange(LevelChanged)
	SceneChanged(mode)
End Function

' Measure complete updates, including presentation. Keep serial output outside the loop.
Function Measure(ui:TUIContext, navigation:Int)
	Local pixels:Int, renderUs:ULong, totalUs:ULong
	Local g:TEmbedded2DContext = ui.Graphics()
	For Local i:Int = 1 To 24
		Local start:ULong = MonotonicMicroseconds()
		If navigation Then
			tabs.SetSelectedIndex(i Mod 4)
		Else
			level.SetValue(80-i*3)
		End If
		If Not ui.Render() Then RuntimeError "Missing damage"
		Local rendered:ULong = MonotonicMicroseconds()
		For Local j:Int = 0 Until g.DirtyRegionCount()
			Local x:Int,y:Int,w:Int,h:Int
			If g.DirtyRegion(j,x,y,w,h) Then pixels :+ w*h
		Next
		If ui.Present() <= 0 Then RuntimeError "Presentation failed"
		renderUs :+ rendered-start
		totalUs :+ MonotonicMicroseconds()-start
	Next
	Print "HOME,navigation="+navigation+",frames=24,mean_pixels="+(pixels/24)+",mean_render_us="+(renderUs/24)+",mean_total_us="+(totalUs/24)
End Function

' Repeat the navigation workload outside the timed loops. Hash before the
' VSYNC swap, which retargets Frame() to the other scanout buffer.
Function VerifyPages(ui:TUIContext, count:Int)
	Local reference:UInt[4]
	For Local i:Int = 1 To 4
		Local page:Int = i Mod 4
		tabs.SetSelectedIndex(page)
		ui.InvalidateAll()
		ui.Render()
		reference[page] = FrameHash(ui.Frame().Pixels(),ui.Frame().Size())
		If ui.Present() <= 0 Then RuntimeError "Reference presentation"
		Print "HOME,page="+page+",hash="+reference[page]
	Next
	For Local i:Int = 1 To count
		Local page:Int = i Mod 4
		tabs.SetSelectedIndex(page)
		If Not ui.Render() Then RuntimeError "Missing page damage"
		If FrameHash(ui.Frame().Pixels(),ui.Frame().Size()) <> reference[page] Then RuntimeError "Page hash mismatch"
		If ui.Present() <= 0 Then RuntimeError "Page presentation"
	Next
	Print "HOME,verified="+count
End Function

Include "../benchmarks/graphics2d/home_navigation_profile.bmx"

Function Tap(ui:TUIContext, input:TUITouchInput, touch:TTouchDevice, widget:TUIWidget)
	Local nx:Int = (widget.X()+widget.Width()/2)*10000/(ui.Frame().Width()-1)
	Local ny:Int = (widget.Y()+widget.Height()/2)*10000/(ui.Frame().Height()-1)
	input.HandleEvent(CreateEvent(EVENT_TOUCHDOWN,touch,0,0,nx,ny))
	ui.Present()
	input.HandleEvent(CreateEvent(EVENT_TOUCHUP,touch,0,0,nx,ny))
	ui.Present()
End Function

Delay(1800)
Local panel:TESP32RGBDisplay = TESP32RGBDisplay.Create(ESP32S31Korvo1ST7262Config())
If Not panel Then RuntimeError "Korvo panel"
Local cfg:TGT1151Config = ESP32S31Korvo1GT1151Config()
cfg.orientation = panel.Orientation()
Local touch:TTouchDevice = TGT1151Touch.Create(cfg,False)
Local theme:TUITheme = TUITheme.Dark(Spleen5x8Font())
theme.SetFont(Spleen5x8Font(),3)
theme.screen.background = $0c1522
theme.button.background = $1b2b40
theme.button.borderWidth = 0
theme.button.cornerRadius = 14
theme.buttonPressed.cornerRadius = 14
theme.controlActive.background = $116d69
theme.controlActive.cornerRadius = 14
theme.controlActive.borderWidth = 0
theme.progressFill.background = $53e2c3
Local ui:TUICachedContext
If RunBenchmark Then
	ui = ProfileContext(panel,theme)
Else
	ui = TUICachedContext.CreateCached(panel,theme)
End If
If Not ui Then RuntimeError "UI context"
Local input:TUITouchInput = TUITouchInput.Attach(ui,touch)
If Not input Then RuntimeError "Touch binding"
ui.Graphics().SetDirtyFullThreshold(90)
BuildHome(ui)
Local homeCache:TUIRegionCache = ui.CacheRegion(tabs.PageAt(0),HomeCacheBytes,HomeRevision)
If homeCache And Not RunBenchmark Then
	homeCache.SetPatchHandler(PatchHome)
	CacheHomeTabs(ui)
End If
ui.SetDeferredPreservation(True,100000)
If ui.Present() <= 0 Then RuntimeError "Initial presentation"
If RunBenchmark Then
	If Not homeCache Then RuntimeError "Benchmark needs an RGB565 cache budget"
	Tap(ui,input,touch,lights)
	If tabs.SelectedIndex() <> 1 Then RuntimeError "Lights tile"
	Tap(ui,input,touch,tabs.TabButtonAt(0))
	If tabs.SelectedIndex() <> 0 Then RuntimeError "Home tab"
	Tap(ui,input,touch,mode)
	If target <> 30 Then RuntimeError "Night preset"
	mode.SetSelectedIndex(0)
	SceneChanged(mode)
	ui.ClearFocus()
	ui.Present()
	' Keep the original 24-update benchmark on the standard presentation path.
	ui.SetDeferredPreservation(False)
	homeCache.SetEnabled(False)
	Measure(ui,True)
	Measure(ui,False)
	level.SetValue(target)
	ui.Present()
	ProfileNavigation(TNavigationProfile(ui),homeCache,False,False,24)
	ProfileNavigation(TNavigationProfile(ui),homeCache,True,False,24)
	ProfileNavigation(TNavigationProfile(ui),homeCache,True,True,NavigationSamples)
	VerifyPages(ui,NavigationSamples)
	ProfileNavigation(TNavigationProfile(ui),homeCache,True,False,NavigationSamples,True)
	ProfileNavigation(TNavigationProfile(ui),homeCache,True,True,NavigationSamples,True)
	homeCache.SetPatchHandler(PatchHome)
	ProfileNavigation(TNavigationProfile(ui),homeCache,True,True,NavigationSamples,True)
	If SelectorCacheBytes > 0 Then
		CacheHomeTabs(ui)
		ui.InvalidateAll()
		If ui.Present() <= 0 Then RuntimeError "Prime Home selectors"
		Print "HOME,selector_budget="+4*SelectorCacheBytes
		ProfileNavigation(TNavigationProfile(ui),homeCache,True,True,NavigationSamples,True)
	End If
	VerifyChangingPages(ui,homeCache,NavigationSamples)
	VerifyChanges(ui)
End If
Print "Home dashboard: PASS"
If Not touch.StartEvents() Then RuntimeError "Touch polling"
Local lastTick:UInt = UInt(MilliSecs())
While True
	PollSystem()
	Local now:UInt = UInt(MilliSecs())
	If now-lastTick >= 16 Then
		Local stepSize:Int = Min(100,Int(now-lastTick))/4
		lastTick = now
		level.SetValue(level.Value()+Max(-stepSize,Min(stepSize,target-level.Value())))
	End If
	ui.Present()
	Delay(5)
Wend

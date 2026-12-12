' Copyright (c) 2026 Bruce A Henderson and contributors. SPDX-License-Identifier: Zlib
SuperStrict
Import BRL.StandardIO
Import "korvo_strip_benchmark_core.bmx"

Import Embedded.UI.Rotation
Import Embedded.UI.Controls

Const DialogWidth:Int = 176, DialogHeight:Int = 96

' Let every dashboard change below the cached group reach the compositor.
Type TDialogHost Extends TUIContainer
	Method Draw(graphics:TEmbedded2DContext) Override
	End Method
End Type

Function OpacityDashboard:TUIFrameBenchmark(panel:TESP32RGBDisplay, rows:Int, target:TScanoutTarget, storage:Byte Ptr Var, ui:TScanoutStripUI = Null, arcBytes:Int = 0, adaptive:Int = False)
	target.panel = panel
	target.back = panel.CreateBuffer()
	If Not rows Then target.back.SetArcCacheBudget(arcBytes)
	Local bench:TUIFrameBenchmark
	If rows Then
		storage = AllocateStrip(rows * target.back.Stride())
		If Not storage Or IsPSRAM(storage) Then RuntimeError "Internal strip allocation"
		If Not ui Then ui = New TScanoutStripUI
		If adaptive Then
			ui.renderer = TPartial2DRenderer.CreateWithWorkspace(target,storage,rows * target.back.Stride())
			If ui.renderer Then
				Local x:Int, y:Int
				ui.renderer.Graphics().RenderTarget().RasterWindow(x,y).SetArcCacheBudget(arcBytes)
			End If
		Else
			Local buffer:TDisplayBuffer = TDisplayBuffer.CreateExternal(target.Width(), rows, target.PreferredPixelFormat(), storage)
			If Not buffer Then RuntimeError "Strip buffer initialization"
			buffer.SetArcCacheBudget(arcBytes)
			ui.renderer = TPartial2DRenderer.CreateWithBuffer(target, buffer)
		End If
		If Not ui.renderer Then RuntimeError "Strip renderer initialization"
		ui.Initialize(ui.renderer.Graphics(), target, TUIFrameBenchmark.CreateTheme())
		bench = TUIFrameBenchmark.CreateWithContext(target, target.back, ui)
	ElseIf ui Then
		ui.Initialize(TEmbedded2DContext.Create(target.back,target),target,TUIFrameBenchmark.CreateTheme())
		bench = TUIFrameBenchmark.CreateWithContext(target,target.back,ui)
	Else
		bench = TUIFrameBenchmark.Create(target, target.back)
	End If
	If Not bench Then RuntimeError "Dashboard initialization"
	Return bench
End Function

Function GaugeDialog:TUIRotatedGroup(alpha:Int)
	Local host:TDialogHost = New TDialogHost
	Local group:TUIRotatedGroup = TUIRotatedGroup.CreateBounded(DialogWidth, DialogHeight, ..
		DialogWidth * DialogHeight * 2, TUIFrameBenchmark.CreateTheme())
	If Not group Then RuntimeError "Dialog exceeds group budget"
	group.SetOpacity(alpha)
	host.Add(group)
	Local dialog:TUIDialog = group.Root().Context().Dialog("Load limit","Review load")
	dialog.SetSize(DialogWidth,DialogHeight)
	dialog.SetPadding(4)
	dialog.SetGap(1)
	dialog.Action("OK")
	group.Root().Add(dialog)
	Return group
End Function

Function ShowGaugeDialog(bench:TUIFrameBenchmark, group:TUIRotatedGroup)
	Local host:TUIContainer = TUIContainer(group.Parent())
	Local gauge:TUIArcGauge = bench.loadGauge
	If Not bench.ui.ShowOverlay(host, gauge.X() + (gauge.Width()-DialogWidth)/2, ..
			gauge.Y() + (gauge.Height()-DialogHeight)/2, DialogWidth, DialogHeight) Then RuntimeError "Overlay setup"
	If Not bench.ui.Present() Then RuntimeError "Overlay presentation"
End Function

WireToolSetup.setCategory( "Visuals/Screens" )
WireToolSetup.open( "multisegmentlcd", "Multi-segment LCD", "gmod_wire_multisegmentlcd", nil, "Multi-segment LCDs" )

OFFSET = -3
ALIGN = -2
GROUP = -1
UNION = 0
SEGMENT = 1
TEXT = 2
MATRIX = 3
SegmentTypeNames = {
[GROUP] = "Group",
[UNION] = "Union",
[SEGMENT] = "Segment",
[TEXT] = "Text",
[MATRIX] = "Matrix",
[ALIGN] = "Align",
[OFFSET] = "Offset",
}

WireLib.SegmentLCD_Tree = {
		Type=GROUP,
		X=0,
		Y=0,
		Children=
		{
		
		}
	}


if CLIENT then
	language.Add( "tool.wire_multisegmentlcd.name", "Multi-segment LCD Tool (Wire)" )
	language.Add( "tool.wire_multisegmentlcd.desc", "Spawns a Multi-segment LCD, which can be used to display numbers and miscellaneous graphics" )
	language.Add( "tool.wire_multisegmentlcd.interactive", "Interactive (if available):" )
	language.Add( "tool.wire_multisegmentlcd.xormask", "Xor segment order mask:" )
	language.Add( "tool.wire_multisegmentlcd.fgcolor", "Segment color:" )
	language.Add( "tool.wire_multisegmentlcd.bgcolor", "Background color:" )
	TOOL.Information = { { name = "left", text = "Create/Update " .. TOOL.Name } }

	WireToolSetup.setToolMenuIcon("icon16/application_xp_terminal.png")
	
	
	
	net.Receive("wire_multisegmentlcd_tool_upload_request", function(len, ply)
		local ent = net.ReadUInt(16)
		if MSLCD_Editor == nil then
			MSLCD_Editor = vgui.Create("MSLCDEditorFrame")
			MSLCD_Editor:Setup("MSLCD Editor", "multisegmentlcd")
		end
		local serialized = util.Compress(MSLCD_Editor:GetData())
		if #serialized > 60000 then
			return
		end
		net.Start("wire_multisegmentlcd_tool_upload")
			net.WriteUInt(ent,16)
			net.WriteUInt(#serialized,16)
			net.WriteData(serialized)
		net.SendToServer()
	end)
end
WireToolSetup.BaseLang()
WireToolSetup.SetupMax( 20 )

if SERVER then
	
	function TOOL:GetConVars()
		return self:GetClientNumber("interactive") == 1,
			nil,
			nil,
			nil,
			nil,
			math.Clamp(self:GetClientNumber("bgred"), 0, 255),
			math.Clamp(self:GetClientNumber("bggreen"), 0, 255),
			math.Clamp(self:GetClientNumber("bgblue"), 0, 255),
			math.Clamp(self:GetClientNumber("bgalpha"), 0, 255),
			math.Clamp(self:GetClientNumber("fgred"), 0, 255),
			math.Clamp(self:GetClientNumber("fggreen"), 0, 255),
			math.Clamp(self:GetClientNumber("fgblue"), 0, 255),
			math.Clamp(self:GetClientNumber("fgalpha"), 0, 255),
			math.Clamp(self:GetClientNumber("xormask"), 0, 255)
	end
	
	util.AddNetworkString("wire_multisegmentlcd_tool_upload_request")
	util.AddNetworkString("wire_multisegmentlcd_tool_upload")
	
	
	function TOOL:LeftClick_Update( trace )
		net.Start("wire_multisegmentlcd_tool_upload_request")
			net.WriteUInt(trace.Entity:EntIndex(),16)
		net.Send(self:GetOwner())
		trace.Entity:Setup(self:GetConVars())
	end
	
	net.Receive("wire_multisegmentlcd_tool_upload", function(len, ply)
		local ent = ents.GetByIndex(net.ReadUInt(16))

		if not IsValid(ent) or ent:GetClass() ~= "gmod_wire_multisegmentlcd" then
			WireLib.AddNotify(ply, "MSLCD: Invalid MSLCD specified. Upload aborted.", NOTIFY_ERROR, 7, NOTIFYSOUND_ERROR1)
			return
		end

		if not WireLib.CanTool(ply, ent, "wire_multisegmentlcd") then
			WireLib.AddNotify(ply, "MSLCD: You are not allowed to upload to the target MSLCD. Upload aborted.", NOTIFY_ERROR, 7, NOTIFYSOUND_ERROR1)
			return
		end
		
		local sz = net.ReadUInt(16)
		local data = net.ReadData(sz)
		local ok, data = pcall(util.Decompress, data, 1024*1024)
		if not ok then return end

		ok, data = pcall(WireLib.von.deserialize, data)
		if not ok then return end
		
		ent.Tree = data.SegmentTree
		ent.ScreenMaxX = data.ScreenMaxX
		ent.ScreenMaxY = data.ScreenMaxY
		ent.ScreenMinX = data.ScreenMinX
		ent.ScreenMinY = data.ScreenMinY
		ent:Retransmit()
	end)
	
	function TOOL:MakeEnt( ply, model, Ang, trace )
		local ent = WireLib.MakeWireEnt( ply, {Class = self.WireClass, Pos=trace.HitPos, Angle=Ang, Model=model}, self:GetConVars() )
		if ent and ent.RestoreNetworkVars then ent:RestoreNetworkVars(self:GetDataTables()) end
		net.Start("wire_multisegmentlcd_tool_upload_request")
			net.WriteUInt(ent:EntIndex(),16)
		net.Send(ply)
		return ent
	end
end

TOOL.ClientConVar = {
	model		= "models/props_lab/monitor01b.mdl",
	createflat	= 0,
	interactive = 1,
	bgred		= 148,
	bggreen		= 178,
	bgblue		= 15,
	bgalpha		= 255,
	fgred		= 45,
	fggreen		= 91,
	fgblue		= 45,
	fgalpha		= 255,
	xormask		= 0,
	snapinc		= 0
}


local invalid_filename_chars = {
	["*"] = "",
	["?"] = "",
	[">"] = "",
	["<"] = "",
	["|"] = "",
	["\\"] = "",
	['"'] = "",
	[" "] = "_",
}

if CLIENT then
	function TOOL:RightClick( trace )
		if not IsValid( trace.Entity ) then MSLCD_OpenEditor() return end
		local ent = trace.Entity
		if ent:GetClass() ~= "gmod_wire_multisegmentlcd" then MSLCD_OpenEditor() return end
		if MSLCD_Editor == nil then
			MSLCD_Editor = vgui.Create("MSLCDEditorFrame")
			MSLCD_Editor:Setup("MSLCD Editor", "multisegmentlcd")
		end
		MSLCD_Editor:SetDataFromEnt(ent)
		MSLCD_OpenEditor()
	end
	------------------------------------------------------------------------------
	-- Open Multi-segment editor
	------------------------------------------------------------------------------
	function MSLCD_OpenEditor()
		if MSLCD_Editor == nil then
			MSLCD_Editor = vgui.Create("MSLCDEditorFrame")
			MSLCD_Editor:Setup("MSLCD Editor", "multisegmentlcd")
		end
		MSLCD_Editor:Open()
	end
	
	function MSLCD_NewEditor()
		MSLCD_Editor = vgui.Create("MSLCDEditorFrame")
		MSLCD_Editor:Setup("MSLCD Editor", "multisegmentlcd")
		MSLCD_Editor:Open()
	end
	
	------------------------------------------------------------------------------
	-- Build tool control panel
	------------------------------------------------------------------------------
	function TOOL.BuildCPanel(panel)
		local FileBrowser = vgui.Create("wire_expression2_browser" , panel)
		panel:AddPanel(FileBrowser)
		FileBrowser:Setup("multisegmentlcd")
		FileBrowser:SetSize(235,400)
		function FileBrowser:OnFileOpen(filepath, newtab)
			if MSLCD_Editor == nil then
				MSLCD_Editor = vgui.Create("MSLCDEditorFrame")
				MSLCD_Editor:Setup("MSLCD Editor", "multisegmentlcd")
			end
			MSLCD_Editor:Open(filepath, nil, newtab)
		end


		----------------------------------------------------------------------------
		local New = vgui.Create("DButton" , panel)
		panel:AddPanel(New)
		New:SetText("New file")
		New.DoClick = function(button)
			MSLCD_OpenEditor()
			MSLCD_Editor:AutoSave()
			MSLCD_Editor:NewChip(false)
		end
		panel:AddControl("Label", {Text = ""})

		----------------------------------------------------------------------------
		local OpenEditor = vgui.Create("DButton", panel)
		panel:AddPanel(OpenEditor)
		OpenEditor:SetText("Open Editor")
		OpenEditor.DoClick = MSLCD_OpenEditor
		
		local NewEditor = vgui.Create("DButton", panel)
		panel:AddPanel(NewEditor)
		NewEditor:SetText("New Editor")
		NewEditor.DoClick = MSLCD_NewEditor

		----------------------------------------------------------------------------
		panel:AddControl("Label", {Text = ""})
		panel:AddControl("Label", {Text = "MS-LCD settings:"})


		----------------------------------------------------------------------------
		WireDermaExts.ModelSelect(panel, "wire_multisegmentlcd_model", list.Get("WireScreenModels"), 5)
		panel:CheckBox("#tool.wire_multisegmentlcd.interactive", "wire_multisegmentlcd_interactive")
		panel:CheckBox("#Create Flat to Surface", "wire_multisegmentlcd_createflat")
		panel:TextEntry("#tool.wire_multisegmentlcd.xormask", "wire_multisegmentlcd_xormask")
		panel:AddControl("Label", {Text = ""})
		
		panel:AddControl("Color", {
			Label = "#tool.wire_multisegmentlcd.bgcolor",
			Red = "wire_multisegmentlcd_bgred",
			Green = "wire_multisegmentlcd_bggreen",
			Blue = "wire_multisegmentlcd_bgblue",
			Alpha = "wire_multisegmentlcd_bgalpha",
			ShowAlpha = "1",
			ShowHSV = "1",
			ShowRGB = "1",
			Multiplier = "255"
		})
		panel:AddControl("Color", {
			Label = "#tool.wire_multisegmentlcd.fgcolor",
			Red = "wire_multisegmentlcd_fgred",
			Green = "wire_multisegmentlcd_fggreen",
			Blue = "wire_multisegmentlcd_fgblue",
			Alpha = "wire_multisegmentlcd_fgalpha",
			ShowAlpha = "1",
			ShowHSV = "1",
			ShowRGB = "1",
			Multiplier = "255"
		})
	end
end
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
	language.Add( "tool.wire_multisegmentlcd.resw", "Canvas width:" )
	language.Add( "tool.wire_multisegmentlcd.resh", "Canvas height:" )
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
		if #serialized > 65535 then
			return
		end
		net.Start("wire_multisegmentlcd_tool_upload")
			net.WriteUInt(ent,16)
			net.WriteUInt(#serialized,16)
			net.WriteData(serialized)
		net.SendToServer()
		--ent.Tree = table.Copy(WireLib.SegmentLCD_Tree)
	end)
end
WireToolSetup.BaseLang()
WireToolSetup.SetupMax( 20 )

if SERVER then
	
	function TOOL:GetConVars()
		return self:GetClientNumber("interactive") == 1, math.Clamp(self:GetClientNumber("resw"),0,1024), math.Clamp(self:GetClientNumber("resh"),0,1024),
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
		local sz = net.ReadUInt(16)
		local data = net.ReadData(sz)
		local ok, data = pcall(util.Decompress, data)
		if not ok then return end

		ok, data = pcall(WireLib.von.deserialize, data)
		ent.Tree = data.SegmentTree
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
	resw		= 1024,
	resh		= 1024,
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


function BuildNode(v,node,group)
	local new = nil
	if v.Type == GROUP then
		new = node:AddNode( v.Text or "Group", "icon16/text_list_numbers.png" )
		BuildNodes(new,v)
	elseif v.Type == UNION then
		new = node:AddNode( v.Text or "Union", "icon16/text_list_bullets.png" )
		BuildNodes(new,v)
	elseif v.Type == TEXT then
		new = node:AddNode( v.Text or "Text", "icon16/bullet_yellow.png" )
	elseif v.Type == MATRIX then
		new = node:AddNode( v.Text or "Matrix", "icon16/bullet_red.png" )
	elseif v.Type == ALIGN then
		new = node:AddNode( v.Text or "Text", "icon16/bullet_pink.png" )
	elseif v.Type == OFFSET then
		new = node:AddNode( v.Text or "Text", "icon16/bullet_white.png" )
	else
		new = node:AddNode( v.Text or "Segment", "icon16/bullet_green.png" )
	end
	new.group = v
	new.parentgroup = group
end

function BuildNodes(node,group)
	for i,v in ipairs(group.Children) do
		BuildNode(v,node,group)
	end
end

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
		if not IsValid( trace.Entity ) then return end
		local ent = trace.Entity
		if ent:GetClass() ~= "gmod_wire_multisegmentlcd" then return end
		MSLCD_Editor:SetDataFromEnt(ent.Tree)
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
		panel:TextEntry("#tool.wire_multisegmentlcd.resw", "wire_multisegmentlcd_resw")
		panel:TextEntry("#tool.wire_multisegmentlcd.resh", "wire_multisegmentlcd_resh")
		panel:TextEntry("#tool.wire_multisegmentlcd.xormask", "wire_multisegmentlcd_xormask")
		panel:AddControl("Label", {Text = ""})
	end
end
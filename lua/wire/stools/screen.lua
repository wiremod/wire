WireToolSetup.setCategory( "Visuals/Screens" )
WireToolSetup.open( "screen", "Screen", "gmod_wire_screen", nil, "Screens" )

if CLIENT then
	language.Add( "tool.wire_screen.name", "Screen Tool (Wire)" )
	language.Add( "tool.wire_screen.desc", "Displays one or two numeric inputs with custom labels" )
	TOOL.Information = { { name = "left", text = "Create/Update " .. TOOL.Name } }

	WireToolSetup.setToolMenuIcon("icon16/text_list_numbers.png")
end
WireToolSetup.BaseLang()
WireToolSetup.SetupMax( 20 )

if SERVER then
	function TOOL:GetDataTables()
		return {
			SingleValue = self:GetClientNumber("singlevalue") == 1,
			SingleBigFont = self:GetClientNumber("singlebigfont") == 1,
			TextA = self:GetClientInfo("texta"),
			TextB = self:GetClientInfo("textb"),
			LeftAlign = self:GetClientNumber("leftalign") == 1,
			Floor = self:GetClientNumber("floor") == 1,
			FormatNumber = self:GetClientNumber("formatnumber") == 1,
			FormatTime = self:GetClientNumber("formattime") == 1
		}
	end
end

TOOL.ClientConVar = {
	model         = "models/props_lab/monitor01b.mdl",
	singlevalue   = 0,
	singlebigfont = 1,
	texta         = "Value A",
	textb         = "Value B",
	createflat    = 1,
	leftalign     = 0,
	floor         = 0,
	formatnumber  = 0,
	formattime    = 0,
}

function TOOL.BuildCPanel(panel)
	WireToolHelpers.MakePresetControl(panel, "wire_screen")
	WireDermaExts.ModelSelect(panel, "wire_screen_model", list.Get( "WireScreenModels" ), 5) -- screen with GPULib setup
	panel:CheckBox("Only one value", "wire_screen_singlevalue")
	panel:CheckBox("Use bigger font for single-value screen", "wire_screen_singlebigfont")
	panel:CheckBox("Left alignment", "wire_screen_leftalign")
	panel:CheckBox("Floor screen value", "wire_screen_floor")
	panel:CheckBox("Format the number into millions, billions, etc", "wire_screen_formatnumber")
	local p = panel:CheckBox("Format the number as a duration, in seconds", "wire_screen_formattime")
	p:SetToolTip( "This overrides the two above settings" )
	panel:TextEntry("Text A:", "wire_screen_texta")
	panel:TextEntry("Text B:", "wire_screen_textb")
	panel:CheckBox("Create flat to surface", "wire_screen_createflat")
end

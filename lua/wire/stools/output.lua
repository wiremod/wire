WireToolSetup.setCategory( "Input, Output/Keyboard Interaction" )
WireToolSetup.open( "output", "Numpad Output", "gmod_wire_output", nil, "Numpad Outputs" )

if CLIENT then
	language.Add( "Tool.wire_output.name", "Output Tool (Wire)" )
	language.Add( "Tool.wire_output.desc", "Uses a Wire signal to activate or release a numpad binding" )
	TOOL.Information = { { name = "left", text = "Create/Update " .. TOOL.Name } }

	WireToolSetup.setToolMenuIcon("icon16/calculator.png")
end
WireToolSetup.BaseLang()
WireToolSetup.SetupMax( 10 )

if SERVER then
	function TOOL:GetConVars()
		return self:GetClientNumber( "keygroup" )
	end
end

TOOL.ClientConVar = {
	model = "models/beer/wiremod/numpad.mdl",
	modelsize = "",
	keygroup = 1
}

function TOOL.BuildCPanel(panel)
	WireToolHelpers.MakePresetControl(panel, "wire_output")
	WireToolHelpers.MakeModelSizer(panel, "wire_output_modelsize")
	ModelPlug_AddToCPanel(panel, "Numpad", "wire_output", true)
	panel:AddControl("Numpad", {
		Label = "Key:",
		Command = "wire_output_keygroup",
	})
end

WireToolSetup.setCategory( "Input, Output/Keyboard Interaction" )
WireToolSetup.open( "input", "Numpad Input", "gmod_wire_input", nil, "Numpad Inputs" )

if CLIENT then
	language.Add( "tool.wire_input.name", "Input Tool (Wire)" )
	language.Add( "tool.wire_input.desc", "Switches between two output values when you press a bound key" )
	TOOL.Information = { { name = "left", text = "Create/Update " .. TOOL.Name } }

	WireToolSetup.setToolMenuIcon("icon16/calculator.png")
end
WireToolSetup.BaseLang()
WireToolSetup.SetupMax( 20 )

if SERVER then
	function TOOL:GetConVars()
		return self:GetClientNumber( "keygroup" ), self:GetClientNumber( "toggle" ), self:GetClientNumber( "value_off" ), self:GetClientNumber( "value_on" )
	end
end

TOOL.ClientConVar = {
	model = "models/beer/wiremod/numpad.mdl",
	modelsize = "",
	keygroup = 7,
	toggle = 0,
	value_off = 0,
	value_on = 1,
}

function TOOL.BuildCPanel(panel)
	WireToolHelpers.MakePresetControl(panel, "wire_input")
	WireToolHelpers.MakeModelSizer(panel, "wire_input_modelsize")
	ModelPlug_AddToCPanel(panel, "Numpad", "wire_input", true)
	panel:AddControl("Numpad", {
		Label = "Key:",
		Command = "wire_input_keygroup"
	})
	panel:CheckBox("Toggle", "wire_input_toggle")
	panel:NumSlider("Value On:", "wire_input_value_on", -10, 10, 1)
	panel:NumSlider("Value Off:", "wire_input_value_off", -10, 10, 1)
end

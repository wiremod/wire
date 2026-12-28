WireToolSetup.setCategory( "Input, Output/Keyboard Interaction" )
WireToolSetup.open( "numpad", "Numpad", "gmod_wire_numpad", nil, "Numpads" )

if CLIENT then
	language.Add( "Tool.wire_numpad.name", "Wired Numpad Tool (Wire)" )
	language.Add( "Tool.wire_numpad.desc", "Provides a separate input and output for each numpad key" )
	TOOL.Information = { { name = "left", text = "Create/Update " .. TOOL.Name } }
	WireToolSetup.setToolMenuIcon("icon16/calculator.png")
end
WireToolSetup.BaseLang()
WireToolSetup.SetupMax( 20 )

if SERVER then
	function TOOL:GetConVars()
		return self:GetClientNumber( "toggle" )==1, self:GetClientNumber( "value_off" ), self:GetClientNumber( "value_on" )
	end
end

TOOL.ClientConVar = {
	model = "models/beer/wiremod/numpad.mdl",
	modelsize = "",
	toggle = 0,
	value_off = 0,
	value_on = 0,
}

function TOOL.BuildCPanel(panel)
	WireToolHelpers.MakePresetControl(panel, "wire_numpad")
	WireToolHelpers.MakeModelSizer(panel, "wire_numpad_modelsize")
	ModelPlug_AddToCPanel(panel, "Numpad", "wire_numpad", true)
	panel:CheckBox("Toggle","wire_numpad_toggle")
	panel:NumSlider("Value On:","wire_numpad_value_on",-10,10,0)
	panel:NumSlider("Value Off:","wire_numpad_value_off",-10,10,0)
end

WireToolSetup.setCategory( "Input, Output/Keyboard Interaction" )
WireToolSetup.open( "adv_input", "Adv. Input", "gmod_wire_adv_input", nil, "Adv. Inputs" )

if CLIENT then
	language.Add( "tool.wire_adv_input.name", "Adv. Input Tool (Wire)" )
	language.Add( "tool.wire_adv_input.desc", "Uses two keys to raise or lower a value at a set rate" )
	TOOL.Information = { { name = "left", text = "Create/Update " .. TOOL.Name } }

	WireToolSetup.setToolMenuIcon("icon16/calculator.png")
end
WireToolSetup.BaseLang()
WireToolSetup.SetupMax( 20 )

if SERVER then
	function TOOL:GetConVars()
		return self:GetClientNumber( "keymore" ), self:GetClientNumber( "keyless" ), self:GetClientNumber( "toggle" ),
			self:GetClientNumber( "value_min" ), self:GetClientNumber( "value_max" ), self:GetClientNumber( "value_start" ),
			self:GetClientNumber( "speed" )
	end

	-- Uses default WireToolObj:MakeEnt's WireLib.MakeWireEnt function
end

TOOL.ClientConVar = {
	model = "models/beer/wiremod/numpad.mdl",
	modelsize = "",
	keymore = "3",
	keyless = "1",
	toggle = "0",
	value_min = "0",
	value_max = "10",
	value_start = "5",
	speed = "1",
}

function TOOL.BuildCPanel( panel )
	WireToolHelpers.MakeModelSizer(panel, "wire_adv_input_modelsize")
	ModelPlug_AddToCPanel(panel, "Numpad", "wire_adv_input", true)
	panel:AddControl( "Numpad", {Label = "Increase:", Command = "wire_adv_input_keymore"})
	panel:AddControl( "Numpad", {Label = "Decrease:", Command = "wire_adv_input_keyless"})
	panel:CheckBox("Toggle", "wire_adv_input_toggle")
	panel:NumSlider("Minimum:", "wire_adv_input_value_min", -50, 50, 0)
	panel:NumSlider("Maximum:", "wire_adv_input_value_max", -50, 50, 0)
	panel:NumSlider("Start at:", "wire_adv_input_value_start", -50, 50, 0)
	panel:NumSlider("Change per second:", "wire_adv_input_speed", 0.1, 50, 1)
end

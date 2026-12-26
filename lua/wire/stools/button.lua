WireToolSetup.setCategory( "Input, Output" )
WireToolSetup.open( "button", "Button", "gmod_wire_button", nil, "Buttons" )

if CLIENT then
	language.Add( "tool.wire_button.name", "Button Tool (Wire)" )
	language.Add( "tool.wire_button.desc", "Lets players hold or toggle a button to switch between two values" )
	TOOL.Information = { { name = "left", text = "Create/Update " .. TOOL.Name } }

	WireToolSetup.setToolMenuIcon( "icon16/add.png" )
end
WireToolSetup.BaseLang()
WireToolSetup.SetupMax( 20 )

if SERVER then
	function TOOL:GetConVars()
		return self:GetClientNumber( "toggle" ) ~= 0, self:GetClientNumber( "value_off" ), self:GetClientNumber( "value_on" ),
			self:GetClientInfo( "description" ), self:GetClientNumber( "entityout" ) ~= 0
	end

	-- Uses default WireToolObj:MakeEnt's WireLib.MakeWireEnt function
end

TOOL.ClientConVar = {
	model = "models/props_c17/clock01.mdl",
	model_category = "button",
	toggle = "0",
	value_off = "0",
	value_on = "1",
	description = "",
	entityout = "0"
}

function TOOL.BuildCPanel(panel)
	WireToolHelpers.MakePresetControl(panel, "wire_button")

	ModelPlug_AddToCPanel_Multi(
		panel,
		{	button = "Normal",
			button_small = "Small"
		},
		"wire_button", "Model:", 6
	)
	panel:CheckBox("Toggle", "wire_button_toggle")
	panel:CheckBox("Output Entity", "wire_button_entityout")
	panel:NumSlider("Value On:", "wire_button_value_on", -10, 10, 1)
	panel:NumSlider("Value Off:", "wire_button_value_off", -10, 10, 1)
end

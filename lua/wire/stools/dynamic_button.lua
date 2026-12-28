WireToolSetup.setCategory( "Input, Output" )
WireToolSetup.open( "dynamic_button", "Dynamic Button", "gmod_wire_dynamic_button", nil, "Dynamic Buttons" )

if CLIENT then
	language.Add( "tool.wire_dynamic_button.name", "Dynamic Button Tool (Wire)" )
	language.Add( "tool.wire_dynamic_button.desc", "Changes its output, color and material when pressed or toggled" )
	TOOL.Information = { { name = "left", text = "Create/Update " .. TOOL.Name } }

	WireToolSetup.setToolMenuIcon( "icon16/add.png" )
end
WireToolSetup.BaseLang()
WireToolSetup.SetupMax( 20 )

if SERVER then
	function TOOL:GetConVars()
		return self:GetClientNumber( "toggle" ) ~= 0, self:GetClientNumber( "value_on" ), self:GetClientNumber( "value_off" ),
			self:GetClientInfo( "description" ), self:GetClientNumber( "entityout" ) ~= 0, self:GetClientInfo( "material_on" ), self:GetClientInfo( "material_off" ),
			self:GetClientNumber( "on_r" ), self:GetClientNumber( "on_g" ), self:GetClientNumber( "on_b" ),
			self:GetClientNumber( "off_r" ), self:GetClientNumber( "off_g" ), self:GetClientNumber( "off_b" )
	end

	-- Uses default WireToolObj:MakeEnt's WireLib.MakeWireEnt function
end

TOOL.ClientConVar = {
	model = "models/bull/ranger.mdl",
	model_category = "dynamic_button",
	toggle = "0",
	value_off = "0",
	value_on = "1",
	description = "",
	entityout = "0",
	material_on  = "bull/dynamic_button_1",
	material_off = "bull/dynamic_button_0",
	on_r = 0,
	on_g = 255,
	on_b = 0,
	off_r = 255,
	off_g = 0,
	off_b = 0
}

function TOOL.BuildCPanel(panel)
	WireToolHelpers.MakePresetControl(panel, "wire_dynamic_button")

	ModelPlug_AddToCPanel_Multi(
		panel,
		{	dynamic_button = "Normal",
			dynamic_button_small = "Small"
		},
		"wire_dynamic_button", "Model:", 1.3
	)

	panel:NumSlider("Value On:", "wire_dynamic_button_value_on", -10, 10, 1)
	panel:AddControl("ListBox", {
		Label = "Material On:",
		Options = list.Get( "WireDynamicButtonMaterialsOn" )
	} )

	panel:AddControl("Color", {
		Label = "Color On:",
		Red = "wire_dynamic_button_on_r",
		Green = "wire_dynamic_button_on_g",
		Blue = "wire_dynamic_button_on_b",
	})

	panel:NumSlider("Value Off:", "wire_dynamic_button_value_off", -10, 10, 1)
	panel:AddControl("ListBox", {
		Label = "Material Off:",
		Options = list.Get( "WireDynamicButtonMaterialsOff" )
	} )

	panel:AddControl("Color", {
		Label = "Color Off:",
		Red = "wire_dynamic_button_off_r",
		Green = "wire_dynamic_button_off_g",
		Blue = "wire_dynamic_button_off_b",
	})

	panel:CheckBox("Toggle", "wire_dynamic_button_toggle")
	panel:CheckBox("Output Entity", "wire_dynamic_button_entityout")
end

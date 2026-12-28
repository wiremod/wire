WireToolSetup.setCategory( "Visuals" )
WireToolSetup.open( "colorer", "Colorer", "gmod_wire_colorer", nil, "Colorers" )

if CLIENT then
	language.Add( "Tool.wire_colorer.name", "Colorer Tool (Wire)" )
	language.Add( "Tool.wire_colorer.desc", "Reads or changes the color of the entity hit by its beam" )
	TOOL.Information = { { name = "left", text = "Create/Update " .. TOOL.Name } }

	WireToolSetup.setToolMenuIcon( "icon16/color_wheel.png" )
end
WireToolSetup.BaseLang()
WireToolSetup.SetupMax( 20 )

if SERVER then
	function TOOL:GetConVars()
		return self:GetClientNumber( "outColor" ) ~= 0, self:GetClientNumber( "range" )
	end
end

TOOL.ClientConVar[ "Model" ] = "models/jaanus/wiretool/wiretool_siren.mdl"
TOOL.ClientConVar[ "outColor" ] = "0"
TOOL.ClientConVar[ "range" ] = "2000"

function TOOL.BuildCPanel(panel)
	WireToolHelpers.MakePresetControl(panel, "wire_colorer")
	WireDermaExts.ModelSelect(panel, "wire_colorer_model", list.Get( "Wire_Laser_Tools_Models" ), 1, true)
	panel:CheckBox("Output Color", "wire_colorer_outColor")
	panel:NumSlider("Max Range:", "wire_colorer_Range", 1, 10000, 2)
end

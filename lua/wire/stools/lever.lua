WireToolSetup.setCategory( "Input, Output" )
WireToolSetup.open( "lever", "Lever", "gmod_wire_lever", nil, "Levers" )

if CLIENT then
	language.Add( "tool.wire_lever.name", "Lever Tool (Wire)" )
	language.Add( "tool.wire_lever.desc", "Converts the lever's position into a value within a set range" )
	TOOL.Information = { { name = "left", text = "Create/Update " .. TOOL.Name } }

	WireToolSetup.setToolMenuIcon( "icon16/joystick.png" )
end
WireToolSetup.BaseLang()
WireToolSetup.SetupMax( 10 )

if SERVER then
	function TOOL:GetConVars()
		return self:GetClientNumber( "min" ), self:GetClientNumber( "max" )
	end

	-- Uses default WireToolObj:MakeEnt's WireLib.MakeWireEnt function
end

function TOOL:GetModel()
	return "models/props_wasteland/tram_leverbase01.mdl"
end

TOOL.ClientConVar = {
	min = 0,
	max = 1
}

function TOOL.BuildCPanel(panel)
	panel:NumSlider("Min Value:", "wire_lever_min", -10, 10, 2 )
	panel:NumSlider("Max Value:", "wire_lever_max", -10, 10, 2 )
end

WireToolSetup.setCategory( "Detection" )
WireToolSetup.open( "speedometer", "Speedometer", "gmod_wire_speedometer", nil, "Speedometers" )

if CLIENT then
	language.Add( "tool.wire_speedometer.name", "Speedometer Tool (Wire)" )
	language.Add( "tool.wire_speedometer.desc", "Measures speed in mph and km/h or velocity along each axis" )
	TOOL.Information = { { name = "left", text = "Create/Update " .. TOOL.Name } }

	WireToolSetup.setToolMenuIcon("icon16/webcam.png")
end
WireToolSetup.BaseLang()
WireToolSetup.SetupMax( 10 )

if SERVER then
	function TOOL:GetConVars()
		return tobool(self:GetClientNumber("xyz_mode")), tobool(self:GetClientNumber("angvel"))
	end
end

TOOL.Model = "models/jaanus/wiretool/wiretool_speed.mdl"
TOOL.ClientConVar = {
	xyz_mode = 0,
	angvel = 0
}

function TOOL.BuildCPanel(panel)
	panel:CheckBox("Split Outputs to X,Y,Z", "wire_speedometer_xyz_mode")
	panel:CheckBox("Add Angular Velocity Outputs", "wire_speedometer_AngVel")
end

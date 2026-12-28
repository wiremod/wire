WireToolSetup.setCategory( "Detection" )
WireToolSetup.open( "gyroscope", "Gyroscope", "gmod_wire_gyroscope", nil, "Gyroscopes" )

if CLIENT then
	language.Add( "Tool.wire_gyroscope.name", "Gyroscope Tool (Wire)" )
	language.Add( "Tool.wire_gyroscope.desc", "Outputs its pitch, yaw and roll in degrees" )
	TOOL.Information = { { name = "left", text = "Create/Update " .. TOOL.Name } }

	WireToolSetup.setToolMenuIcon( "icon16/arrow_refresh.png" )
end
WireToolSetup.BaseLang()
WireToolSetup.SetupMax( 10 )

if SERVER then
	function TOOL:GetConVars()
		return self:GetClientNumber("out180")~=0
	end
end

TOOL.ClientConVar = {
	model = "models/bull/various/gyroscope.mdl",
	out180 = 0,
}

function TOOL.BuildCPanel(panel)
	ModelPlug_AddToCPanel(panel, "gyroscope", "wire_gyroscope")
	panel:CheckBox("Output -180 to 180 instead of 0 to 360","wire_gyroscope_out180")
end

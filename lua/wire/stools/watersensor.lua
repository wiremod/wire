WireToolSetup.setCategory( "Detection" )
WireToolSetup.open( "watersensor", "Water Sensor", "gmod_wire_watersensor", nil, "Water Sensors" )

if CLIENT then
	language.Add( "Tool.wire_watersensor.name", "Water Sensor Tool (Wire)" )
	language.Add( "Tool.wire_watersensor.desc", "Outputs 1 when the sensor is in water and 0 when it is dry" )
	TOOL.Information = { { name = "left", text = "Create/Update " .. TOOL.Name } }

	WireToolSetup.setToolMenuIcon("icon16/water.png")
end
WireToolSetup.BaseLang()
WireToolSetup.SetupMax( 20 )

TOOL.ClientConVar = {
	model = "models/beer/wiremod/watersensor.mdl",
	modelsize = "",
}

function TOOL.BuildCPanel(panel)
	WireToolHelpers.MakeModelSizer(panel, "wire_watersensor_modelsize")
	ModelPlug_AddToCPanel(panel, "WaterSensor", "wire_watersensor")
end

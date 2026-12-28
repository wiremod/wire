WireToolSetup.setCategory( "Advanced" )
WireToolSetup.open( "dataport", "Data - Port", "gmod_wire_dataport", nil, "Data Ports" )

if ( CLIENT ) then
	language.Add( "Tool.wire_dataport.name", "Data port tool (Wire)" )
	language.Add( "Tool.wire_dataport.desc", "Maps eight Wire inputs and outputs to memory addresses 0 through 7" )
	TOOL.Information = { { name = "left", text = "Create/Update data port" } }

	WireToolSetup.setToolMenuIcon( "icon16/server_link.png" )
end
WireToolSetup.BaseLang()
WireToolSetup.SetupMax( 20 )

TOOL.ClientConVar[ "model" ] = "models/jaanus/wiretool/wiretool_gate.mdl"

if SERVER then
	-- Uses default WireToolObj:MakeEnt's WireLib.MakeWireEnt function
end

function TOOL.BuildCPanel(panel)
	ModelPlug_AddToCPanel(panel, "gate", "wire_dataport", nil, 4)
end

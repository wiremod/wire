WireToolSetup.setCategory( "Memory" )
WireToolSetup.open( "dhdd", "DHDD", "gmod_wire_dhdd", nil, "DHDDs" )

if CLIENT then
	language.Add( "Tool.wire_dhdd.name", "DHDD Tool (Wire)" )
	language.Add( "Tool.wire_dhdd.desc", "Keeps its stored data when you duplicate the contraption" )
	TOOL.Information = { { name = "left", text = "Create/Update " .. TOOL.Name } }

	TOOL.ClientConVar["model"] = "models/jaanus/wiretool/wiretool_gate.mdl"

	function TOOL.BuildCPanel( panel )
		ModelPlug_AddToCPanel(panel, "gate", "wire_dhdd", nil, 4)

		panel:Help("NOTE: The DHDD only saves the first\n512^2 values to prevent\nmassive dupe files and lag.")
	end

	WireToolSetup.setToolMenuIcon( "icon16/database.png" )
end
WireToolSetup.BaseLang()
WireToolSetup.SetupMax( 20 )

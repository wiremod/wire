WireToolSetup.setCategory( "Input, Output/Data Transfer" )
WireToolSetup.open( "twoway_radio", "Two-way Radio", "gmod_wire_twoway_radio", nil, "Two-way Radios" )

if ( CLIENT ) then
	language.Add( "Tool.wire_twoway_radio.name", "Two-Way Radio Tool (Wire)" )
	language.Add( "Tool.wire_twoway_radio.desc", "Exchanges four signals in each direction between two paired radios" )

	WireToolSetup.setToolMenuIcon("icon16/transmit.png")
end
WireToolSetup.BaseLang()
WireToolSetup.SetupMax( 20 )

TOOL.ClientConVar[ "model" ] = "models/props_lab/binderblue.mdl"

WireToolSetup.SetupLinking(true, "two-way radio")

function TOOL.BuildCPanel(panel)
	WireDermaExts.ModelSelect(panel, "wire_twoway_radio_model", list.Get( "Wire_radio_Models" ), 2, true)
end

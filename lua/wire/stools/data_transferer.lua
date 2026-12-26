WireToolSetup.setCategory( "Memory" )
WireToolSetup.open( "data_transferer", "Transferer", "gmod_wire_data_transferer", nil, "Transferers" )

if ( CLIENT ) then
	language.Add( "Tool.wire_data_transferer.name", "Data Transferer Tool (Wire)" )
	language.Add( "Tool.wire_data_transferer.desc", "Sends or receives eight values over a beam" )
	TOOL.Information = { { name = "left", text = "Create/Update " .. TOOL.Name } }

	WireToolSetup.setToolMenuIcon( "icon16/transmit_go.png" )
end
WireToolSetup.BaseLang()
WireToolSetup.SetupMax( 20 )

if SERVER then
	function TOOL:GetConVars()
		return self:GetClientNumber("Range"), self:GetClientNumber("DefaultZero") ~= 0, self:GetClientNumber("IgnoreZero") ~= 0
	end

	-- Uses default WireToolObj:MakeEnt's WireLib.MakeWireEnt function
end

TOOL.ClientConVar = {
	Model       = "models/jaanus/wiretool/wiretool_siren.mdl",
	Range       = "25000",
	DefaultZero = 0,
	IgnoreZero  = 0,
}

function TOOL.BuildCPanel(panel)
	WireToolHelpers.MakePresetControl(panel, "wire_data_transferer")
	ModelPlug_AddToCPanel(panel, "Laser_Tools", "wire_data_transferer")

	panel:NumSlider("Max Range:", "wire_data_transferer_Range", 1, 30000, 0)
	panel:CheckBox("Default To Zero", "wire_data_transferer_DefaultZero")
	panel:CheckBox("Ignore Zero", "wire_data_transferer_IgnoreZero")
end

WireToolSetup.setCategory( "Physics/Constraints" )
WireToolSetup.open( "grabber", "Grabber", "gmod_wire_grabber", nil, "Grabbers" )

if CLIENT then
	language.Add( "tool.wire_grabber.name", "Grabber Tool (Wire)" )
	language.Add( "tool.wire_grabber.desc", "Grabs and releases the prop in front of it" )
	language.Add( "tool.wire_grabber.right_0", "Link grabber to a prop that'll also be welded for stability" )
end
WireToolSetup.BaseLang()
WireToolSetup.SetupMax( 20 )

if SERVER then
	function TOOL:GetConVars()
		return self:GetClientNumber("Range"), self:GetClientNumber("Gravity")~=0
	end

	-- Uses default WireToolObj:MakeEnt's WireLib.MakeWireEnt function
end

TOOL.ClientConVar = {
	model	= "models/jaanus/wiretool/wiretool_range.mdl",
	Range	= 100,
	Gravity	= 1,
}

WireToolSetup.SetupLinking(true, "prop")

function TOOL:GetGhostMin( min )
	if self:GetModel() == "models/jaanus/wiretool/wiretool_grabber_forcer.mdl" then
		return min.z + 20
	end
	return min.z
end

function TOOL.BuildCPanel(panel)
	WireToolHelpers.MakePresetControl(panel, "wire_grabber")
	ModelPlug_AddToCPanel(panel, "Forcer", "wire_grabber", true, 1)
	panel:CheckBox("Disable Gravity", "wire_grabber_Gravity")
	panel:NumSlider("Max Range:", "wire_grabber_Range", 1, 10000, 0)
end

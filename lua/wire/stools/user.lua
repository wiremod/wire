WireToolSetup.setCategory("Other")
WireToolSetup.open("user", "User", "gmod_wire_user", nil, "Users")

if CLIENT then
	language.Add("tool.wire_user.name", "User Tool (Wire)")
	language.Add("tool.wire_user.desc", "Activates the entity in front of it as if a player pressed Use")
	TOOL.Information = { { name = "left", text = "Create/Update " .. TOOL.Name } }

	WireToolSetup.setToolMenuIcon( "icon16/user_add.png" )
end

WireToolSetup.BaseLang()
WireToolSetup.SetupMax(20)

TOOL.ClientConVar = {
	model = "models/jaanus/wiretool/wiretool_siren.mdl",
	range = 200
}

if SERVER then
	function TOOL:GetConVars()
		return self:GetClientNumber("range")
	end
end

function TOOL.BuildCPanel(panel)
	WireDermaExts.ModelSelect(panel, "wire_user_model", list.Get("Wire_Laser_Tools_Models"), 1, true)
	panel:NumSlider("Max Range:", "wire_user_range", 1, 1000, 1)
end

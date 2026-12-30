-- Author: mitterdoo (with help from Divran)

WireToolSetup.setCategory("Input, Output")
WireToolSetup.open("interactiveprop", "Interactive Prop", "gmod_wire_interactiveprop", nil, "Interactive Props")
if CLIENT then
	language.Add("tool.wire_interactiveprop.name", "Wire Interactive Prop")
	language.Add("tool.wire_interactiveprop.desc", "Opens a control panel where players can adjust the prop's outputs")
	TOOL.Information = { { name = "left", text = "Create/Update " .. TOOL.Name } }

	WireToolSetup.setToolMenuIcon("icon16/plugin.png")
end



TOOL.ClientConVar = {
	model = "models/props_lab/receiver01a.mdl"
}

if SERVER then
	function TOOL:GetDataTables()
		return {}
	end
end

WireToolSetup.BaseLang()
WireToolSetup.SetupMax(20)


function TOOL.BuildCPanel(panel)
	panel:AddControl("Header", { Description = "#tool.wire_interactiveprop.desc" })
	ModelPlug_AddToCPanel(panel, "InteractiveProp", "wire_interactiveprop", true)
end

WireToolSetup.setCategory( "Physics" )
WireToolSetup.open( "simple_explosive", "Explosives (Simple)", "gmod_wire_simple_explosive", nil, "Simple Explosives" )

if CLIENT then
	language.Add( "tool.wire_simple_explosive.name", "Simple Wired Explosives Tool" )
	language.Add( "tool.wire_simple_explosive.desc", "Explodes when the Detonate input matches the chosen trigger value" )
	TOOL.Information = {
		{ name = "left", text = "Create/Update " .. TOOL.Name },
		{ name = "reload", text = "Copy model" },
	}

	WireToolSetup.setToolMenuIcon("icon16/bomb.png")
end
WireToolSetup.BaseLang()
WireToolSetup.SetupMax( 20 )

if SERVER then
	function TOOL:GetConVars()
		return self:GetClientNumber( "trigger" ), self:GetClientNumber( "damage" ), self:GetClientNumber( "removeafter" )==1,
			self:GetClientNumber( "radius" )
	end
end

TOOL.ClientConVar = {
	model = "models/props_c17/oildrum001_explosive.mdl",
	modelman = "",
	trigger = 1,		-- Wire input value to cause the explosion
	damage = 200,		-- Damage to inflict
	radius = 300,
	removeafter = 0,
}
TOOL.ReloadSetsModel = true

function TOOL.BuildCPanel(panel)
	ModelPlug_AddToCPanel(panel, "Explosive", "wire_simple_explosive")
	panel:Help("This tool is deprecated as its functionality is contained within Wire Explosive, and will be removed soon.")
	panel:NumSlider("Trigger value:", "wire_simple_explosive_trigger", -10, 10, 0 )
	panel:NumSlider("Damage:", "wire_simple_explosive_damage", 0, 500, 0 )
	panel:NumSlider("Blast radius:", "wire_simple_explosive_radius", 1, 1500, 0 )
	panel:CheckBox("Remove on explosion","wire_simple_explosive_removeafter")
end

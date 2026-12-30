WireToolSetup.setCategory("Physics")
WireToolSetup.open("explosive", "Explosive", "gmod_wire_explosive", nil, "Explosives")

TOOL.ClientConVar = {
	model = "models/props_c17/oildrum001_explosive.mdl",
	effect = "Explosion",
	trigger = 1, -- Wire input value to cause the explosion
	damage = 200, -- Damage to inflict
	radius = 300,
	removeafter = 0,
	affectother = 0,
	notaffected = 0,
	delaytime = 0,
	delayreloadtime = 0,
	maxhealth = 100,
	bulletproof = 0,
	explosionproof = 0,
	explodeatzero = 1,
	resetatexplode = 1,
	fireeffect = 1,
	coloreffect = 1,
	invisibleatzero = 0,
}
TOOL.ReloadSetsModel = true

if (CLIENT) then
	language.Add("Tool.wire_explosive.name", "Wired Explosives Tool")
	language.Add("Tool.wire_explosive.desc", "Creates a charge with adjustable health, fuse time and blast radius")
	TOOL.Information = { { name = "left", text = "Create/Update " .. TOOL.Name } }

	WireToolSetup.setToolMenuIcon("icon16/bomb.png")
end
WireToolSetup.BaseLang()
WireToolSetup.SetupMax(10)

if SERVER then
	function TOOL:GetConVars()
		return self:GetClientNumber("trigger"), self:GetClientNumber("damage"), self:GetClientNumber("delaytime"), self:GetClientNumber("removeafter") ~= 0,
			self:GetClientNumber("radius"), self:GetClientNumber("affectother") ~= 0, self:GetClientNumber("notaffected") ~= 0, self:GetClientNumber("delayreloadtime"),
			self:GetClientNumber("maxhealth"), self:GetClientNumber("bulletproof") ~= 0, self:GetClientNumber("explosionproof") ~= 0, self:GetClientNumber("fallproof") ~= 0,
			self:GetClientNumber("explodeatzero") ~= 0, self:GetClientNumber("resetatexplode") ~= 0, self:GetClientNumber("fireeffect") ~= 0, self:GetClientNumber("coloreffect") ~= 0,
			self:GetClientNumber("invisibleatzero") ~= 0
	end

	-- Uses default WireToolObj:MakeEnt's WireLib.MakeWireEnt function
end

function TOOL.BuildCPanel(panel)
	WireToolHelpers.MakePresetControl(panel, "wire_explosive")
	ModelPlug_AddToCPanel(panel, "Explosive", "wire_explosive", nil, 3)
	panel:NumSlider("Trigger value:", "wire_explosive_trigger", -10, 10, 0)
	panel:NumSlider("Damage:", "wire_explosive_damage", 0, 500, 0)
	panel:NumSlider("Blast radius:", "wire_explosive_radius", 1, 1500, 0)
	panel:NumSlider("On fire time (delay after triggered before explosion):", "wire_explosive_delaytime", 0, 60, 2)
	panel:NumSlider("Delay after explosion before it can be triggered again:", "wire_explosive_delayreloadtime", 0, 60, 2)
	panel:CheckBox("Remove on explosion", "wire_explosive_removeafter")
	panel:CheckBox("Damaged/moved by other wired explosives", "wire_explosive_affectother")
	panel:CheckBox("Not moved by any physical damage", "wire_explosive_notaffected")
	panel:NumSlider("Max health:", "wire_explosive_maxhealth", 0, 500, 0)
	panel:CheckBox("Bullet proof", "wire_explosive_bulletproof")
	panel:CheckBox("Explosion proof", "wire_explosive_explosionproof")
	panel:CheckBox("Explode when health = zero", "wire_explosive_explodeatzero")
	panel:CheckBox("Reset health then", "wire_explosive_resetatexplode")
	panel:CheckBox("Enable fire effect on triggered", "wire_explosive_fireeffect")
	panel:CheckBox("Enable color change effect on damage", "wire_explosive_coloreffect")
	panel:CheckBox("Become invisible when health reaches 0", "wire_explosive_invisibleatzero")
end

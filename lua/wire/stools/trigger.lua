WireToolSetup.setCategory("Detection")
WireToolSetup.open("trigger", "Trigger", "gmod_wire_trigger", nil, "Triggers")

if CLIENT then
	language.Add("tool.wire_trigger.name", "Trigger Tool (Wire)")
	language.Add("tool.wire_trigger.desc", "Spawns a Trigger")
	TOOL.Information = { { name = "left", text = "Create/Update " .. TOOL.Name } }

	local draw_triggers = CreateClientConVar("wire_trigger_drawalltriggers", "0")

	local function DrawTriggers(triggers)
		cam.Start3D(EyePos(), EyeAngles())
			for _, ent in ipairs(triggers) do
				local trigger = ent:GetTriggerEntity()

				if trigger:IsValid() then
					render.DrawWireframeBox(trigger:GetPos(), angle_zero, trigger:OBBMins(), trigger:OBBMaxs(), Color(255, 255, 0), true)
					render.DrawLine(trigger:GetPos(), ent:GetPos(), Color(255, 255, 0))
				end
			end
		cam.End3D()
	end

	hook.Add("HUDPaint", "Wire_Trigger_Draw", function()
		if draw_triggers:GetBool() then
			DrawTriggers(ents.FindByClass("gmod_wire_trigger"))
		end
	end)

	function TOOL:DrawHUD()
		local ent = LocalPlayer():GetEyeTrace().Entity

		if ent:IsValid() and ent:GetClass() == "gmod_wire_trigger" and not draw_triggers:GetBool() then
			DrawTriggers({ent})
		end
	end

	WireToolSetup.setToolMenuIcon("icon16/webcam.png")
end

WireToolSetup.BaseLang()
WireToolSetup.SetupMax(64)

if SERVER then
	function TOOL:GetConVars()
		return self:GetClientNumber("filter"), self:GetClientBool("owneronly"), self:GetClientNumber("sizex"), self:GetClientNumber("sizey"), self:GetClientNumber("sizez"), self:GetClientNumber("offsetx"), self:GetClientNumber("offsety"), self:GetClientNumber("offsetz"), self:GetClientInfo("model")
	end
end

TOOL.ClientConVar = {
	model = "models/jaanus/wiretool/wiretool_siren.mdl",
	filter = 0,
	owneronly = 0,
	sizex = 64,
	sizey = 64,
	sizez = 64,
	offsetx = 0,
	offsety = 0,
	offsetz = 0,
}

function TOOL:RightClick(trace)
	local ent = trace.Entity

	if ent:IsValid() and ent:GetClass() == "gmod_wire_trigger" then
		if SERVER then
			local owner = self:GetOwner()
			WireLib.SetConvar(owner, "wire_trigger_sizex", ent.sizex)
			WireLib.SetConvar(owner, "wire_trigger_sizey", ent.sizey)
			WireLib.SetConvar(owner, "wire_trigger_sizez", ent.sizez)
			WireLib.SetConvar(owner, "wire_trigger_offsetx", ent.offsetx)
			WireLib.SetConvar(owner, "wire_trigger_offsety", ent.offsety)
			WireLib.SetConvar(owner, "wire_trigger_offsetz", ent.offsetz)
			WireLib.SetConvar(owner, "wire_trigger_filter", ent.filter)
			WireLib.SetConvar(owner, "wire_trigger_owneronly", ent.owneronly and 1 or 0)
			WireLib.SetConvar(owner, "wire_trigger_model", ent:GetModel())
		end

		return true
	end

	return false
end

function TOOL.BuildCPanel(panel)
	WireToolHelpers.MakePresetControl(panel, "wire_trigger")
	WireDermaExts.ModelSelect(panel, "wire_trigger_model", list.Get("Wire_Misc_Tools_Models"), 1, true)

	panel:CheckBox("Show all triggers", "wire_trigger_drawalltriggers")
	panel:CheckBox("Owner's stuff only", "wire_trigger_owneronly")

	local combobox = panel:ComboBox("Filter", "wire_trigger_filter")
	combobox:AddChoice("Everything", 0)
	combobox:AddChoice("Only players", 1)
	combobox:AddChoice("Only non-players", 2)

	panel:NumSlider("Size X", "wire_trigger_sizex", -1000, 1000, 64)
	panel:NumSlider("Size Y", "wire_trigger_sizey", -1000, 1000, 64)
	panel:NumSlider("Size Z", "wire_trigger_sizez", -1000, 1000, 64)
	panel:NumSlider("Offset X", "wire_trigger_offsetx", -1000, 1000, 0)
	panel:NumSlider("Offset Y", "wire_trigger_offsety", -1000, 1000, 0)
	panel:NumSlider("Offset Z", "wire_trigger_offsetz", -1000, 1000, 0)
end

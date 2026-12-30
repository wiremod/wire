WireToolSetup.setCategory("Detection")
WireToolSetup.open("ranger", "Ranger", "gmod_wire_ranger", nil, "Rangers")

if CLIENT then
	language.Add("Tool.wire_ranger.name", "Ranger Tool (Wire)")
	language.Add("Tool.wire_ranger.desc", "Measures distance along a beam and reports what it hits")
	TOOL.Information = { { name = "left", text = "Create/Update " .. TOOL.Name } }

	WireToolSetup.setToolMenuIcon("icon16/webcam.png")
end
WireToolSetup.BaseLang()
WireToolSetup.SetupMax(10)

if SERVER then
	function TOOL:GetConVars()
		return self:GetClientNumber("range"), self:GetClientNumber("default_zero") ~= 0, self:GetClientNumber("show_beam") ~= 0, self:GetClientNumber("ignore_world") ~= 0,
			self:GetClientNumber("trace_water") ~= 0, self:GetClientNumber("out_dist") ~= 0, self:GetClientNumber("out_pos") ~= 0, self:GetClientNumber("out_vel") ~= 0,
			self:GetClientNumber("out_ang") ~= 0, self:GetClientNumber("out_col") ~= 0, self:GetClientNumber("out_val") ~= 0, self:GetClientNumber("out_sid") ~= 0,
			self:GetClientNumber("out_uid") ~= 0, self:GetClientNumber("out_eid") ~= 0, self:GetClientNumber("out_hnrm") ~= 0, self:GetClientNumber("hires") ~= 0
	end
end

TOOL.ClientConVar = {
	model = "models/jaanus/wiretool/wiretool_range.mdl",
	range = 1500,
	default_zero = 1,
	show_beam = 1,
	ignore_world = 0,
	trace_water = 0,
	out_dist = 1,
	out_pos = 0,
	out_vel = 0,
	out_ang = 0,
	out_col = 0,
	out_val = 0,
	out_sid = 0,
	out_uid = 0,
	out_eid = 0,
	out_hnrm = 0,
	hires = 0,
}

function TOOL.BuildCPanel(panel)
	ModelPlug_AddToCPanel(panel, "Laser_Tools", "wire_ranger")
	panel:NumSlider("Range:", "wire_ranger_range", 1, 1000, 2)
	panel:CheckBox("Default to zero", "wire_ranger_default_zero")
	panel:CheckBox("Show Beam", "wire_ranger_show_beam")
	panel:CheckBox("Ignore world", "wire_ranger_ignore_world")
	panel:CheckBox("Hit water", "wire_ranger_trace_water")
	panel:CheckBox("Output Distance", "wire_ranger_out_dist")
	panel:CheckBox("Output Position", "wire_ranger_out_pos")
	panel:CheckBox("Output Velocity", "wire_ranger_out_vel")
	panel:CheckBox("Output Angle", "wire_ranger_out_ang")
	panel:CheckBox("Output Color", "wire_ranger_out_col")
	panel:CheckBox("Output Value", "wire_ranger_out_val")
	panel:CheckBox("Output SteamID(number)", "wire_ranger_out_sid")
	panel:CheckBox("Output UniqueID", "wire_ranger_out_uid")
	panel:CheckBox("Output Entity+EntID", "wire_ranger_out_eid")
	panel:CheckBox("Output HitNormal", "wire_ranger_out_hnrm")
	panel:CheckBox("High Resolution", "wire_ranger_hires")
end

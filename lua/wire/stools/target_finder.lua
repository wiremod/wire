WireToolSetup.setCategory("Detection/Beacon")
WireToolSetup.open("target_finder", "Target Finder", "gmod_wire_target_finder", nil, "Target Finders")

if CLIENT then
	language.Add("Tool.wire_target_finder.name", "Target Finder Beacon Tool (Wire)")
	language.Add("Tool.wire_target_finder.desc", "Finds and tracks nearby entities that match your filters")

	TOOL.Information = { { name = "left", text = "Create/Update " .. TOOL.Name } }

	WireToolSetup.setToolMenuIcon("icon16/find.png")
end
WireToolSetup.BaseLang()
WireToolSetup.SetupMax(20)

if SERVER then
	CreateConVar("wire_target_finders_maxtargets", 10)
	CreateConVar("wire_target_finders_maxbogeys", 30)
	function TOOL:GetConVars()
		return self:GetClientNumber("maxrange"), self:GetClientNumber("players") ~= 0, self:GetClientNumber("npcs") ~= 0, self:GetClientInfo("npcname"),
			self:GetClientNumber("beacons") ~= 0, self:GetClientNumber("hoverballs") ~= 0, self:GetClientNumber("thrusters") ~= 0, self:GetClientNumber("props") ~= 0,
			self:GetClientInfo("propmodel"), self:GetClientNumber("vehicles") ~= 0, self:GetClientInfo("playername"), self:GetClientNumber("casesen") ~= 0,
			self:GetClientNumber("rpgs") ~= 0, self:GetClientNumber("painttarget") ~= 0, self:GetClientNumber("minrange"), self:GetClientNumber("maxtargets"),
			self:GetClientNumber("maxbogeys"), self:GetClientNumber("notargetowner") ~= 0, self:GetClientInfo("entityfil"), self:GetClientNumber("notownersstuff") ~= 0,
			self:GetClientInfo("steamname"), self:GetClientNumber("colorcheck") ~= 0, self:GetClientNumber("colortarget") ~= 0,
			self:GetClientNumber("pcolR"), self:GetClientNumber("pcolG"), self:GetClientNumber("pcolB"), self:GetClientNumber("pcolA"),
			self:GetClientNumber("checkbuddylist") ~= 0, self:GetClientNumber("onbuddylist") ~= 0
	end
end

TOOL.ClientConVar = {
	model = "models/beer/wiremod/targetfinder.mdl",
	modelsize = "",
	minrange = 1,
	maxrange = 1000,
	players = 0,
	npcs = 1,
	npcname = "",
	beacons = 0,
	hoverballs = 0,
	thrusters = 0,
	props = 0,
	propmodel = "",
	vehicles = 0,
	playername = "",
	steamname = "",
	colorcheck = 0,
	colortarget = 0,
	pcolR = 255,
	pcolG = 255,
	pcolB = 255,
	pcolA = 255,
	casesen = 0,
	rpgs = 0,
	painttarget = 1,
	maxtargets = 1,
	maxbogeys = 1,
	notargetowner = 0,
	notownersstuff = 0,
	entityfil = "",
	checkbuddylist = 0,
	onbuddylist = 0,
}

function TOOL:Reload(trace)
	if SERVER then
		WireLib.SetConvar(self:GetOwner(), "wire_target_finder_entityfil", trace.Entity:IsValid() and trace.Entity:GetClass() or "")
	end

	return true
end

function TOOL.BuildCPanel(panel)
	WireToolHelpers.MakePresetControl(panel, "wire_target_finder")
	WireToolHelpers.MakeModelSizer(panel, "wire_target_finder_modelsize")
	ModelPlug_AddToCPanel(panel, "TargetFinder", "wire_target_finder", true, 1)
	panel:NumSlider("Minimum Range:", "wire_target_finder_minrange", 1, 10000, 0)
	panel:NumSlider("Maximum Range:", "wire_target_finder_maxrange", 1, 10000, 0)
	panel:NumSlider("Maximum number of targets to track:", "wire_target_finder_maxtargets", 1, 10, 0)
	panel:NumSlider("Max number of bogeys (closest):", "wire_target_finder_maxbogeys", 0, 30, 0)
	panel:NumSlider("Minimum Range:", "wire_target_finder_minrange", 1, 1000, 0)
	panel:CheckBox("Target players", "wire_target_finder_players")
	panel:CheckBox("Do not target owner", "wire_target_finder_notargetowner")
	panel:CheckBox("Do not target owner's stuff", "wire_target_finder_notownersstuff")
	panel:CheckBox("Target NPCs", "wire_target_finder_npcs")
	panel:TextEntry("NPC(s) Filter:", "wire_target_finder_npcname")
	panel:CheckBox("Target Locators", "wire_target_finder_beacons")
	panel:CheckBox("Target Hoverballs", "wire_target_finder_hoverballs")
	panel:CheckBox("Target Thrusters", "wire_target_finder_thrusters")
	panel:CheckBox("Target Props", "wire_target_finder_props")
	panel:TextEntry("Prop Model(s) Filter:", "wire_target_finder_propmodel")
	panel:CheckBox("Target Vehicles", "wire_target_finder_vehicles")
	panel:CheckBox("Target RPGs", "wire_target_finder_rpgs")
	panel:CheckBox("Paint Target", "wire_target_finder_painttarget")
	panel:CheckBox("Case Sensitive", "wire_target_finder_casesen")
	panel:TextEntry("Name(s) Filter:", "wire_target_finder_playername")
	panel:TextEntry("Entity Name(s):", "wire_target_finder_entityfil")
	panel:TextEntry("SteamID(s) Filter:", "wire_target_finder_steamname")
	panel:CheckBox("Color Filter", "wire_target_finder_colorcheck")
	panel:CheckBox("Color Target/Skip", "wire_target_finder_colortarget")
	panel:NumSlider("Red:", "wire_target_finder_pcolR", 0, 255, 0)
	panel:NumSlider("Green:", "wire_target_finder_pcolG", 0, 255, 0)
	panel:NumSlider("Blue:", "wire_target_finder_pcolB", 0, 255, 0)
	panel:NumSlider("Alpha:", "wire_target_finder_pcolA", 0, 255, 0)
	panel:CheckBox("Check Prop Protection Buddy List (EXPERIMENTAL!)", "wire_target_finder_checkbuddylist")
	panel:CheckBox("Target Only Buddies (EXPERIMENTAL!)", "wire_target_finder_onbuddylist")
end

WireToolSetup.setCategory( "Physics/Force" )
WireToolSetup.open( "thruster", "Thruster", "gmod_wire_thruster", nil, "Thrusters" )

if CLIENT then
	language.Add( "tool.wire_thruster.name", "Thruster Tool (Wire)" )
	language.Add( "tool.wire_thruster.desc", "Applies thrust along a fixed axis with strength set by the input" )
	TOOL.Information = { { name = "left", text = "Create/Update " .. TOOL.Name } }
end
WireToolSetup.BaseLang()
WireToolSetup.SetupMax( 10 )

TOOL.ClientConVar = {
	force		= 1500,
	force_min	= 0,
	force_max	= 10000,
	model		= "models/props_c17/lampShade001a.mdl",
	bidir		= 1,
	soundname 	= "",
	oweffect	= "fire",
	uweffect	= "same",
	owater		= 1,
	uwater		= 1,
}

if SERVER then
	function TOOL:GetConVars()
		return self:GetClientNumber( "force" ), self:GetClientNumber( "force_min" ), self:GetClientNumber( "force_max" ), self:GetClientInfo( "oweffect" ),
			self:GetClientInfo( "uweffect" ), self:GetClientNumber( "owater" ) ~= 0, self:GetClientNumber( "uwater" ) ~= 0, self:GetClientNumber( "bidir" ) ~= 0,
			self:GetClientInfo( "soundname" )
	end
end

function WireToolHelpers.MakeThrusterEffects(panel, mode)
	local effects = {
		["No Effects"] = "none",
		["Flames"] = "fire",
		["Plasma"] = "plasma",
		["#Smoke"] = "smoke",
		["Smoke Random"] = "smoke_random",
		["Smoke Do it Yourself"] = "smoke_diy",
		["Exhaust"] = "exhaust",
		["Exhaust Do it Yourself"] = "exhaust_diy",
		["Rings"] = "rings",
		["Rings Growing"] = "rings_grow",
		["Rings Shrinking"] = "rings_shrink",
		["Bubbles"] = "bubble",
		["Magic"] = "magic",
		["Magic Random"] = "magic_color",
		["Magic Do It Yourself"] = "magic_diy",
		["Colors"] = "color",
		["Colors Random"] = "color_random",
		["Colors Do It Yourself"] = "color_diy",
		["#Blood"] = "blood",
		["#Money"] = "money",
		["Sperms"] = "sperm",
		["Feathers"] = "feather",
		["Candy Cane"] = "candy_cane",
		["Goldstar"] = "goldstar",
		["Water Small"] = "water_small",
		["Water Medium"] = "water_medium",
		["Water Big"] = "water_big",
		["Water Huge"] = "water_huge",
		["Striderblood Small"] = "striderblood_small",
		["Striderblood Medium"] = "striderblood_medium",
		["Striderblood Big"] = "striderblood_big",
		["Striderblood Huge"] = "striderblood_huge",
		["More Sparks"] = "more_sparks",
		["Spark Fountain"] = "spark_fountain",
		["Jetflame"] = "jetflame",
		["Jetflame Do It Yourself"] = "jetflame_diy",
		["Jetflame Blue"] = "jetflame_blue",
		["Jetflame Red"] = "jetflame_red",
		["Jetflame Purple"] = "jetflame_purple",
		["Comic Balls"] = "balls",
		["Comic Balls Random"] = "balls_random",
		["Comic Balls Fire Colors"] = "balls_firecolors",
		["Souls"] = "souls",
		["Fire and Smoke"] = "fire_smoke",
		["Fire and Smoke Huge"] = "fire_smoke_big",
		["Flamethrower"] = "flamethrower",
		["5 Growing Rings"] = "rings_grow_rings",
		["Color and Magic"] = "color_magic",
	}

	local function addEffectList(label, convar)
		local category = vgui.Create("DCollapsibleCategory")
		category:SetSize(0, 50)
		category:SetExpanded(0)
		category:SetLabel(label)

		local ctrl = vgui.Create("MatSelect", category)
		ctrl:SetItemWidth(128)
		ctrl:SetItemHeight(128)
		ctrl:SetConVar(convar)
		for name, mat in pairs(effects) do
			ctrl:AddMaterialEx(name, "gui/thrustereffects/" .. mat, mat, { [convar] = mat })
		end

		category:SetContents(ctrl)
		panel:AddItem(category)
	end

	addEffectList("Overwater Effect List", mode .. "_oweffect")
	effects["Same as over water"] = "same"
	addEffectList("Underwater Effect List", mode .. "_uweffect")
end

function TOOL.BuildCPanel(panel)
	WireToolHelpers.MakePresetControl(panel, "wire_thruster")
	WireDermaExts.ModelSelect(panel, "wire_thruster_model", list.Get( "ThrusterModels" ), 4, true)
	WireToolHelpers.MakeThrusterEffects(panel, "wire_thruster")

	local lst = {}
	for k,v in pairs( list.Get("ThrusterSounds") ) do
		lst[k] = {}
		for k2,v2 in pairs( v ) do
			lst[k]["wire_"..k2] = v2
		end
	end

	panel:AddControl( "ComboBox", { Label = "Select sound", MenuButton = "0", Options = lst } )

	panel:NumSlider("Force multiplier:", "wire_thruster_force", 1, 10000, 0)
	panel:NumSlider("Input threshold:", "wire_thruster_force_min", -10000, 10000, 0):SetTooltip("If the input force is below this amount, the thruster will not fire.")
	panel:NumSlider("Force maximum:", "wire_thruster_force_max", -10000, 10000, 0)
	panel:CheckBox("Bi-directional", "wire_thruster_bidir")
	panel:CheckBox("Works out of water", "wire_thruster_owater")
	panel:CheckBox("Works under water", "wire_thruster_uwater")
end

-- Allow some custom models for thrusters
list.Set( "ThrusterModels", "models/props_junk/garbage_metalcan001a.mdl", {} )
list.Set( "ThrusterModels", "models/jaanus/thruster_flat.mdl", {} )
list.Set( "ThrusterModels", "models/fasteroid/computerfan.mdl", {} )
list.Set( "ThrusterModels", "models/jaanus/wiretool/wiretool_speed.mdl", {} )

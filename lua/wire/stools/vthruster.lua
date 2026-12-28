WireToolSetup.setCategory( "Physics/Force" )
WireToolSetup.open( "vthruster", "Vector Thruster", "gmod_wire_vectorthruster", nil, "Vector Thrusters" )

if ( CLIENT ) then
	language.Add( "Tool.wire_vthruster.name", "Vector Thruster Tool (Wire)" )
	language.Add( "Tool.wire_vthruster.desc", "Directs thrust using a vector or pitch and yaw angles" )

	TOOL.Information = {
		{ name = "left_0", stage = 0, text = "Create/Update " .. TOOL.Name },
		{ name = "left_1", stage = 1, text = "Set the Angle, hold Shift to lock to 45 degrees" },
	}
end
WireToolSetup.BaseLang()
WireToolSetup.SetupMax( 10 )

TOOL.ClientConVar[ "force" ] = "1500"
TOOL.ClientConVar[ "force_min" ] = "0"
TOOL.ClientConVar[ "force_max" ] = "10000"
TOOL.ClientConVar[ "model" ] = "models/jaanus/wiretool/wiretool_speed.mdl"
TOOL.ClientConVar[ "bidir" ] = "1"
TOOL.ClientConVar[ "soundname" ] = ""
TOOL.ClientConVar[ "oweffect" ] = "fire"
TOOL.ClientConVar[ "uweffect" ] = "same"
TOOL.ClientConVar[ "owater" ] = "1"
TOOL.ClientConVar[ "uwater" ] = "1"
TOOL.ClientConVar[ "mode" ] = "0"
TOOL.ClientConVar[ "angleinputs" ] = "0"
TOOL.ClientConVar[ "lengthismul" ] = "0"

if SERVER then
	function TOOL:GetConVars()
		return self:GetClientNumber( "force" ), self:GetClientNumber( "force_min" ), self:GetClientNumber( "force_max" ), self:GetClientInfo( "oweffect" ),
			self:GetClientInfo( "uweffect" ), self:GetClientNumber( "owater" ) ~= 0, self:GetClientNumber( "uwater" ) ~= 0, self:GetClientNumber( "bidir" ) ~= 0,
			self:GetClientInfo( "soundname" ), self:GetClientNumber( "mode" ), self:GetClientNumber( "angleinputs" ) ~= 0, self:GetClientNumber( "lengthismul" ) ~= 0
	end
end

function TOOL:LeftClick( trace )
	local numobj = self:NumObjects()

	local ply = self:GetOwner()

	if (numobj == 0) then
		if IsValid(trace.Entity) and trace.Entity:IsPlayer() then return false end

		-- If there's no physics object then we can't constraint it!
		if ( SERVER and not util.IsValidPhysicsObject( trace.Entity, trace.PhysicsBone ) ) then return false end
		if (CLIENT) then return true end

		local ent = WireToolObj.LeftClick_Make(self, trace, ply )
		if isbool(ent) then return ent end
		if IsValid(ent) then
			undo.Create("WireVThruster")
				undo.AddEntity( ent )
				undo.SetPlayer( ply )
			undo.Finish()

			ply:AddCleanup( "wire_vthrusters", ent )

			ent:GetPhysicsObject():EnableMotion( false )
			self:ReleaseGhostEntity()

			self:SetObject(1, trace.Entity, trace.HitPos, trace.Entity:GetPhysicsObjectNum(trace.PhysicsBone), trace.PhysicsBone, trace.HitNormal)
			self:SetObject(2, ent, trace.HitPos, ent:GetPhysicsObject(), 0, trace.HitNormal)
			self:SetStage(1)
		end
	else
		if (CLIENT) then return true end

		local anchor, wire_thruster = self:GetEnt(1), self:GetEnt(2)
		local anchorbone = self:GetBone(1)

		local const = WireLib.Weld(wire_thruster, anchor, anchorbone, true, false)
		if const then ply:AddCleanup( "wire_vthrusters", const ) end

		local Phys = wire_thruster:GetPhysicsObject()
		Phys:EnableMotion( true )

		self:ClearObjects()
	end

	return true
end

local degrees = 0

function TOOL:Think()
	if (self:NumObjects() > 0) then
		if ( SERVER ) then
			local Phys2 = self:GetPhys(2)
			local Norm2 = self:GetNormal(2)
			local cmd = self:GetOwner():GetCurrentCommand()
			degrees = degrees + cmd:GetMouseX() * 0.05
			local ra = degrees
			if (self:GetOwner():KeyDown(IN_SPEED)) then ra = math.Round(ra/45)*45 end
			local Ang = Norm2:Angle()
			Ang.pitch = Ang.pitch + 90
			Ang:RotateAroundAxis(Norm2, ra)
			Phys2:SetAngles( Ang )
			Phys2:Wake()
		end
	else
		WireToolObj.Think(self) -- Basic ghost
	end
end

if (CLIENT) then
	function TOOL:FreezeMovement()
		return self:GetStage() == 1
	end
end

function TOOL:Holster()
	if self:NumObjects() > 0 and IsValid(self:GetEnt(2)) then
		self:GetEnt(2):Remove()
	end
	self:ClearObjects()
end

function TOOL.BuildCPanel(panel)
	WireToolHelpers.MakePresetControl(panel, "wire_vthruster")
	WireDermaExts.ModelSelect(panel, "wire_vthruster_model", list.Get( "ThrusterModels" ), 4, true)
	WireToolHelpers.MakeThrusterEffects(panel, "wire_vthruster")

	local lst = {}
	for k,v in pairs( list.Get("ThrusterSounds") ) do
		lst[k] = {}
		for k2,v2 in pairs( v ) do
			lst[k]["wire_v"..k2] = v2
		end
	end
	panel:AddControl( "ListBox", { Label = "Select sound", Options = lst } )

	panel:NumSlider("Force multiplier:", "wire_vthruster_force", 1, 10000, 2 )
	panel:NumSlider("Input threshold:", "wire_vthruster_force_min", -10000, 10000, 2 ):SetTooltip("If the input force is below this amount, the thruster will not fire.")
	panel:NumSlider("Force maximum:", "wire_vthruster_force_max", -10000, 10000, 2 )
	panel:CheckBox("Bi-directional", "wire_vthruster_bidir")
	panel:CheckBox("Works out of water", "wire_vthruster_owater")
	panel:CheckBox("Works under water", "wire_vthruster_uwater")

	panel:AddControl("ListBox", {
		Label = "Mode:",
		Options = {
			["XYZ Local"]			= { wire_vthruster_mode = "0" },
			["XYZ World"]			= { wire_vthruster_mode = "1" },
			["XY Local, Z World"]	= { wire_vthruster_mode = "2" },
		}
	})

	panel:CheckBox("Use Yaw/Pitch Inputs Instead", "wire_vthruster_angleinputs")
	panel:CheckBox("Use Vector Length for Mul", "wire_vthruster_lengthismul")
end

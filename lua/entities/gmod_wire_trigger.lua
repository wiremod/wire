AddCSLuaFile()

DEFINE_BASECLASS("base_wire_entity")
ENT.PrintName = "Wire Trigger"
ENT.WireDebugName = "Trigger"

function ENT:SetupDataTables()
	self:NetworkVar("Entity", 0, "TriggerEntity")
end

if CLIENT then return end

function ENT:PrepareOverlayData()
	local tab = self:GetTable()
	self:SetOverlayText(string.format("Triggers on:\n%s%s\nSize: (%.2f, %.2f, %.2f)\nOffset: (%.2f, %.2f, %.2f)", tab.filter == 1 and "Only players" or tab.filter == 2 and "Only non-players" or "Everything", tab.owneronly and " (owner only)" or "", tab.sizex, tab.sizey, tab.sizez, tab.offsetx, tab.offsety, tab.offsetz))
end

function ENT:Initialize()
	self:PhysicsInit(SOLID_VPHYSICS)
	self:PhysWake()

	WireLib.CreateInputs(self, {
		"Size [VECTOR]",
		"Offset [VECTOR]",
		"Owneronly",
		"Filter"
	})

	WireLib.CreateOutputs(self, {
		"EntCount",
		"Entities [ARRAY]",
		"Entered (Entity that entered the trigger entity bounds last) [ENTITY]",
		"Exited (Entity that left the trigger entity bounds last) [ENTITY]"
	})
end

function ENT:Setup(filter, owneronly, sizex, sizey, sizez, offsetx, offsety, offsetz)
	filter = math.Clamp(math.floor(filter), 0, 2)
	sizex = math.Clamp(sizex, -1000, 1000)
	sizey = math.Clamp(sizey, -1000, 1000)
	sizez = math.Clamp(sizez, -1000, 1000)
	offsetx = math.Clamp(offsetx, -1000, 1000)
	offsety = math.Clamp(offsety, -1000, 1000)
	offsetz = math.Clamp(offsetz, -1000, 1000)

	self.filter = filter
	self.sizex = sizex
	self.sizey = sizey
	self.sizez = sizez
	self.offsetx = offsetx
	self.offsety = offsety
	self.offsetz = offsetz
	self.owneronly = tobool(owneronly)

	local trigger_size = Vector(sizex, sizey, sizez)
	local mins, maxs = trigger_size / -2, trigger_size / 2

	local trigger_offset = Vector(offsetx, offsety, offsetz)
	local old_trigger = self:GetTriggerEntity()

	if IsValid(old_trigger) then
		old_trigger:SetCollisionBounds(mins, maxs)
		old_trigger:SetPos(self:LocalToWorld(trigger_offset))
		old_trigger:Reset()
	else
		local trigger = ents.Create("gmod_wire_trigger_entity")
		trigger:SetPos(self:LocalToWorld(trigger_offset))
		trigger:SetAngles(self:GetAngles())
		trigger:PhysicsInit(SOLID_BBOX)
		trigger:SetMoveType(MOVETYPE_NONE)
		trigger:SetSolid(SOLID_BBOX)
		trigger:SetParent(self)
		trigger:Spawn()

		trigger:SetCollisionBounds(mins, maxs)
		trigger:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE)
		trigger:SetNoDraw(true)
		trigger:SetTrigger(true)

		self:SetTriggerEntity(trigger)
		trigger.TriggerEntity = self

		self:DeleteOnRemove(trigger)
		trigger:DeleteOnRemove(self)
	end
end

function ENT:TriggerInput(name, value)
	if name == "Size" then
		local trigger = self:GetTriggerEntity()
		self.sizex, self.sizey, self.sizez = value:Unpack()
		trigger:SetCollisionBounds(value / -2, value / 2)
	elseif name == "Offset" then
		local trigger = self:GetTriggerEntity()
		self.offsetx, self.offsety, self.offsetz = value:Unpack()
		trigger:SetPos(self:LocalToWorld(value))
	elseif name == "Owneronly" then
		self.owneronly = tobool(value)
	elseif name == "Filter" then
		self.filter = math.Clamp(math.floor(value), 0, 2)
	end
end

duplicator.RegisterEntityClass("gmod_wire_trigger", WireLib.MakeWireEnt, "Data", "filter", "owneronly", "sizex", "sizey", "sizez", "offsetx", "offsety", "offsetz" )

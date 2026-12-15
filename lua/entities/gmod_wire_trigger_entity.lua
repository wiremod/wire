AddCSLuaFile()

ENT.Base = "base_anim"
ENT.DisableDuplicator = true

if CLIENT then return end

function ENT:Initialize()
	self.EntsInside = {}
end

function ENT:Reset()
	self.EntsInside = {}

	local trigger = self.TriggerEntity
	WireLib.TriggerOutput(trigger, "EntCount", 0)
	WireLib.TriggerOutput(trigger, "Entities", self.EntsInside)
	WireLib.TriggerOutput(trigger, "Entered", NULL)
	WireLib.TriggerOutput(trigger, "Exited", NULL)
end

function ENT:StartTouch(touch_ent)
	local trigger = self.TriggerEntity
	if trigger == touch_ent then return end

	local filter = trigger.filter
	local is_player = touch_ent:IsPlayer()

	if (filter == 1 and not is_player) or (filter == 2 and is_player) then
		return
	end

	if trigger.owneronly and (WireLib.GetOwner(touch_ent) or is_player and touch_ent) ~= WireLib.GetOwner(trigger) then
		return
	end

	table.insert(self.EntsInside, touch_ent)
	WireLib.TriggerOutput(trigger, "EntCount", #self.EntsInside)
	WireLib.TriggerOutput(trigger, "Entities", self.EntsInside)
	WireLib.TriggerOutput(trigger, "Entered", touch_ent, nil, true)
end

function ENT:EndTouch(touch_ent)
	local trigger = self.TriggerEntity
	if trigger == touch_ent then return end

	local filter = trigger.filter
	local is_player = touch_ent:IsPlayer()

	if (filter == 1 and not is_player) or (filter == 2 and is_player) then
		return
	end

	for index, ent in ipairs(self.EntsInside) do
		if ent == touch_ent then
			table.remove(self.EntsInside, index)
			break
		end
	end

	WireLib.TriggerOutput(trigger, "EntCount", #self.EntsInside)
	WireLib.TriggerOutput(trigger, "Entities", self.EntsInside)
	WireLib.TriggerOutput(trigger, "Exited", touch_ent, nil, true)
end

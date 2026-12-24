AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

DEFINE_BASECLASS( "base_wire_entity" )
ENT.WireDebugName = "MultiSegmentLcdScreen"



function ENT:InitInteractive()
	local model = self:GetModel()
	local outputs = {"Memory"}
	local interactivemodel = WireLib.GetInteractiveModel(model)
	for i=1, #interactivemodel.widgets do
		outputs[i+1] = interactivemodel.widgets[i].name
	end
	self.BlockInput = false
	self.NextPrompt = 0
	self.Outputs=WireLib.CreateOutputs(self,outputs)
	self.IsInteractive = true
	self:UpdateOverlay()
end

util.AddNetworkString("wire_multisegmentlcd_init")

function ENT:Initialize()
	self:PhysicsInit(SOLID_VPHYSICS)
	self:SetMoveType(MOVETYPE_VPHYSICS)
	self:SetSolid(SOLID_VPHYSICS)

	self.InteractiveData = {}
	self.IsInteractive = false
	if WireLib.IsValidInteractiveModel(self:GetModel()) then
		self:InitInteractive()
	else
		self.Outputs = WireLib.CreateOutputs(self, { "Memory" })
	end

	self.ScreenMinX = -256
	self.ScreenMinY = -256
	self.ScreenMaxX = 256
	self.ScreenMaxY = 256
	
	self.Memory = {}
	self.Cache = GPUCacheManager(self,true)
end

function ENT:SendSerializedTree(ply)
	if self.Tree == nil then return end
	local serialized = util.Compress(WireLib.von.serialize(self.Tree))
	if #serialized > 60000 then
		return
	end
	WireLib.netStart(self)
		net.WriteEntity(self)
		net.WriteUInt(#serialized,16)
		net.WriteData(serialized)
		net.WriteUInt(self.ScreenMaxX,16)
		net.WriteUInt(self.ScreenMaxY,16)
		net.WriteUInt(self.ScreenMinX,16)
		net.WriteUInt(self.ScreenMinY,16)
		net.WriteUInt(self.Fgblue,8)
		net.WriteUInt(self.Fggreen,8)
		net.WriteUInt(self.Fgred,8)
		net.WriteUInt(self.Fgalpha,8)
		net.WriteUInt(self.Bgblue,8)
		net.WriteUInt(self.Bggreen,8)
		net.WriteUInt(self.Bgred,8)
		net.WriteUInt(self.Bgalpha,8)
		net.WriteUInt(self.XorMask,8)
	WireLib.netEnd(ply)
end

function ENT:Retransmit(ply)
	self:SendSerializedTree(ply)
	
	self.Cache:Flush()
	for address,value in pairs(self.Memory) do
		self.Cache:Write(address,value)
	end
	self.Cache:Flush(ply)
end

function ENT:Setup(IsInteractive, ScreenMaxX, ScreenMaxY,ScreenMinX,ScreenMinY, Bgred,Bggreen,Bgblue,Bgalpha,Fgred,Fggreen,Fgblue,Fgalpha,XorMask)
	self.IsInteractive = WireLib.IsValidInteractiveModel(self:GetModel()) and (IsInteractive)
	self.ScreenMaxX = ScreenMaxX or self.ScreenMaxX
	self.ScreenMaxY = ScreenMaxY or self.ScreenMaxY
	self.ScreenMinX = ScreenMinX or self.ScreenMinX
	self.ScreenMinY = ScreenMinY or self.ScreenMinY
	self.Fgblue = Fgblue or 45
	self.Fggreen = Fggreen or 91
	self.Fgred = Fgred or 45
	self.Fgalpha = Fgalpha or 255
	self.Bgblue = Bgblue or 15
	self.Bggreen = Bggreen or 178
	self.Bgred = Bgred or 148
	self.Bgalpha = Bgalpha or 255
	self.XorMask = XorMask or 0
	self:Retransmit()
end

function ENT:ReadCell(Address)
	Address = math.floor(Address)
	if Address < 0 then return nil end

	return self.Memory[Address]
end

function ENT:WriteCell(Address, value)
	Address = math.floor(Address)
	if Address < 0 then return false end

	self.Memory[Address] = value
	self.Cache:Write(Address, value)
	return true
end

function ENT:TriggerInput(iname, value)

end

function ENT:Think()
	self.Cache:Flush()
	self:NextThink(CurTime()+0.01)
	return true
end


function ENT:ReceiveData()
	if not self.IsInteractive then return end
	local data = WireLib.GetInteractiveModel(self:GetModel()).widgets
	for i = 1, #data do
		WireLib.TriggerOutput(self, data[i].name, net.ReadFloat())
	end
end


function ENT:UpdateOverlay()
	if not self.IsInteractive then
		return
	end

	txt = ""
	if IsValid(self.User) then
		txt = "In use by: " .. self.User:Nick()
	end

	self:SetOverlayText(txt)
end



function ENT:Prompt( ply )
	if not self.IsInteractive then return end
	if ply then
		if CurTime() < self.NextPrompt then return end -- anti spam
		self.NextPrompt = CurTime() + 0.1

		if IsValid( self.User ) then
			WireLib.AddNotify(ply,"That interactive prop is in use by another player!",NOTIFY_ERROR,5,6)
			return
		end

		self.User = ply

		net.Start( "wire_interactiveprop_show" )
			net.WriteEntity( self )
		net.Send( ply )
	else
		self:Prompt( self:GetPlayer() ) -- prompt for owner
	end
end

function ENT:Use(ply)
	if not IsValid( ply ) then return end
	self:Prompt( ply )
end

function ENT:Unprompt()
	if not self.IsInteractive then return end
	self.User = nil
end

function ENT:BuildDupeInfo()
	local info = BaseClass.BuildDupeInfo( self ) or {}
	info.Tree = self.Tree
	return info
end

function ENT:ApplyDupeInfo(ply, ent, info, GetEntByID)
	self.Tree = info.Tree
	ent.Tree = info.Tree
	BaseClass.ApplyDupeInfo(self, ply, ent, info, GetEntByID)
	ent:Retransmit()
end

duplicator.RegisterEntityClass("gmod_wire_multisegmentlcd", WireLib.MakeWireEnt, "Data", "IsInteractive", "ScreenMaxX", "ScreenMaxY","ScreenMinX", "ScreenMinY", "Bgred", "Bggreen", "Bgblue", "Bgalpha", "Fgred", "Fggreen", "Fgblue", "Fgalpha", "XorMask")

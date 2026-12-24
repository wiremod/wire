local Editor = {}

OFFSET = -3
ALIGN = -2
GROUP = -1
UNION = 0
POLY = 2
MATRIX = 3
SegmentTypeNames = {
[GROUP] = "Group",
[UNION] = "Union",
[POLY] = "Poly",
[MATRIX] = "Matrix",
[ALIGN] = "Align",
[OFFSET] = "Offset",
}

function Editor:Init()
	self.SegmentTree = {
		Type=GROUP,
		X=0,
		Y=0,
		Children=
		{
		
		}
	}

	self.DraggingWorld = false
	self.DraggingNode = nil
	self.DraggingOffset = { 0, 0 }
	self.DraggingPolyVert = nil
	
	
	
	self.SelectedSegments = nil
	self.SelectedSegment = nil
	self.SelectedVert = nil
	self.Selecting = nil

	self.LastMousePos = { 0, 0 }
	self.MouseDown = false

	self.GateSize = FPGANodeSize
	self.GridSize = self.GateSize * 2
	self.GridEnabled = true

	self.IOSize = 2

	self.BackgroundColor = Color(40, 40, 40, 255)
	self.GridColor = Color(50, 50, 50, 255)
	self.SelectionColor = Color(220, 220, 100, 255)
	
	self.ZoomHideThreshold = 2
	self.ZoomThreshold = 7
	
	self.LastFrameTime = SysTime()
	
	self.Mode = POLY
	self.Zoom = 5
	self.Position = {0,0}
	
	self.LocalXX = self.Zoom
	self.LocalXY = 0
	self.LocalYX = 0
	self.LocalYY = self.Zoom
	self.LocalX = self:GetWide() / 2 - self.Position[1]*self.Zoom
	self.LocalY = self:GetTall() / 2 - self.Position[2]*self.Zoom
	
	self.ScreenMinX = -256
	self.ScreenMinY = -256
	self.ScreenMaxX = 256
	self.ScreenMaxY = 256
end

function Editor:SetMode(mode)
	self.Mode = mode
end

local function Transform(self,x,y)
	return x*self.LocalXX+y*self.LocalXY+self.LocalX, x*self.LocalYX+y*self.LocalYY+self.LocalY
end

local function TransformOffset(self,x,y)
	return {
		x*self.LocalXX+y*self.LocalXY,
		x*self.LocalYX+y*self.LocalYY
	}
end


local function PushTransform(self,X,Y,XX,XY,YX,YY)
	self.TransformStack[#self.TransformStack + 1] = {self.LocalX,self.LocalY,self.LocalXX,self.LocalXY,self.LocalYX,self.LocalYY}
	local oXX = self.LocalXX
	local oXY = self.LocalXY
	local oYX = self.LocalYX
	local oYY = self.LocalYY
	
	local nX = X*oXX+Y*oXY
	local nY = X*oYX+Y*oYY
	local nXX = oXX*XX + oXY*YX
	local nXY = oXY*YY + oXX*XY
	local nYX = oYX*XX + oYY*YX
	local nYY = oYY*YY + oYX*XY
	
	self.LocalX = self.LocalX+nX
	self.LocalY = self.LocalY+nY
	
	self.LocalXX = nXX
	self.LocalXY = nXY
	self.LocalYX = nYX
	self.LocalYY = nYY
end

local function PopTransform(self)
	self.LocalX,self.LocalY,self.LocalXX,self.LocalXY,self.LocalYX,self.LocalYY = unpack(self.TransformStack[#self.TransformStack])
	self.TransformStack[#self.TransformStack] = nil
end

local function ResetTransform(self)
	self.LocalX,self.LocalY,self.LocalXX,self.LocalXY,self.LocalYX,self.LocalYY = 0,0,1,0,0,1
	self.TransformStack = {}
end

local function PolyDimensions(self,poly)
	PushTransform(self,poly.X,poly.Y,1,0,0,1)
	local minx, miny = Transform(self, poly.Poly[1].x, poly.Poly[1].y)
	local maxx, maxy = minx, miny
	for i, v in ipairs(poly.Poly) do
		x, y = Transform(self, v.x, v.y)
		minx, miny = math.min(minx, x), math.min(miny, y)
		maxx, maxy = math.max(maxx, x), math.max(maxy, y)
	end
	PopTransform(self)
	return minx, miny, maxx, maxy
end

local function MatrixDimensions(self,matrix)
	PushTransform(self,matrix.X,matrix.Y,1,0,0,1)
	local w,h = matrix.W*matrix.OffsetX,matrix.H*matrix.OffsetY
	local x1,y1 = Transform(self,0,0)
	local x2,y2 = Transform(self,w,0)
	local x3,y3 = Transform(self,w,h)
	local x4,y4 = Transform(self,0,h)
	PopTransform(self)
	return math.min(x1,x2,x3,x4), math.min(y1,y2,y3,y4), math.max(x1,x2,x3,x4), math.max(y1,y2,y3,y4)
end

function LoopToTris(poly)
	poly = table.Copy(poly)
	if #poly == 3 then
		return poly
	end
	local tries = 0
	local tris = {}
	local i = 0
	while #poly > 3 do
		tries = tries + 1
		i = i%#poly+1
		local a = poly[i]
		local b = poly[i%#poly+1]
		local c = poly[(i+1)%#poly+1]
		local lax = a.x-b.x
		local lay = a.y-b.y
		local la = a.y*lax-a.x*lay
		
		local lbx = b.x-c.x
		local lby = b.y-c.y
		local lb = b.y*lbx-b.x*lby
		
		local lcx = c.x-a.x
		local lcy = c.y-a.y
		local lc = c.y*lcx-c.x*lcy
		
		if (c.y*lax - c.x*lay) > la then
			goto fail
		end
		

		for j,p in ipairs(poly) do
			if j == i or j == (i%#poly+1) or j == ((i+1)%#poly+1) then
				goto skip
			end
			local lpa = p.y*lax - p.x*lay
			local lpb = p.y*lbx - p.x*lby
			local lpc = p.y*lcx - p.x*lcy
			if lpa <= la and lpb <= lb and lpc <= lc then
				goto fail
			end
			::skip::
		end
		
		tris[#tris+1] = a
		tris[#tris+1] = b
		tris[#tris+1] = c
		table.remove(poly,i%#poly+1)
		tries = 0
		
		::fail::
		if tries > #poly then
			break
		end
	end
	
	tris[#tris+1] = poly[1]
	tris[#tris+1] = poly[2]
	tris[#tris+1] = poly[3]
	return tris
end


local function DrawPoly(self,poly)
	local selected = poly == self.SelectedSegment
	local hoveredvert = poly == self.HoveredPvKey
	local hoverededge = poly == self.HoveredPeKey
	PushTransform(self,poly.X or 0,poly.Y or 0,1,0,0,1)
	local origdraw = surface.GetDrawColor()
	if selected then
		surface.SetDrawColor(255,192,192,255)
	end
	
	for i,p in ipairs(poly.Poly) do
		local op = poly.Poly[i%#poly.Poly+1]
		local x1,y1 = Transform(self,p.x,p.y)
		local x2,y2 = Transform(self,op.x,op.y)
		if hoverededge and i == self.HoveredPeIndex then
			surface.SetDrawColor(255,0,255,255)
			surface.DrawLine(x1,y1,x2,y2)
			if selected then
				surface.SetDrawColor(255,192,192,255)
			else
				surface.SetDrawColor(255,255,255,255)
			end
		else
			surface.DrawLine(x1,y1,x2,y2)
		end
	end
	
	surface.SetDrawColor(255,255,0,255)
	for i,p in ipairs(poly.Poly) do
		local m = Matrix()
		local px,py = Transform(self,p.x,p.y)
		if hoveredvert and i == self.HoveredPvIndex then
			surface.SetDrawColor(255,0,255,255)
			surface.DrawRect(px-4,py-4,8,8)
			surface.SetDrawColor(255,255,0,255)
		elseif selected and i == self.SelectedVert then
			surface.SetDrawColor(255,0,0,255)
			surface.DrawRect(px-4,py-4,8,8)
			surface.SetDrawColor(255,255,0,255)
		else
			surface.DrawRect(px-4,py-4,8,8)
		end
	end
	if hoveredvert and self.HoveredPvIndex == 0 then
		surface.SetDrawColor(255,0,255,255)
	elseif selected then
		surface.SetDrawColor(0,255,255,255)
	else
		surface.SetDrawColor(0,255,0,255)
	end
	local px,py = Transform(self,0,0)
	surface.DrawRect(px,py,8,8)
	surface.SetDrawColor(origdraw)
	PopTransform(self)
	
	return PolyDimensions(self,poly)
end

local function DrawMatrix(self,matrix)
	local selected = matrix == self.SelectedSegment
	local hovered = matrix == self.HoveredPvKey
	
	PushTransform(self,matrix.X or 0,matrix.Y or 0,1,0,0,1)
	
	local origdraw = surface.GetDrawColor()
	
	if selected then
		surface.SetDrawColor(255,192,192,255)
	end
	
	for y = 0,matrix.H-1 do
		for x = 0,matrix.W-1 do
			local ax,ay = x*matrix.OffsetX,y*matrix.OffsetY
			local bx,by = ax+matrix.ScaleW,ay+matrix.ScaleH
			local x1,y1 = Transform(self,ax,ay)
			local x2,y2 = Transform(self,ax,by)
			local x3,y3 = Transform(self,bx,by)
			local x4,y4 = Transform(self,bx,ay)
			
			surface.DrawLine(x1,y1,x2,y2)
			surface.DrawLine(x2,y2,x3,y3)
			surface.DrawLine(x3,y3,x4,y4)
			surface.DrawLine(x4,y4,x1,y1)
		end
	end
	if hovered then
		surface.SetDrawColor(255,0,255,255)
	elseif selected then
		surface.SetDrawColor(0,255,255,255)
	else
		surface.SetDrawColor(0,255,0,255)
	end
	local px,py = Transform(self,0,0)
	surface.DrawRect(px,py,8,8)
	surface.SetDrawColor(origdraw)
	PopTransform(self)
	
	return MatrixDimensions(self,matrix)
end

local function DrawGroup(self,group)
	if #group.Children == 0 then
		return
	end
	
	
	local angle = math.rad(group.Rotation or 0)
	PushTransform(self,group.X or 0,group.Y or 0,math.cos(angle),
	math.sin(angle),
	-math.sin(angle),
	math.cos(angle))
	PushTransform(self,0,0,1,
	-(group.SkewX or 0),
	(group.SkewY or 0),
	1)
	local minx, miny = nil, nil
	local maxx, maxy = minx, miny
	
	local px,py = Transform(self,0,0)
	
	if self.SelectedSegment == group then
		surface.SetDrawColor(255, 128, 255, 48)
	else
		surface.SetDrawColor(192, 192, 192, 16)
	end
	
	for k,v in ipairs(group.Children) do
		if v.X ~= nil then
			local vx,vy = Transform(self,v.X,v.Y)
			surface.DrawLine(px,py,vx,vy)
		end
	end
	
	surface.SetDrawColor(group.R or 255,group.G or 255,group.B or 255,group.A or 255)
	

	for k,v in ipairs(group.Children) do
		local nminx, nminy, nmaxx, nmaxy
		if v.Type == GROUP then
			nminx, nminy, nmaxx, nmaxy = DrawGroup(self,v)
		elseif v.Type == UNION then
			nminx, nminy, nmaxx, nmaxy = DrawGroup(self,v)
		elseif v.Type == POLY then 
			nminx, nminy, nmaxx, nmaxy = DrawPoly(self,v)
		elseif v.Type == MATRIX then 
			nminx, nminy, nmaxx, nmaxy = DrawMatrix(self,v)
		end
		
		if nminx ~= nil then
			minx, miny = math.min(nminx, minx or nminx), math.min(nminy, miny or nminy)
			maxx, maxy = math.max(nmaxx, maxx or nmaxx), math.max(nmaxy, maxy or nmaxy)
		end
	end
	surface.SetDrawColor(group.R or 255,group.G or 255,group.B or 255,group.A or 255)
	if minx ~= nil then
		surface.DrawOutlinedRect(minx,miny,(maxx-minx),(maxy-miny))
	end
	
	PopTransform(self)
	PopTransform(self)


	return minx,miny,maxx,maxy
end

local function MoveSelectGroup(self,group, deltaX, deltaY, exclude)
	local snapincrement = GetConVar("wire_multisegmentlcd_snapinc"):GetFloat()
	local angle = math.rad(group.Rotation or 0)
	PushTransform(self,0,0,1,
	(group.SkewX or 0),
	-(group.SkewY or 0),
	1)
	PushTransform(self,0,0,math.cos(-angle),
	math.sin(-angle),
	-math.sin(-angle),
	math.cos(-angle))
	local deltaX, deltaY = Transform(self,deltaX,deltaY)
	
	local dx = deltaX
	local dy = deltaY
	
	if snapincrement > 0.001 then
		group.accX = group.accX + dx
		group.accY = group.accY + dy
		if math.abs(group.accX) > snapincrement or math.abs(group.accY) >= snapincrement then
			dx = math.floor(group.accX/snapincrement+0.5)*snapincrement
			dy = math.floor(group.accY/snapincrement+0.5)*snapincrement
			
			group.accX = group.accX - dx
			group.accY = group.accY - dy
		else
			dx = 0
			dy = 0
		end
	end
	
	
	
	for i,v in ipairs(group.Children) do
		if v == exclude then
			goto skip
		end
		if v.Type == GROUP or v.Type == UNION  then
			MoveSelectGroup(self,v, deltaX, deltaY, exclude)
		else
			v.X = v.X + dx
			v.Y = v.Y + dy
		end
		::skip::
	end
	PopTransform(self)
	PopTransform(self)
end

function Editor:PaintHelp()
	local x, y = self:PosToScr(0, 0)

	surface.SetFont("FPGAText")
	surface.SetTextColor(255, 255, 255)

	local helpText = [[Drag segments and draw selections with the left mouse button,
		and drag around the plane with the right mouse button.

		'C' creates a segement at the cursor position (select which type of segment at the top bar)
		'Ctrl+left click' or 'X' deletes the segment or the vertex under the cursor

		'Ctrl + C' copies the selected segments (relative to mouse position)
		'Ctrl + V' pastes the copied segments (relative to mouse position)

		The tree view on the top right shows what order the segments are in memory
		The properties view on the bottom right gives you global properties (like snapping) and properties of the thing you selected

		Each segment is is a bit in the memory of the display, there are 8 bits (segments) per cell.
		By default, the LSB is the first segment. You can use the XOR mask to change the order of the bits. (7 makes it MSB)
		Polys are filled shapes, they can be concave.
		Matrices generate a grid of squares with specified dimensions in a raster order. (left to right, top to bottom)
		
		Groups lay the members linearly one after another ends. Like C structs
		Unions lay the members in the same spot for every one. Segments with multiple bits still have their internal order. Like C unions.
		Both of them can be rotated, sheared, and change color of the segments they contain.
		
		Align will pad the current bit index to the nearest multiple of what the alignment value is.
		Offset is just a blank segment that occupies whatever number of bits.
	]]

	for line in helpText:gmatch("([^\n]*)\n?") do
		local tx, ty = surface.GetTextSize(line)
		surface.SetTextPos(x - tx / 2, y - ty / 2)
		surface.DrawText(line)
		y = y + ty
	end
end

function Editor:Paint()
	local width = self:GetWide()
	local height = self:GetTall()
	local snapincrement = GetConVar("wire_multisegmentlcd_snapinc"):GetFloat()
	-- Update animation frame time
	self.LastFrameTime = SysTime()

	surface.SetDrawColor(self.BackgroundColor)
	draw.NoTexture()
	surface.DrawRect(0, 0, width, height)
	
	-- detects if mouse is let go outside of the window
	if not input.IsMouseDown(MOUSE_RIGHT) then
		self.DraggingWorld = nil
	end
	if not input.IsMouseDown(MOUSE_LEFT) then
		self.DraggingNode = nil
		self.DrawingConnection = nil
		self.DrawingSelection = nil
	end

	local x, y = self:CursorPos()
	
	local dx, dy = self.LastMousePos[1] - x, self.LastMousePos[2] - y
	-- moving the plane
	if self.DraggingWorld then
		self.Position = { self.Position[1] + dx * (1 / self.Zoom), self.Position[2] + dy * (1 / self.Zoom) }
	end
	local wx, wy = self:ScrToPos(x, y)
	
	if self.DraggingPolyVert then
		self.LocalX,self.LocalY,self.LocalXX,self.LocalXY,self.LocalYX,self.LocalYY = unpack(self.DraggingPolyVert[5])
		wx, wy = Transform(self,wx, wy)
		if self.DraggingPolyVert[2] == 0 then
			local poly = self.DraggingPolyVert[1]
			local origX = poly.X
			local origY = poly.Y
			poly.X = wx-self.DraggingPolyVert[3]
			poly.Y = wy-self.DraggingPolyVert[4]
			if snapincrement > 0.001 then
				poly.X = math.floor(poly.X/snapincrement + 0.5)*snapincrement
				poly.Y = math.floor(poly.Y/snapincrement + 0.5)*snapincrement
			end
			if self.SelectedSegments ~= nil then
				ResetTransform(self)
				MoveSelectGroup(self,self.SelectedSegments, -dx/self.Zoom, -dy/self.Zoom, poly)
			end
		else
			local vert = self.DraggingPolyVert[1].Poly[self.DraggingPolyVert[2]]
			vert.x = wx-self.DraggingPolyVert[3]
			vert.y = wy-self.DraggingPolyVert[4]
			if snapincrement > 0.001 then
				vert.x = math.floor(vert.x/snapincrement + 0.5)*snapincrement
				vert.y = math.floor(vert.y/snapincrement + 0.5)*snapincrement
			end
		end
	end
	
	
	self:PaintGrid()
	
	ResetTransform(self)
	self.HoveredPvKey,self.HoveredPvIndex = self:GetPolyVertAt(wx, wy)
	if self.HoveredPvKey == nil then
		self.HoveredPeKey,self.HoveredPeIndex = self:GetPolyEdgeAt(wx, wy)
	end
	
	self.LocalXX = self.Zoom
	self.LocalXY = 0
	self.LocalYX = 0
	self.LocalYY = self.Zoom
	self.LocalX = self:GetWide() / 2 - self.Position[1]*self.Zoom
	self.LocalY = self:GetTall() / 2 - self.Position[2]*self.Zoom
	
	surface.SetDrawColor(255, 255, 255, 255)
	self.TransformStack = {}
	self.SegmentTree.X = 0
	self.SegmentTree.Y = 0
	if #self.SegmentTree.Children == 0 then
		self:PaintHelp()
	end
	self.minx,self.miny,self.maxx,self.maxy = DrawGroup(self,self.SegmentTree)
	
	if self.SelectedSegments then
		self.SelectedSegments.HasColor = true
		self.SelectedSegments.G = 0
		DrawGroup(self,self.SelectedSegments)
		self.SelectedSegments.HasColor = nil
		self.SelectedSegments.G = nil
	end
	if self.Selecting ~= nil then
		local sminx = math.min(self.Selecting.x,wx)
		local sminy = math.min(self.Selecting.y,wy)
		local smaxx = math.max(self.Selecting.x,wx)
		local smaxy = math.max(self.Selecting.y,wy)
		sminx,sminy = self:PosToScr(sminx,sminy)
		smaxx,smaxy = self:PosToScr(smaxx,smaxy)
		surface.SetDrawColor(255, 255, 255, 255)
		surface.DrawOutlinedRect(sminx-1,sminy-1,smaxx-sminx+2,smaxy-sminy+2)
	end
	
	self.ScreenMaxX = self.DraggingMaxX and wx or self.ScreenMaxX
	self.ScreenMaxY = self.DraggingMaxY and wy or self.ScreenMaxY
	self.ScreenMinX = self.DraggingMinX and wx or self.ScreenMinX
	self.ScreenMinY = self.DraggingMinY and wy or self.ScreenMinY
	
	local screenminx,screenminy = self:PosToScr(self.ScreenMinX,self.ScreenMinY)
	local screenmaxx,screenmaxy = self:PosToScr(self.ScreenMaxX,self.ScreenMaxY)
	
	surface.DrawOutlinedRect(screenminx-1,screenminy-1,screenmaxx-screenminx+2,screenmaxy-screenminy+2)
	
	if math.abs(x-screenmaxx-4) < 4 and math.abs(y-screenmaxy-4) < 4 then 
		surface.SetDrawColor(255, 0, 255, 255)
	else
		surface.SetDrawColor(255, 255, 255, 255)
	end
	surface.DrawRect(screenmaxx,screenmaxy,8,8)
	
	if math.abs(x-screenminx+4) < 4 and math.abs(y-screenminy+4) < 4 then 
		surface.SetDrawColor(255, 0, 255, 255)
	else
		surface.SetDrawColor(255, 255, 255, 255)
	end
	surface.DrawRect(screenminx-8,screenminy-8,8,8)
	
	local x, y = self:CursorPos()
	self.LastMousePos = { x, y }
	
	self.ParentPanel.C.MatrixProps:SetParent(self.ParentPanel.C.Invisible)
	self.ParentPanel.C.VertProps:SetParent(self.ParentPanel.C.Invisible)
	self.ParentPanel.C.BlankProps:SetParent(self.ParentPanel.C.Invisible)
	self.ParentPanel.C.GroupProps:SetParent(self.ParentPanel.C.Invisible)
	self.ParentPanel.C.Properties:SetParent(self.ParentPanel.C.Invisible)
	
	if self.SelectedSegment then
		self.ParentPanel.C.Properties:SetParent(self.ParentPanel.C.PropList)
		self.ParentPanel.C.Prop_X:SetValue(self.SelectedSegment.X)
		self.ParentPanel.C.Prop_Y:SetValue(self.SelectedSegment.Y)
		self.ParentPanel.C.Prop_Name:SetValue(self.SelectedSegment.Text or "")
		
		
		if self.SelectedSegment.Type == POLY and self.SelectedVert ~= nil then
			self.ParentPanel.C.VertProps:SetParent(self.ParentPanel.C.PropList)
			self.ParentPanel.C.Vert_X:SetValue(self.SelectedSegment.Poly[self.SelectedVert].x)
			self.ParentPanel.C.Vert_Y:SetValue(self.SelectedSegment.Poly[self.SelectedVert].y)
		end
		
		if self.SelectedSegment.Type == MATRIX then
			self.ParentPanel.C.MatrixProps:SetParent(self.ParentPanel.C.PropList)
			self.ParentPanel.C.Matrix_W:SetValue(self.SelectedSegment.W)
			self.ParentPanel.C.Matrix_H:SetValue(self.SelectedSegment.H)
			self.ParentPanel.C.Matrix_ScaleW:SetValue(self.SelectedSegment.ScaleW)
			self.ParentPanel.C.Matrix_ScaleH:SetValue(self.SelectedSegment.ScaleH)
			self.ParentPanel.C.Matrix_OffsetX:SetValue(self.SelectedSegment.OffsetX)
			self.ParentPanel.C.Matrix_OffsetY:SetValue(self.SelectedSegment.OffsetY)
		end
		
		if self.SelectedSegment.Type == ALIGN or self.SelectedSegment.Type == OFFSET then
			self.ParentPanel.C.BlankProps:SetParent(self.ParentPanel.C.PropList)
			self.ParentPanel.C.Blank_Size:SetValue(self.SelectedSegment.Size)
		end
		
		if self.SelectedSegment.Type == GROUP or self.SelectedSegment.Type == UNION then
			self.ParentPanel.C.GroupProps:SetParent(self.ParentPanel.C.PropList)
			self.ParentPanel.C.Group_SkewX:SetValue(self.SelectedSegment.SkewX or 0)
			self.ParentPanel.C.Group_SkewY:SetValue(self.SelectedSegment.SkewY or 0)
			self.ParentPanel.C.Group_Rotation:SetValue(self.SelectedSegment.Rotation or 0)
			self.ParentPanel.C.Group_HasColor:SetValue(self.SelectedSegment.HasColor)
			self.ParentPanel.C.Group_Color:SetColor(Color(
				self.SelectedSegment.R or 255, 
				self.SelectedSegment.G or 255,
				self.SelectedSegment.B or 255,
				self.SelectedSegment.A or 255))
		end
	end
	
	
	
end

function Editor:SetData(data)
	local ok, data = pcall(WireLib.von.deserialize, data)
	if not ok then
		self:ClearData()
		self.C.Name:SetValue("corrupt")
		return
	end
	
	if data.Position then self.Position = data.Position else self.Position = { 0, 0 } end
	if data.Zoom then self.Zoom = data.Zoom else self.Zoom = 5 end
	if data.SegmentTree then self.SegmentTree = data.SegmentTree end
	if data.ScreenMaxX then self.ScreenMaxX = data.ScreenMaxX end
	if data.ScreenMaxY then self.ScreenMaxY = data.ScreenMaxY end
	if data.ScreenMinX then self.ScreenMinX = data.ScreenMinX end
	if data.ScreenMinY then self.ScreenMinY = data.ScreenMinY end
end

function Editor:GetData()
	self.SegmentTree.X = 0 -- -((self.minx or 0)-self.LocalX)/self.Zoom
	self.SegmentTree.Y = 0 -- -((self.miny or 0)-self.LocalY)/self.Zoom
	return WireLib.von.serialize({
			SegmentTree = self.SegmentTree,
			Position = self.Position,
			Zoom = self.Zoom,
			ScreenMaxX = self.ScreenMaxX,
			ScreenMaxY = self.ScreenMaxY,
			ScreenMinX = self.ScreenMinX,
			ScreenMinY = self.ScreenMinY
		}, false)
end

function Editor:ClearData()
	self.Position = { 0, 0 }
	self.Zoom = 5
	self.SegmentTree = {
		Type=GROUP,
		X=0,
		Y=0,
		Children=
		{
		
		}
	}
end

function Editor:PaintGrid()
	if not self.GridEnabled then return end

	local gridSize = self.GridSize * self.Zoom
	if gridSize < 5 then return end

	local screenW = self:GetWide()
	local screenH = self:GetTall()

	local startX = math.floor((self.Position[1] - screenW / (2 * self.Zoom)) / self.GridSize) * self.GridSize
	local endX = math.ceil((self.Position[1] + screenW / (2 * self.Zoom)) / self.GridSize) * self.GridSize
	local startY = math.floor((self.Position[2] - screenH / (2 * self.Zoom)) / self.GridSize) * self.GridSize
	local endY = math.ceil((self.Position[2] + screenH / (2 * self.Zoom)) / self.GridSize) * self.GridSize

	surface.SetDrawColor(self.GridColor)

	for x = startX, endX, self.GridSize do
		local sx, sy1 = self:PosToScr(x, startY)
		local _, sy2 = self:PosToScr(x, endY)
		surface.DrawLine(sx, sy1, sx, sy2)
	end

	for y = startY, endY, self.GridSize do
		local sx1, sy = self:PosToScr(startX, y)
		local sx2, _ = self:PosToScr(endX, y)
		surface.DrawLine(sx1, sy, sx2, sy)
	end
end

-- EDITING

function Editor:CreateMatrix(x, y)
	local group = nil
	local children = nil
	if group ~= nil then
		children = group.Children
	end
	
	if children == nil then
		children = self.SegmentTree.Children
		group = self.SegmentTree
	end
	local n = {Type=MATRIX, X=x,Y=y,OffsetX=8,OffsetY=8,W=4,H=4,ScaleW=7,ScaleH=7}
	children[#children+1] = n
end

function Editor:CreatePoly(x, y)
	local group = nil
	local children = nil
	if group ~= nil then
		children = group.Children
	end
	
	if children == nil then
		children = self.SegmentTree.Children
		group = self.SegmentTree
	end
	local snapincrement = GetConVar("wire_multisegmentlcd_snapinc"):GetFloat()
	if snapincrement > 0.001 then
		x = math.floor(x/snapincrement + 0.5)*snapincrement
		y = math.floor(y/snapincrement + 0.5)*snapincrement
	end
	local n = {Type=POLY, X=x,Y=y, Poly={{x=-math.max(1,snapincrement)*2,y=-math.max(1,snapincrement)*2},{x=math.max(1,snapincrement)*2,y=0},{x=0,y=math.max(1,snapincrement)*2}}}
	children[#children+1] = n
end

-- KEYBOARD

function Editor:OnKeyCodePressed(code)
	local x, y = self:CursorPos()
	local gx, gy = self:ScrToPos(x, y)
	local snapincrement = GetConVar("wire_multisegmentlcd_snapinc"):GetFloat()
	if snapincrement > 0.001 then
		gx = math.floor(gx/snapincrement + 0.5)*snapincrement
		gy = math.floor(gy/snapincrement + 0.5)*snapincrement
	end
	local control = input.IsKeyDown(KEY_LCONTROL) or input.IsKeyDown(KEY_RCONTROL)
	local shift = input.IsKeyDown(KEY_LSHIFT) or input.IsKeyDown(KEY_RSHIFT)
	
	ResetTransform(self)
	local pvKey, pvIndex, pvGroup, pvGroupIndex = self:GetPolyVertAt(gx, gy)
	
	
	if control then
		if code == KEY_C then
			if self.SelectedSegments then
				self.ParentPanel.Clipboard = table.Copy(self.SelectedSegments)
			else
				self.ParentPanel.Clipboard = table.Copy(self.SelectedSegment)
			end
		elseif code == KEY_V then
			if self.ParentPanel.Clipboard ~= nil then
				self.ParentPanel.Clipboard.X = gx
				self.ParentPanel.Clipboard.Y = gy
				self.SegmentTree.Children[#self.SegmentTree.Children+1] = table.Copy(self.ParentPanel.Clipboard)
				self.ParentPanel:RebuildNodes()
			end
		end
	elseif code == KEY_C then
		--Create
		if self.Mode == MATRIX then
			self:CreateMatrix(gx, gy)
		elseif self.Mode == POLY then
			self:CreatePoly(gx, gy)
		end
		self.ParentPanel:RebuildNodes()
	elseif code == KEY_X then
		if pvKey then
			if pvIndex ~= 0 then
				table.remove(pvKey.Poly,pvIndex)
				if #pvKey.Poly < 3 then
					table.remove(pvGroup.Children,pvGroupIndex)
					self:PruneGroups(self.SegmentTree.Children)
					self.ParentPanel:RebuildNodes()
				end
			else
				table.remove(pvGroup.Children,pvGroupIndex)
				self:PruneGroups(self.SegmentTree.Children)
				self.ParentPanel:RebuildNodes()
			end
		end
	end
end

-- MOUSE

function Editor:OnMouseWheeled(delta)
	local sx, sy = self:CursorPos()

	self.Zoom = self.Zoom + delta * 0.1 * self.Zoom
	if self.Zoom < 0.1 then self.Zoom = 0.1 end
	if self.Zoom > 100 then self.Zoom = 100 end
end


function Editor:GetPolyEdgeAtPoly(x, y, poly)
	--local x,y = x/self.Zoom, y/self.Zoom 
	for i,v in ipairs(poly.Poly) do
		local o = poly.Poly[i%#poly.Poly+1]
		local lx = o.x-v.x
		local ly = o.y-v.y
		local d = math.sqrt(lx*lx+ly*ly)
		local ls = (v.x*ly - v.y*lx)/d
		local lf = (v.x*lx + v.y*ly)/d
		local f = (x*lx + y*ly)/d - lf
		local s = (x*ly - y*lx)/d - ls
		if f > 0 and f < d and s >= -10/self.Zoom and s <= 10/self.Zoom then
			return poly, i
		end
	end
	return nil, nil
end

function Editor:GetPolyEdgeAtGroup(x, y, group)
	local angle = math.rad(group.Rotation or 0)
	PushTransform(self,0,0,1,
	(group.SkewX or 0),
	-(group.SkewY or 0),
	1)
	PushTransform(self,0,0,math.cos(-angle),
	math.sin(-angle),
	-math.sin(-angle),
	math.cos(-angle))
	local x,y = Transform(self,x-group.X,y-group.Y)
	for i,v in ipairs(group.Children) do
		if v.Type == GROUP or v.Type == UNION  then
			ri, rv, ex, ey = self:GetPolyEdgeAtGroup(x, y, v)
			if ri then
				return ri, rv, ex, ey
			end
		elseif v.Type == POLY then
			ri, rv = self:GetPolyEdgeAtPoly(x-v.X, y-v.Y, v)
			if ri then
				return ri, rv, x-v.X, y-v.Y
			end
		end
		
	end
	PopTransform(self)
	PopTransform(self)
	return nil, nil
end

function Editor:GetPolyEdgeAt(x, y)
	return self:GetPolyEdgeAtGroup(x, y, self.SegmentTree)
end


function Editor:GetPolyVertAtPoly(x, y, poly)
	local x,y = (x-poly.X)*self.Zoom, (y-poly.Y)*self.Zoom
	for i,v in ipairs(poly.Poly) do
		local vx = v.x*self.Zoom
		local vy = v.y*self.Zoom
		if math.abs(vx-x) < 4 and math.abs(vy-y) < 4 then
			return poly, i
		end
		
	end
	if math.abs(x-4) < 4 and math.abs(y-4) < 4 then
		return poly, 0
	end
	return nil, nil
end

function Editor:GetPolyVertAtGroup(x, y, group)
	local angle = math.rad(group.Rotation or 0)
	PushTransform(self,0,0,1,
	(group.SkewX or 0),
	-(group.SkewY or 0),
	1)
	PushTransform(self,0,0,math.cos(-angle),
	math.sin(-angle),
	-math.sin(-angle),
	math.cos(-angle))
	local x,y = Transform(self,x-group.X,y-group.Y)
	for i,v in ipairs(group.Children) do
		if v.Type == GROUP or v.Type == UNION then
			ri, rv, g, gi = self:GetPolyVertAtGroup(x, y, v)
			if ri then
				return ri, rv, g, gi
			end
		elseif v.Type == POLY then
			ri, rv = self:GetPolyVertAtPoly(x, y, v)
			if ri then
				return ri, rv, group, i
			end
		elseif v.Type == MATRIX then
			if math.abs((x-v.X)*self.Zoom - 4) < 4 and math.abs((y-v.Y)*self.Zoom - 4) < 4 then
				return v, 0, group, i
			end
		end
		
	end
	PopTransform(self)
	PopTransform(self)
	return nil, nil, nil, nil
end

function Editor:GetPolyVertAt(x, y)
	return self:GetPolyVertAtGroup(x, y, self.SegmentTree)
end


function Editor:SelectSegmentsAtGroup(x1, y1, x2, y2, group)
	local sel = {
		X = group.X,
		Y = group.Y,
		Type = GROUP,
		Rotation = group.Rotation,
		SkewX = group.SkewX,
		SkewY = group.SkewY,
		Children = {},
		accX = 0,
		accY = 0
	}
	
	local angle = math.rad(group.Rotation or 0)
	PushTransform(self,group.X or 0, group.Y or 0,math.cos(angle),
	math.sin(angle),
	-math.sin(angle),
	math.cos(angle))
	PushTransform(self,0,0,1,
	-(group.SkewX or 0),
	(group.SkewY or 0),
	1)
	for i,v in ipairs(group.Children) do
		if v.Type == GROUP or v.Type == UNION then
			sel.Children[#sel.Children+1] = self:SelectSegmentsAtGroup(x1, y1, x2, y2, v)
		elseif v.Type == POLY or v.Type == MATRIX then
			local vx,vy = Transform(self,v.X,v.Y)
			if vx >= x1 and vy >= y1 and vx <= x2 and vy <= y2 then
				sel.Children[#sel.Children+1] = v
			end
		end
	end
	if #sel.Children > 0 then
		return sel
	end
	PopTransform(self)
	PopTransform(self)
	return nil
end

function Editor:SelectSegments(x1, y1, x2, y2)
	local minx = math.min(x1,x2)
	local miny = math.min(y1,y2)
	local maxx = math.max(x1,x2)
	local maxy = math.max(y1,y2)
	local grp = self:SelectSegmentsAtGroup(minx, miny, maxx, maxy, self.SegmentTree)
	if grp == nil then
		self.SelectedSegments = nil
	elseif grp.Type ~= GROUP and grp.Type ~= GROUP then
		self.SelectedSegments = {
			X = 0,
			Y = 0,
			Type = GROUP,
			Children = {grp},
			accX = 0,
			accY = 0
		}
	else
		self.SelectedSegments = grp
	end
end

function Editor:PruneGroups(children)
	for i=#children,1,-1 do
		local v = children[i]
		if v.Type == GROUP or v.Type == UNION then
			if #v.Children == 0 then
				table.remove(children,i)
			else
				self:PruneGroups(v.Children)
			end
		end
	end
end

-- MOUSE

function Editor:OnMousePressed(code)
	self:RequestFocus() --Fix for weird bug, remove once resolved

	ResetTransform(self)
	if code == MOUSE_LEFT then
		self.MouseDown = true
		--double click detection
		local doubleClick
		if self.LastClick then
			doubleClick = SysTime() - self.LastClick < 0.3
		else doubleClick = false end
		self.LastClick = SysTime()

		local x, y = self:ScrToPos(self:CursorPos())
		local control = input.IsKeyDown(KEY_LCONTROL) or input.IsKeyDown(KEY_RCONTROL)
		
		local pvKey, pvIndex, pvGroup, pvGroupIndex = self:GetPolyVertAt(x, y)
		local canselect = true
		if pvKey then
			local px,py = Transform(self,x,y)
			if control then
				canselect = false
				if pvIndex ~= 0 then
					self.SelectedVert = nil
					table.remove(pvKey.Poly,pvIndex)
					if #pvKey.Poly < 3 then
						table.remove(pvGroup.Children,pvGroupIndex)
						self:PruneGroups(self.SegmentTree.Children)
						self.ParentPanel:RebuildNodes()
					end
				else
					table.remove(pvGroup.Children,pvGroupIndex)
					self:PruneGroups(self.SegmentTree.Children)
					self.ParentPanel:RebuildNodes()
				end
			else
				if pvIndex == 0 then
					self.DraggingPolyVert = {pvKey,pvIndex,px,py,{self.LocalX+pvKey.X,self.LocalY+pvKey.Y,self.LocalXX,self.LocalXY,self.LocalYX,self.LocalYY}}
				else
					local point = pvKey.Poly[pvIndex]
					
					self.DraggingPolyVert = {pvKey,pvIndex,px-point.x,py-point.y,{self.LocalX,self.LocalY,self.LocalXX,self.LocalXY,self.LocalYX,self.LocalYY}}
				end
				
			end
		elseif not control then
			ResetTransform(self)
			local peKey, peIndex, ex, ey = self:GetPolyEdgeAt(x, y)
			local px,py = Transform(self,x,y)
			if peKey then
				table.insert(peKey.Poly,peIndex+1,{x=ex,y=ey})
				self.DraggingPolyVert = {peKey,peIndex+1,px-ex,py-ey,{self.LocalX,self.LocalY,self.LocalXX,self.LocalXY,self.LocalYX,self.LocalYY}}
			else 
				local cx, cy = self:CursorPos()
				local screenminx,screenminy = self:PosToScr(self.ScreenMinX,self.ScreenMinY)
				local screenmaxx,screenmaxy = self:PosToScr(self.ScreenMaxX,self.ScreenMaxY)
				
				
				
				if math.abs(cx-screenmaxx-4) < 4 then 
					self.DraggingMaxX = true
					canselect = false
				end
				if math.abs(cy-screenmaxy-4) < 4 then
					self.DraggingMaxY = true
					canselect = false
				end
				if math.abs(cx-screenminx+4) < 4 then 
					self.DraggingMinX = true
					canselect = false
				end
				if math.abs(cy-screenminy+4) < 4 then
					self.DraggingMinY = true
					canselect = false
				end
				
			end
		end
		
		self.SelectedSegment = nil
		self.SelectedVert = nil
		if canselect then
			if self.DraggingPolyVert then
				self.SelectedSegment = self.DraggingPolyVert[1]
				self.SelectedVert = self.DraggingPolyVert[2]
			else
				self.Selecting = {x=x,y=y}
			end
		end 
	
	elseif code == MOUSE_RIGHT then
		-- PLANE DRAGGING
		self.DraggingWorld = true
	end
	ResetTransform(self)
end

function Editor:OnMouseReleased(code)
	local x, y = self:ScrToPos(self:CursorPos())
	ResetTransform(self)
	if code == MOUSE_LEFT then
		self.MouseDown = false
		self.DraggingNode = nil
		self.DraggingPolyVert = nil
		if self.Selecting ~= nil then
			self:SelectSegments(self.Selecting.x,self.Selecting.y,x,y)
		end
		
		self.DraggingMaxX = false
		self.DraggingMaxY = false
		self.DraggingMinX = false
		self.DraggingMinY = false
		
		self.Selecting = nil
	elseif code == MOUSE_RIGHT then
		self.DraggingWorld = false
	end
	ResetTransform(self)
end

-- UTILITY

function Editor:PosToScr(x, y)
	return (self:GetWide()) / 2 - (self.Position[1] - x) * self.Zoom, self:GetTall() / 2 - (self.Position[2] - y) * self.Zoom
end

function Editor:ScrToPos(x, y)
	return self.Position[1] - ((self:GetWide()) / 2 - x) / self.Zoom, self.Position[2] - (self:GetTall() / 2 - y) / self.Zoom
end

function Editor:AlignPosToGrid(x, y)
	return math.Round(x / self.GateSize) * self.GateSize, math.Round(y / self.GateSize) * self.GateSize
end

vgui.Register("MSLCDEditor", Editor, "Panel");

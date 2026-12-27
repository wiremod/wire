local Editor = {}

------------------------------------------------------------------------
-- Fonts
------------------------------------------------------------------------

local default_font

if system.IsWindows() then
	default_font = "Courier New"
elseif system.IsOSX() then
	default_font = "Monaco"
else
	default_font = "DejaVu Sans Mono"
end

Editor.FontConVar = CreateClientConVar("wire_expression2_editor_font", default_font, true, false)
Editor.FontSizeConVar = CreateClientConVar("wire_expression2_editor_font_size", 16, true, false)
Editor.FontAntialiasingConvar = CreateClientConVar("wire_expression2_editor_font_antialiasing", 0, true, false)
Editor.BlockCommentStyleConVar = CreateClientConVar("wire_expression2_editor_block_comment_style", 1, true, false)
Editor.NewTabOnOpen = CreateClientConVar("wire_expression2_new_tab_on_open", "1", true, false)
Editor.ops_sync_subscribe = CreateClientConVar("wire_expression_ops_sync_subscribe", 0, true, false)
Editor.ScrollToWarning = CreateClientConVar("wire_expression2_editor_show_warning_on_validate", 1, true, false)

Editor.Fonts = {}

-- Windows
Editor.Fonts["Courier New"] = "Windows standard font"
Editor.Fonts["DejaVu Sans Mono"] = ""
Editor.Fonts["Consolas"] = ""
Editor.Fonts["Fixedsys"] = ""
Editor.Fonts["Lucida Console"] = ""

-- Mac
Editor.Fonts["Monaco"] = "Mac standard font"

surface.CreateFont("DefaultBold", {
	font = "Tahoma",
	size = 12,
	weight = 700,
	antialias = true,
	additive = false
})

Editor.CreatedFonts = {}

function Editor:SetEditorFont(editor)
	if not self.CurrentFont then
		self:ChangeFont(self.FontConVar:GetString(), self.FontSizeConVar:GetInt())
		return
	end

	editor.CurrentFont = self.CurrentFont
	editor.FontWidth = self.FontWidth
	editor.FontHeight = self.FontHeight
	editor:InvalidateLayout()
end

function Editor:ChangeFont(font_name, size)
	if not font_name or font_name == "" or not size then
		return
	end

	local antialias = self.FontAntialiasingConvar:GetBool()
	local antialias_suffix = antialias and "_AA" or ""

	-- If font is not already created, create it.
	if not self.CreatedFonts[font_name .. "_" .. size .. antialias_suffix] then
		local font_table = {
			font = font_name,
			extended = true,
			size = size,
			weight = 400,
			antialias = antialias,
			additive = false
		}

		surface.CreateFont("Expression2_" .. font_name .. "_" .. size .. antialias_suffix, font_table)
		font_table.weight = 700
		surface.CreateFont("Expression2_" .. font_name .. "_" .. size .. antialias_suffix .. "_Bold", font_table)
		self.CreatedFonts[font_name .. "_" .. size .. antialias_suffix] = true
	end

	self.CurrentFont = "Expression2_" .. font_name .. "_" .. size .. antialias_suffix
	surface.SetFont(self.CurrentFont)
	self.FontWidth, self.FontHeight = surface.GetTextSize(" ")
	self.FontWidth = math.max(1, self.FontWidth)

	for i = 1, self:GetNumTabs() do
		self:SetEditorFont(self:GetEditor(i))
	end
end

------------------------------------------------------------------------
-- Colors
------------------------------------------------------------------------

local colors = {
	-- Table copied from TextEditor, used for saving colors to convars.
	["directive"] = Color(240, 240, 160), -- yellow
	["number"] = Color(240, 160, 160), -- light red
	["function"] = Color(160, 160, 240), -- blue
	["notfound"] = Color(240, 96, 96), -- dark red
	["variable"] = Color(160, 240, 160), -- light green
	["string"] = Color(128, 128, 128), -- grey
	["keyword"] = Color(160, 240, 240), -- turquoise
	["operator"] = Color(224, 224, 224), -- white
	["comment"] = Color(128, 128, 128), -- grey
	["ppcommand"] = Color(240, 96, 240), -- purple
	["ppcommandargs"] = Color(128, 128, 128), -- same as comment
	["typename"] = Color(240, 160, 96), -- orange
	["constant"] = Color(240, 160, 240), -- pink
	["userfunction"] = Color(102, 122, 102), -- dark grayish-green
	["eventname"] = Color(74, 194, 116), -- green
	["dblclickhighlight"] = Color(0, 100, 0), -- dark green
	["background"] = Color(32, 32, 32) -- dark-grey
}

local colors_defaults = {}
local colors_convars = {}

for k, v in pairs(colors) do
	colors_defaults[k] = Color(v.r, v.g, v.b) -- Copy to save defaults
	colors_convars[k] = CreateClientConVar("wire_expression2_editor_color_" .. k, v.r .. "_" .. v.g .. "_" .. v.b, true, false)
end

function Editor:LoadSyntaxColors()
	for k, v in pairs(colors_convars) do
		local r, g, b = string.match(v:GetString(), "(%d+)_(%d+)_(%d+)")
		local def = colors_defaults[k]
		colors[k] = Color(tonumber(r) or def.r, tonumber(g) or def.g, tonumber(b) or def.b)
	end

	for i = 1, self:GetNumTabs() do
		self:GetEditor(i):SetSyntaxColors(colors)
	end
end

function Editor:SetSyntaxColor(colorname, colr)
	if not colors[colorname] then
		return
	end

	colors[colorname] = colr
	RunConsoleCommand("wire_expression2_editor_color_" .. colorname, colr.r .. "_" .. colr.g .. "_" .. colr.b)

	for i = 1, self:GetNumTabs() do
		self:GetEditor(i):SetSyntaxColor(colorname, colr)
	end
end

------------------------------------------------------------------------

local invalid_filename_chars = {
	["*"] = "",
	["?"] = "",
	[">"] = "",
	["<"] = "",
	["|"] = "",
	["\\"] = "",
	["\""] = "",
	[" "] = "_"
}

-- overwritten commands
function Editor:Init()
	-- Remove the default DFrame controls.
	for _, v in pairs(self:GetChildren()) do
		v:Remove()
	end

	self.Title = ""
	self.subTitle = ""
	self.LastClick = 0
	self.GuiClick = 0
	self.SimpleGUI = false
	self.Location = ""

	self.C = {}
	self.Components = {}

	-- Load border colors, position, & size
	self:LoadEditorSettings()

	local font_table = {
		font = "default",
		size = 11,
		weight = 300,
		antialias = false,
		additive = false
	}

	surface.CreateFont("E2SmallFont", font_table)
	self.logo = surface.GetTextureID("vgui/e2logo")

	self:InitComponents()

	-- This turns off the engine drawing
	self:SetPaintBackgroundEnabled(false)
	self:SetPaintBorderEnabled(false)

	self:SetV(false)

	self:InitShutdownHook()
end

local size = CreateClientConVar("wire_expression2_editor_size", "800_600", true, false)
local pos = CreateClientConVar("wire_expression2_editor_pos", "-1_-1", true, false)

function Editor:LoadEditorSettings()
	local w, h = string.match(size:GetString(), "(%d+)_(%d+)")
	w = tonumber(w)
	h = tonumber(h)

	self:SetSize(w, h)

	local x, y = string.match(pos:GetString(), "(%-?%d+)_(%-?%d+)")
	x = tonumber(x)
	y = tonumber(y)

	if x == -1 and y == -1 then
		self:Center()
	else
		self:SetPos(x, y)
	end

	if x < 0 or y < 0 or x + w > ScrW() or y + h > ScrH() then -- If the editor is outside the screen, reset it
		local width, height = math.min(ScrW() - 200, 800), math.min(ScrH() - 200, 620)
		self:SetPos((ScrW() - width) / 2, (ScrH() - height) / 2)
		self:SetSize(width, height)

		self:SaveEditorSettings()
	end
end

function Editor:SaveEditorSettings()
	local w, h = self:GetSize()
	RunConsoleCommand("wire_expression2_editor_size", w .. "_" .. h)

	local x, y = self:GetPos()
	RunConsoleCommand("wire_expression2_editor_pos", x .. "_" .. y)
end

function Editor:PaintOver()
	surface.SetFont("DefaultBold")
	surface.SetTextColor(255, 255, 255, 255)
	surface.SetTextPos(10, 6)
	surface.DrawText(self.Title .. self.subTitle)

	--[[
	if self.E2 then
		surface.SetTexture(self.logo)
		surface.SetDrawColor(255, 255, 255, 128)
		surface.DrawTexturedRect(w - 148, h - 158, 128, 128)
	end
	]]

	surface.SetDrawColor(255, 255, 255, 255)
	surface.SetTextPos(0, 0)
	surface.SetFont("Default")

	return true
end

function Editor:PerformLayout()
	local w, h = self:GetSize()

	for i = 1, #self.Components do
		local c = self.Components[i]
		local c_x, c_y, c_w, c_h = c.Bounds.x, c.Bounds.y, c.Bounds.w, c.Bounds.h

		if c_x < 0 then
			c_x = w + c_x
		end

		if c_y < 0 then
			c_y = h + c_y
		end

		if c_w < 0 then
			c_w = w + c_w - c_x
		end

		if c_h < 0 then
			c_h = h + c_h - c_y
		end

		c:SetPos(c_x, c_y)
		c:SetSize(c_w, c_h)
	end
end

function Editor:OnMousePressed(mousecode)
	if mousecode ~= 107 then -- do nothing if mouseclick is other than left-click
		return
	end

	if not self.pressed then
		self.pressed = true
		self.p_x, self.p_y = self:GetPos()
		self.p_w, self.p_h = self:GetSize()
		self.p_mx = gui.MouseX()
		self.p_my = gui.MouseY()
		self.p_mode = self:getMode()

		if self.p_mode == "drag" then
			if self.GuiClick > CurTime() - 0.2 then
				self:fullscreen()
				self.pressed = false
				self.GuiClick = 0
			else
				self.GuiClick = CurTime()
			end
		end
	end
end

function Editor:OnMouseReleased(mousecode)
	if mousecode ~= 107 then -- do nothing if mouseclick is other than left-click
		return
	end

	self.pressed = false
end

function Editor:Think()
	if self.fs then
		return
	end

	if self.pressed then
		if not input.IsMouseDown(MOUSE_LEFT) then -- needs this if you let go of the mouse outside the panel
			self.pressed = false
		end

		local moved_x = gui.MouseX() - self.p_mx
		local moved_y = gui.MouseY() - self.p_my

		if self.p_mode == "drag" then
			local x = self.p_x + moved_x
			local y = self.p_y + moved_y

			if x < 10 and x > -10 then
				x = 0
			end

			if y < 10 and y > -10 then
				y = 0
			end

			if x + self.p_w < ScrW() + 10 and x + self.p_w > ScrW() - 10 then
				x = ScrW() - self.p_w
			end

			if y + self.p_h < ScrH() + 10 and y + self.p_h > ScrH() - 10 then
				y = ScrH() - self.p_h
			end

			self:SetPos(x, y)
		end

		if self.p_mode == "sizeBR" then
			local w = self.p_w + moved_x
			local h = self.p_h + moved_y

			if self.p_x + w < ScrW() + 10 and self.p_x + w > ScrW() - 10 then
				w = ScrW() - self.p_x
			end

			if self.p_y + h < ScrH() + 10 and self.p_y + h > ScrH() - 10 then
				h = ScrH() - self.p_y
			end

			if w < 300 then
				w = 300
			end

			if h < 200 then
				h = 200
			end

			self:SetSize(w, h)
		end

		if self.p_mode == "sizeR" then
			local w = self.p_w + moved_x

			if w < 300 then
				w = 300
			end

			self:SetWide(w)
		end

		if self.p_mode == "sizeB" then
			local h = self.p_h + moved_y

			if h < 200 then
				h = 200
			end

			self:SetTall(h)
		end
	end

	if not self.pressed then
		local cursor = "arrow"
		local mode = self:getMode()

		if mode == "sizeBR" then
			cursor = "sizenwse"
		elseif mode == "sizeR" then
			cursor = "sizewe"
		elseif mode == "sizeB" then
			cursor = "sizens"
		end

		if cursor ~= self.cursor then
			self.cursor = cursor
			self:SetCursor(self.cursor)
		end
	end

	local x, y = self:GetPos()
	local w, h = self:GetSize()

	if w < 518 then
		w = 518
	end

	if h < 200 then
		h = 200
	end

	if x < 0 then
		x = 0
	end

	if y < 0 then
		y = 0
	end

	if x + w > ScrW() then
		x = ScrW() - w
	end

	if y + h > ScrH() then
		y = ScrH() - h
	end

	if y < 0 then
		y = 0
	end

	if x < 0 then
		x = 0
	end

	if w > ScrW() then
		w = ScrW()
	end

	if h > ScrH() then
		h = ScrH()
	end

	self:SetPos(x, y)
	self:SetSize(w, h)
end

-- special functions

function Editor:fullscreen()
	if self.fs then
		self:SetPos(self.preX, self.preY)
		self:SetSize(self.preW, self.preH)
		self.fs = false
	else
		self.preX, self.preY = self:GetPos()
		self.preW, self.preH = self:GetSize()
		self:SetPos(0, 0)
		self:SetSize(ScrW(), ScrH())
		self.fs = true
	end
end

function Editor:getMode()
	local x, y = self:GetPos()
	local w, h = self:GetSize()
	local ix = gui.MouseX() - x
	local iy = gui.MouseY() - y

	if ix < 0 or ix > w or iy < 0 or iy > h then
		return
	end

	if iy < 22 then
		return "drag"
	end

	if iy > h - 10 then
		if ix > w - 20 then
			return "sizeBR"
		end

		return "sizeB"
	end

	if ix > w - 10 then
		if iy > h - 20 then
			return "sizeBR"
		end

		return "sizeR"
	end
end

function Editor:addComponent(panel, x, y, w, h)
	assert(not panel.Bounds)
	panel.Bounds = { x = x, y = y, w = w, h = h }
	self.Components[#self.Components + 1] = panel

	return panel
end

-- TODO: Fix this function
local function extract_name_from_code(str)
	return string.match(str, "@name[ \t]+([^\r\n]+)")
end

local function get_preferred_titles(line, code)
	local title
	local tabtext

	local str = line

	if str and str ~= "" then
		title = str
		tabtext = str
	end

	str = extract_name_from_code(code)

	if str and str ~= "" then
		if not title then
			title = str
		end

		tabtext = str
	end

	return title, tabtext
end

function Editor:GetLastTab() return self.LastTab end

function Editor:SetLastTab(tab) self.LastTab = tab end

function Editor:GetActiveTab() return self.C.TabHolder:GetActiveTab() end

function Editor:GetNumTabs() return #self.C.TabHolder.Items end

function Editor:SetActiveTab(val)
	if self:GetActiveTab() == val then
		val:GetPanel():RequestFocus()
		return
	end

	self:SetLastTab(self:GetActiveTab())

	if isnumber(val) then
		self.C.TabHolder:SetActiveTab(self.C.TabHolder.Items[val].Tab)
		self:GetCurrentEditor():RequestFocus()
	elseif val and val:IsValid() then
		self.C.TabHolder:SetActiveTab(val)
		val:GetPanel():RequestFocus()
	end

	if self.E2 then
		self:Validate()
	end

	self:UpdateActiveTabTitle()
end

function Editor:UpdateActiveTabTitle()
	local title, tabtext = get_preferred_titles(self:GetChosenFile(), self:GetCode())

	if title then
		self:SubTitle("Editing: " .. title)
	else
		self:SubTitle()
	end

	if tabtext then
		if self:GetActiveTab():GetText() ~= tabtext then
			self:GetActiveTab():SetText(tabtext)
			self.C.TabHolder.tabScroller:InvalidateLayout()
		end
	end
end

function Editor:GetActiveTabIndex()
	local tab = self:GetActiveTab()

	for k, v in pairs(self.C.TabHolder.Items) do
		if tab == v.Tab then
			return k
		end
	end

	return -1
end

function Editor:SetActiveTabIndex(index)
	local tab = self.C.TabHolder.Items[index].Tab

	if not tab then
		return
	end

	self:SetActiveTab(tab)
end

local function extract_name_from_file_path(str)
	return string.match(str, "[^/]*$")
end

function Editor:SetEditorMode(mode_name)
	self.EditorMode = mode_name

	for i = 1, self:GetNumTabs() do
		self:GetEditor(i):SetMode(mode_name)
	end
end

function Editor:GetEditorMode() return self.EditorMode end

local old

function Editor:FixTabFadeTime()
	if old ~= nil then -- It's already being fixed
		return
	end

	old = self.C.TabHolder:GetFadeTime()
	self.C.TabHolder:SetFadeTime(0)

	timer.Simple(old, function()
		self.C.TabHolder:SetFadeTime(old)
		old = nil
	end)
end

function Editor:CreateTab(chosenfile)
	local editor = vgui.Create("Expression2Editor")
	editor.parentpanel = self

	local sheet = self.C.TabHolder:AddSheet(extract_name_from_file_path(chosenfile), editor)
	self:SetEditorFont(editor)
	editor.chosenfile = chosenfile

	function sheet.Tab.OnMousePressed(pnl, keycode, ...)
		if keycode == MOUSE_MIDDLE then
			-- self:FixTabFadeTime()
			self:CloseTab(pnl)
			return
		elseif keycode == MOUSE_RIGHT then
			local menu = DermaMenu()

			menu:AddOption("Close", function()
				-- self:FixTabFadeTime()
				self:CloseTab(pnl)
			end)

			menu:AddOption("Close all others", function()
				self:FixTabFadeTime()
				self:SetActiveTab(pnl)

				for i = self:GetNumTabs(), 1, -1 do
					if self.C.TabHolder.Items[i] ~= sheet then
						self:CloseTab(i)
					end
				end
			end)

			menu:AddSpacer()
			menu:AddOption("Save", function()
				self:FixTabFadeTime()
				local old = self:GetLastTab()
				local current_tab = self:GetActiveTab()
				self:SetActiveTab(pnl)
				self:SaveFile(self:GetChosenFile(), false)
				self:SetActiveTab(current_tab)
				self:SetLastTab(old)
			end)

			menu:AddOption("Save As", function()
				self:FixTabFadeTime()
				self:SetActiveTab(pnl)
				self:SaveFile(self:GetChosenFile(), false, true)
			end)

			menu:AddOption("Reload", function()
				self:FixTabFadeTime()
				local old = self:GetLastTab()
				self:SetActiveTab(pnl)
				self:LoadFile(editor.chosenfile, false)
				self:SetActiveTab(self:GetLastTab())
				self:SetLastTab(old)
			end)

			menu:AddSpacer()
			menu:AddOption("Copy file path to clipboard", function()
				if editor.chosenfile and editor.chosenfile ~= "" then
					SetClipboardText(editor.chosenfile)
				end
			end)

			menu:AddOption("Copy all file paths to clipboard", function()
				local str = ""

				for i = 1, self:GetNumTabs() do
					local chosenfile = self:GetEditor(i).chosenfile

					if chosenfile and chosenfile ~= "" then
						str = str .. chosenfile .. ";"
					end
				end

				str = string.sub(str, 1, -2)
				SetClipboardText(str)
			end)

			menu:Open()

			return
		end

		self:SetActiveTab(pnl)
	end

	function editor.OnTextChanged(panel)
		timer.Create("e2autosave", 5, 1, function()
			self:AutoSave()
		end)

		hook.Run("WireEditorText", self, editor)
	end

	function editor.OnShortcut(_, code)
		if code == KEY_S then
			self:SaveFile(self:GetChosenFile())

			if self.E2 then
				self:Validate()
			end
		else
			local mode = GetConVar("wire_expression2_autocomplete_controlstyle"):GetInt()
			local enabled = GetConVar("wire_expression2_autocomplete"):GetBool()

			if mode == 1 and enabled then
				if code == KEY_B then
					self:Validate(true)
				elseif code == KEY_SPACE then
					local ed = self:GetCurrentEditor()

					if ed.AC_Panel and ed.AC_Panel:IsVisible() then
						ed:AC_Use(ed.AC_Suggestions[1])
					end
				end
			elseif code == KEY_SPACE then
				self:Validate(true)
			end
		end
	end

	editor:RequestFocus()

	editor:SetMode(self:GetEditorMode())

	self:OnTabCreated(sheet) -- Call a function that you can override to do custom stuff to each tab.

	return sheet
end

-- Override to customize new tabs.
function Editor:OnTabCreated(sheet)

end

function Editor:GetNextAvailableTab()
	local activetab = self:GetActiveTab()

	for _, v in pairs(self.C.TabHolder.Items) do
		if v.Tab and v.Tab:IsValid() and v.Tab ~= activetab then
			return v.Tab
		end
	end
end

function Editor:NewTab()
	local sheet = self:CreateTab("generic")
	self:SetActiveTab(sheet.Tab)

	if self.E2 then
		self:NewScript(true)
	end
end

function Editor:CloseTab(_tab)
	local activetab, sheetindex

	if _tab then
		if isnumber(_tab) then
			local temp = self.C.TabHolder.Items[_tab]

			if temp then
				activetab = temp.Tab
				sheetindex = _tab
			else
				return
			end
		else
			activetab = _tab
			-- Find the sheet index
			for k, v in pairs(self.C.TabHolder.Items) do
				if activetab == v.Tab then
					sheetindex = k
					break
				end
			end
		end
	else
		activetab = self:GetActiveTab()
		-- Find the sheet index
		for k, v in pairs(self.C.TabHolder.Items) do
			if activetab == v.Tab then
				sheetindex = k
				break
			end
		end
	end

	self:AutoSave()

	-- There's only one tab open, no need to actually close any tabs
	if self:GetNumTabs() == 1 then
		activetab:SetText("generic")
		self.C.TabHolder:InvalidateLayout()
		self:NewScript(true)
		return
	end

	-- Find the panel (for the scroller)
	local tabscroller_sheetindex

	for k, v in pairs(self.C.TabHolder.tabScroller.Panels) do
		if v == activetab then
			tabscroller_sheetindex = k
			break
		end
	end

	self:FixTabFadeTime()

	if activetab == self:GetActiveTab() then -- We're about to close the current tab
		if self:GetLastTab() and self:GetLastTab():IsValid() then -- If the previous tab was saved
			if activetab == self:GetLastTab() then -- If the previous tab is equal to the current tab
				local othertab = self:GetNextAvailableTab() -- Find another tab

				if othertab and othertab:IsValid() then -- If that other tab is valid, use it
					self:SetActiveTab(othertab)
					self:SetLastTab()
				else -- Reset the current tab (backup)
					self:GetActiveTab():SetText("generic")
					self.C.TabHolder:InvalidateLayout()
					self:NewScript(true)
					return
				end
			else -- Change to the previous tab
				self:SetActiveTab(self:GetLastTab())
				self:SetLastTab()
			end
		else -- If the previous tab wasn't saved
			local othertab = self:GetNextAvailableTab() -- Find another tab

			if othertab and othertab:IsValid() then -- If that other tab is valid, use it
				self:SetActiveTab(othertab)
			else -- Reset the current tab (backup)
				self:GetActiveTab():SetText("generic")
				self.C.TabHolder:InvalidateLayout()
				self:NewScript(true)
				return
			end
		end
	end

	self:OnTabClosed(activetab) -- Call a function that you can override to do custom stuff to each tab.

	activetab:GetPanel():Remove()
	activetab:Remove()
	table.remove(self.C.TabHolder.Items, sheetindex)
	table.remove(self.C.TabHolder.tabScroller.Panels, tabscroller_sheetindex)

	self.C.TabHolder.tabScroller:InvalidateLayout()
	local w, h = self.C.TabHolder:GetSize()
	self.C.TabHolder:SetSize(w + 1, h) -- +1 so it updates
end

-- Override to handle tab closure.
function Editor:OnTabClosed(sheet)

end

-- initialization commands
function Editor:InitComponents()
	self.Components = {}
	self.C = {}

	local function paint_flat_button(panel, w, h)
		if not (panel:IsHovered() or panel:IsDown()) then
			return
		end

		derma.SkinHook("Paint", "Button", panel, w, h)
	end

	local menu_button = vgui.RegisterTable({
		Init = function(panel)
			panel:SetText("")
			panel:SetSize(24, 20)
			panel:Dock(LEFT)
		end,
		Paint = paint_flat_button,
		DoClick = function(panel)
			local name = panel:GetName()
			local f = name and name ~= "" and self[name] or nil

			if f then
				f(self)
			end
		end
	}, "DButton")

	-- Negative component bounds are relative to the right or bottom edge.
	self.C.Close = self:addComponent(vgui.Create("DButton", self), -45 - 4, 0, 45, 22) -- Close button
	self.C.Inf = self:addComponent(vgui.CreateFromTable(menu_button, self), -45 - 4 - 26, 0, 24, 22) -- Info button
	self.C.ConBut = self:addComponent(vgui.CreateFromTable(menu_button, self), -45 - 4 - 24 - 26, 0, 24, 22) -- Control panel open/close

	self.C.Divider = vgui.Create("DHorizontalDivider", self)
	self.C.Browser = vgui.Create("wire_expression2_browser", self.C.Divider) -- Expression browser
	self.C.MainPane = vgui.Create("DPanel", self.C.Divider)
	self.C.Menu = vgui.Create("DPanel", self.C.MainPane)
	self.C.Val = vgui.Create("Wire.IssueViewer", self.C.MainPane) -- Validation line
	self.C.TabHolder = vgui.Create("DPropertySheet", self.C.MainPane)
	self.C.TabHolder:SetPadding(1)

	self.C.Btoggle = vgui.CreateFromTable(menu_button, self.C.Menu) -- Toggle Browser being shown
	self.C.Sav = vgui.CreateFromTable(menu_button, self.C.Menu) -- Save button
	self.C.NewTab = vgui.CreateFromTable(menu_button, self.C.Menu, "NewTab") -- New tab button
	self.C.CloseTab = vgui.CreateFromTable(menu_button, self.C.Menu, "CloseTab") -- Close tab button
	self.C.Reload = vgui.CreateFromTable(menu_button, self.C.Menu) -- Reload tab button
	self.C.SaE = vgui.Create("DButton", self.C.Menu) -- Save & Exit button
	self.C.SavAs = vgui.Create("DButton", self.C.Menu) -- Save As button

	self.C.Control = self:addComponent(vgui.Create("Panel", self), -350, 52, 342, -32) -- Control Panel
	self.C.Credit = self:addComponent(vgui.Create("DTextEntry", self), -160, 52, 150, 150) -- Credit box
	self.C.Credit:SetEditable(false)

	self:CreateTab("generic")

	self.C.Divider:SetLeft(self.C.Browser)
	self.C.Divider:SetRight(self.C.MainPane)
	self.C.Divider:Dock(FILL)
	self.C.Divider:SetCookieName("wire_expression2_editor_divider")
	self.C.Divider:SetDividerWidth(4)
	self.C.Divider:SetRightMin(565)

	local oldDividerLayout = self.C.Divider.PerformLayout

	function self.C.Divider.PerformLayout(divider, w, h)
		local visible = divider:GetLeftWidth() > 0
		divider:SetLeftMin(visible and 145 or 0)
		divider:SetDividerWidth(visible and 4 or 0)
		oldDividerLayout(divider, w, h)
	end

	local do_nothing = function() end
	self.C.MainPane.Paint = do_nothing
	-- self.C.Menu.Paint = do_nothing

	self.C.Menu:Dock(TOP)
	self.C.TabHolder:Dock(FILL)
	self.C.Val:Dock(BOTTOM)

	self.C.TabHolder:SetPadding(1)

	self.C.Menu:SetHeight(24)
	self.C.Menu:DockPadding(2, 2, 2, 2)
	self.C.Val:SetHeight(self.C.Val.CollapseSize)

	self.C.SaE:SetSize(80, 20)
	self.C.SaE:Dock(RIGHT)
	self.C.SavAs:SetSize(51, 20)
	self.C.SavAs:Dock(RIGHT)

	self.C.Inf:Dock(NODOCK)
	self.C.ConBut:Dock(NODOCK)

	self.C.Close:SetText("r")
	self.C.Close:SetFont("Marlett")
	self.C.Close.DoClick = function(btn) self:Close() end

	self.C.ConBut:SetImage("icon16/wrench.png")
	self.C.ConBut:SetText("")
	self.C.ConBut.Paint = paint_flat_button
	self.C.ConBut.DoClick = function() self.C.Control:SetVisible(not self.C.Control:IsVisible()) end

	self.C.Inf:SetImage("icon16/information.png")
	self.C.Inf.Paint = paint_flat_button

	function self.C.Inf.DoClick(btn)
		self.C.Credit:SetVisible(not self.C.Credit:IsVisible())
	end

	self.C.Sav:SetImage("icon16/disk.png")
	self.C.Sav.DoClick = function(button) self:SaveFile(self:GetChosenFile()) end
	self.C.Sav:SetTooltip("Save")

	self.C.NewTab:SetImage("icon16/page_white_add.png")
	self.C.NewTab.DoClick = function(button) self:NewTab() end
	self.C.NewTab:SetTooltip("New tab")

	self.C.CloseTab:SetImage("icon16/page_white_delete.png")
	self.C.CloseTab.DoClick = function(button) self:CloseTab() end
	self.C.CloseTab:SetTooltip("Close tab")

	self.C.Reload:SetImage("icon16/page_refresh.png")
	self.C.Reload:SetTooltip("Refresh file")

	function self.C.Reload.DoClick(button)
		self:LoadFile(self:GetChosenFile(), false)
	end

	self.C.SaE:SetText("Save and Exit")
	self.C.SaE.DoClick = function(button) self:SaveFile(self:GetChosenFile(), true) end

	self.C.SavAs:SetText("Save As")
	self.C.SavAs.DoClick = function(button) self:SaveFile(self:GetChosenFile(), false, true) end

	self.C.Browser:AddRightClick(self.C.Browser.filemenu, 4, "Save to", function()
		Derma_Query(
			"Overwrite this file?", "Save To",
			"Overwrite", function()
				self:SaveFile(self.C.Browser.File.FileDir)
			end,
			"Cancel"
		)
	end)

	function self.C.Browser.OnFileOpen(_, filepath, newtab)
		self:Open(filepath, nil, newtab)
	end

	self.C.Val:SetText("   Click to validate...")

	function self.C.Val:UpdateColours(skin)
		return self:SetTextStyleColor(skin.Colours.Button.Down)
	end

	self.C.Val.bgcolor = Color(255, 255, 255)

	function self.C.Val:Paint()
		local w, h = self:GetSize()
		draw.RoundedBox(1, 0, 0, w, h, self.bgcolor)

		if self.Hovered then
			draw.RoundedBox(0, 1, 1, w - 2, h - 2, Color(0, 0, 0, 128))
		end
	end

	function self.C.Val.OnMousePressed(panel, btn)
		if btn == MOUSE_RIGHT then
			local menu = DermaMenu()
			menu:AddOption("Copy to clipboard", function()
				SetClipboardText(self.C.Val:GetValue())
			end)

			menu:Open()
		else
			self:Validate(true)
		end
	end

	function self.C.Val.OnIssueClicked(panel, issue)
		if issue.trace ~= nil then
			self:GetCurrentEditor():SetCaret({ issue.trace.start_line, issue.trace.start_col })
		end
	end

	function self.C.Val.OnQuickFix(panel, issue)
		local editor = self:GetCurrentEditor()

		for _, fix in ipairs(issue.quick_fix) do
			local trace = fix.at
			editor:SetArea({
				{ trace.start_line, trace.start_col },
				{ trace.end_line, trace.end_col }
			}, fix.replace)
		end

		editor:SetCaret(editor.Caret, false)
		self:Validate()
	end

	self.C.Btoggle:SetImage("icon16/application_side_contract.png")

	function self.C.Btoggle.DoClick(button)
		if button.hide then
			self.C.Divider:LoadCookies()

			if self.C.Divider:GetLeftWidth() <= 0 then
				self.C.Divider:SetLeftWidth(145)
			end
		else
			self.C.Divider:SetLeftWidth(0)
			self.C.Divider._iLeftWidthPct = nil
		end

		self.C.Divider:InvalidateLayout()
		button:InvalidateLayout()
	end

	local oldBtoggleLayout = self.C.Btoggle.PerformLayout

	function self.C.Btoggle.PerformLayout(button)
		oldBtoggleLayout(button)

		if self.C.Divider:GetLeftWidth() > 0 then
			button.hide = false
			button:SetImage("icon16/application_side_contract.png")
		else
			button.hide = true
			button:SetImage("icon16/application_side_expand.png")
		end
	end

	self.C.Credit:SetTextColor(Color(0, 0, 0, 255))
	self.C.Credit:SetText("\t\tCREDITS\n\n\tEditor by: \tSyranide and Shandolum\n\n\tTabs (and more) added by Divran.\n\n\tFixed for GMod13 By Ninja101")
	self.C.Credit:SetMultiline(true)
	self.C.Credit:SetVisible(false)

	self:InitControlPanel(self.C.Control)
	self.C.Control:SetVisible(false)

	if self.E2 then
		self:Validate()
	end
end

-- Only the documentation block is selected in a new tab.
local code1 = "@name \n@inputs \n@outputs \n@persist \n@trigger none \n@strict\n\n"
local code2 = [[#[
    Documentation, instructions and examples are available at:
    https://github.com/wiremod/wire/wiki/Expression-2
    ^ There you can read about: ^

    - What is @strict and other directives (https://github.com/wiremod/wire/wiki/Expression-2-Directives)
    - What are events (https://github.com/wiremod/wire/wiki/Expression-2-Events)
    - What are lambdas (https://github.com/wiremod/wire/wiki/E2-Guide:-Lambdas)

    You can find our Discord here: https://discord.gg/H8UKY3Y
    You can find our Reddit here:  https://www.reddit.com/r/wiremod
    Please report any bugs here:   https://github.com/wiremod/wire/issues
]#]]

-- The template is indented according to the player's settings, so that auto-detection picks them up.
local function get_default_code()
	local indent = "\t"

	if GetConVar("wire_expression2_editor_insert_spaces"):GetBool() then
		indent = string.rep(" ", math.Clamp(GetConVar("wire_expression2_editor_tab_size"):GetInt(), 1, 16))
	end

	return code1 .. string.gsub(code2, "\n    ", "\n" .. indent) .. "\n"
end

local function is_default_code(code)
	local function strip(text)
		return (string.gsub(text, "\n[ \t]+", "\n"))
	end

	return strip(code) == strip(get_default_code())
end

function Editor:AutoSave()
	local buffer = self:GetCode()

	if self.savebuffer == buffer or is_default_code(buffer) or buffer == "" then
		return
	end

	self.savebuffer = buffer

	file.CreateDir(self.Location)
	file.Write(self.Location .. "/_autosave_.txt", buffer)
end

function Editor:AddControlPanelTab(label, icon, tooltip)
	local frame = self.C.Control
	local panel = vgui.Create("DPanel")
	local ret = frame.TabHolder:AddSheet(label, panel, icon, false, false, tooltip)
	ret.Panel:SetBackgroundColor(Color(96, 96, 96, 255))
	ret.Panel:DockPadding(4, 4, 4, 4)

	return ret
end

local function control_list(parent)
	local panel_list = vgui.Create("DPanelList", parent)
	panel_list:Dock(FILL)
	panel_list:SetPaintBackground(false)
	panel_list:EnableVerticalScrollbar(true)
	panel_list:SetSpacing(2)

	return panel_list
end

local function mode_selector(panel_list, convar, modes)
	local box = vgui.Create("DComboBox")
	panel_list:AddItem(box)
	box:SetSortItems(false)

	local current = convar:GetInt()

	for index, mode in ipairs(modes) do
		local id = index - 1
		box:AddChoice(mode[1], id)

		if id == current then
			box:SetValue(mode[1])
			box:SetTooltip(mode[2])
		end
	end

	function box:OnSelect(index, value, id)
		self:SetTooltip(modes[index][2])
		RunConsoleCommand(convar:GetName(), tostring(id))
	end
end

local function track_chip_usage(label, chip, name, owner)
	local hard_quota = GetConVar("wire_expression2_quotahard")
	local soft_quota = GetConVar("wire_expression2_quotasoft")
	local index = chip:EntIndex()

	function label:Think()
		if not IsValid(chip) then
			self.Think = nil
			return
		end

		local data = chip:GetOverlayData()

		if not data then
			return
		end

		local usage = data.prfcount / hard_quota:GetInt()
		local extra = usage > 0.33 and string.format(" (+%i%%)", math.Round(usage * 100)) or ""

		self:SetText(string.format(
			"Name: %s\nEntIndex: %d\n%s\nCPU Time: %ius\nOPS: %i (%i%%)%s",
			name, index, owner, data.timebench * 1000000, data.prfbench, data.prfbench / soft_quota:GetInt() * 100, extra
		))
	end
end

function Editor:InitControlPanel(frame)
	frame.TabHolder = vgui.Create("DPropertySheet", frame)
	frame.TabHolder:Dock(FILL)
	frame.TabHolder:DockMargin(2, 4, 2, 4)

	local sheet = self:AddControlPanelTab("Editor", "icon16/wrench.png", "Editor settings")
	local dlist = control_list(sheet.Panel)

	local function section(title)
		local heading = vgui.Create("DLabel")
		heading:SetFont("DermaDefaultBold")
		heading:SetText(title)
		heading:SetTall(24)
		heading:SetContentAlignment(1)
		heading:SetTextColor(color_white)
		dlist:AddItem(heading)
	end

	local function checkbox(text, convar, tooltip)
		local check = vgui.Create("DCheckBoxLabel")
		dlist:AddItem(check)
		check:SetConVar(convar)
		check:SetText(text)
		check:SizeToContents()

		if tooltip then
			check:SetTooltip(tooltip)
		end

		return check
	end

	local mix_panel = vgui.Create("Panel")
	mix_panel:SetTall(226)

	do
		local box = vgui.Create("DComboBox", mix_panel)
		box:Dock(TOP)

		local mixer = vgui.Create("DColorMixer", mix_panel)
		mixer:Dock(FILL)
		mixer:SetPalette(false)
		mixer:SetAlphaBar(true)
		mixer:SetWangs(true)

		local active = "background"

		function mixer.ValueChanged(_, clr)
			self:SetSyntaxColor(active, clr)
		end

		local names = {
			dblclickhighlight = "Matching word highlight",
			eventname = "Event name",
			notfound = "Unrecognized code",
			ppcommand = "Preprocessor command",
			ppcommandargs = "Preprocessor arguments",
			typename = "Type name",
			userfunction = "User-defined function"
		}

		for key in SortedPairs(colors_convars) do
			box:AddChoice(names[key] or string.upper(string.sub(key, 1, 1)) .. string.sub(key, 2), key)
		end

		function box:OnSelect(index, value, data)
			active = data
			mixer:SetColor(colors[active] or Color(255, 255, 255))
		end

		local reset_all = vgui.Create("DButton", mix_panel)
		reset_all:Dock(BOTTOM)
		reset_all:SetText("Reset all colors")

		function reset_all.DoClick()
			for k, v in pairs(colors_defaults) do
				self:SetSyntaxColor(k, v)
			end

			mixer:SetColor(colors_defaults[active])
		end

		local reset = vgui.Create("DButton", mix_panel)
		reset:Dock(BOTTOM)
		reset:SetText("Reset selected color")

		function reset.DoClick()
			self:SetSyntaxColor(active, colors_defaults[active])
			mixer:SetColor(colors_defaults[active])
		end

		box:ChooseOptionID(1)
	end

	section("Font and size")

	local font_row = vgui.Create("Panel")
	font_row:SetTall(25)
	dlist:AddItem(font_row)

	local font_select = vgui.Create("DComboBox", font_row)

	local function apply_font(name)
		font_select:SetValue(name)
		self:ChangeFont(name, self.FontSizeConVar:GetInt())
		RunConsoleCommand("wire_expression2_editor_font", name)
	end

	function font_select.OnSelect(panel, index, value, name)
		if name then
			apply_font(name)
			return
		end

		panel:SetValue(self.FontConVar:GetString())
		Derma_StringRequestNoBlur("Enter custom font:", "", "", apply_font)
	end

	for name, description in pairs(self.Fonts) do
		font_select:AddChoice(name .. (description ~= "" and " (" .. description .. ")" or ""), name)
	end

	font_select:AddChoice("Custom...")
	font_select:SetValue(self.FontConVar:GetString())

	local font_size_select = vgui.Create("DComboBox", font_row)

	function font_size_select.OnSelect(panel, index, value, font_size)
		self:ChangeFont(self.FontConVar:GetString(), font_size)
		RunConsoleCommand("wire_expression2_editor_font_size", tostring(font_size))
	end

	for i = 11, 26 do
		font_size_select:AddChoice(i .. (i == 16 and " (default)" or ""), i)
	end

	font_size_select:SetValue(self.FontSizeConVar:GetString())
	font_size_select:SetWide(90)
	font_size_select:Dock(RIGHT)
	font_size_select:DockMargin(4, 0, 0, 0)
	font_select:Dock(FILL)

	local antialias_editor = checkbox("Enable antialiasing", "wire_expression2_editor_font_antialiasing")

	function antialias_editor.OnChange(check, val)
		self:ChangeFont(self.FontConVar:GetString(), self.FontSizeConVar:GetInt())
	end

	section("Indentation")

	checkbox("Increase indentation after an opening brace", "wire_expression2_autoindent")
	checkbox("Insert spaces instead of tabs", "wire_expression2_editor_insert_spaces")
	checkbox("Auto-detect indentation", "wire_expression2_editor_detect_indentation", "Use the most common indentation in this file.")

	local tab_size = vgui.Create("DNumSlider")
	dlist:AddItem(tab_size)
	tab_size:SetText("Tab width")
	tab_size:SetMinMax(1, 16)
	tab_size:SetDecimals(0)
	tab_size:SetConVar("wire_expression2_editor_tab_size")

	section("Autocomplete")
	checkbox("Enable autocomplete", "wire_expression2_autocomplete")
	checkbox("Show suggestion details", "wire_expression2_autocomplete_moreinfo")
	checkbox(
		"Highlight the completed word", "wire_expression2_autocomplete_highlight_after_use",
		"In E2, this applies to variables and constants."
	)

	local controls_label = vgui.Create("DLabel")
	dlist:AddItem(controls_label)
	controls_label:SetText("Keyboard and mouse controls")
	controls_label:SizeToContents()

	mode_selector(dlist, GetConVar("wire_expression2_autocomplete_controlstyle"), {
		{ "Default", "Select with Tab or Ctrl+Tab. Accept with Enter or Space. Cancel with an arrow key." },
		{ "Visual C# style", "Select with the arrow keys. Accept with Tab, Enter or Space.\nCtrl+Space accepts the first match. Ctrl+B validates the code." },
		{ "Mouse wheel", "Select with the mouse wheel. Middle-click to accept." },
		{ "Mouse wheel and Enter", "Select with the mouse wheel. Press Enter to accept." },
		{ "Eclipse style", "Press Enter for the first match or Tab to browse with the arrow keys.\nPress Enter to accept or Space to cancel." },
		{ "Atom/IntelliJ style", "Select with the arrow keys. Accept with Tab or Enter." }
	})

	section("Tabs and sessions")
	checkbox("Open files in a new tab", "wire_expression2_new_tab_on_open")
	checkbox("Save tabs on close", "wire_expression2_editor_savetabs", "Remember the paths of open files saved to disk.")
	checkbox("Restore tabs from the last session", "wire_expression2_editor_openoldtabs", "Reopen saved files from the previous session.")

	section("Editor behavior")
	checkbox("Show cursor position", "wire_expression2_editor_display_caret_pos")
	checkbox("Highlight matching words on double-click", "wire_expression2_editor_highlight_on_double_click")

	local world_clicker = checkbox("Allow clicks outside the editor", "wire_expression2_editor_worldclicker")

	function world_clicker.OnChange(pnl, value)
		self:GetParent():SetWorldClicker(value)
	end

	checkbox("Scroll to the first warning after validation", "wire_expression2_editor_show_warning_on_validate")

	section("Syntax colors")
	dlist:AddItem(mix_panel)

	sheet = self:AddControlPanelTab("Expression 2", "icon16/computer.png", "Expression 2 settings")
	dlist = control_list(sheet.Panel)

	local function whitelist(text, convar)
		local caption = vgui.Create("DLabel")
		caption:SetText(text)
		caption:SizeToContents()
		dlist:AddItem(caption)

		local entry = vgui.Create("DTextEntry")
		entry:SetConVar(convar)
		entry:SetTooltip("Separate names with commas.")
		dlist:AddItem(entry)
	end

	section("Console commands")
	checkbox("Allow E2 to run console commands", "wire_expression2_concmd")
	whitelist("Allowed commands (comma-separated)", "wire_expression2_concmd_whitelist")

	section("Console variables")
	checkbox("Allow E2 to read console variables", "wire_expression2_convar")
	whitelist("Allowed variables (comma-separated)", "wire_expression2_convar_whitelist")

	section("Block comments")
	mode_selector(dlist, self.BlockCommentStyleConVar, {
		{ "Place markers on separate lines", "#[\nFirst line\nSecond line\n]#" },
		{ "Wrap the selection with markers", "#[First line\nSecond line]#" },
		{ "Prefix each line with #", "#First line\n#Second line" }
	})

	section("Remote updater")
	checkbox("Sync ops and CPU usage (admins only)", "wire_expression_ops_sync_subscribe", "Show live usage for all E2 chips while the remote updater is open.")

	sheet = self:AddControlPanelTab("Remote updater", "icon16/world.png", "Manage E2 chips remotely")

	local update_all = vgui.Create("DButton", sheet.Panel)
	update_all:Dock(BOTTOM)
	update_all:DockMargin(0, 2, 0, 0)
	update_all:SetText("Refresh list (all chips)")

	local update_list = vgui.Create("DButton", sheet.Panel)
	update_list:Dock(BOTTOM)
	update_list:DockMargin(0, 2, 0, 0)
	update_list:SetText("Refresh list (my chips)")

	local chip_list = control_list(sheet.Panel)

	local painted = 0
	local opened = false

	function chip_list:Paint()
		painted = SysTime() + 0.05
	end

	timer.Create("wire_expression2_ops_sync_check", 0, 0, function()
		if painted > SysTime() and not opened then
			opened = true

			if Editor.ops_sync_subscribe:GetBool() then
				RunConsoleCommand("wire_expression_ops_sync", "1")
			end
		elseif painted < SysTime() and opened then
			opened = false
			RunConsoleCommand("wire_expression_ops_sync", "0")
		end
	end)

	function update_list:DoClick(show_all)
		local chips = ents.FindByClass("gmod_wire_expression2")
		chip_list:Clear()

		for _, v in ipairs(chips) do
			local ply = v:GetInstancePlayer()

			if show_all or IsValid(ply) and ply == LocalPlayer() then
				local nick

				if not ply or not ply:IsValid() then
					nick = "Unknown"
				else
					nick = ply:Nick()
				end

				local name = v:GetGateName()

				local singleline = string.match(name, "(.-)\n")

				if singleline then
					name = singleline .. "..."
				end

				local layout = WireTextEditor.Layout.New(name)

				if layout.length > 20 then
					name = string.sub(name, 1, layout:Byte(21) - 1) .. "..."
				end

				local panel = vgui.Create("DPanel")
				panel:SetTall(LocalPlayer():IsAdmin() and 74 or 47)

				function panel:Paint()
					local w, h = self:GetSize()
					draw.RoundedBox(1, 0, 0, w, h, Color(65, 105, 255, 100))
				end

				chip_list:AddItem(panel)

				local label = vgui.Create("DLabel", panel)
				local idx = v:EntIndex()
				local owner_str

				if CPPI then
					local owner = v:CPPIGetOwner()

					if IsValid(owner) and owner:Nick() ~= nick then
						owner_str = string.format("Owner: %s | Code Author: %s", owner:Nick(), nick)
					else
						owner_str = "Owner: " .. nick
					end
				else
					owner_str = "Owner: " .. nick
				end

				local str = string.format("Name: %s\n%s\nEntity index: %d", name, owner_str, idx)

				if LocalPlayer():IsAdmin() then
					str = str .. "\nCPU Time: 0us\nOPS: 0 (0%)"
					track_chip_usage(label, v, name, owner_str)
				end

				label:SetText(str)
				label:SizeToContents()
				label:SetWide(280)
				label:SetWrap(true)
				label:SetPos(4, 4)
				label:SetTextColor(Color(255, 255, 255, 255))

				local upload = vgui.Create("DButton", panel)
				upload:SetText("Upload")
				upload:SetSize(57, 18)

				function upload:DoClick()
					WireLib.Expression2Upload(v)
				end

				local download = vgui.Create("DButton", panel)
				download:SetText("Download")
				download:SetSize(57, 18)

				function download:DoClick()
					RunConsoleCommand("wire_expression_requestcode", v:EntIndex())
				end

				local halt = vgui.Create("DButton", panel)
				halt:SetText("Halt execution")
				halt:SetSize(75, 18)

				function halt:DoClick()
					RunConsoleCommand("wire_expression_forcehalt", v:EntIndex())
				end

				local reset = vgui.Create("DButton", panel)
				reset:SetText("Reset")
				reset:SetSize(39, 18)

				function reset:DoClick()
					RunConsoleCommand("wire_expression_reset", v:EntIndex())
				end

				function panel:PerformLayout(width)
					local right = width - 4
					download:SetPos(right - download:GetWide(), 4)
					upload:SetPos(right - download:GetWide() - upload:GetWide() - 2, 4)
					halt:SetPos(right - halt:GetWide(), 24)
					reset:SetPos(right - halt:GetWide() - reset:GetWide() - 2, 24)
				end
			end
		end

		chip_list:InvalidateLayout()
	end

	function update_all:DoClick()
		update_list:DoClick(true)
	end
end

-- used with color-circles
function Editor:TranslateValues(panel, x, y)
	x = x - 0.5
	y = y - 0.5
	local angle = math.atan2(x, y)
	local length = math.sqrt(x * x + y * y)
	length = math.Clamp(length, 0, 0.5)
	x = 0.5 + math.sin(angle) * length
	y = 0.5 + math.cos(angle) * length
	panel:SetHue(math.deg(angle) + 270)
	panel:SetSaturation(length * 2)
	panel:SetRGB(HSVToColor(panel:GetHue(), panel:GetSaturation(), 1))
	panel:SetFrameColor()

	return x, y
end

-- options

function Editor:NewScript(incurrent)
	if not incurrent and self.NewTabOnOpen:GetBool() then
		self:NewTab()
	else
		self:AutoSave()
		self:ChosenFile()

		-- Set title
		self:GetActiveTab():SetText("generic")
		self.C.TabHolder:InvalidateLayout()

		if self.E2 then
			-- add both code1 and code2 to the editor
			local defaultcode = get_default_code()
			self:SetCode(defaultcode)
			local ed = self:GetCurrentEditor()
			-- mark only code2
			ed.Start = ed:MovePosition({ 1, 1 }, WireTextEditor.Layout.New(code1).length)
			ed.Caret = ed:MovePosition({ 1, 1 }, WireTextEditor.Layout.New(defaultcode).length)
		else
			self:SetCode("")
		end
	end
end

local wire_expression2_editor_savetabs = CreateClientConVar("wire_expression2_editor_savetabs", "1", true, false)

local id = 0

function Editor:InitShutdownHook()
	id = id + 1

	-- save code when shutting down
	hook.Add("ShutDown", "wire_expression2_ShutDown" .. id, function()
		local buffer = self:GetCode()

		if is_default_code(buffer) then
			return
		end

		file.CreateDir(self.Location)
		file.Write(self.Location .. "/_shutdown_.txt", buffer)

		if wire_expression2_editor_savetabs:GetBool() then
			self:SaveTabs()
		end
	end)
end

function Editor:SaveTabs()
	local strtabs = ""
	local tabs = {}

	for i = 1, self:GetNumTabs() do
		local chosenfile = self:GetEditor(i).chosenfile

		if chosenfile and chosenfile ~= "" and not tabs[chosenfile] then
			strtabs = strtabs .. chosenfile .. ";"
			tabs[chosenfile] = true -- Prevent duplicates
		end
	end

	strtabs = string.sub(strtabs, 1, -2)

	file.CreateDir(self.Location)
	file.Write(self.Location .. "/_tabs_.txt", strtabs)
end

local wire_expression2_editor_openoldtabs = CreateClientConVar("wire_expression2_editor_openoldtabs", "1", true, false)

function Editor:OpenOldTabs()
	if not file.Exists(self.Location .. "/_tabs_.txt", "DATA") then
		return
	end

	-- Read file
	local tabs = file.Read(self.Location .. "/_tabs_.txt")

	if not tabs or tabs == "" then
		return
	end

	-- Explode around ;
	tabs = string.Explode(";", tabs)

	if not tabs or #tabs == 0 then
		return
	end

	-- Temporarily remove fade time
	self:FixTabFadeTime()

	local is_first = true

	for _, v in pairs(tabs) do
		if v and v ~= "" then
			if file.Exists(v, "DATA") then
				-- Open it in a new tab
				self:LoadFile(v, true)

				-- If this is the first loop, close the initial tab.
				if is_first then
					timer.Simple(0, function()
						self:CloseTab(1)
					end)

					is_first = false
				end
			end
		end
	end
end

-- On a successful validation run, will call this with the compiler object
function Editor:SetValidateData(compiler)
	-- Set methods and functions from all includes for syntax highlighting.
	local editor = self:GetCurrentEditor()
	editor.PaintRows = {}
	editor.LocalFunctions = {}
	editor.e2fs_functions = compiler.user_functions

	local function_sigs = {}

	for name, overloads in pairs(compiler.user_functions) do
		for args in pairs(overloads) do
			function_sigs[name .. "(" .. args .. ")"] = true
		end
	end

	local allkeys = {}

	for meta, names in pairs(compiler.user_methods) do
		for name, overloads in pairs(names) do
			allkeys[name] = true

			for args in pairs(overloads) do
				function_sigs[name .. "(" .. meta .. ":" .. args .. ")"] = true
			end
		end
	end

	editor.e2fs_methods = allkeys
	editor.e2_functionsig_lookup = function_sigs
end

function Editor:Validate(gotoerror)
	local header_color, header_text = nil, nil
	local problems_errors, problems_warnings = {}, {}

	if self.EditorType == "E2" then
		local errors, _, warnings, compiler = self:Validator(self:GetCode(), self:GetChosenFile())

		if not errors then ---@cast compiler -?
			self:SetValidateData(compiler)

			if warnings then
				header_color = Color(163, 130, 64, 255)

				local nwarnings = #warnings
				local warning = warnings[1]

				if gotoerror and self.ScrollToWarning:GetBool() then
					header_text = "Warning (1/" .. nwarnings .. "): " .. warning.message

					self:GetCurrentEditor():SetCaret({ warning.trace.start_line, warning.trace.start_col })
				else
					header_text = "Validated with " .. nwarnings .. " warning(s)."
				end

				problems_warnings = warnings
			else
				header_color = Color(0, 110, 20, 255)
				header_text = "Validation successful"
			end
		else
			header_color = Color(110, 0, 20, 255)

			local nerrors, error = #errors, errors[1]

			if gotoerror then
				header_text = "Error (1/" .. nerrors .. "): " .. error.message

				if error.trace then
					self:GetCurrentEditor():SetCaret({ error.trace.start_line, error.trace.start_col })
				end
			else
				header_text = "Failed to compile with " .. nerrors .. " errors(s)."
			end

			problems_errors = errors
		end
	elseif self.Validator then
		header_color = Color(64, 64, 64, 180)
		header_text = "Recompiling..."
		self:Validator(self:GetCode(), self:GetChosenFile())
	end

	self.C.Val:Update(problems_errors, problems_warnings, header_text, header_color)

	return true
end

function Editor:SetValidatorStatus(text, r, g, b, a)
	self.C.Val:SetBGColor(r or 0, g or 180, b or 0, a or 180)
	self.C.Val:SetText("   " .. text)
end

function Editor:SubTitle(sub)
	if not sub then
		self.subTitle = ""
	else
		self.subTitle = " - " .. sub
	end
end

local wire_expression2_editor_worldclicker = CreateClientConVar("wire_expression2_editor_worldclicker", "0", true, false)

function Editor:SetV(bool)
	if bool then
		self:MakePopup()
		self:InvalidateLayout(true)

		if self.E2 then
			self:Validate()
		end
	end

	self:SetVisible(bool)
	self:SetKeyboardInputEnabled(bool)

	-- Allow updating E2 chips without closing the editor.
	self:GetParent():SetWorldClicker(wire_expression2_editor_worldclicker:GetBool() and bool)
	RunConsoleCommand("wire_expression2_event", bool and "editor_open" or "editor_close")

	if not e2_function_data_received and bool then -- Request the E2 functions
		RunConsoleCommand("wire_expression2_sendfunctions")
	end
end

function Editor:GetChosenFile()
	return self:GetCurrentEditor().chosenfile
end

function Editor:ChosenFile(line)
	self:GetCurrentEditor().chosenfile = line

	if line then
		self:SubTitle("Editing: " .. line)
	else
		self:SubTitle()
	end
end

function Editor:FindOpenFile(file_path)
	for i = 1, self:GetNumTabs() do
		local ed = self:GetEditor(i)

		if ed.chosenfile == file_path then
			return ed
		end
	end
end

function Editor:ExtractName()
	if not self.E2 then
		self.savefilefn = "filename"
		return
	end

	local code = self:GetCode()
	local name = extract_name_from_code(code)

	if name and name ~= "" then
		Expression2SetName(name)
		self.savefilefn = name
	else
		Expression2SetName(nil)
		self.savefilefn = "filename"
	end
end

function Editor:SetCode(code)
	self:GetCurrentEditor():SetText(code)
	self.savebuffer = self:GetCode()

	if self.E2 then
		self:Validate()
	end

	self:ExtractName()
end

function Editor:GetEditor(n)
	if self.C.TabHolder.Items[n] then
		return self.C.TabHolder.Items[n].Panel
	end
end

function Editor:GetCurrentEditor()
	return self:GetActiveTab():GetPanel()
end

function Editor:GetCode()
	return self:GetCurrentEditor():GetValue()
end

function Editor:Open(line, code, forcenewtab)
	if self:IsVisible() and not line and not code then
		self:Close()
	end

	hook.Run("WireEditorOpen", self, line, code, forcenewtab)
	self:SetV(true)

	if self.chip then
		self.C.SaE:SetText("Upload & Exit")
	else
		self.C.SaE:SetText("Save and Exit")
	end

	if code then
		if not forcenewtab then
			for i = 1, self:GetNumTabs() do
				if self:GetEditor(i).chosenfile == line then
					self:SetActiveTab(i)
					self:SetCode(code)

					return
				elseif self:GetEditor(i):GetValue() == code then
					self:SetActiveTab(i)

					return
				end
			end
		end

		local _, tabtext = get_preferred_titles(line, code)
		local tab

		if self.NewTabOnOpen:GetBool() or forcenewtab then
			tab = self:CreateTab(tabtext).Tab
		else
			tab = self:GetActiveTab()
			tab:SetText(tabtext)
			self.C.TabHolder:InvalidateLayout()
		end

		self:SetActiveTab(tab)

		self:ChosenFile()
		self:SetCode(code)

		if line then
			self:SubTitle("Editing: " .. line)
		end

		return
	end

	if line then
		self:LoadFile(line, forcenewtab)

		return
	end
end

function Editor:SaveFile(line, close, save_as)
	self:ExtractName()

	if close and self.chip then
		if not self:Validate(true) then
			return
		end

		WireLib.Expression2Upload(self.chip, self:GetCode())
		self:Close()

		return
	end

	if not line or save_as or line == self.Location .. "/" .. ".txt" then
		local str

		if self.C.Browser.File then
			str = self.C.Browser.File.FileDir -- Get FileDir

			if str and str ~= "" then -- Check if not nil
				-- Remove "expression2/" or "cpuchip/" etc
				local n, _ = string.find(str, "/", 1, true)
				str = string.sub(str, n + 1, -1)

				if str and str ~= "" then -- Check if not nil
					if string.Right(str, 4) == ".txt" then -- If it's a file
						str = string.Left(string.GetPathFromFilename(str), -2) -- Get the file path instead

						if not str or str == "" then
							str = nil
						end
					end
				else
					str = nil
				end
			else
				str = nil
			end
		end

		Derma_StringRequestNoBlur("Save to New File", "", (str ~= nil and str .. "/" or "") .. self.savefilefn,
			function(str_text_out)
				str_text_out = string.gsub(str_text_out, ".", invalid_filename_chars)
				local save_location = self.Location .. "/" .. str_text_out .. ".txt"

				if file.Exists(save_location, "DATA") then
					Derma_QueryNoBlur(
						"The file '" .. str_text_out .. "' already exists. Do you want to overwrite it?",
						"File already exists",
						"Yes", function() self:SaveFile(save_location, close) end,
						"No", function() end
					)
				else
					self:SaveFile(save_location, close)
				end

				self:UpdateActiveTabTitle()
			end
		)

		return
	end

	if string.GetFileFromFilename(line) == ".txt" then
		surface.PlaySound("buttons/button10.wav")
		notification.AddLegacy("Failed to save file without filename!", NOTIFY_ERROR, 7)

		return
	end

	file.CreateDir(string.GetPathFromFilename(line))
	file.Write(line, self:GetCode())

	local f = file.Open(line, "r", "DATA")

	if f then
		f:Close()
		local panel = self.C.Val
		timer.Simple(0, function() panel.SetText(panel, "   Saved as " .. line) end)
		surface.PlaySound("ambient/water/drip3.wav")

		if not self.chip then
			self:ChosenFile(line)
		end

		if close then
			if self.E2 then
				notification.AddLegacy("Expression saved as " .. line .. ".", NOTIFY_GENERIC, 7)
			else
				notification.AddLegacy("Source code saved as " .. line .. ".", NOTIFY_GENERIC, 7)
			end

			self:Close()
		end
	else
		surface.PlaySound("buttons/button10.wav")
		notification.AddLegacy("Failed to save file as " .. line .. ".", NOTIFY_ERROR, 7)
	end
end

function Editor:LoadFile(line, forcenewtab)
	if not line or file.IsDir(line, "DATA") then
		return
	end

	local f = file.Open(line, "r", "DATA")

	if not f then
		WireLib.AddNotify("Erroring opening file: " .. line, NOTIFY_ERROR, 5, NOTIFYSOUND_ERROR1)
	else
		local str = f:Read(f:Size()) or ""
		f:Close()
		self:AutoSave()

		if not forcenewtab then
			for i = 1, self:GetNumTabs() do
				if self:GetEditor(i).chosenfile == line then
					self:SetActiveTab(i)

					if forcenewtab ~= nil then
						self:SetCode(str)
					end

					return
				elseif self:GetEditor(i):GetValue() == str then
					self:SetActiveTab(i)
					return
				end
			end
		end

		local _, tabtext = get_preferred_titles(line, str)
		local tab

		if self.NewTabOnOpen:GetBool() or forcenewtab then
			tab = self:CreateTab(tabtext).Tab
		else
			tab = self:GetActiveTab()
			tab:SetText(tabtext)
			self.C.TabHolder:InvalidateLayout()
		end

		self:SetActiveTab(tab)
		self:ChosenFile(line)

		self:SetCode(str)
	end
end

function Editor:Close()
	timer.Stop("e2autosave")
	local ok, err = pcall(self.AutoSave, self)

	if not ok then
		WireLib.Notify(nil, "Failed to autosave file while closing E2 editor.\n" .. err, 3)
	end

	ok = pcall(self.Validate, self)

	if not ok then
		WireLib.Notify(nil, "Failed to validate file while closing E2 editor.\n", 2)
	end

	ok, err = pcall(self.ExtractName, self)

	if not ok then
		WireLib.Notify(nil, "Failed to extract name while closing E2 editor.\n" .. err, 3)
	end

	self:SetV(false)
	self.chip = false

	ok, err = pcall(self.SaveEditorSettings, self)

	if not ok then
		WireLib.Notify(nil, "Failed to save editor settings while closing E2 editor.\n" .. err, 3)
	end

	hook.Run("WireEditorClose", self)
end

function Editor:Setup(title, location, editor_type)
	self.Title = title
	self.Location = location
	self.EditorType = editor_type
	self.C.Browser:Setup(location)

	self:SetEditorMode(editor_type or "Default")
	local editor_mode = WireTextEditor.Modes[self:GetEditorMode() or "Default"]

	local help_mode = E2Helper.Modes[editor_type or ""] or E2Helper.Modes[(editor_mode and editor_mode.E2HelperCategory) or ""]

	if help_mode then -- Add "E2Helper" button
		local e2_help = vgui.Create("Button", self.C.Menu)
		e2_help:SetSize(58, 20)
		e2_help:Dock(RIGHT)
		e2_help:SetText("E2Helper")

		function e2_help.DoClick()
			E2Helper.Show()

			if editor_mode and editor_mode.E2HelperCategory then
				E2Helper:SetMode(editor_mode.E2HelperCategory)
			else
				E2Helper:SetMode(editor_type)
			end
		end

		self.C.E2Help = e2_help
	end

	local use_validator = false
	local use_sound_browser = false

	if editor_mode then
		use_validator = editor_mode.UseValidator
		use_sound_browser = editor_mode.UseSoundBrowser

		if use_validator and editor_mode.Validator then
			self.Validator = editor_mode.Validator -- Takes self, self:GetCode(), self:GetChosenFile()
		end
	end

	if not use_validator then
		self.C.Val:SetVisible(false)
	end

	if use_sound_browser then -- Add "Sound Browser" button
		local sound_browser = vgui.Create("Button", self.C.Menu)
		sound_browser:SetSize(85, 20)
		sound_browser:Dock(RIGHT)
		sound_browser:SetText("Sound Browser")
		sound_browser.DoClick = function() RunConsoleCommand("wire_sound_browser_open") end
		self.C.SoundBrw = sound_browser
	end

	if editor_type == "E2" then
		self.E2 = true
	end

	self:NewScript(true) -- Opens initial tab, in case OpenOldTabs is disabled or fails.

	if wire_expression2_editor_openoldtabs:GetBool() then
		self:OpenOldTabs()
	end

	self:LoadSyntaxColors()

	self:InvalidateLayout()
end

vgui.Register("Expression2EditorFrame", Editor, "DFrame")

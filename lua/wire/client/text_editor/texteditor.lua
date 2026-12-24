--
-- Expression 2 Text Editor for Garry's Mod
-- Andreas "Syranide" Svensson, me@syranide.com
--

local string_Explode = string.Explode
local table_concat = table.concat
local string_sub = string.sub
local math_floor = math.floor
local math_Clamp = math.Clamp
local math_ceil = math.ceil
local string_match = string.match
local string_gsub = string.gsub
local string_rep = string.rep
local string_byte = string.byte
local string_format = string.format
local math_max = math.max
local string_find = string.find
local math_min = math.min
local table_sort = table.sort
local surface_SetDrawColor = surface.SetDrawColor
local surface_DrawRect = surface.DrawRect
local surface_DrawOutlinedRect = surface.DrawOutlinedRect
local surface_SetFont = surface.SetFont
local surface_GetTextSize = surface.GetTextSize
local surface_PlaySound = surface.PlaySound
local surface_SetTextPos = surface.SetTextPos
local surface_SetTextColor = surface.SetTextColor
local surface_DrawText = surface.DrawText
local draw_SimpleText = draw.SimpleText
local draw_WordBox = draw.WordBox
local draw_RoundedBox = draw.RoundedBox

local tab_size_cvar = CreateClientConVar("wire_expression2_editor_tab_size", "4", true, false, "Tab width in columns", 1, 16)
local insert_spaces = CreateClientConVar("wire_expression2_editor_insert_spaces", "0", true, false)

local line_layout = {}
line_layout.__index = line_layout

-- Keep malformed bytes editable and preserve them when saving.
local function decode(text, pos)
	local first = string_byte(text, pos)

	if first < 128 then
		return first, pos + 1
	end

	if first >= 194 and first <= 244 then
		local size = first < 224 and 2 or first < 240 and 3 or 4
		local value = first % (size == 2 and 32 or size == 3 and 16 or 8)

		for i = pos + 1, pos + size - 1 do
			local byte = string_byte(text, i)

			if not byte or byte < 128 or byte >= 192 then
				return -1, pos + 1
			end

			value = value * 64 + byte - 128
		end

		if (size == 3 and value < 0x800) or (size == 4 and value < 0x10000) or (value >= 0xD800 and value <= 0xDFFF) or value > 0x10FFFF then
			return -1, pos + 1
		end

		return value, pos + size
	end

	return -1, pos + 1
end

-- Expand each Unicode table on first use.
local grapheme_ranges, word_ranges, fold_ranges
local graphemes, words, case_fold

local function read_ranges(groups)
	local ranges = {}

	for name, group in pairs(groups) do
		for first, last in string.gmatch(group, "(%x+)%-?(%x*)") do
			local start = tonumber(first, 16)
			ranges[#ranges + 1] = { start, tonumber(last, 16) or start, name }
		end
	end

	table_sort(ranges, function(a, b) return a[1] < b[1] end)
	return ranges
end

local function lookup(ranges, code)
	local low, high = 1, #ranges

	while low <= high do
		local mid = math_floor((low + high) / 2)
		local range = ranges[mid]

		if code < range[1] then
			high = mid - 1
		elseif code > range[2] then
			low = mid + 1
		else
			return range[3]
		end
	end
end

local function read_folds()
	local result = {}

	for step, group in ipairs({ fold_ranges.consecutive, fold_ranges.alternating }) do
		for first, last, target in string.gmatch(group, "(%x+)%-(%x+):(%x+)") do
			local start = tonumber(first, 16)
			local delta = tonumber(target, 16) - start

			for cp = start, tonumber(last, 16), step do
				result[cp] = utf8.char(cp + delta)
			end
		end
	end

	for code, value in string.gmatch(fold_ranges.exceptions, "(%x+):(%S+)") do
		result[tonumber(code, 16)] = value
	end

	return result
end

local function property(code)
	if code >= 32 and code < 127 then
		return "Other"
	elseif code >= 0xAC00 and code <= 0xD7A3 then
		return (code - 0xAC00) % 28 == 0 and "LV" or "LVT"
	elseif code == -1 then
		return "Control"
	end

	graphemes = graphemes or read_ranges(grapheme_ranges)
	return lookup(graphemes, code) or "Other"
end

-- Extended grapheme boundaries (UAX #29).
local function joins(prev, prop, indic, emoji, pair)
	if prev == "CR" and prop == "LF" then
		return true
	elseif prev == "Control" or prev == "CR" or prev == "LF" or prop == "Control" or prop == "CR" or prop == "LF" then
		return false
	elseif prev == "L" and (prop == "L" or prop == "V" or prop == "LV" or prop == "LVT") then
		return true
	elseif (prev == "LV" or prev == "V") and (prop == "V" or prop == "T") then
		return true
	elseif (prev == "LVT" or prev == "T") and prop == "T" then
		return true
	elseif prop == "Extend" or prop == "Linker" or prop == "ZWJ" or prop == "SpacingMark" or prev == "Prepend" then
		return true
	end

	return indic == "Linker" and prop == "Consonant" or emoji == "ZWJ" and prop == "Pictograph" or pair and prop == "Regional_Indicator"
end

local function boundaries(text)
	local bytes = {}
	local pos = 1
	local prev, indic, emoji, pair

	while pos <= #text do
		local cp, next_pos = decode(text, pos)
		local prop = property(cp)

		if pos == 1 or not joins(prev, prop, indic, emoji, pair) then
			bytes[#bytes + 1] = pos
		end

		if prop == "Consonant" then
			indic = prop
		elseif prop == "Linker" and indic then
			indic = prop
		elseif (prop ~= "Extend" and prop ~= "ZWJ") or cp == 0x200C then
			indic = nil
		end

		if prop == "Pictograph" then
			emoji = prop
		elseif emoji == "Pictograph" and prop == "ZWJ" then
			emoji = prop
		elseif emoji ~= "Pictograph" or (prop ~= "Extend" and prop ~= "Linker") then
			emoji = nil
		end

		pair = prop == "Regional_Indicator" and not pair
		prev = prop
		pos = next_pos
	end

	bytes[#bytes + 1] = #text + 1

	return bytes
end

-- Source positions are one-based bytes. Columns start at zero.
local function new_layout(text, tab_size, font, width, advances)
	local line = setmetatable({ text = text, length = #text, tab_size = tab_size, font = font, width = width }, line_layout)

	if not string.find(text, "[\r\128-\255]") then
		-- ASCII only needs a checkpoint after each tab.
		local tab = tab_size and string.find(text, "\t", 1, true)

		if tab then
			local bytes, ends = { 1 }, { 0 }

			while tab do
				local x = ends[#ends] + tab - bytes[#bytes]
				bytes[#bytes + 1] = tab + 1
				ends[#ends + 1] = (math_floor(x / tab_size) + 1) * tab_size
				tab = string.find(text, "\t", tab + 1, true)
			end

			line.tabs, line.ends = bytes, ends
		end

		return line
	end

	local bytes = boundaries(text)
	line.bytes = bytes
	line.length = #bytes - 1

	if not tab_size then
		return line
	end

	local columns = { 0 }
	local x = 0
	local unit = width or 1
	local tab_width = tab_size * unit

	if font then
		surface.SetFont(font)
		advances = advances or {}
	end

	for i = 1, #bytes - 1 do
		local start, stop = bytes[i], bytes[i + 1]
		local byte = string_byte(text, start)

		if byte == 9 then
			x = (math_floor(x / tab_width) + 1) * tab_width
		elseif byte < 128 and stop == start + 1 or not font then
			x = x + unit
		else
			local glyph = string_sub(text, start, stop - 1)

			if stop == start + 1 and byte >= 128 then
				glyph = "�"
				line.invalid = true
			end

			local advance = advances[glyph]

			if not advance then
				advance = surface_GetTextSize(glyph)
				advances[glyph] = advance
				advances.count = (advances.count or 0) + 1
			end

			x = x + (advance > 0 and advance or unit)
		end

		columns[i + 1] = x / unit
	end

	line.columns = columns

	return line
end

local function locate(values, value)
	local low, high = 1, #values

	while low < high do
		local mid = math_floor((low + high + 1) / 2)

		if values[mid] > value then
			high = mid - 1
		else
			low = mid
		end
	end

	return low
end

function line_layout:Index(byte)
	if self.bytes then
		return locate(self.bytes, byte)
	end

	return math_max(1, math_min(byte, self.length + 1))
end

function line_layout:Byte(index)
	index = math_max(1, math_min(index, self.length + 1))
	return self.bytes and self.bytes[index] or index
end

function line_layout:Column(byte)
	local index = self:Index(byte)

	if self.tabs then
		local i = locate(self.tabs, index)
		return self.ends[i] + index - self.tabs[i]
	end

	return self.columns and self.columns[index] or index - 1
end

function line_layout:AtColumn(x, round_up)
	if self.tabs then
		local i = locate(self.ends, x)
		local column = x - self.ends[i] + self.tabs[i]
		local after = self.tabs[i + 1]

		if after and column > after - 1 then
			local right = self.ends[i + 1] - x
			local left = column - after + 1
			return (round_up or left >= right) and after or after - 1
		end

		return self:Byte(math_floor(column + 0.5))
	elseif not self.columns then
		return self:Byte(math_floor(x + 0.5) + 1)
	end

	local index = locate(self.columns, x)
	local right = self.columns[index + 1]
	local left = self.columns[index]

	if right and x > left and (round_up or right - x <= x - left) then
		index = index + 1
	end

	return self.bytes[index]
end

function line_layout:Class(index)
	if index < 1 or index > self.length then
		return nil
	end

	local code = decode(self.text, self:Byte(index))

	if code >= 48 and code <= 57 or code >= 65 and code <= 90 or code >= 97 and code <= 122 or code == 95 then
		return "word"
	elseif code == 9 or code == 32 or code == 160 or code == 0x1680 or (code >= 0x2000 and code <= 0x200A) or code == 0x202F or code == 0x205F or code == 0x3000 then
		return "space"
	elseif code >= 128 then
		words = words or read_ranges(word_ranges)
		return lookup(words, code) or "symbol"
	end

	return "symbol"
end

function line_layout:Slice(first, last)
	if not self.invalid then
		return string_sub(self.text, first, last - 1)
	end

	local parts = {}

	while first < last do
		local code, next_pos = decode(self.text, first)
		parts[#parts + 1] = code == -1 and "�" or string_sub(self.text, first, next_pos - 1)
		first = next_pos
	end

	return table.concat(parts)
end

-- Case folding can change the number of bytes, e.g. İ and ß.
local function fold_case(text, map)
	if not string.find(text, "[\128-\255]") then
		return string.lower(text)
	end

	case_fold = case_fold or read_folds()
	local parts, offsets = {}, {}
	local pos, size = 1, 0

	while pos <= #text do
		local cp, next_pos = decode(text, pos)
		local part = case_fold[cp] or string.lower(string_sub(text, pos, next_pos - 1))

		if map then
			offsets[size + 1] = pos
		end

		parts[#parts + 1] = part
		size = size + #part
		pos = next_pos
	end

	offsets[size + 1] = pos

	return table.concat(parts), offsets
end

line_layout.New = new_layout
line_layout.Fold = fold_case

WireTextEditor = { Modes = {}, Layout = line_layout }

for _, filename in ipairs(file.Find("wire/client/text_editor/modes/*.lua","LUA")) do
	include("wire/client/text_editor/modes/" .. filename)
end

local default_style = { Color(255, 255, 255), false }
WireTextEditor.Modes.Default = { SyntaxColorLine = function(self, row) return { { self.Rows[row], default_style } } end }

local wire_expression2_autocomplete_controlstyle = CreateClientConVar( "wire_expression2_autocomplete_controlstyle", "0", true, false )

local AC_STYLE_DEFAULT = 0 -- Default style - Tab/CTRL+Tab to choose item;\nEnter/Space to use;\nArrow keys to abort.
local AC_STYLE_VISUALCSHARP = 1 -- Visual C# Style - Ctrl+Space to use the top match;\nArrow keys to choose item;\nTab/Enter/Space to use;\nCode validation hotkey (ctrl+space) moved to ctrl+b.
local AC_STYLE_SCROLLER = 2 -- Scroller style - Mouse scroller to choose item;\nMiddle mouse to use.
local AC_STYLE_SCROLLER_ENTER = 3 -- Scroller Style w/ Enter - Mouse scroller to choose item;\nEnter to use.
local AC_STYLE_ECLIPSE = 4 -- Eclipse Style - Enter to use top match;\nTab to enter auto completion menu;\nArrow keys to choose item;\nEnter to use;\nSpace to abort.
local AC_STYLE_ATOM = 5 -- Atom style - Tab/Enter to use, arrow keys to choose

local EDITOR = {}

function EDITOR:Init()
	self:SetCursor("beam")

	self.Rows = {""}
	self.Caret = {1, 1}
	self.Start = {1, 1}
	self.Scroll = {1, 1}
	self.Size = {1, 1}
	self.Undo = {}
	self.Redo = {}
	self.PaintRows = {}
	self.Layouts = {}
	self.DebugHover = nil
	self.CurrentVarValue = nil
	self.LocalFunctions = {}

	self.CurrentMode = assert(WireTextEditor.Modes.Default)

	self.LineNumberWidth = 2

	self.Blink = RealTime()

	self.ScrollBar = vgui.Create("DVScrollBar", self)
	self.ScrollBar:SetUp(1, 1)

	self.TextEntry = vgui.Create("TextEntry", self)
	self.TextEntry:SetMultiline(true)
	self.TextEntry:SetAllowNonAsciiCharacters(true)
	self.TextEntry:SetSize(0, 0)

	self.TextEntry.OnLoseFocus = function (self) self.Parent:_OnLoseFocus() end
	self.TextEntry.OnTextChanged = function (self) self.Parent:_OnTextChanged() end
	self.TextEntry.OnKeyCodeTyped = function (self, code) return self.Parent:_OnKeyCodeTyped(code) end

	self.TextEntry.Parent = self

	self.LastClick = 0

	self.e2fs_functions = {}
	self.e2fs_methods = {}

	self.e2_functionsig_lookup = {}

	self.Colors = {
		dblclickhighlight = Color(0, 100, 0),
		background = Color(32, 32, 32)
	}
end

function EDITOR:SetMode(mode_name)
	self.PaintRows = {}
	self.Brackets = nil
	self.CurrentVarValue = nil
	self.DebugHover = nil
	self.LocalFunctions = {}
	self.CurrentMode = WireTextEditor.Modes[mode_name or "Default"]

	if not self.CurrentMode then
		Msg("Couldn't find text editor mode '".. tostring(mode_name) .. "'")
		self.CurrentMode = assert(WireTextEditor.Modes.Default, "Couldn't find default text editor mode")
	end
end

function EDITOR:DoAction(name, ...)
	if not self.CurrentMode then
		return
	end

	local f = assert(self.CurrentMode, "No current mode set")[name]

	if not f then
		f = WireTextEditor.Modes.Default[name]
	end

	if f then
		return f(self, ...)
	end
end

function EDITOR:GetParent()
	return self.parentpanel
end

function EDITOR:RequestFocus()
	self.TextEntry:RequestFocus()
end

function EDITOR:OnGetFocus()
	self.TextEntry:RequestFocus()
end

function EDITOR:GetLineLayout(row, size)
	local text = self.Rows[row]
	local line = self.Layouts[row]
	size = size or math_Clamp(tab_size_cvar:GetInt(), 1, 16)

	if not line or line.text ~= text or line.tab_size ~= size or line.font ~= self.CurrentFont or line.width ~= self.FontWidth then
		local advances = self.GlyphWidths

		if not advances or advances.font ~= self.CurrentFont or advances.count >= 4096 then
			advances = { font = self.CurrentFont, count = 0 }
			self.GlyphWidths = advances
		end

		line = new_layout(text, size, self.CurrentFont, self.FontWidth, advances)
		self.Layouts[row] = line
	end

	return line
end

function EDITOR:TextX(row, byte)
	local column = self:GetLineLayout(row):Column(byte)
	return self.LineNumberWidth + 6 + (column - self.Scroll[2] + 1) * self.FontWidth
end

function EDITOR:CursorToCaret()
	local x, y = self:CursorPos()
	local row = math_min(#self.Rows, self.Scroll[1] + math_floor(math_max(0, y) / self.FontHeight))
	local column = math_max(0, x - self.LineNumberWidth - 6) / self.FontWidth + self.Scroll[2] - 1
	return { row, self:GetLineLayout(row):AtColumn(column) }
end

local wire_expression2_editor_highlight_on_double_click = CreateClientConVar( "wire_expression2_editor_highlight_on_double_click", "1", true, false )

local clipboard

function EDITOR:OpenContextMenu()
	self:AC_SetVisible( false )
	local menu = DermaMenu()

	if self:CanUndo() then
		menu:AddOption("Undo", function()
			self:DoUndo()
		end)
	end

	if self:CanRedo() then
		menu:AddOption("Redo", function()
			self:DoRedo()
		end)
	end

	if self:CanUndo() or self:CanRedo() then
		menu:AddSpacer()
	end

	if self:HasSelection() then
		menu:AddOption("Cut", function()
			self:Cut()
		end)

		menu:AddOption("Copy", function()
			self:Copy()
		end)
	end

	if clipboard then
		menu:AddOption("Paste", function()
			self:SetSelection(clipboard)
		end)
	end

	if self:HasSelection() then
		menu:AddOption("Delete", function()
			self:SetSelection()
		end)
	end

	menu:AddSpacer()

	menu:AddOption("Select all", function()
		self:SelectAll()
	end)

	menu:AddSpacer()

	menu:AddOption("Indent", function()
		self:Indent(false)
	end)

	menu:AddOption("Outdent", function()
		self:Indent(true)
	end)

	menu:AddOption("Convert indentation to tabs", function()
		self:ConvertIndentation(false)
	end)

	menu:AddOption("Convert indentation to spaces", function()
		self:ConvertIndentation(true)
	end)

	if self:HasSelection() then
		menu:AddSpacer()

		menu:AddOption("Comment Block", function()
			self:CommentSelection(false)
		end)

		menu:AddOption("Uncomment Block", function()
			self:CommentSelection(true)
		end)

		menu:AddOption("Comment Selection",function()
			self:BlockCommentSelection( false )
		end)

		menu:AddOption("Uncomment Selection",function()
			self:BlockCommentSelection( true )
		end)
	end

	self:DoAction("PopulateMenu", menu)

	menu:AddSpacer()

	menu:AddOption( "Copy with BBCode colors", function()
		local str = string_format( "[code][font=%s]", self:GetParent().FontConVar:GetString() )

		local prev_colors
		local first_loop = true

		for i=1,#self.Rows do
			local colors = self:GetPaintRow(i)

			for _, v in ipairs( colors ) do
				local color = v[2][1]

				if (prev_colors and prev_colors == color) or WireLib.Trim(v[1]) == "" then
					str = str .. v[1]
				else
					prev_colors = color

					if first_loop then
						str = str .. string_format( "[color=\"#%x%x%x\"]", color.r - 50, color.g - 50, color.b - 50 ) .. v[1]
						first_loop = false
					else
						str = str .. string_format( "[/color][color=\"#%x%x%x\"]", color.r - 50, color.g - 50, color.b - 50 ) .. v[1]
					end
				end
			end

			str = str .. "\r\n"
		end

		str = str .. "[/color][/font][/code]"

		clipboard = str
		SetClipboardText( str )
	end)

	menu:Open()

	return menu
end

function EDITOR:OnMousePressed(code)
	if code == MOUSE_LEFT then
		local cursor = self:CursorToCaret()
		self.PreferredColumn = nil

		if (CurTime() - self.LastClick) < 1 and self.tmp and cursor[1] == self.Caret[1] and cursor[2] == self.Caret[2] then
			self.Start, self.Caret = self:WordRange(self.Caret)
			self.tmp = false

			if wire_expression2_editor_highlight_on_double_click:GetBool() then
				self.HighlightWord = self:GetSelection()
			end

			return
		end

		self.HighlightWord = nil

		self.tmp = true

		self.LastClick = CurTime()
		self:RequestFocus()
		self.Blink = RealTime()
		self.MouseDown = true

		self.Caret = self:CopyPosition( cursor )

		if not input.IsKeyDown(KEY_LSHIFT) and not input.IsKeyDown(KEY_RSHIFT) then
			self.Start = self:CopyPosition( cursor )
		end

		self:AC_Check()
	elseif code == MOUSE_RIGHT then
		self:OpenContextMenu()
	end
end

function EDITOR:OnMouseReleased(code)
	if not self.MouseDown then
		return
	end

	if code == MOUSE_LEFT then
		self.MouseDown = nil

		if not self.tmp then
			return
		end

		self.Caret = self:CursorToCaret()
	end
end

function EDITOR:SetText(text)
	self.Rows = string_Explode("\r?\n", text, true)

	if self.Rows[#self.Rows] ~= "" then
		self.Rows[#self.Rows + 1] = ""
	end

	self.Caret = {1, 1}
	self.Start = {1, 1}
	self.Scroll = {1, 1}
	self.LastTabSize = nil
	self.Undo = {}
	self.Redo = {}
	self.PaintRows = {}
	self.Layouts = {}
	self.DebugHover = nil
	self.CurrentVarValue = nil
	self.LocalFunctions = {}
	self.PreferredColumn = nil
	self.Brackets = nil
	self.HighlightWord = nil
	self.Status = nil
	self.SearchLayout = nil
	self.DocumentLength = nil
	self.e2fs_functions = {}
	self.e2fs_methods = {}
	self.e2_functionsig_lookup = {}
	self:AC_Reset()
	self.ScrollBar:SetScroll(0)
	self.ScrollBar:SetUp(self.Size[1], #self.Rows - 1)
end

function EDITOR:GetValue()
	return (string_gsub(table_concat(self.Rows, "\n"), "\r", ""))
end

function EDITOR:HighlightLine( line, r, g, b, a )
	if not self.HighlightedLines then
		self.HighlightedLines = {}
	end

	if not r and self.HighlightedLines[line] then
		self.HighlightedLines[line] = nil
		return true
	elseif r and g and b and a then
		self.HighlightedLines[line] = { r, g, b, a }
		return true
	end

	return false
end

function EDITOR:ClearHighlightedLines() self.HighlightedLines = nil end

-- Untokenized rows with the same state share a marker.
local pending_rows = {
	[false] = { pending = true },
	comment = { pending = true, incoming = "comment", state = "comment" },
	string = { pending = true, incoming = "string", state = "string" }
}

local function tokenize_row(self, row, state)
	self.blockcomment = state == "comment"
	self.multilinestring = state == "string"
	local cells = self:SyntaxColorLine(row)
	cells.incoming = state
	cells.state = self.blockcomment and "comment" or self.multilinestring and "string" or nil
	local pos = 1

	for _, cell in ipairs(cells) do
		pos = pos + #cell[1]
		cell.stop = pos
	end

	return cells
end

function EDITOR:GetPaintRow(row)
	local cache = self.PaintRows
	local through = cache.through or 0
	local cells = cache[row]

	if row <= through and cells and not cells.pending then
		return cells
	end

	local scan = self.CurrentMode.ScanLine
	local first = scan and math_min(row, through + 1) or row
	local state = scan and cache[first - 1] and cache[first - 1].state

	for i = first, row do
		cells = cache[i]

		if not cells or cells.incoming ~= state or (i == row and cells.pending) then
			if i < row and scan(self.Rows[i], state) == state then
				cells = pending_rows[state or false]
			else
				cells = tokenize_row(self, i, state)
			end

			cache[i] = cells
		end

		state = cells.state
	end

	cache.through = math_max(through, row)

	return cells
end

local function first_cell(cells, byte)
	local low, high = 1, #cells + 1

	while low < high do
		local mid = math_floor((low + high) / 2)

		if cells[mid].stop <= byte then
			low = mid + 1
		else
			high = mid
		end
	end

	return low
end

-- Cache only the visible portions of syntax tokens.
local function visible_runs(line, cells, left, count)
	local view = line.view

	if view and view.cells == cells and view.left == left and view.count == count then
		return view
	end

	view = { cells = cells, left = left, count = count }
	line.view = view
	local first = line:AtColumn(left, true)
	local last = line:AtColumn(left + count, true)
	view.first, view.last = first, last
	local tab = (line.tabs or line.bytes) and string_find(line.text, "\t", first, true)

	for i = first_cell(cells, first), #cells do
		if first >= last then
			break
		end

		local cell = cells[i]
		local stop = math_min(cell.stop, last)

		if line.bytes and line:Byte(line:Index(stop)) < stop then
			stop = line:Byte(line:Index(stop) + 1)
		end

		while first < stop do
			local limit = tab and math_min(tab, stop) or stop

			if first < limit then
				local text = line:Slice(first, limit)

				if string_find(text, "%S") then
					view[#view + 1] = { text, cell[2], line:Column(first) - left }
				end
			end

			first = limit

			if first == tab and first < stop then
				first = first + 1
				tab = string_find(line.text, "\t", first, true)
			end
		end
	end

	return view
end

function EDITOR:PaintRange(row, start, stop, line)
	line = line or self:GetLineLayout(row)
	local left = self.Scroll[2] - 1
	local origin = self.LineNumberWidth + 6
	local x = origin + math_max(0, line:Column(start) - left) * self.FontWidth
	local last = stop and line:Column(stop) or line:Column(#line.text + 1) + 1
	local right = math_min(origin + (last - left) * self.FontWidth, self:GetWide())

	if right > x then
		surface_DrawRect(x, (row - self.Scroll[1]) * self.FontHeight, right - x, self.FontHeight)
	end
end

local number_color = Color(128, 128, 128)

function EDITOR:PaintLine(row, start, stop, size)
	if not self.Rows[row] then
		return
	end

	local cells = self:GetPaintRow(row)
	local line = self:GetLineLayout(row, size)
	local width, height = self.FontWidth, self.FontHeight
	local x, y = self.LineNumberWidth + 6, (row - self.Scroll[1]) * height

	if row == self.Caret[1] and self.TextEntry:HasFocus() then
		local color = self:GetSyntaxColor("background")
		surface_SetDrawColor(color.r + 10, color.g + 10, color.b + 10, 255)
		surface_DrawRect(x - 1, y, self:GetWide() - x + 1, height)
	end

	if self.HighlightedLines and self.HighlightedLines[row] then
		local color = self.HighlightedLines[row]
		surface_SetDrawColor(color[1], color[2], color[3], color[4])
		surface_DrawRect(x - 1, y, self:GetWide() - x + 1, height)
	end

	local runs = visible_runs(line, cells, self.Scroll[2] - 1, self.Size[2] + 2)

	if self.HighlightWord and self.HighlightWord ~= "" then
		if runs.word ~= self.HighlightWord then
			runs.word = self.HighlightWord
			runs.matches = self:FindAllWords(runs.word, line.text, line, runs.first, runs.last)
		end

		local color = self:GetSyntaxColor("dblclickhighlight")
		surface_SetDrawColor(color.r, color.g, color.b, 100)

		for _, match in ipairs(runs.matches) do
			self:PaintRange(row, match[1], match[2], line)
		end
	end

	if start and row >= start[1] and row <= stop[1] then
		surface_SetDrawColor(0, 0, 160, 255)
		self:PaintRange(row, row == start[1] and start[2] or 1, row == stop[1] and stop[2] or nil, line)
	end

	draw_SimpleText(tostring(row), self.CurrentFont, x - 4, y, number_color, TEXT_ALIGN_RIGHT)
	local font

	for _, run in ipairs(runs) do
		local style = run[2]
		local next_font = style[2] and self.CurrentFont .. "_Bold" or self.CurrentFont

		if font ~= next_font then
			font = next_font
			surface_SetFont(font)
		end

		surface_SetTextColor(style[1])
		surface_SetTextPos(x + run[3] * width, y)
		surface_DrawText(run[1])
	end
end

function EDITOR:PerformLayout()
	self.ScrollBar:SetSize(16, self:GetTall())
	self.ScrollBar:SetPos(self:GetWide() - 16, 0)

	self.Size[1] = math_max(1, math_floor(self:GetTall() / self.FontHeight) - 1)
	self.Size[2] = math_max(1, math_floor((self:GetWide() - self.LineNumberWidth - 22) / self.FontWidth) - 1)

	self.ScrollBar:SetUp(self.Size[1], #self.Rows - 1)
end

function EDITOR:HighlightArea( area, r,g,b,a )
	if not self.HighlightedAreas then
		self.HighlightedAreas = {}
	end

	if not r then
		local _start, _stop = area[1], area[2]

		for k,v in pairs( self.HighlightedAreas ) do
			local start = v[1][1]
			local stop = v[1][2]

			if start[1] == _start[1] and start[2] == _start[2] and stop[1] == _stop[1] and stop[2] == _stop[2] then
				table.remove( self.HighlightedAreas, k )
				break
			end
		end

		return true
	elseif r and g and b and a then
		self.HighlightedAreas[#self.HighlightedAreas+1] = {area, r, g, b, a }
		return true
	end

	return false
end

function EDITOR:ClearHighlightedAreas() self.HighlightedAreas = nil end

do
	-- match = { matchedWith, searchDown }
	local match_search = {
		["{"] = { "}", true },
		["}"] = { "{", false },

		["["] = { "]", true },
		["]"] = { "[", false },

		["("] = { ")", true },
		[")"] = { "(", false },
	}

	-- This will convert forward text position to reverse text position and vice versa
	local function fix_pos(row, pos, downward)
		return downward and pos or #row - pos + 1
	end

	local function match_balanced(self, start_pos, opening, closing, downward)
		local search_str = "[" .. string.PatternSafe(opening .. closing) .. "]"
		local balance = 0

		local start_index = start_pos[1]
		local end_index = downward and #self.Rows or 1
		local skip = downward and 1 or -1

		for row = start_index, end_index, skip do
			local row_str = downward and self.Rows[row] or string.reverse(self.Rows[row])
			local pos = row == start_pos[1] and fix_pos(row_str, start_pos[2], downward) or 1

			repeat
				local found_pos = string_find(row_str, search_str, pos)

				if found_pos then
					local editor_pos = { row, fix_pos(row_str, found_pos, downward) }
					local token = self:GetTokenAtPosition(editor_pos)

					if token ~= "comment" and token ~= "string" then
						local char = string_sub(row_str, found_pos, found_pos)

						if char == opening then
							balance = balance + 1
						else
							balance = balance - 1
						end

						if balance == 0 then
							return editor_pos
						end
					end

					pos = found_pos + 1
				end
			until not found_pos
		end
	end

	local function is_matchable(self, pos)
		local char = string_sub(self.Rows[pos[1]], pos[2], pos[2])

		if not match_search[char] then
			return false
		end

		local token = self:GetTokenAtPosition(pos)

		if token == "comment" or token == "string" then
			return false
		end

		return true
	end

	local function get_matching_character(self, pos)
		local char = string_sub(self.Rows[pos[1]], pos[2], pos[2])
		local info = match_search[char]

		return match_balanced(self, pos, char, info[1], info[2])
	end

	local function brackets(self)
		local row, byte = self.Caret[1], self.Caret[2]
		local cached = self.Brackets

		if cached and cached.row == row and cached.byte == byte and cached.cache == self.PaintRows then
			return cached
		end

		cached = { row = row, byte = byte, cache = self.PaintRows }
		self.Brackets = cached

		for i = math_max(1, byte - 1), byte do
			local pos = { row, i }

			if is_matchable(self, pos) then
				local match = get_matching_character(self, pos)

				if match then
					cached[1], cached[2] = pos, match
					break
				end
			end
		end

		return cached
	end

	function EDITOR:PaintTextOverlay()
		local first = self.Scroll[1]
		local last = math_min(#self.Rows, first + self.Size[1] + 1)

		if self.HighlightedAreas then
			for _, data in ipairs(self.HighlightedAreas) do
				local start, stop = self:MakeSelection(data[1])
				surface_SetDrawColor(data[2], data[3], data[4], data[5])

				for row = math_max(first, start[1]), math_min(last, stop[1]) do
					self:PaintRange(row, row == start[1] and start[2] or 1, row == stop[1] and stop[2] or nil)
				end
			end
		end

		if not self.TextEntry:HasFocus() or self.Caret[1] < first or self.Caret[1] > last then
			return
		end

		local x = self:TextX(self.Caret[1], self.Caret[2])

		if x >= self.LineNumberWidth + 6 and (RealTime() - self.Blink) % 0.8 < 0.4 then
			surface_SetDrawColor(240, 240, 240, 255)
			surface_DrawRect(x, (self.Caret[1] - first) * self.FontHeight, 1, self.FontHeight)
		end

		surface_SetDrawColor(255, 0, 0, 50)

		for _, pos in ipairs(brackets(self)) do
			if pos[1] >= first and pos[1] <= last then
				self:PaintRange(pos[1], pos[2], pos[2] + 1)
			end
		end
	end
end

local wire_expression2_editor_display_caret_pos = CreateClientConVar("wire_expression2_editor_display_caret_pos","0",true,false)

function EDITOR:Paint()
	self.Scroll[1] = math_floor(self.ScrollBar:GetScroll() + 1)
	self.LineNumberWidth = self.FontWidth * #tostring(#self.Rows)
	self.Size[2] = math_max(1, math_floor((self:GetWide() - self.LineNumberWidth - 22) / self.FontWidth) - 1)

	if not input.IsMouseDown(MOUSE_LEFT) then
		self:OnMouseReleased(MOUSE_LEFT)
	end

	if not self.PaintRows then
		self.PaintRows = {}
	end

	local size = math_Clamp(tab_size_cvar:GetInt(), 1, 16)

	if self.LastTabSize and (self.LastTabSize ~= size or self.LastFont ~= self.CurrentFont) then
		self.PreferredColumn = nil
		self:ScrollCaret()
	end

	self.LastTabSize, self.LastFont = size, self.CurrentFont

	if self.MouseDown then
		self.Caret = self:CursorToCaret()
	end

	local background_color = self:GetSyntaxColor("background")

	surface_SetDrawColor(background_color.r - 28,background_color.g - 28,background_color.b - 28)
	surface_DrawRect(0, 0, self.LineNumberWidth + 4, self:GetTall())

	surface_SetDrawColor(background_color)
	surface_DrawRect(self.LineNumberWidth + 5, 0, self:GetWide() - (self.LineNumberWidth + 5), self:GetTall())

	local start, stop

	if self:HasSelection() then
		start, stop = self:MakeSelection({ self.Start, self.Caret })
	end

	for i = self.Scroll[1], math_min(#self.Rows, self.Scroll[1] + self.Size[1] + 1) do
		self:PaintLine(i, start, stop, size)
	end

	self:PaintTextOverlay()

	if wire_expression2_editor_display_caret_pos:GetBool() then
		local status = self.Status
		local line = self:GetLineLayout(self.Caret[1])

		if not status or status.line ~= line or status.row ~= self.Caret[1] or status.byte ~= self.Caret[2] or status.anchor ~= self.Start[1] or status.from ~= self.Start[2] then
			self.DocumentLength = self.DocumentLength or new_layout(self:GetValue()).length
			local col = math_floor(line:Column(self.Caret[2]) + 0.5) + 1
			local str = "Length: " .. self.DocumentLength .. " Lines: " .. #self.Rows .. " Ln: " .. self.Caret[1] .. " Col: " .. col

			if start then
				str = str .. " Sel: " .. new_layout(self:GetSelection()).length
			end

			surface_SetFont("Default")
			local w, h = surface_GetTextSize(str)
			status = { line = line, row = self.Caret[1], byte = self.Caret[2], anchor = self.Start[1], from = self.Start[2], str = str, w = w, h = h }
			self.Status = status
		end

		local w, h = self:GetSize()
		draw_WordBox(4, w - status.w - (self.ScrollBar:IsVisible() and 16 or 0) - 10, h - status.h - 10, status.str, "Default", Color(0, 0, 0, 100), color_white)
	end

	self:DoAction("Paint")

	return true
end

-- Moves the caret to a new position. Optionally also collapses the selection
-- into a single caret. If maintain_selection is nil, then the selection will
-- be maintained only if Shift is pressed.
function EDITOR:SetCaret(caret, maintain_selection)
	self.PreferredColumn = nil
	self.Caret = self:SnapPosition(caret)

	if maintain_selection == nil then
		maintain_selection = input.IsKeyDown(KEY_LSHIFT) or input.IsKeyDown(KEY_RSHIFT)
	end

	if not maintain_selection then
		self.Start = self:CopyPosition(self.Caret)
	end

	self:ScrollCaret()
end

function EDITOR:CopyPosition(caret)
	return { caret[1], caret[2] }
end

function EDITOR:SnapPosition(caret, forward)
	local row = math_Clamp(caret[1], 1, #self.Rows)
	local line = self:GetLineLayout(row)
	local index = line:Index(caret[2])

	if forward and line:Byte(index) < caret[2] then
		index = index + 1
	end

	return { row, line:Byte(index) }
end

function EDITOR:MovePosition(caret, offset)
	local row = math_Clamp(caret[1], 1, #self.Rows)
	local line = self:GetLineLayout(row)
	local index = line:Index(caret[2]) + offset

	while index > line.length + 1 and row < #self.Rows do
		index = index - line.length - 1
		row = row + 1
		line = self:GetLineLayout(row)
	end

	while index < 1 and row > 1 do
		row = row - 1
		line = self:GetLineLayout(row)
		index = index + line.length + 1
	end

	return { row, line:Byte(index) }
end

function EDITOR:MoveVertical(delta)
	local column = self.PreferredColumn or self:GetLineLayout(self.Caret[1]):Column(self.Caret[2])
	local row = math_Clamp(self.Caret[1] + delta, 1, #self.Rows)
	self:SetCaret({ row, self:GetLineLayout(row):AtColumn(column) })
	self.PreferredColumn = column
end

function EDITOR:HasSelection()
	return self.Caret[1] ~= self.Start[1] or self.Caret[2] ~= self.Start[2]
end

function EDITOR:Selection()
	return { { self.Caret[1], self.Caret[2] }, { self.Start[1], self.Start[2] } }
end

function EDITOR:MakeSelection(selection)
	local start, stop = selection[1], selection[2]

	if start[1] < stop[1] or (start[1] == stop[1] and start[2] < stop[2]) then
		return start, stop
	else
		return stop, start
	end
end

local function get_area(rows, start, stop)
	if start[1] == stop[1] then
		return string_sub(rows[start[1]], start[2], stop[2] - 1)
	end

	local parts = { string_sub(rows[start[1]], start[2]) }

	for i = start[1] + 1, stop[1] - 1 do
		parts[#parts + 1] = rows[i]
	end

	parts[#parts + 1] = string_sub(rows[stop[1]], 1, stop[2] - 1)

	return table_concat(parts, "\n")
end

function EDITOR:GetArea(selection)
	local start, stop = self:MakeSelection(selection)
	return get_area(self.Rows, self:SnapPosition(start), self:SnapPosition(stop))
end

function EDITOR:SetArea(selection, text, isundo, isredo, before, after)
	local start, stop = self:MakeSelection(selection)

	-- Undo must be able to remove a newly joined combining mark.
	if not isundo and not isredo then
		start = self:SnapPosition(start)
		stop = self:SnapPosition(stop)
	end

	local rows, cache = self.Rows, self.PaintRows
	local buffer = get_area(rows, start, stop)
	local parts = string_Explode("\r?\n", text or "", true)
	local first, last = start[1], stop[1]
	local old_first, old_last = rows[first], rows[last]
	local delta = #parts - 1 - (last - first)
	local suffix = string_sub(rows[last], stop[2])
	parts[1] = string_sub(rows[first], 1, start[2] - 1) .. parts[1]
	local finish = { first + #parts - 1, #parts[#parts] + 1 }
	parts[#parts] = parts[#parts] .. suffix

	if self.DocumentLength then
		local length = self.DocumentLength + delta

		for i = first, last do
			length = length - new_layout(rows[i]).length
		end

		for _, part in ipairs(parts) do
			length = length + new_layout(part).length
		end

		self.DocumentLength = length
	end

	-- Shift the suffix once, even for large pastes.
	if delta ~= 0 then
		local count = #rows
		local from, to, step = last + 1, count, 1

		if delta > 0 then
			from, to, step = count, last + 1, -1
		end

		for i = from, to, step do
			rows[i + delta] = rows[i]
			cache[i + delta] = cache[i]
			self.Layouts[i + delta] = self.Layouts[i]
		end

		for i = count + delta + 1, count do
			rows[i], cache[i], self.Layouts[i] = nil, nil, nil
		end
	end

	for i, part in ipairs(parts) do
		local row = first + i - 1
		rows[row], cache[row], self.Layouts[row] = part, nil, nil
	end

	local endpos = finish

	if rows[#rows] ~= "" then
		rows[#rows + 1] = ""
		endpos = { #rows, 1 }

		if self.DocumentLength then
			self.DocumentLength = self.DocumentLength + 1
		end
	end

	cache.through = math_min(cache.through or 0, first - 1)

	if self.CurrentMode.InvalidateSyntax then
		self.CurrentMode.InvalidateSyntax(self, old_first, old_last, buffer, parts, text or "")
	end

	self.Brackets = nil
	self.Status = nil
	self.SearchLayout = nil
	self.CurrentVarValue = nil
	self.DebugHover = nil
	self.HighlightWord = nil
	self.PreferredColumn = nil
	self.ScrollBar:SetUp(self.Size[1], #rows - 1)

	local history = isundo and self.Redo or self.Undo

	if not isundo and not isredo then
		self.Redo = {}
		after = self:CopyPosition(self.Caret)
		before = self:SnapPosition(finish, true)
	end

	history[#history + 1] = { { start, endpos }, buffer, after, before }
	self:OnTextChanged()

	return before
end

function EDITOR:GetSelection()
	return self:GetArea(self:Selection())
end

function EDITOR:SetSelection(text)
	self:SetCaret(self:SetArea(self:Selection(), text), false)
end

function EDITOR:OnTextChanged()
end

function EDITOR:_OnLoseFocus()
	if self.TabFocus then
		self:RequestFocus()
		self.TabFocus = nil
	end
end

local function indentation(column, size)
	if insert_spaces:GetBool() then
		return string_rep(" ", size - math_floor(column + 0.5) % size)
	end

	return "\t"
end

local function unindent(line)
	local prefix = string_match(line.text, "^[ \t]*")
	local column = line:Column(#prefix + 1)

	if string_sub(prefix, -1) == "\t" then
		return string_sub(prefix, 1, -2) .. string_sub(line.text, #prefix + 1)
	end

	local target = math_max(0, math_floor((column - 1) / line.tab_size) * line.tab_size)
	local byte = line:AtColumn(target)
	return string_sub(prefix, 1, byte - 1) .. string_sub(line.text, #prefix + 1)
end

function EDITOR:_OnTextChanged()
	local ctrlv = false
	local text = self.TextEntry:GetText()
	self.TextEntry:SetText("")

	if (input.IsKeyDown(KEY_LCONTROL) or input.IsKeyDown(KEY_RCONTROL)) and not (input.IsKeyDown(KEY_LALT) or input.IsKeyDown(KEY_RALT)) then
		-- ctrl+[shift+]key
		if input.IsKeyDown(KEY_V) then
			-- ctrl+[shift+]V
			ctrlv = true
		else
			-- ctrl+[shift+]key with key ~= V
			return
		end
	end

	if text == "" then
		return
	end

	if not ctrlv then
		if text == "\n" or text == "\r\n" or text == "`" or (text == "\t" and input.IsKeyDown(KEY_TAB)) then
			return
		end

		if text == "}" and not self:HasSelection() and GetConVar("wire_expression2_autoindent"):GetBool() then
			local line = self:GetLineLayout(self.Caret[1])

			if self.Caret[2] == #line.text + 1 and not string_find(line.text, "%S") then
				self.Start[2] = 1
				text = unindent(line) .. text
			end
		end
	end

	self:SetSelection(text)
	self:AC_Check()
end

function EDITOR:OnMouseWheeled(delta)
	if self.AC_Panel and self.AC_Panel:IsVisible() then
		local mode = wire_expression2_autocomplete_controlstyle:GetInt()

		if mode == AC_STYLE_SCROLLER or mode == AC_STYLE_SCROLLER_ENTER then
			self.AC_Panel.Selected = self.AC_Panel.Selected - delta

			if self.AC_Panel.Selected > #self.AC_Suggestions then
				self.AC_Panel.Selected = 1
			end

			if self.AC_Panel.Selected < 1 then
				self.AC_Panel.Selected = #self.AC_Suggestions
			end

			self:AC_FillInfoList( self.AC_Suggestions[self.AC_Panel.Selected] )
			self.AC_Panel:RequestFocus()
			return
		else
			self:AC_SetVisible(false)
		end
	end

	self.Scroll[1] = self.Scroll[1] - 4 * delta

	if self.Scroll[1] < 1 then
		self.Scroll[1] = 1
	end

	if self.Scroll[1] > #self.Rows then
		self.Scroll[1] = #self.Rows
	end

	self.ScrollBar:SetScroll(self.Scroll[1] - 1)
end

function EDITOR:OnShortcut()
end

function EDITOR:ScrollCaret()
	if self.Caret[1] - self.Scroll[1] < 2 then
		self.Scroll[1] = self.Caret[1] - 2

		if self.Scroll[1] < 1 then
			self.Scroll[1] = 1
		end
	end

	if self.Caret[1] - self.Scroll[1] > self.Size[1] - 2 then
		self.Scroll[1] = self.Caret[1] - self.Size[1] + 2

		if self.Scroll[1] < 1 then
			self.Scroll[1] = 1
		end
	end

	local column = self:GetLineLayout(self.Caret[1]):Column(self.Caret[2])
	local margin = math_min(4, math_floor(self.Size[2] / 2))
	local left = self.Scroll[2] - 1

	if column < left + margin then
		left = math_floor(column) - margin
	elseif column > left + self.Size[2] - margin then
		left = math_ceil(column) - self.Size[2] + margin
	end

	self.Scroll[2] = math_max(1, left + 1)

	self.ScrollBar:SetScroll(self.Scroll[1] - 1)
end

-- Initialize find settings
local wire_expression2_editor_find_use_patterns = CreateClientConVar( "wire_expression2_editor_find_use_patterns", "0", true, false )
local wire_expression2_editor_find_ignore_case = CreateClientConVar( "wire_expression2_editor_find_ignore_case", "0", true, false )
local wire_expression2_editor_find_whole_word_only = CreateClientConVar( "wire_expression2_editor_find_whole_word_only", "0", true, false )
local wire_expression2_editor_find_wrap_around = CreateClientConVar( "wire_expression2_editor_find_wrap_around", "0", true, false )
local wire_expression2_editor_find_dir = CreateClientConVar( "wire_expression2_editor_find_dir", "1", true, false )

local function search_layout(self)
	if not self.SearchLayout then
		self.SearchLayout = new_layout(self:GetValue())
	end

	return self.SearchLayout
end

local function matches(layout, query, words_only, from, limit)
	local pattern = not words_only and wire_expression2_editor_find_use_patterns:GetBool()
	local whole = words_only or wire_expression2_editor_find_whole_word_only:GetBool()
	local source, offsets = layout.text
	local pos = from and math_max(1, from - #query + 1) or 1

	if not words_only and wire_expression2_editor_find_ignore_case:GetBool() then
		if not layout.folded then
			layout.folded, layout.offsets = fold_case(source, true)
		end

		source, offsets = layout.folded, layout.offsets
		query = fold_case(query)
	end

	return function()
		while pos <= #source and query ~= "" do
			local first, last

			if pattern then
				local ok
				ok, first, last = pcall(string_find, source, query, pos)

				if not ok then
					return
				end
			else
				first, last = string_find(source, query, pos, true)
			end

			if not first or (limit and first >= limit) then
				return
			end

			pos = first + 1
			local start, stop = first, last + 1

			if offsets then
				start, stop = offsets[first], offsets[last + 1]
			end

			if start and stop and start < stop then
				local a, b = layout:Index(start), layout:Index(stop)
				local boundary = layout:Byte(a) == start and layout:Byte(b) == stop

				if boundary and (not whole or (layout:Class(a - 1) ~= "word" and layout:Class(b) ~= "word")) then
					pos = last + 1
					return start, stop
				end
			end
		end
	end
end

local function byte_offset(rows, caret)
	local pos = caret[2]

	for i = 1, caret[1] - 1 do
		pos = pos + #rows[i] + 1
	end

	return pos
end

local function byte_position(rows, pos)
	for i, row in ipairs(rows) do
		if pos <= #row + 1 then
			return { i, pos }
		end

		pos = pos - #row - 1
	end

	return { #rows, #rows[#rows] + 1 }
end

function EDITOR:Find(str)
	local down = wire_expression2_editor_find_dir:GetBool()
	local wrap = wire_expression2_editor_find_wrap_around:GetBool()
	local start, stop = self:MakeSelection(self:Selection())
	local from = byte_offset(self.Rows, down and stop or start)
	local a, b

	for first, last in matches(search_layout(self), str) do
		if down then
			if first >= from then
				a, b = first, last
				break
			elseif wrap and not a then
				a, b = first, last
			end
		elseif last <= from then
			a, b = first, last
		elseif (a and b <= from) or not wrap then
			break
		else
			a, b = first, last
		end
	end

	if not a then
		return false
	end

	self.Start = byte_position(self.Rows, a)
	self:SetCaret(byte_position(self.Rows, b), true)

	return true
end

local function replacement(text, str, value)
	if not wire_expression2_editor_find_use_patterns:GetBool() or not string_find(value, "%", 1, true) then
		return value
	end

	local ok, result, count = pcall(string_gsub, text, str, value, 1)

	if ok and count == 0 and wire_expression2_editor_find_ignore_case:GetBool() then
		ok, result, count = pcall(string_gsub, fold_case(text), fold_case(str), value, 1)
	end

	if ok and count == 1 and utf8.len(result) then
		return result
	end

	return text
end

function EDITOR:Replace(str, replacewith)
	if self:HasSelection() then
		local start, stop = self:MakeSelection(self:Selection())
		local from, to = byte_offset(self.Rows, start), byte_offset(self.Rows, stop)

		for first, last in matches(search_layout(self), str) do
			if first == from and last == to then
				self:SetSelection(replacement(self:GetSelection(), str, replacewith))
				break
			elseif first >= from then
				break
			end
		end
	end

	return self:Find(str)
end

function EDITOR:ReplaceAll(str, replacewith)
	local layout = search_layout(self)
	local text = layout.text
	local parts, pos = {}, 1

	for start, stop in matches(layout, str) do
		parts[#parts + 1] = string_sub(text, pos, start - 1)
		parts[#parts + 1] = replacement(string_sub(text, start, stop - 1), str, replacewith)
		pos = stop
	end

	if pos > 1 then
		parts[#parts + 1] = string_sub(text, pos)
		self:SelectAll()
		self:SetSelection(table_concat(parts))
	end
end

function EDITOR:CountFinds(str)
	local count = 0

	for _ in matches(search_layout(self), str) do
		count = count + 1
	end

	return count
end

function EDITOR:FindAllWords(str, text, line, from, limit)
	local found = {}
	line = line or (text and new_layout(text)) or search_layout(self)

	for first, last in matches(line, str, true, from, limit) do
		found[#found + 1] = { first, last }
	end

	return found
end

function EDITOR:CreateFindWindow()
	self.FindWindow = vgui.Create( "DFrame", self )

	local pnl = self.FindWindow
	pnl:SetSize( 322, 201 )
	pnl:ShowCloseButton( true )
	pnl:SetDeleteOnClose( false ) -- No need to create a new window every time
	pnl:MakePopup() -- Make it separate from the editor itself
	pnl:SetVisible( false ) -- but hide it for now
	pnl:SetTitle( "Find" )
	pnl:SetScreenLock( true )
	do
		local old = pnl.Close

		function pnl.Close()
			self.ForceDrawCursor = false
			old( pnl )
		end
	end

	-- Center it above the editor
	local x,y = self:GetParent():GetPos()
	local w,h = self:GetSize()
	pnl:SetPos( x+w/2-150, y+h/2-100 )

	pnl.TabHolder = vgui.Create( "DPropertySheet", pnl )
	pnl.TabHolder:StretchToParent( 1, 23, 1, 1 )

	-- Options
	local common_panel = vgui.Create( "DPanel", pnl )
	common_panel:SetSize( 225, 60 )
	common_panel:SetPos( 10, 130 )

	common_panel.Paint = function()
		local w,h = common_panel:GetSize()
		draw_RoundedBox( 4, 0, 0, w, h, Color(0,0,0,150) )
	end

	local use_patterns = vgui.Create( "DCheckBoxLabel", common_panel )
	use_patterns:SetText( "Use Patterns" )
	use_patterns:SetTooltip( "Use/Don't use Lua patterns in the find." )
	use_patterns:SizeToContents()
	use_patterns:SetConVar( "wire_expression2_editor_find_use_patterns" )
	use_patterns:SetPos( 4, 4 )
	do
		local old = use_patterns.Button.SetValue

		use_patterns.Button.SetValue = function( pnl, b )
			if wire_expression2_editor_find_whole_word_only:GetBool() then
				return
			end

			old( pnl, b )
		end
	end

	local case_sens = vgui.Create( "DCheckBoxLabel", common_panel )
	case_sens:SetText( "Ignore Case" )
	case_sens:SetTooltip( "Ignore/Don't ignore case in the find." )
	case_sens:SizeToContents()
	case_sens:SetConVar( "wire_expression2_editor_find_ignore_case" )
	case_sens:SetPos( 4, 24 )

	local whole_word = vgui.Create( "DCheckBoxLabel", common_panel )
	whole_word:SetText( "Match Whole Word" )
	whole_word:SetTooltip( "Match/Don't match the entire word in the find." )
	whole_word:SizeToContents()
	whole_word:SetConVar( "wire_expression2_editor_find_whole_word_only" )
	whole_word:SetPos( 4, 44 )
	do
		local old = whole_word.Button.Toggle

		whole_word.Button.Toggle = function( pnl )
			old( pnl )

			if pnl:GetValue() then
				use_patterns:SetValue( false )
			end
		end
	end

	local wrap_around = vgui.Create( "DCheckBoxLabel", common_panel )
	wrap_around:SetText( "Wrap Around" )
	wrap_around:SetTooltip( "Start/Don't start from the top after reaching the bottom, or the bottom after reaching the top." )
	wrap_around:SizeToContents()
	wrap_around:SetConVar( "wire_expression2_editor_find_wrap_around" )
	wrap_around:SetPos( 130, 4 )

	local dir_down = vgui.Create( "DCheckBoxLabel", common_panel )
	local dir_up = vgui.Create( "DCheckBoxLabel", common_panel )

	dir_up:SetText( "Up" )
	dir_up:SizeToContents()
	dir_up:SetPos( 130, 24 )
	dir_up:SetValue( not wire_expression2_editor_find_dir:GetBool() )
	dir_down:SetText( "Down" )
	dir_down:SizeToContents()
	dir_down:SetPos( 130, 44 )
	dir_down:SetValue( wire_expression2_editor_find_dir:GetBool() )

	function dir_up.Button:Toggle()
		dir_up:SetValue(true)
		dir_down:SetValue(false)
		RunConsoleCommand( "wire_expression2_editor_find_dir", "0" )
	end

	function dir_down.Button:Toggle()
		dir_down:SetValue(true)
		dir_up:SetValue(false)
		RunConsoleCommand( "wire_expression2_editor_find_dir", "1" )
	end

	do
		-- Find tab
		local findtab = vgui.Create( "DPanel" )

		-- Label
		local find_label = vgui.Create( "DLabel", findtab )
		find_label:SetText( "Find:" )
		find_label:SetPos( 4, 4 )
		find_label:SetTextColor( Color(0,0,0,255) )

		-- Text entry
		local find_entry = vgui.Create( "DTextEntry", findtab )
		find_entry:SetAllowNonAsciiCharacters(true)
		find_entry:SetPos(30,4)
		find_entry:SetSize(200,20)
		find_entry:RequestFocus()

		find_entry.OnEnter = function( pnl )
			self:Find( pnl:GetValue() )
			pnl:RequestFocus()
		end

		-- Find next button
		local find_next = vgui.Create( "DButton", findtab )
		find_next:SetText("Find Next")
		find_next:SetTooltip( "Find the next match and highlight it." )
		find_next:SetPos(233,4)
		find_next:SetSize(70,20)

		find_next.DoClick = function(pnl)
			self:Find( find_entry:GetValue() )
		end

		-- Find button
		local find_button = vgui.Create( "DButton", findtab )
		find_button:SetText("Find")
		find_button:SetTooltip( "Find the next match, highlight it, and close the Find window." )
		find_button:SetPos(233,29)
		find_button:SetSize(70,20)

		find_button.DoClick = function(pnl)
			self.FindWindow:Close()
			self:Find( find_entry:GetValue() )
		end

		-- Count button
		local count_button = vgui.Create( "DButton", findtab )
		count_button:SetText( "Count" )
		count_button:SetPos( 233, 95 )
		count_button:SetSize( 70, 20 )
		count_button:SetTooltip( "Count the number of matches in the file." )

		count_button.DoClick = function(pnl)
			Derma_Message( self:CountFinds( find_entry:GetValue() ) .. " matches found.", "", "Ok" )
		end

		-- Cancel button
		local cancel_button = vgui.Create( "DButton", findtab )
		cancel_button:SetText("Cancel")
		cancel_button:SetPos(233,120)
		cancel_button:SetSize(70,20)

		cancel_button.DoClick = function(pnl)
			self.FindWindow:Close()
		end

		pnl.FindTab = pnl.TabHolder:AddSheet( "Find", findtab, "icon16/page_white_find.png", false, false )
		pnl.FindTab.Entry = find_entry
	end

	do
		-- Replace tab
		local replacetab = vgui.Create( "DPanel" )

		-- Label
		local find_label = vgui.Create( "DLabel", replacetab )
		find_label:SetText( "Find:" )
		find_label:SetPos( 4, 4 )
		find_label:SetTextColor( Color(0,0,0,255) )

		-- Text entry
		local find_entry = vgui.Create( "DTextEntry", replacetab )
		local replace_entry
		find_entry:SetAllowNonAsciiCharacters(true)
		find_entry:SetPos(30,4)
		find_entry:SetSize(200,20)
		find_entry:RequestFocus()

		find_entry.OnEnter = function( pnl )
			self:Replace( pnl:GetValue(), replace_entry:GetValue() )
			replace_entry:RequestFocus()
		end

		-- Label
		local replace_label = vgui.Create( "DLabel", replacetab )
		replace_label:SetText( "Replace With:" )
		replace_label:SetPos( 4, 32 )
		replace_label:SizeToContents()
		replace_label:SetTextColor( Color(0,0,0,255) )

		-- Replace entry
		replace_entry = vgui.Create( "DTextEntry", replacetab )
		replace_entry:SetAllowNonAsciiCharacters(true)
		replace_entry:SetPos(75,29)
		replace_entry:SetSize(155,20)
		replace_entry:RequestFocus()

		replace_entry.OnEnter = function( pnl )
			self:Replace( find_entry:GetValue(), pnl:GetValue() )
			pnl:RequestFocus()
		end

		-- Find next button
		local find_next = vgui.Create( "DButton", replacetab )
		find_next:SetText("Find Next")
		find_next:SetTooltip( "Find the next match and highlight it." )
		find_next:SetPos(233,4)
		find_next:SetSize(70,20)

		find_next.DoClick = function(pnl)
			self:Find( find_entry:GetValue() )
		end

		-- Replace next button
		local replace_next = vgui.Create( "DButton", replacetab )
		replace_next:SetText("Replace")
		replace_next:SetTooltip( "Replace the current selection if it matches, else find the next match." )
		replace_next:SetPos(233,29)
		replace_next:SetSize(70,20)

		replace_next.DoClick = function(pnl)
			self:Replace( find_entry:GetValue(), replace_entry:GetValue() )
		end

		-- Replace all button
		local replace_all = vgui.Create( "DButton", replacetab )
		replace_all:SetText("Replace All")
		replace_all:SetTooltip( "Replace all occurences of the match in the entire file, and close the Find window." )
		replace_all:SetPos(233,54)
		replace_all:SetSize(70,20)

		replace_all.DoClick = function(pnl)
			self.FindWindow:Close()
			self:ReplaceAll( find_entry:GetValue(), replace_entry:GetValue() )
		end

		-- Count button
		local count_button = vgui.Create( "DButton", replacetab )
		count_button:SetText( "Count" )
		count_button:SetPos( 233, 95 )
		count_button:SetSize( 70, 20 )
		count_button:SetTooltip( "Count the number of matches in the file." )

		count_button.DoClick = function(pnl)
			Derma_Message( self:CountFinds( find_entry:GetValue() ) .. " matches found.", "", "Ok" )
		end

		-- Cancel button
		local cancel_button = vgui.Create( "DButton", replacetab )
		cancel_button:SetText("Cancel")
		cancel_button:SetPos(233,120)
		cancel_button:SetSize(70,20)

		cancel_button.DoClick = function(pnl)
			self.FindWindow:Close()
		end

		pnl.ReplaceTab = pnl.TabHolder:AddSheet( "Replace", replacetab, "icon16/page_white_wrench.png", false, false )
		pnl.ReplaceTab.Entry = find_entry
	end

	-- Go to line tab
	local gototab = vgui.Create( "DPanel" )

	-- Label
	local go_to_label = vgui.Create( "DLabel", gototab )
	go_to_label:SetText( "Go to Line:" )
	go_to_label:SetPos( 4, 4 )
	go_to_label:SetTextColor( Color(0,0,0,255) )

	-- Text entry
	local go_to_entry = vgui.Create( "DTextEntry", gototab )
	go_to_entry:SetPos(57,4)
	go_to_entry:SetSize(173,20)
	go_to_entry:SetNumeric( true )

	-- Goto Button
	local go_to_button = vgui.Create( "DButton", gototab )
	go_to_button:SetText("Go to Line")
	go_to_button:SetPos(233,4)
	go_to_button:SetSize(70,20)

	-- Action
	local function go_to_action(panel)
		local val = tonumber(go_to_entry:GetValue())

		if val then
			val = math_Clamp(val, 1, #self.Rows)
			self:SetCaret({val, #self.Rows[val] + 1}, false)
		end

		go_to_entry:SetText(tostring(val))
		self.FindWindow:Close()
	end

	go_to_entry.OnEnter = go_to_action
	go_to_button.DoClick = go_to_action

	pnl.GoToLineTab = pnl.TabHolder:AddSheet( "Go to Line", gototab, "icon16/page_white_go.png", false, false )
	pnl.GoToLineTab.Entry = go_to_entry

	-- Tab buttons
	do
		local old = pnl.FindTab.Tab.OnMousePressed

		pnl.FindTab.Tab.OnMousePressed = function( ... )
			pnl.FindTab.Entry:SetText( pnl.ReplaceTab.Entry:GetValue() or "" )
			local active = pnl.TabHolder:GetActiveTab()

			if active == pnl.GoToLineTab.Tab then
				pnl:SetHeight( 200 )
				pnl.TabHolder:StretchToParent( 1, 23, 1, 1 )
			end

			old( ... )
		end
	end

	do
		local old = pnl.ReplaceTab.Tab.OnMousePressed

		pnl.ReplaceTab.Tab.OnMousePressed = function( ... )
			pnl.ReplaceTab.Entry:SetText( pnl.FindTab.Entry:GetValue() or "" )
			local active = pnl.TabHolder:GetActiveTab()

			if active == pnl.GoToLineTab.Tab then
				pnl:SetHeight( 200 )
				pnl.TabHolder:StretchToParent( 1, 23, 1, 1 )
			end

			old( ... )
		end
	end

	do
		local old = pnl.GoToLineTab.Tab.OnMousePressed

		pnl.GoToLineTab.Tab.OnMousePressed = function( ... )
			pnl:SetHeight( 86 )
			pnl.TabHolder:StretchToParent( 1, 23, 1, 1 )
			pnl.GoToLineTab.Entry:SetText(self.Caret[1])
			old( ... )
		end
	end
end

function EDITOR:OpenFindWindow( mode )
	if not self.FindWindow then
		self:CreateFindWindow()
	end

	self.FindWindow:SetVisible( true )
	self.FindWindow:MakePopup() -- This will move it above the E2 editor if it is behind it.
	self.ForceDrawCursor = true

	local selection = self:GetSelection()
	if #selection > 100 then
		local layout = new_layout(selection)
		selection = string_sub(selection, 1, layout:Byte(101) - 1)
	end

	if mode == "find" then
		if selection and selection ~= "" then
			self.FindWindow.FindTab.Entry:SetText( selection )
		end

		self.FindWindow.TabHolder:SetActiveTab( self.FindWindow.FindTab.Tab )
		self.FindWindow.FindTab.Entry:RequestFocus()
		self.FindWindow:SetHeight( 201 )
		self.FindWindow.TabHolder:StretchToParent( 1, 23, 1, 1 )
	elseif mode == "find and replace" then
		if selection and selection ~= "" then
			self.FindWindow.ReplaceTab.Entry:SetText( selection )
		end

		self.FindWindow.TabHolder:SetActiveTab( self.FindWindow.ReplaceTab.Tab )
		self.FindWindow.ReplaceTab.Entry:RequestFocus()
		self.FindWindow:SetHeight( 201 )
		self.FindWindow.TabHolder:StretchToParent( 1, 23, 1, 1 )
	elseif mode == "go to line" then
		self.FindWindow.TabHolder:SetActiveTab( self.FindWindow.GoToLineTab.Tab )
		local caret_pos = self.Caret[1]
		self.FindWindow.GoToLineTab.Entry:SetText(caret_pos)
		self.FindWindow.GoToLineTab.Entry:RequestFocus()
		self.FindWindow.GoToLineTab.Entry:SelectAllText()
		self.FindWindow.GoToLineTab.Entry:SetCaretPos(#tostring(caret_pos))
		self.FindWindow:SetHeight( 83 )
		self.FindWindow.TabHolder:StretchToParent( 1, 23, 1, 1 )
	end
end

function EDITOR:CanUndo()
	return #self.Undo > 0
end

function EDITOR:DoUndo()
	if #self.Undo > 0 then
		local undo = self.Undo[#self.Undo]
		self.Undo[#self.Undo] = nil

		self:SetCaret(self:SetArea(undo[1], undo[2], true, false, undo[3], undo[4]), false)
	end
end

function EDITOR:CanRedo()
	return #self.Redo > 0
end

function EDITOR:DoRedo()
	if #self.Redo > 0 then
		local redo = self.Redo[#self.Redo]
		self.Redo[#self.Redo] = nil

		self:SetCaret(self:SetArea(redo[1], redo[2], false, true, redo[3], redo[4]), false)
	end
end

function EDITOR:SelectAll()
	self.PreferredColumn = nil
	self.Caret = { #self.Rows, #self.Rows[#self.Rows] + 1 }
	self.Start = {1, 1}
	self:ScrollCaret()
end

function EDITOR:ConvertIndentation(spaces)
	local size = math_Clamp(tab_size_cvar:GetInt(), 1, 16)
	local anchor = self:GetLineLayout(self.Start[1]):Column(self.Start[2])
	local column = self:GetLineLayout(self.Caret[1]):Column(self.Caret[2])
	local parts, changed = {}, false

	for i, row in ipairs(self.Rows) do
		local prefix = string_match(row, "^[ \t]*")
		local count = new_layout(prefix, size):Column(#prefix + 1)
		local indent

		if spaces then
			indent = string_rep(" ", count)
		else
			indent = string_rep("\t", math_floor(count / size)) .. string_rep(" ", count % size)
		end

		parts[i] = indent .. string_sub(row, #prefix + 1)
		changed = changed or indent ~= prefix
	end

	if changed then
		local last = #self.Rows
		self:SetArea({ { 1, 1 }, { last, #self.Rows[last] + 1 } }, table_concat(parts, "\n"))
		local caret = { self.Caret[1], self:GetLineLayout(self.Caret[1]):AtColumn(column) }
		local undo = self.Undo[#self.Undo]
		undo[4] = caret
		self.Start = { self.Start[1], self:GetLineLayout(self.Start[1]):AtColumn(anchor) }
		self:SetCaret(caret, true)
	end
end

function EDITOR:Indent(shift)
	local start, stop = self:MakeSelection(self:Selection())
	local first, last = start[1], stop[1]

	if last > first and stop[2] == 1 then
		last = last - 1
	end

	local parts = {}
	local anchor, caret = self:CopyPosition(self.Start), self:CopyPosition(self.Caret)

	for row = first, last do
		local line = self:GetLineLayout(row)
		local prefix = string_match(line.text, "^[ \t]*")
		local text

		if shift then
			text = unindent(line)
		else
			text = prefix .. indentation(line:Column(#prefix + 1), line.tab_size) .. string_sub(line.text, #prefix + 1)
		end

		local delta = #text - #line.text

		if row == anchor[1] then
			anchor[2] = math_max(1, anchor[2] + delta)
		end

		if row == caret[1] then
			caret[2] = math_max(1, caret[2] + delta)
		end

		parts[#parts + 1] = text
	end

	local selection = { { first, 1 }, { last, #self.Rows[last] + 1 } }
	local text = table_concat(parts, "\n")

	if text ~= self:GetArea(selection) then
		self:SetArea(selection, text)
		local undo = self.Undo[#self.Undo]
		undo[4] = caret
		self.Start = self:SnapPosition(anchor)
		self:SetCaret(caret, true)
	end
end

-- Comment the currently selected area
function EDITOR:BlockCommentSelection( removecomment )
	if not self:HasSelection() then
		return
	end

	local scroll = self:CopyPosition( self.Scroll )

	local new_selection = self:DoAction("BlockCommentSelection", removecomment)

	if not new_selection then
		return
	end

	self.Start, self.Caret = self:MakeSelection(new_selection)
	self.Start = self:SnapPosition(self.Start)
	self.Caret = self:SnapPosition(self.Caret)
	-- restore scroll position
	self.Scroll = scroll
	-- trigger scroll bar update (TODO: find a better way)
	self:ScrollCaret()
end

-- CommentSelection
-- Idea by Jeremydeath
-- Rewritten by Divran to use block comment
function EDITOR:CommentSelection( removecomment )
	if not self:HasSelection() then
		return
	end

	-- Remember scroll position
	local scroll = self:CopyPosition( self.Scroll )

	-- Normalize selection, so it spans whole lines
	local sel_start, sel_caret = self:MakeSelection( self:Selection() )
	sel_start[2] = 1

	if sel_caret[2] ~= 1 then
		sel_caret[1] = sel_caret[1] + 1
		sel_caret[2] = 1
	end

	-- Remember selection
	self.Caret = self:CopyPosition( sel_caret )
	self.Start = self:CopyPosition( sel_start )
	-- (temporarily) adjust selection, so there is no empty line at its end.
	if self.Caret[2] == 1 then
		self.Caret = self:MovePosition(self.Caret, -1)
	end

	local new_selection = self:DoAction("CommentSelection", removecomment)

	if not new_selection then
		return
	end

	self.Start, self.Caret = self:MakeSelection(new_selection)
	self.Start = self:SnapPosition(self.Start)
	self.Caret = self:SnapPosition(self.Caret)

	-- restore scroll position
	self.Scroll = scroll
	-- trigger scroll bar update (TODO: find a better way)
	self:ScrollCaret()
end

function EDITOR:ContextHelp()
	local word = self:GetSelection()

	if word == "" then
		local _, current = self:getWordStart(self.Caret, true)
		word = current
	end

	if not word then
		surface_PlaySound("buttons/button19.wav")
		return
	end

	self:DoAction("ShowContextHelp", word)
end

function EDITOR:Copy()
	if not self:HasSelection() then
		return
	end

	clipboard = string_gsub(self:GetSelection(), "\n", "\r\n")
	return SetClipboardText(clipboard)
end

function EDITOR:Cut()
	self:Copy()
	return self:SetSelection("")
end

-- TODO these two functions have no place in here
function EDITOR:PreviousTab()
	local parent = self:GetParent()

	local current_tab = parent:GetActiveTabIndex() - 1

	if current_tab < 1 then
		current_tab = current_tab + parent:GetNumTabs()
	end

	parent:SetActiveTabIndex(current_tab)
end

function EDITOR:NextTab()
	local parent = self:GetParent()

	local current_tab = parent:GetActiveTabIndex() + 1
	local num_tabs = parent:GetNumTabs()

	if current_tab > num_tabs then
		current_tab = current_tab - num_tabs
	end

	parent:SetActiveTabIndex(current_tab)
end

function EDITOR:DuplicateLine()
	local anchor, caret = self.Start, self.Caret
	local text = self:GetSelection()

	if text ~= "" then
		self:SetSelection(string_rep(text, 2))
	else
		local row = caret[1]
		local pos = { row, #self.Rows[row] + 1 }
		self:SetArea({ pos, pos }, "\n" .. self.Rows[row])
	end

	self.Start = self:SnapPosition(anchor)
	self:SetCaret(caret, true)
end

function EDITOR:DeleteCharacter(backward, control)
	if self:HasSelection() then
		self:SetSelection()
		return
	end

	local caret = self.Caret
	local other

	if control then
		other = backward and self:wordLeft(caret) or self:wordRight(caret)
	else
		local line = self:GetLineLayout(caret[1])
		local column = line:Column(caret[2])
		local prefix = string_match(line.text, "^[ \t]*")
		local step = backward and -1 or 1

		if caret[2] <= #prefix + 1 and string_byte(line.text, backward and caret[2] - 1 or caret[2]) == 32 then
			local size = line.tab_size
			local target = backward and math_floor((column - 1) / size) * size or (math_floor(column / size) + 1) * size
			local byte = line:AtColumn(target)
			local span = string_sub(prefix, math_min(byte, caret[2]), math_max(byte, caret[2]) - 1)

			if byte ~= caret[2] and byte <= #prefix + 1 and line:Column(byte) == target and not string_find(span, "\t", 1, true) then
				other = { caret[1], byte }
			end
		end

		other = other or self:MovePosition(caret, step)
	end

	if other[1] ~= caret[1] or other[2] ~= caret[2] then
		self:SetCaret(self:SetArea({ caret, other }), false)
	end
end

function EDITOR:_OnKeyCodeTyped(code)
	local handled = true
	self.Blink = RealTime()

	local alt = input.IsKeyDown(KEY_LALT) or input.IsKeyDown(KEY_RALT)

	if alt then
		return
	end

	local shift = input.IsKeyDown(KEY_LSHIFT) or input.IsKeyDown(KEY_RSHIFT)
	local control = input.IsKeyDown(KEY_LCONTROL) or input.IsKeyDown(KEY_RCONTROL)

	-- allow ctrl-ins and shift-del (shift-ins, like ctrl-v, is handled by vgui)
	if not shift and control and code == KEY_INSERT then
		shift,control,code = true,false,KEY_C
	elseif shift and not control and code == KEY_DELETE then
		shift,control,code = false,true,KEY_X
	end

	if control then
		if code == KEY_A then
			self:SelectAll()
		elseif code == KEY_Z then
			self:DoUndo()
		elseif code == KEY_Y then
			self:DoRedo()
		elseif code == KEY_X then
			self:Cut()
		elseif code == KEY_C then
			self:Copy()
		elseif code == KEY_F then
			self:OpenFindWindow( "find" )
		elseif code == KEY_H then
			self:OpenFindWindow( "find and replace" )
		elseif code == KEY_G then
			self:OpenFindWindow( "go to line" )
		elseif code == KEY_K then
			self:CommentSelection(shift)
		elseif code == KEY_L then
			if self.Rows[self.Caret[1]] ~= "" then
				self.Start = { self.Start[1], 1 }
				self.Caret = { self.Start[1] + 1, 1 }

				if not shift then
					self:Copy()
				end

				self:SetSelection("")
			end
		elseif code == KEY_Q then
			self:GetParent():Close()
		elseif code == KEY_T then
			self:GetParent():NewTab()
		elseif code == KEY_W then
			self:GetParent():CloseTab()
		elseif code == KEY_PAGEUP then
			self:PreviousTab()
		elseif code == KEY_PAGEDOWN then
			self:NextTab()
		elseif code == KEY_UP then
			self.Scroll[1] = self.Scroll[1] - 1

			if self.Scroll[1] < 1 then
				self.Scroll[1] = 1
			end
		elseif code == KEY_DOWN then
			self.Scroll[1] = self.Scroll[1] + 1
		elseif code == KEY_LEFT then
			self:SetCaret(self:wordLeft(self.Caret))
		elseif code == KEY_RIGHT then
			self:SetCaret(self:wordRight(self.Caret))
		elseif code == KEY_HOME then
			self:SetCaret({ 1, 1 })
		elseif code == KEY_END then
			self:SetCaret({ #self.Rows, 1 })
		elseif code == KEY_D then
			self:DuplicateLine()
		elseif code == KEY_BACKSPACE or code == KEY_DELETE then
			self:DeleteCharacter(code == KEY_BACKSPACE, true)
		else
			handled = false
		end
	else

		if code == KEY_ENTER then
			local mode = wire_expression2_autocomplete_controlstyle:GetInt()

			if mode == AC_STYLE_ECLIPSE and self.AC_HasSuggestions and self.AC_Suggestions[1] and self.AC_Panel and self.AC_Panel:IsVisible() then
				if self:AC_Use( self.AC_Suggestions[1] ) then
					return
				end
			end

			local start = self:MakeSelection(self:Selection())
			local line = self:GetLineLayout(start[1])
			local row = string_sub(line.text, 1, start[2] - 1)
			local prefix = string_match(row, "^[ \t]*")

			if GetConVar("wire_expression2_autoindent"):GetBool() then
				local code_text = string_gsub(row, "%b\"\"", "")
				local _, opens = string_gsub(code_text, "{", "")
				local _, closes = string_gsub(code_text, "}", "")

				if opens > closes then
					prefix = prefix .. indentation(line:Column(#prefix + 1), line.tab_size)
				end
			end

			self:SetSelection("\n" .. prefix)
		elseif code == KEY_UP then
			if self.AC_Panel and self.AC_Panel:IsVisible() then
				local mode = wire_expression2_autocomplete_controlstyle:GetInt()

				if mode == AC_STYLE_VISUALCSHARP or mode == AC_STYLE_ATOM then
					self.AC_Panel:RequestFocus()
					return
				end
			end

			self:MoveVertical(-1)
		elseif code == KEY_DOWN then
			if self.AC_Panel and self.AC_Panel:IsVisible() then
				local mode = wire_expression2_autocomplete_controlstyle:GetInt()

				if mode == AC_STYLE_VISUALCSHARP or mode == AC_STYLE_ATOM then
					self.AC_Panel:RequestFocus()
					return
				end
			end

			self:MoveVertical(1)
		elseif code == KEY_LEFT or code == KEY_RIGHT then
			if self:HasSelection() and not shift then
				local start, stop = self:MakeSelection(self:Selection())
				self:SetCaret(code == KEY_LEFT and start or stop, false)
			else
				self:SetCaret(self:MovePosition(self.Caret, code == KEY_LEFT and -1 or 1))
			end
		elseif code == KEY_PAGEUP or code == KEY_PAGEDOWN then
			local delta = math_ceil(self.Size[1] / 2) * (code == KEY_PAGEUP and -1 or 1)
			self.Scroll[1] = self.Scroll[1] + delta
			self:MoveVertical(delta)
		elseif code == KEY_HOME then
			local row = self.Rows[self.Caret[1]]
			local first_char = string_find(row, "%S") or #row + 1

			if self.Caret[2] == first_char then
				self.Caret[2] = 1
			else
				self.Caret[2] = first_char
			end

			self:SetCaret(self.Caret)
		elseif code == KEY_END then
			local length = #self.Rows[self.Caret[1]]
			self.Caret[2] = length + 1
			self:SetCaret(self.Caret)
		elseif code == KEY_BACKSPACE or code == KEY_DELETE then
			self:DeleteCharacter(code == KEY_BACKSPACE, false)
		elseif code == KEY_F1 then
			self:ContextHelp()
		else
			handled = false
		end
	end

	if code == KEY_TAB and self.AC_Panel and self.AC_Panel:IsVisible() then
		local mode = wire_expression2_autocomplete_controlstyle:GetInt()

		if mode == AC_STYLE_DEFAULT or mode == AC_STYLE_ECLIPSE or mode == AC_STYLE_ATOM then
			self.AC_Panel:RequestFocus()

			if (mode == AC_STYLE_ECLIPSE or mode == AC_STYLE_ATOM) and self.AC_Panel.Selected == 0 then
				self.AC_Panel.Selected = 1
			end

			return
		end

		handled = true
	end

	if code == KEY_TAB or (control and (code == KEY_I or code == KEY_O)) then
		if code == KEY_O or (code == KEY_TAB and control) then
			shift = not shift
		end

		if self:HasSelection() or shift or code ~= KEY_TAB then
			self:Indent(shift)
		else
			local line = self:GetLineLayout(self.Caret[1])
			self:SetSelection(indentation(line:Column(self.Caret[2]), line.tab_size))
		end

		-- signal that we want our focus back after (since TAB normally switches focus)
		if code == KEY_TAB then
			self.TabFocus = true
		end

		handled = true
	end

	if control and not handled then
		handled = self:OnShortcut(code)
	end

	self:AC_Check()

	return handled
end

---------------------------------------------------------------------------------------------------------
-- Auto Completion
-- By Divran
---------------------------------------------------------------------------------------------------------

local AC_COLOR_CONSTANT = Color(204, 137, 204)
local AC_COLOR_CONSTANT_SELECTED = Color(168, 113, 168, 192)

local AC_COLOR_FUNCTION = Color(65, 105, 255)
local AC_COLOR_FUNCTION_SELECTED = Color(49, 80, 169, 192)

local AC_COLOR_VARIABLE = Color(137, 204, 137)
local AC_COLOR_VARIABLE_SELECTED = Color(113, 168, 113, 192)

local AC_COLOR_EVENT = Color(64, 168, 100)
local AC_COLOR_EVENT_SELECTED = Color(43, 112, 67, 192)

local AC_COLOR_KEYWORD = Color(137, 204, 204)
local AC_COLOR_KEYWORD_SELECTED = Color(113, 168, 168, 192)

local AC_COLOR_TYPE = Color(179, 120, 71)
local AC_COLOR_TYPE_SELECTED = Color(153, 103, 61, 192)

local AC_COLOR_USERFUNCTION = Color(75, 89, 75)
local AC_COLOR_USERFUNCTION_SELECTED = Color(64, 77, 64, 192)

function EDITOR:IsVarLine()
	local line = self.Rows[self.Caret[1]]
	local word = string.match(line, "^@(%w+)")
	return (word == "inputs" or word == "outputs" or word == "persist")
end

function EDITOR:IsDirectiveLine()
	local line = self.Rows[self.Caret[1]]
	return string.match(line, "^@") ~= nil
end

function EDITOR:WordRange(caret)
	local line = self:GetLineLayout(caret[1])
	local i = line:Index(caret[2])

	if line:Class(i) ~= "word" and line:Class(i - 1) == "word" then
		i = i - 1
	end

	local first, last = i, i

	if line:Class(i) == "word" then
		while line:Class(first - 1) == "word" do
			first = first - 1
		end

		while line:Class(last) == "word" do
			last = last + 1
		end
	elseif i <= line.length then
		last = i + 1
	end

	local start, stop = line:Byte(first), line:Byte(last)
	local word = line:Class(i) == "word" and string_sub(line.text, start, stop - 1) or nil

	return { caret[1], start }, { caret[1], stop }, word
end

function EDITOR:getWordStart(caret, getword)
	local start, _, word = self:WordRange(caret)
	return start, getword and word or nil
end

function EDITOR:getWordEnd(caret, getword)
	local _, stop, word = self:WordRange(caret)
	return stop, getword and word or nil
end

local function previous_symbol(self, start)
	if start[2] == 1 then
		return ""
	end

	return self:GetArea({ self:MovePosition(start, -1), start })
end

function EDITOR:AC_GetCurrentWord()
	local start, word = self:getWordStart(self.Caret, true)
	return word, previous_symbol(self, start)
end

function EDITOR:AC_GetPreviousWord()
	local row, col = self.Caret[1], self.Caret[2]
	local start, _, word = string_find(string_sub(self.Rows[row], 1, col - 1), "([%w_]+)[^%w_]+[%w_]*$")
	return word or "", previous_symbol(self, { row, start or 1 })
end

-- Levenshtein distance for non-prefix suggestions.
local function edit_distance(word, name)
	if string_sub(name, 1, #word) == word then
		return #name - #word
	end

	local row = {}

	for j = 0, #name do
		row[j] = j
	end

	for i = 1, #word do
		local previous = row[0]
		row[0] = i
		local byte = string_byte(word, i)

		for j = 1, #name do
			local cost = byte == string_byte(name, j) and 0 or 1
			previous, row[j] = row[j], math_min(row[j] + 1, row[j - 1] + 1, previous + cost)
		end
	end

	return row[#name]
end

-----------------------------------------------------------
-- NewAutoCompletion
-- Sets the autocompletion table
-----------------------------------------------------------

function EDITOR:AC_NewAutoCompletion(providers)
	self.AC_AutoCompletion = providers
end

local default_completions = {}

-----------------------------------------------------------
-- FindConstants
-- Adds all matching constants to the suggestions table
-----------------------------------------------------------

local function get_table_for_constant( str )
	return {
		nice_str = function( t ) return t.data[1] end,
		str = function( t ) return t.data[1] end,
		replacement = function( t ) return t.data[1] end,
		data = { str },

		selected_color = AC_COLOR_CONSTANT_SELECTED,
		color = AC_COLOR_CONSTANT
	}
end

local function find_constants( self, word )
	local len = #word
	local wordu = string.upper(word)
	local count = 0

	local suggestions = {}

	for name in pairs( wire_expression2_constants ) do
		if string.sub(name, 1, len) == wordu then
			count = count + 1
			suggestions[count] = get_table_for_constant( name )
		end
	end

	return suggestions
end

local function find_keywords(self, word)
	local suggestions, count = {}, 0

	for kw in pairs(self.CurrentMode.Keywords) do
		if string.sub(kw, 1, #word) == word then
			count = count + 1

			local function get() return kw end

			suggestions[count] = {
				nice_str = get, str = get, data = { kw },

				replacement = function(self, editor)
					return kw, #kw
				end,

				selected_color = AC_COLOR_KEYWORD_SELECTED,
				color = AC_COLOR_KEYWORD,

				description = function() return "The keyword " .. kw end
			}
		end
	end

	return suggestions
end

default_completions[1] = function(self)
	if self.ac_event or self.ac_directive_line or self.ac_function_type then
		return
	end

	local word, sym = self:AC_GetCurrentWord()

	if not word or word == "" then
		return
	end

	if sym == ":" then
		return
	end

	if string_find(word, "^%u") then
		return
	end

	return find_keywords(self, word)
end

default_completions[2] = function( self )
	if self.ac_event or self.ac_directive_line then
		return
	end

	local word = self:AC_GetCurrentWord()

	local line, char = self.Caret[1], self.Caret[2]
	local after = string.sub(self.Rows[line], char, char + 1) -- Slicing with two chars because you can for some reason trigger autocomplete with the caret before the first character.

	if word and word ~= "" and string.sub(word, 1, 1) == "_" and not string.find(after, ":", 1, true) then -- Don't show constant if it's _: (discard was used)
		return find_constants( self, word )
	end
end

--------------------
-- FindFunctions
-- Adds all matching functions to the suggestions table
--------------------

local function function_suggestion(name, signature, id, udf)
	return {
		nice_str = function(t) return t.data[2] end,
		str = function(t) return t.data[1] end,
		replacement = function(t, editor)
			local pos = editor:getWordEnd(editor.Caret)
			local has_bracket = string_sub(editor.Rows[pos[1]], pos[2], pos[2]) == "("
			local text = t:str()
			return text .. (has_bracket and "" or "()"), #text + 1
		end,
		others = function(t) return t.data[3] end,
		description = function(t)
			if udf then
				return "A userfunction\n"
			end

			return E2Helper.Descriptions[t.data[4]] or E2Helper.Descriptions[t.data[1]]
		end,
		data = { name, signature, nil, id },
		selected_color = udf and AC_COLOR_USERFUNCTION_SELECTED or AC_COLOR_FUNCTION_SELECTED,
		color = udf and AC_COLOR_USERFUNCTION or AC_COLOR_FUNCTION
	}
end

local function find_functions(self, has_colon, word)
	local prefix = string.lower(word)
	local overloads, suggestions = {}, {}

	local function add(id, udf)
		if string.lower(string_sub(id, 1, #prefix)) ~= prefix then
			return
		end

		local name, types = string_match(id, "(.+)(%b())")

		if not name then
			return
		end

		local receiver, args = string_match(types, "^%((%w*):(.*)%)$")

		if (receiver ~= nil) ~= has_colon then
			return
		end

		local signature

		if receiver then
			signature = string.upper(receiver) .. ":" .. name .. "(" .. string.upper(args) .. ")"
		else
			signature = name .. string.upper(types)
		end

		local entry = function_suggestion(name, signature, id, udf)
		local others = overloads[name]

		if others then
			others[#others + 1] = entry
		else
			overloads[name] = {}
			entry.data[3] = overloads[name]
			suggestions[#suggestions + 1] = entry
		end
	end

	for id in pairs(wire_expression2_funcs) do
		add(id)
	end

	for id in pairs(self.e2_functionsig_lookup) do
		add(id, true)
	end

	return suggestions
end

default_completions[3] = function( self )
	if self.ac_event or self.ac_directive_line or self.ac_function_type then
		return
	end

	local word, symbol = self:AC_GetCurrentWord()

	if word and word ~= "" and string_find(word, "^%l") then
		return find_functions(self, symbol == ":", word)
	end
end

-----------------------------------------------------------
-- SaveVariables
-- Saves all variables to a table
-----------------------------------------------------------

function EDITOR:AC_SaveVariables()
	local ok, directives, code = E2Lib.PreProcessor.Execute( self:GetValue() )

	if not ok or not directives then
		return
	end

	local ok, tokens = E2Lib.Tokenizer.Execute(code)

	if not ok then
		return
	end

	local variable_names, count = {}, 0
	local ident_variant = E2Lib.Tokenizer.Variant.Ident

	-- For now, scan tokens with the Tokenizer. Don't use the parser since it is quite costly (and hasn't been rewritten yet).
	for _, tok in ipairs(tokens) do
		if tok.variant == ident_variant then
			count = count + 1
			variable_names[count] = tok.value
		end
	end

	self.AC_Directives = directives
	self.AC_Variables = variable_names
end

-----------------------------------------------------------
-- FindVariables
-- Adds all matching variables to the suggestions table
-----------------------------------------------------------

local function get_table_for_variables( str )
	return {
		nice_str = function( t ) return t.data[1] end,
		str = function( t ) return t.data[1] end,
		replacement = function( t ) return t.data[1], #t.data[1] end,
		data = { str },
		selected_color = AC_COLOR_VARIABLE_SELECTED,
		color = AC_COLOR_VARIABLE
	}
end

local function find_variables(self, word)
	if not self.AC_Directives or not self.AC_Variables then
		self:AC_SaveVariables()
	end

	local prefix = string.lower(word)
	local seen, suggestions = {}, {}

	local function add_variables(names)
		for _, name in pairs(names) do
			if not seen[name] then
				seen[name] = true

				if string.lower(string_sub(name, 1, #prefix)) == prefix then
					suggestions[#suggestions + 1] = get_table_for_variables(name)
				end
			end
		end
	end

	local directives = self.AC_Directives

	if directives then
		add_variables(directives.inputs[1])
		add_variables(directives.outputs[1])
		add_variables(directives.persist[1])
	end

	if self.AC_Variables then
		add_variables(self.AC_Variables)
	end

	return suggestions
end

default_completions[4] = function( self )
	if self.ac_event or self.ac_directive_line or self.ac_function_type then
		return
	end

	local word = self:AC_GetCurrentWord()

	if word and word ~= "" and string_find(word, "^[A-Z_]") then
		return find_variables(self, word)
	end
end

local wire_expression2_autocomplete = CreateClientConVar( "wire_expression2_autocomplete", "1", true, false )

default_completions.RunOnCheck = function( self )
	-- Only autocomplete if it's the E2 editor, if it's enabled
	if not self:GetParent().E2 or not wire_expression2_autocomplete:GetBool() then
		self:AC_SetVisible( false )
		return false
	end

	local caret = self.Caret

	if caret[2] > 1 then
		local token = self:GetTokenAtPosition(self:MovePosition(caret, -1))
		local current = self:GetTokenAtPosition(caret)

		if (token == "string" or token == "comment") and (not current or current == token) then
			self:AC_SetVisible(false)
			return false
		end
	end

	local var_line = self:IsVarLine()

	if var_line and not self.AC_WasVarLine then
		self.AC_WasVarLine = true
	elseif not var_line and self.AC_WasVarLine then
		self.AC_WasVarLine = nil
		self:AC_SaveVariables()
	else
		local word = self:AC_GetCurrentWord()

		if word and string.match(word, "^%u") then
			-- Writing a variable. Wait for user to stop writing to avoid calling the tokenizer a ton of times.
			timer.Create("E2_AC_SaveVariable", 0.6, 1, function()
				if self and self.AC_SaveVariables then
					self:AC_SaveVariables()
				end
			end)
		end
	end

	self.ac_directive_line = self:IsDirectiveLine()

	local prev_word = self:AC_GetPreviousWord()

	self.ac_event = prev_word == "event"
	self.ac_function_type = prev_word == "function"

	return true
end

-----------------------------------------------------------
-- Check
-- Runs the autocompletion
-----------------------------------------------------------

function EDITOR:AC_Check(no_timer)
	if not no_timer then
		timer.Create("E2_AC_Check", 0, 1, function()
			if self.AC_Check then
				self:AC_Check(true)
			end
		end)

		return
	end

	local providers = self.AC_AutoCompletion or default_completions

	if providers.RunOnCheck and providers.RunOnCheck(self) == false then
		return
	end

	local suggestions = {}

	for _, provider in ipairs(providers) do
		local entries = provider(self)

		if entries then
			for _, entry in ipairs(entries) do
				suggestions[#suggestions + 1] = entry
			end
		end
	end

	self.AC_Suggestions = {}
	self.AC_HasSuggestions = false

	if #suggestions == 0 then
		self:AC_SetVisible(false)
		return
	end

	local word = self:AC_GetCurrentWord() or ""

	if #suggestions == 1 then
		if word == suggestions[1]:str() then
			self:AC_SetVisible(false)
			return
		end
	else
		local scores = {}

		for _, suggestion in ipairs(suggestions) do
			scores[suggestion] = edit_distance(word, suggestion:str())
		end

		table_sort(suggestions, function(a, b) return scores[a] < scores[b] end)
	end

	for i = 1, math_min(10, #suggestions) do
		self.AC_Suggestions[i] = suggestions[i]
	end

	self.AC_HasSuggestions = true

	if not self.AC_Panel then
		self:AC_CreatePanel()
	end

	self:AC_SetVisible(true)
	local start = self:getWordStart(self.Caret)
	local x = self:TextX(start[1], start[2])
	local y = self.FontHeight * (start[1] - self.Scroll[1] + 1) + 2
	self.AC_Panel:SetPos(x, y)
	self:AC_FillList()
end

local function find_events(self, word)
	local suggestions, count = {}, 0

	for name, data in pairs(E2Lib.Env.Events) do
		if string.sub(name, 1, #word) == word then
			count = count + 1

			-- Cache replacement string
			if not data.replacement then
				local buf = {}

				for k, event_arg in ipairs(data.args) do
					local ty = event_arg.type
					local tyname = string.lower(wire_expression_types2[ty][1])

					if tyname == "normal" then
						tyname = "number"
					end

					buf[k] = ( event_arg.placeholder or string.upper(ty) ) .. ":" .. tyname
				end

				data.replacement = name .. "(" .. table.concat(buf, ", ") .. ") {"
			end

			-- Cache display signature
			if not data.display then

				local arg_types = {}

				for k, v in ipairs(data.args) do
					arg_types[k] = v.type
				end

				data.display = name .. "(" .. table.concat(arg_types, ", ").. ")"
			end

			local function repl()
				return data.replacement, #data.replacement
			end

			local function get() return data.display end

			suggestions[count] = {
				nice_str = get, str = get, replacement = repl, data = { name },

				selected_color = AC_COLOR_EVENT_SELECTED,
				color = AC_COLOR_EVENT
			}
		end
	end

	return suggestions
end

default_completions[5] = function(self)
	if not self.ac_event or self.ac_directive_line then
		return
	end

	local word = self:AC_GetCurrentWord()

	if not word or word == "" then
		return
	end

	if string_find(word, "^%u") then
		return
	end

	return find_events(self, word)
end

local function find_types(self, word)
	local suggestions, count = {}, 0

	for type_name in pairs(wire_expression_types) do
		type_name = string.lower(type_name)

		if type_name == "normal" then
			type_name = "number"
		end

		if string.sub(type_name, 1, #word) == word then
			count = count + 1

			local function get() return type_name end
			suggestions[count] = {
				nice_str = get, str = get, replacement = function() return type_name, #type_name end, data = { type_name },

				selected_color = AC_COLOR_TYPE_SELECTED,
				color = AC_COLOR_TYPE
			}
		end
	end

	return suggestions
end

-- Type
default_completions[6] = function( self )
	if self.ac_event then
		return
	end

	local word, sym = self:AC_GetCurrentWord()

	if not word or word == "" then
		return
	end

	if self.ac_function_type then
		return find_types(self, word)
	end

	if not string_find(word, "^%u") and sym == ":" then
		local last_word = self:AC_GetPreviousWord()

		if string.match(last_word, "^%u") then
			-- Ensure last word is a variable
			return find_types( self, word )
		end
	end
end

-----------------------------------------------------------
-- Use
-- Replaces the word
-----------------------------------------------------------
local wire_expression2_autocomplete_highlight_after_use = CreateClientConVar("wire_expression2_autocomplete_highlight_after_use","1",true,false)

function EDITOR:AC_Use(suggestion)
	if not suggestion then
		return false
	end

	local start, stop = self:WordRange(self.Caret)
	local text, caret_offset = suggestion:replacement(self)
	local range = { start, stop }

	if not text or text == "" or text == self:GetArea(range) then
		return false
	end

	self:SetArea(range, text)
	local highlight = not caret_offset and wire_expression2_autocomplete_highlight_after_use:GetBool()

	if highlight then
		self.Start = self:SnapPosition(start)
	end

	self:SetCaret({ start[1], start[2] + (caret_offset or #text) }, highlight)
	self:RequestFocus()
	self.AC_HasSuggestions = false

	return true
end

-----------------------------------------------------------
-- CreatePanel
-----------------------------------------------------------

function EDITOR:AC_CreatePanel()
	-- Create the panel
	local panel = vgui.Create( "DPanel",self )
	panel:SetSize( 100, 202 )
	panel.Selected = {}

	panel.Paint = function( pnl, w, h )
		surface_SetDrawColor(20, 20, 20, 220)
		surface_DrawRect(0, 0, w, h)

		surface_SetDrawColor(70, 70, 70, 255)
		surface_DrawOutlinedRect(0, 0, w, h)
	end

	-- Override think, to make it listen for key presses
	panel.Think = function( pnl, code )
		if not self.AC_HasSuggestions or not self.AC_Panel_Visible then
			return
		end

		local mode = wire_expression2_autocomplete_controlstyle:GetInt()

		if mode == AC_STYLE_DEFAULT then

			if input.IsKeyDown( KEY_ENTER ) or input.IsKeyDown( KEY_SPACE ) then -- Use
				self:AC_SetVisible( false )
				self:AC_Use( self.AC_Suggestions[pnl.Selected] )
			elseif input.IsKeyDown( KEY_TAB ) and not pnl.AlreadySelected then -- Select
				if input.IsKeyDown( KEY_LCONTROL ) then -- If control is held down
					pnl.Selected = pnl.Selected - 1 -- Scroll up

					if pnl.Selected < 1 then
						pnl.Selected = #self.AC_Suggestions
					end
				else -- If control isn't held down
					pnl.Selected = pnl.Selected + 1 -- Scroll down

					if pnl.Selected > #self.AC_Suggestions then
						pnl.Selected = 1
					end
				end

				self:AC_FillInfoList( self.AC_Suggestions[pnl.Selected] ) -- Fill the info list
				pnl:RequestFocus()
				pnl.AlreadySelected = true -- To keep it from scrolling a thousand times a second
			elseif pnl.AlreadySelected and not input.IsKeyDown( KEY_TAB ) then
				pnl.AlreadySelected = nil
			elseif input.IsKeyDown( KEY_UP ) or input.IsKeyDown( KEY_DOWN ) or input.IsKeyDown( KEY_LEFT ) or input.IsKeyDown( KEY_RIGHT ) then
				self:AC_SetVisible( false )
			end
		elseif mode == AC_STYLE_VISUALCSHARP or mode == AC_STYLE_ATOM then

			if input.IsKeyDown( KEY_TAB ) or input.IsKeyDown( KEY_ENTER ) or input.IsKeyDown( KEY_SPACE ) then -- Use
				self:AC_SetVisible( false )
				self:AC_Use( self.AC_Suggestions[pnl.Selected] )
			elseif input.IsKeyDown( KEY_DOWN ) and not pnl.AlreadySelected then -- Select
				pnl.Selected = pnl.Selected + 1 -- Scroll down

				if pnl.Selected > #self.AC_Suggestions then
					pnl.Selected = 1
				end

				self:AC_FillInfoList( self.AC_Suggestions[pnl.Selected] ) -- Fill the info list
				pnl.AlreadySelected = true -- To keep it from scrolling a thousand times a second
			elseif input.IsKeyDown( KEY_UP ) and not pnl.AlreadySelected then -- Select
				pnl.Selected = pnl.Selected - 1 -- Scroll up

				if pnl.Selected < 1 then
					pnl.Selected = #self.AC_Suggestions
				end

				self:AC_FillInfoList( self.AC_Suggestions[pnl.Selected] ) -- Fill the info list
				pnl.AlreadySelected = true -- To keep it from scrolling a thousand times a second
			elseif pnl.AlreadySelected and not input.IsKeyDown( KEY_UP ) and not input.IsKeyDown( KEY_DOWN ) then
				pnl.AlreadySelected = nil
			end
		elseif mode == AC_STYLE_SCROLLER then

			if input.IsMouseDown( MOUSE_MIDDLE ) then
				self:AC_SetVisible( false )
				self:AC_Use( self.AC_Suggestions[pnl.Selected] )
			end
		elseif mode == AC_STYLE_SCROLLER_ENTER then

			if input.IsKeyDown( KEY_ENTER ) then
				self:AC_SetVisible( false )
				self:AC_Use( self.AC_Suggestions[pnl.Selected] )
			end
		elseif mode == AC_STYLE_ECLIPSE then

			if input.IsKeyDown( KEY_ENTER ) then -- Use
				self:AC_SetVisible( false )
				self:AC_Use( self.AC_Suggestions[pnl.Selected] )
			elseif input.IsKeyDown( KEY_SPACE ) then
				self:AC_SetVisible( false )
			elseif input.IsKeyDown( KEY_DOWN ) and not pnl.AlreadySelected then -- Select
				pnl.Selected = pnl.Selected + 1 -- Scroll down

				if pnl.Selected > #self.AC_Suggestions then
					pnl.Selected = 1
				end

				self:AC_FillInfoList( self.AC_Suggestions[pnl.Selected] ) -- Fill the info list
				pnl.AlreadySelected = true -- To keep it from scrolling a thousand times a second
			elseif input.IsKeyDown( KEY_UP ) and not pnl.AlreadySelected then -- Select
				pnl.Selected = pnl.Selected - 1 -- Scroll up

				if pnl.Selected < 1 then
					pnl.Selected = #self.AC_Suggestions
				end

				self:AC_FillInfoList( self.AC_Suggestions[pnl.Selected] ) -- Fill the info list
				pnl.AlreadySelected = true -- To keep it from scrolling a thousand times a second
			elseif pnl.AlreadySelected and not input.IsKeyDown( KEY_UP ) and not input.IsKeyDown( KEY_DOWN ) then
				pnl.AlreadySelected = nil
			end
		end
	end

	-- Create list
	local list = vgui.Create( "DPanelList", panel )
	list:StretchToParent( 1,1,1,1 )
	list.Paint = function() end

	-- Create info list
	local infolist = vgui.Create( "DPanelList", panel )
	infolist:SetPos( 1000, 1000 )
	infolist:SetSize( 100, 200 )
	infolist:EnableVerticalScrollbar( true )
	infolist.Paint = function() end

	self.AC_Panel = panel
	panel.list = list
	panel.infolist = infolist
	self:AC_SetVisible( false )
end

-----------------------------------------------------------
-- FillInfoList
-- Fills the "additional information" box
-----------------------------------------------------------

local wire_expression2_autocomplete_moreinfo = CreateClientConVar( "wire_expression2_autocomplete_moreinfo", "1", true, false )

local function simple_wrap( txt, width )
	local ret = ""

	local prev_end, prev_newline = 0, 0

	for cur_end in string.gmatch(txt, "[^ \n]+()") do
		local w, _ = surface_GetTextSize( string.sub(txt, prev_newline, cur_end) )

		if w > width then
			ret = ret .. string.sub(txt, prev_newline, prev_end) .. "\n"
			prev_newline = prev_end + 1
		end

		prev_end = cur_end
	end

	ret = ret .. string.sub(txt, prev_newline)

	return ret
end

function EDITOR:AC_FillInfoList( suggestion )
	local panel = self.AC_Panel

	if not suggestion or not suggestion.description or not wire_expression2_autocomplete_moreinfo:GetBool() then -- If the suggestion is invalid, the suggestion does not need additional information, or if the user has disabled additional information, abort
		panel:SetSize( panel.curw, panel.curh )
		panel.infolist:SetPos( 1000, 1000 )
		return
	end

	local infolist = panel.infolist
	infolist:Clear()

	local desc_label = vgui.Create("DLabel")
	infolist:AddItem( desc_label )

	local desc = suggestion:description( self )

	local maxw = 164
	local maxh = 0

	local others

	if suggestion.others then
		others = suggestion:others( self )
	end

	if desc and desc ~= "" then
		desc = "Description:\n" .. desc
	end

	if others and #others > 0 then -- If there are other functions with the same name...
		desc = (desc or "") .. ((desc and desc ~= "") and "\n" or "") .. "Others with the same name:"

		-- Loop through the "others" table to add all of them
		surface_SetFont(self.CurrentFont)

		for _, v in pairs( others ) do
			local nice_name = v:nice_str( self )

			local namew, nameh = surface_GetTextSize( nice_name )

			local label = vgui.Create("DLabel")
			label:SetText( "" )

			label.Paint = function( pnl )
				local h = pnl:GetTall()
				surface_SetDrawColor(v.color)
				surface_DrawRect(0, 0, 4, h)
				surface_SetFont(self.CurrentFont)
				surface_SetTextPos( 6, h/2-nameh/2 )
				surface_SetTextColor( 255,255,255,255 )
				surface_DrawText( nice_name )
			end

			infolist:AddItem( label )

			if namew + 15 > maxw then
				maxw = namew + 15
			end

			maxh = maxh + 20
		end
	end

	if not desc or desc == "" then
		panel:SetSize( panel.curw, panel.curh )
		infolist:SetPos( 1000, 1000 )
		return
	end

	-- Wrap the text, set it, and calculate size
	desc = simple_wrap( desc, maxw )
	desc_label:SetText( desc )
	desc_label:SizeToContents()
	local _, texth = surface_GetTextSize( desc )

	-- If it's bigger than the size of the panel, change it
	if panel.curh < texth + 4 then
		panel:SetTall( texth + 6 )
	else
		panel:SetTall( panel.curh )
	end

	if maxh + texth > panel:GetTall() then
		maxw = maxw + 25
	end

	-- Set other positions/sizes/etc
	panel:SetWide( panel.curw + maxw )
	infolist:SetPos( panel.curw, 1 )
	infolist:SetSize( maxw - 1, panel:GetTall() - 2 )
end

-----------------------------------------------------------
-- FillList
-----------------------------------------------------------

function EDITOR:AC_FillList()
	local panel = self.AC_Panel
	panel.list:Clear()
	panel.Selected = 0
	local maxw = 15

	surface.SetFont(self.CurrentFont)

	-- Add all suggestions to the list
	for count,suggestion in pairs( self.AC_Suggestions ) do
		local nice_name = suggestion:nice_str( self )

		local txt = vgui.Create("DLabel")
		txt:SetText( "" )
		txt:SetCursor("hand")
		txt.count = count
		txt.suggestion = suggestion

		-- Override paint to give it the "E2 theme" and to make it highlight when selected
		txt.Paint = function( pnl, w, h )
			local background_color

			if panel.Selected == pnl.count then
				surface_SetDrawColor(50, 50, 50, 150)
				background_color = suggestion.selected_color
			else
				surface_SetDrawColor(30, 30, 30, 150)
				background_color = suggestion.color
			end

			surface_DrawRect(0, 0, w, h)
			surface_SetDrawColor(background_color.r, background_color.g, background_color.b, background_color.a)
			surface_DrawRect(0, 0, 4, h)

			surface.SetFont(self.CurrentFont)
			local _, h2 = surface.GetTextSize( nice_name )

			surface.SetTextPos( 6, (h / 2) - (h2 / 2) )
			surface.SetTextColor( 255,255,255,255 )
			surface.DrawText( nice_name )
		end

		-- Enable mouse presses
		txt.OnMousePressed = function( pnl, code )
			if code == MOUSE_LEFT then
				self:AC_SetVisible( false )
				self:AC_Use( pnl.suggestion )
			end
		end

		-- Enable mouse hovering
		txt.OnCursorEntered = function( pnl )
			panel.Selected = pnl.count
			self:AC_FillInfoList( pnl.suggestion )
		end

		panel.list:AddItem( txt )

		-- get the width of the widest suggestion
		local w,_ = surface_GetTextSize( nice_name )
		w = w + 15

		if w > maxw then
			maxw = w
		end
	end

	-- Size and positions etc
	panel:SetSize( maxw, #self.AC_Suggestions * 20 + 2 )
	panel.curw = maxw
	panel.curh = #self.AC_Suggestions * 20 + 2
	panel.list:StretchToParent( 1,1,1,1 )
	panel.infolist:SetPos( 1000, 1000 )
end

-----------------------------------------------------------
-- SetVisible
-----------------------------------------------------------

function EDITOR:AC_SetVisible( bool )
	if self.AC_Panel_Visible == bool or not self.AC_Panel then
		return
	end

	self.AC_Panel_Visible = bool
	self.AC_Panel:SetVisible( bool )
	self.AC_Panel.infolist:SetPos( 1000, 1000 )
end

-----------------------------------------------------------
-- Reset
-----------------------------------------------------------

function EDITOR:AC_Reset()
	self.AC_HasSuggestions = false
	self.AC_Suggestions = false
	self.AC_Directives = nil
	local panel = self.AC_Panel

	if not panel then
		return
	end

	self:AC_SetVisible( false )
	panel.list:Clear()
	panel.infolist:Clear()
	panel:SetSize( 100, 202 )
	panel.infolist:SetPos( 1000, 1000 )
	panel.infolist:SetSize( 100, 200 )
	panel.list:StretchToParent( 1,1,1,1 )
end

function EDITOR:Think()
	self:DoAction("Think")
end

---------------------------------------------------------------------------------------------------------

function EDITOR:wordLeft(caret)
	if caret[2] == 1 then
		return self:MovePosition(caret, -1)
	end

	local line = self:GetLineLayout(caret[1])
	local i = line:Index(caret[2])

	while line:Class(i - 1) == "space" do
		i = i - 1
	end

	local class = line:Class(i - 1)

	while i > 1 and line:Class(i - 1) == class do
		i = i - 1
	end

	return { caret[1], line:Byte(i) }
end

function EDITOR:wordRight(caret)
	local line = self:GetLineLayout(caret[1])
	local i = line:Index(caret[2])

	if i > line.length then
		return self:MovePosition(caret, 1)
	end

	local class = line:Class(i)

	while line:Class(i) == class do
		i = i + 1
	end

	while line:Class(i) == "space" do
		i = i + 1
	end

	return { caret[1], line:Byte(i) }
end

function EDITOR:GetTokenAtPosition(caret)
	local cells = self:GetPaintRow(caret[1])
	local cell = cells[first_cell(cells, caret[2])]
	return cell and cell[3]
end

-- Syntax highlighting --------------------------------------------------------

function EDITOR:ResetTokenizer(row)
	self.line = self.Rows[row]
	self.position = 0
	self.character = ""
	self.tokendata = ""

	self:DoAction("ResetTokenizer", row)
end

local function set_position(self, pos)
	self.position = pos

	if pos > #self.line then
		self.character = nil
		return
	end

	local last = pos

	if string_byte(self.line, pos) >= 194 then
		while last < #self.line and last < pos + 3 do
			local byte = string_byte(self.line, last + 1)

			if byte < 128 or byte >= 192 then
				break
			end

			last = last + 1
		end
	end

	self.character = string_sub(self.line, pos, last)
end

function EDITOR:NextCharacter()
	if self.character then
		self.tokendata = self.tokendata .. self.character
		set_position(self, self.position + math_max(1, #self.character))
	end
end

function EDITOR:SkipPattern(pattern)
	if not self.character then
		return
	end

	if string_byte(pattern) ~= 94 then
		pattern = "^" .. pattern
	end

	local first, last, text = string_find(self.line, pattern, self.position)

	if first then
		set_position(self, last + 1)
		return text or string_sub(self.line, first, last)
	end
end

function EDITOR:NextPattern(pattern)
	local text = self:SkipPattern(pattern)

	if not text then
		return false
	end

	self.tokendata = self.tokendata .. text
	return true
end

-- Consume a string or block comment in one slice.
function EDITOR:ReadUntil(delimiter, escaped)
	local start = self.position
	local pos = start

	while pos <= #self.line do
		local first, last = string_find(self.line, delimiter, pos, true)

		if not first then
			break
		end

		local slash = first - 1

		while escaped and slash >= start and string_byte(self.line, slash) == 92 do
			slash = slash - 1
		end

		if (first - slash) % 2 == 1 then
			self.tokendata = self.tokendata .. string_sub(self.line, start, last)
			set_position(self, last + 1)
			return true
		end

		pos = first + 1
	end

	self.tokendata = self.tokendata .. string_sub(self.line, start)
	set_position(self, #self.line + 1)

	return false
end

function EDITOR:GetSyntaxColor(name)
	return self.Colors[name] or self:DoAction("GetSyntaxColor", name)
end

function EDITOR:SetSyntaxColors(colors)
	for name, color in pairs(colors) do
		self:SetSyntaxColor(name, color)
	end
end

function EDITOR:SetSyntaxColor(name, color)
	if self.Colors[name] then
		self.Colors[name] = color
	else
		return self:DoAction("SetSyntaxColor", name, color)
	end
end

function EDITOR:SyntaxColorLine(row)
	return self:DoAction("SyntaxColorLine", row)
end

-- register editor panel
vgui.Register("Expression2Editor", EDITOR, "Panel")

concommand.Add("wire_expression2_reloadeditor", function(ply, command, args)
	local code = wire_expression2_editor and wire_expression2_editor:GetCode()
	wire_expression2_editor = nil
	ZCPU_Editor = nil
	ZGPU_Editor = nil
	include("wire/client/text_editor/texteditor.lua")
	include("wire/client/text_editor/wire_expression2_editor.lua")
	initE2Editor()

	if code then
		wire_expression2_editor:SetCode(code)
	end
end)

-- Unicode 17.0.0, generated by tools/generate_editor_unicode.lua.
--[[
UNICODE LICENSE V3

COPYRIGHT AND PERMISSION NOTICE

Copyright © 1991-2026 Unicode, Inc.

NOTICE TO USER: Carefully read the following legal agreement. BY
DOWNLOADING, INSTALLING, COPYING OR OTHERWISE USING DATA FILES, AND/OR
SOFTWARE, YOU UNEQUIVOCALLY ACCEPT, AND AGREE TO BE BOUND BY, ALL OF THE
TERMS AND CONDITIONS OF THIS AGREEMENT. IF YOU DO NOT AGREE, DO NOT
DOWNLOAD, INSTALL, COPY, DISTRIBUTE OR USE THE DATA FILES OR SOFTWARE.

Permission is hereby granted, free of charge, to any person obtaining a
copy of data files and any associated documentation (the "Data Files") or
software and any associated documentation (the "Software") to deal in the
Data Files or Software without restriction, including without limitation
the rights to use, copy, modify, merge, publish, distribute, and/or sell
copies of the Data Files or Software, and to permit persons to whom the
Data Files or Software are furnished to do so, provided that either (a)
this copyright and permission notice appear with all copies of the Data
Files or Software, or (b) this copyright and permission notice appear in
associated Documentation.

THE DATA FILES AND SOFTWARE ARE PROVIDED "AS IS", WITHOUT WARRANTY OF ANY
KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT OF
THIRD PARTY RIGHTS.

IN NO EVENT SHALL THE COPYRIGHT HOLDER OR HOLDERS INCLUDED IN THIS NOTICE
BE LIABLE FOR ANY CLAIM, OR ANY SPECIAL INDIRECT OR CONSEQUENTIAL DAMAGES,
OR ANY DAMAGES WHATSOEVER RESULTING FROM LOSS OF USE, DATA OR PROFITS,
WHETHER IN AN ACTION OF CONTRACT, NEGLIGENCE OR OTHER TORTIOUS ACTION,
ARISING OUT OF OR IN CONNECTION WITH THE USE OR PERFORMANCE OF THE DATA
FILES OR SOFTWARE.

Except as contained in this notice, the name of a copyright holder shall
not be used in advertising or otherwise to promote the sale, use or other
dealings in these Data Files or Software without prior written
authorization of the copyright holder.
]]

grapheme_ranges = {
	Control = [[
		0-9 B-C E-1F 7F-9F AD 61C 180E 200B 200E-200F 2028-202E 2060-206F FEFF FFF0-FFFB 13430-1343F 1BCA0-1BCA3
		1D173-1D17A E0000-E001F E0080-E00FF E01F0-E0FFF
	]],
	LF = "A",
	CR = "D",
	Pictograph = [[
		A9 AE 203C 2049 2122 2139 2194-2199 21A9-21AA 231A-231B 2328 23CF 23E9-23F3 23F8-23FA 24C2 25AA-25AB 25B6 25C0
		25FB-25FE 2600-2604 260E 2611 2614-2615 2618 261D 2620 2622-2623 2626 262A 262E-262F 2638-263A 2640 2642
		2648-2653 265F-2660 2663 2665-2666 2668 267B 267E-267F 2692-2697 2699 269B-269C 26A0-26A1 26A7 26AA-26AB
		26B0-26B1 26BD-26BE 26C4-26C5 26C8 26CE-26CF 26D1 26D3-26D4 26E9-26EA 26F0-26F5 26F7-26FA 26FD 2702 2705
		2708-270D 270F 2712 2714 2716 271D 2721 2728 2733-2734 2744 2747 274C 274E 2753-2755 2757 2763-2764 2795-2797
		27A1 27B0 27BF 2934-2935 2B05-2B07 2B1B-2B1C 2B50 2B55 3030 303D 3297 3299 1F004 1F02C-1F02F 1F094-1F09F
		1F0AF-1F0B0 1F0C0 1F0CF-1F0D0 1F0F6-1F0FF 1F170-1F171 1F17E-1F17F 1F18E 1F191-1F19A 1F1AE-1F1E5 1F201-1F20F
		1F21A 1F22F 1F232-1F23A 1F23C-1F23F 1F249-1F25F 1F266-1F321 1F324-1F393 1F396-1F397 1F399-1F39B 1F39E-1F3F0
		1F3F3-1F3F5 1F3F7-1F3FA 1F400-1F4FD 1F4FF-1F53D 1F549-1F54E 1F550-1F567 1F56F-1F570 1F573-1F57A 1F587
		1F58A-1F58D 1F590 1F595-1F596 1F5A4-1F5A5 1F5A8 1F5B1-1F5B2 1F5BC 1F5C2-1F5C4 1F5D1-1F5D3 1F5DC-1F5DE 1F5E1
		1F5E3 1F5E8 1F5EF 1F5F3 1F5FA-1F64F 1F680-1F6C5 1F6CB-1F6D2 1F6D5-1F6E5 1F6E9 1F6EB-1F6F0 1F6F3-1F6FF
		1F7DA-1F7FF 1F80C-1F80F 1F848-1F84F 1F85A-1F85F 1F888-1F88F 1F8AE-1F8AF 1F8BC-1F8BF 1F8C2-1F8CF 1F8D9-1F8FF
		1F90C-1F93A 1F93C-1F945 1F947-1F9FF 1FA58-1FA5F 1FA6E-1FAFF 1FC00-1FFFD
	]],
	Extend = [[
		300-36F 483-489 591-5BD 5BF 5C1-5C2 5C4-5C5 5C7 610-61A 64B-65F 670 6D6-6DC 6DF-6E4 6E7-6E8 6EA-6ED 711 730-74A
		7A6-7B0 7EB-7F3 7FD 816-819 81B-823 825-827 829-82D 859-85B 897-89F 8CA-8E1 8E3-902 93A 93C 941-948 951-957
		962-963 981 9BC 9BE 9C1-9C4 9D7 9E2-9E3 9FE A01-A02 A3C A41-A42 A47-A48 A4B-A4D A51 A70-A71 A75 A81-A82 ABC
		AC1-AC5 AC7-AC8 AE2-AE3 AFA-AFF B01 B3C B3E-B3F B41-B44 B55-B57 B62-B63 B82 BBE BC0 BCD BD7 C00 C04 C3C C3E-C40
		C46-C48 C4A-C4C C55-C56 C62-C63 C81 CBC CBF-CC0 CC2 CC6-CC8 CCA-CCD CD5-CD6 CE2-CE3 D00-D01 D3B-D3C D3E D41-D44
		D57 D62-D63 D81 DCA DCF DD2-DD4 DD6 DDF E31 E34-E3A E47-E4E EB1 EB4-EBC EC8-ECE F18-F19 F35 F37 F39 F71-F7E
		F80-F84 F86-F87 F8D-F97 F99-FBC FC6 102D-1030 1032-1037 103A 103D-103E 1058-1059 105E-1060 1071-1074 1082
		1085-1086 108D 109D 135D-135F 1712-1715 1732-1734 1752-1753 1772-1773 17B4-17B5 17B7-17BD 17C6 17C9-17D1 17D3
		17DD 180B-180D 180F 1885-1886 18A9 1920-1922 1927-1928 1932 1939-193B 1A17-1A18 1A1B 1A56 1A58-1A5E 1A62
		1A65-1A6C 1A73-1A7C 1A7F 1AB0-1ADD 1AE0-1AEB 1B00-1B03 1B34-1B3D 1B42-1B43 1B6B-1B73 1B80-1B81 1BA2-1BA5
		1BA8-1BAA 1BAC-1BAD 1BE6 1BE8-1BE9 1BED 1BEF-1BF3 1C2C-1C33 1C36-1C37 1CD0-1CD2 1CD4-1CE0 1CE2-1CE8 1CED 1CF4
		1CF8-1CF9 1DC0-1DFF 200C 20D0-20F0 2CEF-2CF1 2D7F 2DE0-2DFF 302A-302F 3099-309A A66F-A672 A674-A67D A69E-A69F
		A6F0-A6F1 A802 A806 A80B A825-A826 A82C A8C4-A8C5 A8E0-A8F1 A8FF A926-A92D A947-A951 A953 A980-A982 A9B3
		A9B6-A9B9 A9BC-A9BD A9E5 AA29-AA2E AA31-AA32 AA35-AA36 AA43 AA4C AA7C AAB0 AAB2-AAB4 AAB7-AAB8 AABE-AABF AAC1
		AAEC-AAED ABE5 ABE8 ABED FB1E FE00-FE0F FE20-FE2F FF9E-FF9F 101FD 102E0 10376-1037A 10A01-10A03 10A05-10A06
		10A0C-10A0F 10A38-10A3A 10AE5-10AE6 10D24-10D27 10D69-10D6D 10EAB-10EAC 10EFA-10EFF 10F46-10F50 10F82-10F85
		11001 11038-11046 11070 11073-11074 1107F-11081 110B3-110B6 110B9-110BA 110C2 11100-11102 11127-1112B
		1112D-11132 11134 11173 11180-11181 111B6-111BE 111C0 111C9-111CC 111CF 1122F-11231 11234-11237 1123E 11241
		112DF 112E3-112EA 11300-11301 1133B-1133C 1133E 11340 1134D 11357 11366-1136C 11370-11374 113B8 113BB-113C0
		113C2 113C5 113C7-113C9 113CE-113CF 113D2 113E1-113E2 11438-1143F 11442-11444 11446 1145E 114B0 114B3-114B8
		114BA 114BD 114BF-114C0 114C2-114C3 115AF 115B2-115B5 115BC-115BD 115BF-115C0 115DC-115DD 11633-1163A 1163D
		1163F-11640 116AB 116AD 116B0-116B7 1171D 1171F 11722-11725 11727-1172B 1182F-11837 11839-1183A 11930
		1193B-1193D 11943 119D4-119D7 119DA-119DB 119E0 11A01-11A0A 11A33-11A38 11A3B-11A3E 11A51-11A56 11A59-11A5B
		11A8A-11A96 11A98 11B60 11B62-11B64 11B66 11C30-11C36 11C38-11C3D 11C3F 11C92-11CA7 11CAA-11CB0 11CB2-11CB3
		11CB5-11CB6 11D31-11D36 11D3A 11D3C-11D3D 11D3F-11D45 11D47 11D90-11D91 11D95 11D97 11EF3-11EF4 11F00-11F01
		11F36-11F3A 11F40-11F41 11F5A 13440 13447-13455 1611E-16129 1612D-1612F 16AF0-16AF4 16B30-16B36 16F4F
		16F8F-16F92 16FE4 16FF0-16FF1 1BC9D-1BC9E 1CF00-1CF2D 1CF30-1CF46 1D165-1D169 1D16D-1D172 1D17B-1D182
		1D185-1D18B 1D1AA-1D1AD 1D242-1D244 1DA00-1DA36 1DA3B-1DA6C 1DA75 1DA84 1DA9B-1DA9F 1DAA1-1DAAF 1E000-1E006
		1E008-1E018 1E01B-1E021 1E023-1E024 1E026-1E02A 1E08F 1E130-1E136 1E2AE 1E2EC-1E2EF 1E4EC-1E4EF 1E5EE-1E5EF
		1E6E3 1E6E6 1E6EE-1E6EF 1E6F5 1E8D0-1E8D6 1E944-1E94A 1F3FB-1F3FF E0020-E007F E0100-E01EF
	]],
	Prepend = [[
		600-605 6DD 70F 890-891 8E2 D4E 110BD 110CD 111C2-111C3 113D1 1193F 11941 11A84-11A89 11D46 11F02
	]],
	SpacingMark = [[
		903 93B 93E-940 949-94C 94E-94F 982-983 9BF-9C0 9C7-9C8 9CB-9CC A03 A3E-A40 A83 ABE-AC0 AC9 ACB-ACC B02-B03 B40
		B47-B48 B4B-B4C BBF BC1-BC2 BC6-BC8 BCA-BCC C01-C03 C41-C44 C82-C83 CBE CC1 CC3-CC4 CF3 D02-D03 D3F-D40 D46-D48
		D4A-D4C D82-D83 DD0-DD1 DD8-DDE DF2-DF3 E33 EB3 F3E-F3F F7F 1031 103B-103C 1056-1057 1084 17B6 17BE-17C5
		17C7-17C8 1923-1926 1929-192B 1930-1931 1933-1938 1A19-1A1A 1A55 1A57 1A6D-1A72 1B04 1B3E-1B41 1B82 1BA1
		1BA6-1BA7 1BE7 1BEA-1BEC 1BEE 1C24-1C2B 1C34-1C35 1CE1 1CF7 A823-A824 A827 A880-A881 A8B4-A8C3 A952 A983
		A9B4-A9B5 A9BA-A9BB A9BE-A9BF AA2F-AA30 AA33-AA34 AA4D AAEB AAEE-AAEF AAF5 ABE3-ABE4 ABE6-ABE7 ABE9-ABEA ABEC
		11000 11002 11082 110B0-110B2 110B7-110B8 1112C 11145-11146 11182 111B3-111B5 111BF 111CE 1122C-1122E
		11232-11233 112E0-112E2 11302-11303 1133F 11341-11344 11347-11348 1134B-1134C 11362-11363 113B9-113BA 113CA
		113CC-113CD 11435-11437 11440-11441 11445 114B1-114B2 114B9 114BB-114BC 114BE 114C1 115B0-115B1 115B8-115BB
		115BE 11630-11632 1163B-1163C 1163E 116AC 116AE-116AF 1171E 11726 1182C-1182E 11838 11931-11935 11937-11938
		11940 11942 119D1-119D3 119DC-119DF 119E4 11A39 11A57-11A58 11A97 11B61 11B65 11B67 11C2F 11C3E 11CA9 11CB1
		11CB4 11D8A-11D8E 11D93-11D94 11D96 11EF5-11EF6 11F03 11F34-11F35 11F3E-11F3F 1612A-1612C 16F51-16F87
	]],
	Consonant = [[
		915-939 958-95F 978-97F 995-9A8 9AA-9B0 9B2 9B6-9B9 9DC-9DD 9DF 9F0-9F1 A95-AA8 AAA-AB0 AB2-AB3 AB5-AB9 AF9
		B15-B28 B2A-B30 B32-B33 B35-B39 B5C-B5D B5F B71 C15-C28 C2A-C39 C58-C5A D15-D3A 1000-102A 103F 1050-1055
		105A-105D 1061 1065-1066 106E-1070 1075-1081 108E 1780-17B3 1A20-1A54 1B0B-1B0C 1B13-1B33 1B45-1B4C 1B83-1BA0
		1BAE-1BAF 1BBB-1BBD A989-A98B A98F-A9B2 A9E0-A9E4 A9E7-A9EF A9FA-A9FE AA60-AA6F AA71-AA73 AA7A AA7E-AA7F
		AAE0-AAEA ABC0-ABDA 10A00 10A10-10A13 10A15-10A17 10A19-10A35 11103-11126 11144 11147 11380-11389 1138B 1138E
		11390-113B5 11900-11906 11909 1190C-11913 11915-11916 11918-1192F 11A00 11A0B-11A32 11A50 11A5C-11A83
		11F04-11F10 11F12-11F33
	]],
	Linker = [[
		94D 9CD ACD B4D C4D D4D 1039 17D2 1A60 1B44 1BAB A9C0 AAF6 10A3F 11133 113D0 1193E 11A47 11A99 11F42
	]],
	L = "1100-115F A960-A97C",
	V = "1160-11A7 D7B0-D7C6 16D63 16D67-16D6A",
	T = "11A8-11FF D7CB-D7FB",
	ZWJ = "200D",
	Regional_Indicator = "1F1E6-1F1FF",
}
word_ranges = {
	word = [[
		30-39 41-5A 5F 61-7A AA B2-B3 B5 B9-BA BC-BE C0-D6 D8-F6 F8-2C1 2C6-2D1 2E0-2E4 2EC 2EE 300-374 376-377 37A-37D
		37F 386 388-38A 38C 38E-3A1 3A3-3F5 3F7-481 483-52F 531-556 559 560-588 591-5BD 5BF 5C1-5C2 5C4-5C5 5C7 5D0-5EA
		5EF-5F2 610-61A 620-669 66E-6D3 6D5-6DC 6DF-6E8 6EA-6FC 6FF 710-74A 74D-7B1 7C0-7F5 7FA 7FD 800-82D 840-85B
		860-86A 870-887 889-88F 897-8E1 8E3-963 966-96F 971-983 985-98C 98F-990 993-9A8 9AA-9B0 9B2 9B6-9B9 9BC-9C4
		9C7-9C8 9CB-9CE 9D7 9DC-9DD 9DF-9E3 9E6-9F1 9F4-9F9 9FC 9FE A01-A03 A05-A0A A0F-A10 A13-A28 A2A-A30 A32-A33
		A35-A36 A38-A39 A3C A3E-A42 A47-A48 A4B-A4D A51 A59-A5C A5E A66-A75 A81-A83 A85-A8D A8F-A91 A93-AA8 AAA-AB0
		AB2-AB3 AB5-AB9 ABC-AC5 AC7-AC9 ACB-ACD AD0 AE0-AE3 AE6-AEF AF9-AFF B01-B03 B05-B0C B0F-B10 B13-B28 B2A-B30
		B32-B33 B35-B39 B3C-B44 B47-B48 B4B-B4D B55-B57 B5C-B5D B5F-B63 B66-B6F B71-B77 B82-B83 B85-B8A B8E-B90 B92-B95
		B99-B9A B9C B9E-B9F BA3-BA4 BA8-BAA BAE-BB9 BBE-BC2 BC6-BC8 BCA-BCD BD0 BD7 BE6-BF2 C00-C0C C0E-C10 C12-C28
		C2A-C39 C3C-C44 C46-C48 C4A-C4D C55-C56 C58-C5A C5C-C5D C60-C63 C66-C6F C78-C7E C80-C83 C85-C8C C8E-C90 C92-CA8
		CAA-CB3 CB5-CB9 CBC-CC4 CC6-CC8 CCA-CCD CD5-CD6 CDC-CDE CE0-CE3 CE6-CEF CF1-CF3 D00-D0C D0E-D10 D12-D44 D46-D48
		D4A-D4E D54-D63 D66-D78 D7A-D7F D81-D83 D85-D96 D9A-DB1 DB3-DBB DBD DC0-DC6 DCA DCF-DD4 DD6 DD8-DDF DE6-DEF
		DF2-DF3 E01-E3A E40-E4E E50-E59 E81-E82 E84 E86-E8A E8C-EA3 EA5 EA7-EBD EC0-EC4 EC6 EC8-ECE ED0-ED9 EDC-EDF F00
		F18-F19 F20-F33 F35 F37 F39 F3E-F47 F49-F6C F71-F84 F86-F97 F99-FBC FC6 1000-1049 1050-109D 10A0-10C5 10C7 10CD
		10D0-10FA 10FC-1248 124A-124D 1250-1256 1258 125A-125D 1260-1288 128A-128D 1290-12B0 12B2-12B5 12B8-12BE 12C0
		12C2-12C5 12C8-12D6 12D8-1310 1312-1315 1318-135A 135D-135F 1369-137C 1380-138F 13A0-13F5 13F8-13FD 1401-166C
		166F-167F 1681-169A 16A0-16EA 16EE-16F8 1700-1715 171F-1734 1740-1753 1760-176C 176E-1770 1772-1773 1780-17D3
		17D7 17DC-17DD 17E0-17E9 17F0-17F9 180B-180D 180F-1819 1820-1878 1880-18AA 18B0-18F5 1900-191E 1920-192B
		1930-193B 1946-196D 1970-1974 1980-19AB 19B0-19C9 19D0-19DA 1A00-1A1B 1A20-1A5E 1A60-1A7C 1A7F-1A89 1A90-1A99
		1AA7 1AB0-1ADD 1AE0-1AEB 1B00-1B4C 1B50-1B59 1B6B-1B73 1B80-1BF3 1C00-1C37 1C40-1C49 1C4D-1C7D 1C80-1C8A
		1C90-1CBA 1CBD-1CBF 1CD0-1CD2 1CD4-1CFA 1D00-1F15 1F18-1F1D 1F20-1F45 1F48-1F4D 1F50-1F57 1F59 1F5B 1F5D
		1F5F-1F7D 1F80-1FB4 1FB6-1FBC 1FBE 1FC2-1FC4 1FC6-1FCC 1FD0-1FD3 1FD6-1FDB 1FE0-1FEC 1FF2-1FF4 1FF6-1FFC
		203F-2040 2054 2070-2071 2074-2079 207F-2089 2090-209C 20D0-20F0 2102 2107 210A-2113 2115 2119-211D 2124 2126
		2128 212A-212D 212F-2139 213C-213F 2145-2149 214E 2150-2189 2460-249B 24EA-24FF 2776-2793 2C00-2CE4 2CEB-2CF3
		2CFD 2D00-2D25 2D27 2D2D 2D30-2D67 2D6F 2D7F-2D96 2DA0-2DA6 2DA8-2DAE 2DB0-2DB6 2DB8-2DBE 2DC0-2DC6 2DC8-2DCE
		2DD0-2DD6 2DD8-2DDE 2DE0-2DFF 2E2F 3005-3007 3021-302F 3031-3035 3038-303C 3041-3096 3099-309A 309D-309F
		30A1-30FA 30FC-30FF 3105-312F 3131-318E 3192-3195 31A0-31BF 31F0-31FF 3220-3229 3248-324F 3251-325F 3280-3289
		32B1-32BF 3400-4DBF 4E00-A48C A4D0-A4FD A500-A60C A610-A62B A640-A672 A674-A67D A67F-A6F1 A717-A71F A722-A788
		A78B-A7DC A7F1-A827 A82C A830-A835 A840-A873 A880-A8C5 A8D0-A8D9 A8E0-A8F7 A8FB A8FD-A92D A930-A953 A960-A97C
		A980-A9C0 A9CF-A9D9 A9E0-A9FE AA00-AA36 AA40-AA4D AA50-AA59 AA60-AA76 AA7A-AAC2 AADB-AADD AAE0-AAEF AAF2-AAF6
		AB01-AB06 AB09-AB0E AB11-AB16 AB20-AB26 AB28-AB2E AB30-AB5A AB5C-AB69 AB70-ABEA ABEC-ABED ABF0-ABF9 AC00-D7A3
		D7B0-D7C6 D7CB-D7FB F900-FA6D FA70-FAD9 FB00-FB06 FB13-FB17 FB1D-FB28 FB2A-FB36 FB38-FB3C FB3E FB40-FB41
		FB43-FB44 FB46-FBB1 FBD3-FD3D FD50-FD8F FD92-FDC7 FDF0-FDFB FE00-FE0F FE20-FE2F FE33-FE34 FE4D-FE4F FE70-FE74
		FE76-FEFC FF10-FF19 FF21-FF3A FF3F FF41-FF5A FF66-FFBE FFC2-FFC7 FFCA-FFCF FFD2-FFD7 FFDA-FFDC 10000-1000B
		1000D-10026 10028-1003A 1003C-1003D 1003F-1004D 10050-1005D 10080-100FA 10107-10133 10140-10178 1018A-1018B
		101FD 10280-1029C 102A0-102D0 102E0-102FB 10300-10323 1032D-1034A 10350-1037A 10380-1039D 103A0-103C3
		103C8-103CF 103D1-103D5 10400-1049D 104A0-104A9 104B0-104D3 104D8-104FB 10500-10527 10530-10563 10570-1057A
		1057C-1058A 1058C-10592 10594-10595 10597-105A1 105A3-105B1 105B3-105B9 105BB-105BC 105C0-105F3 10600-10736
		10740-10755 10760-10767 10780-10785 10787-107B0 107B2-107BA 10800-10805 10808 1080A-10835 10837-10838 1083C
		1083F-10855 10858-10876 10879-1089E 108A7-108AF 108E0-108F2 108F4-108F5 108FB-1091B 10920-10939 10940-10959
		10980-109B7 109BC-109CF 109D2-10A03 10A05-10A06 10A0C-10A13 10A15-10A17 10A19-10A35 10A38-10A3A 10A3F-10A48
		10A60-10A7E 10A80-10A9F 10AC0-10AC7 10AC9-10AE6 10AEB-10AEF 10B00-10B35 10B40-10B55 10B58-10B72 10B78-10B91
		10BA9-10BAF 10C00-10C48 10C80-10CB2 10CC0-10CF2 10CFA-10D27 10D30-10D39 10D40-10D65 10D69-10D6D 10D6F-10D85
		10E60-10E7E 10E80-10EA9 10EAB-10EAC 10EB0-10EB1 10EC2-10EC7 10EFA-10F27 10F30-10F54 10F70-10F85 10FB0-10FCB
		10FE0-10FF6 11000-11046 11052-11075 1107F-110BA 110C2 110D0-110E8 110F0-110F9 11100-11134 11136-1113F
		11144-11147 11150-11173 11176 11180-111C4 111C9-111CC 111CE-111DA 111DC 111E1-111F4 11200-11211 11213-11237
		1123E-11241 11280-11286 11288 1128A-1128D 1128F-1129D 1129F-112A8 112B0-112EA 112F0-112F9 11300-11303
		11305-1130C 1130F-11310 11313-11328 1132A-11330 11332-11333 11335-11339 1133B-11344 11347-11348 1134B-1134D
		11350 11357 1135D-11363 11366-1136C 11370-11374 11380-11389 1138B 1138E 11390-113B5 113B7-113C0 113C2 113C5
		113C7-113CA 113CC-113D3 113E1-113E2 11400-1144A 11450-11459 1145E-11461 11480-114C5 114C7 114D0-114D9
		11580-115B5 115B8-115C0 115D8-115DD 11600-11640 11644 11650-11659 11680-116B8 116C0-116C9 116D0-116E3
		11700-1171A 1171D-1172B 11730-1173B 11740-11746 11800-1183A 118A0-118F2 118FF-11906 11909 1190C-11913
		11915-11916 11918-11935 11937-11938 1193B-11943 11950-11959 119A0-119A7 119AA-119D7 119DA-119E1 119E3-119E4
		11A00-11A3E 11A47 11A50-11A99 11A9D 11AB0-11AF8 11B60-11B67 11BC0-11BE0 11BF0-11BF9 11C00-11C08 11C0A-11C36
		11C38-11C40 11C50-11C6C 11C72-11C8F 11C92-11CA7 11CA9-11CB6 11D00-11D06 11D08-11D09 11D0B-11D36 11D3A
		11D3C-11D3D 11D3F-11D47 11D50-11D59 11D60-11D65 11D67-11D68 11D6A-11D8E 11D90-11D91 11D93-11D98 11DA0-11DA9
		11DB0-11DDB 11DE0-11DE9 11EE0-11EF6 11F00-11F10 11F12-11F3A 11F3E-11F42 11F50-11F5A 11FB0 11FC0-11FD4
		12000-12399 12400-1246E 12480-12543 12F90-12FF0 13000-1342F 13440-13455 13460-143FA 14400-14646 16100-16139
		16800-16A38 16A40-16A5E 16A60-16A69 16A70-16ABE 16AC0-16AC9 16AD0-16AED 16AF0-16AF4 16B00-16B36 16B40-16B43
		16B50-16B59 16B5B-16B61 16B63-16B77 16B7D-16B8F 16D40-16D6C 16D70-16D79 16E40-16E96 16EA0-16EB8 16EBB-16ED3
		16F00-16F4A 16F4F-16F87 16F8F-16F9F 16FE0-16FE1 16FE3-16FE4 16FF0-16FF6 17000-18CD5 18CFF-18D1E 18D80-18DF2
		1AFF0-1AFF3 1AFF5-1AFFB 1AFFD-1AFFE 1B000-1B122 1B132 1B150-1B152 1B155 1B164-1B167 1B170-1B2FB 1BC00-1BC6A
		1BC70-1BC7C 1BC80-1BC88 1BC90-1BC99 1BC9D-1BC9E 1CCF0-1CCF9 1CF00-1CF2D 1CF30-1CF46 1D165-1D169 1D16D-1D172
		1D17B-1D182 1D185-1D18B 1D1AA-1D1AD 1D242-1D244 1D2C0-1D2D3 1D2E0-1D2F3 1D360-1D378 1D400-1D454 1D456-1D49C
		1D49E-1D49F 1D4A2 1D4A5-1D4A6 1D4A9-1D4AC 1D4AE-1D4B9 1D4BB 1D4BD-1D4C3 1D4C5-1D505 1D507-1D50A 1D50D-1D514
		1D516-1D51C 1D51E-1D539 1D53B-1D53E 1D540-1D544 1D546 1D54A-1D550 1D552-1D6A5 1D6A8-1D6C0 1D6C2-1D6DA
		1D6DC-1D6FA 1D6FC-1D714 1D716-1D734 1D736-1D74E 1D750-1D76E 1D770-1D788 1D78A-1D7A8 1D7AA-1D7C2 1D7C4-1D7CB
		1D7CE-1D7FF 1DA00-1DA36 1DA3B-1DA6C 1DA75 1DA84 1DA9B-1DA9F 1DAA1-1DAAF 1DF00-1DF1E 1DF25-1DF2A 1E000-1E006
		1E008-1E018 1E01B-1E021 1E023-1E024 1E026-1E02A 1E030-1E06D 1E08F 1E100-1E12C 1E130-1E13D 1E140-1E149 1E14E
		1E290-1E2AE 1E2C0-1E2F9 1E4D0-1E4F9 1E5D0-1E5FA 1E6C0-1E6DE 1E6E0-1E6F5 1E6FE-1E6FF 1E7E0-1E7E6 1E7E8-1E7EB
		1E7ED-1E7EE 1E7F0-1E7FE 1E800-1E8C4 1E8C7-1E8D6 1E900-1E94B 1E950-1E959 1EC71-1ECAB 1ECAD-1ECAF 1ECB1-1ECB4
		1ED01-1ED2D 1ED2F-1ED3D 1EE00-1EE03 1EE05-1EE1F 1EE21-1EE22 1EE24 1EE27 1EE29-1EE32 1EE34-1EE37 1EE39 1EE3B
		1EE42 1EE47 1EE49 1EE4B 1EE4D-1EE4F 1EE51-1EE52 1EE54 1EE57 1EE59 1EE5B 1EE5D 1EE5F 1EE61-1EE62 1EE64
		1EE67-1EE6A 1EE6C-1EE72 1EE74-1EE77 1EE79-1EE7C 1EE7E 1EE80-1EE89 1EE8B-1EE9B 1EEA1-1EEA3 1EEA5-1EEA9
		1EEAB-1EEBB 1F100-1F10C 1FBF0-1FBF9 20000-2A6DF 2A700-2B81D 2B820-2CEAD 2CEB0-2EBE0 2EBF0-2EE5D 2F800-2FA1D
		30000-3134A 31350-33479 E0100-E01EF
	]],
}
fold_ranges = {
	consecutive = [[
		C0-D6:E0 D8-DE:F8 189-18A:256 1B1-1B2:28A 388-38A:3AD 38E-38F:3CD 391-3A1:3B1 3A3-3AB:3C3 3FD-3FF:37B
		400-40F:450 410-42F:430 531-556:561 10A0-10C5:2D00 13F8-13FD:13F0 1C83-1C84:441 1C90-1CBA:10D0 1CBD-1CBF:10FD
		1F08-1F0F:1F00 1F18-1F1D:1F10 1F28-1F2F:1F20 1F38-1F3F:1F30 1F48-1F4D:1F40 1F68-1F6F:1F60 1FB8-1FB9:1FB0
		1FBA-1FBB:1F70 1FC8-1FCB:1F72 1FD8-1FD9:1FD0 1FDA-1FDB:1F76 1FE8-1FE9:1FE0 1FEA-1FEB:1F7A 1FF8-1FF9:1F78
		1FFA-1FFB:1F7C 2160-216F:2170 24B6-24CF:24D0 2C00-2C2F:2C30 2C7E-2C7F:23F AB70-ABBF:13A0 FF21-FF3A:FF41
		10400-10427:10428 104B0-104D3:104D8 10570-1057A:10597 1057C-1058A:105A3 1058C-10592:105B3 10594-10595:105BB
		10C80-10CB2:10CC0 10D50-10D65:10D70 118A0-118BF:118C0 16E40-16E5F:16E60 16EA0-16EB8:16EBB 1E900-1E921:1E922
	]],
	alternating = [[
		100-12E:101 132-136:133 139-147:13A 14A-176:14B 179-17D:17A 182-184:183 1A0-1A4:1A1 1B3-1B5:1B4 1CB-1DB:1CC
		1DE-1EE:1DF 1F2-1F4:1F3 1F8-21E:1F9 222-232:223 246-24E:247 370-372:371 3D8-3EE:3D9 460-480:461 48A-4BE:48B
		4C1-4CD:4C2 4D0-52E:4D1 1E00-1E94:1E01 1EA0-1EFE:1EA1 1F59-1F5F:1F51 2C67-2C6B:2C68 2C80-2CE2:2C81
		2CEB-2CED:2CEC A640-A66C:A641 A680-A69A:A681 A722-A72E:A723 A732-A76E:A733 A779-A77B:A77A A77E-A786:A77F
		A790-A792:A791 A796-A7A8:A797 A7B4-A7C2:A7B5 A7C7-A7C9:A7C8 A7CC-A7DA:A7CD
	]],
	exceptions = [[
		B5:μ DF:ss 130:i̇ 149:ʼn 178:ÿ 17F:s 181:ɓ 186:ɔ 187:ƈ 18B:ƌ 18E:ǝ 18F:ə 190:ɛ 191:ƒ 193:ɠ 194:ɣ
		196:ɩ 197:ɨ 198:ƙ 19C:ɯ 19D:ɲ 19F:ɵ 1A6:ʀ 1A7:ƨ 1A9:ʃ 1AC:ƭ 1AE:ʈ 1AF:ư 1B7:ʒ 1B8:ƹ 1BC:ƽ 1C4:ǆ
		1C5:ǆ 1C7:ǉ 1C8:ǉ 1CA:ǌ 1F0:ǰ 1F1:ǳ 1F6:ƕ 1F7:ƿ 220:ƞ 23A:ⱥ 23B:ȼ 23D:ƚ 23E:ⱦ 241:ɂ 243:ƀ
		244:ʉ 245:ʌ 345:ι 376:ͷ 37F:ϳ 386:ά 38C:ό 390:ΐ 3B0:ΰ 3C2:σ 3CF:ϗ 3D0:β 3D1:θ 3D5:φ
		3D6:π 3F0:κ 3F1:ρ 3F4:θ 3F5:ε 3F7:ϸ 3F9:ϲ 3FA:ϻ 4C0:ӏ 587:եւ 10C7:ⴧ 10CD:ⴭ 1C80:в 1C81:д
		1C82:о 1C85:т 1C86:ъ 1C87:ѣ 1C88:ꙋ 1C89:ᲊ 1E96:ẖ 1E97:ẗ 1E98:ẘ 1E99:ẙ 1E9A:aʾ 1E9B:ṡ 1E9E:ss
		1F50:ὐ 1F52:ὒ 1F54:ὔ 1F56:ὖ 1F80:ἀι 1F81:ἁι 1F82:ἂι 1F83:ἃι 1F84:ἄι 1F85:ἅι
		1F86:ἆι 1F87:ἇι 1F88:ἀι 1F89:ἁι 1F8A:ἂι 1F8B:ἃι 1F8C:ἄι 1F8D:ἅι 1F8E:ἆι 1F8F:ἇι
		1F90:ἠι 1F91:ἡι 1F92:ἢι 1F93:ἣι 1F94:ἤι 1F95:ἥι 1F96:ἦι 1F97:ἧι 1F98:ἠι 1F99:ἡι
		1F9A:ἢι 1F9B:ἣι 1F9C:ἤι 1F9D:ἥι 1F9E:ἦι 1F9F:ἧι 1FA0:ὠι 1FA1:ὡι 1FA2:ὢι 1FA3:ὣι
		1FA4:ὤι 1FA5:ὥι 1FA6:ὦι 1FA7:ὧι 1FA8:ὠι 1FA9:ὡι 1FAA:ὢι 1FAB:ὣι 1FAC:ὤι 1FAD:ὥι
		1FAE:ὦι 1FAF:ὧι 1FB2:ὰι 1FB3:αι 1FB4:άι 1FB6:ᾶ 1FB7:ᾶι 1FBC:αι 1FBE:ι 1FC2:ὴι
		1FC3:ηι 1FC4:ήι 1FC6:ῆ 1FC7:ῆι 1FCC:ηι 1FD2:ῒ 1FD3:ΐ 1FD6:ῖ 1FD7:ῗ 1FE2:ῢ
		1FE3:ΰ 1FE4:ῤ 1FE6:ῦ 1FE7:ῧ 1FEC:ῥ 1FF2:ὼι 1FF3:ωι 1FF4:ώι 1FF6:ῶ 1FF7:ῶι
		1FFC:ωι 2126:ω 212A:k 212B:å 2132:ⅎ 2183:ↄ 2C60:ⱡ 2C62:ɫ 2C63:ᵽ 2C64:ɽ 2C6D:ɑ 2C6E:ɱ 2C6F:ɐ
		2C70:ɒ 2C72:ⱳ 2C75:ⱶ 2CF2:ⳳ A77D:ᵹ A78B:ꞌ A78D:ɥ A7AA:ɦ A7AB:ɜ A7AC:ɡ A7AD:ɬ A7AE:ɪ A7B0:ʞ
		A7B1:ʇ A7B2:ʝ A7B3:ꭓ A7C4:ꞔ A7C5:ʂ A7C6:ᶎ A7CB:ɤ A7DC:ƛ A7F5:ꟶ FB00:ff FB01:fi FB02:fl FB03:ffi
		FB04:ffl FB05:st FB06:st FB13:մն FB14:մե FB15:մի FB16:վն FB17:մխ
	]],
}

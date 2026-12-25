local math_floor = math.floor
local string_gsub = string.gsub
local draw_WordBox = draw.WordBox

local EDITOR = {
	UseValidator = true,
	Validator = CPULib.Validate,
	E2HelperCategory = "ZASM", -- As an override, makes GPU and SPU use the ZCPU helper too
}

-- CPU hint box
function EDITOR:Think()
	local caret = self:CursorToCaret()
	local row = self.Rows[caret[1]]
	local hover = self.DebugHover

	if hover and hover.row == row and hover.line == caret[1] and hover.byte == caret[2] then
		return
	end

	local start, word = self:getWordStart(caret, true)
	self.DebugHover = { row = row, line = caret[1], byte = caret[2], word = word, start = start[2] }

	if hover and hover.line == caret[1] and hover.start == start[2] and hover.word == word then
		return
	end

	self.CurrentVarValue = nil

	if word then
		timer.Simple(0.3, function()
			if not IsValid(self) then
				return
			end

			local current = self.DebugHover

			if current and current.line == start[1] and current.start == start[2] and current.word == word then
				self.CurrentVarValue = { start, word }
			end
		end)
	end
end

local colors = {
	["normal"] = { Color(255, 255, 136), false },
	["opcode"] = { Color(255, 136, 0), false },
	["comment"] = { Color(128, 128, 128), false },
	["register"] = { Color(255, 255, 136), false },
	["number"] = { Color(232, 232, 0), false },
	["string"] = { Color(255, 136, 136), false },
	["filename"] = { Color(232, 232, 232), false },
	["label"] = { Color(255, 255, 176), false },
	["keyword"] = { Color(255, 136, 0), false },
	["memref"] = { Color(232, 232, 0), false },
	["pmacro"] = { Color(136, 136, 255), false },
	["error"] = { Color(240, 96, 96), false },
	--		["compare"]  = { Color(255, 186,  40), true},
}

-- Build lookup table for opcodes
local opcode_table = {}

for k, v in pairs(CPULib.InstructionTable) do
	if v.Mnemonic ~= "RESERVED" then
		opcode_table[v.Mnemonic] = true
	end
end

local function remove_instructions(indexes)
	for _, v in ipairs(indexes) do
		opcode_table[CPULib.InstructionTable[v].Mnemonic] = nil
	end
end

local function create_instructions(indexes)
	for _, v in ipairs(indexes) do
		local inst = CPULib.InstructionTable[v]

		if inst.Mnemonic ~= "RESERVED" then
			opcode_table[inst.Mnemonic] = true
		end
	end
end

table.insert(CPULib.RemoveInstructionHooks, remove_instructions)
table.insert(CPULib.CreateInstructionHooks, create_instructions)

-- Build lookup table for keywords
local keywords_list = {
	"GOTO", "FOR", "IF", "ELSE", "WHILE", "DO", "SWITCH", "CASE", "CONST", "RETURN", "BREAK",
	"CONTINUE", "EXPORT", "INLINE", "FORWARD", "REGISTER", "DB", "ALLOC", "SCALAR", "VECTOR1F",
	"VECTOR2F", "UV", "VECTOR3F", "VECTOR4F", "COLOR", "VEC1F", "VEC2F", "VEC3F", "VEC4F", "MATRIX",
	"STRING", "DB", "DEFINE", "CODE", "DATA", "ORG", "OFFSET", "INT48", "FLOAT", "CHAR", "VOID",
	"INT", "FLOAT", "CHAR", "VOID", "PRESERVE", "ZAP", "STRUCT", "VECTOR"
}

EDITOR.keywordsTable = {}
local keywords_table = EDITOR.keywordsTable

for k, v in pairs(keywords_list) do
	keywords_table[v] = true
end

-- For checking the keywords to remove structs in the editor.
EDITOR.keywordsTableOriginal = table.Copy(keywords_table)

-- Build lookup table for registers
local registers_table = {
	EAX = true, EBX = true, ECX = true, EDX = true, ESI = true, EDI = true,
	ESP = true, EBP = true, CS = true, SS = true, DS = true, ES = true, GS = true,
	FS = true, KS = true, LS = true
}

for reg = 0, 31 do
	registers_table["R" .. reg] = true
end

for port = 0, 1023 do
	registers_table["PORT" .. port] = true
end

-- Build lookup table for macros
local macro_table = {
	["PRAGMA"] = true,
	["INCLUDE"] = true,
	["#INCLUDE##"] = true,
	["DEFINE"] = true,
	["IFDEF"] = true,
	["IFNDEF"] = true,
	["ENDIF"] = true,
	["ELSE"] = true,
	["UNDEF"] = true,
}

function EDITOR:CommentSelection(removecomment)
	local start = self:MakeSelection(self:Selection())
	local text = self:GetSelection()

	if removecomment then
		text = string.sub(string_gsub("\n" .. text, "\n//", "\n"), 2)
	else
		text = "//" .. string_gsub(text, "\n", "\n//")
	end

	self:SetSelection(text)
	return { start, self:CopyPosition(self.Caret) }
end

function EDITOR:BlockCommentSelection(removecomment)
	local start = self:MakeSelection(self:Selection())
	local text = self:GetSelection()

	if removecomment then
		text = string_gsub(text, "^/%*(.*)%*/$", "%1")
	else
		text = "/*" .. text .. "*/"
	end

	self:SetSelection(text)
	return { start, self:CopyPosition(self.Caret) }
end

function EDITOR:ShowContextHelp(word)
	E2Helper.Show()

	if E2Helper.Modes then
		E2Helper:SetMode("ZASM")
	else
		E2Helper.UseCPU(self:GetParent().EditorType)
	end

	E2Helper.Show(word)
end

function EDITOR.ScanLine(text, state)
	if string.find(text, state and "*/" or "/*", 1, true) then
		return false
	end

	return state
end

function EDITOR:SyntaxColorLine(row)
	local cols = {}

	self:ResetTokenizer(row)
	self:NextCharacter()

	if self.blockcomment then
		self.blockcomment = not self:ReadUntil("*/")
		cols[#cols + 1] = { self.tokendata, colors.comment, "comment" }
	end

	-- Remember the last token to prevent structs from being highlighted.
	local previous_token = ""

	while self.character do
		local tokenname = ""
		self.tokendata = ""

		self:NextPattern("%s*")

		if not self.character then
			cols[#cols + 1] = { self.tokendata, colors.normal, "normal" }
			break
		end

		if self:NextPattern("^[a-zA-Z0-9_@.]+:") then
			tokenname = "label"
		elseif self:NextPattern("^[a-zA-Z0-9_@.]+") then
			local sstr = string.upper(WireLib.Trim(self.tokendata))

			if opcode_table[sstr] then
				tokenname = "opcode"
			elseif registers_table[sstr] then
				tokenname = "register"
			elseif keywords_table[sstr] and (previous_token ~= "STRUCT") then -- Default to number/normal if it's declaring a struct.
				tokenname = "keyword"
			elseif tonumber(self.tokendata) then
				tokenname = "number"
			else
				tokenname = "normal"
			end

			previous_token = sstr
		elseif self.character == "'" or self.character == "\"" then
			local delimiter = self.character
			self:NextCharacter()
			tokenname = self:ReadUntil(delimiter, true) and "string" or "error"
		elseif self:NextPattern("^//.*$") then
			tokenname = "comment"
		elseif self:NextPattern("^/%*") then
			self.blockcomment = not self:ReadUntil("*/")
			tokenname = "comment"

		elseif self.character == "#" then
			self:NextCharacter()

			if self:NextPattern("include%s+<") then
				cols[#cols + 1] = { string.sub(self.tokendata, 1, -2), colors.pmacro, "pmacro" }

				self.tokendata = "<"

				if self:NextPattern("^[a-zA-Z0-9_/\\]+%.txt>") then
					tokenname = "filename"
				else
					self:NextPattern(".*$")
					tokenname = "normal"
				end
			elseif self:NextPattern("include%s+\"") then
				cols[#cols + 1] = { string.sub(self.tokendata, 1, -2), colors.pmacro, "pmacro" }

				self.tokendata = "\""

				if self:NextPattern("^[a-zA-Z0-9_/\\]+%.txt\"") then
					tokenname = "filename"
				else
					self:NextPattern(".*$")
					tokenname = "normal"
				end
			elseif self:NextPattern("^[a-zA-Z0-9_@.#]+") then
				local sstr = string.sub(string.upper(WireLib.Trim(self.tokendata)), 2)

				if macro_table[sstr] then
					self:NextPattern(".*$")
					tokenname = "pmacro"
				else
					tokenname = "memref"
				end
			else
				tokenname = "memref"
			end
		elseif self.character == "[" or self.character == "]" then
			self:NextCharacter()
			tokenname = "memref"
		elseif self:NextPattern("^[\128-\255]+") then
			tokenname = "normal"
		else
			self:NextCharacter()
			tokenname = "normal"
		end

		local color = colors[tokenname]

		if #cols > 0 and color == cols[#cols][2] then
			cols[#cols][1] = cols[#cols][1] .. self.tokendata
		else
			cols[#cols + 1] = { self.tokendata, color, tokenname }
		end
	end

	return cols
end

function EDITOR:PopulateMenu(menu)
	if not self.chosenfile then
		return
	end

	menu:AddSpacer()

	local caret_pos = self:CursorToCaret()
	local is_breakpoint_set = CPULib.GetDebugBreakpoint(self.chosenfile, caret_pos)

	if not is_breakpoint_set then
		menu:AddOption("Add Breakpoint", function()
			CPULib.SetDebugBreakpoint(self.chosenfile, caret_pos, true)
		end)
		--				menu:AddOption( "Add Conditional Breakpoint", function()
		--					Derma_StringRequestNoBlur( "Add Conditional Breakpoint", "456", "123",
		--					function( strTextOut )
		--						CPULib.SetDebugBreakpoint( caretPos, strTextOut )
		--					end )
		--				end)
	else
		menu:AddOption("Remove Breakpoint", function()
			CPULib.SetDebugBreakpoint(self.chosenfile, caret_pos)
		end)
	end

	menu:AddOption("Display line using IP", function()
		CPULib.Debugger.PreferredTracker = "IP"
		CPULib.Debugger.PreferredTrackerFriendlyName = "IP"
	end)

	menu:AddOption("Display line using CS:IP", function()
		CPULib.Debugger.PreferredTracker = "CSIP"
		CPULib.Debugger.PreferredTrackerFriendlyName = "CS:IP"
	end)

	menu:AddOption("Display line using PHYS IP", function()
		CPULib.Debugger.PreferredTracker = "PHYSIP"
		CPULib.Debugger.PreferredTrackerFriendlyName = "PHYS IP"
	end)

	if CPULib.Debugger.FollowTracker then
		menu:AddOption("Don't follow the displayed line", function()
			CPULib.Debugger.FollowTracker = false
		end)
	else
		menu:AddOption("Follow the displayed line", function()
			CPULib.Debugger.FollowTracker = true
		end)
	end
end

function EDITOR:Paint()
	-- Paint CPU debug hints
	if self.CurrentVarValue then
		local pos = self.CurrentVarValue[1]
		local x, y = self:TextX(pos[1], pos[2]), (pos[1] - 1 - self.Scroll[1]) * self.FontHeight
		local txt = CPULib.GetDebugPopupText(self.CurrentVarValue[2])

		if txt then
			draw_WordBox(2, x, y, txt, "E2SmallFont", Color(0, 0, 0, 255), Color(255, 255, 255, 255))
		end
	end

	if CPULib.DebuggerAttached then
		local debug_window_text = CPULib.GetDebugWindowText()

		for k, v in ipairs(debug_window_text) do
			if v ~= "" then
				local y = (k % 24)
				local x = 15 * (1 + math_floor(#debug_window_text / 24) - math_floor(k / 24))

				draw_WordBox(2, self:GetWide() - self.FontWidth * x, self.FontHeight * (-1 + y), v, "E2SmallFont", Color(0, 0, 0, 255), Color(255, 255, 255, 255))
			end
		end
	end
end

WireTextEditor.Modes.ZCPU = EDITOR
WireTextEditor.Modes.ZGPU = EDITOR

local ZSPU = {
	UseSoundBrowser = true
}

-- Proxy everything else from the ZCPU editor.
local zspu_meta = {
	__index = function(self, key) return EDITOR[key] end
}

setmetatable(ZSPU, zspu_meta)

WireTextEditor.Modes.ZSPU = ZSPU

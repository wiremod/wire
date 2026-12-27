local string_gsub = string.gsub

local EDITOR = {
	UseValidator = true,
	Validator = function(editor, source, file)
		return E2Lib.Validate(source)
	end,
	UseSoundBrowser = true,
}

local function is_type(tp)
	return wire_expression_types[string.upper(tp)] or tp == "number"
end

-- keywords[name][nextchar ~= "("]
local keywords = {
	-- keywords that can be followed by a "(":
	["if"] = { [true] = true, [false] = true },
	["elseif"] = { [true] = true, [false] = true },
	["while"] = { [true] = true, [false] = true },
	["for"] = { [true] = true, [false] = true },
	["foreach"] = { [true] = true, [false] = true },
	["switch"] = { [true] = true, [false] = true },
	["case"] = { [true] = true, [false] = true },
	["default"] = { [true] = true, [false] = true },
	["catch"] = { [true] = true, [false] = true },
	["function"] = { [true] = true, [false] = true },
	["return"] = { [true] = true, [false] = true },

	-- keywords that cannot be followed by a "(":
	["else"] = { [true] = true },
	["break"] = { [true] = true },
	["continue"] = { [true] = true },
	["local"] = { [true] = true },
	["let"] = { [true] = true },
	["const"] = { [true] = true },
	["try"] = { [true] = true },
	["do"] = { [true] = true },
	["event"] = { [true] = true },
	["#include"] = { [true] = true }
}

EDITOR.Keywords = keywords

-- fallback for nonexistant entries:
setmetatable(keywords, { __index = function(tbl, index) return {} end })

-- Highlight modes
local FULL = 0       -- Entire thing is yellow
local VARS = 1 -- Directive yellow + Rest are green/variable + Orange types
local PARTIAL = 2       -- Directive yellow + lowercase yellow, uppercase variable
local PARAMETERS = 3

local directives = {
	["@name"] = FULL,
	["@model"] = FULL,
	["@inputs"] = VARS,
	["@outputs"] = VARS,
	["@persist"] = VARS,
	["@trigger"] = PARTIAL,
	["@autoupdate"] = PARTIAL,
	["@strict"] = PARTIAL
}

local colors = {
	["directive"] = { Color(240, 240, 160), false }, -- yellow
	["number"] = { Color(240, 160, 160), false }, -- light red
	["function"] = { Color(160, 160, 240), false }, -- blue
	["notfound"] = { Color(240, 96, 96), false }, -- dark red
	["variable"] = { Color(160, 240, 160), false }, -- light green
	["string"] = { Color(128, 128, 128), false }, -- grey
	["keyword"] = { Color(160, 240, 240), false }, -- turquoise
	["operator"] = { Color(224, 224, 224), false }, -- white
	["comment"] = { Color(128, 128, 128), false }, -- grey
	["ppcommand"] = { Color(240, 96, 240), false }, -- purple
	["ppcommandargs"] = { Color(128, 128, 128), false }, -- same as comment
	["typename"] = { Color(240, 160, 96), false }, -- orange
	["constant"] = { Color(240, 160, 240), false }, -- pink
	["userfunction"] = { Color(102, 122, 102), false }, -- dark grayish-green
	["eventname"] = { Color(74, 194, 116), false }, -- green
	["background"] = { Color(32, 32, 32), false } -- dark-grey
}

function EDITOR:GetSyntaxColor(name)
	return colors[name][1]
end

function EDITOR:SetSyntaxColor(colorname, colr)
	if not colors[colorname] then
		return
	end

	colors[colorname][1] = colr
end

-- cols[n] = { tokendata, color }
local cols = {}
local lastcol

local function add_token(tokenname, tokendata)
	if tokendata == "" then
		return
	end

	local color = colors[tokenname]

	if lastcol and color == lastcol[2] then
		lastcol[1] = lastcol[1] .. tokendata
	else
		cols[#cols + 1] = { tokendata, color, tokenname }
		lastcol = cols[#cols]
	end
end

local function accept_ident(self)
	return self:NextPattern("^[A-Z][a-zA-Z0-9_]*") or self:NextPattern("^_")
end

local function add_optional(self, pattern, name)
	local token = self:SkipPattern(pattern)

	if token then
		add_token(name, token)
	end
end

function EDITOR:CommentSelection(removecomment)
	local mode = self:GetParent().BlockCommentStyleConVar:GetInt()

	if mode == 1 then
		return self:DoAction("BlockCommentSelection", removecomment)
	end

	local start = self:MakeSelection(self:Selection())
	local text = self:GetSelection()

	if mode == 0 then
		if removecomment then
			text = string_gsub(text, "^#%[\n(.*)\n%]#$", "%1")
		else
			text = "#[\n" .. text .. "\n]#"
		end
	elseif mode == 2 then
		if removecomment then
			text = string.sub(string_gsub("\n" .. text, "\n#", "\n"), 2)
		else
			text = "#" .. string_gsub(text, "\n", "\n#")
		end
	else
		ErrorNoHalt("Invalid block comment style")
		return
	end

	self:SetSelection(text)

	return { start, self:CopyPosition(self.Caret) }
end

function EDITOR:BlockCommentSelection(removecomment)
	local start = self:MakeSelection(self:Selection())
	local text = self:GetSelection()

	if removecomment then
		text = string_gsub(text, "^#%[(.*)%]#$", "%1")
	else
		text = "#[" .. text .. "]#"
	end

	self:SetSelection(text)

	return { start, self:CopyPosition(self.Caret) }
end

function EDITOR:ShowContextHelp(word)
	E2Helper.Show()
	E2Helper.UseE2(self:GetParent().EditorType)
	E2Helper.Show(word)
end

-- Look for potential declarations without tokenizing calls or anonymous functions.
local function has_named_function(text)
	local pos = string.find(text, "function", 1, true)
	return pos and string.find(text, "function%s+[a-z]", pos)
end

-- Use the full tokenizer for declarations and ambiguous delimiters.
function EDITOR.ScanLine(text, state)
	if has_named_function(text) then
		return false
	end

	if state == "comment" then
		if string.find(text, "]#", 1, true) then
			return false
		end

		return state
	end

	if state == "string" then
		if string.find(text, "\"", 1, true) then
			return false
		end

		return state
	end

	if string.find(text, "#[", 1, true) then
		return false
	end

	local quote = string.find(text, "\"", 1, true)

	if not quote then
		return
	end

	if string.find(text, "[\\@]") or string.find(text, "#include", 1, true) then
		return false
	end

	local comment = string.find(text, "#", 1, true)

	while quote and (not comment or quote < comment) do
		local closing = string.find(text, "\"", quote + 1, true)

		if not closing or (comment and closing > comment) then
			return false
		end

		quote = string.find(text, "\"", closing + 1, true)
	end
end

function EDITOR:InvalidateSyntax(old_first, old_last, removed, parts, inserted)
	local before = has_named_function(old_first) or has_named_function(old_last)
	local after = has_named_function(parts[1]) or has_named_function(parts[#parts])
	local changed = has_named_function(removed) or has_named_function(inserted)
	local delimiters = "[#%[%]\\\"\n]"
	local state_changed = self.PaintRows.has_declarations and (string.find(removed, delimiters) or string.find(inserted, delimiters))

	if before or after or changed or state_changed then
		self.LocalFunctions = {}
		self.PaintRows = {}
	end
end

local function read_function(self, row)
	local result = self:SkipPattern("[a-z][a-zA-Z0-9_]*%s+%f[a-z]")

	if result then
		local name, spaces = string.match(result, "^(%S+)(%s+)$")
		add_token((is_type(name) or name == "void") and "typename" or "notfound", name)
		add_token("operator", spaces)
	end

	local receiver = self:SkipPattern("[a-z][a-zA-Z0-9_]*%s*:%s*%f[a-z]")

	if receiver then
		local name, colon = string.match(receiver, "^([%w_]+)(.*)$")
		add_token(is_type(name) and "typename" or "notfound", name)
		add_token("operator", colon)
	end

	local name = self:SkipPattern("[a-z][a-zA-Z0-9_]*")

	if name then
		add_token("userfunction", name)

		if not wire_expression2_funclist[name] then
			self.LocalFunctions[name] = row
		end
	end
end

local function read_signature(self, row, keyword)
	if keyword == "function" and self.character ~= "(" then
		read_function(self, row)
	elseif keyword == "event" then
		add_optional(self, "[%w_]+", "eventname")
	end

	add_optional(self, "%s+", "operator")

	if self.character == "(" then
		return PARAMETERS
	end
end

function EDITOR:SyntaxColorLine(row)
	cols, lastcol = {}, nil

	self:ResetTokenizer(row)
	self:NextCharacter()

	-- Editing a multiline comment or string can expose a previously hidden declaration.
	if not self.PaintRows.has_declarations and has_named_function(self.line) then
		self.PaintRows.has_declarations = true
	end

	local highlightmode = nil

	if self.blockcomment then
		self.blockcomment = not self:ReadUntil("]#", true)
		add_token("comment", self.tokendata)
	elseif self.multilinestring then
		self.multilinestring = not self:ReadUntil("\"", true)
		add_token("string", self.tokendata)

	elseif self:NextPattern("^@%S*") then
		highlightmode = directives[self.tokendata]

		-- check for unknown directives
		if not highlightmode then
			return {
				{ "@", colors.directive },
				{ string.sub(self.line, 2), colors.notfound }
			}
		end

		-- check for plain text directives
		if highlightmode == FULL then
			return { { self.line, colors.directive } }
		end

		-- parse the rest like regular code
		cols = { { self.tokendata, colors.directive } }
	end

	while self.character do
		local tokenname = ""
		self.tokendata = ""

		-- eat all spaces
		local spaces = self:SkipPattern("%s*")

		if spaces then
			add_token("operator", spaces)
		end

		if not self.character then
			break
		end

		-- eat next token
		if self:NextPattern("^_[A-Z][A-Z_0-9]*") then
			tokenname = wire_expression2_constants[self.tokendata] ~= nil and "constant" or "notfound"

		elseif self.character == "0" and self:NextPattern("^0[xb][%w_]*") then
			-- Keep invalid digits in the same literal so 0b102 isn't colored as two numbers.
			local valid = string.find(self.tokendata, "^0x%x+$") or string.find(self.tokendata, "^0b[01]+$")
			tokenname = valid and "number" or "notfound"
		elseif self:NextPattern("^%d+%.?%d*") then
			if not self:NextPattern("^[eE][+-]?%d+") then
				self:NextPattern("^[ijk]%f[^%w_]")
			end

			tokenname = "number"

		elseif self:NextPattern("^[a-z][a-zA-Z0-9_]*") then
			local sstr = self.tokendata

			if highlightmode then
				if highlightmode == PARAMETERS then
					tokenname = (is_type(sstr) or sstr == "void") and "typename" or "notfound"
				elseif highlightmode == VARS and is_type(sstr) then
					tokenname = "typename"
				elseif highlightmode == PARTIAL and (sstr == "all" or sstr == "none") then
					tokenname = "directive"
				else
					tokenname = "notfound"
				end
			else
				-- is this a keyword or a function?
				local keyword = self.character ~= "("
				local trailing = self:SkipPattern("%s*") or ""

				if self.character == "]" then
					-- X[Y,typename]
					tokenname = is_type(sstr) and "typename" or "notfound"
				elseif keywords[sstr][keyword] then
					tokenname = "keyword"
				elseif wire_expression2_funclist[sstr] then
					tokenname = "function"

				elseif self.LocalFunctions[sstr] or self.e2fs_functions[sstr] or self.e2fs_methods[sstr] then
					tokenname = "userfunction"

				else
					tokenname = "notfound"

					local correct_name = wire_expression2_funclist_lowercase[string.lower(sstr)]

					if correct_name then
						self.tokendata = ""

						for i = 1, #sstr do
							local c = string.sub(sstr, i, i)

							if string.sub(correct_name, i, i) == c then
								tokenname = "function"
							else
								tokenname = "notfound"
							end

							if i == #sstr then
								self.tokendata = c
							else
								add_token(tokenname, c)
							end
						end
					end
				end

				add_token(tokenname, self.tokendata)
				add_token("operator", trailing)
				self.tokendata = ""

				if tokenname == "keyword" then
					if sstr == "function" or sstr == "event" or sstr == "catch" or sstr == "foreach" then
						highlightmode = read_signature(self, row, sstr)
					elseif sstr == "return" then
						add_optional(self, "void%f[^%w_]", "typename")
					end
				end
			end

		elseif accept_ident(self) then
			if self.tokendata == "This" and highlightmode ~= PARAMETERS then
				tokenname = "typename"
			else
				tokenname = "variable"
			end
		elseif self.character == "\"" then
			self:NextCharacter()
			self.multilinestring = not self:ReadUntil("\"", true)
			tokenname = "string"
		elseif self.character == "#" then
			self:NextCharacter()

			if self.character == "[" then
				self:NextCharacter()
				self.blockcomment = not self:ReadUntil("]#", true)
				tokenname = "comment"
			end

			if tokenname == "" then

				self:NextPattern("%S*") -- Find the whole word

				if E2Lib.PreProcessor["PP_" .. string.sub(self.tokendata, 2)] then
					-- there is a preprocessor command by that name => mark as such
					add_token("ppcommand", self.tokendata)
					self.tokendata = ""

					self:NextPattern(".*")
					tokenname = "ppcommandargs"
				elseif self.tokendata == "#include" then
					tokenname = "keyword"
				else
					-- eat the rest and mark as a comment
					self:NextPattern(".*")
					tokenname = "comment"
				end

			end
		elseif self:NextPattern("^[\128-\255]+") then
			tokenname = "notfound"
		else
			-- The expression after '=' in foreach and the body use normal highlighting.
			if highlightmode == PARAMETERS and (self.character == "=" or self.character == ")" or self.character == "{") then
				highlightmode = nil
			end

			self:NextCharacter()
			tokenname = "operator"
		end

		add_token(tokenname, self.tokendata)
	end

	return cols
end

WireTextEditor.Modes.E2 = EDITOR

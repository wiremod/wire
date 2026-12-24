local string_gsub = string.gsub

local EDITOR = {
	UseValidator = true,
	Validator = function(editor,source,file)
		return E2Lib.Validate(source)
	end,
	UseSoundBrowser = true,
}

local function is_type(tp)
	return wire_expression_types[string.upper(tp)] or tp == "number"
end

-- keywords[name][nextchar!="("]
local keywords = {
	-- keywords that can be followed by a "(":
	["if"]       = { [true] = true, [false] = true },
	["elseif"]   = { [true] = true, [false] = true },
	["while"]    = { [true] = true, [false] = true },
	["for"]      = { [true] = true, [false] = true },
	["foreach"]  = { [true] = true, [false] = true },
	["switch"] 	 = { [true] = true, [false] = true },
	["case"]     = { [true] = true, [false] = true },
	["default"]  = { [true] = true, [false] = true },
	["catch"]    = { [true] = true, [false] = true },
	["function"] = { [true] = true, [false] = true },

	-- keywords that cannot be followed by a "(":
	["else"]     = { [true] = true },
	["break"]    = { [true] = true },
	["continue"] = { [true] = true },
	["return"] = { [true] = true },
	["local"]  = { [true] = true },
	["let"] = { [true] = true },
	["const"] = { [true] = true },
	["try"]    = { [true] = true },
	["do"] = { [true] = true },
	["event"] = { [true] = true },
	["#include"] = { [true] = true }
}

EDITOR.Keywords = keywords

-- fallback for nonexistant entries:
setmetatable(keywords, { __index=function(tbl,index) return {} end })

-- Directive colors
local FULL = 0       -- Entire thing is yellow
local VARS = 1 -- Directive yellow + Rest are green/variable + Orange types
local PARTIAL = 2       -- Directive yellow + lowercase yellow, uppercase variable

local directives = {
	["@name"]       = FULL,
	["@model"]      = FULL,
	["@inputs"]     = VARS,
	["@outputs"]    = VARS,
	["@persist"]    = VARS,
	["@trigger"]    = PARTIAL,
	["@autoupdate"] = PARTIAL,
	["@strict"]     = PARTIAL
}

local colors = {
	["directive"] = { Color(240, 240, 160), false}, -- yellow
	["number"]    = { Color(240, 160, 160), false}, -- light red
	["function"]  = { Color(160, 160, 240), false}, -- blue
	["notfound"]  = { Color(240,  96,  96), false}, -- dark red
	["variable"]  = { Color(160, 240, 160), false}, -- light green
	["string"]    = { Color(128, 128, 128), false}, -- grey
	["keyword"]   = { Color(160, 240, 240), false}, -- turquoise
	["operator"]  = { Color(224, 224, 224), false}, -- white
	["comment"]   = { Color(128, 128, 128), false}, -- grey
	["ppcommand"] = { Color(240,  96, 240), false}, -- purple
	["ppcommandargs"] = { Color(128, 128, 128), false}, -- same as comment
	["typename"]  = { Color(240, 160,  96), false}, -- orange
	["constant"]  = { Color(240, 160, 240), false}, -- pink
	["userfunction"] = { Color(102, 122, 102), false}, -- dark grayish-green
	["eventname"] = { Color(74, 194, 116), false}, -- green
	["background"] = { Color(32,32,32), false} -- dark-grey
}

function EDITOR:GetSyntaxColor(name)
	return colors[name][1]
end

function EDITOR:SetSyntaxColor( colorname, colr )
	if not colors[colorname] then
		return
	end

	colors[colorname][1] = colr
end

-- cols[n] = { tokendata, color }
local cols = {}
local lastcol

local function add_token(tokenname, tokendata)
	local color = colors[tokenname]

	if tokendata == "" then
		return
	end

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
		self.tokendata = ""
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

-- Use the full tokenizer for declarations and ambiguous delimiters.
function EDITOR.ScanLine(text, state)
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

	if string.find(text, "^%s*function") or string.find(text, "#[", 1, true) then
		return false
	end

	local quote = string.find(text, "\"", 1, true)

	if not quote then
		return
	end

	if string.find(text, "[\\@]") or string.find(text, "^%s*event") or string.find(text, "#include", 1, true) then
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
	local before = string.find(old_first, "^%s*function") or string.find(old_last, "^%s*function")
	local after = string.find(parts[1], "^%s*function") or string.find(parts[#parts], "^%s*function")
	local changed = string.find(removed, "function", 1, true) or string.find(inserted, "function", 1, true)
	local delimiters = "[#%[%]\\\"\n]"

	if before or after or changed or (next(self.LocalFunctions) and (string.find(removed, delimiters) or string.find(inserted, delimiters))) then
		self.LocalFunctions = {}
		self.PaintRows = {}
	end
end

local function read_function(self, row)
	local result = self:SkipPattern("[a-z][a-zA-Z0-9]*%s+%f[a-z]")

	if result then
		local name, spaces = string.match(result, "^(%S+)(%s+)$")
		add_token((is_type(name) or name == "void") and "typename" or "notfound", name)
		add_token("comment", spaces)
	end

	local receiver = self:SkipPattern("([a-z][a-zA-Z0-9]*):%f[a-z]")

	if receiver then
		add_token(is_type(receiver) and "typename" or "notfound", receiver)
		add_token("operator", ":")
	end

	local name = self:SkipPattern("[a-z][a-zA-Z0-9_]*")

	if name then
		add_token("userfunction", name)

		if not wire_expression2_funclist[name] then
			self.LocalFunctions[name] = row
		end
	end
end

local function read_parameters(self)
	if not self:SkipPattern("%(") then
		return
	end

	add_token("operator", "(")

	while self.character and self.character ~= ")" do
		self.tokendata = ""
		add_optional(self, "%s+", "comment")
		add_optional(self, "%.%.%.", "operator")
		add_optional(self, "[^A-Z:%[_)]+", "notfound")

		if self:SkipPattern("%[") then
			add_token("operator", "[")

			while accept_ident(self) do
				add_token("variable", self.tokendata)
				self.tokendata = ""
				add_optional(self, "%s+", "comment")
			end

			add_optional(self, "%]", "operator")
		elseif accept_ident(self) then
			add_token("variable", self.tokendata)
			self.tokendata = ""
		end

		add_optional(self, ":", "operator")
		local name = self:SkipPattern("[a-z][a-zA-Z0-9_]*")

		if name then
			add_token((is_type(name) or name == "void") and "typename" or "notfound", name)
		end

		add_optional(self, "%s+", "comment")
		add_optional(self, ",", "operator")
	end

	add_optional(self, "%)%s*{?", "operator")
end

function EDITOR:SyntaxColorLine(row)
	cols, lastcol = {}, nil

	self:ResetTokenizer(row)
	self:NextCharacter()

	-- 0=name 1=port 2=trigger 3=foreach 4=foreachkey 5=foreachvalue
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
		if highlightmode == 0 then
			return {{ self.line, colors.directive }}
		end

		-- parse the rest like regular code
		cols = {{ self.tokendata, colors.directive }}
	end

	local declaration = self:SkipPattern("%s*function%f[^%w_]") or self:SkipPattern("%s*event%f[^%w_]")

	if declaration then
		add_token("keyword", declaration)
		self.tokendata = ""
		add_optional(self, "%s+", "comment")

		if string.find(declaration, "function", 1, true) then
			read_function(self, row)
		else
			add_optional(self, "[%w_]+", "eventname")
		end

		read_parameters(self)
	end

	local found = self:SkipPattern("(}%s*)")

	if found then
		add_token("operator", found)
		self.tokendata = ""
	end

	local found = self:SkipPattern("(%s*catch)")

	if found then
		add_token("keyword", found)
		self.tokendata = ""
		add_optional(self, "%s*", "comment")

		if self:NextPattern("%(") then
			add_token("operator", self.tokendata)
			self.tokendata = ""
			add_optional(self, "%s*", "comment")

			if accept_ident(self) then
				add_token("variable", self.tokendata)
				self.tokendata = ""
				add_optional(self, "%s*", "comment")

				if self:NextPattern(":") then
					add_token("operator", self.tokendata)
					self.tokendata = ""
					add_optional(self, "%s*", "comment")
					self.tokendata = ""

					if self:NextPattern("[a-z][a-zA-Z0-9_]*") then
						add_token("typename", self.tokendata)
					end
				end
			end
		end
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

		elseif self:NextPattern("^0[xb][0-9A-F]+") then
			tokenname = "number"
		elseif self:NextPattern("^[0-9][0-9.e]*") then
			tokenname = "number"

		elseif self:NextPattern("^[a-z][a-zA-Z0-9_]*") then
			local sstr = self.tokendata

			if highlightmode then
				if highlightmode == 1 and is_type(sstr) then
					tokenname = "typename"
				elseif highlightmode == 2 and (sstr == "all" or sstr == "none") then
					tokenname = "directive"
				elseif (highlightmode == 4 or highlightmode == 5) and is_type(sstr) then
					tokenname = "typename"

					if highlightmode == 5 then
						highlightmode = nil
					end
				else
					tokenname = "notfound"
				end
			else
				-- is this a keyword or a function?
				local char = self.character or ""
				local keyword = char ~= "("

				local spaces = self:SkipPattern("%s*") or ""

				if self.character == "]" then
					-- X[Y,typename]
					tokenname = is_type(sstr) and "typename" or "notfound"
				elseif keywords[sstr][keyword] then
					tokenname = "keyword"

					if sstr == "foreach" or sstr == "function" then
						highlightmode = 3
					elseif sstr == "return" and self:NextPattern( "void" ) then
						add_token( "keyword", "return" )
						tokenname = "typename"
						self.tokendata = spaces .. "void"
						spaces = ""
					end
				elseif wire_expression2_funclist[sstr] then
					tokenname = "function"

				elseif self.LocalFunctions[sstr] or self.e2fs_functions[sstr] or self.e2fs_methods[sstr] then
					tokenname = "userfunction"

				else
					tokenname = "notfound"

					local correct_name = wire_expression2_funclist_lowercase[string.lower(sstr)]

					if correct_name then
						self.tokendata = ""

						for i = 1,#sstr do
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
				tokenname = "operator"
				self.tokendata = spaces
			end

		elseif accept_ident(self) then
			if self.tokendata == "This" then
				tokenname = "typename"
			else
				tokenname = "variable"
			end

			if highlightmode == 3 then
				highlightmode = 4
			elseif highlightmode == 4 then
				highlightmode = 5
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

				if E2Lib.PreProcessor["PP_"..string.sub(self.tokendata, 2)] then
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
			tokenname = "operator"
		else
			self:NextCharacter()
			tokenname = "operator"
		end

		add_token(tokenname, self.tokendata)
	end

	return cols
end

WireTextEditor.Modes.E2 = EDITOR

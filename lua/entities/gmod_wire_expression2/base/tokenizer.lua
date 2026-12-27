--[[
	Expression 2 Tokenizer
	Rewritten by Vurv
]]

AddCSLuaFile()

local Warning, Error, Trace = E2Lib.Debug.Warning, E2Lib.Debug.Error, E2Lib.Debug.Trace

---@class Tokenizer
---@field code string
---@field pos integer
---@field line integer
---@field col integer
---@field line_offset integer
---@field next_newline integer?
---@field start_line integer
---@field start_col integer
---@field warnings Warning[]
---@field errors Error[]
local Tokenizer = {}
Tokenizer.__index = Tokenizer

E2Lib.Tokenizer = Tokenizer

---@enum TokenVariant
local TokenVariant = {
	Whitespace = 1, -- Only used by the tokenizer
	Hexadecimal = 2,
	Binary = 3,
	Decimal = 4,
	Quat = 5, -- 4j, 4k
	Complex = 6, -- 4i
	String = 7,
	Boolean = 8, -- Reserved for future use
	Grammar = 9,
	Operator = 10,
	Keyword = 11,
	LowerIdent = 12, -- function_name
	Ident = 13, -- VariableName
	Discard = 14,
	Constant = 15 -- _CONST
}

Tokenizer.Variant = TokenVariant

local variant_names = {}

for name, variant in pairs(TokenVariant) do
	variant_names[variant] = name
end

Tokenizer.VariantLookup = variant_names

local token_names = {
	[TokenVariant.Operator] = E2Lib.OperatorNames,
	[TokenVariant.Keyword] = E2Lib.KeywordNames,
	[TokenVariant.Grammar] = E2Lib.GrammarNames
}

---@class Token<T>: { value: T, variant: TokenVariant, whitespaced: boolean, trace: Trace }
---@field variant TokenVariant
---@field whitespaced boolean
---@field trace Trace
---@field value any
local Token = {}
Token.__index = Token

Tokenizer.Token = Token

---@generic T
---@param variant TokenVariant
---@param value T
---@param trace Trace?
---@param whitespaced boolean?
---@return Token<T>
function Token.new(variant, value, trace, whitespaced)
	return setmetatable({ variant = variant, value = value, trace = trace, whitespaced = whitespaced }, Token)
end

function Token:debug()
	local names = token_names[self.variant]
	local value = names and names[self.value] or self.value

	return string.format("Token { variant = %s, value = %s, trace = %s }", variant_names[self.variant], value, self.trace)
end

Token.__tostring = Token.debug

---@return string
function Token:display()
	local names = token_names[self.variant]

	if names then
		return names[self.value] or "unknown?!"
	end

	return variant_names[self.variant]
end

function Tokenizer.new()
	return setmetatable({}, Tokenizer)
end

---@param code string
---@return boolean ok, Token[]|Error[] result, Tokenizer self
function Tokenizer.Execute(code)
	local instance = Tokenizer.new()
	local tokens = instance:Process(code)
	local ok = #instance.errors == 0

	return ok, ok and tokens or instance.errors, instance
end

function Tokenizer:GetTrace()
	return Trace.new(self.start_line, self.start_col, self.line, self.col)
end

---@param message string
---@param trace Trace?
---@param quick_fix { replace: string, at: Trace }[]?
function Tokenizer:Error(message, trace, quick_fix)
	table.insert(self.errors, Error.new(message, trace or self:GetTrace(), nil, quick_fix))
	return false
end

---@param message string
---@param trace Trace?
---@param quick_fix { replace: string, at: Trace }[]?
function Tokenizer:Warning(message, trace, quick_fix)
	table.insert(self.warnings, Warning.new(message, trace or self:GetTrace(), quick_fix))
end

-- Find each line break once, including those inside strings and whitespace
function Tokenizer:Advance(pos)
	while self.next_newline and self.next_newline < pos do
		self.line = self.line + 1
		self.line_offset = self.next_newline
		self.next_newline = string.find(self.code, "\n", self.line_offset + 1, true)
	end

	self.pos, self.col = pos, pos - self.line_offset
end

local escapes = {
	["\\"] = "\\",
	["\""] = "\"",
	["a"] = "\a",
	["b"] = "\b",
	["f"] = "\f",
	["n"] = "\n",
	["r"] = "\r",
	["t"] = "\t",
	["v"] = "\v",
	["0"] = "\0"
}

local function read_unicode(self)
	if string.byte(self.code, self.pos) ~= 123 then -- {
		return nil, "Unicode escape must begin with {"
	end

	local start, stop = string.find(self.code, "^%b{}", self.pos)

	if not stop then
		return nil, "Unicode escape must end with }"
	end

	self:Advance(stop + 1)
	local length = stop - start - 1

	if length == 0 then
		return nil, "Unicode escape cannot be empty"
	elseif length > 6 then
		return nil, "Unicode escape can only contain up to 6 characters"
	end

	local digits = string.sub(self.code, start + 1, stop - 1)
	local invalid = string.find(digits, "%X")

	if invalid then
		return nil, "Unicode escape must contain hexadecimal digits", invalid + 1
	end

	local value = tonumber(digits, 16)

	if value >= 0x10ffff then
		return nil, "Unicode escape cannot be greater than 10ffff"
	end

	return utf8.char(value)
end

local function read_escape(self)
	local char = string.sub(self.code, self.pos, self.pos)
	local escape = escapes[char]

	if escape then
		self:Advance(self.pos + 1)
		return escape
	elseif char == "u" then
		self:Advance(self.pos + 1)
		return read_unicode(self)
	elseif char == "x" then
		self:Advance(self.pos + 1)
		local digits = string.match(self.code, "^%x%x", self.pos)

		if not digits then
			return nil, "Hexadecimal escape expects 2 hex digits"
		end

		self:Advance(self.pos + 2)
		return string.char(tonumber(digits, 16))
	end

	-- Keep the backslash and read the following character as ordinary text
	local line, col = self.line, self.col
	local fix = { at = Trace.new(line, col - 1, line, col), replace = "" }
	self:Warning("Invalid escape \\" .. string.gsub(char, "%G", " "), Trace.new(line, col, line, col), { fix })

	return "\\"
end

local function read_string(self, code, start)
	local parts

	while true do
		local pos = string.find(code, "[\"\\]", start)

		if not pos then
			self:Advance(#code + 1)
			return self:Error("Missing \" to end string")
		end

		local text = string.sub(code, start, pos - 1)
		self:Advance(pos + 1)

		if string.byte(code, pos) == 34 then -- Quote
			if not parts then
				return TokenVariant.String, text
			end

			table.insert(parts, text)
			return TokenVariant.String, table.concat(parts)
		end

		local line, col = self.line, self.col
		local escape, message, offset = read_escape(self)

		if not escape then
			local trace = Trace.new(line, col + (offset or 0), self.line, self.col)
			self:Advance(#code + 1)
			return self:Error(message, trace)
		end

		parts = parts or {}
		table.insert(parts, text)
		table.insert(parts, escape)
		start = self.pos
	end
end

local function read_number(self, code, start)
	local prefix = string.byte(code, start) == 48 and string.sub(code, start + 1, start + 1)

	if prefix == "x" then
		local digits, pos = string.match(code, "^(%x*)()", start + 2)
		self:Advance(pos)
		local value = tonumber(digits, 16)

		if not value then
			return self:Error("Malformed hexadecimal number")
		end

		return TokenVariant.Hexadecimal, value
	elseif prefix == "b" then
		local digits, pos = string.match(code, "^([01]+)()", start + 2)

		if digits then
			self:Advance(pos)
			return TokenVariant.Binary, tonumber(digits, 2)
		end

		self:Advance(string.match(code, "^%w*()", start + 2))

		if self.pos > start + 2 then
			return self:Error("Malformed binary number")
		end

		return self:Error("No valid digits found for number")
	end

	-- Read the mantissa once. An exponent and an i/j/k suffix are mutually exclusive
	local pos = string.match(code, "^%d+%.?%d*()", start)
	local suffix = string.sub(code, pos, pos)

	if suffix == "e" or suffix == "E" then
		pos = string.match(code, "^[+-]?%d+()", pos + 1) or pos
	elseif suffix == "i" or suffix == "j" or suffix == "k" then
		local complex = suffix == "i"
		self:Advance(pos + 1)

		if string.find(code, "^[a-zA-Z_]", pos + 1) then
			self:Advance(pos + 2)
			self:Error(complex and "Malformed complex number literal" or "Malformed quaternion literal")
		end

		return complex and TokenVariant.Complex or TokenVariant.Quat, string.sub(code, start, pos)
	end

	self:Advance(pos)
	local value = tonumber(string.sub(code, start, pos - 1))

	if not value then
		return self:Error("Malformed decimal number")
	end

	return TokenVariant.Decimal, value
end

-- Return a variant and value, nil for an unknown symbol, or false for a reported error
local function read_token(self, code, pos)
	local char = string.byte(code, pos)
	local uppercase = char >= 65 and char <= 90

	if char == 32 or char >= 9 and char <= 13 then
		self:Advance(string.match(code, "^%s+()", pos))
		return TokenVariant.Whitespace
	elseif char >= 48 and char <= 57 then
		return read_number(self, code, pos)
	elseif uppercase or char >= 97 and char <= 122 or char == 35 then -- Letter or #
		local name, stop = string.match(code, "^([A-Za-z#][A-Za-z0-9_]*)()", pos)
		self:Advance(stop)

		if uppercase then
			return TokenVariant.Ident, name
		end

		local keyword = E2Lib.KeywordLookup[name]

		if keyword then
			return TokenVariant.Keyword, keyword
		elseif name == "true" or name == "false" then
			return TokenVariant.Boolean, name == "true"
		elseif char ~= 35 then
			return TokenVariant.LowerIdent, name
		end

		return nil
	elseif char == 95 then -- A single _ is a discard in a parameter list
		local name, stop = string.match(code, "^(_[A-Z0-9_]*)()", pos)
		self:Advance(stop)
		return name == "_" and TokenVariant.Ident or TokenVariant.Constant, name
	elseif char == 34 then
		return read_string(self, code, pos + 1)
	end

	local symbol = string.sub(code, pos, pos)
	local grammar = E2Lib.GrammarLookup[symbol]

	if grammar then
		self:Advance(pos + 1)
		return TokenVariant.Grammar, grammar
	end

	-- Follow the operator tree to the longest matching prefix
	local op = E2Lib.optable[symbol]
	local stop = pos + 1

	while op and op[2] do
		local next_op = op[2][string.sub(code, stop, stop)]

		if not next_op then
			break
		end

		op, stop = next_op, stop + 1
	end

	self:Advance(stop)

	if op then
		return TokenVariant.Operator, E2Lib.OperatorLookup[string.sub(code, pos, stop - 1)]
	end
end

local function unexpected_symbol(self, symbols)
	local text = table.concat(symbols)
	local line, col = self.start_line, self.start_col
	self:Error("Unexpected symbol '" .. text .. "'", Trace.new(line, col, line, col + #text))
end

---@param code string
---@return Token[]
function Tokenizer:Process(code)
	self.code, self.pos, self.line, self.col = code, 1, 1, 1
	self.line_offset, self.next_newline = 0, string.find(code, "\n", 1, true)
	self.start_line, self.start_col = 1, 1
	self.warnings, self.errors = {}, {}

	local tokens, whitespaced = {}, false
	local unexpected

	while self.pos <= #code do
		local pos = self.pos
		local variant, value = read_token(self, code, pos)

		if variant == nil then
			unexpected = unexpected or {}
			table.insert(unexpected, string.sub(code, pos, self.pos - 1))
		elseif variant then
			if unexpected then
				unexpected_symbol(self, unexpected)
				unexpected = nil
			end

			if variant ~= TokenVariant.Whitespace then
				table.insert(tokens, Token.new(variant, value, self:GetTrace(), whitespaced))
			end

			whitespaced = variant == TokenVariant.Whitespace
			self.start_line, self.start_col = self.line, self.col
		end
	end

	if unexpected then
		unexpected_symbol(self, unexpected)
	end

	return tokens
end

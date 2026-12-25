--[[
	Expression 2 Pre-Processor
	Andreas "Syranide" Svensson, me@syranide.com
]]

AddCSLuaFile()

local Warning, Error, Trace = E2Lib.Debug.Warning, E2Lib.Debug.Error, E2Lib.Debug.Trace

-- Port names and types by index, types by name, descriptions by index, traces by name.
---@alias IODirective { [1]: string[], [2]: TypeSignature[], [3]: table<string, TypeSignature>, [4]: table<integer|string, string>?, [5]: table<string, Trace> }

---@class PPDirectives
---@field inputs IODirective
---@field outputs IODirective
---@field persist IODirective
---@field name string?
---@field model string?
---@field trigger { [1]: boolean?, [2]: table<string, boolean> }
---@field strict boolean?
---@field autoupdate true?

---@class PreProcessor
---@field directives PPDirectives
---@field ent userdata?
---@field is_include boolean
---@field in_code boolean
---@field in_string boolean
---@field block_comment boolean
---@field description { lookup: table<string, string>, name: string, lines: string[] }?
---@field ifdef_stack boolean[]
---@field readline integer
---@field warnings Warning[]
---@field errors Error[]
local PreProcessor = {}
PreProcessor.__index = PreProcessor

E2Lib.PreProcessor = PreProcessor

---@param buffer string
---@param directives PPDirectives?
---@param ent userdata?
---@return boolean ok, PPDirectives|Error[] result, string code, PreProcessor self
function PreProcessor.Execute(buffer, directives, ent)
	local instance = setmetatable({}, PreProcessor)
	local result, code = instance:Process(buffer, directives, ent)
	local ok = #instance.errors == 0

	return ok, ok and result or instance.errors, code, instance
end

---@param column integer
---@param length integer
function PreProcessor:Trace(column, length)
	return Trace.new(self.readline, column, self.readline, column + length)
end

---@param message string
---@param trace Trace?
---@param quick_fix { replace: string, at: Trace }[]?
function PreProcessor:Error(message, trace, quick_fix)
	table.insert(self.errors, Error.new(message, trace or self:Trace(1, 0), nil, quick_fix))
end

---@param message string
---@param trace Trace?
---@param quick_fix { replace: string, at: Trace }[]?
function PreProcessor:Warning(message, trace, quick_fix)
	table.insert(self.warnings, Warning.new(message, trace or self:Trace(1, 0), quick_fix))
end

local type_aliases = {
	v4 = "xv4",
	v2 = "xv2",
	m4 = "xm4",
	m2 = "xm2",
	rd = "xrd",
	wl = "xwl",
	number = "n",
}

function PreProcessor:GetType(raw, column)
	local name = string.lower(WireLib.Trim(raw))
	local alias = type_aliases[name]

	if alias then
		return alias
	end

	if name == "normal" then
		local trace = self:Trace(column + string.find(raw, "%S") - 1, #name)
		self:Warning("Use of deprecated type [normal]", trace, { { at = trace, replace = "number" } })
	end

	local info = wire_expression_types[string.upper(name)]

	return info and info[1] or name
end

--- Resolve both function(args) and type:method(args) signatures.
---@param trace Trace
function PreProcessor:GetFunction(args, command, trace)
	local receiver, name, params = string.match(args, "^([^:(]+):([^:(]+)%(([^)]*)%)")

	if not receiver then
		name, params = string.match(args, "^([^:(]+)%(([^)]*)%)")
	end

	if not name then
		self:Error("Malformed " .. command .. " argument " .. args, trace)
		return
	end

	local types, column = {}, trace.end_col + 1

	if receiver then
		types[1] = self:GetType(receiver, column) .. ":"
		column = column + #receiver + 1
	end

	column = column + #name + 1

	for offset, arg in string.gmatch(params, "()([^,]+)") do
		table.insert(types, self:GetType(arg, column + offset - 1))
	end

	return wire_expression2_funcs[name .. "(" .. table.concat(types) .. ")"]
end

function PreProcessor:Disabled()
	return self.ifdef_stack[#self.ifdef_stack] == false
end

function PreProcessor:PP_ifdef(args, trace)
	local func = self:GetFunction(args, "#ifdef", trace)
	table.insert(self.ifdef_stack, not self:Disabled() and func ~= nil)
end

function PreProcessor:PP_ifndef(args, trace)
	local func = self:GetFunction(args, "#ifndef", trace)
	table.insert(self.ifdef_stack, not self:Disabled() and func == nil)
end

function PreProcessor:PP_else(args, trace)
	local state = table.remove(self.ifdef_stack)

	if state == nil then
		self:Error("Found #else outside #ifdef/#ifndef block", trace)
	end

	if WireLib.Trim(args) ~= "" then
		self:Error("Must not pass an argument to #else", trace)
	end

	table.insert(self.ifdef_stack, not self:Disabled() and not state)
end

function PreProcessor:PP_endif(args, trace)
	if table.remove(self.ifdef_stack) == nil then
		self:Error("Found #endif outside #ifdef/#ifndef block", trace)
	end

	if WireLib.Trim(args) ~= "" then
		self:Error("Must not pass an argument to #endif", trace)
	end
end

function PreProcessor:PP_error(args, trace)
	if not self:Disabled() then
		self:Error(args, trace)
	end
end

function PreProcessor:PP_warning(args, trace)
	if not self:Disabled() then
		self:Warning(args, trace)
	end
end

function PreProcessor:HandlePPCommand(line, column)
	local command = string.match(line, "^#([^ ]+)", column)
	local handler = command and self["PP_" .. command]

	if handler then
		local trace = self:Trace(column, #command + 1)
		handler(self, string.sub(line, trace.end_col + 1), trace)
	end
end

-- On @inputs and @outputs, a comment describes the preceding port.
local function find_comment(self, line, pos, descriptions)
	local port

	while pos <= #line do
		local char = string.byte(line, pos)

		if char == 92 then -- Backslash
			pos = pos + 2
		elseif char == 34 then -- Quote
			self.in_string = not self.in_string
			pos = pos + 1
		elseif char == 35 and not self.in_string then -- #
			return pos, port
		elseif descriptions and char >= 65 and char <= 90 then
			port, pos = string.match(line, "^([A-Z][A-Za-z0-9_]*)()", pos)
		else
			pos = pos + 1
		end
	end
end

-- Only look for ]# inside a block. In A[1]# the bracket belongs to the code.
local function read_block(self, line, start)
	local close = string.find(line, "]#", start, true)
	self.block_comment = not close

	local description = self.description

	if description then
		local lines = description.lines
		table.insert(lines, string.sub(line, start, close and close - 1))

		if close then
			description.lookup[description.name] = table.concat(lines, "\n")
			self.description = nil
		end
	end

	return close
end

function PreProcessor:RemoveComments(line, descriptions)
	local parts, start = nil, 1

	while true do
		local pos, close

		if self.block_comment then
			pos, close = start, read_block(self, line, start)
		else
			local port
			pos, port = find_comment(self, line, start, descriptions)

			-- The parser handles #include.
			if not pos or string.sub(line, pos + 1, pos + 7) == "include" then
				break
			end

			if string.byte(line, pos + 1) == 91 then -- #[
				if port then
					self.description = { lookup = descriptions, name = port, lines = {} }
				end

				close = read_block(self, line, pos + 2)
			else
				if port then
					descriptions[port] = string.sub(line, pos + 1)
				end

				self:HandlePPCommand(line, pos)
			end
		end

		-- A line comment or an open block consumes the rest of the line.
		if not close then
			line = string.sub(line, 1, pos - 1)
			break
		end

		-- Keep the original columns of tokens after the comment.
		parts = parts or {}

		local index = table.insert(parts, string.sub(line, start, pos - 1))
		start = close + 2

		parts[index + 1] = string.rep(" ", start - pos)
	end

	if not parts then
		return line
	end

	table.insert(parts, string.sub(line, start))

	return table.concat(parts)
end

---@return string? names, TypeSignature? type_id
local function parse_declaration(self, declaration, column)
	local colon = string.find(declaration, ":", 1, true)

	if not colon then
		return declaration, "n"
	end

	local names = string.sub(declaration, 1, colon - 1)
	local type_name = string.sub(declaration, colon + 1)

	if type_name == "number" then
		return names, "n"
	end

	local trace = self:Trace(column + colon, #type_name)
	local lower = string.lower(type_name)

	if type_name ~= lower then
		self:Error("Variable type [" .. E2Lib.limitString(type_name, 10) .. "] must be lowercase", trace, { { at = trace, replace = lower } })
		return
	end

	if type_name == "normal" then
		self:Warning("Variable type [normal] is deprecated", trace, { { at = trace, replace = "number" } })
	end

	local info = wire_expression_types[string.upper(type_name)]

	if not info then
		self:Error("Unknown variable type [" .. E2Lib.limitString(type_name, 10) .. "]", trace)
		return
	end

	return names, info[1]
end

local function add_port(self, directive, name, type_id, column)
	local trace = self:Trace(column, #name)

	if not string.match(name, "^[A-Z]") then
		local fix = string.upper(string.sub(name, 1, 1)) .. string.sub(name, 2)
		self:Error("Variable name (" .. E2Lib.limitString(name, 10) .. ") must start with an uppercase letter", trace, { { at = trace, replace = fix } })
		return
	end

	if string.find(name, "[^A-Za-z0-9_]") then
		self:Error("Variable declaration (" .. E2Lib.limitString(name, 10) .. ") contains invalid characters", trace)
		return
	end

	local ports = self.directives[directive]

	if directive == "trigger" then
		if ports[2][name] then
			self:Error("Directive (@trigger) contains multiple definitions of the same variable", trace)
		end

		ports[2][name] = true
		return
	end

	local previous = ports[3][name]

	if previous then
		local message = "Directive (@" .. directive .. ") contains multiple definitions of the same variable"

		if previous == type_id then
			self:Warning(message, trace)
		else
			self:Error(message .. " with differing types", trace)
		end

		return
	end

	local index = #ports[1] + 1
	ports[1][index], ports[2][index] = name, type_id
	ports[3][name], ports[5][name] = type_id, trace
end

function PreProcessor:ParsePorts(directive, value)
	-- Keep [A B]:type together when splitting declarations, preserving column offsets.
	value = string.gsub(value, "%[[^%[%]]*%]", function(group)
		return string.gsub(group, "%s", ",")
	end)

	local offset = #directive + 2

	for pos, declaration in string.gmatch(value, "()(%S+)") do
		local column = offset + pos
		local names, type_id = parse_declaration(self, declaration, column)

		if type_id then
			local group = string.match(names, "^%[([^]]+)%]$")

			if group then
				for index, name in string.gmatch(group, "()([^,]+)") do
					add_port(self, directive, name, type_id, column + index)
				end
			else
				add_port(self, directive, names, type_id, column)
			end
		end
	end
end

local function handle_trigger(self, value, trace)
	local mode = WireLib.Trim(value)

	if mode == "" then
		return
	end

	local trigger = self.directives.trigger

	if trigger[1] ~= nil then
		self:Error("Directive (@trigger) conflicts with previous directives", trace)
	end

	trigger[1] = mode == "all"

	if mode ~= "all" and mode ~= "none" then
		self:ParsePorts("trigger", value)
	end
end

local function handle_autoupdate(self, value, trace)
	if self.directives.autoupdate then
		if self.is_include then
			return
		end

		local quick_fix

		if CLIENT then
			trace.end_line, trace.end_col = trace.start_line + 1, 1
			quick_fix = { { at = trace, replace = "" } }
		end

		self:Error("Directive (@autoupdate) cannot be defined twice", trace, quick_fix)
		return
	end

	self.directives.autoupdate = true

	if CLIENT then
		if WireLib.Trim(value) ~= "" then
			trace.start_col = trace.end_col
			trace.end_line, trace.end_col = trace.start_line + 1, 1
			self:Warning("Directive (@autoupdate) takes no arguments", trace, { { at = trace, replace = "\n" } })
		end

		return
	end

	local ent = self.ent

	if IsValid(ent) and ent.duped and ent.filepath and ent.filepath ~= "" then
		WireLib.Expression2Upload(ent:GetPlayer(), ent, ent.filepath)
	end
end

function PreProcessor:HandleDirective(name, value, trace)
	local directives = self.directives

	if name == "inputs" or name == "outputs" or name == "persist" then
		self:ParsePorts(name, value)
	elseif name == "name" or name == "model" then
		if self.is_include then
			return
		end

		if directives[name] ~= nil then
			self:Error("Directive (@" .. name .. ") must not be specified twice", trace)
			return
		end

		if name == "model" and not util.IsValidModel(value) then
			self:Warning("Directive (@model) has an invalid model: " .. value, trace)
		end

		directives[name] = value
	elseif name == "trigger" then
		handle_trigger(self, value, trace)
	elseif name == "autoupdate" then
		handle_autoupdate(self, value, trace)
	elseif name == "strict" then
		directives.strict = true
	else
		self:Error("Unknown directive found (@" .. E2Lib.limitString(name, 10) .. ")", trace)
	end
end

function PreProcessor:ProcessLine(line)
	-- Conditional commands affect subsequent lines.
	local disabled = self:Disabled()
	local is_directive = not self.in_string and not self.block_comment and string.byte(line, 1) == 64 -- @
	local descriptions

	if is_directive and not disabled and string.find(line, "#", 1, true) then
		local directive = string.match(line, "^@(%l+)")

		if directive == "inputs" or directive == "outputs" then
			descriptions = self.directives[directive][4]
		end
	end

	line = self:RemoveComments(line, descriptions)

	if disabled then
		return ""
	end

	if not is_directive or self.in_string then
		if not self.in_code and string.find(line, "%S") then
			self.in_code = true
		end

		return line
	end

	local name, value = string.match(line, "^@([^ ]*) ?(.*)$")
	local lower = string.lower(name)

	if name ~= lower then
		local name_trace = self:Trace(2, #name)
		self:Error("Directive (@" .. E2Lib.limitString(name, 10) .. ") must be lowercase", name_trace, { { at = name_trace, replace = lower } })
	end

	local trace = self:Trace(1, #name + 1)

	if self.in_code then
		self:Error("Directive (@" .. E2Lib.limitString(name, 10) .. ") must appear before code", trace)
	end

	self:HandleDirective(name, value, trace)

	return ""
end

-- WireLib expects descriptions in port order. Includes share the existing arrays.
local function index_descriptions(ports)
	local descriptions = ports[4]

	if not next(descriptions) then
		return
	end

	for i, name in ipairs(ports[1]) do
		if descriptions[name] then
			descriptions[i], descriptions[name] = descriptions[name], nil
		end
	end
end

---@param buffer string
---@param directives PPDirectives?
---@param ent userdata?
---@return PPDirectives directives, string code
function PreProcessor:Process(buffer, directives, ent)
	self.ent, self.is_include = ent, directives ~= nil
	self.in_code, self.in_string, self.block_comment = false, false, false
	self.description = nil
	self.ifdef_stack, self.warnings, self.errors = {}, {}, {}
	self.readline = 1

	self.directives = directives or {
		inputs = { {}, {}, {}, {}, {} },
		outputs = { {}, {}, {}, {}, {} },
		persist = { {}, {}, {}, nil, {} },
		trigger = { nil, {} },
	}

	if #buffer > 5000000 then
		self:Error("Code is too big (5mb max)")
		return self.directives, ""
	end

	local timeout = SysTime() + 0.5
	local lines = string.Explode("\n", buffer)

	for i, line in ipairs(lines) do
		self.readline = i
		lines[i] = self:ProcessLine(WireLib.TrimRight(line))

		if SysTime() > timeout then
			self:Error("Preprocessing took too long")
			break
		end
	end

	index_descriptions(self.directives.inputs)
	index_descriptions(self.directives.outputs)

	if self.directives.trigger[1] == nil then
		self.directives.trigger[1] = true
	end

	self.directives.name = self.directives.name or ""

	return self.directives, table.concat(lines, "\n")
end

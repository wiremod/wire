--[[
	Expression 2 Compiler
		by Vurv
]]

AddCSLuaFile()

local Warning, Error = E2Lib.Debug.Warning, E2Lib.Debug.Error
local Token, TokenVariant = E2Lib.Tokenizer.Token, E2Lib.Tokenizer.Variant
local Node, NodeVariant = E2Lib.Parser.Node, E2Lib.Parser.Variant
local Operator = E2Lib.Operator
local new_e2_table = E2Lib.newE2Table
local E2Table = WireLib.E2Table
local type_name = E2Lib.typeName
local pairs, ipairs, setmetatable = pairs, ipairs, setmetatable
local concat = table.concat

---@param ids string[]
local function type_names(ids)
	local names = {}

	for i, id in ipairs(ids) do
		names[i] = type_name(id)
	end

	return concat(names, ", ")
end

-- Packed signatures such as "nxwl"
local function sig_names(sig)
	return concat(E2Lib.splitType(sig), ", ")
end

-- Call scopes share an unused vclk
local NO_VCLK = {}

---@class ScopeData
---@field dead "ret"|true?
---@field loop boolean?
---@field switch_case boolean?
---@field return_expr RuntimeOperator? # Direct return expression
---@field function { [1]: string, [2]: EnvFunction }?
---@field ops number

---@alias VarData { type: string, trace_if_unused: Trace?, const: boolean, initialized: boolean, depth: integer }

---@class Scope
---@field parent Scope?
---@field data ScopeData
---@field vars table<string, VarData>
---@field id integer # Runtime scope index
---@field inline boolean? # Shares its parent's storage
local Scope = {}
Scope.__index = Scope

---@param parent Scope?
---@param inline boolean?
function Scope.new(parent, inline)
	local id = parent and (inline and parent.id or parent.id + 1) or 0
	return setmetatable({ data = { ops = 0 }, vars = {}, parent = parent, id = id, inline = inline }, Scope)
end

--- Give an inline scope its own storage
function Scope:AddRuntimeScope()
	self.id, self.inline = self.parent.id + 1, false
end

--- Lexical depth
function Scope:Depth()
	return self.parent and (1 + self.parent:Depth()) or 0
end

---@param name string
---@param data VarData
function Scope:DeclVar(name, data)
	if name ~= "_" then
		assert(not self.inline, "Declared a variable in a scope with no runtime storage")
		data.depth = self.id
		self.vars[name] = data
	end
end

function Scope:IsGlobalScope()
	return self.parent == nil
end

---@param name string
---@return VarData?
function Scope:LookupVar(name)
	while self do
		local var = self.vars[name]

		if var then
			return var
		end

		self = self.parent
	end
end

---@param field string
function Scope:ResolveData(field)
	while self do
		local value = self.data[field]

		if value then
			return value
		end

		self = self.parent
	end
end

---@alias CompilerInclude { [1]: Node, [2]: boolean|function, [3]: table<string, boolean> }

---@class Compiler
--- Base Data
---@field warnings table<number|string, Warning> # Warnings grouped by file
---@field global_scope Scope
---@field scope Scope
--- Analysis
---@field include string? # Current include
---@field registered_events table<string, table<string, function>>
---@field user_functions table<string, table<string, EnvFunction>> # applyForce -> v
---@field user_methods table<string, table<string, table<string, EnvFunction>>> # e: -> applyForce -> vava
--- External Data
---@field includes table<string, CompilerInclude>
---@field delta_vars table<string, true> # Variable: True
---@field persist IODirective
---@field inputs IODirective
---@field outputs IODirective
---@field strict boolean
local Compiler = {}
Compiler.__index = Compiler

E2Lib.Compiler = Compiler

local function new_compiler(dvars, includes)
	local global_scope = Scope.new()
	return setmetatable({
		global_scope = global_scope, scope = global_scope, warnings = {}, registered_events = {},
		user_functions = {}, user_methods = {}, delta_vars = dvars or {}, includes = includes or {}
	}, Compiler)
end

function Compiler.new()
	return new_compiler()
end

---@param directives PPDirectives
---@param dvars table<string, true>?
---@param includes table<string, CompilerInclude>?
function Compiler.from(directives, dvars, includes)
	local instance = new_compiler(dvars, includes)
	instance.persist, instance.inputs, instance.outputs = directives.persist, directives.inputs, directives.outputs
	instance.strict = directives.strict
	return instance
end

local BLOCKED_ARRAY_TYPES = E2Lib.blocked_array_types

---@param ast Node
---@param directives PPDirectives
---@param dvars table<string, boolean>
---@param includes table<string, CompilerInclude>
---@return boolean ok, function|Error script, Compiler self
function Compiler.Execute(ast, directives, dvars, includes)
	local instance = Compiler.from(directives, dvars, includes)
	local ok, script = xpcall(Compiler.Process, E2Lib.errorHandler, instance, ast)
	return ok, script, instance
end

---@param message string
---@param trace Trace
---@param quick_fix { replace: string, at: Trace }[]?
function Compiler:Error(message, trace, quick_fix)
	error(Error.new(message, trace, nil, quick_fix), 0)
end

---@generic T
---@param v? T
---@param message string
---@param trace Trace
---@return T
function Compiler:Assert(v, message, trace)
	if not v then
		self:Error(message, trace)
	end

	return v
end

---@generic T
---@param v? T
---@param message string
---@param trace Trace
---@return T
function Compiler:AssertW(v, message, trace)
	if not v then
		self:Warning(message, trace)
	end

	return v
end

---@param message string
---@param trace Trace
---@param quick_fix { replace: string, at: Trace }[]?
function Compiler:Warning(message, trace, quick_fix)
	local warnings = self.include and self.warnings[self.include] or self.warnings
	warnings[#warnings + 1] = Warning.new(message, trace, quick_fix)
end

---@generic T
---@generic T2
---@generic T3
---@param fn fun(scope: Scope): T?, T2?, T3?
---@param inline boolean?
---@return T?, T2?, T3?
function Compiler:Scope(fn, inline)
	self.scope = Scope.new(self.scope, inline)
	local ret, ret2, ret3 = fn(self.scope)
	self.scope = self.scope.parent
	return ret, ret2, ret3
end

---@generic T
---@generic T2
---@generic T3
---@param fn fun(scope: Scope): T?, T2?, T3?
---@return T?, T2?, T3?
function Compiler:IsolatedScope(fn)
	local old = self.scope
	self.scope = Scope.new(self.global_scope)
	local ret, ret2, ret3 = fn(self.scope)
	self.scope = old
	return ret, ret2, ret3
end

--- Validate a type name
---@param ty Token<string>
---@return string? type_id # Type id or nil if void
function Compiler:CheckType(ty)
	if ty.value == "number" then
		return "n"
	end

	if ty.value == "void" then
		return
	end

	local info = wire_expression_types[string.upper(ty.value)]

	if not info then
		self:Error("Invalid type (" .. ty.value .. ")", ty.trace)
	end

	return info[1]
end

---@alias RuntimeOperator fun(self: RuntimeContext, ...): any

local function resolve_variable(self, name, trace)
	local var = self.scope:LookupVar(name)

	if not var then
		self:Error("Undefined variable (" .. name .. ")", trace)
	end

	var.trace_if_unused = nil

	if not var.initialized then
		self:Warning("Use of variable [" .. name .. "] before initialization", trace)
	end

	return var
end

-- Create fresh vectors and angles on each evaluation
local literal_types = { number = "n", string = "s", Entity = "e" }
local constant_constructors = { Vector = "vec", Angle = "ang" }

local function constant_node(self, name, value, trace)
	local ty = type(value)
	local id = literal_types[ty]

	if id then
		return Node.new(NodeVariant.ExprLiteral, { id, value }, trace)
	end

	local constructor = constant_constructors[ty]

	if constructor and wire_expression2_funcs[constructor .. "(nnn)"] then
		local args = {}

		for i = 1, 3 do
			args[i] = Node.new(NodeVariant.ExprLiteral, { "n", value[i] }, trace)
		end

		return Node.new(NodeVariant.ExprCall, { Token.new(TokenVariant.String, constructor), args }, trace)
	end

	self:Error("Constant " .. name .. " has invalid data type", trace)
end

-- Inline identifier and literal reads
local function compile_binary(scope, op, left_node, lhs, right_node, rhs)
	local name = left_node and left_node.variant == NodeVariant.ExprIdent and left_node.data.value
	local id = name and scope:LookupVar(name).depth
	local is_literal = right_node.variant == NodeVariant.ExprLiteral
	local literal = is_literal and right_node.data[2]

	if name and is_literal then
		return function(state)
			return op(state, state.Scopes[id][name], literal)
		end
	elseif is_literal then
		return function(state)
			return op(state, lhs(state), literal)
		end
	elseif name then
		if right_node.variant == NodeVariant.ExprIdent then
			local other = right_node.data.value
			local other_id = scope:LookupVar(other).depth

			return function(state)
				local scopes = state.Scopes
				return op(state, scopes[id][name], scopes[other_id][other])
			end
		end

		return function(state)
			return op(state, state.Scopes[id][name], rhs(state))
		end
	else
		return function(state)
			return op(state, lhs(state), rhs(state))
		end
	end
end

---@type fun(self: Compiler, trace: Trace, data: { [1]: Node, [2]: Operator, [3]: Node }): RuntimeOperator, string?
local function handle_infix_operation(self, trace, data)
	local lhs, lhs_ty = self:CompileExpr(data[1])
	local rhs, rhs_ty = self:CompileExpr(data[3])

	local op, op_ret, legacy = self:GetOperator(string.lower(E2Lib.OperatorNames[data[2]]), { lhs_ty, rhs_ty }, trace)

	if legacy then
		local largs = { [1] = {}, [2] = { lhs }, [3] = { rhs }, [4] = { lhs_ty, rhs_ty } }

		return function(state)
			return op(state, largs)
		end, op_ret
	end

	return compile_binary(self.scope, op, data[1], lhs, data[3], rhs), op_ret
end

-- Captured locals need a fresh scope
local function compile_direct_call(enter, params, args)
	local nargs, a1, a2, a3 = #args, args[1], args[2], args[3]
	local p1, p2, p3 = params[1], params[2], params[3]

	if nargs == 0 then
		return function(state)
			return enter(state, { vclk = NO_VCLK })
		end
	elseif nargs == 1 then
		return function(state)
			return enter(state, { vclk = NO_VCLK, [p1] = a1(state) })
		end
	elseif nargs == 2 then
		return function(state)
			return enter(state, { vclk = NO_VCLK, [p1] = a1(state), [p2] = a2(state) })
		end
	elseif nargs == 3 then
		return function(state)
			return enter(state, { vclk = NO_VCLK, [p1] = a1(state), [p2] = a2(state), [p3] = a3(state) })
		end
	elseif nargs == 4 then
		local p4, a4 = params[4], args[4]

		return function(state)
			return enter(state, { vclk = NO_VCLK, [p1] = a1(state), [p2] = a2(state), [p3] = a3(state), [p4] = a4(state) })
		end
	end

	return function(state)
		local scope = { vclk = NO_VCLK }

		for i = 1, nargs do
			scope[params[i]] = args[i](state)
		end

		return enter(state, scope)
	end
end

-- Bind packed arguments to parameters
local function compile_bindings(params)
	local count, p1, p2, p3 = #params, params[1], params[2], params[3]

	if count == 0 then
		return function()
			return { vclk = NO_VCLK }
		end
	elseif count == 1 then
		return function(args)
			return { vclk = NO_VCLK, [p1] = args[1] }
		end
	elseif count == 2 then
		return function(args)
			return { vclk = NO_VCLK, [p1] = args[1], [p2] = args[2] }
		end
	elseif count == 3 then
		return function(args)
			return { vclk = NO_VCLK, [p1] = args[1], [p2] = args[2], [p3] = args[3] }
		end
	end

	return function(args)
		local scope = { vclk = NO_VCLK }

		for i = 1, count do
			scope[params[i]] = args[i]
		end

		return scope
	end
end

local function empty_array()
	return {}
end

-- Keep one value per argument, even when the last call returns several.
local function compile_pack(args)
	local nargs, a1, a2, a3 = #args, args[1], args[2], args[3]

	if nargs == 0 then
		return empty_array
	elseif nargs == 1 then
		return function(state)
			local v1 = a1(state)
			return { v1 }
		end
	elseif nargs == 2 then
		return function(state)
			local v1, v2 = a1(state), a2(state)
			return { v1, v2 }
		end
	elseif nargs == 3 then
		return function(state)
			local v1, v2, v3 = a1(state), a2(state), a3(state)
			return { v1, v2, v3 }
		end
	end

	return function(state)
		local rargs = {}

		for k = 1, nargs do
			rargs[k] = args[k](state)
		end

		return rargs
	end
end

-- Preserve insertion order for sparse arrays
local function small_array(count, a, b, c, d)
	if a ~= nil and b ~= nil then
		if count == 2 then
			return { a, b }
		end

		if c ~= nil then
			if count == 3 then
				return { a, b, c }
			end

			if d ~= nil then
				return { a, b, c, d }
			end
		end
	end

	local values = {}
	values[1] = a
	values[2] = b

	if count >= 3 then
		values[3] = c
	end

	if count == 4 then
		values[4] = d
	end

	return values
end

-- Give each argument its own call site
local function compile_array(args)
	local count, a, b, c, d = #args, args[1], args[2], args[3], args[4]

	if count == 2 then
		return function(state)
			local v1, v2 = a(state), b(state)
			return small_array(2, v1, v2)
		end
	elseif count == 3 then
		return function(state)
			local v1, v2, v3 = a(state), b(state), c(state)
			return small_array(3, v1, v2, v3)
		end
	elseif count == 4 then
		return function(state)
			local v1, v2, v3, v4 = a(state), b(state), c(state), d(state)
			return small_array(4, v1, v2, v3, v4)
		end
	end

	return compile_pack(args)
end

-- Evaluate variadic arguments last
local function compile_user_call(fn, args, types)
	if not fn.variadic_ty then
		return compile_direct_call(fn.enter, fn.params, args)
	end

	local fixed, bound, tail = #fn.params - 1, {}, {}

	for i = 1, fixed do
		bound[i] = args[i]
	end

	for i = fixed + 1, #args do
		tail[i - fixed] = args[i]
	end

	local pack = compile_array(tail)

	if fn.variadic_ty == "t" then
		local count = #tail
		local base = #types - count -- Skip the receiver

		bound[fixed + 1] = function(state)
			local values, tags = pack(state), {}

			for i = 1, count do
				tags[i] = types[base + i]
			end

			return setmetatable({ n = values, ntypes = tags, s = {}, stypes = {}, size = count }, E2Table)
		end
	else
		bound[fixed + 1] = pack
	end

	return compile_direct_call(fn.enter, fn.params, bound)
end

-- changed() needs a unique types table per call site
local function compile_call(fn, args, types, variadic)
	local nargs, a1, a2, a3, a4 = #args, args[1], args[2], args[3], args[4]

	if variadic or nargs > 4 then
		return function(state)
			local rargs = {}

			for k = 1, nargs do
				rargs[k] = args[k](state)
			end

			return fn(state, rargs, types)
		end
	elseif nargs == 0 then
		return function(state)
			return fn(state, {}, types)
		end
	elseif nargs == 1 then
		return function(state)
			local v1 = a1(state)
			return fn(state, { v1 }, types)
		end
	elseif nargs == 2 then
		return function(state)
			local v1, v2 = a1(state), a2(state)
			return fn(state, { v1, v2 }, types)
		end
	elseif nargs == 3 then
		return function(state)
			local v1, v2, v3 = a1(state), a2(state), a3(state)
			return fn(state, { v1, v2, v3 }, types)
		end
	elseif nargs == 4 then
		return function(state)
			local v1, v2, v3, v4 = a1(state), a2(state), a3(state), a4(state)
			return fn(state, { v1, v2, v3, v4 }, types)
		end
	end
end

-- Only local and const declare variables
---@param block Node
local function declares_locals(block)
	for _, node in ipairs(block.data) do
		if node.variant == NodeVariant.Const or (node.variant == NodeVariant.Assignment and node.data[1]) then
			return true
		end
	end

	return false
end

--- Check the return type unless the result is discarded
---@param state RuntimeContext
---@param ret string? Return type of the callee
---@param ret_type string? Return type annotation at the call site
local function check_string_return(state, ret, ret_type)
	if ret_type ~= nil then
		if ret == "" then
			ret = nil
		end

		if ret ~= ret_type then
			state:forceThrow("Mismatching return types. Got " .. type_name(ret) .. ", expected " .. type_name(ret_type))
		end
	end
end

-- Legacy callbacks can retain argument readers
local function value_reader(value)
	return function()
		return value
	end
end

local function call_string_builtin(state, fn, args, types, ret_type, readers)
	check_string_return(state, fn[2], ret_type)

	if fn.attributes.legacy then
		local legacy = { [1] = {}, [#types + 2] = types }

		for i = 1, #types do
			local read = readers and readers[i] or value_reader(args[i])
			legacy[i + 1] = { read }
		end

		return fn[3](state, legacy, types)
	end

	return fn[3](state, args, types)
end

-- Cache signatures so runtime overrides still work
local function compile_string_call(expr, args, types, ret_type, nodes)
	local count, signature = #types, concat(types)
	local suffix = "(" .. signature .. ")"
	local method_suffix = count > 0 and ("(" .. types[1] .. ":" .. concat(types, "", 2) .. ")")
	local pack = compile_pack(args)

	local readers

	for i = 1, count do
		if nodes[2][i].variant == NodeVariant.ExprLiteral then
			readers = readers or {}
			readers[i] = args[i]
		end
	end

	local literal = nodes[1].variant == NodeVariant.ExprLiteral and nodes[1].data[2]
	local last_name, last_sig, last_method, variants

	if literal then
		last_name, last_sig = literal, literal .. suffix
		last_method = method_suffix and (literal .. method_suffix)
	end

	return function(state)
		-- Evaluate arguments before the name
		local values = pack(state)
		local name = literal or expr(state)
		local sig, method_sig = last_sig, last_method

		if name ~= last_name or not sig then
			sig = name .. suffix
			method_sig = method_suffix and (name .. method_suffix)

			if #name <= 128 then
				last_name, last_sig, last_method, variants = name, sig, method_sig, nil
			end
		end

		local funcs = state.funcs
		local user_sig, user = sig, funcs[sig]

		if not user and method_sig then
			user_sig, user = method_sig, funcs[method_sig]
		end

		if user then
			check_string_return(state, state.funcs_ret[user_sig], ret_type)
			return user(state, values, types)
		end

		local builtins = wire_expression2_funcs
		local builtin = builtins[sig] or (method_sig and builtins[method_sig])

		if builtin then
			return call_string_builtin(state, builtin, values, types, ret_type, readers)
		end

		-- Limit the prefix cache to short signatures
		local cache

		if count <= 8 and name == last_name and #name <= 128 then
			if not variants then
				variants = {}
			end

			cache = variants
		end

		local length = #signature

		for fixed = count, 0, -1 do
			local index = (count - fixed) * 3 + 1
			local builtin_sig, array_sig, table_sig

			if cache and cache[index] then
				builtin_sig, array_sig, table_sig = cache[index], cache[index + 1], cache[index + 2]
			else
				local prefix = name .. "(" .. string.sub(signature, 1, length)
				builtin_sig, array_sig, table_sig = prefix .. "...)", prefix .. "..r)", prefix .. "..t)"

				if cache then
					cache[index], cache[index + 1], cache[index + 2] = builtin_sig, array_sig, table_sig
				end
			end

			builtin = builtins[builtin_sig]

			if builtin then
				if builtin_sig == "array(...)" then
					for i = 1, count do
						local ty = types[i]

						if BLOCKED_ARRAY_TYPES[ty] then
							state:forceThrow("Cannot use type " .. type_name(ty) .. " for argument #" .. i .. " in stringcall array creation")
						end
					end
				end

				return call_string_builtin(state, builtin, values, types, ret_type, readers)
			end

			local variadic_sig, fn = array_sig, funcs[array_sig]

			if fn then
				for i = fixed + 1, count do
					if BLOCKED_ARRAY_TYPES[types[i]] then
						state:forceThrow("Cannot pass array into variadic array function")
					end
				end
			else
				variadic_sig, fn = table_sig, funcs[table_sig]
			end

			if fn then
				check_string_return(state, state.funcs_ret[variadic_sig], ret_type)
				return fn(state, values, types)
			end

			if fixed > 0 then
				length = length - #types[fixed]
			end
		end

		state:forceThrow("No such function: " .. name .. "(" .. type_names(types) .. ")")
	end
end

local function charge_table_entry(state)
	local prf = state.prf + 1

	if prf > e2_tickquota then
		state:forceThrow("perf")
	end

	state.prf = prf
end

-- Charge each entry before evaluating it
local function charged_entry(read)
	return function(state)
		charge_table_entry(state)
		return (read(state))
	end
end

local function string_table(values, types, size)
	return setmetatable({ n = {}, ntypes = {}, s = values, stypes = types, size = size }, E2Table)
end

-- Preallocate small tables with unique string keys
local function compile_record(data, entries)
	local count = #entries

	if count > 4 then
		return
	end

	local seen, keys = {}, {}

	for i, entry in ipairs(data) do
		local key = entry[1]

		if key.variant ~= NodeVariant.ExprLiteral or not entries[i][4] then
			return
		end

		local name = key.data[2]

		if name == nil or seen[name] then
			return
		end

		seen[name], keys[i] = true, name
	end

	local k1, k2, k3, k4 = keys[1], keys[2], keys[3], keys[4]
	local v1, t1 = charged_entry(entries[1][2]), entries[1][3]

	if count == 1 then
		return function(state)
			return string_table({ [k1] = v1(state) }, { [k1] = t1 }, 1)
		end
	end

	local v2, t2 = charged_entry(entries[2][2]), entries[2][3]

	if count == 2 then
		return function(state)
			return string_table({ [k1] = v1(state), [k2] = v2(state) }, { [k1] = t1, [k2] = t2 }, 2)
		end
	end

	local v3, t3 = charged_entry(entries[3][2]), entries[3][3]

	if count == 3 then
		return function(state)
			local values = { [k1] = v1(state), [k2] = v2(state), [k3] = v3(state) }
			return string_table(values, { [k1] = t1, [k2] = t2, [k3] = t3 }, 3)
		end
	end

	local v4, t4 = charged_entry(entries[4][2]), entries[4][3]

	return function(state)
		local values = { [k1] = v1(state), [k2] = v2(state), [k3] = v3(state), [k4] = v4(state) }
		return string_table(values, { [k1] = t1, [k2] = t2, [k3] = t3, [k4] = t4 }, 4)
	end
end

-- Track aliases for reference types
local function global_setter(name, ty, delta)
	local previous = delta and ("$" .. name)

	if E2Lib.IOTableTypes[ty] then
		return function(state, value)
			local global = state.GlobalScope

			if previous then
				global[previous] = global[name]
			end

			global[name], global.vclk[name] = value, true

			local aliases = global.lookup[value]

			if aliases then
				aliases[name] = true
			else
				global.lookup[value] = { [name] = true }
			end
		end
	elseif previous then
		return function(state, value)
			local global = state.GlobalScope
			global[previous] = global[name]
			global[name], global.vclk[name] = value, true
		end
	end

	return function(state, value)
		local global = state.GlobalScope
		global[name], global.vclk[name] = value, true
	end
end

-- Leave the final index for the setter
local function compile_indices(self, expr, ty, indices, count, base)
	for i = 1, count do
		local index = indices[i]
		local key, key_ty = self:CompileExpr(index[1])

		local result_ty

		if index[2] then
			result_ty = self:CheckType(index[2])
		end

		local op, next_ty = self:GetOperator("indexget", { ty, key_ty, result_ty }, index[3])
		expr = compile_binary(self.scope, op, base, expr, index[1], key)
		base, ty = nil, next_ty -- Only the first index can have a bare identifier
	end

	return expr, ty
end

-- Chained assignments share the same RHS
---@param single RuntimeOperator?
---@return RuntimeOperator setter, boolean? evaluates_rhs
local function compile_setter(self, target, value_ty, single)
	local name, indices, trace = target[1].value, target[2], target[3]
	local var = self.scope:LookupVar(name)

	if #indices > 0 then
		if not var then
			self:Error("Variable (" .. name .. ") does not exist", trace)
		end

		var.trace_if_unused = nil
		local id = var.depth

		local function read(state)
			return state.Scopes[id][name]
		end

		local base, ty = compile_indices(self, read, var.type, indices, #indices - 1)
		local setter = indices[#indices]
		local key, key_ty = self:CompileExpr(setter[1])

		if setter[2] then
			local expected = self:CheckType(setter[2])

			if expected ~= value_ty then
				self:Error("Cannot assign type " .. type_name(value_ty) .. " to object expecting " .. type_name(expected), trace)
			end
		end

		local op = self:GetOperator("indexset", { ty, key_ty, value_ty }, setter[3])

		if #indices == 1 and setter[1].variant == NodeVariant.ExprLiteral then
			local literal = setter[1].data[2]

			return function(state, value)
				op(state, state.Scopes[id][name], literal, value)
			end
		end

		return function(state, value)
			op(state, base(state), key(state), value)
		end
	end

	if var then
		if var.type ~= value_ty then
			self:Error("Cannot assign type (" .. type_name(value_ty) .. ") to variable of type (" .. type_name(var.type) .. ")", trace)
		end

		if var.const then
			self:Error("Cannot assign to constant variable " .. name, trace)
		end

		var.initialized = true

		local id = var.depth

		if id ~= 0 then
			if single then
				return function(state)
					local value = single(state)
					state.Scopes[id][name] = value
				end, true
			end

			return function(state, value)
				state.Scopes[id][name] = value
			end
		end
	else
		self.global_scope:DeclVar(name, { type = value_ty, initialized = true, trace_if_unused = trace })
	end

	local delta = self.delta_vars[name]

	if single and not delta and not E2Lib.IOTableTypes[value_ty] then
		return function(state)
			local value = single(state)
			local global = state.GlobalScope
			global[name], global.vclk[name] = value, true
		end, true
	end

	return global_setter(name, value_ty, delta)
end

local function compile_update(self, trace, var, op, rhs)
	local lhs = Node.new(NodeVariant.ExprIdent, var, var.trace)
	local result = Node.new(NodeVariant.ExprArithmetic, { lhs, op, rhs }, trace)
	return self:CompileStmt(Node.new(NodeVariant.Assignment, { false, { { var, {}, trace } }, result }, trace))
end

-- Only literals and identifiers allow early dispatch
local function simple_argument(node)
	return node.variant == NodeVariant.ExprIdent or node.variant == NodeVariant.ExprLiteral
end

local function simple_arguments(receiver, nodes)
	if receiver and not simple_argument(receiver) then
		return false
	end

	for _, node in ipairs(nodes) do
		if not simple_argument(node) then
			return false
		end
	end

	return true
end

-- Evaluate the receiver first and omit it from types
local function compile_named_call(self, trace, name, nodes, receiver, used_as_stmt)
	local args, types = {}, {}
	local offset = receiver and 1 or 0

	for i, arg in ipairs(nodes) do
		args[i + offset], types[i] = self:CompileExpr(arg)
	end

	local meta_type

	if receiver then
		args[1], meta_type = self:CompileExpr(receiver)
	end

	local fn, variadic, user = self:GetFunction(name.value, types, meta_type, trace)

	if not fn then
		local prefix = receiver and ("No such method: " .. type_name(meta_type) .. ":") or "No such function: "
		self:Error(prefix .. name.value .. "(" .. type_names(types) .. ")", name.trace)
	end

	self.scope.data.ops = self.scope.data.ops + fn.cost

	local attrs = fn.attrs

	if used_as_stmt and attrs.nodiscard then
		self:Warning("The return value of this function cannot be discarded", trace)
	end

	if attrs.deprecated then
		local message = type(attrs.deprecated) == "string" and attrs.deprecated or ""
		self:Warning("Use of deprecated function (" .. name.value .. ") " .. message, trace)
	end

	if attrs.noreturn then
		self.scope.data.dead = true
	end

	local ret, op = fn.ret, fn.op

	if ret == "" then
		ret = nil
	end

	if user then
		if self.strict then
			return compile_user_call(fn, args, types), ret
		end

		local sig = fn.signature
		local kind = receiver and "method" or "function"

		local function dispatch(state, values, arg_types)
			local current = state.funcs[sig]

			if not current then
				state:forceThrow("No such " .. kind .. " defined at runtime: " .. sig)
			end

			return current(state, values, arg_types)
		end

		local fallback = compile_call(dispatch, args, types, variadic)

		if not simple_arguments(receiver, nodes) then
			return fallback, ret
		end

		local direct = compile_user_call(fn, args, types)

		return function(state)
			if state.funcs[sig] == op then
				return direct(state)
			end

			return fallback(state)
		end, ret
	elseif attrs.legacy then
		local legacy = { [#args + 2] = types }

		if not receiver then
			legacy[1] = {}
		end

		for i = 1, #args do
			legacy[i + 1] = { args[i] }
		end

		return function(state)
			return op(state, legacy)
		end, ret
	end

	return compile_call(op, args, types, variadic), ret
end

-- Unroll up to six statements in groups of three
local function compile_short_block(stmts, traces, cost, guarded, loop)
	local function group(i, rest)
		local first, second, third = stmts[i], stmts[i + 1], stmts[i + 2]
		local t1, t2, t3 = traces[i], traces[i + 1], traces[i + 2]

		return function(state)
			if i == 1 then
				state.prf = state.prf + cost

				if state.prf > e2_tickquota then
					error("perf", 0)
				end
			end

			state.trace = t1
			first(state)

			if not second or (guarded and state.__return__) then
				return
			end

			if loop and (state.__break__ or state.__continue__) then
				return
			end

			state.trace = t2
			second(state)

			if not third or (guarded and state.__return__) then
				return
			end

			if loop and (state.__break__ or state.__continue__) then
				return
			end

			state.trace = t3
			third(state)

			if not rest or (guarded and state.__return__) then
				return
			end

			if loop and (state.__break__ or state.__continue__) then
				return
			end

			rest(state)
		end
	end

	local rest = stmts[4] and group(4)
	return group(1, rest)
end

---@type table<NodeVariant, fun(self: Compiler, trace: Trace, data: table, used_as_stmt: boolean): RuntimeOperator|nil, string?>
local compile_visitors = {
	---@param data Node[]
	[NodeVariant.Block] = function(self, trace, data)
		local stmts, traces = {}, {}

		for _, node in ipairs(data) do
			if self.scope.data.dead then
				self:Warning("Unreachable code detected", node.trace, { { replace = "", at = node.trace } })
				break
			end

			local stmt = self:CompileStmt(node)

			if stmt then -- Skip compile-time declarations
				local i = #stmts + 1
				stmts[i], traces[i] = stmt, node.trace

				if node:isExpr() and node.variant ~= NodeVariant.ExprDynCall and node.variant ~= NodeVariant.ExprCall and node.variant ~= NodeVariant.ExprMethodCall then
					self:Warning("This expression has no effect", node.trace, { { replace = "", at = node.trace } })
				end
			end
		end

		for name, var in pairs(self.scope.vars) do
			if var.trace_if_unused then
				self:Warning("Unused variable: " .. name, var.trace_if_unused)
			end
		end

		local cost, nstmts = self.scope.data.ops, #stmts
		self.scope.data.ops = 0

		if nstmts == 0 then
			return function(state)
				state.prf = state.prf + cost

				if state.prf > e2_tickquota then
					error("perf", 0)
				end
			end
		elseif nstmts == 1 then
			-- A single return needs no control flags
			local direct = self.scope.data.return_expr
			local stmt, stmt_trace = direct or stmts[1], traces[1]

			return function(state)
				state.prf = state.prf + cost

				if state.prf > e2_tickquota then
					error("perf", 0)
				end

				state.trace = stmt_trace

				if direct then
					return (stmt(state))
				end

				stmt(state)
			end
		end

		local loop = self.scope:ResolveData("loop") or self.scope:ResolveData("switch_case")
		local guarded = loop or self.scope:ResolveData("function") ~= nil

		if nstmts <= 6 then
			return compile_short_block(stmts, traces, cost, guarded, loop)
		end

		if loop then
			return function(state) ---@param state RuntimeContext
				state.prf = state.prf + cost

				if state.prf > e2_tickquota then
					error("perf", 0)
				end

				for i = 1, nstmts do
					state.trace = traces[i]
					stmts[i](state)

					if state.__break__ or state.__return__ or state.__continue__ then
						break
					end
				end
			end
		elseif guarded then -- Only return can exit a function block
			return function(state) ---@param state RuntimeContext
				state.prf = state.prf + cost

				if state.prf > e2_tickquota then
					error("perf", 0)
				end

				for i = 1, nstmts do
					state.trace = traces[i]
					stmts[i](state)

					if state.__return__ then
						break
					end
				end
			end
		else -- Top level
			return function(state) ---@param state RuntimeContext
				state.prf = state.prf + cost

				if state.prf > e2_tickquota then
					error("perf", 0)
				end

				for i = 1, nstmts do
					state.trace = traces[i]
					stmts[i](state)
				end
			end
		end
	end,

	---@param data { [1]: Node?, [2]: Node }[]
	[NodeVariant.If] = function(self, trace, data)
		local chain = {} ---@type { [1]: RuntimeOperator?, [2]: RuntimeOperator, [3]: boolean }[]
		local dead, returns, els = true, true, false

		for i, ifeif in ipairs(data) do
			-- Skip empty scopes
			local push = declares_locals(ifeif[2])

			self:Scope(function(scope)
				local cond

				if ifeif[1] then -- if or elseif
					local expr, expr_ty = self:CompileExpr(ifeif[1])

					if expr_ty == "n" then -- Test numbers directly
						cond = expr
					else
						local op = self:GetOperator("is", { expr_ty }, trace)
						cond = function(state)
							return op(state, expr(state))
						end
					end
				else -- else block
					els = true
				end

				-- The condition runs before the push
				if push then
					scope:AddRuntimeScope()
				end

				chain[i] = { cond, self:CompileStmt(ifeif[2]), push }
				dead = dead and scope.data.dead
				returns = returns and scope.data.dead == "ret"
			end, true)
		end

		if els and dead then
			self.scope.data.dead = returns and "ret" or true
		end

		if #chain == 1 then -- Lone if
			local cond, block, push = chain[1][1], chain[1][2], chain[1][3]

			if not push then
				return function(state)
					if cond(state) ~= 0 then
						block(state)
					end
				end
			end

			return function(state)
				if cond(state) ~= 0 then
					state:PushScope()
					block(state)
					state:PopScope()
				end
			end
		end

		if #chain == 2 and els and not chain[1][3] and not chain[2][3] then
			local cond, yes, no = chain[1][1], chain[1][2], chain[2][2]

			return function(state)
				if cond(state) ~= 0 then
					yes(state)
				else
					no(state)
				end
			end
		end

		local nchain = #chain

		return function(state) ---@param state RuntimeContext
			for i = 1, nchain do
				local branch = chain[i]
				local cond = branch[1]

				if not cond or cond(state) ~= 0 then -- No condition for else
					if branch[3] then
						state:PushScope()
						branch[2](state)
						state:PopScope()
					else
						branch[2](state)
					end

					break
				end
			end
		end
	end,

	---@param data { [1]: Node, [2]: Node, [3]: boolean }
	[NodeVariant.While] = function(self, trace, data)
		local expr, block = self:Scope(function(scope)
			scope.data.loop = true
			return self:CompileExpr(data[1]), self:CompileStmt(data[2])
		end)

		if data[3] then
			-- do while
			return function(state) ---@param state RuntimeContext
				state:PushScope()
				repeat
					state.prf = state.prf + 1 / 20

					block(state)

					if state.__break__ then
						state.__break__ = false
						break
					elseif state.__return__ then
						break
					elseif state.__continue__ then
						state.__continue__ = false
					end
				until expr(state) == 0
				state:PopScope()
			end
		else
			return function(state) ---@param state RuntimeContext
				state:PushScope()

				while expr(state) ~= 0 do
					state.prf = state.prf + 1 / 20

					block(state)

					if state.__break__ then
						state.__break__ = false
						break
					elseif state.__return__ then
						break
					elseif state.__continue__ then
						state.__continue__ = false
					end
				end

				state:PopScope()
			end
		end
	end,

	---@param data { [1]: Token<string>, [2]: Node, [3]: Node, [4]: Node?, [5]: Node } var start stop step block
	[NodeVariant.For] = function(self, trace, data)
		local var_token, start, stop = data[1], self:CompileExpr(data[2]), self:CompileExpr(data[3])
		local get_step = data[4] and self:CompileExpr(data[4])

		local block = self:Scope(function(scope)
			scope.data.loop = true
			scope:DeclVar(var_token.value, { initialized = true, type = "n", trace_if_unused = var_token.trace })

			return self:CompileStmt(data[5])
		end)

		local var = var_token.value

		if var == "_" then -- Discard the loop variable
			return function(state) ---@param state RuntimeContext
				state:PushScope() -- One scope per loop
				local step = get_step and get_step(state) or 1

				for _ = start(state), stop(state), step do
					state.prf = state.prf + 1 / 20

					block(state)

					if state.__break__ then
						state.__break__ = false
						break
					elseif state.__return__ then
						break
					elseif state.__continue__ then
						state.__continue__ = false
					end
				end

				state:PopScope()
			end
		else
			return function(state) ---@param state RuntimeContext
				state:PushScope() -- One scope per loop
				local step, scope = get_step and get_step(state) or 1, state.Scope

				for i = start(state), stop(state), step do
					state.prf = state.prf + 1 / 20
					scope[var] = i

					block(state)

					if state.__break__ then
						state.__break__ = false
						break
					elseif state.__return__ then
						break
					elseif state.__continue__ then
						state.__continue__ = false
					end
				end

				state:PopScope()
			end
		end
	end,

	---@param data { [1]: Token<string>, [2]: Token<string>?, [3]: Token<string>, [4]: Token<string>, [5]: Node, [6]: Node } key key_type value value_type iterator block
	[NodeVariant.Foreach] = function(self, trace, data)
		local key, key_type, value, value_type = data[1], data[2] and self:CheckType(data[2]), data[3], self:CheckType(data[4])

		local item, item_ty = self:CompileExpr(data[5])

		if not key_type then -- Default to string keys for tables, numbers otherwise
			if item_ty == "t" then
				self:Warning("This key will default to type (string). Annotate it with :string or :number", key.trace)
				key_type = "s"
			else
				self:Warning("This key will default to type (number). Annotate it with :number / :type", key.trace)
				key_type = "n"
			end
		end

		local block = self:Scope(function(scope)
			scope.data.loop = true

			scope:DeclVar(key.value, { initialized = true, trace_if_unused = key.trace, type = key_type })
			scope:DeclVar(value.value, { initialized = true, trace_if_unused = value.trace, type = value_type })

			return self:CompileStmt(data[6])
		end)

		local into_iter = self:GetOperator("iter", { key_type, value_type, "=", item_ty }, trace)
		local key_name, value_name = key.value, value.value

		-- Skip discarded bindings
		local keep_key, keep_value = key_name ~= "_", value_name ~= "_"

		return function(state)
			local iter = into_iter(state, item(state))
			state:PushScope()
			local scope = state.Scope

			for k, v in iter() do
				state.prf = state.prf + 1 / 15

				if keep_key then
					scope[key_name] = k
				end

				if keep_value then
					scope[value_name] = v
				end

				block(state)

				if state.__break__ then
					state.__break__ = false
					break
				elseif state.__return__ then
					break
				elseif state.__continue__ then
					state.__continue__ = false
				end
			end

			state:PopScope()
		end
	end,

	---@param data { [1]: Node, [2]: { [1]: Node, [2]: Node }[], [3]: Node? }
	[NodeVariant.Switch] = function(self, trace, data)
		local expr, expr_ty = self:CompileExpr(data[1])
		local dead = true

		-- Cases share a scope when locals are declared
		local push = data[3] and declares_locals(data[3])

		for _, case in ipairs(data[2]) do
			if push then
				break
			end

			push = declares_locals(case[2])
		end

		local function compile_case(scope, body)
			scope.data.switch_case = true
			local block = self:CompileStmt(body)
			dead = dead and scope.data.dead == "ret"
			return block
		end

		-- Direct lookup requires literals and default equality
		local cases = {}
		local jumps = #data[2] >= 3 and (expr_ty == "s" or expr_ty == "n") and {}

		for i, case in ipairs(data[2]) do
			local cond, cond_ty = self:CompileExpr(case[1])
			local block = self:Scope(function(scope)
				return compile_case(scope, case[2])
			end, not push)

			local eq, _, _, plain = self:GetOperator("eq", { expr_ty, cond_ty }, case[1].trace)

			if jumps then
				local label = case[1].variant == NodeVariant.ExprLiteral and case[1].data[2]

				if not plain or not label or label ~= label then
					jumps = nil
				elseif not jumps[label] then
					jumps[label] = i -- First match wins
				end
			end

			cases[i] = { cond, eq, block }
		end

		local default = data[3] and self:Scope(function(scope)
			return compile_case(scope, data[3])
		end, not push)

		if dead and default then -- All paths terminate
			self.scope.data.dead = "ret"
		end

		local ncases = #cases

		if jumps then
			local blocks = {}

			for i = 1, ncases do
				blocks[i] = cases[i][3]
			end

			return function(state)
				local first = jumps[expr(state)]

				if push then
					state:PushScope()
				end

				if first then
					for i = first, ncases do
						blocks[i](state)

						if state.__break__ or state.__return__ or state.__continue__ then
							break
						end
					end
				end

				if default and not (state.__break__ or state.__return__ or state.__continue__) then
					default(state)
				end

				state.__break__ = false

				if push then
					state:PopScope()
				end
			end
		end

		return function(state) ---@param state RuntimeContext
			local value, matched = expr(state), false

			if push then
				state:PushScope()
			end

			-- Fall through after the first match
			for i = 1, ncases do
				local case = cases[i]

				if matched or case[2](state, value, case[1](state)) ~= 0 then
					matched = true
					case[3](state)

					if state.__break__ or state.__return__ or state.__continue__ then
						break
					end
				end
			end

			if default and not (state.__break__ or state.__return__ or state.__continue__) then
				default(state)
			end

			state.__break__ = false

			if push then
				state:PopScope()
			end
		end
	end,

	---@param data { [1]: Node, [2]: Token<string>, [3]: Token<string>?, [4]: Node }
	[NodeVariant.Try] = function(self, trace, data)
		local err_var, err_ty = data[2], data[3]
		local try_block = self:Scope(function()
			return self:CompileStmt(data[1])
		end)

		if err_ty then
			self:Assert(err_ty.value == "string", "Error type can only be string, for now", err_ty.trace)
		else
			self:Warning("You should explicitly annotate the error type as :string", err_var.trace, { { replace = err_var.value .. ":string", at = err_var.trace } })
		end

		local err_name = err_var.value
		local catch_block = self:Scope(function(scope)
			scope:DeclVar(err_name, { initialized = true, trace_if_unused = err_var.trace, type = "s" })
			return self:CompileStmt(data[4])
		end)

		self.scope.data.ops = self.scope.data.ops + 5

		return function(state) ---@param state RuntimeContext
			local scopes, scope, scope_id = state.Scopes, state.Scope, state.ScopeID

			state:PushScope()
			local ok, err = pcall(try_block, state)

			if ok then
				state:PopScope()
				return
			end

			-- Restore the caller's scope stack
			state.Scopes, state.Scope, state.ScopeID = scopes, scope, scope_id

			for i = #scopes, scope_id + 1, -1 do
				scopes[i] = nil
			end

			local catchable, msg = E2Lib.unpackException(err)

			if not catchable then
				error(err, 0)
			end

			state:PushScope()
			state.Scope[err_name] = type(msg) == "string" and msg or ""
			catch_block(state)
			state:PopScope()
		end
	end,

	---@param data { [1]: Token<string>, [2]: Token<string>?, [3]: Token<string>, [4]: Parameter[], [5]: Node }
	[NodeVariant.Function] = function(self, trace, data)
		local name = data[3]

		local return_type

		if data[1] then
			return_type = self:CheckType(data[1])
		end

		local meta_type

		if data[2] then
			meta_type = self:Assert(self:CheckType(data[2]), "Cannot use void as meta type", trace)
		end

		local param_types, param_names, variadic_ind, variadic_ty = {}, {}

		if data[4] then -- Has parameters
			local existing = {}

			for i, param in ipairs(data[4]) do
				if param.type then
					local t = self:Assert(self:CheckType(param.type), "Cannot use void as parameter type", param.name.trace)

					if param.variadic then
						self:Assert(i == #data[4], "Variadic parameter must be last", param.name.trace)
						self:Assert(t == "r" or t == "t", "Variadic parameter must be of type array or table", param.type.trace)
						variadic_ind, variadic_ty = i, t
					end

					param_types[i] = t
				elseif param.variadic then
					self:Error("Variadic parameter requires explicit type", param.name.trace)
				else
					param_types[i] = "n"
					self:Warning("Use of implicit parameter type is deprecated (add :number)", param.name.trace, { { replace = param.name.value .. ":number", at = param.name.trace } })
				end

				if param.name.value ~= "_" and existing[param.name.value] then
					self:Error("Variable '" .. param.name.value .. "' is already used as a parameter", param.name.trace)
				else
					param_names[i] = param.name.value
					existing[param.name.value] = true
				end
			end
		end

		if self.strict and not (self.scope:IsGlobalScope() or (self.include and self.scope:Depth() == 1)) then
			self:Warning("Functions should be in the top scope, nesting them does nothing", trace)
		end

		local sig = variadic_ty and (concat(param_types, "", 1, #param_types - 1) .. ".." .. variadic_ty) or concat(param_types)

		local fn_data, lookup_variadic, userfunction = self:GetFunction(name.value, param_types, meta_type, trace, sig)

		if fn_data then
			if not userfunction then
				if not lookup_variadic or variadic_ind == 1 then -- Allow more specific overloads
					self:Error("Cannot overwrite existing function: " .. (meta_type and (type_name(meta_type) .. ":") or "") .. name.value .. "(" .. type_names(fn_data.args) .. ")", name.trace)
				end
			else
				if return_type then
					self:Assert(fn_data.ret == return_type, "Cannot override with differing return type", trace)
				else
					self:Assert(fn_data.ret == nil, "Cannot override function returning void with differing return type", trace)
				end

				if not self.strict then
					self:Warning("Do not override functions. This is a hard error with @strict.", trace)
				else
					self:Error("Cannot override existing function '" .. name.value .. "'", trace)
				end
			end
		end

		local registry = self.user_functions

		if meta_type then
			registry = self.user_methods[meta_type] or {}
			self.user_methods[meta_type] = registry
		end

		local overloads = registry[name.value] or {}
		registry[name.value] = overloads

		if variadic_ty then
			local opposite = variadic_ty == "r" and "t" or "r"

			if overloads[string.sub(sig, 1, -2) .. opposite] then
				self:Error("Cannot override variadic " .. type_name(opposite) .. " function with variadic " .. type_name(variadic_ty) .. " function to avoid ambiguity.", trace)
			end
		end

		local full_sig = name.value .. "(" .. (meta_type and (meta_type .. ":") or "") .. sig .. ")"
		local fn = {
			args = param_types, ret = return_type, meta = meta_type, attrs = {},
			cost = variadic_ty and 10 or (self.strict and 5 or 8), signature = full_sig
		}

		overloads[sig] = fn -- Register before compiling recursive calls

		if meta_type then
			table.insert(param_names, 1, "This")
			table.insert(param_types, 1, meta_type)
		end

		-- Reuse idle stacks only. Lambdas can capture locals.
		local block, idle

		local function enter(state, scope)
			local scopes, id, caller = state.Scopes, state.ScopeID, state.Scope

			local stack = idle

			if stack then
				idle = nil
				stack[0], stack[1] = state.GlobalScope, scope
			else
				stack = { [0] = state.GlobalScope, scope }
			end

			state.Scopes, state.Scope, state.ScopeID = stack, scope, 1

			local result = block(state)

			state.Scopes, state.ScopeID, state.Scope = scopes, id, caller

			if stack[2] == nil then
				stack[0], stack[1] = nil, nil
				idle = stack
			end

			if state.__return__ then
				result = state.__returnval__
				state.__return__, state.__returnval__ = false, nil
			end

			return result
		end

		fn.enter, fn.params, fn.variadic_ty = enter, param_names, variadic_ty
		local fixed = #param_names - (variadic_ty and 1 or 0)

		if variadic_ty then
			local rest = param_names[fixed + 1]
			local offset = meta_type and 1 or 0 -- Skip the receiver

			function fn.op(state, args, arg_types)
				local scope = { vclk = NO_VCLK }

				for i = 1, fixed do
					scope[param_names[i]] = args[i]
				end

				local count = (arg_types and #arg_types + offset or #args) - fixed

				if variadic_ty == "r" then
					local array = {}

					for i = 1, count do
						array[i] = args[fixed + i]
					end

					scope[rest] = array
				else
					local values, types = {}, {}

					for i = 1, count do
						values[i], types[i] = args[fixed + i], arg_types[fixed + i - offset]
					end

					scope[rest] = setmetatable({ s = {}, stypes = {}, n = values, ntypes = types, size = count }, E2Table)
				end

				return enter(state, scope)
			end
		else
			local bind = compile_bindings(param_names)

			function fn.op(state, args)
				return enter(state, bind(args))
			end
		end

		self:IsolatedScope(function(scope)
			for i, ty in ipairs(param_types) do
				local param = data[4] and data[4][i - (meta_type and 1 or 0)]
				scope:DeclVar(param_names[i], { type = ty, trace_if_unused = param and param.name.trace or trace, initialized = true })
			end

			scope.data["function"] = { name.value, fn }

			block = self:CompileStmt(data[5])

			if fn.ret and not scope.data.dead then
				self:Error("This function must return a value of type '" .. type_name(fn.ret) .. "' on all code paths", data[1] and data[1].trace or trace)
			end
		end)

		if fn_data and userfunction then -- Check inferred return types too
			self:Assert(fn.ret == fn_data.ret, "Cannot override with differing return type", trace)
		end

		if return_type then
			if fn.ret ~= return_type then
				self:Error("Function " .. name.value .. " expects to return type (" .. type_name(return_type) .. ") but got type (" .. type_name(fn.ret) .. ")", trace)
			end
		else
			return_type = fn.ret
		end

		if not self.strict then
			local op = fn.op

			return function(state)
				state.funcs[full_sig] = op
				state.funcs_ret[full_sig] = return_type
			end
		end
	end,

	---@param data string
	[NodeVariant.Include] = function(self, trace, data)
		local include = self.includes[data]
		self:Assert(include and include[1], "Problem including file '" .. data .. "'", trace)

		if not include[2] then
			include[2] = true -- Prevent recursive includes

			for var in pairs(include[3]) do -- Merge delta variables
				self.delta_vars[var] = true
			end

			local last_file = self.include
			self.include = data
			self.warnings[data] = self.warnings[data] or {}

			local status, script = self:IsolatedScope(function(_)
				return pcall(self.CompileStmt, self, include[1])
			end)

			self.include = last_file

			if not status then
				include[2] = false

				if self.IncludeError then
					error(script, 0)
				end

				local reason = type(script) == "table" and script.message or tostring(script)

				if string.find(reason, "C stack overflow", 1, true) then
					reason = "Include depth too deep"
				end

				self.IncludeError = true
				self:Error("include '" .. data .. "' -> " .. reason, trace)
			end

			local nwarnings = #self.warnings[data]

			if nwarnings ~= 0 then
				self:Warning("include '" .. data .. "' has " .. nwarnings .. " warning(s).", trace)
			end

			include[2] = script
		end

		return function(state) ---@param state RuntimeContext
			local s_scopes, s_scopeid, s_scope = state.Scopes, state.ScopeID, state.Scope

			local scope = { vclk = {} } -- Includes share globals
			state.Scope = scope
			state.ScopeID = 1
			state.Scopes = { [0] = state.GlobalScope, [1] = scope }

			include[2](state)

			state.Scopes, state.ScopeID, state.Scope = s_scopes, s_scopeid, s_scope
		end
	end,

	---@param data {}
	[NodeVariant.Continue] = function(self, trace, data)
		self.scope.data.dead = true

		return function(state) ---@param state RuntimeContext
			state.__continue__ = true
		end
	end,

	---@param data {}
	[NodeVariant.Break] = function(self, trace, data)
		self.scope.data.dead = true

		return function(state) ---@param state RuntimeContext
			state.__break__ = true
		end
	end,

	---@param data Node?
	[NodeVariant.Return] = function(self, trace, data)
		local fn_info = self.scope:ResolveData("function")
		self:Assert(fn_info, "Cannot use `return` outside of a function", trace)

		self.scope.data.dead = "ret"

		local retval, ret_ty

		if data then
			retval, ret_ty = self:CompileExpr(data)
		end

		local name, fn = fn_info[1], fn_info[2]

		if fn.ret then
			if fn.ret ~= ret_ty then
				self:Error("Function " .. name .. " expects return type (" .. type_name(fn.ret) .. ") but was given (" .. type_name(ret_ty) .. ")", trace)
			end
		else
			fn.ret = ret_ty
		end

		if ret_ty then
			if self.scope.data["function"] then
				self.scope.data.return_expr = retval
			end

			return function(state) ---@param state RuntimeContext
				state.__returnval__, state.__return__ = retval(state), true
			end
		else -- Void return
			return function(state) ---@param state RuntimeContext
				state.__returnval__, state.__return__ = nil, true
			end
		end
	end,

	---@param data { [1]: boolean, [2]: { [1]: Token<string>, [2]: { [1]: Node, [2]: Token<string>?, [3]: Trace }[] }[], [3]: Node } is_local, vars, value
	[NodeVariant.Assignment] = function(self, trace, data)
		local value, value_ty = self:CompileExpr(data[3])

		if data[1] then
			-- Write locals directly to the current scope
			local var_name = data[2][1][1].value
			local old = self.scope.vars[var_name]

			if old then
				self:Warning("Do not redeclare existing variable " .. var_name, trace)

				if old.const then
					self:Error("Cannot redeclare constant variable", trace)
				end
			end

			self.scope:DeclVar(var_name, { initialized = true, trace_if_unused = data[2][1][1].trace, type = value_ty })

			return function(state) ---@param state RuntimeContext
				state.Scope[var_name] = value(state)
			end
		end

		local targets, count = data[2], #data[2]

		if count == 1 then
			local setter, direct = compile_setter(self, targets[1], value_ty, value)

			if direct then
				return setter
			end

			return function(state)
				setter(state, value(state))
			end
		end

		local setters = {}

		for i = 1, count do
			setters[i] = compile_setter(self, targets[i], value_ty)
		end

		return function(state)
			local val = value(state)

			for i = 1, count do
				setters[i](state, val)
			end
		end
	end,

	---@param data { [1]: Token<string>, [2]: Node }
	[NodeVariant.Const] = function(self, trace, data)
		local name, expr, expr_ty = data[1].value, self:CompileExpr(data[2])

		if self.scope.vars[name] then
			self:Error("Cannot redeclare existing variable " .. name, trace)
		end

		self.scope:DeclVar(name, { type = expr_ty, initialized = true, const = true, trace_if_unused = data[1].trace })

		return function(state)
			state.Scope[name] = expr(state)
		end
	end,

	---@param data Token<string>
	[NodeVariant.Increment] = function(self, trace, data)
		return compile_update(self, trace, data, Operator.Add, Node.new(NodeVariant.ExprLiteral, { "n", 1 }, trace))
	end,

	---@param data Token<string>
	[NodeVariant.Decrement] = function(self, trace, data)
		return compile_update(self, trace, data, Operator.Sub, Node.new(NodeVariant.ExprLiteral, { "n", 1 }, trace))
	end,

	---@param data { [1]: Token<string>, [2]: Operator, [3]: Node }
	[NodeVariant.CompoundArithmetic] = function(self, trace, data)
		return compile_update(self, trace, data[1], data[2], data[3])
	end,

	---@param data { [1]: Node, [2]: Node }
	[NodeVariant.ExprDefault] = function(self, trace, data)
		local cond, cond_ty = self:CompileExpr(data[1])
		local expr, expr_ty = self:CompileExpr(data[2])

		self:Assert(cond_ty == expr_ty, "Cannot use default (?:) operator with differing types", trace)

		local op = self:GetOperator("is", { cond_ty }, trace)

		if cond_ty == "n" then -- operator_is on a number is just ~= 0
			return function(state) ---@param state RuntimeContext
				local iff = cond(state)

				if iff ~= 0 then
					return iff
				end

				return (expr(state))
			end, cond_ty
		end

		return function(state) ---@param state RuntimeContext
			local iff = cond(state)

			if op(state, iff) ~= 0 then
				return iff
			end

			return (expr(state))
		end, cond_ty
	end,

	---@param data { [1]: Node, [2]: Node, [3]: Node }
	[NodeVariant.ExprTernary] = function(self, trace, data)
		local cond, cond_ty = self:CompileExpr(data[1])
		local iff, iff_ty = self:CompileExpr(data[2])
		local els, els_ty = self:CompileExpr(data[3])

		self:Assert(iff_ty == els_ty, "Cannot use ternary (A ? B : C) operator with differing types", trace)

		local op = self:GetOperator("is", { cond_ty }, trace)

		if cond_ty == "n" then
			return function(state) ---@param state RuntimeContext
				if cond(state) ~= 0 then
					return (iff(state))
				end

				return (els(state))
			end, iff_ty
		end

		return function(state) ---@param state RuntimeContext
			if op(state, cond(state)) ~= 0 then
				return (iff(state))
			end

			return (els(state))
		end, iff_ty
	end,

	---@param data { [1]: string, [2]: string|number|table }
	[NodeVariant.ExprLiteral] = function(self, trace, data)
		local val = data[2]
		self.scope.data.ops = self.scope.data.ops + 0.125

		return function()
			return val
		end, data[1]
	end,

	---@param data Token<string>
	[NodeVariant.ExprIdent] = function(self, trace, data)
		local name = data.value
		local var = resolve_variable(self, name, trace)
		self.scope.data.ops = self.scope.data.ops + 0.25

		local id = var.depth

		if id == 0 then
			return function(state)
				return state.GlobalScope[name]
			end, var.type
		end

		return function(state)
			return state.Scopes[id][name]
		end, var.type
	end,

	---@param data Token<string>
	[NodeVariant.ExprConstant] = function(self, trace, data)
		local constant = wire_expression2_constants[data.value]

		if not constant then
			self:Error("Invalid constant: " .. data.value, trace)
		end

		local value = constant.value

		if type(value) ~= "table" then
			return self:CompileExpr(constant_node(self, data.value, value, trace))
		end

		local out = {}

		for i, item in ipairs(value) do
			out[i] = constant_node(self, data.value, item, trace)
		end

		return self:CompileExpr(Node.new(NodeVariant.ExprArray, out, trace))
	end,

	---@param data Node[]|{ [1]: Node, [2]: Node }[]
	[NodeVariant.ExprArray] = function(self, trace, data)
		if #data == 0 then
			return empty_array, "r"
		elseif data[1][2] then -- key value array
			---@cast data { [1]: Node, [2]: Node }[] # Key value pair arguments

			local keys, values, count = {}, {}, #data

			for i, entry in ipairs(data) do
				local key, key_ty = self:CompileExpr(entry[1])

				if key_ty ~= "n" then
					self:Error("Cannot use type " .. type_name(key_ty) .. " as array key", entry[1].trace)
				end

				local value, ty = self:CompileExpr(entry[2])

				if BLOCKED_ARRAY_TYPES[ty] then
					self:Error("Cannot use type " .. type_name(ty) .. " as array value", entry[2].trace)
				end

				keys[i], values[i] = key, value
			end

			return function(state)
				local array = {}

				for i = 1, count do
					charge_table_entry(state)
					local key = keys[i](state)
					array[key] = values[i](state)
				end

				return array
			end, "r"
		else
			local args, count = {}, #data

			for k, arg in ipairs(data) do
				local value, ty = self:CompileExpr(arg)

				if BLOCKED_ARRAY_TYPES[ty] then
					self:Error("Cannot use type " .. type_name(ty) .. " as array value", trace)
				end

				args[k] = value
			end

			if count <= 4 then
				for i = 1, count do
					args[i] = charged_entry(args[i])
				end

				return compile_array(args), "r"
			end

			return function(state)
				local array = {}

				for i = 1, count do
					charge_table_entry(state)
					array[i] = args[i](state)
				end

				return array
			end, "r"
		end
	end,

	[NodeVariant.ExprTable] = function(self, trace, data)
		if #data == 0 then
			return new_e2_table, "t"
		elseif data[1][2] then
			---@cast data { [1]: Node, [2]: Node }[] # Key value pair arguments

			-- Repeated keys replace the value and type
			local entries, count = {}, #data

			for i, entry in ipairs(data) do
				local key, key_ty = self:CompileExpr(entry[1])
				local value, value_ty = self:CompileExpr(entry[2])

				if key_ty ~= "s" and key_ty ~= "n" then
					self:Error("Cannot use type " .. type_name(key_ty) .. " as table key", entry[1].trace)
				end

				entries[i] = { key, value, value_ty, key_ty == "s" }
			end

			local record = compile_record(data, entries)

			if record then
				return record, "t"
			end

			return function(state)
				local s, stypes, n, ntypes, size = {}, {}, {}, {}, 0

				for i = 1, count do
					charge_table_entry(state)

					local entry = entries[i]
					local key = entry[1](state)
					local values, types = n, ntypes

					if entry[4] then
						values, types = s, stypes
					end

					if types[key] == nil then
						size = size + 1
					end

					values[key], types[key] = entry[2](state), entry[3]
				end

				return setmetatable({ n = n, ntypes = ntypes, s = s, stypes = stypes, size = size }, E2Table)
			end, "t"
		else
			---@cast data Node[]
			local args, argtypes, len = {}, {}, #data

			for k, arg in ipairs(data) do
				args[k], argtypes[k] = self:CompileExpr(arg)
			end

			return function(state) ---@param state RuntimeContext
				local array, arraytypes = {}, {}

				for i = 1, len do
					charge_table_entry(state)
					array[i] = args[i](state)
					arraytypes[i] = argtypes[i]
				end

				return setmetatable({ n = array, ntypes = arraytypes, s = {}, stypes = {}, size = len }, E2Table)
			end, "t"
		end
	end,

	---@param data { [1]: Parameter[], [2]: Node }
	[NodeVariant.ExprFunction] = function(self, trace, data)
		---@type EnvFunction
		local fn, param_names, param_types = { attrs = {} }, {}, {}

		local block = self:Scope(function(scope)
			scope.data["function"] = { "<anonymous>", fn }

			for i, param in ipairs(data[1]) do
				self:Assert(param.type, "Cannot omit parameter type for lambda, annotate with :<type>", param.name.trace)
				param_names[i], param_types[i] = param.name.value, self:Assert(self:CheckType(param.type), "Cannot use void as parameter", param.name.trace)
				self:Assert(not param.variadic, "Variadic lambdas are not supported, use an array instead", param.name.trace)

				scope:DeclVar(param.name.value, { type = param_types[i], initialized = true, trace_if_unused = param.name.trace })
			end

			local body = self:CompileStmt(data[2])

			if fn.ret and not scope.data.dead then
				self:Error("Not all codepaths return a value of type '" .. type_name(fn.ret) .. "'", trace)
			end

			return body
		end)

		local ret = fn.ret
		local expected_sig = concat(param_types)
		local bind = compile_bindings(param_names)

		self.scope.data.ops = self.scope.data.ops + 25

		return function(state)
			local after = state.ScopeID + 1
			local captured = {}

			for i = 0, after - 1 do
				captured[i] = state.Scopes[i]
			end

			-- Recursive calls need separate stacks
			local idle

			return E2Lib.Lambda.new(
				expected_sig,
				ret,
				function(args)
					local s_scopes, s_scope, s_scopeid = state.Scopes, state.Scope, state.ScopeID

					state.prf = state.prf + 10

					local scopes = idle

					if scopes then
						idle = nil
					else
						scopes = {}

						for i = 0, after - 1 do
							scopes[i] = captured[i]
						end
					end

					local scope = bind(args)
					scopes[after] = scope
					state.Scopes, state.ScopeID, state.Scope = scopes, after, scope

					local result = block(state)

					state.ScopeID, state.Scope, state.Scopes = s_scopeid, s_scope, s_scopes
					scopes[after] = nil
					idle = scopes

					if state.__return__ then
						result = state.__returnval__
						state.__return__, state.__returnval__ = false, nil
					end

					return result
				end
			)
		end, "f"
	end,

	[NodeVariant.ExprArithmetic] = handle_infix_operation,

	---@param data { [1]: Node, [2]: Operator, [3]: self }
	[NodeVariant.ExprLogicalOp] = function(self, trace, data)
		local lhs, lhs_ty = self:CompileExpr(data[1])
		local rhs, rhs_ty = self:CompileExpr(data[3])

		local op_lhs, op_lhs_ret = self:GetOperator("is", { lhs_ty }, trace)
		local op_rhs, op_rhs_ret = self:GetOperator("is", { rhs_ty }, trace)

		if op_lhs_ret ~= "n" then
			self:Error("Cannot perform logical operation on type " .. type_name(op_lhs_ret), trace)
		end

		if op_rhs_ret ~= "n" then
			self:Error("Cannot perform logical operation on type " .. type_name(op_rhs_ret), trace)
		end

		if lhs_ty == "n" and rhs_ty == "n" then -- operator_is on a number is just ~= 0
			if data[2] == Operator.Or then
				return function(state)
					return (lhs(state) ~= 0 or rhs(state) ~= 0) and 1 or 0
				end, "n"
			else -- AND
				return function(state)
					return (lhs(state) ~= 0 and rhs(state) ~= 0) and 1 or 0
				end, "n"
			end
		end

		if data[2] == Operator.Or then
			return function(state)
				return ((op_lhs(state, lhs(state)) ~= 0) or (op_rhs(state, rhs(state)) ~= 0)) and 1 or 0
			end, "n"
		else -- AND
			return function(state)
				return (op_lhs(state, lhs(state)) ~= 0 and op_rhs(state, rhs(state)) ~= 0) and 1 or 0
			end, "n"
		end
	end,

	[NodeVariant.ExprBinaryOp] = handle_infix_operation,
	[NodeVariant.ExprComparison] = handle_infix_operation,

	[NodeVariant.ExprEquals] = function(self, trace, data)
		local lhs, lhs_ty = self:CompileExpr(data[1])
		local rhs, rhs_ty = self:CompileExpr(data[3])

		self:Assert(lhs_ty == rhs_ty, "Cannot perform equality operation on differing types", trace)

		local op, op_ret, legacy, default = self:GetOperator("eq", { lhs_ty, rhs_ty }, trace)

		if op_ret ~= "n" then
			self:Error("Cannot perform equality operation on type " .. type_name(lhs_ty), trace)
		end

		if default then -- Inline default equality
			local literal = data[3].variant == NodeVariant.ExprLiteral and data[3].data[2]

			if data[2] == Operator.Eq then
				if literal then
					return function(state)
						return lhs(state) == literal and 1 or 0
					end, "n"
				end

				return function(state)
					return lhs(state) == rhs(state) and 1 or 0
				end, "n"
			else
				if literal then
					return function(state)
						return lhs(state) ~= literal and 1 or 0
					end, "n"
				end

				return function(state)
					return lhs(state) ~= rhs(state) and 1 or 0
				end, "n"
			end
		end

		if data[2] == Operator.Eq then
			if legacy then
				local largs = { [1] = {}, [2] = { lhs }, [3] = { rhs }, [4] = { lhs_ty, rhs_ty } }

				return function(state)
					return op(state, largs)
				end, "n"
			else
				return function(state)
					return op(state, lhs(state), rhs(state))
				end, "n"
			end
		elseif data[2] == Operator.Neq then
			if legacy then
				local largs = { [1] = {}, [2] = { lhs }, [3] = { rhs }, [4] = { lhs_ty, rhs_ty } }

				return function(state)
					return op(state, largs) == 0 and 1 or 0
				end, "n"
			else
				return function(state)
					return op(state, lhs(state), rhs(state)) == 0 and 1 or 0
				end, "n"
			end
		end
	end,

	[NodeVariant.ExprBitShift] = handle_infix_operation,

	---@param data { [1]: Operator, [2]: Node, [3]: self }
	[NodeVariant.ExprUnaryOp] = function(self, trace, data)
		local exp, ty = self:CompileExpr(data[2])

		if data[1] == Operator.Not then -- Negate operator_is
			local op = self:GetOperator("is", { ty }, trace)

			if ty == "n" then
				return function(state)
					return exp(state) == 0 and 1 or 0
				end, "n"
			end

			return function(state)
				return op(state, exp(state)) == 0 and 1 or 0
			end, "n"
		elseif data[1] == Operator.Sub then -- Negate
			local op, op_ret, legacy = self:GetOperator("neg", { ty }, trace)

			if legacy then
				local largs = { [1] = {}, [2] = { exp }, [3] = { ty } }

				return function(state)
					return op(state, largs)
				end, op_ret
			else
				return function(state)
					return op(state, exp(state))
				end, op_ret
			end
		end
	end,

	---@param data { [1]: Operator, [2]: Token<string> }
	[NodeVariant.ExprUnaryWire] = function(self, trace, data)
		local var_name = data[2].value
		local var = resolve_variable(self, var_name, trace)

		if data[1] == Operator.Dlt then -- $
			self:Warning("Delta operator ($) is deprecated. Recommended to handle variable differences yourself.", trace)
			self:Assert(var.depth == 0, "Delta operator ($) can not be used on temporary variables", trace)

			local sub_op, sub_ty = self:GetOperator("sub", { var.type, var.type }, trace)
			local previous = "$" .. var_name

			return function(state)
				local global = state.GlobalScope
				return sub_op(state, global[var_name], global[previous])
			end, sub_ty
		elseif data[1] == Operator.Trg then -- ~
			return function(state) ---@param state RuntimeContext
				return state.triggerinput == var_name and 1 or 0
			end, "n"
		elseif data[1] == Operator.Imp then -- ->
			if self.inputs[3][var_name] then
				return function(state) ---@param state RuntimeContext
					return IsValid(state.entity.Inputs[var_name].Src) and 1 or 0
				end, "n"
			elseif self.outputs[3][var_name] then
				return function(state) ---@param state RuntimeContext
					local tbl = state.entity.Outputs[var_name].Connected
					local ret = #tbl

					for i = 1, ret do
						if not IsValid(tbl[i].Entity) then
							ret = ret - 1
						end
					end

					return ret
				end, "n"
			else
				self:Error("Can only use connected (->) operator on inputs or outputs", trace)
			end
		end
	end,

	---@param data { [1]: Node, [2]: Index[] }
	[NodeVariant.ExprIndex] = function(self, trace, data)
		local expr, expr_ty = self:CompileExpr(data[1])
		return compile_indices(self, expr, expr_ty, data[2], #data[2], data[1])
	end,

	---@param data { [1]: Token<string>, [2]: Node[] }
	[NodeVariant.ExprCall] = function(self, trace, data, used_as_stmt)
		local name, first = data[1], data[2][1]

		if name.value == "changed" and first and first.variant == NodeVariant.ExprIdent and self.inputs[3][first.data.value] then
			self:Warning("Use ~ instead of changed() for inputs", trace, { { replace = "~" .. first.data.value, at = trace } })
		end

		return compile_named_call(self, trace, name, data[2], nil, used_as_stmt)
	end,

	---@param data { [1]: Node, [2]: Token<string>, [3]: Node[] }
	[NodeVariant.ExprMethodCall] = function(self, trace, data, used_as_stmt)
		return compile_named_call(self, trace, data[2], data[3], data[1], used_as_stmt)
	end,

	---@param data { [1]: Node, [2]: Node[], [3]: Token<string>? }
	[NodeVariant.ExprDynCall] = function(self, trace, data)
		local expr, expr_ty = self:CompileExpr(data[1])

		local args, arg_types = {}, {}

		for i, arg in ipairs(data[2]) do
			args[i], arg_types[i] = self:CompileExpr(arg)
		end

		local ret_type = data[3] and self:CheckType(data[3])

		if expr_ty == "s" then
			self:Warning("String calls are deprecated. Use lambdas instead. This will be an error on @strict in the future.", trace)
			self.scope.data.ops = self.scope.data.ops + 25

			return compile_string_call(expr, args, arg_types, ret_type, data), ret_type
		elseif expr_ty == "f" then
			local pack = compile_pack(args)
			local sig = concat(arg_types)
			local name = data[1].variant == NodeVariant.ExprIdent and data[1].data.value or "unknown"

			return function(state)
				---@type E2Lambda
				local f = expr(state)

				if f == nil then
					state:forceThrow("An uninitialized lambda (" .. name .. ") was called")
				end

				if f.arg_sig ~= sig then
					state:forceThrow("Incorrect arguments passed to lambda, expected (" .. sig_names(f.arg_sig) .. ") got (" .. type_names(arg_types) .. ")")
				elseif f.ret ~= ret_type then
					state:forceThrow("Expected type " .. type_name(ret_type) .. " from lambda, got " .. type_name(f.ret))
				else
					return f.fn(pack(state))
				end
			end, ret_type
		else
			self:Error("Cannot call type of " .. type_name(expr_ty), trace)
		end
	end,

	---@param data { [1]: Token<string>, [2]: Parameter[], [3]: Node }
	[NodeVariant.Event] = function(self, trace, data)
		self:AssertW(
			self.scope:IsGlobalScope() or (self.include and self.scope:Depth() == 1),
			"Events cannot be nested inside of statements, they are compile time constructs. This will become a hard error in the future!",
			trace
		)

		---@type string, { [1]: string, [2]: string, [3]: Trace }[]
		local name, params = data[1].value, {}

		for i, param in ipairs(data[2]) do
			local param_type = param.type and self:CheckType(param.type)

			if not param_type then
				self:Warning("Use of implicit parameter type is deprecated", param.name.trace, { { replace = param.name.value .. ":number", at = param.name.trace } })
				param_type = "n"
			end

			params[i] = { param.name.value, param_type, param.name.trace }
		end

		local event = self:Assert(E2Lib.Env.Events[name], "No such event exists: '" .. name .. "'", trace)

		if #params > #event.args then
			local extra_arg_types = {}

			for i = #event.args + 1, #params do
				extra_arg_types[#extra_arg_types + 1] = params[i][2]
			end

			self:Error("Event '" .. name .. "' does not take arguments (" .. type_names(extra_arg_types) .. ")", trace)
		end

		for k, arg in ipairs(event.args) do
			if not params[k] then
				self:Error("Event '" .. name .. "' missing argument #" .. k .. " of type " .. type_name(arg.type), trace)
			end

			if arg.type ~= params[k][2] then
				self:Error("Mismatched event argument: " .. type_name(arg.type) .. " vs " .. type_name(params[k][2]), trace)
			end
		end

		if self.registered_events[name] and self.registered_events[name][self.include or "__main__"] then
			self:Error("You can only register one event callback per file", trace)
		end

		self.registered_events[name] = self.registered_events[name] or {}

		local block = self:IsolatedScope(function(scope)
			for k, arg in ipairs(event.args) do
				scope:DeclVar(params[k][1], { type = arg.type, initialized = true, trace_if_unused = params[k][3] })
			end

			return self:CompileStmt(data[3])
		end)

		local arg_names = {}

		for i, param in ipairs(params) do
			arg_names[i] = param[1]
		end

		self.registered_events[name][self.include or "__main__"] = function(state, args) ---@param state RuntimeContext
			local s_scopes, s_scopeid, s_scope = state.Scopes, state.ScopeID, state.Scope

			local scope = { vclk = {} }
			state.Scopes = { [0] = state.GlobalScope, [1] = scope }
			state.Scope = scope
			state.ScopeID = 1

			for i = 1, #arg_names do
				scope[arg_names[i]] = args[i]
			end

			block(state)

			state.Scopes, state.ScopeID, state.Scope = s_scopes, s_scopeid, s_scope
		end

		return nil
	end
}

---@alias TypeSignature string

local function default_equals(_, lhs, rhs)
	return lhs == rhs and 1 or 0
end

---@param variant string
---@param types TypeSignature[]
---@param trace Trace
---@return RuntimeOperator fn
---@return TypeSignature signature
---@return boolean legacy
---@return boolean default
function Compiler:GetOperator(variant, types, trace)
	local fn = wire_expression2_funcs["op:" .. variant .. "(" .. concat(types) .. ")"]

	if fn then
		self.scope.data.ops = self.scope.data.ops + (fn[4] or 2) + (fn.attributes.legacy and 1 or 0)
		return fn[3], fn[2], fn.attributes.legacy, false
	elseif variant == "eq" and #types == 2 and types[1] == types[2] then
		-- Fall back to Lua equality
		self.scope.data.ops = self.scope.data.ops + 1
		return default_equals, "n", false, true
	end

	self:Error("No such operator: " .. variant .. " (" .. type_names(types) .. ")", trace)
end

---@param name string
---@param types TypeSignature[]
---@param method? string
---@param trace? Trace
---@param signature? string
---@param declaration? string
---@return EnvFunction? fn
---@return boolean? variadic
function Compiler:GetUserFunction(name, types, method, trace, signature, declaration)
	local registry = self.user_functions

	if method then
		registry = self.user_methods[method]

		if not registry then
			return
		end
	end

	local overloads = registry[name]

	if not overloads then
		return
	end

	-- Declarations require an exact signature
	if declaration then
		return overloads[declaration], false
	end

	local sig = signature or concat(types)

	if overloads[sig] then
		return overloads[sig], false
	end

	local length = #sig

	for i = #types, 0, -1 do
		local prefix = string.sub(sig, 1, length)

		local fn = overloads[prefix .. "..r"]

		if fn then
			for j = i + 1, #types do
				if BLOCKED_ARRAY_TYPES[types[j]] then
					local ty = type_name(types[j])
					self:Error("Cannot call variadic array function (" .. name .. ") with " .. (string.find(ty, "^[aeiou]") and "an " or "a ") .. ty .. " value.", trace)
				end
			end

			return fn, true
		end

		fn = overloads[prefix .. "..t"]

		if fn then
			return fn, true
		end

		if i > 0 then
			length = length - #types[i]
		end
	end
end

---@param name string
---@param types TypeSignature[]
---@param method? string
---@param trace? Trace
---@param declaration? string
---@return EnvFunction?
---@return boolean? variadic
---@return boolean? userfunction
function Compiler:GetFunction(name, types, method, trace, declaration)
	local sig = concat(types)
	local prefix = name .. "(" .. (method and (method .. ":") or "")

	local fn = wire_expression2_funcs[prefix .. sig .. ")"]

	if fn then
		return { op = fn[3], ret = fn[2], args = types, cost = fn[4], attrs = fn.attributes }, false, false
	end

	local user, variadic = self:GetUserFunction(name, types, method, trace, sig, declaration)

	if user then
		return user, variadic, true
	end

	-- Extended type IDs use multiple bytes
	local length = #sig

	for i = #types, 0, -1 do
		fn = wire_expression2_funcs[prefix .. string.sub(sig, 1, length) .. "...)"]

		if fn then
			return { op = fn[3], ret = fn[2], args = types, cost = fn[4], attrs = fn.attributes }, true, false
		end

		if i > 0 then
			length = length - #types[i]
		end
	end
end

---@param node Node
---@return RuntimeOperator, string
function Compiler:CompileExpr(node)
	local op, ty = compile_visitors[node.variant](self, node.trace, node.data, false) ---@cast op -nil # Expressions always return a function

	if ty == nil then
		if node.variant == NodeVariant.ExprDynCall then
			self:Error("Cannot use void in expression position ( Did you mean Call()[type] ? )", node.trace)
		else
			self:Error("Cannot use void in expression position", node.trace)
		end
	end ---@cast ty -nil

	return op, ty
end

---@param node Node
---@return RuntimeOperator?, string?
function Compiler:CompileStmt(node)
	return compile_visitors[node.variant](self, node.trace, node.data, true)
end

---@param ast Node
---@return RuntimeOperator
function Compiler:Process(ast)
	for var, ty in pairs(self.persist[3]) do
		self.global_scope:DeclVar(var, { initialized = false, trace_if_unused = self.persist[5][var], type = ty })
	end

	for var, ty in pairs(self.inputs[3]) do
		self.global_scope:DeclVar(var, { initialized = true, trace_if_unused = self.inputs[5][var], type = ty })
	end

	for var, ty in pairs(self.outputs[3]) do
		self.global_scope:DeclVar(var, { initialized = false, type = ty })
	end

	return self:CompileStmt(ast)
end

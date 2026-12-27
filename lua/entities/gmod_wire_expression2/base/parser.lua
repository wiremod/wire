--[[
	Expression 2 Parser
	Rewritten by Vurv
]]

AddCSLuaFile()

local Warning, Error, Trace = E2Lib.Debug.Warning, E2Lib.Debug.Error, E2Lib.Debug.Trace
local Token, TokenVariant = E2Lib.Tokenizer.Token, E2Lib.Tokenizer.Variant
local Keyword, Grammar, Operator = E2Lib.Keyword, E2Lib.Grammar, E2Lib.Operator

---@class Parser
---@field tokens Token[]
---@field ntokens integer
---@field index integer
---@field warnings Warning[]
---@field delta_vars table<string, boolean>
---@field include_files string[]
local Parser = {}
Parser.__index = Parser

E2Lib.Parser = Parser

---@enum NodeVariant
local NodeVariant = {
	Block = 1,

	-- Statements
	If = 2,
	While = 3, -- while (...) {} or do {} while (...)
	For = 4,
	Foreach = 5,
	Break = 6,
	Continue = 7,
	Return = 8,
	Increment = 9,
	Decrement = 10,
	CompoundArithmetic = 11, -- +=, -=, *=, /=
	Assignment = 12, -- X = Y[2, number] = 5 or local X = 5
	Const = 13,
	Switch = 14,
	Function = 15,
	Include = 16,
	Try = 17,
	Event = 18,

	-- Expressions
	ExprTernary = 19, -- X ? Y : Z
	ExprDefault = 20, -- X ?: Y
	ExprLogicalOp = 21, -- |, &
	ExprBinaryOp = 22, -- ||, &&, ^^
	ExprComparison = 23,
	ExprEquals = 24,
	ExprBitShift = 25,
	ExprArithmetic = 26,
	ExprUnaryOp = 27,
	ExprMethodCall = 28, -- X:call()
	ExprIndex = 29, -- X[1, number]
	ExprGrouped = 30,
	ExprCall = 31, -- call()
	ExprDynCall = 32, -- Var()
	ExprUnaryWire = 33, -- ~Var, $Var, ->Var
	ExprArray = 34,
	ExprTable = 35,
	ExprFunction = 36,
	ExprLiteral = 37,
	ExprIdent = 38,
	ExprConstant = 39
}

Parser.Variant = NodeVariant

local node_names = {}

for name, variant in pairs(NodeVariant) do
	node_names[variant] = name
end

---@class Node<T>: { data: T, variant: NodeVariant, trace: Trace }
---@field variant NodeVariant
---@field trace Trace
---@field data any
local Node = {}
Node.__index = Node

Parser.Node = Node

---@param variant NodeVariant
---@param data any
---@param trace Trace
---@return Node
function Node.new(variant, data, trace)
	return setmetatable({ variant = variant, trace = trace, data = data }, Node)
end

function Node:debug()
	return string.format("Node { variant = %s, data = %s, trace = %s }", node_names[self.variant], self.data, self.trace)
end

Node.__tostring = Node.debug

function Node:isExpr()
	return self.variant >= NodeVariant.ExprTernary
end

function Node:instr()
	return node_names[self.variant]
end

local function reset(self, tokens)
	self.tokens, self.ntokens, self.index = tokens, #tokens, 1
	self.warnings, self.delta_vars, self.include_files = {}, {}, {}
end

---@param tokens Token[]?
function Parser.new(tokens)
	local instance = setmetatable({}, Parser)
	reset(instance, tokens or {})

	return instance
end

---@param tokens Token[]
---@return boolean ok, Node|Error ast, table<string, boolean>? dvars, string[]? include_files, Parser self
function Parser.Execute(tokens)
	local instance = setmetatable({}, Parser)
	local ok, ast, dvars, include_files = xpcall(Parser.Process, E2Lib.errorHandler, instance, tokens)

	return ok, ast, dvars, include_files, instance
end

function Parser:Eof()
	return self.index > self.ntokens
end

---@return Token?
function Parser:At()
	return self.tokens[self.index]
end

---@return Token?
function Parser:Peek()
	return self.tokens[self.index + 1]
end

function Parser:Prev()
	return self.tokens[self.index - 1]
end

---@param message string
---@param trace Trace?
---@param quick_fix { replace: string, at: Trace }[]?
function Parser:Error(message, trace, quick_fix)
	error(Error.new(message, trace or self:Prev().trace, nil, quick_fix), 2)
end

---@param message string
---@param trace Trace?
---@param quick_fix { replace: string, at: Trace }[]?
function Parser:Warning(message, trace, quick_fix)
	table.insert(self.warnings, Warning.new(message, trace or self:Prev().trace, quick_fix))
end

---@param variant TokenVariant
---@param value any?
---@return Token?
function Parser:Consume(variant, value)
	local token = self.tokens[self.index]

	if token and token.variant == variant and (value == nil or token.value == value) then
		self.index = self.index + 1
		return token
	end
end

---@param variant TokenVariant
---@param value any
---@param message string
---@return Token
function Parser:Expect(variant, value, message)
	local token = self:Consume(variant, value)

	if not token then
		self:Error(message)
	end

	return token
end

-- Span a construct from its opening token through the last token consumed
---@return Node
function Parser:Finish(variant, data, trace)
	return Node.new(variant, data, trace:stitch(self:Prev().trace))
end

---@param tokens Token[]
---@return Node ast, table<string, boolean> dvars, string[] include_files
function Parser:Process(tokens)
	reset(self, tokens)

	local statements = self:Statements()
	local trace = statements[1] and statements[1].trace:stitch(statements[#statements].trace) or Trace.new(0, 0, 0, 0)

	return Node.new(NodeVariant.Block, statements, trace), self.delta_vars, self.include_files
end

local function is_case(token)
	return token.variant == TokenVariant.Keyword and (token.value == Keyword.Case or token.value == Keyword.Default)
end

local function is_close(token)
	return token and token.variant == TokenVariant.Grammar and token.value == Grammar.RCurly
end

-- The top level, braced blocks and switch cases share the same statement separators
---@param context NodeVariant?
---@return Node[]
function Parser:Statements(context)
	local statements = {}
	local in_block = context == NodeVariant.Block
	local token = self:At()

	while token do
		if context and is_close(token) or context == NodeVariant.Switch and is_case(token) then
			break
		end

		if token.variant == TokenVariant.Grammar and token.value == Grammar.Comma then
			self:Error("Statement separator (,) must not appear multiple times", token.trace)
		end

		local statement = self:Stmt()
		table.insert(statements, statement)

		token = self:At()

		if not token or in_block and is_close(token) then
			break
		end

		if token.variant == TokenVariant.Grammar and token.value == Grammar.Comma then
			self.index = self.index + 1
			token = self:At()

			if not token then
				self:Error("Further input required at end of code, incomplete expression")
			elseif in_block and is_close(token) then
				self:Error("Statement separator (,) must be suceeded by statement", token.trace)
			end
		elseif not token.whitespaced then
			local trace = in_block and self:Prev().trace or statement.trace
			self:Error("Statements must be separated by comma (,) or whitespace", trace)
		end
	end

	return statements
end

---@return Node
function Parser:Block()
	local open = self:Expect(TokenVariant.Grammar, Grammar.LCurly, "Left curly bracket ({) expected for block")
	local statements = self:Statements(NodeVariant.Block)
	self:Expect(TokenVariant.Grammar, Grammar.RCurly, "Right curly bracket (}) missing, to close block")

	return self:Finish(NodeVariant.Block, statements, open.trace)
end

---@return Node
function Parser:Condition()
	self:Expect(TokenVariant.Grammar, Grammar.LParen, "Left parenthesis (() expected before condition")
	local expr = self:Expr()
	self:Expect(TokenVariant.Grammar, Grammar.RParen, "Right parenthesis ()) missing, to close condition")

	return expr
end

-- Normalize type names without modifying the input token stream
---@return Token<string>
function Parser:Type(message, trace)
	local name = self:Consume(TokenVariant.LowerIdent)

	if name then
		if name.value ~= "normal" then
			return name
		end

		self:Warning("Use of deprecated type [normal]", name.trace, { { at = name.trace, replace = "number" } })
		return Token.new(TokenVariant.LowerIdent, "number", name.trace, name.whitespaced)
	end

	-- The function keyword is also a type in signatures and subscripts
	local fn = self:Consume(TokenVariant.Keyword, Keyword.Function)

	if not fn then
		self:Error(message, trace)
	end

	return Token.new(TokenVariant.LowerIdent, "function", fn.trace, fn.whitespaced)
end

-- A missing parameter type defaults to number
---@alias Parameter { name: Token<string>, type: Token<string>?, variadic: boolean }
---@return Parameter[]
function Parser:Parameters()
	self:Expect(TokenVariant.Grammar, Grammar.LParen, "Left parenthesis (() must appear for function parameters name")
	local params = {}

	if self:Consume(TokenVariant.Grammar, Grammar.RParen) then
		return params
	end

	repeat
		if self:Consume(TokenVariant.Grammar, Grammar.LSquare) then
			local first = #params + 1

			repeat
				local name = self:Expect(TokenVariant.Ident, nil, "Expected parameter name")
				table.insert(params, { name = name, variadic = false })
			until self:Consume(TokenVariant.Grammar, Grammar.RSquare)

			if self:Consume(TokenVariant.Operator, Operator.Col) then
				local group_type = self:Type("Expected type after colon (:)")

				for i = first, #params do
					params[i].type = group_type
				end
			else
				self:Warning("You should explicitly mark the type of these parameters")
			end
		else
			local variadic = self:Consume(TokenVariant.Operator, Operator.Spread)
			local name = self:Expect(TokenVariant.Ident, nil, "Expected parameter name")
			local param_type

			if self:Consume(TokenVariant.Operator, Operator.Col) then
				param_type = self:Type("Expected valid parameter type")
			end

			table.insert(params, { name = name, type = param_type, variadic = variadic ~= nil })

			if variadic then
				self:Expect(TokenVariant.Grammar, Grammar.RParen, "Variadic parameter must be final in list")
				return params
			end
		end
	until not self:Consume(TokenVariant.Grammar, Grammar.Comma)

	self:Expect(TokenVariant.Grammar, Grammar.RParen, "Expected comma (,) to separate parameters")
	return params
end

local function parse_if(self)
	local condition = self:Condition()
	local chain = { { condition, self:Block() } }

	while self:Consume(TokenVariant.Keyword, Keyword.Elseif) do
		table.insert(chain, { self:Condition(), self:Block() })
	end

	if self:Consume(TokenVariant.Keyword, Keyword.Else) then
		table.insert(chain, { nil, self:Block() })
	end

	return self:Finish(NodeVariant.If, chain, condition.trace)
end

local function parse_for(self, trace)
	self:Expect(TokenVariant.Grammar, Grammar.LParen, "Left Parenthesis (() must appear before condition")
	local var = self:Expect(TokenVariant.Ident, nil, "Variable expected for numeric index")
	self:Expect(TokenVariant.Operator, Operator.Ass, "Assignment operator (=) expected to preceed variable")

	local start = self:Expr()
	self:Expect(TokenVariant.Grammar, Grammar.Comma, "Comma (,) expected after start value")
	local stop = self:Expr()
	local step

	if self:Consume(TokenVariant.Grammar, Grammar.Comma) then
		step = self:Expr()
	end

	self:Expect(TokenVariant.Grammar, Grammar.RParen, "Right parenthesis ()) missing, to close for statement")

	return self:Finish(NodeVariant.For, { var, start, stop, step, self:Block() }, trace)
end

local function parse_foreach(self, trace)
	self:Expect(TokenVariant.Grammar, Grammar.LParen, "Left parenthesis (() missing after foreach statement")
	local key = self:Expect(TokenVariant.Ident, nil, "Variable expected to hold the key")
	local key_type

	if self:Consume(TokenVariant.Operator, Operator.Col) then
		key_type = self:Type("Type expected after colon")
	end

	self:Expect(TokenVariant.Grammar, Grammar.Comma, "Comma (,) expected after key variable")
	local value = self:Expect(TokenVariant.Ident, nil, "Variable expected to hold the value")
	self:Expect(TokenVariant.Operator, Operator.Col, "Colon (:) expected to separate type from variable")
	local value_type = self:Type("Type expected after colon")

	self:Expect(TokenVariant.Operator, Operator.Ass, "Equals sign (=) expected after value type to specify table")
	local collection = self:Expr()
	self:Expect(TokenVariant.Grammar, Grammar.RParen, "Missing right parenthesis after foreach statement")

	return self:Finish(NodeVariant.Foreach, { key, key_type, value, value_type, collection, self:Block() }, trace)
end

local function parse_switch(self, trace)
	self:Expect(TokenVariant.Grammar, Grammar.LParen, "Left parenthesis (() expected before switch condition")
	local expr = self:Expr()
	self:Expect(TokenVariant.Grammar, Grammar.RParen, "Right parenthesis ()) expected before switch condition")
	self:Expect(TokenVariant.Grammar, Grammar.LCurly, "Left curly bracket ({) expected after switch condition")

	local cases, default = {}, nil

	if not self:Eof() and not is_case(self:At()) then
		self:Error("Expected case or default in switch block")
	end

	while not self:Eof() and is_case(self:At()) do
		local label, condition = self:At(), nil

		if self:Consume(TokenVariant.Keyword, Keyword.Case) then
			condition = self:Expr()
			self:Expect(TokenVariant.Grammar, Grammar.Comma, "Comma (,) expected after case condition")
		end

		-- An empty case immediately before default shares the default block
		local fallback = self:Consume(TokenVariant.Keyword, Keyword.Default)

		if fallback then
			if default then
				self:Error("Only one default case (default:) may exist.")
			end

			label = fallback
			self:Expect(TokenVariant.Grammar, Grammar.Comma, "Comma (,) expected after default case")
		end

		if self:Eof() then
			self:Error("Case block is missing after case declaration.")
		end

		local statements = self:Statements(NodeVariant.Switch)
		local last = statements[#statements]
		local span = last and label.trace:stitch(last.trace) or label.trace
		local block = Node.new(NodeVariant.Block, statements, span)

		if fallback then
			default = block
		else
			table.insert(cases, { condition, block })
		end
	end

	self:Expect(TokenVariant.Grammar, Grammar.RCurly, "Right curly bracket (}) missing, to close switch block")

	return self:Finish(NodeVariant.Switch, { expr, cases, default }, trace)
end

local function parse_function(self, trace)
	local name = self:Type("Expected function return type or name after function keyword")
	local return_type, receiver
	local second = self:Consume(TokenVariant.LowerIdent)

	if second then
		return_type, name = name, second
	end

	if self:Consume(TokenVariant.Operator, Operator.Col) then
		receiver = name
		name = self:Expect(TokenVariant.LowerIdent, nil, "Expected function name after colon (:)")
	elseif name.value == "function" then
		self:Error("Identifier expected. \"function\" is a reserved keyword that cannot be used here", trace)
	end

	return self:Finish(NodeVariant.Function, { return_type, receiver, name, self:Parameters(), self:Block() }, trace)
end

local function parse_try(self, trace)
	local block = self:Block()
	self:Expect(TokenVariant.Keyword, Keyword.Catch, "Try block must be followed by catch statement")
	self:Expect(TokenVariant.Grammar, Grammar.LParen, "Left parenthesis (() expected after catch keyword")
	local name = self:Expect(TokenVariant.Ident, nil, "Variable expected after left parenthesis (() in catch statement")
	local error_type

	if self:Consume(TokenVariant.Operator, Operator.Col) then
		error_type = self:Type("Expected type name after : for error value", trace)
	end

	self:Expect(TokenVariant.Grammar, Grammar.RParen, "Right parenthesis ()) missing, to close catch statement")

	return self:Finish(NodeVariant.Try, { block, name, error_type, self:Block() }, trace)
end

local function starts_index(token)
	return token and token.variant == TokenVariant.Grammar and token.value == Grammar.LSquare and not token.whitespaced
end

---@alias Index { [1]: Node, [2]: Token<string>?, [3]: Trace }
---@return Index[]
function Parser:Indices()
	local indices = {}

	repeat
		local open = self:At()
		self.index = self.index + 1
		local expr = self:Expr()
		local index_type

		if self:Consume(TokenVariant.Grammar, Grammar.Comma) then
			index_type = self:Type("Indexing operator ([]) requires a valid type [X, t]")
			self:Expect(TokenVariant.Grammar, Grammar.RSquare, "Right square bracket (]) missing, to close indexing operator [X,t]")
		else
			local close = self:At()

			if not close or close.whitespaced or not self:Consume(TokenVariant.Grammar, Grammar.RSquare) then
				self:Error("Indexing operator ([]) must not be preceded by whitespace")
			end
		end

		table.insert(indices, { expr, index_type, open.trace:stitch(self:Prev().trace) })
	until not starts_index(self:At())

	return indices
end

-- A subscript can be an assignment target or the start of the right-hand expression
-- Keep the parsed indices until the token after the closing bracket decides which
---@param scope Token? # local or let
---@return Node
function Parser:Assignment(scope)
	local trace = (scope or self:At()).trace
	local targets, left

	while true do
		local name, following = self:At(), self:Peek()

		if not name or name.variant ~= TokenVariant.Ident or not following then
			break
		end

		local indices, target_trace = nil, name.trace

		if following.variant == TokenVariant.Operator and following.value == Operator.Ass then
			self.index = self.index + 2

			if scope and not targets then
				target_trace = trace:stitch(name.trace)
			end
		elseif (not scope or targets) and starts_index(following) then
			self.index = self.index + 1
			indices = self:Indices()
			target_trace = name.trace:stitch(self:Prev().trace)

			if not self:Consume(TokenVariant.Operator, Operator.Ass) then
				local ident = Node.new(NodeVariant.ExprIdent, name, name.trace)
				left = Node.new(NodeVariant.ExprIndex, { ident, indices }, target_trace)
				break
			end
		else
			break
		end

		targets = targets or {}
		table.insert(targets, { name, indices or {}, target_trace })
	end

	local value = self:Expr(false, left)

	if not targets then
		return value
	end

	return self:Finish(NodeVariant.Assignment, { scope, targets, value }, trace)
end

local compound_ops = {
	[Operator.Aadd] = Operator.Add,
	[Operator.Asub] = Operator.Sub,
	[Operator.Amul] = Operator.Mul,
	[Operator.Adiv] = Operator.Div
}

local update_errors = {
	[Operator.Inc] = {
		whitespace = "Increment operator (++) must not be preceded by whitespace",
		expression = "Increment operator (++) must not be part of equation"
	},
	[Operator.Dec] = {
		whitespace = "Decrement operator (--) must not be preceded by whitespace",
		expression = "Decrement operator (--) must not be part of equation"
	}
}

---@return Node
function Parser:Stmt()
	local token = self:At()

	if token.variant == TokenVariant.Ident then
		local following = self:Peek()
		local op = following and following.variant == TokenVariant.Operator and following.value

		local update = update_errors[op]

		if update then
			if following.whitespaced then
				self:Error(update.whitespace, following.trace)
			end

			self.index = self.index + 2
			local variant = op == Operator.Inc and NodeVariant.Increment or NodeVariant.Decrement
			return self:Finish(variant, token, token.trace)
		elseif compound_ops[op] then
			self.index = self.index + 2
			return self:Finish(NodeVariant.CompoundArithmetic, { token, compound_ops[op], self:Expr() }, token.trace)
		end

		return self:Assignment()
	elseif token.variant ~= TokenVariant.Keyword then
		return self:Expr()
	end

	local keyword, trace = token.value, token.trace
	self.index = self.index + 1

	if keyword == Keyword.Local or keyword == Keyword.Let then
		local name = self:At()

		if not name or name.variant ~= TokenVariant.Ident then
			self:Error("Invalid operator (local) must be used for variable declaration.")
		end

		return self:Assignment(token)
	elseif keyword == Keyword.Const then
		local name = self:Expect(TokenVariant.Ident, nil, "Expected variable name after const")
		self:Expect(TokenVariant.Operator, Operator.Ass, "Expected = for constant declaration")
		return self:Finish(NodeVariant.Const, { name, self:Expr() }, trace)
	elseif keyword == Keyword.If then
		return parse_if(self)
	elseif keyword == Keyword.While then
		return self:Finish(NodeVariant.While, { self:Condition(), self:Block(), false }, trace)
	elseif keyword == Keyword.Do then
		local block = self:Block()
		self:Expect(TokenVariant.Keyword, Keyword.While, "while expected after do and code block (do {...} )")
		return self:Finish(NodeVariant.While, { self:Condition(), block, true }, trace)
	elseif keyword == Keyword.For then
		return parse_for(self, trace)
	elseif keyword == Keyword.Foreach then
		return parse_foreach(self, trace)
	elseif keyword == Keyword.Break then
		return Node.new(NodeVariant.Break, nil, trace)
	elseif keyword == Keyword.Continue then
		return Node.new(NodeVariant.Continue, nil, trace)
	elseif keyword == Keyword.Return then
		if self:Consume(TokenVariant.LowerIdent, "void") then
			return self:Finish(NodeVariant.Return, nil, trace)
		elseif is_close(self:At()) then
			return Node.new(NodeVariant.Return, nil, trace)
		end

		local value = self:Expr()
		return Node.new(NodeVariant.Return, value, trace:stitch((self:At() or self:Prev()).trace))
	elseif keyword == Keyword.Switch then
		return parse_switch(self, trace)
	elseif keyword == Keyword.Function then
		return parse_function(self, trace)
	elseif keyword == Keyword["#Include"] then
		local path = self:Expect(TokenVariant.String, nil, "include path (string) expected after #include")
		table.insert(self.include_files, path.value)
		return self:Finish(NodeVariant.Include, path.value, trace)
	elseif keyword == Keyword.Try then
		return parse_try(self, trace)
	elseif keyword == Keyword.Event then
		local name = self:Expect(TokenVariant.LowerIdent, nil, "Expected event name after 'event' keyword")
		return self:Finish(NodeVariant.Event, { name, self:Parameters(), self:Block() }, trace)
	end

	self:Unexpected(token)
end

-- Binary operators from lowest to highest precedence, all left associative
local binary_levels = {
	{ NodeVariant.ExprLogicalOp, Operator.Or },
	{ NodeVariant.ExprLogicalOp, Operator.And },
	{ NodeVariant.ExprBinaryOp, Operator.Bor },
	{ NodeVariant.ExprBinaryOp, Operator.Band },
	{ NodeVariant.ExprBinaryOp, Operator.Bxor },
	{ NodeVariant.ExprEquals, Operator.Eq, Operator.Neq },
	{ NodeVariant.ExprComparison, Operator.Gth, Operator.Lth, Operator.Geq, Operator.Leq },
	{ NodeVariant.ExprBitShift, Operator.Bshr, Operator.Bshl },
	{ NodeVariant.ExprArithmetic, Operator.Add, Operator.Sub },
	{ NodeVariant.ExprArithmetic, Operator.Mul, Operator.Div, Operator.Mod },
	{ NodeVariant.ExprArithmetic, Operator.Exp }
}

---@type table<Operator, { [1]: integer, [2]: NodeVariant }>
local binary_ops = {}

for level, entry in ipairs(binary_levels) do
	for i = 2, #entry do
		binary_ops[entry[i]] = { level, entry[1] }
	end
end

---@param lhs Node
---@param min_level integer
---@return Node
function Parser:Binary(lhs, min_level)
	while true do
		local token = self.tokens[self.index]
		local op = token and token.variant == TokenVariant.Operator and binary_ops[token.value]

		if not op or op[1] < min_level then
			return lhs
		end

		self.index = self.index + 1
		local rhs = self:Binary(self:Unary(), op[1] + 1)
		lhs = Node.new(op[2], { lhs, token.value, rhs }, lhs.trace:stitch(rhs.trace))
	end
end

local assignment_errors = {
	[Operator.Ass] = "Assignment operator (=) must not be part of equation ( Did you mean == ? )",
	[Operator.Aadd] = "Additive assignment operator (+=) must not be part of equation",
	[Operator.Asub] = "Subtractive assignment operator (-=) must not be part of equation",
	[Operator.Amul] = "Multiplicative assignment operator (*=) must not be part of equation",
	[Operator.Adiv] = "Divisive assignment operator (/=) must not be part of equation"
}

---@param allow_key boolean?
---@param left Node?
---@return Node
function Parser:Expr(allow_key, left)
	local first = self:At()
	local condition = left and self:Postfix(left) or self:Unary()
	local op = self:At()

	if not op or op.variant ~= TokenVariant.Operator then
		return condition
	elseif binary_ops[op.value] then
		condition = self:Binary(condition, 1)
	elseif condition.variant == NodeVariant.ExprIdent and condition.data == first then
		-- A bare identifier may be a key in an array or table constructor
		local message = assignment_errors[op.value]

		if message and not (allow_key and op.value == Operator.Ass) then
			self:Error(message, op.trace)
		end
	end

	if self:Consume(TokenVariant.Operator, Operator.Qsm) then
		local positive = self:Expr()
		self:Expect(TokenVariant.Operator, Operator.Col, "Conditional operator (:) must appear after expression to complete conditional")
		local negative = self:Expr()

		return Node.new(NodeVariant.ExprTernary, { condition, positive, negative }, condition.trace:stitch(negative.trace))
	elseif self:Consume(TokenVariant.Operator, Operator.Def) then
		local fallback = self:Expr()
		return Node.new(NodeVariant.ExprDefault, { condition, fallback }, condition.trace:stitch(fallback.trace))
	end

	return condition
end

local unary_names = {
	[Operator.Add] = "Identity operator (+)",
	[Operator.Sub] = "Negation operator (-)",
	[Operator.Not] = "Logical not operator (!)"
}

---@return Node
function Parser:Unary()
	local token = self:At()
	local name = token and token.variant == TokenVariant.Operator and unary_names[token.value]

	if not name then
		return self:Postfix(self:Primary())
	end

	self.index = self.index + 1

	local operand = self:At()

	if not operand or operand.whitespaced then
		self:Error(name .. " must not be succeeded by whitespace")
	end

	-- Only logical negation may precede another unary operator
	local expr = token.value == Operator.Not and self:Unary() or self:Postfix(self:Primary())

	if token.value == Operator.Add then
		return expr
	end

	return Node.new(NodeVariant.ExprUnaryOp, { token.value, expr }, token.trace:stitch(expr.trace))
end

---@param constructor boolean?
---@return Node[]|{ [1]: Node, [2]: Node }[]
function Parser:Arguments(constructor)
	local open = self:Expect(TokenVariant.Grammar, Grammar.LParen, "Left parenthesis (() must appear to start argument list")

	if open.whitespaced then
		self:Error(constructor and "Bracket must not be preceded by whitespace" or "Left parenthesis (() must not be preceded by whitespace")
	end

	local args = {}

	if self:Consume(TokenVariant.Grammar, Grammar.RParen) then
		return args
	end

	-- In array() and table(), the first argument determines the form of the whole list
	local first = self:Expr(constructor)

	if constructor and self:Consume(TokenVariant.Operator, Operator.Ass) then
		args[1] = { first, self:Expr() }

		while not self:Consume(TokenVariant.Grammar, Grammar.RParen) do
			self:Expect(TokenVariant.Grammar, Grammar.Comma, "Expected comma (,) in between key value arguments")
			local key = self:Expr()
			self:Expect(TokenVariant.Operator, Operator.Ass, "Assignment operator (=) missing, to complete expression")
			table.insert(args, { key, self:Expr() })
		end
	else
		args[1] = first

		while self:Consume(TokenVariant.Grammar, Grammar.Comma) do
			table.insert(args, self:Expr())
		end

		self:Expect(TokenVariant.Grammar, Grammar.RParen, "Right parenthesis ()) missing, to close argument list")
	end

	return args
end

---@param expr Node
---@return Node
function Parser:Postfix(expr)
	while true do
		local token = self:At()

		if not token then
			return expr
		elseif token.variant == TokenVariant.Operator and token.value == Operator.Col and not token.whitespaced then
			self.index = self.index + 1
			local name = self:Expect(TokenVariant.LowerIdent, nil, "Method operator (:) must be followed by method name")

			if name.whitespaced then
				self:Error("Method operator (:) must not be preceded by whitespace")
			end

			expr = self:Finish(NodeVariant.ExprMethodCall, { expr, name, self:Arguments() }, expr.trace)
		elseif token.variant == TokenVariant.Grammar and token.value == Grammar.LSquare then
			if token.whitespaced then
				self:Error("Indexing operator ([]) must not be preceded by whitespace", token.trace)
			end

			expr = self:Finish(NodeVariant.ExprIndex, { expr, self:Indices() }, expr.trace)
		elseif token.variant == TokenVariant.Grammar and token.value == Grammar.LParen and not token.whitespaced then
			local args = self:Arguments()
			local return_type

			if self:Consume(TokenVariant.Grammar, Grammar.LSquare) then
				return_type = self:Type("Return type operator ([]) requires a lower case type [type]")
				self:Expect(TokenVariant.Grammar, Grammar.RSquare, "Right square bracket (]) missing, to close return type operator [type]")
			end

			return self:Finish(NodeVariant.ExprDynCall, { expr, args, return_type }, expr.trace)
		else
			return expr
		end
	end
end

local wire_ops = {
	[Operator.Trg] = "~",
	[Operator.Dlt] = "$",
	[Operator.Imp] = "->"
}

local constructors = {
	array = NodeVariant.ExprArray,
	table = NodeVariant.ExprTable
}

---@return Node
function Parser:Primary()
	local token = self:At()

	if not token then
		self:Error("Further input required at end of code, incomplete expression")
	end

	self.index = self.index + 1
	local variant, value, trace = token.variant, token.value, token.trace

	if variant == TokenVariant.Ident then
		local op = self:At()

		local update = op and op.variant == TokenVariant.Operator and update_errors[op.value]

		if update then
			self:Error(op.whitespaced and update.whitespace or update.expression, op.trace)
		end

		return Node.new(NodeVariant.ExprIdent, token, trace)
	elseif variant == TokenVariant.Decimal or variant == TokenVariant.Hexadecimal or variant == TokenVariant.Binary then
		return Node.new(NodeVariant.ExprLiteral, { "n", value }, trace)
	elseif variant == TokenVariant.String then
		return Node.new(NodeVariant.ExprLiteral, { "s", value }, trace)
	elseif variant == TokenVariant.Constant then
		return Node.new(NodeVariant.ExprConstant, token, trace)
	elseif variant == TokenVariant.Grammar and value == Grammar.LParen then
		local expr = self:Expr()
		self:Expect(TokenVariant.Grammar, Grammar.RParen, "Right parenthesis ()) missing, to close grouped equation")
		return expr
	elseif variant == TokenVariant.LowerIdent then
		local constructor = constructors[value]

		if constructor then
			return self:Finish(constructor, self:Arguments(true), trace)
		end

		return self:Finish(NodeVariant.ExprCall, { token, self:Arguments() }, trace)
	elseif variant == TokenVariant.Keyword and value == Keyword.Function then
		return self:Finish(NodeVariant.ExprFunction, { self:Parameters(), self:Block() }, trace)
	elseif variant == TokenVariant.Complex or variant == TokenVariant.Quat then
		local number = tonumber(string.sub(value, 1, -2))

		if not number then
			self:Error("Malformed numeric literal")
		elseif variant == TokenVariant.Complex then
			return Node.new(NodeVariant.ExprLiteral, { "c", { 0, number } }, trace)
		elseif string.sub(value, -1) == "j" then
			return Node.new(NodeVariant.ExprLiteral, { "q", { 0, 0, number, 0 } }, trace)
		end

		return Node.new(NodeVariant.ExprLiteral, { "q", { 0, 0, 0, number } }, trace)
	elseif variant == TokenVariant.Operator and wire_ops[value] then
		local ident = self:Consume(TokenVariant.Ident)

		if not ident then
			self:Error("Operator (" .. wire_ops[value] .. ") must be followed by variable")
		elseif ident.whitespaced then
			self:Error("Operator (" .. wire_ops[value] .. ") must not be succeeded by whitespace")
		end

		if value == Operator.Dlt then
			self.delta_vars[ident.value] = true
		end

		return self:Finish(NodeVariant.ExprUnaryWire, { value, ident }, trace)
	end

	self:Unexpected(token)
end

local token_errors = {
	[TokenVariant.Operator] = {
		[Operator.Add] = "Addition operator (+) must be preceded by equation or value",
		[Operator.Sub] = "Subtraction operator (-) must be preceded by equation or value",
		[Operator.Mul] = "Multiplication operator (*) must be preceded by equation or value",
		[Operator.Div] = "Division operator (/) must be preceded by equation or value",
		[Operator.Mod] = "Modulo operator (%) must be preceded by equation or value",
		[Operator.Exp] = "Exponentiation operator (^) must be preceded by equation or value",
		[Operator.Ass] = "Assignment operator (=) must be preceded by variable",
		[Operator.Aadd] = "Additive assignment operator (+=) must be preceded by variable",
		[Operator.Asub] = "Subtractive assignment operator (-=) must be preceded by variable",
		[Operator.Amul] = "Multiplicative assignment operator (*=) must be preceded by variable",
		[Operator.Adiv] = "Divisive assignment operator (/=) must be preceded by variable",
		[Operator.Inc] = "Increment operator (++) must be preceded by variable",
		[Operator.Dec] = "Decrement operator (--) must be preceded by variable",
		[Operator.And] = "Logical and operator (&) must be preceded by equation or value",
		[Operator.Or] = "Logical or operator (|) must be preceded by equation or value",
		[Operator.Eq] = "Equality operator (==) must be preceded by equation or value",
		[Operator.Neq] = "Inequality operator (!=) must be preceded by equation or value",
		[Operator.Gth] = "Greater than or equal to operator (>=) must be preceded by equation or value",
		[Operator.Lth] = "Less than or equal to operator (<=) must be preceded by equation or value",
		[Operator.Geq] = "Greater than operator (>) must be preceded by equation or value",
		[Operator.Leq] = "Less than operator (<) must be preceded by equation or value",
		[Operator.Col] = "Method operator (:) must not be preceded by whitespace",
		[Operator.Spread] = "Spread operator (...) must only be used as a function parameter"
	},
	[TokenVariant.Grammar] = {
		[Grammar.RParen] = "Right parenthesis ()) without matching left parenthesis",
		[Grammar.LCurly] = "Left curly bracket ({) must be part of an if/while/for-statement block",
		[Grammar.RCurly] = "Right curly bracket (}) without matching left curly bracket",
		[Grammar.LSquare] = "Left square bracket ([) must be preceded by variable",
		[Grammar.RSquare] = "Right square bracket (]) without matching left square bracket",
		[Grammar.Comma] = "Comma (,) not expected here, missing an argument?"
	},
	[TokenVariant.Keyword] = {
		[Keyword.If] = "If keyword (if) must not appear inside an equation",
		[Keyword.Elseif] = "Else-if keyword (elseif) must be part of an if-statement",
		[Keyword.Else] = "Else keyword (else) must be part of an if-statement"
	}
}

function Parser:Unexpected(token)
	local errors = token_errors[token.variant]
	local message = errors and errors[token.value]

	self:Error(message or "Unexpected token found (" .. token:display() .. ")", token.trace)
end

--------------------------------------------------------------------------------
-- HCOMP / HL-ZASM compiler
--
-- Tokenizer
--------------------------------------------------------------------------------




--------------------------------------------------------------------------------
-- All symbols (tokens) recognized by parser
HCOMP.TOKEN_TEXT = {}
HCOMP.TOKEN_TEXT["IDENT"]     = {{"ZASM","HLZASM"},{}} -- ABCDEFGHIJKLMNOPQRSTUVWXYZ abcdefghijklmnopqrstuvwxyz _
HCOMP.TOKEN_TEXT["NUMBER"]    = {{"ZASM","HLZASM"},{}} -- 0123456789
HCOMP.TOKEN_TEXT["LPAREN"]    = {{"ZASM","HLZASM"},{"("}}
HCOMP.TOKEN_TEXT["RPAREN"]    = {{"ZASM","HLZASM"},{")"}}
HCOMP.TOKEN_TEXT["LBRACKET"]  = {{       "HLZASM"},{"{"}}
HCOMP.TOKEN_TEXT["RBRACKET"]  = {{       "HLZASM"},{"}"}}
HCOMP.TOKEN_TEXT["LSUBSCR"]   = {{"ZASM","HLZASM"},{"["}}
HCOMP.TOKEN_TEXT["RSUBSCR"]   = {{"ZASM","HLZASM"},{"]"}}
HCOMP.TOKEN_TEXT["COLON"]     = {{"ZASM","HLZASM"},{";"}}
HCOMP.TOKEN_TEXT["DCOLON"]    = {{"ZASM","HLZASM"},{":"}}
HCOMP.TOKEN_TEXT["HASH"]      = {{"ZASM","HLZASM"},{"#"}}
HCOMP.TOKEN_TEXT["TIMES"]     = {{"ZASM","HLZASM"},{"*"}}
HCOMP.TOKEN_TEXT["SLASH"]     = {{"ZASM","HLZASM"},{"/"}}
HCOMP.TOKEN_TEXT["MODULUS"]   = {{       "HLZASM"},{"%"}}
HCOMP.TOKEN_TEXT["PLUS"]      = {{"ZASM","HLZASM"},{"+"}}
HCOMP.TOKEN_TEXT["MINUS"]     = {{"ZASM","HLZASM"},{"-"}}
HCOMP.TOKEN_TEXT["AND"]       = {{       "HLZASM"},{"&"}}
HCOMP.TOKEN_TEXT["OR"]        = {{       "HLZASM"},{"|"}}
HCOMP.TOKEN_TEXT["XOR"]       = {{       "HLZASM"},{"^"}}
HCOMP.TOKEN_TEXT["POWER"]     = {{       "HLZASM"},{"^^"}}
HCOMP.TOKEN_TEXT["INC"]       = {{       "HLZASM"},{"++"}}
HCOMP.TOKEN_TEXT["DEC"]       = {{       "HLZASM"},{"--"}}
HCOMP.TOKEN_TEXT["SHL"]       = {{       "HLZASM"},{"<<"}}
HCOMP.TOKEN_TEXT["SHR"]       = {{       "HLZASM"},{">>"}}
HCOMP.TOKEN_TEXT["EQL"]       = {{       "HLZASM"},{"=="}}
HCOMP.TOKEN_TEXT["NEQ"]       = {{       "HLZASM"},{"!="}}
HCOMP.TOKEN_TEXT["LEQ"]       = {{       "HLZASM"},{"<="}}
HCOMP.TOKEN_TEXT["LSS"]       = {{       "HLZASM"},{"<"}}
HCOMP.TOKEN_TEXT["GEQ"]       = {{       "HLZASM"},{">="}}
HCOMP.TOKEN_TEXT["GTR"]       = {{       "HLZASM"},{">"}}
HCOMP.TOKEN_TEXT["NOT"]       = {{       "HLZASM"},{"!"}}
HCOMP.TOKEN_TEXT["EQUAL"]     = {{       "HLZASM"},{"="}}
HCOMP.TOKEN_TEXT["LAND"]      = {{       "HLZASM"},{"&&"}}
HCOMP.TOKEN_TEXT["LOR"]       = {{       "HLZASM"},{"||"}}
HCOMP.TOKEN_TEXT["EQLADD"]    = {{       "HLZASM"},{"+="}}
HCOMP.TOKEN_TEXT["EQLSUB"]    = {{       "HLZASM"},{"-="}}
HCOMP.TOKEN_TEXT["EQLMUL"]    = {{       "HLZASM"},{"*="}}
HCOMP.TOKEN_TEXT["EQLDIV"]    = {{       "HLZASM"},{"/="}}
HCOMP.TOKEN_TEXT["COMMA"]     = {{"ZASM","HLZASM"},{","}}
HCOMP.TOKEN_TEXT["DOT"]       = {{"ZASM","HLZASM"},{"."}}

HCOMP.TOKEN_TEXT["GOTO"]      = {{"HLZASM"},{"GOTO"}}
HCOMP.TOKEN_TEXT["FOR"]       = {{"HLZASM"},{"FOR"}}
HCOMP.TOKEN_TEXT["IF"]        = {{"HLZASM"},{"IF"}}
HCOMP.TOKEN_TEXT["ELSE"]      = {{"HLZASM"},{"ELSE"}}
HCOMP.TOKEN_TEXT["WHILE"]     = {{"HLZASM"},{"WHILE"}}
HCOMP.TOKEN_TEXT["DO"]        = {{"HLZASM"},{"DO"}}
HCOMP.TOKEN_TEXT["SWITCH"]    = {{"HLZASM"},{"SWITCH"}}
HCOMP.TOKEN_TEXT["CASE"]      = {{"HLZASM"},{"CASE"}}
HCOMP.TOKEN_TEXT["CONST"]     = {{"HLZASM"},{"CONST"}}
HCOMP.TOKEN_TEXT["RETURN"]    = {{"HLZASM"},{"RETURN"}}
HCOMP.TOKEN_TEXT["BREAK"]     = {{"HLZASM"},{"BREAK"}}
HCOMP.TOKEN_TEXT["CONTINUE"]  = {{"HLZASM"},{"CONTINUE"}}
HCOMP.TOKEN_TEXT["EXPORT"]    = {{"HLZASM"},{"EXPORT"}}
HCOMP.TOKEN_TEXT["INLINE"]    = {{"HLZASM"},{"INLINE"}}
HCOMP.TOKEN_TEXT["FORWARD"]   = {{"HLZASM"},{"FORWARD"}}
HCOMP.TOKEN_TEXT["LREGISTER"] = {{"HLZASM"},{"REGISTER"}}
HCOMP.TOKEN_TEXT["STRUCT"]    = {{"HLZASM"},{"STRUCT"}}

HCOMP.TOKEN_TEXT["DB"]        = {{"ZASM","HLZASM"},{"DB"}}
HCOMP.TOKEN_TEXT["ALLOC"]     = {{"ZASM","HLZASM"},{"ALLOC"}}
HCOMP.TOKEN_TEXT["VECTOR"]    = {{"ZASM","HLZASM"},{"SCALAR","VECTOR1F","VECTOR2F","UV","VECTOR3F",
                                                    "VECTOR4F","COLOR","VEC1F","VEC2F","VEC3F","VEC4F","MATRIX"}}

HCOMP.TOKEN_TEXT["STRALLOC"]  = {{"ZASM","HLZASM"},{"STRING"}}
HCOMP.TOKEN_TEXT["DB"]        = {{"ZASM","HLZASM"},{"DB"}}
HCOMP.TOKEN_TEXT["DEFINE"]    = {{"ZASM","HLZASM"},{"DEFINE"}}
HCOMP.TOKEN_TEXT["CODE"]      = {{"ZASM","HLZASM"},{"CODE"}}
HCOMP.TOKEN_TEXT["DATA"]      = {{"ZASM","HLZASM"},{"DATA"}}
HCOMP.TOKEN_TEXT["ORG"]       = {{"ZASM","HLZASM"},{"ORG"}}
HCOMP.TOKEN_TEXT["OFFSET"]    = {{"ZASM","HLZASM"},{"OFFSET"}}
HCOMP.TOKEN_TEXT["TYPE"]      = {{"ZASM","HLZASM"},{"VOID","FLOAT","CHAR","INT48","VECTOR"}}
HCOMP.TOKEN_TEXT["USERTYPE"]  = {{"ZASM","HLZASM"},{}}

HCOMP.TOKEN_TEXT["PRESERVE"]  = {{"HLZASM"},{"PRESERVE"}}
HCOMP.TOKEN_TEXT["ZAP"]       = {{"HLZASM"},{"ZAP"}}

HCOMP.TOKEN_TEXT["REGISTER"]  = {{"ZASM","HLZASM"},{"EAX","EBX","ECX","EDX","ESI","EDI","ESP","EBP"}}
HCOMP.TOKEN_TEXT["SEGMENT"]   = {{"ZASM","HLZASM"},{"CS","SS","DS","ES","GS","FS","KS","LS"}}
HCOMP.TOKEN_TEXT["OPCODE"]    = {{"ZASM","HLZASM"},{}} -- mov, cmp, etc...
HCOMP.TOKEN_TEXT["COMMENT1"]  = {{"ZASM","HLZASM"},{"//"}} -- comment 1
HCOMP.TOKEN_TEXT["COMMENT2"]  = {{"ZASM","HLZASM"},{"/*"}} -- comment 2
HCOMP.TOKEN_TEXT["COMMENT3"]  = {{"ZASM","HLZASM"},{"*/"}} -- comment 3
HCOMP.TOKEN_TEXT["MACRO"]     = {{"ZASM","HLZASM"},{}} -- preprocessor macro
HCOMP.TOKEN_TEXT["STRING"]    = {{"ZASM","HLZASM"},{}} -- buffer of chars
HCOMP.TOKEN_TEXT["CHAR"]      = {{"ZASM","HLZASM"},{}} -- single character
HCOMP.TOKEN_TEXT["EOF"]       = {{"ZASM","HLZASM"},{}} -- end of file

-- Add ZCPU ports
for port=0,1023 do
  HCOMP.TOKEN_TEXT["REGISTER"][2][1024+port] = "PORT"..port
end

-- Add extended registers
for reg=0,31 do
  HCOMP.TOKEN_TEXT["REGISTER"][2][96+reg] = "R"..reg
end




--------------------------------------------------------------------------------
-- Generate table of all possible tokens
HCOMP.TOKEN = {}
HCOMP.TOKENSET = {} -- Manuallly defined sets of tokens
HCOMP.TOKEN_NAME = {}
HCOMP.TOKEN_NAME2 = {}
local IDX = 1
for tokenName,tokenData in pairs(HCOMP.TOKEN_TEXT) do
  HCOMP.TOKEN[tokenName] = IDX
  HCOMP.TOKEN_NAME[IDX] = tokenName
  HCOMP.TOKEN_NAME2[IDX] = {}

  for k,v in pairs(tokenData[2]) do
    HCOMP.TOKEN_NAME2[IDX][k] = v
  end
  IDX = IDX + 1
end

HCOMP.TOKENSET.OPERATORS = {
  HCOMP.TOKEN.LPAREN,
  HCOMP.TOKEN.RPAREN,
  HCOMP.TOKEN.LSUBSCR,
  HCOMP.TOKEN.RSUBSCR,
  HCOMP.TOKEN.TIMES,
  HCOMP.TOKEN.SLASH,
  HCOMP.TOKEN.MODULUS,
  HCOMP.TOKEN.PLUS,
  HCOMP.TOKEN.MINUS,
  HCOMP.TOKEN.AND,
  HCOMP.TOKEN.OR,
  HCOMP.TOKEN.XOR,
  HCOMP.TOKEN.POWER,
  HCOMP.TOKEN.INC,
  HCOMP.TOKEN.DEC,
  HCOMP.TOKEN.SHL,
  HCOMP.TOKEN.SHR,
  HCOMP.TOKEN.EQL,
  HCOMP.TOKEN.NEQ,
  HCOMP.TOKEN.LEQ,
  HCOMP.TOKEN.LSS,
  HCOMP.TOKEN.GEQ,
  HCOMP.TOKEN.GTR,
  HCOMP.TOKEN.NOT,
  HCOMP.TOKEN.EQUAL,
  HCOMP.TOKEN.LAND,
  HCOMP.TOKEN.LOR,
  HCOMP.TOKEN.EQLADD,
  HCOMP.TOKEN.EQLSUB,
  HCOMP.TOKEN.EQLMUL,
  HCOMP.TOKEN.EQLDIV,
  HCOMP.TOKEN.DOT
}

HCOMP.TOKENSET.ASSIGNMENT = {
  HCOMP.TOKEN.EQUAL,
  HCOMP.TOKEN.EQLADD,
  HCOMP.TOKEN.EQLSUB,
  HCOMP.TOKEN.EQLMUL,
  HCOMP.TOKEN.EQLDIV
}

-- Create lookup tables for faster parsing
HCOMP.PARSER_LOOKUP = {}
for symID,symList in pairs(HCOMP.TOKEN_TEXT) do
  for _,languageName in pairs(symList[1]) do
    HCOMP.PARSER_LOOKUP[languageName] = HCOMP.PARSER_LOOKUP[languageName] or {}
    for symSubID,symText in pairs(symList[2]) do
      if symID == "VECTOR" then -- Special case for vector symbols
        HCOMP.PARSER_LOOKUP[languageName][symText] = { symText, HCOMP.TOKEN[symID] }
      else
        HCOMP.PARSER_LOOKUP[languageName][symText] = { symSubID, HCOMP.TOKEN[symID] }
      end
    end
  end
end


-- Create lookup table for symbols and double-character tokens
HCOMP.PARSER_SYMBOLS = {}
HCOMP.PARSER_DBCHAR = {}
for symID,symList in pairs(HCOMP.TOKEN_TEXT) do
  local languages = symList[1]
  local symText = symList[2][1] or ""
  if #symText == 2 then
    local char1 = string.sub(symText,1,1)
    local char2 = string.sub(symText,2,2)
    for _,lang in pairs(languages) do
      HCOMP.PARSER_DBCHAR[lang] = HCOMP.PARSER_DBCHAR[lang] or {}
      HCOMP.PARSER_DBCHAR[lang][char1] = HCOMP.PARSER_DBCHAR[lang][char1] or {}
      HCOMP.PARSER_DBCHAR[lang][char1][char2] = true
    end
  end
  if #symText == 1 then
    for _,lang in pairs(languages) do
	  HCOMP.PARSER_SYMBOLS[lang] = HCOMP.PARSER_SYMBOLS[lang] or {}
	  HCOMP.PARSER_SYMBOLS[lang][symText] = true
    end
  end
end




function HCOMP:RemoveTokenizerOpcodes(indexes)
  -- Remove opcodes from the lookup table
  for _,languageName in pairs(self.TOKEN_TEXT["OPCODE"][1]) do
    self.PARSER_LOOKUP[languageName] = self.PARSER_LOOKUP[languageName] or {}
    for _,index in ipairs(indexes) do
      self.PARSER_LOOKUP[languageName][string.upper(CPULib.InstructionTable[index].Mnemonic)] = nil
    end
  end
end

function HCOMP:RegenerateTokenizerOpcodes()
-- Add opcodes to the lookup table
for _,languageName in pairs(HCOMP.TOKEN_TEXT["OPCODE"][1]) do
    HCOMP.PARSER_LOOKUP[languageName] = HCOMP.PARSER_LOOKUP[languageName] or {}
    for opcodeName,opcodeNo in pairs(HCOMP.OpcodeNumber) do
      HCOMP.PARSER_LOOKUP[languageName][string.upper(opcodeName)] = { opcodeName, HCOMP.TOKEN.OPCODE }
    end
  end
end

HCOMP:RegenerateTokenizerOpcodes()

--------------------------------------------------------------------------------
-- Skip a single file in input
function HCOMP:nextFile()
  table.remove(self.Code,1)
  if not self.Code[1] then
    self.Code[1] = { Text = "", Line = 1, Col = 1, File = "internal error", NextCharPos = 1 }
  end
end

-- Return next character
function HCOMP:getChar()
  local pos = self.Code[1].NextCharPos
  local char = string.sub(self.Code[1].Text,pos,pos)
  if char == "" then
    self:nextFile()
    char = string.sub(self.Code[1].Text,pos,pos)
  end
  return char
end

-- Skip current char
function HCOMP:nextChar()
  local code = self.Code[1]
  local pos = code.NextCharPos
  if pos > #code.Text then
    self:nextFile()
  else
    local char = string.sub(code.Text,pos,pos)
    if char == "\n" then
      code.Line = code.Line + 1
      code.Col = 1
    else
      code.Col = code.Col + 1
    end
    code.NextCharPos = pos + 1
  end
end



--------------------------------------------------------------------------------
-- Tokenize the code
function HCOMP:Tokenize() local TOKEN = self.TOKEN
  -- Skip whitespaces
  while (self:getChar() ==  " ") or
        (self:getChar() == "\t") or
        (self:getChar() == "\n") or
		(self:getChar() == "\r") do self:nextChar() end

  -- Read token position
  local tokenPosition = { Line = self.Code[1].Line,
                          Col  = self.Code[1].Col,
                          File = self.Code[1].File,
                          ParentFile = self.Code[1].ParentFile }

  -- Check for end of file
  if self:getChar() == "" then
    table.insert(self.Tokens,{
      Type = TOKEN.EOF,
      Data = nil,
      Position = tokenPosition,
    })
    return false
  end

  -- Is it a preprocessor macro
  if (self.Code[1].Col == 1) and (self:getChar() == "#") then
    local macroLine = ""
    while (self:getChar() ~= "") and (self:getChar() ~= "\n") do
      macroLine = macroLine .. self:getChar()
      self:nextChar()
    end

    -- Parse it
    self:ParsePreprocessMacro(macroLine,tokenPosition)
    return true
  end

  -- If still inside IFDEF, do not parse what follows
  if self.IFDEFLevel[#self.IFDEFLevel] == true then
    self:nextChar()
    return true
  end

  -- Is it a string
  if (self:getChar() == "'") or (self:getChar() == "\"") then
    local stringType = self:getChar()
    self:nextChar() -- Skip leading character

    local fetchString = ""
    while self.Code[1].NextCharPos <= #self.Code[1].Text and self:getChar() ~= stringType do

      if self:getChar() == "\\" then
        self:nextChar()
            if self:getChar() == "'"  then fetchString = fetchString .. "'"
        elseif self:getChar() == "\"" then fetchString = fetchString .. "\""
        elseif self:getChar() == "a"  then fetchString = fetchString .. "\a"
        elseif self:getChar() == "b"  then fetchString = fetchString .. "\b"
--        elseif self:getChar() == "c"  then fetchString = fetchString .. "\c"
        elseif self:getChar() == "f"  then fetchString = fetchString .. "\f"
        elseif self:getChar() == "r"  then fetchString = fetchString .. "\r"
        elseif self:getChar() == "n"  then fetchString = fetchString .. "\n"
        elseif self:getChar() == "t"  then fetchString = fetchString .. "\t"
        elseif self:getChar() == "v"  then fetchString = fetchString .. "\v"
        elseif self:getChar() == "0"  then fetchString = fetchString .. "\0"
        end
        self:nextChar()
      elseif self:getChar() == "\n" then
        self:Error("Missing terminating " .. stringType .. " character",
          tokenPosition.Line,tokenPosition.Col,tokenPosition.File)
      else
        fetchString = fetchString .. self:getChar()
        self:nextChar()
      end
    end
    self:nextChar() -- Skip trailing character

    if (stringType == "'") and (#fetchString == 1) then
      table.insert(self.Tokens,{
        Type = TOKEN.CHAR,
        Data = string.byte(fetchString),
        Position = tokenPosition,
      })
    else
      --if stringType == "'" then
      --  self:Warning("Using character definition syntax for defining a string - might cause problems")
      --end
      table.insert(self.Tokens,{
        Type = TOKEN.STRING,
        Data = fetchString,
        Position = tokenPosition,
      })
    end
    return true
  end

  -- Fetch entire token
  local token = ""
  while string.find(self:getChar(),"[%w_.@]") do
    token = token .. self:getChar()
    self:nextChar()
  end

  -- Check if token was redefined
  if (token ~= "") and (self.Defines[token]) then
    if token == "__FILE__" then
      table.insert(self.Tokens,{
        Type = TOKEN.STRING,
        Data = tokenPosition.File,
        Position = tokenPosition,
      })
      return true
    elseif token == "__LINE__" then
      table.insert(self.Tokens,{
        Type = TOKEN.STRING,
        Data = tostring(tokenPosition.Line),
        Position = tokenPosition,
      })
      return true
    else
      token = self.Defines[token]
    end
  end

  local is_symbol = false

  -- If no alphanumeric token fetched, try to fetch the special-character ones
  if token == "" then
    token = self:getChar()
    self:nextChar()

    if HCOMP.PARSER_DBCHAR[self.Settings.CurrentLanguage][token] and HCOMP.PARSER_DBCHAR[self.Settings.CurrentLanguage][token][self:getChar()] then
      local curChar = self:getChar()
      token = token .. curChar
      self:nextChar()
      if token == "//" then -- Line comment
        while (self:getChar() ~= "") and (self:getChar() ~= "\n") do self:nextChar() end
        return true
      elseif token == "/*" then -- Block comment open
        while self:getChar() ~= "" do
          local curChar = self:getChar()
          self:nextChar()
          if (curChar == "*") and (self:getChar() == "/") then
            self:nextChar()
            return true
          end
        end

        -- Error in tokenizing
        self:Error("Comment block not closed (reached end of file)",
          tokenPosition.Line,tokenPosition.Col,tokenPosition.File)
        return true
      elseif token == "*/" then -- Block comment end (returns error token)
        table.insert(self.Tokens,{
          Type = TOKEN.COMMENT3,
          Position = tokenPosition,
        })
        return true
      end

	  -- Else it's a two-character symbol token
	  is_symbol = true

    elseif HCOMP.PARSER_SYMBOLS[self.Settings.CurrentLanguage][token] then
	  -- It's a one-character symbol token
	  is_symbol = true

	else
	  -- We have no idea what this is (it's not an identifier character, nor a recognized symbol)
	  local code = self.Code[1]
	  local character = string.match(code.Text, "^"..utf8.charpattern, code.NextCharPos - 1) or token
	  self:Error("Unknown character '"..character.."'",
        tokenPosition.Line,tokenPosition.Col,tokenPosition.File)
    end
  end

  assert(token ~= "")

  -- Determine which token it is
  local tokenLookupTable = self.PARSER_LOOKUP[self.Settings.CurrentLanguage][string.upper(token)]
  if tokenLookupTable then
    table.insert(self.Tokens,{
      Type = tokenLookupTable[2],
      Data = tokenLookupTable[1],
      Position = tokenPosition,
    })
    return true
  end

  if is_symbol then
    -- If we get here something is weird, because why would a symbol be in PARSER_DBCHARS or PARSER_SYMBOLS but not in PARSER_LOOKUP?
    self:Error("Unknown symbol '"..token.."'",
      tokenPosition.Line,tokenPosition.Col,tokenPosition.File)
  end

  -- Maybe its a number
  if tonumber(token) then
    table.insert(self.Tokens,{
      Type = TOKEN.NUMBER,
      Data = tonumber(token),
      Position = tokenPosition,
    })
    return true
  end

  -- Wow it must have been ident afterall
  table.insert(self.Tokens,{
    Type = TOKEN.IDENT,
    Data = token,
    Position = tokenPosition,
  })
  return true
end




--------------------------------------------------------------------------------
-- Print a string of tokens as an expression
function HCOMP:PrintTokens(tokenList)
  local text = ""
  if not istable(tokenList) then error("[global 1:1] Internal error 516 ("..tokenList..")") end

  for _,token in ipairs(tokenList) do
    if (token.Type == self.TOKEN.NUMBER) or
       (token.Type == self.TOKEN.OPCODE) then
        text = text..token.Data
    elseif token.Type == self.TOKEN.IDENT then
      if self.Settings.GenerateLibrary then
        if not self.LabelLookup[token.Data] then
          self.LabelLookup[token.Data] = "_"..self.LabelLookupCounter
          self.LabelLookupCounter = self.LabelLookupCounter + 1
        end
        text = text..self.LabelLookup[token.Data]
      else
        text = text..token.Data
      end
    elseif token.Type == self.TOKEN.STRING then
      text = text.."\""..token.Data.."\""
    elseif token.Type == self.TOKEN.CHAR then
      if token.Data >= 32 then
        text = text.."'"..string.char(token.Data).."'"
      else
        text = text.."'\\"..token.Data.."'"
      end
    else
      text = text..(self.TOKEN_NAME2[token.Type][token.Data or 1] or "<?>")
    end
  end
  return text
end




--------------------------------------------------------------------------------
-- Expects next token to be tok, otherwise will raise an error
function HCOMP:ExpectToken(tok)
  if not self.Tokens[self.CurrentToken] then
    if tok == self.TOKEN.EOF then
      self:Error("Expected "..HCOMP.TOKEN_NAME[tok]..", got "..HCOMP.TOKEN_NAME[self.TOKEN.EOF].." instead")
    end
  end

  if self.Tokens[self.CurrentToken].Type == tok then
    self.TokenType = self.Tokens[self.CurrentToken].Type
    self.TokenData = self.Tokens[self.CurrentToken].Data
    self.CurrentToken = self.CurrentToken + 1
  else
    self:Error("Expected "..HCOMP.TOKEN_NAME[tok]..", got "..HCOMP.TOKEN_NAME[self.Tokens[self.CurrentToken].Type].." instead")
  end
end




-- Returns true and skips a token if it matches this one
function HCOMP:MatchToken(tok)
  if istable(tok) then -- Match against a table of tokens
    for _,token in pairs(tok) do
      if self:MatchToken(token) then
        return true
      end
    end
    return false
  end
  if not self.Tokens[self.CurrentToken] then
    return tok == self.TOKEN.EOF
  end

  if self.Tokens[self.CurrentToken].Type == tok then
    self.TokenType = self.Tokens[self.CurrentToken].Type
    self.TokenData = self.Tokens[self.CurrentToken].Data
    self.CurrentToken = self.CurrentToken + 1
    return true
  else
    return false
  end
end




-- Go to next token
function HCOMP:NextToken()
  self.CurrentToken = self.CurrentToken + 1
end

-- Go to previous token
function HCOMP:PreviousToken()
  self.CurrentToken = self.CurrentToken - 1
end


-- Returns next token type. Looks forward into stream if offset is specified
function HCOMP:PeekToken(offset,extended)
  if self.Tokens[self.CurrentToken+(offset or 0)] then
    if extended then
      return self.Tokens[self.CurrentToken+(offset or 0)].Type,
             self.Tokens[self.CurrentToken+(offset or 0)].Data
    else
      return self.Tokens[self.CurrentToken+(offset or 0)].Type
    end
  else
    return self.TOKEN.EOF
  end
end




-- Store current parser state (so code could be reparsed again later)
function HCOMP:SaveParserState()
  self.SavedToken = self.CurrentToken
end




-- Get all tokens between saved state and current state. This is used for
-- reparsing expressions during resolve stage.
function HCOMP:GetSavedTokens(firstToken)
  local savedTokens = {}
  for tokenIdx = firstToken or self.SavedToken,self.CurrentToken-1 do
    table.insert(savedTokens,self.Tokens[tokenIdx])
  end
  savedTokens.TokenList = true
  return savedTokens
end




-- Restore parser state. Can accept a list of tokens and restore state to that
-- (see GetSavedTokens())
function HCOMP:RestoreParserState(tokenList)
  if tokenList then
    self.Tokens = tokenList
    self.CurrentToken = 1
  else
    self.CurrentToken = self.SavedToken
  end
end




-- Returns current position in source file
function HCOMP:CurrentSourcePosition()
  if self.CurrentToken then
    if self.Tokens[self.CurrentToken-1] then
      return self.Tokens[self.CurrentToken-1].Position
    end
  elseif self.FileName then
      return { Line = 1, Col = 1, File = self.FileName, ParentFile = 'HL-ZASM'}
  end
  return { Line = 1, Col = 1, File = "HL-ZASM", ParentFile = "HL-ZASM"}
end

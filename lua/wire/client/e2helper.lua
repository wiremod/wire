--[[
	Expression 2 Helper for Expression 2
	-HP- (and tomylobo, though he breaks a lot ^^)
	Divran made the original CPU support
	Fasteroid made the "from" column
--]]

E2Helper = {}
E2Helper.Descriptions = {}

include("e2descriptions.lua")

-- Extension / Mode Switching Support
E2Helper.Modes = {}
E2Helper.CurrentMode = "E2"

function E2Helper:RegisterMode(name)
	if self.Modes[name] then
		-- Don't overwrite a previously existing mode if possible
		-- If an addon really wants to do so, they have access to the E2Helper mode table
		return false
	else
		-- Name is available, return a table to be set up by caller
		local ModeTable = {
			Descriptions = {}, -- Item descriptions
			Items = {} -- Items
			-- There should be a ModeSetup function here taking the E2Helper table as an argument
			-- Optionally, as well, a ModeSwitch function, taking the E2Helper as an argument
			-- Will be called on switch, before the new mode's ModeSetup, used for teardown if necessary
		}

		self.Modes[name] = ModeTable
		return ModeTable
	end
end

-- Which tables are we going to use?
local function CurrentDescs()
	return E2Helper.Modes[E2Helper.CurrentMode].Descriptions
end

local function CurrentTable()
	return E2Helper.Modes[E2Helper.CurrentMode].Items
end

function E2Helper:SetMode(key)
	local mode = self.Modes[key or false]
	local cur_mode = self.Modes[self.CurrentMode]

	if mode then
		if cur_mode.ModeSwitch then
			-- For teardown of previous setup if needed
			cur_mode.ModeSwitch(self)
		end

		self.CurrentMode = key

		if mode.ModeSetup then
			mode.ModeSetup(self)
		end

		self.CategorySelect:SetVisible(key == "E2")
		self.ModeSelect:SetValue(key)
		self.Update()

		return true
	end

	return false
end

local function update_search()
	timer.Create("e2helper_search", 0.1, 1, E2Helper.Update)
end

local function get_desc(name, args)
	return CurrentDescs()[string.format("%s(%s)", name, args)] or CurrentDescs()[name]
end

-- Register the E2 mode, this shouldn't need be done twice because it indexes global for its info
local E2Mode = E2Helper:RegisterMode("E2")

if E2Mode then
	local E2ModeMetatable = {
		__index = function(self, key)
			if key == "Items" then return wire_expression2_funcs end
			if key == "Descriptions" then return E2Helper.Descriptions end
			return nil
		end
	}

	E2Mode.Items = nil
	E2Mode.Descriptions = nil

	-- The metatable is needed because storing a ref to wire_expression2_funcs
	-- and then causing e2 to reload (like changing extensions) doesn't update the ref
	-- or something like that, it causes e2helper to access nil values
	setmetatable(E2Mode, E2ModeMetatable)

	E2Mode.ModeSetup = function(E2HelperPanel)
		E2HelperPanel.FunctionColumn:SetName("Function")
		E2HelperPanel.FunctionColumn:SetWidth(126)
		E2HelperPanel.FromColumn:SetName("From")
		E2HelperPanel.FromColumn:SetWidth(80)
		E2HelperPanel.TakesColumn:SetName("Takes")
		E2HelperPanel.TakesColumn:SetWidth(60)
		E2HelperPanel.ReturnsColumn:SetName("Returns")
		E2HelperPanel.ReturnsColumn:SetWidth(60)
		E2HelperPanel.CostColumn:SetName("Cost")
		E2HelperPanel.CostColumn:SetWidth(46)
	end
end

function E2Helper.Create(reset, search_text)
	if reset then
		cookie.Delete("e2helper_w")
		cookie.Delete("e2helper_h")
		cookie.Delete("e2helper_maxresults")
	end

	local frame = vgui.Create("DFrame")
	E2Helper.Frame = frame
	frame:SetSizable(true)
	frame:SetScreenLock(true)
	frame:SetMinWidth(400)
	frame:SetMinHeight(300)
	frame:SetDeleteOnClose(false)
	frame:SetVisible(false)
	frame:SetTitle("E2Helper")

	local w = cookie.GetNumber("e2helper_w", frame:GetMinWidth())
	local h = cookie.GetNumber("e2helper_h", 425)
	frame:SetSize(math.Clamp(w, frame:GetMinWidth(), ScrW()), math.Clamp(h, frame:GetMinHeight(), ScrH()))
	frame:Center()

	E2Helper.DescriptionEntry = vgui.Create("DTextEntry", frame)
	E2Helper.DescriptionEntry:SetTall(45)
	E2Helper.DescriptionEntry:SetEditable(true)
	E2Helper.DescriptionEntry:SetMultiline(true)

	E2Helper.ResultFrame = vgui.Create("DListView", frame)
	E2Helper.ResultFrame:SetMultiSelect(false)

	E2Helper.Columns = {
		E2Helper.ResultFrame:AddColumn("Function"),
		E2Helper.ResultFrame:AddColumn("From"),
		E2Helper.ResultFrame:AddColumn("Takes"),
		E2Helper.ResultFrame:AddColumn("Returns"),
		E2Helper.ResultFrame:AddColumn("Cost")
	}

	-- Name keys for backwards compatibility
	E2Helper.FunctionColumn = E2Helper.Columns[1]
	E2Helper.FromColumn = E2Helper.Columns[2]
	E2Helper.TakesColumn = E2Helper.Columns[3]
	E2Helper.ReturnsColumn = E2Helper.Columns[4]
	E2Helper.CostColumn = E2Helper.Columns[5]

	-- Leave room for both E2 and ZASM headers when the scrollbar is visible
	E2Helper.FunctionColumn:SetMinWidth(64)
	E2Helper.FromColumn:SetMinWidth(40)
	E2Helper.TakesColumn:SetMinWidth(38)
	E2Helper.ReturnsColumn:SetMinWidth(50)
	E2Helper.CostColumn:SetMinWidth(46)

	function E2Helper.ResultFrame:OnClickLine(line)
		self:ClearSelection()
		self:SelectItem(line)

		local const = E2Helper.constants[line]

		if const then
			E2Helper.FuncEntry:SetText(line:GetValue(1) .. " (" .. const.type .. ")")

			if const.description then
				E2Helper.DescriptionEntry:SetText(const.description)
				E2Helper.DescriptionEntry:SetTextColor(color_black)
			else
				E2Helper.DescriptionEntry:SetText("No description found")
				E2Helper.DescriptionEntry:SetTextColor(Color(128, 128, 128))
			end

			return
		end

		local event = E2Helper.events[line]

		if event then
			local argnames = {}

			for _, arg in ipairs(event.args) do
				local typename = wire_expression_types2[arg.type][1]:lower()
				if typename == "normal" then typename = "number" end

				table.insert(argnames, typename .. " " .. string.lower(arg.placeholder))
			end

			E2Helper.FuncEntry:SetText(string.format("event %s(%s)", event.name, table.concat(argnames, ", ")))

			if event.description then
				E2Helper.DescriptionEntry:SetText(event.description)
				E2Helper.DescriptionEntry:SetTextColor(color_black)
			else
				E2Helper.DescriptionEntry:SetText("No description found")
				E2Helper.DescriptionEntry:SetTextColor(Color(128, 128, 128))
			end

			return
		end

		E2Helper.FuncEntry:SetText(E2Helper.GetFunctionSyntax(line:GetValue(1), line:GetValue(3), line:GetValue(4)))
		local description = get_desc(line:GetValue(1), line:GetValue(3))

		if description then
			E2Helper.DescriptionEntry:SetText(description)
			E2Helper.DescriptionEntry:SetTextColor(color_black)
		else
			E2Helper.DescriptionEntry:SetText("No description found")
			E2Helper.DescriptionEntry:SetTextColor(Color(128, 128, 128))
		end
	end

	E2Helper.Image = vgui.Create("DImage", frame)
	E2Helper.Image:SetImage("expression 2/cog.vtf")
	E2Helper.Image:SetImageColor(Color(255, 0, 0, 8))

	E2Helper.ResultLabel = vgui.Create("DLabel", frame)
	E2Helper.NameEntry = vgui.Create("DTextEntry", frame)
	E2Helper.NameEntry:SetText(search_text or "")
	E2Helper.FromEntry = vgui.Create("DTextEntry", frame)
	E2Helper.ParamEntry = vgui.Create("DTextEntry", frame)
	E2Helper.ReturnEntry = vgui.Create("DTextEntry", frame)
	E2Helper.SearchEntries = { E2Helper.NameEntry, E2Helper.FromEntry, E2Helper.ParamEntry, E2Helper.ReturnEntry }

	for _, entry in ipairs(E2Helper.SearchEntries) do
		entry.OnTextChanged = update_search
	end

	E2Helper.FuncEntry = vgui.Create("DTextEntry", frame)
	E2Helper.FuncEntry:SetEditable(true)

	E2Helper.MaxEntry = vgui.Create("DNumberWang", frame)
	E2Helper.MaxEntry:SetSize(54, 22)
	E2Helper.MaxEntry:SetDecimals(0)

	-- DNumberWang defaults to a maximum of 100 until the E2 data arrives
	E2Helper.MaxEntry:SetText(tostring(cookie.GetNumber("e2helper_maxresults", 50)))

	function E2Helper.MaxEntry:OnValueChanged(value)
		cookie.Set("e2helper_maxresults", value)
		timer.Create("e2helper_search", 1, 1, E2Helper.Update)
	end

	timer.Create("E2Helper.SetMaxEntry", 1, 0, function()
		if e2_function_data_received then
			E2Helper.MaxEntry:SetMax(table.Count(wire_expression2_funcs) + table.Count(wire_expression2_constants) + table.Count(E2Lib.Env.Events))
			timer.Remove("E2Helper.SetMaxEntry")
		end
	end)

	E2Helper.MaxLabel = vgui.Create("DLabel", frame)
	E2Helper.MaxLabel:SetText("Max results:")
	E2Helper.MaxLabel:SizeToContents()

	E2Helper.CategorySelect = vgui.Create("DComboBox", frame)
	E2Helper.CategorySelect:SetWide(78)
	E2Helper.CategorySelect:SetSortItems(false)
	E2Helper.CategorySelect:AddChoice("All", nil, true)
	E2Helper.CategorySelect:AddChoice("Events")
	E2Helper.CategorySelect:AddChoice("Constants")
	E2Helper.CategorySelect:AddChoice("Functions")
	E2Helper.CategorySelect.OnSelect = E2Helper.Update

	E2Helper.ModeSelect = vgui.Create("DComboBox", frame)
	E2Helper.ModeSelect:SetWide(64)

	for name in pairs(E2Helper.Modes) do
		E2Helper.ModeSelect:AddChoice(name)
	end

	E2Helper.ModeSelect:SetVisible(table.Count(E2Helper.Modes) > 1)

	function E2Helper.ModeSelect:OnSelect(index, value)
		E2Helper:SetMode(value)
	end

	function frame:OnSizeChanged(width, height)
		E2Helper.Resize()
		cookie.Set("e2helper_w", width)
		cookie.Set("e2helper_h", height)
	end

	E2Helper.Resize()
	E2Helper:SetMode(E2Helper.CurrentMode)
end

function E2Helper.GetFunctionSyntax(func, args, rets)
	if E2Helper.CurrentMode == "E2" then
		local signature = func .. "(" .. args .. ")"

		local ret = E2Lib.generate_signature(signature, rets, wire_expression2_funcs[signature].argnames)
		if rets ~= "" then ret = string.upper(string.sub(ret, 1, 1)) .. string.sub(ret, 2) end

		return ret
	else
		-- local args = string.gsub(args, "(%a)", "%1,", string.len( args ) - 1) -- this gsub puts a comma in between each letter
		return func .. " " .. args
	end
end

function E2Helper.Update()
	E2Helper.ResultFrame:Clear()
	E2Helper.FuncEntry:SetText("")
	E2Helper.DescriptionEntry:SetText("")
	E2Helper.constants = {}
	E2Helper.events = {}

	local is_e2 = E2Helper.CurrentMode == "E2"
	local category = E2Helper.CategorySelect:GetSelected()
	local search_name = string.lower(E2Helper.NameEntry:GetValue())
	local search_from = string.lower(E2Helper.FromEntry:GetValue())
	local search_args = string.lower(E2Helper.ParamEntry:GetValue())
	local search_rets = string.lower(E2Helper.ReturnEntry:GetValue())
	local maxcount = E2Helper.MaxEntry:GetValue()
	local results = {}

	local function matches(name, from, args, rets)
		return string.find(string.lower(name), search_name, 1, true)
			and string.find(string.lower(from or ""), search_from, 1, true)
			and string.find(string.lower(args), search_args, 1, true)
			and string.find(string.lower(rets), search_rets, 1, true)
	end

	if is_e2 and (category == "All" or category == "Constants") then
		for name, constant in pairs(wire_expression2_constants) do
			if matches(name, constant.extension, "", constant.type) then
				table.insert(results, { name, constant.extension, "", constant.type, 0, constant = constant })
			end
		end
	end

	if is_e2 and (category == "All" or category == "Events") then
		for _, event in pairs(E2Lib.Env.Events) do
			local rets = ""
			for _, arg in ipairs(event.args) do
				rets = rets .. arg.type
			end

			if matches(event.name, event.extension, "", rets) then
				table.insert(results, { event.name, event.extension, "", rets, 0, event = event })
			end
		end
	end

	if (not is_e2 or category == "All" or category == "Functions") then
		for _, v in pairs(CurrentTable()) do
			local name, from, args, rets, cost
			if is_e2 then
				name, args = string.match(v[1], "^([^(]+)%(([^)]*)%)$")
				from, rets, cost = v.extension, v[2], v[4] or 20
			else
				name, from, args, rets, cost = unpack(v)
			end

			if (not is_e2 or string.sub(v[1], 1, 3) ~= "op:") and matches(name, from, args, rets) then
				table.insert(results, { name, from, args, rets, cost })
			end
		end
	end

	local function sort_key(name)
		return string.gsub(string.lower(name), "^_", "")
	end

	table.sort(results, function(a, b)
		local key_a, key_b = sort_key(a[1]), sort_key(b[1])
		if key_a ~= key_b then return key_a < key_b end

		if a[1] ~= b[1] then return a[1] < b[1] end
		if a[3] ~= b[3] then return a[3] < b[3] end

		return (a[2] or "") < (b[2] or "")
	end)

	local shown = math.max(math.min(#results, maxcount), 0)

	for i = 1, shown do
		local result = results[i]
		local line = E2Helper.ResultFrame:AddLine(unpack(result, 1, 5))
		if result.constant then E2Helper.constants[line] = result.constant end
		if result.event then E2Helper.events[line] = result.event end
	end

	if shown < #results then
		E2Helper.ResultLabel:SetText(shown .. " of " .. #results .. " results")
	else
		E2Helper.ResultLabel:SetText(shown .. " results")
	end

	E2Helper.ResultLabel:SizeToContents()
end

function E2Helper.Show(search_text)
	if not IsValid(E2Helper.Frame) then
		E2Helper.Create(false, search_text)
	end

	E2Helper.Frame:MakePopup()
	E2Helper.Frame:SetVisible(true)

	if search_text and search_text ~= E2Helper.NameEntry:GetValue() then
		E2Helper.NameEntry:SetText(search_text)
		E2Helper.Update()
	else
		E2Helper.NameEntry:RequestFocus()
	end
end

function E2Helper.Resize()
	local w, h = E2Helper.Frame:GetSize()
	local width = w - 10
	local left = 0

	for i, entry in ipairs(E2Helper.SearchEntries) do
		local right = math.floor(width * i / #E2Helper.SearchEntries)
		entry:SetPos(5 + left, 32)
		entry:SetWide(right - left)
		left = right
	end

	-- Same right margin as the search entries
	local footer_y = h - 5 - E2Helper.ModeSelect:GetTall()
	local max_x = w - 5 - E2Helper.MaxEntry:GetWide()
	local label_x = max_x - 5 - E2Helper.MaxLabel:GetWide()
	local mode_x = label_x - 10 - E2Helper.ModeSelect:GetWide()
	local category_right = E2Helper.ModeSelect:IsVisible() and mode_x - 5 or label_x - 10
	E2Helper.ResultLabel:SetPos(8, footer_y + 4)
	E2Helper.CategorySelect:SetPos(category_right - E2Helper.CategorySelect:GetWide(), footer_y)
	E2Helper.ModeSelect:SetPos(mode_x, footer_y)
	E2Helper.MaxLabel:SetPos(label_x, footer_y + 4)
	E2Helper.MaxEntry:SetPos(max_x, footer_y)

	local description_y = footer_y - 5 - E2Helper.DescriptionEntry:GetTall()
	local func_y = description_y - 5 - E2Helper.FuncEntry:GetTall()
	E2Helper.DescriptionEntry:SetPos(5, description_y)
	E2Helper.DescriptionEntry:SetWide(width)
	E2Helper.FuncEntry:SetPos(5, func_y)
	E2Helper.FuncEntry:SetWide(width)

	local list_y = 32 + E2Helper.NameEntry:GetTall() + 5
	local list_height = func_y - 5 - list_y
	E2Helper.ResultFrame:SetPos(5, list_y)
	E2Helper.ResultFrame:SetSize(width, list_height)

	local header = E2Helper.ResultFrame:GetHeaderHeight()
	local size = math.min(width, list_height - header) - 30
	E2Helper.Image:SetPos((w - size) / 2, list_y + (list_height + header - size) / 2)
	E2Helper.Image:SetSize(size, size)
end

local prev_ctrl_q

hook.Add("Think", "E2Helper_KeyListener", function()
	if E2Helper.Frame then
		local ctrl_q = input.IsKeyDown(KEY_Q) and (input.IsKeyDown(KEY_LCONTROL) or input.IsKeyDown(KEY_RCONTROL))

		if ctrl_q and not prev_ctrl_q and E2Helper.Frame:IsActive() then
			E2Helper.Frame:SetVisible(false)
		end

		prev_ctrl_q = ctrl_q
	end
end)

concommand.Add("e2helper", function()
	E2Helper.Show()
end)

concommand.Add("e2helper_reset", function()
	if E2Helper.Frame then
		E2Helper.Frame:SetDeleteOnClose(true)
		E2Helper.Frame:Close()
	end

	E2Helper.Create(true)
end)

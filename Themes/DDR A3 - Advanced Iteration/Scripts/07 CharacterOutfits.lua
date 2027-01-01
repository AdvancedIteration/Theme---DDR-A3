-- DanceStages: keep concrete selections as folder names. Only a scoped
-- RANDOM needs a new value. A colon cannot be part of a Windows folder.
DDRCharacterOutfits = {}
local O = DDRCharacterOutfits
local prefix = "Random:"
local catalog, rolls

local function splitFolder(folder)
	local version, name = folder:match("^%(([^)]+)%)%s*(.+)$")
	if not version then version, name = folder:match("^%[([^%]]+)%]%s*(.+)$") end
	if not version then return folder:upper(), "DEFAULT" end
	version, name = version:upper(), name:upper()
	-- PiX's original outfits use the series tag in place of the dancer name.
	if version == "PIX" then return "PIX", name end
	local base, number = name:match("^(.+)%s+(%d+)$")
	if base then name = base; version = version .. " #" .. number end
	if name == "GEISHA ZUKIN" then name = "GEISHA-ZUKIN" end
	local who, variant = name:match("^(%S+)%s+(.+)$")
	if variant == "RYUSEI" or variant == "KAC" or who == "RINON" or who == "DISK" then
		return who, version .. " " .. variant
	end
	return name, version
end

local function build()
	local groups, names, byValue, byName = {}, {}, {}, {}
	for _,folder in ipairs(GetAllCharacterNames()) do
		if folder ~= "Random" and folder ~= "None" and FILEMAN:DoesFileExist("/Characters/"..folder.."/model.txt") then
			local name, label = splitFolder(folder)
			local g = byName[name]
			if not g then
				g = {name=name, labels={}, values={}}
				byName[name] = g
				groups[#groups+1] = g
			end
			-- Allow extra installations with both [series] and (series) folders.
			for _,other in ipairs(g.labels) do
				if label == other then label = folder; break end
			end
			g.labels[#g.labels+1] = label
			g.values[#g.values+1] = folder
		end
	end
	table.sort(groups, function(a,b) return a.name < b.name end)
	table.insert(groups, 1, {name="RANDOM", labels={"RANDOM"}, values={"Random"}})
	groups[#groups+1] = {name="NONE", labels={"NONE"}, values={"None"}}
	for i,g in ipairs(groups) do
		g.index = i
		names[i] = g.name
		g.count = #g.values
		if g.count > 1 then
			g.labels[g.count+1] = "RANDOM"
			g.values[g.count+1] = prefix .. g.name
		end
		for j,value in ipairs(g.values) do byValue[value] = {group=g, slot=j} end
	end
	return {groups=groups, names=names, byValue=byValue, byName=byName}
end

local function list()
	if not catalog then catalog = build() end
	return catalog
end

function O.IsRandom(value)
	return type(value) == "string" and value:sub(1,#prefix) == prefix
end

local function lookup(value)
	local c = list()
	local hit = c.byValue[value]
	if hit then return hit.group, hit.slot end
	-- A previously random wardrobe may now contain only one outfit.
	if O.IsRandom(value) then return c.byName[value:sub(#prefix+1)] or c.groups[#c.groups], 1 end
	return c.groups[1], 1
end

function O.BeginStage()
	rolls = {}
end
O.BeginStage()

-- Resolve once per side for the stage, the optional lesson adapter and cut-ins.
-- A missing wardrobe must never pick an unrelated character.
function O.Resolve(pn, value)
	local hit = rolls[pn]
	if hit and hit.value == value then return hit.folder end
	local g = list().byName[value:sub(#prefix+1)]
	local pool = {}
	if g then
		for i=1,g.count do pool[i] = g.values[i] end
	end
	local folder = "None"
	while #pool > 0 do
		local candidate = table.remove(pool, math.random(#pool))
		local path = "/Characters/"..candidate.."/"
		if FILEMAN:DoesFileExist(path.."character.ini") and DDRCharacterMotions.Materials(path.."model.txt") then
			folder = candidate
			break
		end
	end
	rolls[pn] = {value=value, folder=folder}
	return folder
end

-- Two native SelectOne rows. The detail screen has one shared profile.
-- In VERSUS the engine shares the number of slots, but each side has its
-- own labels, boundaries and current selection in the custom options panel.
function O.Rows(profile, read, write)
	local c = list()
	local changed = profile and "DDRProfileOutfitsChanged" or "DDRPlayOutfitsChanged"
	local states = {}
	local function state(pn)
		local key = profile and "profile" or pn
		local s = states[key]
		if not s then
			local g, slot = lookup(read(pn))
			s = {group=g, slots={[g]=slot}}
			states[key] = s
		end
		return s
	end
	local function current(pn)
		local s = state(pn)
		return s.group, s.slots[s.group] or 1
	end
	local function choices()
		if profile then return current(PLAYER_1).labels end
		local labels = {"NONE"}
		for _,pn in ipairs(GAMESTATE:GetEnabledPlayers()) do
			local g = current(pn)
			if #g.labels >= #labels then labels = g.labels end
		end
		return labels
	end
	local function row(outfit)
		local t = {
			Name = outfit and "CharacterOutfit" or (profile and "CharacterProfile" or "Characters"),
			LayoutType = "ShowOneInRow", SelectType = "SelectOne",
			OneChoiceForAllPlayers = profile, ExportOnChange = true,
			Choices = outfit and choices() or c.names,
			LoadSelections = function(self, selected, pn)
				local g, slot = current(pn)
				selected[outfit and slot or g.index] = true
			end,
			SaveSelections = function(self, selected, pn)
				if not profile and DanceStageNoneFocused(SCREENMAN:GetTopScreen(),pn) then return end
				local s = state(pn)
				local g, slot = current(pn)
				local index
				for i=1,#self.Choices do if selected[i] then index = i; break end end
				if not index then return end
				if outfit then
					if index == slot or not g.values[index] then return end
					s.slots[g] = index
				else
					if index == g.index then return end
					s.group = c.groups[index]
				end
				g, slot = current(pn)
				write(pn, g.values[slot])
				if not outfit then MESSAGEMAN:Broadcast(changed) end
			end,
		}
		if outfit then
			t.ReloadRowMessages = {changed}
			t.Reload = function(self)
				self.Choices = choices()
				return "ReloadChanged_All"
			end
		end
		return t
	end
	local pair = {character=row(false), outfit=row(true), current=current}
	if profile then O.profile = pair else O.play = pair end
	return pair.character
end

function O.PlaySelection(screen,pn)
	local c = list()
	if DanceStageNoneFocused(screen,pn) then return c.groups[#c.groups], 1 end
	if not O.play then return c.groups[1], 1 end
	return O.play.current(pn)
end

-- RANDOM outfit previews show the character's first card without drawing.
function O.Preview(g,slot)
	return g.values[slot > g.count and 1 or slot]
end

-- Group eligibility and transactional editor. The prediction model is unchanged.
-- Saved choices override defaults; history protection needs an explicit per-song force.
LevelConvertGroups = {}
local G = LevelConvertGroups
local PREF = "LevelConvertGroups"
local saved, songSaved, forceSaved, loaded = {}, {}, {}, false

function G.Text(key, fallback)
	local ok, value = pcall(function()
		if THEME:HasString("LevelConvertGroups", key) then return THEME:GetString("LevelConvertGroups", key) end
	end)
	return ok and type(value) == "string" and value ~= "" and value or fallback or key
end

local function Normalize(name)
	return tostring(name or ""):lower():gsub("dance%s*dance%s*revolution", "ddr"):gsub("dancing%s*stage", "ddr")
end

-- Recognize the VERSION, not an arbitrary substring (EXTREME is not X).
-- Regional suffixes are allowed; no chart difficulty/DP existence is consulted.
function G.Classify(name)
	local normalized = Normalize(name)
	local numbered = normalized:match("^%s*%d+%s*%-%s*ddr") ~= nil or normalized:match("^%s*%d+%.%d+%s*%-%s*ddr") ~= nil
	local tail = normalized:match("ddr%s*(.*)")
	if not tail then return "other" end
	local token = tail:match("^([a-z0-9]+)") or ""
	local compact = tail:gsub("[^a-z0-9]", "")
	if token:match("^x%d*$") or token:match("^x[23]vs") or token == "a" or token:match("^a%d+")
		or token == "world" or compact:match("^grandprix")
		or (tonumber(token) and tonumber(token) >= 2013) then return "modern" end
	if token:match("^1st") or token:match("^2nd") or token:match("^3rd") or token:match("^[45]th")
		or token == "max" or token == "max2" or token == "extreme"
		or token == "supernova" or token == "supernova2" then return "old" end
	-- Numbered but unrecognized versions are not automatically treated as old.
	if numbered then return "other" end
	return "old" -- household/overseas DDR titles; users can override exceptions
end
function G.IsDDR(name) return Normalize(name):find("ddr", 1, true) ~= nil end

-- Preserve the original rule 4 list without classifying author packs as DDR.
-- Read the same configurable words as LevelConvertJudge; do not add heuristics.
function G.RecommendedTarget(name)
	if G.Classify(name) == "old" then return true end
	local key = tostring(name or ""):lower():gsub("[^a-z0-9\128-\255]", "")
	for _, word in ipairs(LEVEL_CONVERT_GROUP_WORDS or {}) do
		local match = tostring(word):lower():gsub("[^a-z0-9\128-\255]", "")
		if match ~= "" and key:find(match, 1, true) then return true end
	end
	return false
end

local function Hex(text)
	return (text:gsub(".", function(c) return string.format("%02x", c:byte()) end))
end
local function Unhex(text)
	if text == "" or #text % 2 ~= 0 or text:find("[^0-9a-f]") then return nil end
	return (text:gsub("..", function(c) return string.char(tonumber(c, 16)) end))
end
function G.Decode(text)
	if type(text) == "string" and (text:sub(1, 5) == "LCG2\n" or text:sub(1, 5) == "LCG3\n") then
		local groups, songs, forces = {}, {}, {}
		for line in text:sub(6):gmatch("[^\n]+") do
			local group, bit = line:match("^G\t([0-9a-f]+)\t([01])$")
			if group then
				group = Unhex(group)
				if not group or group:find("%z") or groups[group] ~= nil then return nil end
				groups[group] = bit == "1"
			else
				local key
				local tag
				tag, group, key, bit = line:match("^([SF])\t([0-9a-f]+)\t([0-9a-f]+)\t([01])$")
				if tag == "F" and (text:sub(1, 5) ~= "LCG3\n" or bit ~= "1") then return nil end
				group, key = group and Unhex(group), key and Unhex(key)
				if not group or not key or group:find("%z") or key:find("%z") then return nil end
				local dest = tag == "F" and forces or songs
				dest[group] = dest[group] or {}
				if dest[group][key] ~= nil then return nil end
				dest[group][key] = bit == "1"
			end
		end
		for group, entries in pairs(forces) do
			for key in pairs(entries) do
				if not songs[group] or songs[group][key] ~= true then return nil end
			end
		end
		return groups, songs, forces
	end
	if type(text) ~= "string" or text:sub(1, 5) ~= "LCG1\n" then return nil end
	local result = {}
	for line in text:sub(6):gmatch("[^\n]+") do
		local key, bit = line:match("^([0-9a-f]+)\t([01])$")
		key = key and Unhex(key)
		if not key or key:find("%z") or result[key] ~= nil then return nil end
		result[key] = bit == "1"
	end
	return result, {}, {}
end
function G.Encode(values, songs, forces)
	local keys, lines = {}, {forces and "LCG3" or songs and "LCG2" or "LCG1"}
	for key in pairs(values) do keys[#keys + 1] = key end
	table.sort(keys)
	for _, key in ipairs(keys) do lines[#lines + 1] = (songs and "G\t" or "") .. Hex(key) .. "\t" .. (values[key] and "1" or "0") end
	if songs then
		local groups = {}
		for group in pairs(songs) do groups[#groups + 1] = group end
		table.sort(groups)
		for _, group in ipairs(groups) do
			local entries = {}
			for key in pairs(songs[group]) do entries[#entries + 1] = key end
			table.sort(entries)
			for _, key in ipairs(entries) do
				lines[#lines + 1] = "S\t" .. Hex(group) .. "\t" .. Hex(key) .. "\t" .. (songs[group][key] and "1" or "0")
			end
		end
	end
	if forces then
		local groups = {}
		for group in pairs(forces) do groups[#groups + 1] = group end
		table.sort(groups)
		for _, group in ipairs(groups) do
			local entries = {}
			for key, value in pairs(forces[group]) do if value then entries[#entries + 1] = key end end
			table.sort(entries)
			for _, key in ipairs(entries) do lines[#lines + 1] = "F\t" .. Hex(group) .. "\t" .. Hex(key) .. "\t1" end
		end
	end
	return table.concat(lines, "\n") .. "\n"
end
local function Load()
	if loaded then return end
	loaded = true
	local path = "Save/UserPrefs/" .. THEME:GetThemeDisplayName() .. "/" .. PREF .. ".cfg"
	if FILEMAN:DoesFileExist(path) then
		local text = ReadPrefFromFile(PREF)
		local parsed, songs, forces = G.Decode(text)
		if parsed then saved, songSaved, forceSaved = parsed, songs, forces else Trace("[LevelConvertGroups] invalid settings; using defaults") end
	end
end
function G.IsTarget(name)
	Load()
	local key = tostring(name or ""):lower()
	if saved[key] ~= nil then return saved[key], "group-saved" end
	return G.RecommendedTarget(name), "group-default"
end
-- Keep the virtual source root (Songs / AdditionalSongs), never key by title/userdata.
function G.SongKey(song)
	return tostring(song:GetSongDir() or ""):gsub("\\", "/"):gsub("/+", "/"):gsub("^/", ""):gsub("/$", ""):lower()
end
function G.IsSongTarget(song)
	Load()
	local group = tostring(song:GetGroupName() or ""):lower()
	local overrides = songSaved[group]
	local value = overrides and overrides[G.SongKey(song)]
	if value ~= nil then return value, "song-saved" end
	return G.IsTarget(song:GetGroupName())
end
function G.IsForced(song)
	Load()
	local group = tostring(song:GetGroupName() or ""):lower()
	return forceSaved[group] and forceSaved[group][G.SongKey(song)] == true or false
end
local function Copy(values)
	local result = {}
	for key, value in pairs(values or {}) do result[key] = value end
	return result
end
function G.Songs(entry)
	if entry.songs then return entry.songs end
	entry.songs = {}
	for _, song in ipairs(SONGMAN:GetSongsInGroup(entry.name) or {}) do
		local key = G.SongKey(song)
		entry.songs[#entry.songs + 1] = {name = song:GetDisplayFullTitle(), key = key, song = song}
	end
	table.sort(entry.songs, function(a, b) return a.name == b.name and a.key < b.key or a.name < b.name end)
	return entry.songs
end
function G.SongTarget(entry, item)
	local value = entry.overrides[item.key]
	if value ~= nil then return value end
	return entry.target
end
function G.SetSong(entry, item, value)
	local changed = G.SongTarget(entry, item) ~= value or not value and entry.forces[item.key] == true
	if not changed then return false end
	if not value then entry.forces[item.key] = nil end
	entry.overrides[item.key] = nil
	if value ~= entry.target then entry.overrides[item.key] = value end
	entry.selectedCount = nil
	return true
end
function G.SongForced(entry, item) return entry.forces[item.key] == true end
function G.SetForce(entry, item, value)
	local changed = G.SongForced(entry, item) ~= value or not G.SongTarget(entry, item)
	if value then entry.forces[item.key], entry.overrides[item.key] = true, true
	else
		entry.forces[item.key] = nil
		entry.overrides[item.key] = nil
		if not entry.target then entry.overrides[item.key] = true end
	end
	entry.selectedCount = nil
	return changed
end
function G.Summary(entry)
	local songs, count = G.Songs(entry), 0
	if entry.selectedCount ~= nil then return entry.selectedCount, #songs end
	for _, item in ipairs(songs) do if G.SongTarget(entry, item) then count = count + 1 end end
	entry.selectedCount = count
	return count, #songs
end
function G.ResetGroup(entry, value)
	local changed = entry.target ~= value or next(entry.overrides) ~= nil or next(entry.forces) ~= nil
	entry.target, entry.overrides, entry.forces = value, {}, {}
	entry.selectedCount = nil
	return changed
end
function G.HasOverrides(list, operation)
	for _, entry in ipairs(list) do
		local affected = not operation or operation == "all-on" or operation == "all-off"
			or operation == "old-on" and entry.era == "old" or operation == "modern-off" and entry.era == "modern"
		if affected and (next(entry.overrides) ~= nil or next(entry.forces) ~= nil) then return true end
	end
	return false
end
-- Inspect only the selected song's metadata; no simfile IO or prediction here.
function G.Protection(item)
	if type(LevelConvertAlreadyModern) ~= "function" then return "unknown" end
	if item.protection then return item.protection end
	if type(LevelConvertProtectionReason) == "function" then
		item.reason = LevelConvertProtectionReason(item.song)
		item.protection = item.reason and "protected" or "none"
		return item.protection
	end
	for _, step in ipairs(item.song:GetAllSteps() or {}) do
		local auto = type(step.IsAutogen) == "function" and step:IsAutogen()
		if not auto and step:GetDifficulty() ~= "Difficulty_Edit" then
			if LevelConvertAlreadyModern(item.song, step) then item.protection = "protected" return item.protection end
		end
	end
	item.protection = "none"
	return item.protection
end
function G.List()
	local list, seen = {}, {}
	for _, name in ipairs(SONGMAN:GetSongGroupNames() or {}) do
		local key = name:lower()
		if not seen[key] then
			seen[key] = true
			local target = G.IsTarget(name)
			list[#list + 1] = {name = name, key = key, target = target, era = G.Classify(name), overrides = Copy(songSaved[key]), forces = Copy(forceSaved[key])}
		end
	end
	table.sort(list, function(a, b) return a.key < b.key end)
	return list
end
function G.Bulk(list, operation)
	local changed = 0
	for _, entry in ipairs(list) do
		local value = entry.target
		if operation == "all-on" or (operation == "old-on" and entry.era == "old") then value = true
		elseif operation == "all-off" or (operation == "modern-off" and entry.era == "modern") then value = false end
		local affected = operation == "all-on" or operation == "all-off"
			or operation == "old-on" and entry.era == "old" or operation == "modern-off" and entry.era == "modern"
		if affected and G.ResetGroup(entry, value) then changed = changed + 1 end
	end
	return changed
end
-- Draft defaults; the existing song protection remains authoritative at runtime.
function G.Recommend(list)
	local changed = 0
	for _, entry in ipairs(list) do
		if G.ResetGroup(entry, G.RecommendedTarget(entry.name)) then changed = changed + 1 end
	end
	return changed
end
function G.Save(list)
	if type(LevelConvertNativeSettingChanged) ~= "function" or type(LevelConvertNativePreparationDone) ~= "function" then
		Trace("[LevelConvertGroups] save unavailable: restart required")
		return false, "SaveError"
	end
	Load()
	local nextSaved, nextSongs, nextForces, count = {}, {}, {}, 0
	for key, value in pairs(saved) do nextSaved[key] = value end -- preserve temporarily absent groups
	for key, value in pairs(songSaved) do nextSongs[key] = Copy(value) end
	for key, value in pairs(forceSaved) do nextForces[key] = Copy(value) end
	for _, entry in ipairs(list) do
		nextSaved[entry.key] = entry.target == true
		nextSongs[entry.key] = Copy(entry.overrides)
		nextForces[entry.key] = Copy(entry.forces)
		local selected = G.Summary(entry)
		if selected > 0 then count = count + 1 end
	end
	if count == 0 then return false, "Empty" end
	local before = ReadPrefFromFile(PREF) or G.Encode(saved, songSaved, forceSaved)
	local after = G.Encode(nextSaved, nextSongs, nextForces)
	if not WritePrefToFile(PREF, after) or ReadPrefFromFile(PREF) ~= after then
		WritePrefToFile(PREF, before)
		return false, "SaveError"
	end
	if not WritePrefToFile("OptionRowLevelConvert", "On") or ReadPrefFromFile("OptionRowLevelConvert") ~= "On" then
		WritePrefToFile(PREF, before)
		return false, "SaveError"
	end
	saved, songSaved, forceSaved = nextSaved, nextSongs, nextForces
	if type(LevelConvertClearJudgeCache) == "function" then LevelConvertClearJudgeCache() end
	if type(LevelConvertPrefChanged) == "function" then LevelConvertPrefChanged() end
	-- Also recheck when already ON: the target set may have changed.
	if type(LevelConvertNativeSettingChanged) == "function" then LevelConvertNativeSettingChanged(true, "group targets saved") end
	Trace("[LevelConvertGroups] saved targetGroups=" .. count .. " totalGroups=" .. #list)
	return true
end

function G.OptionInputBridge()
	local owner, snapshot, queued, suspended = nil, {}, false, false
	local function Input(event)
		if event.type ~= "InputEventType_FirstPress" then return false end
		local button = event.GameButton
		if not button or button == "" then button = event.button end
		local focus = snapshot[event.PlayerNumber or GAMESTATE:GetMasterPlayerNumber() or PLAYER_1]
		if button == "Start" and focus and focus.name == "LevelConvert" and focus.choice == 1 then
			queued = true
		end
		return false
	end
	return Def.ActorFrame{
		Name = "LevelConvertGroupEntry",
		OnCommand = function(self)
			owner, snapshot, queued, suspended = nil, {}, false, false
			self:SetUpdateFunction(function()
				local top = SCREENMAN:GetTopScreen()
				if not owner then owner = top owner:AddInputCallback(Input) end
				if top ~= owner then suspended = true snapshot = {} return end
				if suspended then suspended = false snapshot = {} queued = false end
				if queued then
					queued = false snapshot = {}
					if not top:IsTransitioning() then
						local path = THEME:GetPathS("", "Common start", true)
						if path and path ~= "" then SOUND:PlayOnce(path) end
						SCREENMAN:AddNewScreenToTop("ScreenGameSettingLevelConvert")
					end
					return
				end
				for _, pn in ipairs({PLAYER_1, PLAYER_2}) do
					local ok, name, choice = pcall(function()
						local row = owner:GetOptionRow(owner:GetCurrentRowIndex(pn))
						return row:GetName(), row:GetChoiceInRowWithFocus(pn)
					end)
					snapshot[pn] = ok and {name = name, choice = choice} or nil
				end
			end)
		end,
		OffCommand = function(self)
			self:SetUpdateFunction(nil)
			if owner then owner:RemoveInputCallback(Input) end
			owner = nil snapshot = {} queued = false
		end
	}
end

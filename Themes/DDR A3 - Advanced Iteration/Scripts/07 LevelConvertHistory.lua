-- Offline identities; location-only records additionally carry protection evidence.
local byTitle = {}
local function Key(value)
	local s = tostring(value or "")
	-- NFKC-equivalent fullwidth ASCII folding; retain non-ASCII title characters.
	if s:find("\239\188", 1, true) or s:find("\239\189", 1, true) then for n = 0, 93 do
		local cp = 0xFF01 + n
		local utf = string.char(0xE0 + math.floor(cp / 4096), 0x80 + math.floor(cp / 64) % 64, 0x80 + cp % 64)
		s = s:gsub(utf, function() return string.char(33 + n) end)
	end end
	return s:lower():gsub("[^a-z0-9\128-\255]", "")
end
local ok, data = pcall(dofile, THEME:GetCurrentThemeDirectory() .. "Data/LevelConvert/History.lua")
if ok and type(data) == "table" and data.schema == 1 then
	for _, entry in ipairs(data.records or {}) do
		local artists = {}
		for _, artist in ipairs(entry.artists or {}) do artists[Key(artist)] = true end
		for _, title in ipairs(entry.titles or {}) do
			local key = Key(title)
			byTitle[key] = byTitle[key] or {}
			byTitle[key][#byTitle[key] + 1] = {artists = artists, entry = entry}
		end
	end
	local count = 0
	for _ in pairs(byTitle) do count = count + 1 end
	Trace("[LevelConvertHistory] loaded identities=" .. #(data.records or {}) .. " titles=" .. count)
else Trace("[LevelConvertHistory] history unavailable: " .. tostring(data)) end
local function Read(song, method)
	local good, value = pcall(function() return song[method](song) end)
	return good and type(value) == "string" and value or ""
end
function LevelConvertHistoryMatch(song)
	if not song then return nil end
	-- Song exposes GetDisplayArtist/GetTranslitArtist, not GetArtist.
	local artist = Key(Read(song, "GetDisplayArtist"))
	local artistTranslit = Key(Read(song, "GetTranslitArtist"))
	local subtitle = Read(song, "GetDisplaySubTitle")
	local translitSubtitle = Read(song, "GetTranslitSubTitle")
	if translitSubtitle == "" then translitSubtitle = subtitle end
	local seen, candidates = {}, {}
	for _, method in ipairs({"GetMainTitle", "GetTranslitMainTitle", "GetDisplayMainTitle"}) do
		local title = Read(song, method)
		if title ~= "" then
			local sub = method == "GetTranslitMainTitle" and translitSubtitle or subtitle
			local candidate = Key(title .. sub)
			if not seen[candidate] then seen[candidate] = true candidates[#candidates + 1] = candidate end
		end
	end
	local knownIdentity = false
	local location
	for _, candidate in ipairs(candidates) do
		local entries = byTitle[candidate]
		if entries then
			knownIdentity = true
			for _, entry in ipairs(entries) do
				if entry.artists[artist] or entry.artists[artistTranslit] then
					if entry.entry.kind ~= "location-test" then return entry.entry end
					location = entry.entry
				end
			end
		end
	end
	if location then return location end
	-- Current SkillAttack membership supplements history but cannot overrule an artist
	-- mismatch on a known historical title. Qualifiers are included in candidate keys.
	if not knownIdentity and type(LEVEL_CONVERT_MASTER) == "table" then
		for _, candidate in ipairs(candidates) do
			if LEVEL_CONVERT_MASTER[candidate] then return {current = true} end
		end
	end
	return nil
end

-- Compare all existing real SP/DP slots against ONE documented test revision.
-- Missing local charts are allowed; unknown/duplicate slots cannot prove a match.
-- Values are never used as replacement meters or as prediction-model input.
function LevelConvertLocationMatches(song, entry)
	if not song or not entry or entry.kind ~= "location-test" then return false end
	local slots = {Difficulty_Beginner = 1, Difficulty_Easy = 2,
		Difficulty_Medium = 3, Difficulty_Hard = 4, Difficulty_Challenge = 5}
	local actual, count = {}, 0
	for _, step in ipairs(song:GetAllSteps() or {}) do
		local auto = type(step.IsAutogen) == "function" and step:IsAutogen()
		local diff = step:GetDifficulty()
		if not auto and diff ~= "Difficulty_Edit" then
			local style, slot = step:GetStepsType(), slots[diff]
			if style == "StepsType_Dance_Double" and slot and slot >= 2 then slot = slot + 4
			elseif style ~= "StepsType_Dance_Single" then return false end
			if not slot or actual[slot] ~= nil then return false end
			actual[slot] = step:GetMeter()
			count = count + 1
		end
	end
	if count == 0 then return false end
	for _, expected in ipairs(entry.ratings or {}) do
		local matches = true
		for slot, meter in pairs(actual) do
			if expected[slot] ~= meter then matches = false break end
		end
		if matches then return true end
	end
	return false
end

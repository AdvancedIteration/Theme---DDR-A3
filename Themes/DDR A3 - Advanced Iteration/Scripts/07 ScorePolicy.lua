-- DDR scoring policy shared by OutFox 0.4.19 / 0.5.0.
-- W1 must be enabled before native judgment, not reconstructed from W2 afterwards.
local PREF, TARGET, MARKER = "AllowW1", "AllowW1_Everywhere", "DDRScoreAllowW1Original"
local ITEM_HISTORY_LIMIT = 64
local original
local valid = { AllowW1_Never=true, AllowW1_CoursesOnly=true, AllowW1_Everywhere=true }
local function Log(s) Trace("[DDRScorePolicy] " .. s) end
local function Read()
	local ok, value = pcall(function() return PREFSMAN:GetPreference(PREF) end)
	return ok and valid[value] and value or nil
end
local function Save(value)
	local ok, result = pcall(function()
		return WritePrefToFile(MARKER, value or "") and ReadPrefFromFile(MARKER) == (value or "")
	end)
	return ok and result == true
end
function DDRScoreW1Restore(where)
	if not original then return end
	local current = Read()
	if not current then Log("ERROR restore cannot read AllowW1 " .. tostring(where)); return end
	if current == TARGET then
		local ok = pcall(function() PREFSMAN:SetPreference(PREF, original) end)
		if not ok or Read() ~= original then
			Log("ERROR restore failed; recovery retained " .. tostring(where)); return
		end
		Log("restore " .. tostring(where) .. " AllowW1=" .. original)
	else
		Log("restore kept external setting " .. tostring(where) .. " AllowW1=" .. current)
	end
	if Save(nil) then original = nil
	else Log("ERROR cannot clear recovery marker; recovery retained") end
end
function DDRScoreW1Apply(where)
	local current = Read()
	if not current then Log("ERROR apply cannot read AllowW1 " .. tostring(where)); return false end
	if current ~= TARGET then
		if not original then
			-- Never change a shared preference without a durable, verified recovery value.
			if not Save(current) then Log("ERROR cannot save recovery marker; no change"); return false end
			original = current
		end
		local ok = pcall(function() PREFSMAN:SetPreference(PREF, TARGET) end)
		if not ok then Log("ERROR apply failed; recovery retained"); return false end
	end
	local ok, shown = pcall(function() return GAMESTATE:ShowW1() end)
	local actual = Read()
	Log("apply " .. tostring(where) .. " original=" .. tostring(original or current)
		.. " actual=" .. tostring(actual) .. " ShowW1=" .. tostring(ok and shown))
	return actual == TARGET and ok and shown == true
end

-- Clear only our own override after interrupted play. No preference file is touched
-- by loading this script unless a recovery marker from an earlier session exists.
do
	local path = "Save/UserPrefs/" .. THEME:GetThemeDisplayName() .. "/" .. MARKER .. ".cfg"
	if FILEMAN:DoesFileExist(path) then
		local ok, saved = pcall(function() return ReadPrefFromFile(MARKER) end)
		if ok and valid[saved] then original = saved; DDRScoreW1Restore("theme load")
		elseif ok and saved ~= "" then Log("ERROR invalid recovery marker; no change") end
	end
end

-- Radar counts tap/hold/lift/attack rows, but an effect-only Attack has no scored
-- tap judgment. Correct only those rows, and only after verifying the native radar
-- agrees with the complete scan. FAKE and warp notes are never scored here.
local sessions = {}
-- Retain recent stage stats through the summary screen, even across Lua GC.
local itemCounts, itemOrder = {}, {}
local ordinary = { TapNoteType_Tap=true, TapNoteType_Lift=true,
	TapNoteType_HoldHead=true, TapNoteSubType_Hold=true, TapNoteSubType_Roll=true }
function DDRScorePolicyBegin(pn)
	sessions[pn] = { songs={}, judgments={} }
end
function DDRScorePolicyScan(pn, nd, timing, radar)
	local session = sessions[pn]
	if not session or type(nd) ~= "table" then return end
	if not timing or type(timing.IsJudgableAtBeat) ~= "function" then
		Log("scan unavailable timing pn=" .. tostring(pn)); return
	end
	local unit = SHOCK_JUDGMENT_ROWS_PER_BEAT or (tostring(ProductVersion()):match("^0%.4%.") and 48 or 768)
	local rows, accepted = {}, {}
	local count = {hold=0, roll=0, lift=0, fake=0, excluded=0, attack=0, keysound=0, mine=0, unknown=0}
	for _, n in ipairs(nd) do
		local beat, nt = n[1] or n.beat, n[3] or n.notetype
		if type(beat) ~= "number" or beat ~= beat or math.abs(beat) == math.huge then
			Log("scan invalid beat pn=" .. tostring(pn)); return
		end
		if accepted[beat] == nil then
			local ok, result = pcall(function() return timing:IsJudgableAtBeat(beat) end)
			if not ok or type(result) ~= "boolean" then Log("scan timing failed pn=" .. tostring(pn)); return end
			accepted[beat] = result
		end
		if not accepted[beat] then count.excluded = count.excluded + 1
		elseif nt == "TapNoteType_Fake" then count.fake = count.fake + 1
		elseif nt == "TapNoteType_AutoKeysound" then count.keysound = count.keysound + 1
		elseif nt == "TapNoteType_Mine" then count.mine = count.mine + 1
		elseif ordinary[nt] or nt == "TapNoteType_Attack" then
			local row = math.floor(beat * unit + 0.5)
			rows[row] = rows[row] or {}
			if nt == "TapNoteType_Attack" then rows[row].attack = true; count.attack = count.attack + 1
			else rows[row].ordinary = true end
			if nt == "TapNoteSubType_Hold" then count.hold = count.hold + 1 end
			if nt == "TapNoteSubType_Roll" then count.roll = count.roll + 1 end
			if nt == "TapNoteType_Lift" then count.lift = count.lift + 1 end
		elseif nt ~= "TapNoteType_HoldTail" and nt ~= "TapNoteType_Empty" then count.unknown = count.unknown + 1 end
	end
	local tapRows, effectRows = 0, 0
	for _, row in pairs(rows) do
		if row.ordinary then tapRows = tapRows + 1
		elseif row.attack then effectRows = effectRows + 1 end
	end
	local ok, nativeRows = pcall(function() return radar:GetValue("RadarCategory_TapsAndHolds") end)
	local correction = 0
	if ok and count.unknown == 0 and nativeRows == tapRows + effectRows then correction = effectRows
	elseif effectRows > 0 then Log("scan radar mismatch; no correction pn=" .. tostring(pn)) end
	local index = 0
	local indexed = pcall(function() if GAMESTATE:IsCourseMode() then index = GAMESTATE:GetCourseSongIndex() end end)
	if not indexed or type(index) ~= "number" then Log("scan unavailable course index pn=" .. tostring(pn)); return end
	session.songs[index] = correction -- same-song retry replaces, course entries accumulate separately
	Log(string.format("scan pn=%s entry=%s tapRows=%d hold=%d roll=%d lift=%d fake=%d timingExcluded=%d attack=%d keysound=%d mine=%d unknown=%d radarRows=%s excludedEffectRows=%d",
		tostring(pn), tostring(index), tapRows, count.hold, count.roll, count.lift, count.fake,
		count.excluded, count.attack, count.keysound, count.mine, count.unknown, tostring(nativeRows), correction))
end
function DDRScorePolicyCorrection(pn)
	local total = 0
	for _, n in pairs(sessions[pn] and sessions[pn].songs or {}) do total = total + n end
	return total
end
function DDRScorePolicyJudgment(pn, tns, hns)
	local session = sessions[pn]
	if not session then return end
	local key = hns or tns
	if key then session.judgments[key] = (session.judgments[key] or 0) + 1 end
end
function DDRScorePolicyStoreItems(pss, items, mines)
	if not pss then return end
	if not itemCounts[pss] then
		itemOrder[#itemOrder + 1] = pss
		if #itemOrder > ITEM_HISTORY_LIMIT then itemCounts[table.remove(itemOrder, 1)] = nil end
	end
	itemCounts[pss] = {items=items, mines=mines}
end
function DDRScorePolicyItems(pss) return itemCounts[pss] and itemCounts[pss].items end
function DDRScorePolicyMines(pss) return itemCounts[pss] and itemCounts[pss].mines end
function DDRScorePolicyFinish(pn)
	local j = sessions[pn] and sessions[pn].judgments or {}
	Log(string.format("final pn=%s W1=%d W2=%d W3=%d W4=%d W5=%d Miss=%d Held=%d LetGo=%d excludedEffectRows=%d",
		tostring(pn), j.W1 or 0, j.W2 or 0, j.W3 or 0, j.W4 or 0, j.W5 or 0,
		j.Miss or 0, j.Held or 0, j.LetGo or 0, DDRScorePolicyCorrection(pn)))
end

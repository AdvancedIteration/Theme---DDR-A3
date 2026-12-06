-- 1st / SN2 SELECTION use A3 judgments: no W5 (BOO / ALMOST) hit region.
-- Native misses then drive life, combo, score, stage stats and saved records.
-- Timing preferences are shared: restore outside gameplay and recover after interruption.
local PREF, MARKER = "TimingWindowSecondsW5", "DDRSelectionW5Original"
local EPS = 0.0000001
local original, applied = nil, nil
local function Log(message) Trace("[DDRSelectionJudgment] " .. message) end
local function Num(name)
	local ok, value = pcall(function() return tonumber(PREFSMAN:GetPreference(name)) end)
	return ok and value and value == value and math.abs(value) < math.huge and value or nil
end
function DDRSelectionNoAlmostActive()
	local skin = type(DDRSelectionSkin) == "function" and DDRSelectionSkin() or nil
	return skin == "1st" or skin == "SuperNOVA2"
end
function DDRSelectionTapScore(score)
	if DDRSelectionNoAlmostActive() and score == "TapNoteScore_W5" then return "TapNoteScore_Miss" end
	return score
end
function DDRSelectionNoAlmostRestore(where)
	if original == nil then return end
	local current = Num(PREF)
	if current ~= nil and math.abs(current - applied) < EPS then
		PREFSMAN:SetPreference(PREF, original)
		Log(string.format("restore %s W5=%.6f", tostring(where), original))
	else
		Log("restore skipped: preference changed elsewhere " .. tostring(where))
	end
	original, applied = nil, nil
	WritePrefToFile(MARKER, "")
end
function DDRSelectionNoAlmostApply(where)
	if not DDRSelectionNoAlmostActive() then DDRSelectionNoAlmostRestore(where) return end
	local current, largest = Num(PREF), 0
	for i = 1, 4 do
		local value = Num("TimingWindowSecondsW" .. i)
		if value == nil then Log("cannot read timing preferences; no change") return end
		largest = math.max(largest, value)
	end
	if current == nil then Log("cannot read W5; no change") return end
	-- Keep W1..W4, scale and add untouched. Earlier judgments exhaust this entire region,
	-- so no input reaches W5. Do not use zero: W5 is also involved in hold-head handling.
	if current <= largest then return end
	if original == nil then
		local marker = string.format("%.12f|%.12f", current, largest)
		if not WritePrefToFile(MARKER, marker) or ReadPrefFromFile(MARKER) ~= marker then
			Log("cannot save recovery marker; no change") return
		end
		original, applied = current, largest
	end
	PREFSMAN:SetPreference(PREF, largest)
	Log(string.format("apply %s skin=%s no BOO/ALMOST W5=%.6f -> %.6f", tostring(where), tostring(DDRSelectionSkin()), current, largest))
end

-- Never leave the machine's global timing changed after a crash/theme reload.
do
	local path = "Save/UserPrefs/" .. THEME:GetThemeDisplayName() .. "/" .. MARKER .. ".cfg"
	if FILEMAN:DoesFileExist(path) then
		local text = ReadPrefFromFile(MARKER) or ""
		local a, b = text:match("^([%d%.%-]+)|([%d%.%-]+)$")
		original, applied = tonumber(a), tonumber(b)
		if original and applied then DDRSelectionNoAlmostRestore("theme load")
		else original, applied = nil, nil end
	end
end

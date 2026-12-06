-- =============================================================
-- CUT2 の譜面の間引き(2026-10-01)。仕組みと注意点は Scripts/07 Cut2.lua 冒頭。
-- 曲の頭(コースは曲が変わるたび)に、CUT2 を選んだプレイヤーの譜面から
-- 8 分の格子に乗らないノーツを消して SetNoteDataFromLua で書き戻す。
-- 作法は RandomStep/default.lua と同じ(Player から譜面が取れるまで 0.1 秒ごとに再試行 /
-- InitCommand と CurrentSongChanged の両方が来るので同じ曲の 2 回目は無視)。
-- =============================================================

local RETRY_SECONDS  = 5.0
local RETRY_INTERVAL = 0.1

local function Say(fmt, ...)
	if CUT2_TRACE then Trace("[Cut2] " .. string.format(fmt, ...)) end
end

local REQUIRED = { "Cut2Active", "Cut2Filter" }
local function Ready()
	for _, n in ipairs(REQUIRED) do
		if type(_G[n]) ~= "function" then return false end
	end
	return CUT2_ENABLE == true
end

local function SongKey()
	local song = GAMESTATE:GetCurrentSong()
	if song == nil then return nil end
	local idx = 0
	local ok, v = pcall(function() return GAMESTATE:GetCourseSongIndex() end)
	if ok and type(v) == "number" then idx = v end
	return song:GetSongDir() .. "#" .. tostring(idx)
end

local function PlayerActor(pn)
	local screen = SCREENMAN:GetTopScreen()
	if not screen then return nil end
	return screen:GetChild("Player" .. ToEnumShortString(pn))
end

local function Apply(pn, nd)
	local out, removed = Cut2Filter(nd)
	if removed == 0 then
		Say("pn=%s 消すノーツなし(notes=%d)。アシスト無しと同じ扱いになる", tostring(pn), #nd)
		return
	end
	local player = PlayerActor(pn)
	if player == nil or type(player.SetNoteDataFromLua) ~= "function" then
		Say("pn=%s Player:SetNoteDataFromLua が見つかりません", tostring(pn))
		return
	end
	local ok, err = pcall(function() player:SetNoteDataFromLua(out) end)
	Say("pn=%s %d -> %d 件(消した %d)%s", tostring(pn), #nd, #out, removed,
		ok and "" or (" 例外: " .. tostring(err)))
end

return Def.ActorFrame{
	InitCommand = function(self)
		self.tries, self.done = {}, {}
		self:queuecommand("Cut2Start")
	end,
	CurrentSongChangedMessageCommand = function(self) self:playcommand("Cut2Start") end,

	Cut2StartCommand = function(self)
		if not Ready() then return end
		local key = SongKey()
		if key == nil or self.songKey == key then return end
		self.songKey = key
		self.tries, self.done = {}, {}
		local any = false
		for _, pn in ipairs(GAMESTATE:GetEnabledPlayers()) do
			if Cut2Active(pn) then
				self.tries[tostring(pn)] = 0
				self.done[tostring(pn)] = false
				any = true
			end
		end
		if any then self:queuecommand("Cut2Scan") end
	end,

	Cut2ScanCommand = function(self)
		local pending = false
		for _, pn in ipairs(GAMESTATE:GetEnabledPlayers()) do
			local k = tostring(pn)
			if self.done[k] == false then
				local player = PlayerActor(pn)
				local nd = nil
				if player and type(player.GetNoteData) == "function" then
					local ok, res = pcall(function() return player:GetNoteData() end)
					if ok then nd = res end
				end
				if type(nd) == "table" and #nd > 0 then
					self.done[k] = true
					local ok, err = pcall(Apply, pn, nd)
					if not ok then Say("pn=%s 例外: %s", k, tostring(err)) end
				else
					self.tries[k] = (self.tries[k] or 0) + 1
					if self.tries[k] * RETRY_INTERVAL >= RETRY_SECONDS then
						self.done[k] = true
						Say("pn=%s 譜面が取れませんでした(打ち切り)", k)
					else
						pending = true
					end
				end
			end
		end
		if pending then self:sleep(RETRY_INTERVAL):queuecommand("Cut2Scan") end
	end,
}

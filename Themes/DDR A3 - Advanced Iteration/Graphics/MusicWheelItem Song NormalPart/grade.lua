local pn = ...
-- 選択中の難易度。フォルダの上では CurrentSteps を空にするので PreferredDifficulty に落とす(2026-10-04)
local function CurDiff(pn)
	local st = GAMESTATE:GetCurrentSteps(pn)
	if st then return st:GetDifficulty() end
	local ok, d = pcall(function() return GAMESTATE:GetPreferredDifficulty(pn) end)
	if ok then return d end
	return nil
end

-- その曲に選択中の難易度が無いときは、それより下で最も高い難易度(無ければ上)を使う(2026-10-04)
local FALLBACK_ORDER = { "Difficulty_Beginner", "Difficulty_Easy", "Difficulty_Medium", "Difficulty_Hard", "Difficulty_Challenge" }
local function SongDiffSteps(song, st, want)
	if not (song and st and want) then return nil, nil end
	local s = song:GetOneSteps(st, want)
	if s then return s, want end
	local idx
	for i, d in ipairs(FALLBACK_ORDER) do if d == want then idx = i break end end
	if not idx then return nil, nil end
	for i = idx - 1, 1, -1 do
		s = song:GetOneSteps(st, FALLBACK_ORDER[i])
		if s then return s, FALLBACK_ORDER[i] end
	end
	for i = idx + 1, #FALLBACK_ORDER do
		s = song:GetOneSteps(st, FALLBACK_ORDER[i])
		if s then return s, FALLBACK_ORDER[i] end
	end
	return nil, nil
end
local function SameDiffSteps(song,pn)
	if song then
		local diff = CurDiff(pn)
		if diff == nil then return nil end
		local st = GAMESTATE:GetCurrentStyle():GetStepsType()
		return (SongDiffSteps(song, st, diff))
	end
end
    
-- その記録が LIFE4 / RISKY(バッテリーゲージ)で出したものか。エンジンの記録は
-- モディファイア文字列を持つ(例 "4Lives, ..." / "1Lives")。取れなければ false。
local function UsedBattery(score)
	local ok, mods = pcall(function() return score:GetModifiers() end)
	if not ok or type(mods) ~= "string" then return false end
	return string.find(string.lower(mods), "lives", 1, true) ~= nil
end

-- アシストクリア(本家: CUT1・2 / JUMP OFF / FREEZE OFF を使ったクリア = 紫点滅)。
-- 記録のモディファイア文字列で見る(Little = CUT / NoJumps / NoHolds)。落ちた記録には付けない。
local function UsedAssist(score)
	local ok, mods = pcall(function() return score:GetModifiers() end)
	if not ok or type(mods) ~= "string" then return false end
	mods = string.lower(mods)
	return string.find(mods, "little", 1, true) ~= nil or string.find(mods, "nojumps", 1, true) ~= nil
		or string.find(mods, "noholds", 1, true) ~= nil or string.find(mods, "dizzyholds", 1, true) ~= nil   -- dizzyholds = CUT2 の目印
end

-- 2026-10-01: ランク 0 未プレー / 1 未達成 / 2 アシスト / 3 通常 / 4 LIFE4 / 5 Good / 6 Great / 7 PFC / 8 MFC
local function ClearLamp(song,steps,pn)
        local best_lamp = 0; --No Play
	    if PROFILEMAN:IsPersistentProfile(pn) then
		    local prof = PROFILEMAN:GetProfile(pn);
		    local st = GAMESTATE:GetCurrentStyle():GetStepsType();
		    local BestGetHighScoreList;
				if Profile.GetHighScoreListIfExists then
					BestGetHighScoreList = Profile.GetHighScoreListIfExists;
				else
					BestGetHighScoreList = Profile.GetHighScoreList;
				end;
			local list = BestGetHighScoreList(prof, song, steps);
		    if list then
		    	for score in ivalues(list:GetHighScores()) do
		    		local this_lamp = 0;
		    		if score:GetGrade() == 'Grade_Failed' then
		    			this_lamp = 1; --Failed
		    		elseif UsedAssist(score) and ((type(AssistFCPenalty) ~= "function") or AssistFCPenalty(score, steps) == 1) then
		    			this_lamp = 2; --Assist(FC でもアシスト)
		    		else
		    			local missed_nontaps = (score:GetHoldNoteScore'HoldNoteScore_LetGo'
		    			+ score:GetHoldNoteScore'HoldNoteScore_MissedHold'
		    			+ score:GetTapNoteScore'TapNoteScore_HitMine')>0
		    			if missed_nontaps or score:GetTapNoteScore'TapNoteScore_Miss'>0 then
		    				-- 2026-09-12: LIFE4 / RISKY でのクリアは別ランプ(本家: 通常 = 黄 / LIFE4 = 赤)。
		    				-- Legacy と同じくモディファイア文字列の "Lives"(4Lives / 1Lives)で見る。
		    				this_lamp = UsedBattery(score) and 4 or 3; --Risky / Cleared
		    			elseif score:GetTapNoteScore'TapNoteScore_W5'>0
		    				or score:GetTapNoteScore'TapNoteScore_W4'>0
		    			then
		    				this_lamp = 5; --Good FC
		    			elseif score:GetTapNoteScore'TapNoteScore_W3'>0 then
			    			this_lamp = 6; --Great FC
			    		elseif score:GetTapNoteScore'TapNoteScore_W2'>0 then
			    			this_lamp = 7; --Perfect FC
			    		elseif score:GetTapNoteScore'TapNoteScore_W1'>0 then
			    			--no reason to keep searching, this is the best one
			    			return 8; --Marvelous FC
			    		else
			    			--this means the chart has no notes.
			    			--treat this as a normal clear.
			    			return 3; --Cleared
			    		end;
			    	end;
			    	if this_lamp > best_lamp then
			    		best_lamp = this_lamp;
			    	end;
			    end;
		    end;
	    end;
	    return best_lamp;
end

-- 2026-10-01: 本家 A3 のクリアランプ(→ docs/music-wheel.md「クリアランプ(本家準拠)」)。
-- 2026-10-21: FC4種はWideLampの12Hz／光量80%。本体RGB35〜100%、
-- 元素材の白い芯＋各色光彩。八角形の淡色芯とは別。アシストのフェードは従来通り。
-- IMPORTANT: 呼び出し側(default.lua)が ..{ InitCommand } で枠の InitCommand を上書きするので、
-- 分割表示(VERSUS)などの初期化は子の InitCommand に置く。
local WideLamp = nil
do
	local chunk = loadfile(THEME:GetPathG("","MusicWheelItem/WideLamp.lua"))
	local ok, m = pcall(function() return chunk and chunk() end)
	if ok and type(m) == "table" then WideLamp = m end
end
local LAMP_NAME = { [1] = "Failed", [2] = "Assist", [3] = "Cleared", [4] = "Risky", [5] = "GoodFC", [6] = "GreatFC", [7] = "PFC", [8] = "MFC" }

local function SplitInit(self)
	self:visible(false)
	if #(GAMESTATE:GetHumanPlayers()) == 2 then
		if pn == PLAYER_1 then
			self:cropright(0.5)
		elseif pn == PLAYER_2 then
			self:cropleft(0.5)
		end
	end
end

-- One final update after same-frame song/steps notifications. Fixed-chart
-- cards change through SetCommand; the other player's steps cannot affect them.
-- Records/radar only change for a new chart or an explicit Set refresh.
local function BadgeInputsChanged(self)
    local style=GAMESTATE:GetCurrentStyle()
    local st=style and style:GetStepsType()
    local want=not self.cur_steps and CurDiff(pn) or nil
    if self.badgeInputsKnown and self.badgeSong==self.cur_song and self.badgeFixed==self.cur_steps
        and self.badgeStyle==st and self.badgeWanted==want then return false end
    self.badgeInputsKnown=nil
    self.badgeSong,self.badgeFixed,self.badgeStyle,self.badgeWanted=self.cur_song,self.cur_steps,st,want
    return true
end

local function RequestDiff(self,changedPlayer,explicit)
    if not explicit and (self.cur_steps or (changedPlayer and changedPlayer~=pn)) then return end
    if self.diffUpdateQueued then return end
    self.diffUpdateQueued=true
    self:queuecommand("DiffChange")
end

return Def.ActorFrame{
	SetCommand=function(self,param)
        self.badgeInputsKnown=nil
		self.cur_song = param.Song;
		-- 新レベルソート(ScreenSelectLevel)はカードごとに譜面が決まっているので param.Steps で渡す(2026-10-07)
		self.cur_steps = param.Steps;
		RequestDiff(self,nil,true);
	end;
	DiffChangeCommand=function(self)
        self.diffUpdateQueued=nil
		local body = self:GetChild("Lamp")
		local holder = self:GetChild("LampGhostHolder")
		local ghost = holder and holder.GetChild and holder:GetChild("LampGhost") or nil
		if body == nil then return end
        if not BadgeInputsChanged(self) then return end
		local steps = self.cur_steps or SameDiffSteps(self.cur_song, pn);
		local name = steps and LAMP_NAME[ClearLamp(self.cur_song, steps, pn)] or nil
		if name == nil then
            self.badgeInputsKnown=true
			body:visible(false)
			if ghost then ghost.ghostPulse = false ghost:visible(false) ghost.lamp = nil end
			return
		end
		local path = THEME:GetPathG("MusicWheelItem Song NormalPart/lamp/ClearedMark", name)
		if body.loadedLampPath ~= path then
            body:Load(path)
            body.loadedLampPath = path
        end
        body:stopeffect():diffuse(color("1,1,1,1")):visible(true)
		if WideLamp and WideLamp.ApplyBodyFade then WideLamp.ApplyBodyFade(body, name) end
		if ghost then
			if WideLamp and WideLamp.IsAnimatedLamp(name) then
				if ghost.lamp ~= name then   -- 同じランプなら動きを続ける
					ghost.lamp = name
					ghost:Load(path)
					WideLamp.SetGhost(ghost, name, 1, 1, false, body)
				end
			else
				ghost.lamp = nil
				ghost.ghostPulse = false ghost:visible(false)
			end
		end
        self.badgeInputsKnown=true
	end;
	CurrentStepsP1ChangedMessageCommand=function(s) RequestDiff(s,PLAYER_1) end,
	CurrentStepsP2ChangedMessageCommand=function(s) RequestDiff(s,PLAYER_2) end,
	CurrentSongChangedMessageCommand=function(s) RequestDiff(s) end,
	Def.Sprite{ Name = "Lamp", InitCommand=SplitInit },
	(WideLamp and WideLamp.GhostHolder) and WideLamp.GhostHolder(Def.Sprite{
		Name = "LampGhost",
		InitCommand=function(s) SplitInit(s) s:blend("BlendMode_Add") end,
	}, "LampGhost", pn) or Def.Actor{},
};

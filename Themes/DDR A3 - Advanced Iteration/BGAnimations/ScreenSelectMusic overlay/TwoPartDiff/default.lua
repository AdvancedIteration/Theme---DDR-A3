--This file uses AddChildFromPath since I need to load as many actors as there are steps
--Thus there are no constructors, it will just take the current song and display for as many
--joined players. And do a lot of crazy stuff to handle two actorframes.
local X_SPACING, Y_SPACING = 25,139;
local X_SPACING = 5,134;
local function getXSpacing(pn)
	return pn == PLAYER_1 and X_SPACING*-1 or X_SPACING
end;


-- 六角ランプのゴースト層(2026-09-10 ユーザー要望)。ワイドバーのランプと共通の
-- WideLamp.GhostFrame。**FC 系(点滅あり)のランプにだけ付く**(Cleared / Failed には付かない)。
-- 位置と zoom はランプ本体(xy 29,13 / zoom 1.2)と同じ。親フレームが zoom 0.75 なので、
-- 震えの振れ幅はワイドバー(内側 zoom 1.8)と画面上で同じになるよう 1.8/0.75 = 2.4 倍。
local HEX_GHOST_ENABLE = true
-- 2026-10-01: 本家どおり色を六角の枠の内側に収める。枠の内径は画面で約 25px(パネル画像の実測)、
-- ランプ画像の実体は約 44px(62px 中)なので、本体とゴーストの zoom を 1.2 → 0.72 に(親 0.75 と掛けて 0.54)。
local HEX_LAMP_ZOOM = 1.0   -- 2026-10-01(2 回目): 枠の内側を埋める(0.88 は右下に隙間)。位置は WideLamp.HexLampPos が左上基準で追従
local WideLamp = nil
do
	local chunk = loadfile(THEME:GetPathG("","MusicWheelItem/WideLamp.lua"))
	local ok, m = pcall(function() return chunk and chunk() end)
	if ok and type(m) == "table" then WideLamp = m end
end
-- 位置は穴の中心に合わせる(WideLamp.HexLampPos。パネル画像の穴が難易度ごとに 1px ずれているため)
local function HexPos(diff, lamp)
	if WideLamp and type(WideLamp.HexLampPos) == "function" then
		local ok, x, y = pcall(WideLamp.HexLampPos, ToEnumShortString(diff), lamp, HEX_LAMP_ZOOM)
		if ok and x then return x, y end
	end
	return 29, 13
end
local function HexGhost(i, diff)
	if not HEX_GHOST_ENABLE or WideLamp == nil or type(WideLamp.GhostFrame) ~= "function"
		or WideLamp.GHOST_LAYERS == nil or WideLamp.GHOST_LAYERS[i] == nil then
		return Def.Actor{}
	end
	local gx, gy = HexPos(diff, nil)
	return WideLamp.GhostFrame({ x = gx, y = gy, zoom = HEX_LAMP_ZOOM }, WideLamp.GHOST_LAYERS[i],
		function(f) local pf = f:GetParent() return pf and pf.hexLamp or nil end) .. {
		-- ランプ本体が Set を終えるたびに親から飛んでくる
		HexGhostCommand=function(s) s:playcommand("Refresh") end,
	}
end

--local song = SONGMAN:FindSong("Ace For Aces")
local song = GAMESTATE:GetCurrentSong()
local songSteps = type(DDRStagePlayableSteps)=="function" and DDRStagePlayableSteps(song) or {}
local songStepsByPlayer = {}
local allPlayersHaveSteps = true
for _,pn in ipairs(GAMESTATE:GetEnabledPlayers()) do
    songStepsByPlayer[pn] = type(PickupActive)=="function" and PickupActive()
        and PickupSteps(song,pn) or songSteps
    if #songStepsByPlayer[pn]==0 then allPlayersHaveSteps=false end
    if type(PickupActive)=="function" and PickupActive() then
        Trace("[Pickup] panel player="..tostring(pn).." rows="..#songStepsByPlayer[pn]
            .." limit="..tostring(PickupLimit(pn,PickupFolder(song))))
    end
end
if #songSteps==0 or not allPlayersHaveSteps then
    Trace("[DDRStagePolicy] panel-aborted: empty/ineligible Steps")
    return Def.ActorFrame{
        Name="TwoPartDiff",
        InitCommand=function(s) s:queuecommand("RejectSelection") end,
        RejectSelectionCommand=function()
            for _,pn in ipairs(GAMESTATE:GetHumanPlayers()) do SCREENMAN:set_input_redirected(pn,false) end
            MESSAGEMAN:Broadcast("SongUnchosen")
        end,
    }
end
local numDiffs = #songSteps
--Is defining this even necessary?
local center = math.ceil(numDiffs/2)

--This is the variable for holding the frame after it's compiled
local frame = {
	["PlayerNumber_P1"] = nil,
	["PlayerNumber_P2"] = nil
}
--Take a wild guess.
local selection = {
	["PlayerNumber_P1"] = 1,
	["PlayerNumber_P2"] = 1
}


local diffOrder = {
	Difficulty_Beginner = 1,
	Difficulty_Easy = 2,
	Difficulty_Medium = 3,
	Difficulty_Hard = 4,
	Difficulty_Challenge = 5,
	Difficulty_Edit = 6
}

for pn in ivalues(GAMESTATE:GetEnabledPlayers()) do
    local songSteps=songStepsByPlayer[pn]
	local foundDiff = false
	local prefDiff = GAMESTATE:GetPreferredDifficulty(pn)

	if prefDiff then
		for i, steps in ipairs(songSteps) do
			if steps:GetDifficulty() == prefDiff then
				selection[pn] = i
				GAMESTATE:SetCurrentSteps(pn, steps)
				foundDiff = true
				break
			end
		end
	end

	if not foundDiff and #songSteps > 0 then
		local prefVal = diffOrder[prefDiff] or 2
		local minDiff = 999
		local bestIdx = 1

		for i, steps in ipairs(songSteps) do
			local dVal = diffOrder[steps:GetDifficulty()] or 2
			local diffAbs = math.abs(dVal - prefVal)
			if diffAbs < minDiff then
				minDiff = diffAbs
				bestIdx = i
			end
		end

		selection[pn] = bestIdx
		GAMESTATE:SetCurrentSteps(pn, songSteps[bestIdx])
	end
end


local function adjustScrollerFrame(pn)
	for i=1,#songStepsByPlayer[pn] do
		local is_focus = (i == selection[pn])
		frame[pn]:GetChild(i):stoptweening():decelerate(.2):zoom(is_focus and 1 or 0.7):xy(math.abs(i-selection[pn])*getXSpacing(pn),(i-selection[pn])*Y_SPACING):GetChild("Highlight"):visible(is_focus)
	end;
end;

local outdelay = 1

local function genScrollerFrame(player)
    -- The hidden unjoined side is constructed too; it has no per-player list.
    local songSteps=songStepsByPlayer[player] or songSteps
    local numDiffs=#songSteps
    local center=math.ceil(numDiffs/2)
	local f = Def.ActorFrame{};
	for i,steps in ipairs(songSteps) do
		local diff = steps:GetDifficulty();
		f[i] = Def.ActorFrame{
			InitCommand=cmd(xy,math.abs(i-center)*getXSpacing(player),(i-center)*Y_SPACING);
			["OK"..player.."MessageCommand"]=function(s)
				s:queuecommand("Out")
			end,
			OffCommand=function(s) s:playcommand("OK"..player) end,
			Name=i;
			Def.ActorFrame{
				StartSelectingStepsMessageCommand=function(s) s:diffusealpha(0):sleep(0.5):linear(0.1):diffusealpha(1) end,
				OffCommand=function(s)
					s:sleep(outdelay):linear(0.2):diffusealpha(0)
				end,
				Def.Sprite{
					Texture=Model()..ToEnumShortString(diff);
					InitCommand=cmd(zoom,1;y,-2)
				};
			};
			Def.Sprite{
				StartSelectingStepsMessageCommand=function(s) s:diffusealpha(0):sleep(0.5):linear(0.1):diffusealpha(1) end,
				Texture="line";
				Name="Highlight";
				InitCommand=cmd(y,-2;visible,i==selection[player];diffuseramp;effectcolor1,color("1,1,1,0");effectcolor2,color("1,1,1,1");effectperiod,.5);
			};
			Def.ActorFrame{
				Name="Ok",
				InitCommand=function(s) s:xy(-77,8) end,
				-- OPTIONS_RESCUE : 決定をやり直せるようにするため、
				-- OK / PLEASE WAIT をグループごと出し入れする。
				-- 親の alpha は子に乗算されるので、再決定時に 1 へ戻すこと。
				["OK"..player.."MessageCommand"]=function(s) s:finishtweening():diffusealpha(1) end,
				["ResetOk"..player.."MessageCommand"]=function(s) s:finishtweening():diffusealpha(0) end,
				Def.Sprite{
					Texture="eff",
					InitCommand=function(s) s:diffusealpha(0) end,
					["ResetOk"..player.."MessageCommand"]=function(s) s:stoptweening():diffusealpha(0) end,
					OutCommand=function(s)
						if i == selection[player] then
							s:diffusealpha(1):linear(0.3):zoom(1):diffusealpha(0)
						end
					end,
				};
				Def.Sprite{
					Texture="ok",
					InitCommand=function(s) s:diffusealpha(0):rotationy(-90):zoom(1.3):x(0):y(2) end,
					["ResetOk"..player.."MessageCommand"]=function(s) s:stoptweening():diffusealpha(0):rotationy(-90):zoom(1.3) end,
					OutCommand=function(s)
						if i == selection[player] then
							s:diffusealpha(1):linear(0.1):zoom(0.9):rotationy(0)
						end
					end,
				};

                Def.Sprite{
					Texture="wait",
					InitCommand=function(s) s:diffusealpha(0):rotationy(-90):zoom(1.2):y(48) end,
					["ResetOk"..player.."MessageCommand"]=function(s) s:stoptweening():diffusealpha(0):rotationy(-90):zoom(1.2) end,
					OutCommand=function(s)
						if i == selection[player] then
							s:diffusealpha(1):linear(0.1):zoom(0.8):rotationy(0)
						end
					end,
				};
				Def.Sprite{
					Texture="dot",
					["ResetOk"..player.."MessageCommand"]=function(s) s:stoptweening():diffusealpha(0) end,
					InitCommand=function(s) s:diffusealpha(0):zoom(1):y(56):x(75) end,
					AnimateCommand=function(s) s:sleep(0.2):diffusealpha(0):sleep(0.1):diffusealpha(1):sleep(0.1):queuecommand("Animate") end,
					OutCommand=function(s)
						if i == selection[player] then
							s:sleep(0.2):diffusealpha(1):playcommand("Animate")
						end
					end,
				};
				Def.Sprite{
					Texture="dot",
					["ResetOk"..player.."MessageCommand"]=function(s) s:stoptweening():diffusealpha(0) end,
					InitCommand=function(s) s:diffusealpha(0):zoom(1):y(56):x(85) end,
					AnimateCommand=function(s) s:sleep(0.1):diffusealpha(0):sleep(0.2):diffusealpha(1):sleep(0.1):queuecommand("Animate") end,
					OutCommand=function(s)
						if i == selection[player] then
							s:sleep(0.3):diffusealpha(1):playcommand("Animate")
						
						end
					end,
				};
				Def.Sprite{
					Texture="dot",
					["ResetOk"..player.."MessageCommand"]=function(s) s:stoptweening():diffusealpha(0) end,
					InitCommand=function(s) s:diffusealpha(0):zoom(1):y(56):x(95) end,
					AnimateCommand=function(s) s:diffusealpha(0):sleep(0.3):diffusealpha(1):sleep(0.1):queuecommand("Animate") end,
					OutCommand=function(s)
						if i == selection[player] then
							s:sleep(0.4):diffusealpha(1):playcommand("Animate")
						
						end
					end,
				};
			};
			LoadFont("difficulty numbers")..{
				StartSelectingStepsMessageCommand=function(s) s:diffusealpha(0):sleep(0.5):linear(0.1):diffusealpha(1) end,
				Text=((type(LevelConvertMeter)=="function") and LevelConvertMeter(steps, nil) or steps:GetMeter());
				InitCommand=cmd(xy,62,-17);
				OffCommand=function(s)
					s:sleep(outdelay):linear(0.2):x(40):diffusealpha(0)
				end,
			};
			Def.ActorFrame{
				InitCommand=function(s) s:xy(84.6,-59):zoom(0.75) end,
				StartSelectingStepsMessageCommand=function(s) s:diffusealpha(0):sleep(0.5):linear(0.1):diffusealpha(1) end,
				Def.Sprite{
					InitCommand=function(s) s:queuecommand("Set"):xy(HexPos(diff, nil)):zoom(HEX_LAMP_ZOOM) end,
					SetCommand=function(s)
						local profile;
						local st = GAMESTATE:GetCurrentStyle():GetStepsType()
						local steps = song:GetOneSteps(st,diff)
						if PROFILEMAN:IsPersistentProfile(player) then
							profile = PROFILEMAN:GetProfile(player)
						else
							profile = DDRCompatPersonalScoreProfile(player)
						end
						local scorelist = profile and profile:GetHighScoreList(song,steps)
						local scores = scorelist and scorelist:GetHighScores() or {}
						local topscore;
						local lampName = nil   -- ゴースト層へ伝えるランプ名(FC 系のみ意味がある)
						if scores[1] then
							topscore = scores[1];
							s:stopeffect():diffuse(color("1,1,1,1"))
							assert(topscore);
							-- IMPORTANT: NG(LetGo / MissedHold)もミス扱い(→ docs/score.md)。
							local misses = topscore:GetTapNoteScore("TapNoteScore_Miss")+topscore:GetTapNoteScore("TapNoteScore_CheckpointMiss")
								+topscore:GetHoldNoteScore("HoldNoteScore_LetGo")+topscore:GetHoldNoteScore("HoldNoteScore_MissedHold")
							local boos = topscore:GetTapNoteScore("TapNoteScore_W5")
							local goods = topscore:GetTapNoteScore("TapNoteScore_W4")
							local greats = topscore:GetTapNoteScore("TapNoteScore_W3")
							local perfects = topscore:GetTapNoteScore("TapNoteScore_W2")
							local marvelous = topscore:GetTapNoteScore("TapNoteScore_W1")
							-- 2026-10-01: アシストクリア(CUT / JUMP OFF / FREEZE OFF。紫点滅)。FC でもアシスト、落ちた記録は未達成
							local okA, modsA = pcall(function() return string.lower(topscore:GetModifiers()) end)
							local assistUsed = okA and type(modsA) == "string" and (string.find(modsA, "little", 1, true)
								or string.find(modsA, "nojumps", 1, true) or string.find(modsA, "noholds", 1, true) or string.find(modsA, "dizzyholds", 1, true)) ~= nil
							if assistUsed and ((type(AssistFCPenalty) ~= "function") or AssistFCPenalty(topscore, steps) == 1) and topscore:GetGrade() ~= 'Grade_Failed' then
								s:Load(THEME:GetPathG("_shared/grade hex/Cleared","Assist")) lampName = "Assist"
								s:visible(true)
							elseif (misses+boos) == 0 and scores[1]:GetScore() > 0 and (marvelous+perfects)>0 then
								if (greats+perfects) == 0 then
									s:Load(THEME:GetPathG("_shared/grade hex/Cleared","MarvelousFC")) lampName = "MarvelousFC"
									s:stopeffect():diffuse(color("1,1,1,1"))   -- 2026-10-01: 本体は明滅させない(点滅はゴースト層)
								elseif greats == 0 then
									s:Load(THEME:GetPathG("_shared/grade hex/Cleared","PerfectFC")) lampName = "PerfectFC"
									s:stopeffect():diffuse(color("1,1,1,1"))   -- 2026-10-01: 本体は明滅させない(点滅はゴースト層)
								elseif (misses+boos+goods) == 0 then
									s:Load(THEME:GetPathG("_shared/grade hex/Cleared","GreatFC")) lampName = "GreatFC"
									s:stopeffect():diffuse(color("1,1,1,1"))   -- 2026-10-01: 本体は明滅させない(点滅はゴースト層)
								elseif (misses+boos) == 0 then
									s:Load(THEME:GetPathG("_shared/grade hex/Cleared","GoodFC")) lampName = "GoodFC"
									s:stopeffect():diffuse(color("1,1,1,1"))   -- 2026-10-01: 本体は明滅させない(点滅はゴースト層)
								end
								s:visible(true)
							else
								if topscore:GetGrade() ~= 'Grade_Failed' then
									s:visible(true)
									-- 2026-09-12: LIFE4 / RISKY でのクリアは赤(Risky)、通常クリアは黄(Cleared)。本家準拠
									local okm, mods = pcall(function() return topscore:GetModifiers() end)
									local battery = okm and type(mods) == "string" and string.find(string.lower(mods), "lives", 1, true) ~= nil
									if battery then
										s:Load(THEME:GetPathG("_shared/grade hex/Cleared","Risky")) lampName = "Risky"
									else
										s:Load(THEME:GetPathG("_shared/grade hex/Cleared","Cleared")) lampName = "Cleared"
									end
								else
									s:visible(true)
									s:Load(THEME:GetPathG("_shared/grade hex/Cleared","Failed")) lampName = "Failed"
								end
							end
						else
							s:visible(false)
						end
						if WideLamp and WideLamp.ApplyBodyFade and s:GetVisible() then WideLamp.ApplyBodyFade(s, lampName) end
						-- ゴースト層へ(親の playcommand は子全員に届く。本体は HexGhost を持たないので無視)
						if lampName then s:xy(HexPos(diff, lampName)) end
						local pf = s:GetParent()
						if pf then pf.hexLamp = lampName pf:playcommand("HexGhost") end
					end
				};
				HexGhost(1, diff);
				HexGhost(2, diff);
			};
			Def.Sprite{
				Texture="flash",
				InitCommand=function(s) s:diffusealpha(0):y(-2) end,
				StartSelectingStepsMessageCommand=function(s) s:sleep(0.3):linear(0.05):diffusealpha(1):sleep(0.05):linear(0.1):diffusealpha(0) end,
			};
			Def.ActorFrame{
			InitCommand=function(s) s:visible(false):queuecommand("Set") end,
				SetCommand=function(s)
					local song = GAMESTATE:GetCurrentSong()
					local st = GAMESTATE:GetCurrentStyle():GetStepsType()
					if song then
						local steps = song:GetOneSteps(st,diff)
						if steps then
							if steps:GetRadarValues(player):GetValue('RadarCategory_Mines') >= 1 then
								s:visible(true)
							else
								s:visible(false)
							end
						else
							s:visible(false)
						end
					else
						s:visible(false)
					end
				end,
				Def.Sprite{ Texture=THEME:GetPathB("ScreenSelectMusic","overlay/ShockArrows/base"),
					InitCommand=function(s) s:xy(103,55):zoom(0.867) end,
				};
				Def.Sprite{ Texture=THEME:GetPathB("ScreenSelectMusic","overlay/ShockArrows/title"),
					InitCommand=function(s) s:xy(99,55):zoom(0.507) end,
				};
				Def.Sprite{ Texture=THEME:GetPathB("ScreenSelectMusic","overlay/ShockArrows/shock"),
					InitCommand=function(s) s:xy(143,46):zoom(0.767) end,
				};
				Def.Sprite{ Texture=THEME:GetPathB("ScreenSelectMusic","overlay/ShockArrows/eff"),
					InitCommand=function(s) s:xy(143,46):zoom(0.767):diffuseshift()
						s:effectcolor1(color("1,1,1,1")):effectcolor2(color("1,1,1,0.8"))
						s:effectperiod(0.15) 
					end,
				};
				
			};
		};
	end;
	return f;
end;

local keyset={0,0}

-- ============================================================
-- START_LOCK : 難易度パネルの決定をテーマが握る(2026-09-17。段階 1 = 実験の回)
--
-- 目的: 本家どおり「決定キーの短押しで曲へ / 長押しでオプションのポップアップ」。
-- エンジンの 2 回目の Start は止められない(コールバックの戻り値では消費できない)ので、
-- 難易度パネルが付いている間は SCREENMAN:set_input_redirected(pn, true) で
-- **エンジンに Start を渡さない**。決定はテーマが StartTransitioningScreen で行う。
--   Start FirstPress  → keyset=1(OK 表示)+ 押した時刻
--   Release(短押し)  → 参加者全員が keyset=1 なら曲へ(VERSUS は相手を待つ)
--   Repeat(長押し)   → オプションのポップアップ(既存の isHold 経路。ポップアップ中はリダイレクト解除)
--   Back              → keyset=1 なら取り消し / 0 ならリダイレクトを解いてエンジンに任せる(もう 1 回押す)
-- IMPORTANT: 遷移の直前に必ずリダイレクトを解く(解かないと次の画面が操作不能)。
-- IMPORTANT: 未検証の要点は「Lua からの遷移でプレイが正しく始まるか」。ログ [TwoPartLock]。
-- 切り分け: START_LOCK_ENABLE = false で従来どおり(エンジンが 2 回目の Start で確定)。
-- ============================================================
local START_LOCK_ENABLE = true
local START_LOCK_TRACE  = true
local lockOn = {}   -- [pn] = リダイレクト中か

local function LockTrace(msg)
	if START_LOCK_TRACE then Trace("[TwoPartLock] " .. msg) end
end
local function SetLock(pn, on)
	if not START_LOCK_ENABLE then return end
	if lockOn[pn] == on then return end
	local ok, err = pcall(function() SCREENMAN:set_input_redirected(pn, on) end)
	lockOn[pn] = on and ok or false
	LockTrace(string.format("redirect %s pn=%s ok=%s %s", on and "ON" or "OFF", tostring(pn), tostring(ok), tostring(err or "")))
end
local function SetLockAll(on)
	for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do SetLock(pn, on) end
end
local function AllChosen()
	for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do
		if keyset[pn] ~= 1 then return false end
	end
	return true
end
-- 新レベルソート(ScreenSelectLevel。自前ホイール)でも同じパネルを使う(2026-10-07)。
-- そちらはエンジンの選曲画面ではないので、画面名の判定はこの表で行う。
local PANEL_SCREENS = { ScreenSelectMusic = true, ScreenSelectLevel = true }
local function OnPanelScreen(top)
	return top ~= nil and PANEL_SCREENS[top:GetName()] == true
end
local function IsLevelScreen()
	local top = SCREENMAN:GetTopScreen()
	return top ~= nil and top:GetName() == "ScreenSelectLevel"
end
local confirmed = false
local audioPollActor, pendingAudio
local function RejectConfirmedSong()
    confirmed = false
    SetLockAll(false)
    MESSAGEMAN:Broadcast("SongUnchosen")
end

local function FinishConfirmedSong(top, song)
    DDRStagePrepare(song)
	SetLockAll(false)
	LockTrace(string.format("confirm -> next=%s song=%s", tostring(top:GetNextScreenName()),
		tostring(song and song:GetDisplayMainTitle())))
	if song then pcall(function() GAMESTATE:SetPreferredSong(song) end) end
	-- 決定音は押下時に鳴らし済み(ここで鳴らすと二重になる)
	MESSAGEMAN:Broadcast("SongChosen")
	top:StartTransitioningScreen("SM_GoToNextScreen")
end

local function ConfirmSong()
    if confirmed then return end
    local top = SCREENMAN:GetTopScreen()
    if not OnPanelScreen(top) then
        LockTrace("confirm skipped: top=" .. tostring(top and top:GetName()))
        return
    end
    confirmed = true
	local song = GAMESTATE:GetCurrentSong()
    local valid, available = false, {}
    if type(DDRStageValidateSelection)=="function" then valid,available=DDRStageValidateSelection(song,"confirm") end
    for _,pn in ipairs(GAMESTATE:GetHumanPlayers()) do
        local current, found=GAMESTATE:GetCurrentSteps(pn),false
        for _,steps in ipairs(available) do if steps==current then found=true; break end end
        if not found then valid=false end
    end
    if not valid or type(DDRStagePrepare)~="function" then
        RejectConfirmedSong()
        return
    end
    local ok, result = pcall(DDRRandomAudioPrepare, song, top)
    if not ok then Trace("[RandomAudio] preparation error: " .. tostring(result)) end
    if not ok or not result then
        RejectConfirmedSong()
    elseif result == true then
        FinishConfirmedSong(top, song)
    else
        pendingAudio = {top = top, song = song, job = result}
        audioPollActor:playcommand("CheckRandomAudio")
    end
end

-- OPTIONS_RESCUE : オプションをポップアップで開いている間の状態
local optionsOpen = false
local optionsPn = nil
local OPTIONS_POLL_SECONDS = 0.1
local start_hold_time = {}
local going_to_options = {}
local START_HOLD_TIME = 0.5
-- WHEEL_HOLD : ホイール(曲)で Start を押しっぱなしにしたらオプションを開く(2026-10-07 ユーザー指定)。
-- その曲で決定扱い(= このパネルが出る)→ オプション → 閉じたら難易度パネル。
-- このファイルは曲を決めた瞬間(StartSelectingSteps)に読み込まれるので、読み込み時刻を押した時刻とみなす。
-- パネルに来てから FirstPress / Release を見ていない人の Repeat = ホイールから押し続けている。
-- IMPORTANT: Repeat では決定しない(以前は押しっぱなしの Repeat が OK を出して、離しても進まなかった)。
local WHEEL_HOLD_OPTIONS = true
local panelLoadedAt = GetTimeSinceStart()
local seenStart = {}   -- [pn] = パネルに来てから Start の FirstPress / Release を受けたか

local function GetOptionsScreenName()
	local pm = GAMESTATE:GetPlayMode()
	local restricted = { "PlayMode_Oni", "PlayMode_Rave", "PlayMode_Nonstop" }
	for i=1,#restricted do
		if restricted[i] == pm then
			return "ScreenPlayerOptionsRestricted"
		end
	end
	return "ScreenPlayerOptions"
end
local last_foot_time = {}
local DOUBLE_TAP_TIME = 0.8

-- SongChosen 後は選曲側の入力処理が外れる。難易度選択中のパネル切替とターゲット変更はここで受ける。
local PANE_SHORTCUT_ENABLE = true
local PANE_CODE = { PaneDetail = "OpenPanes1", PaneScores = "OpenPanes3", PaneNoPane = "ClosePanes" }
local paneShortcuts = nil
local panePressed = {}
local panelInputScreen
local function PanelShortcutsAvailable()
    local top = SCREENMAN:GetTopScreen()
    return PANE_SHORTCUT_ENABLE and panelInputScreen ~= nil and panelInputScreen == top
        and not SELECTION_LAYOUT_BUSY and not confirmed and not optionsOpen and not top:IsTransitioning()
end

local function ShortcutPanelDifficulty(action,pn)
    if action~="DifficultyEasier" and action~="DifficultyHarder" then return false end
    if not pn or not GAMESTATE:IsHumanPlayer(pn) or keyset[pn]==1 or confirmed or optionsOpen then return true end
    local index=math.max(1,math.min(#songStepsByPlayer[pn],selection[pn]+(action=="DifficultyEasier" and -1 or 1)))
    if index~=selection[pn] then
        selection[pn]=index
        GAMESTATE:SetCurrentSteps(pn,songStepsByPlayer[pn][index]);GAMESTATE:SetPreferredDifficulty(pn,songStepsByPlayer[pn][index]:GetDifficulty())
        SOUND:PlayOnce(THEME:GetPathS("","ScreenSelectMusic difficulty harder"))
        adjustScrollerFrame(pn);MESSAGEMAN:Broadcast((action=="DifficultyEasier" and "TwoDiffLeft" or "TwoDiffRight")..pn)
    end
    return true
end

local function PaneShortcut(event)
    if not PanelShortcutsAvailable() or type(ShortcutFind) ~= "function" then return false end
    if paneShortcuts == nil then
        paneShortcuts = (type(ShortcutTables) == "function") and ShortcutTables() or {}
    end
    local held = event.PlayerNumber and (panePressed[event.PlayerNumber] or {}) or {}
    if event.PlayerNumber then panePressed[event.PlayerNumber] = held end
    if type(ShortcutUpdatePressed) == "function" then ShortcutUpdatePressed(held, event)
    elseif event.GameButton and event.GameButton ~= "" then held[event.GameButton] = event.type ~= "InputEventType_Release" and true or nil end
    if event.type == "InputEventType_Release" then return false end
    if event.type ~= "InputEventType_FirstPress" then return false end
    local ok, action, spn = pcall(ShortcutFind, paneShortcuts, event, held, false)
    if not ok then return false end
    if ShortcutPanelDifficulty(action,spn) then return true end
    if action == "TargetUp" or action == "TargetDown" then
        if not ShortcutScoresPaneOpen(spn) then return false end
        MESSAGEMAN:Broadcast("SelectionTargetMove", { PlayerNumber = spn, Direction = action == "TargetUp" and 1 or -1 })
        return true
    end
    local code = PANE_CODE[action]
    if not code then return false end
    MESSAGEMAN:Broadcast("Code", { Name = code, PlayerNumber = spn or event.PlayerNumber })
    return true
end

local function DiffInputHandler(event)
    if PaneShortcut(event) then return true end
    local pn = event.PlayerNumber
    if not pn then return end
    
    local button = event.GameButton
    if not button or button == "" then button = event.button end
    local top = SCREENMAN:GetTopScreen()
    if not OnPanelScreen(top) or optionsOpen or confirmed then return end
    if event.type == "InputEventType_Release" then
        -- START_LOCK : 短押しの Release で決定(長押しでオプションを開いた回は除く)
        if button == "Start" and START_LOCK_ENABLE and lockOn[pn] and start_hold_time[pn]
            and keyset[pn] == 1 and not optionsOpen then
            local held = GetTimeSinceStart() - start_hold_time[pn]
            start_hold_time[pn] = nil
            LockTrace(string.format("release pn=%s held=%.2f allChosen=%s", tostring(pn), held, tostring(AllChosen())))
            if held < START_HOLD_TIME then
                if AllChosen() then ConfirmSong() end
            else
                -- Some devices emit no Repeat. A long release must still open options.
                optionsOpen, optionsPn = true, pn
                MESSAGEMAN:Broadcast("TwoPartOpenOptions")
            end
            return true
        end
        -- OPTIONS_RESCUE : 長押し計測をリセットする
        if button == "Start" then start_hold_time[pn] = nil seenStart[pn] = true end
        return
    end

    -- START_LOCK : Back(リダイレクト中はテーマに届く)
    if button == "Back" and START_LOCK_ENABLE and lockOn[pn] and event.type == "InputEventType_FirstPress" then
        if keyset[pn] == 1 then
            keyset[pn] = 0
            start_hold_time[pn] = nil
            MESSAGEMAN:Broadcast("ResetOk"..pn)
            LockTrace("back: cancel decision pn=" .. tostring(pn))
        elseif IsLevelScreen() then
            -- 新レベルソート: エンジンのホイールではないので、こちらから戻す合図を出す
            SetLockAll(false)
            LockTrace("back: level screen -> SongUnchosen pn=" .. tostring(pn))
            MESSAGEMAN:Broadcast("SongUnchosen")
        else
            -- 難易度パネルからホイールへ戻るのはエンジンの仕事。リダイレクトを解いて任せる
            -- 全員分を解く(2026-10-02。1 人だけ解くと相手の握りが残ったまま画面を出て、以後その人が操作不能になった)
            SetLockAll(false)
            LockTrace("back: unlock pn=" .. tostring(pn) .. " (press Back again)")
        end
        return true
    end

    -- OPTIONS_RESCUE : / キー(Select)でもオプションを開く(2026-09-18)。
    -- IMPORTANT: 難易度パネルが出ると選曲画面の InputHandler は SongChosen で外れるので、
    --   / を受けられるのはここだけ。START_LOCK でエンジンにも渡らなくなったため、ここで拾わないと無反応になる
    --   (2026-09-18 に [SelectProbe] で確定。ホイール上では届き、パネル上では 1 件も届かなかった)。
    if button == "Select" and event.type == "InputEventType_FirstPress" and GAMESTATE:IsPlayerEnabled(pn) then
        if not optionsOpen then
            optionsOpen = true
            optionsPn = pn
            start_hold_time[pn] = nil
            Trace(string.format("[TwoPartDiff] open options popup: %s (select)", tostring(pn)))
            MESSAGEMAN:Broadcast("TwoPartOpenOptions")
        end
        return true
    end

	if not last_foot_time[pn] then
        last_foot_time[pn] = { Up = 0, Down = 0 }
    end

    local now = GetTimeSinceStart()
    local is_easier = false
    local is_harder = false
    if (button == "Start") and GAMESTATE:IsPlayerEnabled(pn) then
        -- OPTIONS_RESCUE : 既に決定済みの状態でもう一度 Start が来たら、
        -- 画面遷移ではなくオプションをポップアップで開く。
        -- 誤って決定してしまった場合に難易度を選び直すための救済。
        -- 決定後のロックは keyset(Lua 側の状態)なので、閉じたときに戻せば
        -- そのまま選び直せる。実際に遊ぶ譜面は SetCurrentSteps の最終値に従う。
        if event.type == "InputEventType_FirstPress" then
            start_hold_time[pn] = now
            seenStart[pn] = true
            LockTrace("press pn=" .. tostring(pn) .. " chosen=" .. tostring(keyset[pn] == 1))
        elseif keyset[pn] ~= 1 then
            -- WHEEL_HOLD : 未決定のまま来た Repeat。ホイールから押し続けていればオプションを開く
            if WHEEL_HOLD_OPTIONS and not seenStart[pn] and not optionsOpen
                and now - panelLoadedAt >= START_HOLD_TIME then
                seenStart[pn] = true
                optionsOpen = true
                optionsPn = pn
                start_hold_time[pn] = nil
                Trace(string.format("[TwoPartDiff] open options popup: %s (wheel hold)", tostring(pn)))
                MESSAGEMAN:Broadcast("TwoPartOpenOptions")
            end
            return true
        end

        if keyset[pn] == 1 then
            -- 再押下(2 タップ)と長押しのどちらでも開けるようにする。
            -- 長押しは最初の決定と地続きなので、押しっぱなしのまま
            -- START_HOLD_TIME 秒経つと Repeat がここに来て開く。
            local isRepress = (event.type == "InputEventType_FirstPress")
            local isHold = start_hold_time[pn]
                and (now - start_hold_time[pn] >= START_HOLD_TIME)

            if (isRepress or isHold) and not optionsOpen then
                optionsOpen = true
                optionsPn = pn
                Trace(string.format("[TwoPartDiff] open options popup: %s (%s)",
                    tostring(pn), isRepress and "repress" or "hold"))
                MESSAGEMAN:Broadcast("TwoPartOpenOptions")
            end
            return true
        end

        keyset[pn] = 1
        -- 決定音は最初の押下で鳴らす(2026-09-17 ユーザー指定。従来はエンジンが確定時に鳴らしていた)
        if START_LOCK_ENABLE and lockOn[pn] then SOUND:PlayOnce(THEME:GetPathS("Common", "start")) end
        MESSAGEMAN:Broadcast("OK"..pn)
        return true
    end

if (button == "MenuUp" or button == "MenuLeft") then
	is_easier = true
elseif (button == "Up" or button == "Left") and event.type == "InputEventType_FirstPress" then
	if now - last_foot_time[pn].Up <= DOUBLE_TAP_TIME then
		is_easier = true
		last_foot_time[pn].Up = 0
	else
		last_foot_time[pn].Up = now
	end
end

if (button == "MenuDown" or button == "MenuRight") then
	is_harder = true
elseif (button == "Down" or button == "Right") and event.type == "InputEventType_FirstPress" then
	if now - last_foot_time[pn].Down <= DOUBLE_TAP_TIME then
		is_harder = true
		last_foot_time[pn].Down = 0
	else
		last_foot_time[pn].Down = now
	end
end

    if is_easier and selection[pn] > 1 and GAMESTATE:IsPlayerEnabled(pn) and keyset[pn] ~= 1 then
        SOUND:PlayOnce(THEME:GetPathS("","ScreenSelectMusic difficulty harder"));
        selection[pn] = selection[pn] - 1
        GAMESTATE:SetCurrentSteps(pn,songStepsByPlayer[pn][selection[pn]])
        GAMESTATE:SetPreferredDifficulty(pn,songStepsByPlayer[pn][selection[pn]]:GetDifficulty())
        adjustScrollerFrame(pn)
        MESSAGEMAN:Broadcast("TwoDiffLeft"..pn)
        return false;
        
    elseif is_harder and selection[pn] < #songStepsByPlayer[pn] and GAMESTATE:IsPlayerEnabled(pn) and keyset[pn] ~= 1 then
        SOUND:PlayOnce(THEME:GetPathS("","ScreenSelectMusic difficulty harder"));
        selection[pn] = selection[pn] + 1
        GAMESTATE:SetCurrentSteps(pn,songStepsByPlayer[pn][selection[pn]])
        GAMESTATE:SetPreferredDifficulty(pn,songStepsByPlayer[pn][selection[pn]]:GetDifficulty())
        MESSAGEMAN:Broadcast("TwoDiffRight"..pn)
        adjustScrollerFrame(pn)
        return true;
    end
end;

local t = Def.ActorFrame{
    SelectionOptionsClosingMessageCommand=function(s)
        if not optionsOpen or s.optionsVisualReturned then return end
        s.optionsVisualReturned=true
        SelectionOptionsPanelReturn(s)
        -- PanelReturn stops this actor's tween queue, including WatchOptions.
        -- Resume polling after the visual tween so optionsOpen/input locks clear.
        s:queuecommand("WatchOptions")
        Trace(string.format("[SelectionOptionsVisual] song-diff-return t=%.3f", GetTimeSinceStart()))
    end,
    Def.Actor{
        InitCommand = function(s) audioPollActor = s end,
        CheckRandomAudioCommand = function(s)
            local pending = pendingAudio
            if not pending then return end
            if SCREENMAN:GetTopScreen() ~= pending.top or GAMESTATE:GetCurrentSong() ~= pending.song
                or pending.top:IsTransitioning() then
                pendingAudio = nil
                return
            end
            local ok, result = pcall(DDRRandomAudioPoll, pending.job)
            if ok and result == nil then
                s:sleep(0.05):queuecommand("CheckRandomAudio")
                return
            end
            pendingAudio = nil
            if not ok then Trace("[RandomAudio] reply error: " .. tostring(result)) end
            if ok and result then FinishConfirmedSong(pending.top, pending.song)
            else RejectConfirmedSong() end
        end,
    },
	InitCommand=function(s)
		-- Lock immediately; attach next update so the opening press is not reused.
        confirmed, lockOn, keyset, pendingAudio = false, {}, {0,0}, nil
        SetLockAll(true)
        s:queuecommand("Add")
	end,
	AddCommand=function(s)
		paneShortcuts = nil
		panePressed = {}
		local top = SCREENMAN:GetTopScreen()
		if not OnPanelScreen(top) then return end
		panelInputScreen = top
		top:AddInputCallback(DiffInputHandler)
		-- START_LOCK : パネルが付いている間はテーマが決定を握る
		LockTrace("input-ready")
	end,

	B2LKeypadActionMessageCommand=function(s, params)
		if not PanelShortcutsAvailable() or not params then return end
		local pn = params.Side == "P1" and PLAYER_1 or params.Side == "P2" and PLAYER_2 or nil
		if not pn or not GAMESTATE:IsHumanPlayer(pn) then return end
		local action = B2LKeypadTestAction(params.Key, pn)
        if ShortcutPanelDifficulty(action,pn) then return end
		local code = PANE_CODE[action]
		if code then MESSAGEMAN:Broadcast("Code", { Name = code, PlayerNumber = pn }) end
	end,

	-- OPTIONS_RESCUE : オプションを画面遷移ではなく上に積む。
	-- 選曲画面がアンロードされないので背景が残り、閉じたら選び直せる。
	-- 作法は段位選択画面(ScreenSelectDan overlay.lua)と同じ。
	TwoPartOpenOptionsMessageCommand=function(s)
        s.optionsVisualReturned=false
        SelectionOptionsBlink(s)
        Trace(string.format("[SelectionOptionsVisual] song-diff-hide t=%.3f", GetTimeSinceStart()))
		panePressed = {}
		SetLockAll(false)   -- START_LOCK : 積む画面に入力を渡す
		-- ポップアップを出す瞬間に OK を消す(2026-09-17 ユーザー指定)
		-- 本家どおり全員の決定を取り消す(2026-10-02。OK だけ消して決定が残り、難易度が動かなくなっていた)
		for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do
			keyset[pn] = 0
			start_hold_time[pn] = nil
			MESSAGEMAN:Broadcast("ResetOk"..pn)
		end
		-- MENU_TIMER : 残り 10 秒以内なら 1 訪問 1 回だけ +10(→ Scripts/05 MenuTimer.lua)。積む前に呼ぶ
		if type(MenuTimerOptionsBonus) == "function" then MenuTimerOptionsBonus("SelectMusic diff") end
		SCREENMAN:AddNewScreenToTop(GetOptionsScreenName())
		s:sleep(OPTIONS_POLL_SECONDS):queuecommand("WatchOptions")
	end,

	-- 積んだ画面が閉じたかの監視。
	-- ScreenChangedMessageCommand は積み下ろしでは飛ばないことを実機ログで
	-- 確認済みのため、トップ画面が自分に戻るのを見る。
	WatchOptionsCommand=function(s)
		if not optionsOpen then return end

		local top = SCREENMAN:GetTopScreen()
		local name = top and top:GetName() or "?"
		if not PANEL_SCREENS[name] then
			s:sleep(OPTIONS_POLL_SECONDS):queuecommand("WatchOptions")
			return
		end

		-- 決定を取り消して難易度選択に戻す。
		local pn = optionsPn
		if not s.optionsVisualReturned then SelectionOptionsPanelReturn(s) end
        optionsOpen = false
		optionsPn = nil
		if pn then
			keyset[pn] = 0
			start_hold_time[pn] = nil
			MESSAGEMAN:Broadcast("ResetOk"..pn)
			Trace("[TwoPartDiff] options closed -> unlocked " .. tostring(pn))
		end
		SetLockAll(true)   -- START_LOCK : 難易度パネルに戻ったので握り直す
	end,
	-- 新レベルソートの時間切れ(画面の見張りが送る)。選曲画面でエンジンがしていることと同じく全員ぶん確定
	TwoPartTimeUpMessageCommand=function(s)
		if confirmed or optionsOpen then return end
		local any = false
		for _, pn in ipairs(GAMESTATE:GetHumanPlayers()) do
			if keyset[pn] ~= 1 then
				keyset[pn] = 1
				MESSAGEMAN:Broadcast("OK"..pn)
				any = true
			end
		end
		if any then SOUND:PlayOnce(THEME:GetPathS("Common", "start")) end
		LockTrace("time up -> confirm")
		ConfirmSong()
	end,
	SongUnchosenMessageCommand=function(s)
        pendingAudio = nil
		SetLockAll(false)
		if panelInputScreen then panelInputScreen:RemoveInputCallback(DiffInputHandler) end
		panelInputScreen = nil
		s:sleep(0.1):linear(0.2):diffusealpha(0) 
	end,
	OffCommand=function(s)
        pendingAudio = nil
		SetLockAll(false)
		if panelInputScreen then panelInputScreen:RemoveInputCallback(DiffInputHandler) end
		panelInputScreen = nil
		s:sleep(outdelay):diffusealpha(1):sleep(0.05):diffusealpha(0):sleep(0.05):diffusealpha(0.5):sleep(0.05):diffusealpha(0):sleep(0.05):diffusealpha(0.25):sleep(0.05):linear(0.05):diffusealpha(0)
	end,
	genScrollerFrame(PLAYER_1)..{
		Condition=GAMESTATE:IsSideJoined(PLAYER_1);
		InitCommand=function(self)
			frame[PLAYER_1] = self;
			adjustScrollerFrame(PLAYER_1)
			self:xy(SCREEN_LEFT+302,SCREEN_CENTER_Y-10);
			self:zoom(0.667);
		end;
	};
	genScrollerFrame(PLAYER_2)..{
		Condition=GAMESTATE:IsSideJoined(PLAYER_2);
		InitCommand=function(self)
			frame[PLAYER_2] = self;
			adjustScrollerFrame(PLAYER_2)
			self:xy(SCREEN_RIGHT-302,SCREEN_CENTER_Y-10)
			self:zoom(0.667);
		end;
	};
	SOUND:PlayAnnouncer("select level")
}
return t;

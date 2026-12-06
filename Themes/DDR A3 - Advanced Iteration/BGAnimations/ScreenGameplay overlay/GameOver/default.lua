-- GAME OVER(青い斜めの画像)。→ docs/fail-behavior.md 段階 4
-- 出す条件(2026-09-26 ユーザー確定): 2 人プレイで、LIFE4 / RISKY / フレアの人が落ちたとき。
--   NORMAL は出さない(落ちても矢印が流れ続ける)。EVENT MODE / コースは出さない(判断 C)。Extra は 2026-09-27 から出す。
-- IMPORTANT: `GAMESTATE:PlayerIsUsingModifier(pn, 'battery')` は OutFox では false を返す(2026-09-26 実機ログで確定)。
--   バッテリー系の判定は `LifeSetting() == 'LifeType_Battery'`。フレアは内部では bar なので IsFlarePlayer で見る。
-- 一度出したら出したまま(落ちた後にゲージの値が動いても消さない)。
local t = Def.ActorFrame{};
local Center1Player = Center1Player();
local NumPlayers = GAMESTATE:GetNumPlayersEnabled();
local NumSides = GAMESTATE:GetNumSidesJoined();
local st = GAMESTATE:GetCurrentStyle():GetStepsType();

local function GetPositionOniGamerOverX(pn)
	if st == "StepsType_Dance_Double" or st == "StepsType_Dance_Solo" or Center1Player then return SCREEN_WIDTH/2;
	else
	local strPlayer = (NumPlayers == 1) and "OnePlayer" or "TwoPlayers";
	local strSide = (NumSides == 1) and "OneSide" or "TwoSides";
	return THEME:GetMetric("ScreenGameplay","Player".. ToEnumShortString(pn) .. strPlayer .. strSide .."X");
end;
end;

-- 2026-09-27: Extra / Encore Extra でも出す(ユーザー指定。旧「Extra は出さない」は撤回)。
--   GAME_OVER_IN_EXTRA = false で従来。EVENT MODE / コースは従来どおり出さない。
local GAME_OVER_IN_EXTRA = true
local function IsTargetMode()
	if GAMESTATE:IsEventMode() or GAMESTATE:IsCourseMode() then return false end
	if (ManualExtraStageLevel or 0) >= 1 and not GAME_OVER_IN_EXTRA then return false end
	return true
end

-- 2026-09-27: 落ちて譜面が消えた人(decorations/FailHide が Player を隠したとき)にも出す。
--   = Extra / Encore Extra の NORMAL ゲージ、コース、EVENT MODE の LIFE4 / RISKY / フレア。
--   2026-09-27(2 回目): EVENT MODE の NORMAL は譜面を流し続けるので隠されない = GAME OVER も出ない(FailHide 側の変更)。
--   コースは確認のため一旦出す(GAME_OVER_ON_HIDE_COURSE = true。2 曲目以降に譜面が再表示されるかはログ [FailHide] コース 曲替わり で見る)。
local GAME_OVER_ON_HIDE        = true
local GAME_OVER_ON_HIDE_COURSE = true
local function WantsGameOverOnHide()
	if not GAME_OVER_ON_HIDE or NumSides ~= 2 then return false end
	if Var "LoadingScreen" == "ScreenDemonstration" then return false end
	if GAMESTATE:IsCourseMode() and not GAME_OVER_ON_HIDE_COURSE then return false end
	return true
end

-- コースの曲間(ドアが閉じてから開くまで)は GAME OVER を隠す(2026-09-27 実機: ドアの上に出っぱなしだった)。
-- NextCourseSong で消し、CourseDoorOpen の GAMEOVER_COURSE_REAPPEAR 秒後に戻す。
-- 描く層は decorations の draworder 98(READY / HERE WE GO の message.lua = 99 より下)。2026-09-27 ユーザー指定。
local GAMEOVER_COURSE_HIDE_SEC = 0.2
local GAMEOVER_COURSE_REAPPEAR = 0.6

local function WantsGameOver(pn)
	if NumSides ~= 2 or not IsTargetMode() then return false end
	local life = nil
	pcall(function()
		life = GAMESTATE:GetPlayerState(pn):GetPlayerOptions("ModsLevel_Current"):LifeSetting()
	end)
	if life == "LifeType_Battery" then return true end
	if type(IsFlarePlayer) == "function" and IsFlarePlayer(pn) then return true end
	return false
end

local function GameOverActor(pn, file)
	local shown = false
	return LoadActor(file)..{
		InitCommand=function(s) s:player(pn):visible(false):zoom(0.667):y(_screen.cy):bob():effectperiod(0.533):effectmagnitude(0,5,0):rotationz(-5)
			shown = false end,
		HealthStateChangedMessageCommand=function(self, param)
			if shown or param.PlayerNumber ~= pn then return end
			-- エンジンの通常ゲージが先に 0 になっても、個別 FLARE に残量がある間は表示しない。
			local fixed = type(PERSONAL_FLARE_STATE) == "table" and PERSONAL_FLARE_STATE[pn]
			if fixed and fixed.value > 0 then return end
			local floating = type(FLOATING_STATE) == "table" and FLOATING_STATE[pn]
			if floating and not floating.failed then return end
			if param.HealthState == "HealthState_Dead" and WantsGameOver(pn) then
				shown = true
				self:x(GetPositionOniGamerOverX(pn));
				self:sleep(0.5);
				self:visible(true);
				Trace("[GameOver] " .. ToEnumShortString(pn) .. " に GAME OVER を出しました")
			end
		end;
		NextCourseSongMessageCommand=function(self)
			if not shown then return end
			self:stoptweening():linear(GAMEOVER_COURSE_HIDE_SEC):diffusealpha(0)
		end;
		CourseDoorOpenMessageCommand=function(self)
			if not shown then return end
			self:stoptweening():sleep(GAMEOVER_COURSE_REAPPEAR):diffusealpha(1)
		end;
		FailHideHiddenMessageCommand=function(self, param)
			if shown or not param or param.Player ~= pn or not WantsGameOverOnHide() then return end
			shown = true
			self:x(GetPositionOniGamerOverX(pn));
			self:sleep(0.5);
			self:visible(true);
			Trace("[GameOver] " .. ToEnumShortString(pn) .. " に GAME OVER を出しました(譜面が消えた)")
		end;
	};
end

t[#t+1] = GameOverActor(PLAYER_1, "P1")
t[#t+1] = GameOverActor(PLAYER_2, "P2")

return t;

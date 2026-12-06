local pn = ...
assert(pn)

local Center1Player = Center1Player()
local NumPlayers = GAMESTATE:GetNumPlayersEnabled()
local NumSides = GAMESTATE:GetNumSidesJoined()
local pss = STATSMAN:GetCurStageStats():GetPlayerStageStats(pn)
local st = GAMESTATE:GetCurrentStyle():GetStepsType()

local function GetPosition(pn)
	if st == "StepsType_Dance_Double" or st == "StepsType_Dance_Solo" or Center1Player then return SCREEN_WIDTH/2;
	else
		local strPlayer = (NumPlayers == 1) and "OnePlayer" or "TwoPlayers"
		local strSide = (NumSides == 1) and "OneSide" or "TwoSides"
		return THEME:GetMetric("ScreenGameplay","Player"..ToEnumShortString(pn)..strPlayer..strSide.."X")
	end
end

local function GetPosition2(pn)
	if st == "StepsType_Dance_Double" or st == "StepsType_Dance_Solo" then return SCREEN_WIDTH/10;
	elseif Center1Player then
		return SCREEN_WIDTH/2
	else
		local strPlayer = (NumPlayers == 1) and "OnePlayer" or "TwoPlayers"
		local strSide = (NumSides == 1) and "OneSide" or "TwoSides"
		return THEME:GetMetric("ScreenGameplay","Player"..ToEnumShortString(pn)..strPlayer..strSide.."X")
	end
end

local function GradationWidth()
	if st == "StepsType_Dance_Double" then return (2);
	elseif st == "StepsType_Dance_Solo" then return (1.5);
	else return (1);
	end
end

local function DownGradationWidth()
	if st == "StepsType_Dance_Double" then return (SCREEN_WIDTH);
	elseif st == "StepsType_Dance_Solo" then return (384);
	else return (256);
	end
end

local function TextZoom()
	if st == "StepsType_Dance_Double" then return (1.61);
	elseif st == "StepsType_Dance_Solo" then return (1.3);
	else return (1);
	end
end

-- DDR SELECTION の版ごとのフルコンボ文字(2026-09-23)。リング・星・帯などの演出は A3 のまま、文字の画像だけ差し替える。
-- 素材の置き場: 同じフォルダの DDRSelection/<skin>/FCM.png / FCP.png / FCGr.png / FCGo.png
--   (作り直しは Tools_selectionfc.py。→ docs/ddr-selection.md 末尾「FAST/SLOW とフルコンボ文字」)
-- inkW  = その版の FCM(MARVELOUS)の文字の幅(px)。A3 の FCM の文字幅 FC_REF_INK_W と同じ幅に見える倍率を作る
-- scale = 実機で追い込む倍率(1 = A3 の MARVELOUS と同じ幅) / rot = 追加の傾き(度。素材に焼き込んだ傾きとは別)
-- FC_SELECTION_SCALE = 全版まとめての倍率。キャプチャでは文字がリングより大きくはみ出していたので A3 の 1.3 倍から始める
local FC_REF_INK_W = 542
local FC_SELECTION_SCALE = 1.3
local FC_TEXT_SKIN = {
	["1st"]      = { inkW = 961,  scale = 1.0, rot = 0 },
	Extreme      = { inkW = 960,  scale = 1.0, rot = 0 },
	SuperNOVA2   = { inkW = 959,  scale = 1.0, rot = 0 },
	X2           = { inkW = 618,  scale = 1.0, rot = -5 },   -- 原典(Inori 版)の rotationz(-5)。素材自体にも傾きがある
	["2014"]     = { inkW = 949,  scale = 1.0, rot = 0 },   -- 傾きは素材に焼き込み済み(画像ごとに高さが違う)
}
local FC_TEXT = nil   -- { dir, zoom, rot }。nil なら A3 の文字
do
	local skin = (type(DDRSelectionSkin) == "function") and DDRSelectionSkin() or nil
	local def = skin and FC_TEXT_SKIN[skin]
	if def then
		local p = ""
		pcall(function() p = THEME:GetPathB("ScreenGameplay", "overlay/FullCombo/DDRSelection/" .. skin .. "/FCM.png", true) end)
		if p ~= "" then
			FC_TEXT = { dir = "overlay/FullCombo/DDRSelection/" .. skin .. "/", zoom = FC_REF_INK_W / def.inkW * def.scale * FC_SELECTION_SCALE, rot = def.rot or 0 }
			Trace("[DDRSelection] フルコンボ文字 skin=" .. skin .. " zoom=" .. string.format("%.3f", FC_TEXT.zoom))
		end
	end
end
local function FCTextPath(name)
	if FC_TEXT then return THEME:GetPathB("ScreenGameplay", FC_TEXT.dir .. name .. ".png") end
	return THEME:GetPathB("ScreenGameplay", "overlay/FullCombo/" .. name .. ".png")
end
local function FCTextZoom() return TextZoom() * (FC_TEXT and FC_TEXT.zoom or 1) end

local function IsFullCombo()
	-- SHOCK : ショックアローを 1 つでも踏んでいたらフルコンボにしない(本家準拠)。
	-- エンジンの pss:FullCombo() はショックを見ていない(2026-09-08 実機ログで
	-- HitMine=10 でも FullCombo=true だった)。→ docs/score.md
	-- IMPORTANT: **コースでは `ShockBlocksFullCombo` を使ってはいけない。**
	-- ShockArrow/default.lua の CurrentSongChangedMessageCommand が曲ごとに ShockReset() するので、
	-- スキャン結果は**最終曲ぶんしか残っていない**。1 曲目でショックを踏んでもフルコンボ扱いになる
	-- (2026-09-09 ユーザー報告。段位認定で 1 回踏んだのに演出とリングが出た)。
	-- コースは PlayerStageStats の HitMine(コース通算)で判定する。→ docs/score.md
	local shockHit
	if GAMESTATE:IsCourseMode() then
		shockHit = (type(ShockHitInStageStats) == "function") and ShockHitInStageStats(pss) or false
	else
		shockHit = (type(ShockBlocksFullCombo) == "function") and ShockBlocksFullCombo(pn) or false
	end
	if shockHit then
		return false
	end
	if pss:FullCombo() or pss:FullComboOfScore('TapNoteScore_W4') then
		return true
	else
		return false
	end
end

-- =============================================================
-- フルコンボ演出の発動タイミング
--
-- 演出のパーツはすべて **FCGoCommand** 起点。以前は OffCommand 起点 =
-- 画面が out トランジションを始めた瞬間で、エンジンが out を始めるのは
-- Song::GetLastSecond() + 判定猶予。この GetLastSecond() は
-- **曲内の全譜面を走査した最大値**(証拠: Docs/Luadoc/LuaDocumentation.xml
-- の Song:GetStepsSeconds = "Returns how long the longest stepchart is in
-- seconds.")なので、DIFFICULT を選んでも EXPERT のフリーズが終わるまで
-- 演出が出なかった。実測 1.282 秒の遅れ(2026-09-06)。
-- 本家は「その譜面の最後のノーツ」で出る。
--
-- いまは下の見張りが Player:GetNoteData() から**その譜面の**最終ノーツの拍を
-- 求め、SongPosition:GetSongBeat() がそこを越えて判定猶予ぶん経ったら
-- FCGo を投げる。間に合わなかったとき(その譜面が曲内で最長 / コース /
-- 計測に失敗)は OffCommand の保険が従来どおり出す。
-- → docs/full-combo.md
--
-- IMPORTANT: **TimingData のメソッドを呼んではいけない。**
-- TimingData:IsJudgableAtBeat はこの exe で EXCEPTION_ACCESS_VIOLATION を
-- 起こし、ゲームごと落ちる(2026-09-06 実機で確認。Crash ログのスタックが
-- GetSegmentIndexAtRow <- IsWarpAtRow <- IsJudgableAtRow <-
-- LunaTimingData::IsJudgableAtBeat)。ハード例外なので pcall では
-- 受け止められない。そのため拍 -> 秒の変換(GetElapsedTimeFromBeat)も
-- 使わず、**拍のまま SongPosition:GetSongBeat() と比べる**。
-- 秒は GetMusicSeconds() を実測して記録するだけにする。
-- =============================================================

local FC_TRIGGER_ENABLE = true    -- false で従来どおり(画面の終わりに出す)へ戻る
-- コースで**最終曲だけ**見張りを armed にするか。false で従来どおり(OffCommand の保険のみ)。
-- IMPORTANT: **これは「曲ごとに出す」ではない。** 曲ごとに出す案は 2026-09-06 に却下済み
-- (pss はコース通算なので 1 曲目の終わりで「ここまでノーミス」の演出が出てしまう)。
-- ここでやるのは**「コースの最後に 1 回」という結論はそのままに、その 1 回の時刻を
-- 最終曲の最後のノーツまで早める**こと。→ docs/full-combo.md
local FC_COURSE_LAST_SONG = true
-- IMPORTANT: FC_JUDGE_MARGIN を 0.15 より下げないこと。エンジン自身が曲を終わらせる
-- 猶予(Player::GetMaxStepDistanceSeconds)が実測 0.146〜0.147 秒(2026-09-06)で、
-- そこまでは最後のノーツの判定(遅れて叩いた / 見逃した / フリーズの成否)が確定しない。
-- 下回ると、フルコンボでないのに演出が出る恐れがある。
local FC_JUDGE_MARGIN   = 0.15    -- 最後のノーツを通過してから発動するまでの実時間(秒)
-- 2026-09-27: 時間だけでは足りなかった(DROP OUT のテスト譜面 = 2 ステップで、1 歩目 MARVELOUS・2 歩目を
-- 見逃すと、見逃しの判定が届く前に演出が出た。実機ログ: 通過 7.038 秒 → 演出 7.183 秒)。
-- **判定が全部届いたか**も数える。タップは行ごとに 1 回、フリーズは 1 本ごとに 1 回 Judgment が来る。
-- 猶予の後も揃わなければ FC_JUDGE_WAIT_MAX 秒まで待ち、それでも揃わなければ OffCommand の保険に任せる。
local FC_COUNT_JUDGMENTS = true   -- false で従来(時間だけ)
local FC_JUDGE_WAIT_MAX  = 0.6    -- 猶予の後、判定が揃うのを待つ上限(秒)
local FC_TAP_ROW_NOTES = {
	["TapNoteType_Tap"] = true, ["TapNoteType_Lift"] = true, ["TapNoteType_HoldHead"] = true,
	["TapNoteSubType_Hold"] = true, ["TapNoteSubType_Roll"] = true,
}
local FC_HOLD_NOTES = {
	["TapNoteType_HoldHead"] = true, ["TapNoteSubType_Hold"] = true, ["TapNoteSubType_Roll"] = true,
}
local FC_RETRY_SECONDS  = 5.0     -- Player から譜面が取れるまで待つ上限
local FC_RETRY_INTERVAL = 0.1     -- 待つ間隔

-- 判定対象になるノーツ(= 「最後のステップ」の候補)。
-- Fake / AutoKeysound / Empty は除く。Mine はショックアローなので含める。
-- 種別の文字列は Player:GetNoteData の 3 番目の要素。
local FC_JUDGED_NOTES = {
	["TapNoteType_Tap"]      = true,
	["TapNoteType_Lift"]     = true,
	["TapNoteType_Mine"]     = true,
	["TapNoteType_HoldTail"] = true,
	["TapNoteSubType_Hold"]  = true,
	["TapNoteSubType_Roll"]  = true,
}


local function FCSongBeat(p)
	local ok, b = pcall(function()
		return GAMESTATE:GetPlayerState(p):GetSongPosition():GetSongBeat()
	end)
	return (ok and type(b) == "number") and b or nil
end


-- 今このプレイヤーが遊んでいる譜面の「最後のノーツが終わる拍」を返す。
-- フリーズ/ロールは終端(beat + length)まで見る。取れなければ nil と理由。
local function FCLastNoteBeat(p)
	local screen = SCREENMAN:GetTopScreen()
	if not screen then return nil, "screen が無い" end

	local player = screen:GetChild("Player" .. ToEnumShortString(p))
	if not player then return nil, "Player アクターが無い" end
	local ok, nd = pcall(DDRCompatPlayerNoteData, p)
	if not ok then return nil, "例外: " .. tostring(nd) end
	if type(nd) ~= "table" then return nil, "GetNoteData がテーブルを返さない" end

	local lastBeat, count = nil, 0
	local rowSeen, rows, holds = {}, 0, 0
	for _, v in pairs(nd) do
		if type(v) == "table" then
			local beat = v[1]
			if type(beat) == "number" and FC_JUDGED_NOTES[v[3]] then
				count = count + 1
				local e = beat + (v.length or 0)
				if lastBeat == nil or e > lastBeat then lastBeat = e end
			end
			if type(beat) == "number" and FC_TAP_ROW_NOTES[v[3]] then
				local k = string.format("%.3f", beat)
				if not rowSeen[k] then rowSeen[k] = true; rows = rows + 1 end
			end
			if type(beat) == "number" and FC_HOLD_NOTES[v[3]] and (v.length or 0) > 0 then
				holds = holds + 1
			end
		end
	end
	if lastBeat == nil then return nil, "判定対象のノーツが 0 件" end
	return lastBeat, nil, count, rows, holds
end

local FullComboEffectColor1 = {
	TapNoteScore_W1=color("#ffffff");
	TapNoteScore_W2=color("#f0f389");
	TapNoteScore_W3=color("#06fd32");
	TapNoteScore_W4=color("#3399ff");
};

local FullComboEffectColor2 = {
	TapNoteScore_W1=color("#fefed0");
	TapNoteScore_W2=color("#f0f389");
	TapNoteScore_W3=color("#1BFF1D");
	TapNoteScore_W4=color("#33F3FF");
};

function PlayerStageStats:FullComboType()
	if self:FullComboOfScore('TapNoteScore_W1') then
		return 'TapNoteScore_W1'
	elseif self:FullComboOfScore('TapNoteScore_W2') then
		return 'TapNoteScore_W2'
	elseif self:FullComboOfScore('TapNoteScore_W3') then
		return 'TapNoteScore_W3'
	elseif self:FullComboOfScore('TapNoteScore_W4') then
		return 'TapNoteScore_W4'
	else
		return nil
	end
end

local t = Def.ActorFrame{};

t[#t+1] = LoadActor(THEME:GetPathS("ScreenGameplay","ComboSplash"))..{
	FCGoCommand=function(s)
		if IsFullCombo() then
			s:play()
		end
	end,
};

local NumColumns = GAMESTATE:GetCurrentStyle():ColumnsPerPlayer()
local NFWidth = GAMESTATE:GetCurrentStyle():GetWidth(pn)*(NumColumns/1.8)


for i=1,NumColumns do
	local ColumnInfo = GAMESTATE:GetCurrentStyle():GetColumnInfo(pn,i)
	t[#t+1] = Def.ActorFrame{
		InitCommand=function(s)
			s:x(GetPosition2(pn)):diffusealpha(0):zoom(0.45)
			if IsReverse(pn) then
				s:y(_screen.cy+(THEME:GetMetric("Player","ReceptorArrowsYReverse")))
			else
				s:y(_screen.cy+(THEME:GetMetric("Player","ReceptorArrowsYStandard")))
			end
		end,
		FCGoCommand = function(s)
			if IsFullCombo() then
				s:diffuse(FullComboEffectColor1[pss:FullComboType()])
			end
		end,
		LoadActor("Star")..{
			InitCommand=function(s) s:blend(Blend.Add)
				s:x((NFWidth/1.6)-(i*tonumber(THEME:GetMetric("ArrowEffects","ArrowSpacing")*2.25)))
			end,
			FCGoCommand=function(s)
				if IsFullCombo() then
					s:diffusealpha(1):rotationz(-20):zoom(2):linear(0.5):zoom(0.3):rotationz(60)
					:linear(0.25):zoom(0):rotationz(150)
				end
			end,
		},
		LoadActor("SStar")..{
			InitCommand=function(s) s:zoom(0):blend(Blend.Add)
				s:x((NFWidth/1.6)-(i*tonumber(THEME:GetMetric("ArrowEffects","ArrowSpacing")*2.25)))
			end,
			FCGoCommand=function(s)
				if IsFullCombo() then
					s:diffuse(Color.White):sleep(0.65):diffusealpha(0.8)
					:zoomx(2):zoomy(0):linear(0.1):zoomy(2):rotationz(0):linear(0.5)
					:zoom(1.2):rotationz(90):diffusealpha(0.4):linear(0.05):diffusealpha(0)
				end
			end,
		}
	}
end


t[#t+1] = Def.ActorFrame{
	InitCommand=function(s) s:x(GetPosition(pn)):diffusealpha(0):zoom(0.47) end,
	FCGoCommand = function(s)
		if IsFullCombo() then
			s:diffuse(FullComboEffectColor1[pss:FullComboType()])
		end
	end,
	--Up Gradient
	LoadActor("Down")..{
		InitCommand=function(s) s:valign(1)
			if IsReverse(pn) then
				s:y(SCREEN_BOTTOM+545)
				:zoomy(1)
			else
				s:y(SCREEN_TOP)
				:zoomy(-1)
			end
		end,
		FCGoCommand=function(s)
			if IsFullCombo() then
				if IsReverse(pn) then
					s:diffusealpha(0.5):zoomtowidth(NFWidth)
					:linear(0.25):diffusealpha(0.25):zoomtowidth(NFWidth+0.25):zoomy(2):linear(0.25)
					:zoomtowidth(NFWidth):zoomy(1.5):diffusealpha(0)
				else
					s:diffusealpha(0.5):zoomtowidth(NFWidth)
					:linear(0.25):diffusealpha(0.25):zoomtowidth(NFWidth+0.25):zoomy(-2):linear(0.25)
					:zoomtowidth(NFWidth):zoomy(-1.5):diffusealpha(0)
				end
			end
		end,
	},
	LoadActor("Star")..{
		InitCommand=function(s)
			s:blend(Blend.Add)
			if IsReverse(pn) then
				s:y(_screen.cy+(THEME:GetMetric("Player","ReceptorArrowsYReverse")+545))
			else
				s:y(_screen.cy+(THEME:GetMetric("Player","ReceptorArrowsYStandard")))
			end
		end,
		FCGoCommand=function(s)
			if IsFullCombo() then
				if IsReverse(pn) then
					s:diffusealpha(1):zoomx(0):linear(0.1):zoomx(4):zoomy(1):linear(0.12)
					:zoomx(1):addy(-120):linear(0.36):addy(-1000):diffusealpha(0)
				else
					s:diffusealpha(1):zoomx(0):linear(0.1):zoomx(4):zoomy(1):linear(0.12)
					:zoomx(1):addy(120):linear(0.36):addy(1000):diffusealpha(0)
				end
			end
		end,
	},
	LoadActor("Down")..{
		InitCommand=function(s) s:valign(1)
			if IsReverse(pn) then
				s:y(SCREEN_TOP)
			else
				s:y(SCREEN_BOTTOM+545)
			end
		end,
		FCGoCommand=function(s)
			if IsFullCombo() then
				if IsReverse(pn) then
					s:diffusealpha(0):sleep(0.48):diffusealpha(0.5):zoomto(64,0):linear(0.5)
					:zoomto(NFWidth+32,-SCREEN_HEIGHT):linear(0.3):diffusealpha(0):zoomto(NFWidth,-SCREEN_HEIGHT)
				else
					s:diffusealpha(0):sleep(0.48):diffusealpha(0.5):zoomto(64,0):linear(0.5)
					:zoomto(NFWidth+32,SCREEN_HEIGHT):linear(0.3):diffusealpha(0):zoomto(NFWidth,SCREEN_HEIGHT)
				end
			end
		end,
	},
	LoadActor("Gradation")..{
		InitCommand=function(s)
			s:align(0,1)
			if IsReverse(pn) then
				s:y(SCREEN_BOTTOM+600)
			else
				s:y(SCREEN_TOP)
			end
		end,
		FCGoCommand=function(s)
			if IsFullCombo() then
				if IsReverse(pn) then
					s:zoomx(1.125):zoomy(0.75):diffusealpha(0)
					:sleep(0.24):diffusealpha(1):linear(0.24):zoomy(1):linear(0.5)
					:zoomx(-1):linear(0.1):addx(-42):linear(0.2):addx(-(NFWidth/2)-96)
					:diffusealpha(0)
				else
					s:zoomx(1.125):zoomy(-0.75):diffusealpha(0)
					:sleep(0.24):diffusealpha(1):linear(0.24):zoomy(-1):linear(0.5)
					:zoomx(-1):linear(0.1):addx(-42):linear(0.2):addx(-(NFWidth/2)-96)
					:diffusealpha(0)
				end
			end
		end,
	},
	LoadActor("Gradation")..{
		InitCommand=function(s)
			s:align(0,1)
			if IsReverse(pn) then
				s:y(SCREEN_BOTTOM+600)
			else
				s:y(SCREEN_TOP)
			end
		end,
		FCGoCommand=function(s)
			if IsFullCombo() then
				if IsReverse(pn) then
					s:zoomx(-1.125):zoomy(0.75):diffusealpha(0)
					:sleep(0.24):diffusealpha(1):linear(0.24):zoomy(1):linear(0.5)
					:zoomx(1):linear(0.1):addx(42):linear(0.2):addx((NFWidth/2)+96)
					:diffusealpha(0)
				else
					s:zoomx(-1.125):zoomy(-0.75):diffusealpha(0)
					:sleep(0.24):diffusealpha(1):linear(0.24):zoomy(-1):linear(0.5)
					:zoomx(1):linear(0.1):addx(42):linear(0.2):addx((NFWidth/2)+96)
					:diffusealpha(0)
				end
			end
		end,
	},
	Def.ActorFrame{
		InitCommand=function(s)
			if IsReverse(pn) then
				s:y(380)
			else
				s:y(120)
			end
		end,
		LoadActor("Star")..{
			InitCommand=function(s)
				s:blend(Blend.Add):zoom(0)
				s:y(_screen.cy)
			end,
			FCGoCommand=function(s)
				if IsFullCombo() then
					s:sleep(0.65):diffusealpha(1):zoomx(1.4):zoomy(0):linear(0.1)
					:zoomy(1.4):rotationz(0):linear(0.5):zoom(0.7):rotationz(90):diffusealpha(0.4)
					:linear(0.05):diffusealpha(0)
				end
			end,
		},
		LoadActor("SStar")..{
			InitCommand=function(s)
				s:blend(Blend.Add):zoom(0)
				s:y(_screen.cy)
			end,
			FCGoCommand=function(s)
				if IsFullCombo() then
					s:diffuse(color("#ffffff"))
					s:sleep(0.65):diffusealpha(0.5):zoomx(1.4):zoomy(0):linear(0.1)
					:zoomy(1.4):rotationz(0):linear(0.5):zoom(0.7):rotationz(90):diffusealpha(0.4)
					:linear(0.05):diffusealpha(0)
				end
			end,
		},
		LoadActor("Fullcombo01")..{
			InitCommand=function(s)
				s:zoom(0)
				s:y(_screen.cy)
			end,
			FCGoCommand=function(s)
				if IsFullCombo() then
					s:diffuse(FullComboEffectColor2[pss:FullComboType()])
					s:sleep(0.65):zoomx(1.8):zoomy(0):linear(0.1):zoomy(1.8)
					:rotationz(0):linear(0.5):zoom(0.9):rotationz(90):linear(0.15)
					:zoomx(0.75):diffusealpha(0)
				end
			end,
		},
		LoadActor("Fullcombo02")..{
		InitCommand=function(s)
			s:zoom(0)
			s:y(_screen.cy)
		end,
		FCGoCommand=function(s)
			if IsFullCombo() then
				s:diffuse(FullComboEffectColor2[pss:FullComboType()])
				s:sleep(0.65):zoomx(1.8):zoomy(0):linear(0.1):zoomy(1.8)
				:rotationz(0):linear(0.5):zoom(0.9):rotationz(-90):linear(0.15)
				:zoomx(0.75):diffusealpha(0)
			end
		end,
		},
	};
};

t[#t+1] = Def.ActorFrame{
	InitCommand=function(s) s:x(GetPosition(pn)):diffusealpha(1):zoom(0.47) end,
	Def.ActorFrame{
		InitCommand=function(s)
			if IsReverse(pn) then
				s:y(380)
			else
				s:y(120)
			end
		end,
		Def.Sprite{
		InitCommand=function(s)
			s:y(_screen.cy)
		end,
		FCGoCommand=function(s)
			if IsFullCombo() then
				if pss:FullComboOfScore('TapNoteScore_W1') then
					s:Load(FCTextPath("FCM"))
				elseif pss:FullComboOfScore('TapNoteScore_W2') then
					s:Load(FCTextPath("FCP"))
				elseif pss:FullComboOfScore('TapNoteScore_W3') then
					s:Load(FCTextPath("FCGr"))
				elseif pss:FullComboOfScore('TapNoteScore_W4') then
					s:Load(FCTextPath("FCGo"))
				end
				local z = FCTextZoom()
				s:rotationz(FC_TEXT and FC_TEXT.rot or 0)
				s:diffusealpha(0):sleep(0.6):diffusealpha(1):zoomy(0)
				:linear(0.1):zoom(z):linear(0.5):zoom(z*1.25):linear(0.05)
				:diffusealpha(0.66):zoomx(z*1.3):linear(0.1):zoomy(0):diffusealpha(0)
			end
		end,
		};
	};
};

for i=1,(NumColumns*0.75) do
	t[#t+1] = Def.ActorFrame{
		InitCommand=function(s)
			s:x(GetPosition2(pn)):diffusealpha(0):zoom(0.45)
			if modre then
				s:y(_screen.cy+(THEME:GetMetric("Player","ReceptorArrowsYReverse")))
			else
				s:y(_screen.cy+(THEME:GetMetric("Player","ReceptorArrowsYStandard")))
			end
		end,
		FCGoCommand = function(s)
			if IsFullCombo() then
				s:diffuse(FullComboEffectColor1[pss:FullComboType()])
			end
		end,
		LoadActor("Slim")..{
			InitCommand=function(s) s:blend(Blend.Add)
				s:x((NFWidth/2)-(i*tonumber(THEME:GetMetric("ArrowEffects","ArrowSpacing")*2.25)))
			end,
			FCGoCommand=function(s)
				if IsFullCombo() then
					s:diffusealpha(0.5):zoomx(0):zoomy(0.5):linear(0.25):diffusealpha(0.25)
					:zoomx(1):zoomy(1.75):linear(0.25):zoomx(0):zoomy(0.5):diffusealpha(0)
				end
			end,
		},

	}
end

-- ---- 発動の見張り(描画は持たない) ----
-- IMPORTANT: SetUpdateFunction は ActorFrame のメソッド。Def.Actor に付けると
-- 毎フレーム処理が黙って動かない(CLAUDE.md)。第 2 引数は前フレームからの実時間。
-- IMPORTANT: BGAnimation の定義は使い回されることがあるので、1 訪問 1 回の
-- リセットは OnCommand ではなく InitCommand に置く。

-- 演出を実際に叩く。1 曲につき 1 回だけ。
-- 親(= このファイルのルート ActorFrame)へ FCGo を投げると HandleMessage が
-- 子孫まで再帰するので、全パーツの FCGoCommand が走る。今まで OffCommand が
-- 3 階層下の Sprite(FC の文字)まで届いていたのとまったく同じ経路。
-- コースで「いま読み込んでいるのが最終曲か」を返す(判定できなければ nil)。
-- IMPORTANT: **同じ曲を 2 回収録したコースがある**(テスト用の TestDan.crs が実際そう)ので、
-- 曲オブジェクトの比較ではなく**位置(index)で判定する**こと。
-- IMPORTANT: **`GetLoadingCourseSongIndex()` を使ってはいけない。**
-- あれは「次に読み込んでいる曲」で、**再生中の曲より 1 つ先を指す**
-- (2026-09-09 の実機ログ: 曲 1 の再生中に `loading=1 cur=0`。これで曲 1 の最後に
-- 演出が出てしまった)。**正しいのは `GetCourseSongIndex()`。**
-- 曲が始まる前は -1 なので、そのときは「判定できない」に倒す(後続の FCReset で決まる)。
local function FCIsLastCourseSong()
	local ok, res = pcall(function()
		local trail = GAMESTATE:GetCurrentTrail(pn)
		if trail == nil then return nil end
		local entries = trail:GetTrailEntries()
		if type(entries) ~= "table" or #entries == 0 then return nil end
		local total   = #entries
		local cur     = GAMESTATE.GetCourseSongIndex and GAMESTATE:GetCourseSongIndex()
		if type(cur) ~= "number" or cur < 0 then return nil end   -- まだ決まっていない
		return (cur >= total - 1)
	end)
	if not ok then
		return nil
	end
	return res
end
local function FCFire(self, where)
	if self.fcFired then return end
	self.fcFired = true
	if not IsFullCombo() then
		return
	end
	local parent = self:GetParent()
	if not parent then
		return
	end
	parent:playcommand("FCGo")
end

t[#t+1] = Def.ActorFrame{
	InitCommand = function(self)
		self:SetUpdateFunction(function(s, dt)
			if s.fcReported or not s.fcLastBeat then return end

			if not s.fcCrossed then
				local b = FCSongBeat(pn)
				if not b or b < s.fcLastBeat then return end
				s.fcCrossed = true
			end

			-- 最後のノーツが判定され切るのを待つ(遅れて叩かれた / 見逃した /
			-- フリーズの成否が終端で決まる、をまとめて吸収する)。判定窓は実時間なので
			-- 曲の秒ではなくフレームの実時間で数える。
			s.fcMargin = (s.fcMargin or FC_JUDGE_MARGIN) - (dt or 0)
			if s.fcMargin > 0 then return end

			if FC_COUNT_JUDGMENTS and s.fcRows then
				local okT = (s.fcTapJ or 0) >= s.fcRows
				local okH = (s.fcHoldJ or 0) >= (s.fcHolds or 0)
				if not (okT and okH) then
					s.fcExtra = (s.fcExtra or 0) + (dt or 0)
					if s.fcExtra < FC_JUDGE_WAIT_MAX then return end
					s.fcReported = true
					return
				end
			end

			s.fcReported = true
			FCFire(s, "最後のノーツ")
		end)
		self:playcommand("FCReset")
	end,
	-- コースは曲替わりで譜面が変わる。
	CurrentSongChangedMessageCommand = function(self)
		self:stoptweening()
		self:playcommand("FCReset")
	end,
	-- 判定を数える(自分のぶんだけ。ショック(HitMine / AvoidMine)は数えない)
	JudgmentMessageCommand = function(self, params)
		if not params or params.Player ~= pn then return end
		if params.HoldNoteScore ~= nil then
			self.fcHoldJ = (self.fcHoldJ or 0) + 1
		elseif params.TapNoteScore ~= nil and params.TapNoteScore ~= "TapNoteScore_HitMine"
			and params.TapNoteScore ~= "TapNoteScore_AvoidMine" then
			self.fcTapJ = (self.fcTapJ or 0) + 1
		end
	end,
	FCResetCommand = function(self)
		self.fcTapJ  = 0
		self.fcHoldJ = 0
		self.fcExtra = 0
		self.fcRows  = nil
		self.fcHolds = nil
		self.fcLastBeat = nil
		self.fcCrossed  = false
		self.fcMargin   = FC_JUDGE_MARGIN
		self.fcReported = false
		self.fcFired    = false
		self.fcWaited   = 0

		-- IMPORTANT: コース / 段位は従来どおり「コースの最後に 1 回」= 下の
		-- OffCommand 起点のまま。本家もそう。pss はコース通算なので、曲ごとに
		-- 出すと 1 曲目の終わりで「ここまでノーミス」の演出が出てしまう。
		if not FC_TRIGGER_ENABLE then
			return
		end
		if GAMESTATE:IsCourseMode() then
			-- コースは**最終曲だけ** armed にする。途中の曲で出すと、pss がコース通算なので
			-- 「ここまでノーミス」で演出が出てしまう(2026-09-06 に却下した案)。
			-- IMPORTANT: `A and f() or nil` と書くと **false と nil が潰れる**(どちらも nil)。
			-- 「最終曲ではない」と「判定できない」をログで区別したいので分けて書く。
			local isLast = nil
			if FC_COURSE_LAST_SONG then isLast = FCIsLastCourseSong() end
			if isLast ~= true then
				return
			end
		end
		self:queuecommand("FCMeasure")
	end,
	FCMeasureCommand = function(self)
		local beat, why, count, rows, holds = FCLastNoteBeat(pn)
		if not beat then
			self.fcWaited = (self.fcWaited or 0) + FC_RETRY_INTERVAL
			if self.fcWaited < FC_RETRY_SECONDS then
				self:sleep(FC_RETRY_INTERVAL):queuecommand("FCMeasure")
			end
			return
		end

		self.fcLastBeat = beat
		self.fcRows  = rows
		self.fcHolds = holds

	end,
	-- 保険。見張りが間に合わなかったとき(その譜面が曲内で最長 / コース /
	-- 計測に失敗)は従来どおりここで出す。FCFire が 2 度目を弾く。
	OffCommand = function(self)
		FCFire(self, "OffCommand(保険)")
	end,
}

return t

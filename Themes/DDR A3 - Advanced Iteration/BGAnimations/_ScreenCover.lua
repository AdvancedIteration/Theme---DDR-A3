-- 画面をまたいで残る「覆い」。ScreenSystemLayer overlay.lua(全画面の上に常駐するレイヤー)から
-- 1 つだけ読み込まれる。GALAXY の Extra / Encore 進出でだけ使う。
--
-- なぜ常駐なのか(2026-09-10 実機ログで確定):
--   リザルトの次は選曲画面ではなく **ScreenProfileSave を経由する**。
--     22:47:24 PushScreen: "ScreenProfileSave"
--     22:47:25 Loading screen: "ScreenSelectMusic"
--   ScreenProfileSave は in / out とも .redir が _none で演出を持たず、背景は
--   ScreenProfileSave background.redir = "ScreenEvaluation background" = 全画面の背景動画。
--   つまり**ドアが閉じた直後に素の背景動画の画面が挟まる**。
--   退場側にも入場側にも覆いを置いたが消えなかったのはこれが理由。画面のレイヤーである限り、
--   途中に挟まる画面は覆えない。実体を画面の外に置くしかない。
--
-- 使い方(依頼側は MESSAGEMAN:Broadcast("ScreenCover", {...}) だけ):
--   { op = "close", kind = "door" | "white", openOn = "<画面名>" }
--       … 閉じて、その画面に着くまで閉じたまま保つ。着いたら自動で開く
--   { op = "open" }   … すぐ開ける(保険)
--   { op = "reset" }  … 何も出さない状態へ戻す(セッション開始時など)
--
-- IMPORTANT: 新規ファイルなので反映には再起動が要る(常駐レイヤーは起動時に 1 回だけ読まれる)。
-- IMPORTANT: 閉じたまま戻れなくなると操作不能に見えるので、HOLD_LIMIT 秒で必ず開く保険を入れてある。

-- ---- 調整値 ------------------------------------------------------------------
local TRACE = true

local DOOR_CLOSE  = 0.25   -- ドアが閉じる時間
local DOOR_OPEN   = 0.25   -- ドアが開く時間
local WHITE_CLOSE = 1.0    -- 白へフェードする時間
local WHITE_OPEN  = 0.35   -- 白から明ける時間
local HOLD_LIMIT  = 15.0   -- 閉じたまま保つ上限(保険)。行き先に着かなくても必ず開く

local function T(s) if TRACE then Trace("[ScreenCover] " .. tostring(s)) end end

-- ドアの色(2026-10-31): 常駐なので起動時の色のまま残っていた(起動時 Gold → White に変えても金のドア)。
-- 閉じる直前に今の色(GetCurrentModel)と比べ、違えばドアの上下と間の背景を差し替える
local function DoorPath(part) return THEME:GetPathG("", "_doors/" .. GetCurrentModel() .. "/" .. part) end
local function ColorSync(s, path)
	local model = GetCurrentModel()
	if s.coverModel == model then return false end
	s.coverModel = model
	s:Load(path)
	return true
end

-- phase: "idle" / "closing" / "held" / "opening"
local C = { phase = "idle", kind = nil, openOn = nil }

local function TopName()
	local name = nil
	pcall(function() local top = SCREENMAN:GetTopScreen(); if top then name = top:GetName() end end)
	return name
end

return Def.ActorFrame{
	Name = "ScreenCover",

	ScreenCoverMessageCommand = function(self, params)
		params = params or {}
		local op = params.op
		if op == "close" then
			local kind = (params.kind == "white") and "white" or "door"
			C.phase, C.kind, C.openOn = "closing", kind, params.openOn
			C.waitLanguageReady, C.languageReady = params.waitLanguageReady == true, false
			C.silentClose = params.silentClose == true
			C.closeSec = tonumber(params.sec) or ((kind == "white") and WHITE_CLOSE or DOOR_CLOSE)   -- 依頼側が秒数を指定できる(カード)
			T("閉じます kind=" .. kind .. " openOn=" .. tostring(params.openOn))
			self:stoptweening()
			if kind == "door" then self:playcommand("CoverColor") end
			self:playcommand(kind == "white" and "CoverCloseWhite" or "CoverCloseDoor")
			self:sleep(C.closeSec):queuecommand("Held")
		elseif op == "open" then
			self:playcommand("CoverOpenNow")
		elseif op == "reset" then
			self:stoptweening()
			C.phase, C.kind, C.openOn = "idle", nil, nil
			self:playcommand("CoverReset")
		end
	end,

	-- 閉じ切った。以後は行き先の画面に着くまで保つ。
	HeldCommand = function(self)
		if C.phase ~= "closing" then return end
		C.phase = "held"
		-- IMPORTANT: 先に「もう着いているか」を見る。保険の待ちを積んでから OpenNow を積むと、
		-- 待ち行列の順序で HOLD_LIMIT 秒待たされる。
		if TopName() == C.openOn and (not C.waitLanguageReady or C.languageReady) then
			T("閉じ切った時点で既に " .. tostring(C.openOn) .. " に着いています")
			self:queuecommand("OpenNow")
			return
		end
		T("閉じ切りました。" .. tostring(C.openOn) .. " まで保ちます")
		self:sleep(HOLD_LIMIT):queuecommand("ForceOpen")
	end,

	-- 行き先の画面に着いたら開ける。途中の画面(ScreenProfileSave 等)では何もしない。
	ScreenChangedMessageCommand = function(self)
		if C.phase ~= "held" then return end
		if C.waitLanguageReady and not C.languageReady then return end
		local top = TopName()
		if C.openOn == nil or top == C.openOn then
			self:stoptweening()
			self:queuecommand("OpenNow")
		else
			T("まだ保ちます(いまは " .. tostring(top) .. ")")
		end
	end,
	CardLanguageChoicesReadyMessageCommand = function(self)
		if not C.waitLanguageReady or TopName() ~= C.openOn then return end
		C.languageReady = true
		if C.phase == "held" then self:stoptweening():queuecommand("OpenNow") end
	end,

	OpenNowCommand = function(self)
		if C.phase ~= "held" then return end
		C.phase = "opening"
		T("開けます kind=" .. tostring(C.kind))
		self:playcommand(C.kind == "white" and "CoverOpenWhite" or "CoverOpenDoor")
		self:sleep((C.kind == "white") and WHITE_OPEN or DOOR_OPEN):queuecommand("Done")
	end,

	ForceOpenCommand = function(self)
		if C.phase ~= "held" then return end
		Trace("[ScreenCover] 保つ上限に達したので開けます(行き先 " .. tostring(C.openOn) .. " に着きませんでした)")
		self:queuecommand("OpenNow")
	end,

	DoneCommand = function(self)
		C.phase, C.kind, C.openOn = "idle", nil, nil
		self:playcommand("CoverReset")
	end,

	-- ---- ドア(_doors close.lua / open.lua と同じ層・同じ値)-------------------------
	Def.ActorFrame{
		CoverCloseDoorCommand = function(s) if not C.silentClose then SOUND:PlayOnce(THEME:GetPathS("","DoorClose")) end end,
		CoverOpenDoorCommand  = function(s) SOUND:PlayOnce(THEME:GetPathS("","DoorOpen")) end,
	};
	LoadActor(THEME:GetPathG("","_doors/background_black"))..{
		InitCommand=function(s) s:FullScreen():diffusealpha(0) end,
		CoverCloseDoorCommand=function(s) s:stoptweening():linear(DOOR_CLOSE*0.4):diffusealpha(1) end,
		CoverOpenDoorCommand=function(s) s:stoptweening():linear(DOOR_OPEN):diffusealpha(0) end,
		CoverOpenNowCommand=function(s) s:stoptweening():linear(0.1):diffusealpha(0) end,
		CoverResetCommand=function(s) s:stoptweening():diffusealpha(0) end,
	};
	Def.Sprite{
		Texture=BackgroundInit(),
		InitCommand=function(s) s.coverModel = GetCurrentModel(); s:FullScreen():SetAllStateDelays(0.042):diffusealpha(0) end,
		CoverColorCommand=function(s) if ColorSync(s, BackgroundInit()) then s:FullScreen():SetAllStateDelays(0.042) T("ドアの色を " .. s.coverModel .. " に差し替えました") end end,
		CoverCloseDoorCommand=function(s) s:stoptweening():sleep(DOOR_CLOSE*0.5):linear(DOOR_CLOSE*0.5):diffusealpha(1) end,
		CoverOpenDoorCommand=function(s) s:stoptweening():linear(DOOR_OPEN):diffusealpha(0) end,
		CoverOpenNowCommand=function(s) s:stoptweening():linear(0.1):diffusealpha(0) end,
		CoverResetCommand=function(s) s:stoptweening():diffusealpha(0) end,
	};
	Def.Quad{
		InitCommand=function(s) s:FullScreen():diffuse(Color.Black):diffusealpha(0) end,
		CoverCloseDoorCommand=function(s) s:stoptweening():sleep(DOOR_CLOSE*0.5):linear(DOOR_CLOSE*0.5):diffusealpha(0.2) end,
		CoverOpenDoorCommand=function(s) s:stoptweening():linear(DOOR_OPEN):diffusealpha(0) end,
		CoverOpenNowCommand=function(s) s:stoptweening():linear(0.1):diffusealpha(0) end,
		CoverResetCommand=function(s) s:stoptweening():diffusealpha(0) end,
	};
	Def.Sprite{
		Texture=THEME:GetPathG("","_doors/lines"),
		InitCommand=function(s) s:FullScreen():blend(('BlendMode_Add')):diffusealpha(0) end,
		CoverCloseDoorCommand=function(s) s:stoptweening():sleep(DOOR_CLOSE*0.5):linear(DOOR_CLOSE*0.5):diffusealpha(0.14) end,
		CoverOpenDoorCommand=function(s) s:stoptweening():linear(DOOR_OPEN):diffusealpha(0) end,
		CoverOpenNowCommand=function(s) s:stoptweening():linear(0.1):diffusealpha(0) end,
		CoverResetCommand=function(s) s:stoptweening():diffusealpha(0) end,
	};
	LoadActor(THEME:GetPathG("","_doors/squares"))..{
		InitCommand=function(s) s:FullScreen():blend(('BlendMode_Add')):diffusealpha(0) end,
		CoverCloseDoorCommand=function(s) s:stoptweening():sleep(DOOR_CLOSE*0.5):linear(DOOR_CLOSE*0.5):diffusealpha(0.14) end,
		CoverOpenDoorCommand=function(s) s:stoptweening():linear(DOOR_OPEN):diffusealpha(0) end,
		CoverOpenNowCommand=function(s) s:stoptweening():linear(0.1):diffusealpha(0) end,
		CoverResetCommand=function(s) s:stoptweening():diffusealpha(0) end,
	};
	Def.ActorFrame{
		InitCommand=function(s) s:x(_screen.cx) end,
		LoadActor(THEME:GetPathG("","_doors/"..GetCurrentModel().."/door up"))..{
			InitCommand=function(s) s.coverModel = GetCurrentModel(); s:zoom(0.667):y(SCREEN_TOP+30):diffusealpha(0) end,
			CoverColorCommand=function(s) ColorSync(s, DoorPath("door up")) end,
			CoverCloseDoorCommand=function(s) s:stoptweening():linear(DOOR_CLOSE*0.4):y(SCREEN_TOP+63):diffusealpha(1) end,
			CoverOpenDoorCommand=function(s) s:stoptweening():linear(DOOR_OPEN):y(SCREEN_TOP+30):diffusealpha(0) end,
			CoverOpenNowCommand=function(s) s:stoptweening():linear(0.1):diffusealpha(0) end,
			CoverResetCommand=function(s) s:stoptweening():y(SCREEN_TOP+30):diffusealpha(0) end,
		};
		LoadActor(THEME:GetPathG("","_doors/"..GetCurrentModel().."/door down"))..{
			InitCommand=function(s) s.coverModel = GetCurrentModel(); s:zoom(0.667):y(SCREEN_BOTTOM-30):diffusealpha(0) end,
			CoverColorCommand=function(s) ColorSync(s, DoorPath("door down")) end,
			CoverCloseDoorCommand=function(s) s:stoptweening():linear(DOOR_CLOSE*0.4):y(SCREEN_BOTTOM-63):diffusealpha(1) end,
			CoverOpenDoorCommand=function(s) s:stoptweening():linear(DOOR_OPEN):y(SCREEN_BOTTOM-30):diffusealpha(0) end,
			CoverOpenNowCommand=function(s) s:stoptweening():linear(0.1):diffusealpha(0) end,
			CoverResetCommand=function(s) s:stoptweening():y(SCREEN_BOTTOM-30):diffusealpha(0) end,
		};
	};

	-- ---- 白 --------------------------------------------------------------------
	Def.Quad{
		InitCommand=function(s) s:FullScreen():diffuse(Color.White):diffusealpha(0) end,
		CoverCloseWhiteCommand=function(s) s:stoptweening():linear(C.closeSec or WHITE_CLOSE):diffusealpha(1) end,
		CoverOpenWhiteCommand=function(s) s:stoptweening():linear(WHITE_OPEN):diffusealpha(0) end,
		CoverOpenNowCommand=function(s) s:stoptweening():linear(0.1):diffusealpha(0) end,
		CoverResetCommand=function(s) s:stoptweening():diffusealpha(0) end,
	};
};

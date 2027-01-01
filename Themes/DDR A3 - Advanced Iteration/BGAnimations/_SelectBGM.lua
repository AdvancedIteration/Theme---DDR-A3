-- 選曲系画面(選曲 / コース / 段位)の BGM を鳴らす常駐プレイヤー。
-- ScreenSystemLayer overlay.lua(全画面の上に常駐するレイヤー)から 1 つだけ読み込まれる。
--
-- なぜ常駐か(2026-09-10 ユーザー要望): 選曲画面 ⇔ コース / 段位画面、Single ⇔ Double の切替
-- (SetNewScreen で画面を作り直す)で BGM を途切れさせないため。画面ごとに ActorSound を持つと
-- 画面が変わるたびに止まって頭から鳴り直す。実体を画面の外に置き、各画面はメッセージで頼むだけにする。
--
-- 依頼側(MESSAGEMAN:Broadcast("SelectBGM", { op = ..., ... })):
--   claim   { path, who, paused } … この曲を鳴らしてほしい。**同じ曲が鳴っていれば何もしない(= 継続)**。
--                                   path が nil なら止める(STREAM MODE)。paused = true なら
--                                   読み込むだけで鳴らさず、resume を待つ(曲の上で画面に入ったとき)
--   suspend                       … 曲の試聴が始まるので止める(音源は読んだまま。次の resume で**頭から**)
--   resume                        … 曲から外れた / 画面が始まった。止まっていれば頭から鳴らす。鳴っていれば何もしない
--   pause                         … 一時停止(いまは未使用。続きから再開したくなったときのために残す)
--   release { next, who }         … 画面を抜ける。next(行き先の画面名)が BGM 画面群でなければ止める
-- 保険:
--   ・ScreenChanged で最前面の画面が BGM 画面群(ポップアップ含む)以外なら止める
--     (SetNewScreen で抜ける経路は OffCommand が来ないため)
--   ・最前面が BGM 画面群でないときの claim / resume は無視する。画面は前の画面のあいだに
--     事前準備(Init)されることがあり、そこで鳴らすと Caution 等で BGM が始まってしまう
--     (2026-09-10 実機で発生)。依頼側も Init ではなく OnCommand で頼むこと
--
-- IMPORTANT: 鳴っている最中に play() を呼ぶと Assertion '!m_bPlaying' で落ちる。必ず started で守る。
-- IMPORTANT: ファイル名に "loop" を含む音源はエンジンが自動ループする。手動ループはしない。
-- IMPORTANT: 新規ファイルなので反映には再起動が要る(常駐レイヤーは起動時に 1 回だけ読まれる)。

-- ---- 調整値 ------------------------------------------------------------------
local TRACE = false

-- BGM を鳴らし続けてよい画面(最前面がこれ以外になったら止める / これ以外からの要求は無視)
local ALLOWED = {
	ScreenSelectMusic = true,
	ScreenSelectCourse = true,
	ScreenSelectDan = true,
	ScreenSelectLevel = true,   -- 新レベルソート(2026-10-07)
	-- 選曲系画面の上に積まれるポップアップ(積んだときに ScreenChanged が飛んでも止めない)
	ScreenSortList = true,
	ScreenPlayerOptions = true,
	ScreenPlayerOptionsDan = true,
}

local function T(s) if TRACE then Trace("[SelectBGM] " .. tostring(s)) end end

-- loaded: 音源を読んである / started: play() 済み(一時停止中を含む)/ paused: 一時停止中
local P = { snd = nil, path = nil, loaded = false, started = false, paused = false }

local function TopName()
	local name = nil
	pcall(function() local top = SCREENMAN:GetTopScreen(); if top then name = top:GetName() end end)
	return name
end

local function TopAllowed()
	local name = TopName()
	return name == nil or ALLOWED[name] == true, name
end

-- 再生だけ止める(音源は読んだまま。次の resume で頭から)
local function Suspend(why)
	if not P.started then return end
	pcall(function() P.snd:stop() end)
	P.started, P.paused = false, false
	T("止める(" .. tostring(why) .. ")")
end

local function Stop(why)
	if P.snd and P.started then pcall(function() P.snd:stop() end) end
	if P.started or P.loaded then T("停止(" .. tostring(why) .. ")") end
	P.path, P.loaded, P.started, P.paused = nil, false, false, false
end

local function Play(why)
	if not P.loaded or P.started then return end
	local ok, err = pcall(function() P.snd:play() end)
	if not ok then T("play に失敗: " .. tostring(err)) Stop("play 失敗") return end
	P.started, P.paused = true, false
	T("再生開始(" .. tostring(why) .. ") " .. tostring(P.path))
end

local function Claim(path, who, paused)
	if not P.snd then return end
	if path == nil or path == "" then Stop("claim: 音源なし " .. tostring(who)) return end
	local okTop, top = TopAllowed()
	if not okTop then T("claim を無視(最前面が " .. tostring(top) .. ") " .. tostring(who)) return end
	if P.loaded and P.path == path then
		if not P.started and not paused then Play("claim " .. tostring(who)) else T("継続 " .. tostring(who)) end
		return
	end
	Stop("claim: 別の曲")
	local ok, err = pcall(function() P.snd:load(path) end)
	if not ok then T("読み込みに失敗: " .. tostring(path) .. " : " .. tostring(err)) return end
	P.path, P.loaded = path, true
	if paused then
		T("読み込みのみ(曲の上で入場) " .. tostring(who) .. " " .. tostring(path))
	else
		Play("claim " .. tostring(who))
	end
end

local function Pause()
	if not P.started or P.paused then return end
	local ok = pcall(function() P.snd:pause(true) end)
	if ok then P.paused = true T("一時停止") else Stop("pause 失敗") end
end

local function Resume(who)
	if not P.loaded then return end
	local okTop, top = TopAllowed()
	if not okTop then T("resume を無視(最前面が " .. tostring(top) .. ") " .. tostring(who)) return end
	if not P.started then Play("resume " .. tostring(who)) return end
	if not P.paused then return end
	local ok = pcall(function() P.snd:pause(false) end)
	if ok then P.paused = false T("再開") else Stop("resume 失敗") end
end

local function Release(nextName, who)
	if ALLOWED[nextName or ""] then
		T("継続して次へ " .. tostring(who) .. " -> " .. tostring(nextName))
		return
	end
	Stop("release " .. tostring(who) .. " -> " .. tostring(nextName))
end

return Def.ActorFrame{
	Name = "SelectBGMPlayer",
	InitCommand = function(self)
		P.snd = self:GetChild("Music")
		SELECT_BGM_PLAYER_READY = (P.snd ~= nil)
		if not P.snd then T("ActorSound が無い") end
	end,
	SelectBGMMessageCommand = function(self, params)
		params = params or {}
		local op = params.op
		if op == "claim" then Claim(params.path, params.who, params.paused == true)
		elseif op == "suspend" then Suspend("試聴 " .. tostring(params.who))
		elseif op == "pause" then Pause()
		elseif op == "resume" then Resume(params.who)
		elseif op == "release" then Release(params.next, params.who)
		elseif op == "stop" then Stop("stop " .. tostring(params.who))
		end
	end,
	ScreenChangedMessageCommand = function(self)
		if not P.loaded then return end
		local name = TopName()
		if name and not ALLOWED[name] then Stop("ScreenChanged -> " .. tostring(name)) end
	end,

	Def.Sound{ Name = "Music" },
}

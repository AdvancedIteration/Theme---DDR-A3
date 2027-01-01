-- リザルト系画面(リザルト / トータルリザルト)の BGM を鳴らす常駐プレイヤー。
-- ScreenSystemLayer overlay.lua(全画面の上に常駐するレイヤー)から 1 つだけ読み込まれる。
--
-- なぜ常駐か(2026-09-10 ユーザー報告):
--   ① **トータルリザルトには背景レイヤーが読み込まれない**(実機ログ 3 セッションで確認。
--      ScreenEvaluationSummary background.redir を置いてもエンジンが background を要求しない)。
--      BGM の実体がその背景レイヤーの ActorSound だったため、トータルは元から無音だった。
--   ② リザルトで決定を押すと ActorSound の OffCommand で音が切れ、トータルまで無音が続いていた。
--   実体を画面の外に置けば、どちらも起きない。作りは _SelectBGM.lua と同じ考え方。
--
-- 曲の決め方は Scripts/07 Galaxy.lua の ResultScreenBGMPath():
--   Extra / Encore を遊んだ回 … _result galaxy / _result babylon
--   それ以外                  … 従来の _systembgm3
--   STREAM MODE               … 鳴らさない
-- **同じ曲なら鳴らし直さない**ので、リザルト → トータル は途切れずに続く。
--
-- IMPORTANT: 鳴っている最中に play() を呼ぶと Assertion '!m_bPlaying' で落ちる。必ず started で守る。
-- IMPORTANT: ファイル名に "loop" を含む音源はエンジンが自動ループする。手動ループはしない。
-- IMPORTANT: 新規ファイルなので反映には再起動が要る(常駐レイヤーは起動時に 1 回だけ読まれる)。

-- ---- 調整値 ------------------------------------------------------------------
local TRACE = false

-- 鳴らし始めるまでの待ち。従来のリザルト BGM(背景レイヤーの ActorSound)と同じ値。
-- スコアのカウントアップが終わるころに鳴り始める。
local DELAY = 2.4

-- 画面の種類。最前面がどれにも入らなければ止める。
--   EVAL   … リザルト / トータルリザルト。DELAY 秒後に曲を決めて鳴らす
--   LOGOUT … データ保存 〜 保存終了。babylon のときだけ条件の曲、それ以外は従来の _systembgm5。
--            エンジンは待たないので即座に決める
--   CARRY  … 通り抜けるだけの画面。**何もしない**(鳴っていれば続き、止めもしない)。
--            ScreenProfileSave は中間ステージでも通るが、その次の選曲画面で止まる
local EVAL = {
	ScreenEvaluation = true,
	ScreenEvaluationNormal = true,
	ScreenEvaluationSummary = true,
}
local LOGOUT = {
	ScreenDataSaveSummary = true,
	ScreenDataSaveSummaryEnd = true,
}
local CARRY = {
	ScreenProfileSave = true,
	ScreenProfileSaveSummary = true,
}

local function T(s) if TRACE then Trace("[ResultBGM] " .. tostring(s)) end end

local P = { snd = nil, path = nil, loaded = false, started = false }

local function TopName()
	local name = nil
	pcall(function() local top = SCREENMAN:GetTopScreen(); if top then name = top:GetName() end end)
	return name
end

local function Stop(why)
	if P.snd and P.started then pcall(function() P.snd:stop() end) end
	if P.started or P.loaded then T("停止(" .. tostring(why) .. ")") end
	P.path, P.loaded, P.started = nil, false, false
end

-- いま鳴らすべき曲を決めて鳴らす。同じ曲なら何もしない(= 継続)。
local function Decide(why)
	if not P.snd then return end
	local top = TopName()
	if top ~= nil and EVAL[top] ~= true and LOGOUT[top] ~= true then
		T("要求を無視(最前面が " .. tostring(top) .. ")")
		return
	end

	local path = nil
	if type(ResultScreenBGMPath) == "function" then
		local ok, p = pcall(ResultScreenBGMPath, top)
		if ok then path = p end
	end
	if path == nil or path == "" then Stop("鳴らす曲が無い " .. tostring(why)) return end

	if P.loaded and P.path == path then
		if P.started then T("継続 " .. tostring(top)) return end
	else
		Stop("別の曲")
		local ok, err = pcall(function() P.snd:load(path) end)
		if not ok then T("読み込みに失敗: " .. tostring(path) .. " : " .. tostring(err)) return end
		P.path, P.loaded = path, true
	end

	local ok, err = pcall(function() P.snd:play() end)
	if not ok then T("play に失敗: " .. tostring(err)) Stop("play 失敗") return end
	P.started = true
	T("再生開始(" .. tostring(why) .. " " .. tostring(top) .. ") " .. tostring(path))
end

return Def.ActorFrame{
	Name = "ResultBGMPlayer",
	InitCommand = function(self)
		P.snd = self:GetChild("Music")
		if not P.snd then T("ActorSound が無い") end
	end,
	-- 画面が変わるたびに見張る。リザルト系に入ったら DELAY 秒後に決める。
	-- 出たら即座に止める(次のステージの選曲画面へ音を持ち越さないため)。
	ScreenChangedMessageCommand = function(self)
		local top = TopName()
		if top ~= nil and EVAL[top] == true then
			self:stoptweening():sleep(DELAY):queuecommand("Decide")
		elseif top ~= nil and LOGOUT[top] == true then
			self:stoptweening()
			Decide("ログアウト画面")
		elseif top ~= nil and CARRY[top] == true then
			self:stoptweening()   -- 何もしない(鳴っていれば続く)
		else
			self:stoptweening()
			Stop("画面が " .. tostring(top))
		end
	end,
	DecideCommand = function(self) Decide("ScreenChanged") end,

	Def.Sound{ Name = "Music" },
}

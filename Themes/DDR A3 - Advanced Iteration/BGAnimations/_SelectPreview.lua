-- Shared theme: 0.4 uses ActorSound; 0.5 resumes native preview with the original EXE and safe texture Load.
-- 系統: SelectPreview(play/stop/leave) -> 最新要求を次のUpdateで一度だけ適用。
-- ループは音声readerのLoopで行い、popup中やUIの更新停止中も末尾フェードを繰り返す。
local CACHE_SIZE = 16 -- ストリーミング音源のみ。全曲PCM展開／バックグラウンド再生はしない。
local PREVIEW_05_MODE = "engine" -- Resume trial with sprite-load-retain-v3; no ActorSound EXE patch.
local version = "unknown"
if type(ProductVersion) == "function" then
	local ok, value = pcall(ProductVersion)
	if ok then version = tostring(value) end
end
local USE_ENGINE = version:match("^0%.5") ~= nil and PREVIEW_05_MODE == "engine"
local MODE = USE_ENGINE and "engine-PlayMusicPart-trial-v2"
    or (version:match("^0%.5") and "actor-stream-patched-05-v2" or "actor-stream-shared-v1")
local TRACE = false
local DEFAULT_LENGTH = 15
local HOST = "ScreenSelectLevel"
local ALLOWED = { ScreenSelectLevel = true, ScreenSortList = true,
	ScreenPlayerOptions = true, ScreenPlayerOptionsDan = true }
local P = { sources = {}, active = nil, pending = nil, serial = 0, clock = 0, token = nil, leaving = false }

local function T(s) if TRACE then Trace("[SelectPreview][" .. MODE .. "] " .. tostring(s)) end end
local function TopName()
	local top = SCREENMAN:GetTopScreen()
	return top and top:GetName() or nil
end
local function Suppressed()
	if type(GalaxySuppressSongPreview) ~= "function" then return false end
	local ok, v = pcall(GalaxySuppressSongPreview)
	return ok and v == true
end
local function BGM(op) MESSAGEMAN:Broadcast("SelectBGM", { op = op, who = HOST }) end
local function StopActive(why)
	SELECT_PREVIEW_CLOCK = nil -- 表示専用。音声readerの位置getterは使わない。
	local e = P.active
	if not e then return end
	if USE_ENGINE then
		T("stop-begin id=" .. tostring(e.id) .. " reason=" .. tostring(why))
		SOUND:StopMusic()
		T("stop-return id=" .. tostring(e.id))
	else
		T("stop-begin actor=" .. tostring(e.name) .. " reason=" .. tostring(why))
		e.actor:stop()
		T("stop-return actor=" .. tostring(e.name))
	end
	e.started = false
	P.active = nil
	T("停止 " .. tostring(why))
end
local function Cancel(why)
	P.pending = nil
	P.leaving = false
	StopActive(why)
end
local function PathKey(path)
	return string.lower(path:gsub("\\", "/"))
end
local function Number(v, fallback)
	v = tonumber(v)
	if not v or v ~= v or v == math.huge or v == -math.huge then return fallback end
	return v
end
local function Request(p)
	if type(p.path) ~= "string" or p.path == "" then return nil end
	local start = math.max(0, Number(p.start, 0))
	local length = Number(p.length, DEFAULT_LENGTH)
	local fade = math.max(0, Number(p.fadeOut, 1.5))
	return { path = p.path, start = start, length = length, fadeOut = fade,
		songDir = p.songDir, token = p.token,
		key = string.format("%s|%.6f|%.6f|%.6f", PathKey(p.path), start, length, fade) }
end
local function StillSelected(q)
	local song = GAMESTATE:GetCurrentSong()
	return song and type(q.songDir) == "string" and song:GetSongDir() == q.songDir
end
local function Acquire(self, path)
	P.clock = P.clock + 1
	local key = PathKey(path)
	for _, e in ipairs(P.sources) do
		if e.pathKey == key then e.used = P.clock; return e, true end
	end
	if not FILEMAN:DoesFileExist(path) then error("音源がありません " .. path) end
	if #P.sources >= CACHE_SIZE then
		local victim = 1
		for i = 2, #P.sources do if P.sources[i].used < P.sources[victim].used then victim = i end end
		local e = P.sources[victim]
		e.actor:stop()
		self:RemoveChild(e.name)
		table.remove(P.sources, victim)
	end
	P.serial = P.serial + 1
	local name = "PreviewSource" .. P.serial
	SELECT_PREVIEW_BUILD = { Name = name, Path = path }
	local ok, err = pcall(function() self:AddChildFromPath(THEME:GetPathB("", "_PreviewStream.lua")) end)
	SELECT_PREVIEW_BUILD = nil
	if not ok then pcall(function() self:RemoveChild(name) end); error(err) end
	local actor = self:GetChild(name)
	if not actor then error("[SelectPreview] 音声アクターを取得できません " .. name) end
	local e = { actor = actor, name = name, pathKey = key, used = P.clock, started = false }
	P.sources[#P.sources + 1] = e
	T("読込 " .. path)
	return e, false
end
local function ApplyActor(self)
	local q = P.pending
	if not q then return end
	-- popupの決定済みソートはホストが新しいフォーカスを確定するまで保留。
	if TopName() == "ScreenSortList" and LEVEL_SORT_CHANGE ~= nil then return end
	P.pending = nil
	if not StillSelected(q) then BGM("resume"); return end
	local ok, err = pcall(function()
		local e, hit = Acquire(self, q.path)
		local sound = e.actor:get()
		-- 長さは同じreaderの再訪で変わらない。再生のたびに問い合わせない。
		local total = e.total or Number(sound:get_length(), -1)
		if total <= 0 then error("音源を読み込めません " .. q.path) end
		e.total = total
		local start = q.start < total and q.start or 0
		local length = q.length > 0 and math.min(q.length, total - start) or total - start
		if length <= 0 then error("試聴区間が空です " .. q.path) end
		e.actor:stop() -- 再playやキャッシュ再利用でも音声のコピーを作らせない。
		local fade = math.min(q.fadeOut, length)
		if e.start ~= start or e.length ~= length or e.fade ~= fade then
			sound:SetParam("StartSecond", start)
			sound:SetParam("LengthSeconds", length)
			sound:SetParam("FadeInSeconds", 0)
			sound:SetParam("FadeSeconds", fade)
			sound:SetParam("Volume", 1)
			e.start, e.length, e.fade = start, length, fade
		end
		BGM("suspend")
		e.actor:play()
		e.started, e.key = true, q.key
		P.active = e
		-- 0.4.19のStartPlayingもApplyParamsを呼び、既定のStopを当て直す。
		-- playの直後にreaderのモードだけを変更。以後SetParamは呼ばない。
		if sound:SetProperty("Loop", 1) ~= true then error("Loopを適用できません " .. q.path) end
		SELECT_PREVIEW_CLOCK = { songDir = q.songDir, start = start, length = length,
			startedAt = GetTimeSinceStart() }
		T(string.format("再生要求 start=%.3f length=%.3f fade=%.3f loop=true cache=%s %s", start, length, fade, hit and "hit" or "miss", q.path))
	end)
	if not ok then
		StopActive("再生失敗")
		BGM("resume")
		T("再生失敗 " .. tostring(err))
	end
end

local function ApplyEngine(self)
	local q = P.pending
	if not q then return end
	if TopName() == "ScreenSortList" and LEVEL_SORT_CHANGE ~= nil then return end
	P.pending = nil
	if not StillSelected(q) then BGM("resume"); return end
	if not FILEMAN:DoesFileExist(q.path) then
		T("音源なし " .. q.path); BGM("resume"); return
	end
	local length = q.length > 0 and q.length or DEFAULT_LENGTH
	local fade = math.min(q.fadeOut, length)
	P.serial = P.serial + 1
	local id = P.serial
	BGM("suspend")
	T(string.format("play-begin id=%d token=%s screen=%s start=%.3f length=%.3f fade=%.3f loop=true path=%s",
		id, tostring(q.token), tostring(TopName()), q.start, length, fade, q.path))
	-- pcallはLuaエラーのみを扱う。ネイティブのアクセス違反は捕捉できない。
	local ok, err = pcall(function()
		SOUND:PlayMusicPart(q.path, q.start, length, 0, fade, true)
	end)
	if not ok then
		T("play-error id=" .. id .. " " .. tostring(err)); BGM("resume"); return
	end
	P.active = { started = true, key = q.key, id = id }
	SELECT_PREVIEW_CLOCK = { songDir = q.songDir, start = q.start, length = length,
		startedAt = GetTimeSinceStart() }
	T(string.format("play-return id=%d; asynchronous request, not playback confirmation", id))
end

local function Apply(self)
	if USE_ENGINE then ApplyEngine(self) else ApplyActor(self) end
end

return Def.ActorFrame{
	Name = "SelectPreviewPlayer",
	InitCommand = function(self)
		SELECT_PREVIEW_CLOCK = nil
		SELECT_PREVIEW_READY = true
		if type(OFCompatLogIdentity) == "function" then OFCompatLogIdentity() end
		if USE_ENGINE and type(DDRSyncPreviewVolume) == "function" then DDRSyncPreviewVolume("preview-init") end
		self:SetUpdateFunction(function(actor, dt)
			if not P.pending and not P.active then return end
			if not ALLOWED[TopName() or ""] then Cancel("選曲系画面を退出"); return end
			if Suppressed() then Cancel("GALAXY抑制"); BGM("resume"); return end
			if not P.leaving then Apply(actor) end
		end)
		T("初期化 version=" .. version .. " mode=" .. MODE .. " cache=" .. CACHE_SIZE)
	end,
	-- Preference change broadcasts are synchronous during native option export.
	-- ScreenOptionsMaster then refreshes the sound mix groups from these values.
	SoundVolumeChangedMessageCommand = function()
		if USE_ENGINE and type(DDRSyncPreviewVolume) == "function" then DDRSyncPreviewVolume("SoundVolumeChanged") end
	end,
	SongPreviewVolumeChangedMessageCommand = function()
		if USE_ENGINE and type(DDRSyncPreviewVolume) == "function" then DDRSyncPreviewVolume("SongPreviewVolumeChanged") end
	end,
	SelectPreviewMessageCommand = function(self, p)
		if type(p) ~= "table" or p.who ~= HOST then return end
		if p.op == "play" then
			if type(p.token) == "number" and type(P.token) == "number" and p.token < P.token then return end
			if not ALLOWED[TopName() or ""] or Suppressed() then Cancel("抑制"); BGM("resume"); return end
			local q = Request(p)
			if not q then Cancel("音源なし"); BGM("resume"); return end
			P.token, P.leaving = p.token, false
			if P.active and P.active.started and P.active.key == q.key then P.pending = nil; return end
			StopActive("フォーカス変更")
			P.pending = q -- 同一フレームの複数入力は最後の曲だけ。待ち時間は付けない。
		elseif p.token == nil or p.token == P.token then
			if p.op == "stop" then Cancel("フォーカスを離れた")
			elseif p.op == "leave" then
				P.pending, P.leaving = nil, true -- 決定演出中は継続、実際の画面退出で止める。
			end
		end
	end,
	ScreenChangedMessageCommand = function(self)
		if not ALLOWED[TopName() or ""] then Cancel("ScreenChanged") end
	end,
	OffCommand = function(self)
		Cancel("テーマ終了")
		self:SetUpdateFunction(nil)
		for _, e in ipairs(P.sources) do e.actor:stop() end
		P.sources = {}
		SELECT_PREVIEW_READY = false
	end,
}

--Thank you for using this project.
--Please consider all the effort that has been made, so remember to play fair.
--Enjoy! See you later alligator.
--Author: Enciso0720
--Last Update: 20220126

------- CHARACTER BPM SYNC -------

-- BPM Sync の調整値。低速側は従来のまま(この値は本テーマで詰めたもので、Legacy の 0.004 とは違う)。
-- 高速側は Legacy から移植した(B-10。2026-09-14)。
-- IMPORTANT: **Legacy の書き順では `>= 400` の枝に絶対に到達しない**(先に `>= 250` が真になる)。
-- こちらは 400 以上を先に見て 1.2 で頭打ちにしてある。
-- 250 で 1.0、400 で 1.2 と連続する(`(1/750)*400 + 2/3 = 1.2`)。
local SYNC_SLOW_BPM   = 130          -- これ以下で減速
local SYNC_SLOW_A     = 0.00388      -- 減速の傾き
local SYNC_SLOW_B     = 0.400        -- 減速の切片
local SYNC_FAST_BPM   = 250          -- これ以上で加速
local SYNC_FAST_A     = 1/750        -- 加速の傾き
local SYNC_FAST_B     = 2/3          -- 加速の切片
local SYNC_CAP_BPM    = 400          -- これ以上は頭打ち
local SYNC_CAP_RATE   = 1.2

-- 曲ごとに 1 回だけ求める値(2026-10-30)。以前は毎フレーム、設定ファイルの読み込み・動画ファイル 8 種の存在確認・
-- DanceStages の一覧(VideoStage → DSLoader)を引いていた(1 フレーム約 1.2〜1.4ms。[UpdateProbe] で計測)。
-- 曲が替わったら(コースの曲替わりも)求め直す。画面訪問ごとのリセットは AnimateCommand で。
local cacheKey, cacheSync, cacheVideoStage = nil, nil, nil
local function ResetSongFlags() cacheKey, cacheSync, cacheVideoStage = nil, nil, nil end
local function SongFlags()
	local song = GAMESTATE:GetCurrentSong()
	local key = song and song:GetSongDir() or cacheKey   -- 曲の切り替わり際の nil では前の値を使う
	if cacheSync == nil or key ~= cacheKey then
		cacheKey = key
		cacheSync = (GetUserPref("CharacterSync") == "BPM Sync")
		cacheVideoStage = (_VERSION ~= 5.3 and HasVideo() and VideoStage()) and true or false
	end
	return cacheSync, cacheVideoStage
end

local function CharaAnimRate(self)
	local SPos = GAMESTATE:GetSongPosition()
	local mRate = GAMESTATE:GetSongOptionsObject("ModsLevel_Current"):MusicRate()
	local bpm = round(GAMESTATE:GetSongBPS() * 60 * mRate, 3)
	local spdRate = 1
	local bpmSync, videoStage = SongFlags()

	if bpmSync then
		if bpm <= SYNC_SLOW_BPM then
			spdRate = (SYNC_SLOW_A * bpm) + SYNC_SLOW_B
		elseif bpm >= SYNC_CAP_BPM then
			spdRate = SYNC_CAP_RATE
		elseif bpm >= SYNC_FAST_BPM then
			spdRate = (SYNC_FAST_A * bpm) + SYNC_FAST_B
		end
	end

	if videoStage then
		if not SPos:GetFreeze() and not SPos:GetDelay() then
			spdRate = spdRate
		else
			spdRate = 0.1
		end
	end
		
	self:SetUpdateRate(spdRate)
end

local t = Def.ActorFrame{};

------- READ SELECTED CHARACTER -------
local CharaRandom = GetAllCharacterNames()
table.remove(CharaRandom,IndexKey(CharaRandom,"Random"))
table.remove(CharaRandom,IndexKey(CharaRandom,"None"))

for pn in ivalues(GAMESTATE:GetEnabledPlayers()) do
    if CharacterReadPref(pn) == "Random" then
        WritePrefToFile("CharaRandom"..pn,CharaRandom[math.random(#CharaRandom)]);
    end
end


for pn in ivalues(GAMESTATE:GetEnabledPlayers()) do
	if not GAMESTATE:IsDemonstration() then
		if CharacterReadPref(pn) ~= "Random" then
			GAMESTATE:SetCharacter(pn,CharacterReadPref(pn))
		else
			GAMESTATE:SetCharacter(pn,GetUserPref("CharaRandom"..pn))
		end
	else
		GAMESTATE:SetCharacter(pn,CharaRandom[math.random(#CharaRandom)])
	end
end

------- CHARACTER ORDER -------

Listed = {
	GAMESTATE:GetCharacter(PLAYER_1):GetDisplayName(),
	GAMESTATE:GetCharacter(PLAYER_2):GetDisplayName(),
	GetUserPref("Mate1"),
	GetUserPref("Mate2"),
	GetUserPref("Mate3"),
}

	if (GAMESTATE:IsPlayerEnabled(PLAYER_1)) and (not BothPlayersEnabled()) then
		table.remove(Listed,2)
	elseif (GAMESTATE:IsPlayerEnabled(PLAYER_2)) and (not BothPlayersEnabled()) then
		table.remove(Listed,1)
	end
	
	for i=1,#Listed do
		for i=1,#Listed do
			if Listed[i] == "None" then
				table.remove(Listed,IndexKey(Listed,"None"))
			end
			if Listed[i] == "Random" then
				local CharaRandom = GetAllCharacterNames()
				table.remove(CharaRandom,IndexKey(CharaRandom,"Random"))
				table.remove(CharaRandom,IndexKey(CharaRandom,"None"))
				Listed[i]=CharaRandom[math.random(#CharaRandom)]
			end
		end
	end

------- GENDER AND SIZE CHECK -------

function CharacterInfoo(Chara,Read)
	local CharaCfg = "/Characters/"..Chara.."/character.ini";
	local Info = Config.Load(Read,CharaCfg)
	return Info
end

function NewChara(Chara)
	if CharacterInfoo("Size",Chara) ~= nil then
		return true
	else
		return false
	end
end

Gender = {}
Size = {}

for i=1,#Listed do
	Gender[i]=CharacterInfoo(Listed[i],"Genre")
	Size[i]=CharacterInfoo(Listed[i],"Size")
end

------- DANCEROUTINES-------

t[#t+1] = LoadActor("/Characters/DanceRepo/DRoutines.lua")

------- CHARACTER POSITION -------

if #Listed == 1 then
	PositionX={0}
	PositionZ={0}
elseif #Listed == 2 then
	PositionX={7,-7}
	PositionZ={0,0}
elseif #Listed == 3 and BothPlayersEnabled() then
	PositionX={10,-10,0}
	PositionZ={-2,-2,6}
elseif #Listed == 3 and not BothPlayersEnabled() then
	PositionX={0,10,-10}
	PositionZ={-2,6,6}
elseif #Listed == 4 then
	PositionX={7,-7,15,-15}
	PositionZ={-2,-2,9,9}
elseif #Listed == 5 then
	PositionX={8,-8,17,0,-17}
	PositionZ={-2,-2,9,9,9}
end

------- ... JUST BECAUSE XD -------

-- IMPORTANT: `MotionsLenght` に載っていないモーションだと `IndexKey` が nil を返し、
-- `nil + 1` でここが落ちる(B-10 で Legacy から移植した保護)。落ちたら 0 扱い。
local function GetMotionLength()
	local ok, v = pcall(function()
		local index = IndexKey(MotionsLenght, Motion)
		if index == nil then return nil end
		return MotionsLenght[index + 1]
	end)
	if ok then return v end
	Trace("[Characters] モーションの長さが取れません motion=" .. tostring(Motion))
	return nil
end

local SongLength = GAMESTATE:GetCurrentSong():MusicLengthSeconds()
local MotionLength = GetMotionLength()
if MotionLength ~= nil and (MotionLength-2) > SongLength then
	Delta = MotionLength - SongLength
	Position=(math.random(0,Delta)/math.random(1,3))
else
	Position = 0
end

------- MODEL LOAD -------

for i=1,#Listed do

	-- IMPORTANT: **`Size` が 0 のキャラは影を出さない**(B-10。2026-09-14)。
	-- Legacy は `None.txt` を読ませているが、① **判定の順序が逆で 0 の枝に到達しない**
	-- (先に `<= 0.5` が真になる)② **`/Characters/DanceRepo/Shadow/None.txt` は存在しない**
	-- (存在しないモデルを指すと起動が止まる)。そこでアクターごと出さない形にした。
	local charSize = tonumber(CharacterInfoo(Listed[i],"Size")) or 1
	local ShadowVisible = (charSize > 0)
	if charSize <= 0.5 then
		ShadowModel = "Model_Small.txt"
	else
		ShadowModel = "Model.txt"
	end

	t[#t + 1] =	Def.ActorFrame {
		OnCommand = function(self)
			self:queuecommand('Animate')
		end,
		AnimateCommand = function(self)
			ResetSongFlags()
			self:SetUpdateFunction(CharaAnimRate)
		end,
		Def.Model {
			Meshes="/Characters/"..Listed[i].."/model.txt",
			Materials="/Characters/"..Listed[i].."/model.txt",
			Bones="/Characters/DanceRepo/"..Gender[i].." "..Motion..".txt",
				OnCommand=function(self)
					self:cullmode("CullMode_None")
						:zoom(Size[i])
						:x(PositionX[i]):z(PositionZ[i])
						:position(Position)
				end,
		};
		Def.Model {
			Condition=ShadowVisible,
			Meshes="/Characters/DanceRepo/Shadow/"..ShadowModel,
			Materials="/Characters/DanceRepo/Shadow/Model.txt",
			Bones="/Characters/DanceRepo/Shadow/Dance/"..Gender[i].." "..Motion..".txt",
				OnCommand=function(self)
					self:cullmode("CullMode_None")
						:zoom(Size[i])
						:x(PositionX[i]):z(PositionZ[i])
						:position(Position)
				end,
		};
	}

end

return t;
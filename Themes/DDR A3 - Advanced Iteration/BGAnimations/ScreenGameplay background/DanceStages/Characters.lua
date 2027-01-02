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

local extra = ...
local t = Def.ActorFrame{}
local motions=DDRCharacterMotions
local function info(name,key)
    if not motions.Name(name) then return nil end
    local ok,value=pcall(Config.Load,key,"/Characters/"..name.."/character.ini")
    if ok then return value end
end
function CharacterInfoo(name,key) return info(name,key) end
function NewChara(name) return info(name,"Size")~=nil end
local function modelExists(name)
    return motions.Name(name) and FILEMAN:DoesFileExist("/Characters/"..name.."/model.txt") and FILEMAN:DoesFileExist("/Characters/"..name.."/character.ini")
end
local randomNames={}
for _,name in ipairs(GetAllCharacterNames() or {}) do
    if name~="None" and name~="Random" and modelExists(name) then randomNames[#randomNames+1]=name end
end
local function randomCharacter() if #randomNames>0 then return randomNames[math.random(#randomNames)] end end
local requested,randomMate={},{}
local players=GAMESTATE:GetEnabledPlayers()
for _,pn in ipairs(players) do
    local name=GAMESTATE:IsDemonstration() and "Random" or CharacterReadPref(pn)
    if name=="Random" then
        name=randomCharacter()
        if name then WritePrefToFile("CharaRandom"..pn,name) end
    end
    if modelExists(name) then
        pcall(function() GAMESTATE:SetCharacter(pn,name) end)
        requested[#requested+1]=name
    end
end
-- The dedicated pair may re-draw a random extra, never a player's choice.
local solo=#players==1 and #requested==1
if not GAMESTATE:IsDemonstration() then
    for i=1,3 do
        local name=GetUserPref("Mate"..i)
        if name=="Random" then
            name=randomCharacter()
            if solo and name then randomMate[#requested+1]=true end
        end
        if name and name~="None" then requested[#requested+1]=name end
    end
end
Listed,Gender,Size={},{},{}
local randomSecond
for index,name in ipairs(requested) do
    local gender=info(name,"Genre");local size=tonumber(info(name,"Size"))
    if modelExists(name) and motions.Materials("/Characters/"..name.."/model.txt") and (gender=="F" or gender=="M" or gender=="R") and size and size==size and size>0 and size<math.huge then
        Listed[#Listed+1]=name;Gender[#Gender+1]=gender;Size[#Size+1]=size
        if #Listed==2 then randomSecond=randomMate[index] end
    end
end
if #Listed==0 then return t end

-- A distribution's selector may request a motion missing from an incomplete
-- install. Its Lua runs protected; native Models are built only after resolution.
Motion,MotionsLenght="",{}
-- SongDance uses song seconds directly. It needs the validated cast but no
-- stock routine, random start position, or second BPM / freeze controller.
if type(extra)=="table" and extra.dedicated then
    local cast={}
    for i,name in ipairs(Listed) do
        cast[i]={name=name,gender=Gender[i],size=Size[i]}
    end
    if randomSecond then cast[2].randomMate=true end
    local ok,rig,label=pcall(extra.build,cast)
    if ok and rig and type(extra.pair)=="table" and #extra.pair==2 then
        Motion=label
        Listed,Gender,Size={},{},{}
        for i,c in ipairs(extra.pair) do
            Listed[i]=c.name;Gender[i]=c.gender;Size[i]=c.size
        end
        t[#t+1]=rig
        return t
    end
    if not ok then Trace("[SongDance] stock dance: "..tostring(rig)) end
    extra.pair=nil
    extra=nil
end
if FILEMAN:DoesFileExist("/Characters/DanceRepo/DRoutines.lua") then
    pcall(function()
        local chunk=assert(loadfile("/Characters/DanceRepo/DRoutines.lua"));chunk()
    end)
end
local selected=motions.Select(Gender,Motion)
local characters={}
for i,name in ipairs(Listed) do
    local choice=selected[i]
    if choice then
        characters[#characters+1]={name=name,gender=Gender[i],size=Size[i],motion=choice}
    end
end
if #characters==0 then return t end
local count=#characters
local x,z
if count==1 then x,z={0},{0}
elseif count==2 then x,z={7,-7},{0,0}
elseif count==3 and BothPlayersEnabled() then x,z={10,-10,0},{-2,-2,6}
elseif count==3 then x,z={0,10,-10},{-2,6,6}
elseif count==4 then x,z={7,-7,15,-15},{-2,-2,9,9}
else x,z={8,-8,17,0,-17},{-2,6,6,9,9} end
-- Resolve the existing cast first, including the original motion fallback.
-- The entire cast shares a clock below the usual BPM / freeze controller.
if type(extra)=="table" and extra.build and #characters==#Listed then
    local ok,rig,label=pcall(extra.build,characters,x,z)
    if ok and rig then
        Motion=label
        t[#t+1]=Def.ActorFrame{
            OnCommand=function(self) ResetSongFlags();self:SetUpdateFunction(CharaAnimRate) end,
            rig
        }
        return t
    elseif not ok then Trace("[GenericDance] stock dance: "..tostring(rig)) end
end
for i,character in ipairs(characters) do
    local c=character;local slot=i
    local duration
    if type(MotionsLenght)=="table" then
        for j=1,#MotionsLenght,2 do if MotionsLenght[j]==c.motion.name then duration=tonumber(MotionsLenght[j+1]);break end end
    end
    local song=GAMESTATE:GetCurrentSong();local length=song and song:MusicLengthSeconds() or 0
    local position=duration and duration-2>length and math.random(0,math.floor(duration-length))/math.random(1,3) or 0
    local function pose(self)
        self:cullmode("CullMode_None"):zoom(c.size):x(x[slot]):z(z[slot]):position(position)
    end
    local frame=Def.ActorFrame{
        OnCommand=function(self) ResetSongFlags();self:SetUpdateFunction(CharaAnimRate) end,
        Def.Model{Meshes="/Characters/"..c.name.."/model.txt",Materials="/Characters/"..c.name.."/model.txt",Bones=c.motion.path,OnCommand=pose},
    }
    local shadow=motions.Shadow(c.gender,c.motion.name,c.size<=.5)
    if shadow then frame[#frame+1]=Def.Model{Meshes=shadow.mesh,Materials=shadow.materials,Bones=shadow.bones,OnCommand=pose} end
    t[#t+1]=frame
end
return t

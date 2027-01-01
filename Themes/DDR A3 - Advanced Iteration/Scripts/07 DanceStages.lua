--Thank you for using this project.
--Please consider all the effort that has been made, so remember to play fair.
--Enjoy! See you later alligator.
--Author: Enciso0720
--Last Update: 20220126

-- A missing value must behave the same before opening SYSTEM SETTINGS.
if ReadPrefFromFile("RMStage") == nil then WritePrefToFile("RMStage", "Random Movies") end

function HasAnyCharacters(pn)
	local character=GAMESTATE:GetCharacter(pn)
	return GAMESTATE:IsPlayerEnabled(pn) and character and character:GetDisplayName() ~= "default"
end

function AnyoneHasChar()
	return (HasAnyCharacters(PLAYER_1) or HasAnyCharacters(PLAYER_2))
end

function BothPlayersEnabled()
	return GAMESTATE:IsPlayerEnabled(PLAYER_1) and GAMESTATE:IsPlayerEnabled(PLAYER_2)
end

function DancerMateEnabled()
	if GAMESTATE:IsPlayerEnabled(PLAYER_1) and GetUserPref("DancerMate") ~= "None" then
		return true
	else
		return false
	end
end

function gFOV()
	if THEME:GetMetric("Common", "ScreenHeight") >= 480 then
		return 88.8
	elseif THEME:GetMetric("Common", "ScreenHeight") >= 720 then
		return 90
	elseif THEME:GetMetric("Common", "ScreenHeight") >= 1080 then
		return 91.3
	end
end

function ResetCamera()
    return Camera:fov(gFOV()):rotationy(180):rotationx(0):rotationz(0):Center():z(WideScale(300,400)):addy(10):stopeffect()
end

DEDICHAR = {};

function DEDICHAR:SetTimingData()
	setenv("song", 	GAMESTATE:GetCurrentSong() )
	setenv("start", getenv("song"):GetFirstBeat() )
	setenv("now",	GAMESTATE:GetSongBeat() )
end

Config = {};

function Config.Load(key,file)
	if not FILEMAN:DoesFileExist(file) then return false end
	
	local Container = {}

	local configfile = RageFileUtil.CreateRageFile()
	configfile:Open(file, 1)
	
	local configcontent = configfile:Read()
	
	configfile:Close()
	configfile:destroy()
	
	for line in string.gmatch(configcontent.."\n", "(.-)\n") do
		for KeyVal, Val in string.gmatch(line, "(.-)=(.+)") do
			if key == KeyVal then return Val end
		end		
	end
end


function SlowMotion(self)
	local SPos = GAMESTATE:GetSongPosition()
	
	if not SPos:GetFreeze() and not SPos:GetDelay() then
		self:SetUpdateRate(1)
	else
		self:SetUpdateRate(0.1)
	end
end

function setenv(name,value) GAMESTATE:Env()[name] = value end
function getenv(name) return GAMESTATE:Env()[name] end

-- いま流れている曲を nil 安全に取る(B-11。2026-09-14 に Legacy から移植)。
-- IMPORTANT: **`DanceStageSong` という名前は使えない。** `Scripts/07 StagesManager.lua` が
-- 同名のグローバル(曲名 -> DanceStage 名の対応表。1467 行)を持っており、
-- **後から読まれる StagesManager が勝つ**。実際にこれで `HasVideo()` が
-- ステージ名の文字列を掴んで `GetMusicPath` が nil になり、**動画付きの曲の背景が真っ暗**になった
-- (2026-09-14 に踏んだ)。
-- IMPORTANT: **`GAMESTATE:GetCurrentSong()` を直に呼ばないこと。** コース中は曲の切り替わり際に
-- nil を返すことがあり、`HasVideo()` は **`Characters.lua` の毎フレーム処理から呼ばれている**ので、
-- 1 フレームでも nil を踏むと `attempt to index a nil value` でキャラの更新が死ぬ。
--   ① `GetSong()`(`Scripts/09 Gameplay.lua`。コースは Trail から引く)
--   ② それも nil ならコースのエントリから(Legacy と同じ「遊んだ曲数」で引く)
-- IMPORTANT: Legacy はここで **`GetCurrentCourse():GetCourseEntries()[i]:GetSong()`** を使うが、
-- 添字が範囲外だと落ちるので必ず件数を見てから引く。
function DanceStageCurSong()
	-- コースで曲ごとにステージを読み直すとき(DanceStagePlanFor / ScreenGameplay background)は、
	-- 読み直す対象の曲をここで返す(2026-09-26)
	if DANCESTAGE_SONG_OVERRIDE then return DANCESTAGE_SONG_OVERRIDE end
	local song = nil
	if type(GetSong) == "function" then
		local ok, v = pcall(GetSong)
		if ok then song = v end
	end
	if song then return song end

	song = GAMESTATE:GetCurrentSong()
	if song then return song end

	local ok, v = pcall(function()
		local course = GAMESTATE:GetCurrentCourse()
		if not course then return nil end
		local entries = course:GetCourseEntries()
		if not entries or #entries == 0 then return nil end
		local played = #STATSMAN:GetCurStageStats():GetPlayedSongs()
		local i = (played > 0) and played or 1
		if i > #entries then i = #entries end
		return entries[i]:GetSong()
	end)
	if ok then return v end
	return nil
end

local auditedBackground
function HasVideo()
	local song = DanceStageCurSong()
	if not song then return false end

	VideoFileType = {"mp4","avi","mov","m2ts","m2v","wmv","mpg","mpeg"}
	Z=0
	for i=1,#VideoFileType do
		if FILEMAN:DoesFileExist(song:GetMusicPath():sub(1, -4)..VideoFileType[i]) then
			Z=Z+1
		end
	end
	if Z > 0 then
		-- A broken X3 movie must not be retried by the fallback stage's monitors.
		local row = A3StagePresentation(song)
		if row and row.kind=="movie" and row.stage=="(X2) MOVIE BLACK" then
			return auditedBackground(song,row)~="stage"
		end
		return true
	end
	-- MOVIE WHITE uses the global VideoTexture when its own exact lookup
	-- misses. Supply the audited alias before the loader builds its screens.
	local alias = A3StageMovieAlias(song)
	if alias then VideoTexture = alias return true end
	return false
end

function PotentialModSong()
	local song = DanceStageCurSong()
	if not song then return false end

	local folder = FILEMAN:GetDirListing(song:GetSongDir(),false,false)
	local bgchanges = song:GetBGChanges()
	local attacks = song:HasAttacks()

	for i=1,#folder do
		if string.match(folder[i],"lua") or (#bgchanges>2) or attacks then
			return true
		end
	end
	return false
end

------------------------


function IndexKey(tab,el)
	for index, value in pairs(tab) do
	    if value == el then
	        return index
	    end
	end
end

function Contains(list, x)
	for _, v in pairs(list) do
		if v == x then return true end
	end
	return false
end

function SortList(list1,list2,value)
    for index, x in pairs(list1) do
        if string.match(x,value) then
            table.insert(list2,list1[index])
        end
    end
end

function ReFillList(list1,list2)
    for index, x in pairs(list1) do
        if not Contains(list2,list1[index]) then
            table.insert(list2,#list2+1,list1[index])
        end
    end
end

function GetAllCharacterNames()
    local chars = {}
    local _chars = FILEMAN:GetDirListing("/Characters/", true, false)
    SortList(_chars,chars,"%(A%)")
    SortList(_chars,chars,"%(X2%)")
    SortList(_chars,chars,"%(X%)")
    SortList(_chars,chars,"%(SN2%)")
    SortList(_chars,chars,"%(SN%)")
    SortList(_chars,chars,"%(PiX%)")
    SortList(_chars,chars,"%[PiX%]")
    SortList(_chars,chars,"%(X3%)")
    SortList(_chars,chars,"%[JB%]")
    SortList(_chars,chars,"%(JB%)")
    SortList(_chars,chars,"%[DW%]")
    SortList(_chars,chars,"%(DW%)")
	SortList(_chars,chars,"%[DDR%]")
	SortList(_chars,chars,"%(DDR%)")
	SortList(_chars,chars,"%[DDRII%]")
	SortList(_chars,chars,"%(DDRII%)")
    SortList(_chars,chars,"%[HP4%]")
    SortList(_chars,chars,"%(HP4%)")
    SortList(_chars,chars,"%[HP3%]")
    SortList(_chars,chars,"%(HP3%)")
    SortList(_chars,chars,"%[HP2%]")
    SortList(_chars,chars,"%(HP2%)")
    SortList(_chars,chars,"%[HP1%]")
    SortList(_chars,chars,"%(HP1%)")
    SortList(_chars,chars,"%(5th%)")
    SortList(_chars,chars,"%(4th%)")
    SortList(_chars,chars,"%(3rd%)")
    SortList(_chars,chars,"%(2nd%)")
    SortList(_chars,chars,"%(1st%)")
    ReFillList(_chars,chars)
    for i=#chars,1,-1 do
        local name=chars[i]
        if name=="DanceRepo" or name=="default" or name=="None" or not FILEMAN:DoesFileExist("/Characters/"..name.."/character.ini") then table.remove(chars,i) end
    end
    table.insert(chars,1,"Random")
    table.insert(chars,"None") -- Keep the saved value; display NONE at the right end.
    return chars
end

function SelectCharacter()
	local choiceList = GetAllCharacterNames()
	local t = {
		Name = "Characters";
		LayoutType = "ShowAllInRow";
		SelectType = "SelectOne";
		OneChoiceForAllPlayers = false;
		ExportOnChange = true;
		Choices = choiceList;

		LoadSelections = 
		function(self, list, pn)
			if GetUserPref("SelectCharacter"..pn) == nil or tonumber(GetUserPref("SelectCharacter"..pn)) then
				SetUserPref("SelectCharacter"..pn,"Random")
			end
			local Load=GetUserPref("SelectCharacter"..pn)
			list[IndexKey(choiceList,Load)]=true
		end;

		SaveSelections = 
		function(self, list, pn)
			for number=0,999 do
				if list[number] then
					WritePrefToFile("SelectCharacter"..pn,choiceList[number]);
					break;
				end;
			end;
		end;
	};        
setmetatable( t, t );
return t;
end;

function ResolveCharacterName(pn)
    return CharacterReadPref(pn)
end

function RandomCharacter(pn)
    if ResolveCharacterName(pn) == "Random" then
        ChoiceList = GetAllCharacterNames()
        table.remove(ChoiceList,IndexKey(ChoiceList,"default"))
        table.remove(ChoiceList,IndexKey(ChoiceList,"None"))
        setenv("ChoiceRandom"..pn,ChoiceList[math.random(#ChoiceList)])
    end
end


-- function RandomCharacter(pn)
	-- local CharaRandom = GetAllCharacterNames()
	-- table.remove(CharaRandom,IndexKey(CharaRandom,"Random"))
	-- table.remove(CharaRandom,IndexKey(CharaRandom,"None"))
	
	-- if GetUserPref("SelectCharacter"..pn) == "Random" then
        -- WritePrefToFile("CharaRandom"..pn,CharaRandom[math.random(#CharaRandom)]);
    -- end
-- end

-- ============================================================
-- 特殊曲のキャラクター固定(B-9。2026-09-14 に Legacy の判断へ合わせた)
--
-- IMPORTANT: **Replicant 系 10 曲と DDR MEGAMIX の固定はやめた**(ユーザー判断 A)。
-- Legacy が 2025/04/19 に **「本家 AC DDR ではどのキャラでも良い」**として外しており
-- (Legacy のソースにコメントが残っている)、現行はそれを移植する前の状態だったため。
-- **元に戻さないこと。** 戻すなら本家の一次情報を先に取ること。
--
-- IMPORTANT: **判定は表示タイトル**(`GetDisplayFullTitle`)。Legacy は**フォルダ名**
-- (`Basename(GetSongDir())`)だが、この環境の曲フォルダは `Lesson by DJ (Lua)` なので
-- フォルダ名では一致しない(言語別音声を `#FGCHANGES` の lua で鳴らす都合)。
--
-- IMPORTANT: **いま効くのはコンボのカットイン絵だけ**(`WhichRead(pn)` ->
-- `ScreenGameplay decorations/Cut-In/DanceStages/`)。**踊るキャラは変わらない**
-- (`Characters.lua` は `CharacterReadPref(pn)` だけで `SetCharacter` している)。
-- 下の `Character(pn)` は踊るキャラも固定できる関数だが**どこからも呼ばれていない**。
-- 踊るキャラまで固定したくなったら、Legacy と同じく `Characters.lua` の `Listed` を
-- `GAMESTATE:GetCharacter(pn):GetDisplayName()` から `Character(pn)` に替える。
--
-- IMPORTANT: ここに足すキャラは **`/Characters/<名前>/` が実在すること**を確かめる
-- (存在しない名前で `SetCharacter` するとハードエラー。→ docs/game-setting.md)。
-- ============================================================
SPECIAL_SONG_CHARS = {
	["HOW TO PLAY"]           = "(X) Disco",
	["HOW TO PLAY (English)"] = "(X) Disco",
	["Lesson by DJ"]          = "(A) Rage",
	["Yuni's Nocturnal Days"] = "(X2) Yuni",
}

function IsSpecialSong()
	return SpecialChar() ~= nil
end

function SpecialChar()
	local song = DanceStageCurSong()
	if not song then return nil end
	return SPECIAL_SONG_CHARS[song:GetDisplayFullTitle()]
end

-- コンボのカットイン絵に使うキャラ名。特殊曲なら固定キャラ、それ以外は
-- 選んだキャラ（踊るキャラと同じ解決。Random は Characters.lua が書いた CharaRandom<pn> を読む）。
-- IMPORTANT: **絶対に nil を返さないこと。** Cut-In が "/Characters/"..WhichRead(pn).."/Cut-In" と
-- 連結するので、nil だと attempt to concatenate で decorations ツリー全体が飛ぶ
-- （2026-09-15 に CutIns=On で UI 全消失。B-9 の書き換えでこの定義が消えていた）。
function WhichRead(pn)
	local c = SpecialChar()
	-- The single Lesson deck can now show a selected dancer. The underlay
	-- owns this per-screen selection and clears it on exit.
	local lesson = DDRCharacterMotions and DDRCharacterMotions.LessonCast
	if lesson and c and IsLessonByDJ() and not GuestHowToPlayArmed() then return lesson.name end
	if c then return c end
	c = ResolveCharacterName(pn)
	if c == "Random" then c = GetUserPref("CharaRandom" .. pn) end
	if type(c) ~= "string" or c == "" then c = "Random" end
	return c
end

-- 踊るキャラも特殊曲で固定したいとき用（現状どこからも呼ばれていない）。
-- Characters.lua の Listed をこれに替えると踊るキャラも変わる。
function Character(pn)
	return WhichRead(pn)
end

function GetAllDanceStagesNames()
    local DanceStagesList = {}
    local _DanceStagesList = {}
    for _,name in ipairs(FILEMAN:GetDirListing("/DanceStages/", true, false) or {}) do
        local key=name:lower()
        -- "default" contains engine configuration, not a playable stage.
        if key~="default" and key~="random" and key~="none" and key~="off" and key~="stagemovies"
            and FILEMAN:DoesFileExist("/DanceStages/"..name.."/LoaderA.lua") then
            _DanceStagesList[#_DanceStagesList+1]=name
        end
    end
    SortList(_DanceStagesList,DanceStagesList,"%(A%)")
    SortList(_DanceStagesList,DanceStagesList,"%(2014%)")
	SortList(_DanceStagesList,DanceStagesList,"%(X2%)")
    SortList(_DanceStagesList,DanceStagesList,"%(REPLICANT%)")
	SortList(_DanceStagesList,DanceStagesList,"%(X%)")
    SortList(_DanceStagesList,DanceStagesList,"%(SN%)")
    SortList(_DanceStagesList,DanceStagesList,"%(HP%)")
    SortList(_DanceStagesList,DanceStagesList,"%(HP2%)")
    SortList(_DanceStagesList,DanceStagesList,"%(HP3%)")
    SortList(_DanceStagesList,DanceStagesList,"%(HP4%)")
	SortList(_DanceStagesList,DanceStagesList,"%(DDR%)")
	SortList(_DanceStagesList,DanceStagesList,"%(HP5%)")
	SortList(_DanceStagesList,DanceStagesList,"%(DDRII%)")
    ReFillList(_DanceStagesList,DanceStagesList)
	table.insert(DanceStagesList,1,"DEFAULT")
    table.insert(DanceStagesList,2,"RANDOM")
    table.insert(DanceStagesList,"NONE")
    return DanceStagesList
end

function SelectDanceStage()
        local choiceListDS = GetAllDanceStagesNames()
        DANCESTAGE_NONE_CHOICE=#choiceListDS-1
        local t = {
            Name = "DanceStage";
            LayoutType = "ShowAllInRow";
            SelectType = "SelectOne";
            OneChoiceForAllPlayers = true;
            ExportOnChange = false;
            Choices = choiceListDS;

            LoadSelections = 
            function(self, list, pn)
				local DScfg = GetUserPref("SelectDanceStage") 
                if tostring(DScfg):upper()=="NONE" or tostring(DScfg):upper()=="OFF" then
                    DScfg="NONE";SetUserPref("SelectDanceStage",DScfg)
                end
                if DScfg == nil or tonumber(DScfg) or not IndexKey(choiceListDS,DScfg) then
                    SetUserPref("SelectDanceStage","DEFAULT")
                end
                local DSLoad=GetUserPref("SelectDanceStage")
                list[IndexKey(choiceListDS,DSLoad)]=true
            end;
    
            SaveSelections = 
            function(self, list, pn)
                for number=0,999 do
                    if list[number] then WritePrefToFile("SelectDanceStage",choiceListDS[number]);
                    end;
                end;
            end;
        };        
    setmetatable( t, t );
    return t;
end;


function BoomSync()
	local t = {
		Name = "BoomSync";
		LayoutType = "ShowAllInRow";
		SelectType = "SelectOne";
		OneChoiceForAllPlayers = true;
		ExportOnChange = false;
		Choices = {"Normal", "BPM Sync" };
		LoadSelections = 
		function(self, list, pn)
			if ReadPrefFromFile("BoomSync") ~= nil then
				if GetUserPref("BoomSync")=='Normal' then
					list[1] = true
				elseif GetUserPref("BoomSync")=='BPM Sync' then
					list[2] = true
				else
					list[1] = true
				end
			else
				WritePrefToFile("BoomSync",'Normal');
				list[1] = true;
			end;
		end;
		SaveSelections = function(self, list, pn)
			if list[1] then
				WritePrefToFile("BoomSync",'Normal');
			elseif list[2] then
				WritePrefToFile("BoomSync",'BPM Sync');
			else
				WritePrefToFile("BoomSync",'Normal');
			end;
		end;
	};
	setmetatable( t, t );
	return t;
end


function CharacterSync()
	local t = {
		Name = "CharacterSync";
		LayoutType = "ShowAllInRow";
		SelectType = "SelectOne";
		OneChoiceForAllPlayers = true;
		ExportOnChange = false;
		Choices = {"Normal", "BPM Sync" };
		LoadSelections = 
		function(self, list, pn)
			if ReadPrefFromFile("CharacterSync") ~= nil then
				if GetUserPref("CharacterSync")=='Normal' then
					list[1] = true
				elseif GetUserPref("CharacterSync")=='BPM Sync' then
					list[2] = true
				else
					list[1] = true
				end
			else
				WritePrefToFile("CharacterSync",'Normal');
				list[1] = true;
			end;
		end;
		SaveSelections = function(self, list, pn)
			if list[1] then
				WritePrefToFile("CharacterSync",'Normal');
			elseif list[2] then
				WritePrefToFile("CharacterSync",'BPM Sync');
			else
				WritePrefToFile("CharacterSync",'Normal');
			end;
		end;
	};
	setmetatable( t, t );
	return t;
end

-- The missing preference is the arcade policy. Standard keeps the previous movie priority.
local STAGE_MODE_PREF = "DanceStageMode"
local STAGE_MODES = {"STANDARD", "A3", "EXTENDED"}
local savedStageMode
local function requestedStageMode()
    local value = GetUserPref(STAGE_MODE_PREF) or savedStageMode
    if value=="STANDARD" or value=="EXTENDED" then return value end
    return "A3"
end

-- Keep the user's choice when the optional pack is absent. Only playback
-- falls back to A3, retaining assigned stages and the original SongDance.
local function hasSongExpansion()
    local root = "/Characters/DanceRepo/SongExpansion/"
    return FILEMAN:DoesFileExist(root.."Init.lua")
       and FILEMAN:DoesFileExist(root.."Config.lua")
       and FILEMAN:DoesFileExist(root.."Match.lua")
       and FILEMAN:DoesFileExist(root.."Catalog.lua")
end

function A3DanceStageMode()
    local mode = requestedStageMode()
    if mode=="EXTENDED" and not hasSongExpansion() then return "A3" end
    return mode
end

function OptionRowDanceStageMode()
    return {
        Name=STAGE_MODE_PREF, Choices=STAGE_MODES,
        LayoutType="ShowAllInRow", SelectType="SelectOne",
        OneChoiceForAllPlayers=true, ExportOnChange=false,
        LoadSelections=function(self,list)
            local current=requestedStageMode()
            for i,key in ipairs(STAGE_MODES) do list[i]=(key==current) end
        end,
        SaveSelections=function(self,list)
            for i,key in ipairs(STAGE_MODES) do
                if list[i] then
                    if WritePrefToFile(STAGE_MODE_PREF,key) then savedStageMode=key end
                    return
                end
            end
        end,
    }
end

-- Keep the existing DiscoStars.cfg values for older installs and the Manager.
local STAR_VALUES = {"Normal", "A few", "None"}
-- A newly written .cfg may not appear in OutFox's directory listing until restart.
local savedStarValue

local function StarDensityIndex()
    local value = GetUserPref("DiscoStars") or savedStarValue
    if value then
        value = value:match("^%s*(.-)%s*$"):lower()
        for index, name in ipairs(STAR_VALUES) do
            if value == name:lower() then return index end
        end
    end
    return 1
end

function A3DiscoStarDensity()
    return STAR_VALUES[StarDensityIndex()]
end

-- Both visible densities use the same two-part mesh on the verified OutFox build.
-- Keep the stock mesh when running another engine or an older stage pack.
function A3DiscoStarMesh(stage)
    local mesh = "Star.txt"
    if type(ProductFamily) == "function" and ProductFamily() == "OutFox"
        and type(ProductVersion) == "function" and ProductVersion() == "0.5-git-71b3e5ec00"
        and FILEMAN:DoesFileExist("/DanceStages/" .. stage .. "/Stars/StarTwo05.txt") then
        mesh = "StarTwo05.txt"
    end
    if Trace then Trace("[A3AI Stars] " .. stage .. " mesh=" .. mesh) end
    return mesh
end

function DiscoStars()
    return {
        Name = "DiscoStars",
        LayoutType = "ShowAllInRow",
        SelectType = "SelectOne",
        OneChoiceForAllPlayers = true,
        ExportOnChange = false,
        Choices = {"NORMAL", "LIGHT", "NONE"},
        LoadSelections = function(self, list, pn)
            list[StarDensityIndex()] = true
        end,
        SaveSelections = function(self, list, pn)
            for index, value in ipairs(STAR_VALUES) do
                if list[index] then
                    if WritePrefToFile("DiscoStars", value) then savedStarValue = value end
                    return
                end
            end
        end,
    }
end

local savedMonitor
function A3CaptureLight()
    local mode = GetUserPref("CaptureMonitor") or savedMonitor
    return mode and mode:upper():match("^%s*LIGHT%s*$") ~= nil or false
end

function OptionRowCaptureMonitor()
    return {
        Name = "CaptureMonitor",
        LayoutType = "ShowAllInRow",
        SelectType = "SelectOne",
        OneChoiceForAllPlayers = true,
        ExportOnChange = false,
        Choices = {"NORMAL", "LIGHT"},
        LoadSelections = function(self, list)
            list[A3CaptureLight() and 2 or 1] = true
        end,
        SaveSelections = function(self, list)
            local mode = list[2] and "LIGHT" or "NORMAL"
            if WritePrefToFile("CaptureMonitor", mode) then savedMonitor = mode end
        end,
    }
end

function RMStage()
	local t = {
		Name = "RMStage";
		LayoutType = "ShowAllInRow";
		SelectType = "SelectOne";
		OneChoiceForAllPlayers = true;
		ExportOnChange = false;
		Choices = {"Random Movies", "Jacket" };
		LoadSelections = 
		function(self, list, pn)
			if ReadPrefFromFile("RMStage") ~= nil then
				if GetUserPref("RMStage")=='Random Movies' then
					list[1] = true
				elseif GetUserPref("RMStage")=='Jacket' then
					list[2] = true
				else
					list[1] = true
				end
			else
				WritePrefToFile("RMStage",'Random Movies');
				list[1] = true;
			end;
		end;
		SaveSelections = function(self, list, pn)
			if list[1] then
				WritePrefToFile("RMStage",'Random Movies');
			elseif list[2] then
				WritePrefToFile("RMStage",'Jacket');
			else
				WritePrefToFile("RMStage",'Random Movies');
			end;
		end;
	};
	setmetatable( t, t );
	return t;
end

--------------------

function Mate1()
	local choiceList = GetAllCharacterNames()
	local t = {
		Name = "Mate1";
		LayoutType = "ShowAllInRow";
		SelectType = "SelectOne";
		OneChoiceForAllPlayers = true;
		ExportOnChange = false;
		Choices = choiceList;

		LoadSelections = 
		function(self, list, pn)
			if GetUserPref("Mate1") == nil then
				SetUserPref("Mate1","None")
			end
			local DMLoad=GetUserPref("Mate1")
			list[IndexKey(choiceList,DMLoad)]=true
		end;

		SaveSelections = 
		function(self, list, pn)
			for number=0,999 do
				if list[number] then WritePrefToFile("Mate1",choiceList[number]);
				end;
			end;
		end;
	};        
setmetatable( t, t );
return t;
end;


function Mate2()
	local choiceList = GetAllCharacterNames()
	local t = {
		Name = "Mate2";
		LayoutType = "ShowAllInRow";
		SelectType = "SelectOne";
		OneChoiceForAllPlayers = true;
		ExportOnChange = false;
		Choices = choiceList;

		LoadSelections = 
		function(self, list, pn)
			if GetUserPref("Mate2") == nil then
				SetUserPref("Mate2","None")
			end
			local DMLoad=GetUserPref("Mate2")
			list[IndexKey(choiceList,DMLoad)]=true
		end;

		SaveSelections = 
		function(self, list, pn)
			for number=0,999 do
				if list[number] then WritePrefToFile("Mate2",choiceList[number]);
				end;
			end;
		end;
	};        
setmetatable( t, t );
return t;
end;

function Mate3()
	local choiceList = GetAllCharacterNames()
	local t = {
		Name = "Mate3";
		LayoutType = "ShowAllInRow";
		SelectType = "SelectOne";
		OneChoiceForAllPlayers = true;
		ExportOnChange = false;
		Choices = choiceList;

		LoadSelections = 
		function(self, list, pn)
			if GetUserPref("Mate3") == nil then
				SetUserPref("Mate3","None")
			end
			local DMLoad=GetUserPref("Mate3")
			list[IndexKey(choiceList,DMLoad)]=true
		end;

		SaveSelections = 
		function(self, list, pn)
			for number=0,999 do
				if list[number] then WritePrefToFile("Mate3",choiceList[number]);
				end;
			end;
		end;
	};        
setmetatable( t, t );
return t;
end;

local AUTO_BGA_EXT = { mp4 = true, avi = true, mov = true, m2ts = true, m2v = true, wmv = true, mpg = true, mpeg = true, webm = true, mkv = true, flv = true }

local function HasStageMovies()
	if GetUserPref("RMStage") ~= "Random Movies" then return false end
	for _, file in ipairs(FILEMAN:GetDirListing("/DanceStages/StageMovies/", false, false) or {}) do
		local extension = file:match("%.([^%.]+)$")
		if extension and AUTO_BGA_EXT[extension:lower()] then return true end
	end
	return false
end

local function UsesStageMovies(stage)
	-- These loader families read StageMovies as their fallback.
	return stage:match("^%(REPLICANT%) ") ~= nil
		or stage == "(X2) MOVIE BLACK"
		or stage == "(X2) MOVIE WHITE"
		or stage == "(X2) UMU MOVIE"
end

function DSLoader()
	if DanceStageDisabled() then return "NONE" end
	local decision = DANCESTAGE_COURSE_LOAD_DECISION
	if decision then return decision.plan.stage end
	if GAMESTATE:IsDemonstration() or ReadPrefFromFile("SelectDanceStage") == nil then
		return DanceStageSong()
	end
	local selection = GetUserPref("SelectDanceStage")
	if not selection or tostring(selection):upper() == "DEFAULT" then return DanceStageSong() end
	if tostring(selection):upper() ~= "RANDOM" then
        if type(selection)=="string" and not selection:find("/",1,true) and not selection:find("\\",1,true)
            and FILEMAN:DoesFileExist("/DanceStages/"..selection.."/LoaderA.lua") then return selection end
        Trace("[DanceStage] unavailable selection="..tostring(selection).."; using automatic stage")
        return DanceStageSong()
    end

	-- Match the video filename convention used by the stage loaders.
	local hasVideo = HasVideo()
	local hasStageMovies = not hasVideo and HasStageMovies()
	local candidates = {}
	for _, stage in ipairs(GetAllDanceStagesNames()) do
		if stage:lower() ~= "default" and stage ~= "RANDOM" and stage ~= "NONE"
            and not (type(DDRCaptureBlocked)=="function" and DDRCaptureBlocked(stage))
			and (hasVideo or not IsVideoStageName(stage) or (hasStageMovies and UsesStageMovies(stage))) then
			candidates[#candidates + 1] = stage
		end
	end
	if #candidates == 0 then return DanceStageSong() end
	return candidates[math.random(#candidates)]
end

-- NONE is a setting, never a stage directory. Accept OFF from external configs.
function DanceStageDisabled()
    local value=tostring(GetUserPref("SelectDanceStage") or ""):upper()
    return value=="NONE" or value=="OFF"
end

-- Preview the stage row's live focus, while leaving the character focus and
-- saved profile value untouched so removing NONE restores the exact choice.
function DanceStageNoneFocused(screen,pn)
    local index=DANCESTAGE_ROW_INDEX
    if not screen or index==nil or DANCESTAGE_NONE_CHOICE==nil then return false end
    local ok,disabled=pcall(function()
        local row=screen:GetOptionRow(index)
        return row:GetName()=="DanceStage" and row:GetChoiceInRowWithFocus(pn)==DANCESTAGE_NONE_CHOICE
    end)
    return ok and disabled or false
end

-- ステージ名が「中に曲の動画を貼るステージ」か(従来の VideoStage の判定をそのまま名前で行う)
VIDEO_STAGE_PATTERNS = { "MOVIE", "REPLICANT", "CAPTURE ME", "Tales of FESTIVEL", "COSMISPHERE", "WIRED", "Success Colors" }
function IsVideoStageName(name)
	if type(name) ~= "string" then return false end
	for _, pat in ipairs(VIDEO_STAGE_PATTERNS) do
		if string.match(name, pat) then return true end
	end
	return false
end

-- Resolve both render paths (3D plan and fullscreen layer) from the same
-- decision. In particular the two X3 MOVIE BLACK entries are fullscreen
-- starting with DDR A, but retain their original loader without a movie.
local function movieHeaderOK(path)
    if not RageFileUtil or not RageFileUtil.CreateRageFile then return true end
    local f = RageFileUtil.CreateRageFile()
    local ok, valid = pcall(function()
        if not f.ReadBytes or not f.Seek then return true end
        if not f:Open(path,1) then return false end
        if f.GetFileSize and f:GetFileSize()<64 then return false end
        -- ReadBytes can truncate at NUL. Older .avi files include raw MPEG.
        local function tag(pos,n)
            f:Seek(pos)
            return f:ReadBytes(n)
        end
        local head = tag(0,4)
        if head=="RIFF" then return tag(8,4)=="AVI " end
        if tag(4,4)=="ftyp" then return true end
        local mpeg = tag(2,2)
        if mpeg=="\001\179" or mpeg=="\001\186" then return true end
        if head=="\026\069\223\163" or head=="\048\038\178\117" then return true end
        if head and head:sub(1,3)=="FLV" then return true end
        if tag(4,4)=="moov" or tag(4,4)=="mdat" then return true end
        return (tag(0,1)=="G" and tag(188,1)=="G") or (tag(4,1)=="G" and tag(196,1)=="G")
    end)
    f:destroy()
    return ok and valid
end

local function simpleMovie(changes, row)
    if not changes then return true end
    if #changes.fg>0 then return false end
    local ref, still
    for _,entry in ipairs(changes.bg) do
        local name=entry.file:lower()
        if name~="-nosongbg-" then
            if entry.layer~="BGCHANGES" then return false end
            if row.title=="makeitbetter" and name=="make it better-bg.png" and entry.beat==179.5 and not still then
                still=true
            elseif not ref and AUTO_BGA_EXT[name:match("%.([^%.]+)$")] then
                ref=entry
            else
                return false
            end
        end
    end
    -- This one chart ends its 3.2-beat video cue with a static image.
    if still and not (ref and ref.file:lower()=="make it better.avi" and ref.beat==3.2) then return false end
    return true,ref
end

auditedBackground = function(song,row)
    row=row or A3StagePresentation(song)
    if not row then return end
    local simple,ref=simpleMovie(SongSimfileChanges(song),row)
    if not simple then return end -- e.g. script, multilayer BGA, or timed montage
    if row.kind=="stage" then return "stage" end
    local dir=song:GetSongDir()
    local expected=row.file:lower():gsub("%.[^.]+$","")
    local function matches(file)
        local name,ext=file:lower():match("^([^/\\]+)%.([^%.]+)$")
        return name and AUTO_BGA_EXT[ext] and (name==expected or
            (expected=="stars(re-tuned by hal) - ddr edition -" and name=="stars (re-tuned by hal) - ddr edition -"))
    end
    if ref and not matches(ref.file) then return end
    local movie=ref and ref.file or row.file
    if not FILEMAN:DoesFileExist(dir..movie) then
        movie=nil
        for _,file in ipairs(FILEMAN:GetDirListing(dir,false,false) or {}) do
            if matches(file) then
                if movie then return "stage" end -- ambiguous conversion
                movie=file
            end
        end
    end
    if not movie or not movieHeaderOK(dir..movie) then return "stage" end
    return "movie",movie,ref and ref.beat or row.beat
end

-- IMPORTANT(2026-09-26): 以前は DSLoader() を 7 回呼んでいた(RANDOM のときは呼ぶたびに違うステージ)。1 回にした。
function VideoStage()
	if not IsVideoStageName(DSLoader()) then return false end
	return auditedBackground(DanceStageCurSong())~="movie"
end

-- 曲 song のときの DanceStage の計画(2026-09-26。コースで曲ごとにステージを読み直すため)。
--   stage = DanceStage 名 / video = 中に動画を貼るステージか / build = ステージを組むか
--   (DanceStages/default.lua の条件「(動画ステージ かつ BGCHANGES あり) または BGCHANGES なし」と同じ)
-- song を渡すと、そのあいだだけ DanceStageCurSong() がその曲を返す(DanceStageSong の対応表もその曲で引かれる)。
-- Only confirmed full-screen titles override a normal stage assignment.
-- Leave DANCING RAYS in place if the song movie is not installed.
local function fullScreenOverride(song, changes)
    if song:GetDisplayFullTitle() ~= "Here It Goes Again" or
       tostring(song:GetDisplayArtist()):lower() ~= "ok go" then return end
    if not changes or #changes.fg ~= 0 then return end
    local ref
    for _, entry in ipairs(changes.bg) do
        if entry.file:lower() ~= "-nosongbg-" then
            if ref or entry.layer ~= "BGCHANGES" then return end
            ref = entry
        end
    end
    if not ref then return SongFolderVideo(song), 0 end
    local stem, ext = ref.file:match("^([^/\\]+)%.([^%.]+)$")
    if not stem or not AUTO_BGA_EXT[ext:lower()] then return end
    local dir = song:GetSongDir()
    if FILEMAN:DoesFileExist(dir..ref.file) then return ref.file, ref.beat end
    -- A converted chart movie can retain the same stem with a new extension.
    -- Resolve it only when there is exactly one matching file in this song.
    local match
    for _, file in ipairs(FILEMAN:GetDirListing(dir, false, false) or {}) do
        local base, suffix = file:match("^([^/\\]+)%.([^%.]+)$")
        if base and base:lower() == stem:lower() and AUTO_BGA_EXT[suffix:lower()] then
            if match then return end
            match = file
        end
    end
    return match, ref.beat
end

-- Do not let an automatic, full-screen song movie replace an assigned 3D stage.
-- Keep scripted backgrounds, selection movies and screens built into the stage.
function A3PreferAssignedStage(song,stage)
    if not song or A3DanceStageMode()=="STANDARD" or GetUserPref("OptionRowGameplayBackground")~="DanceStages" then return false end
    if type(DanceStageAssignment)~="function" or (type(IsLessonByDJ)=="function" and IsLessonByDJ()) then return false end
    local selected=tostring(GetUserPref("SelectDanceStage") or "DEFAULT"):upper()
    if selected~="DEFAULT" and selected~="" and not GAMESTATE:IsDemonstration() then return false end
    local fixed=DanceStageAssignment(song)
    if not fixed or (stage and fixed~=stage) or IsVideoStageName(fixed) then return false end
    local dir="/DanceStages/"..fixed.."/"
    if not FILEMAN:DoesFileExist(dir.."LoaderA.lua") or not FILEMAN:DoesFileExist(dir.."Cameras.lua") then return false end
    local route=auditedBackground(song)
    if route then return route=="stage" end
    local changes=SongSimfileChanges(song)
    if fullScreenOverride(song, changes) then return false end
    if changes then
        if #changes.fg>0 then return false end
        local movie=false
        for _,entry in ipairs(changes.bg) do
            if entry.file:lower()~="-nosongbg-" then
                local ext=entry.file:match("%.([^%.]+)$")
                if not ext or not AUTO_BGA_EXT[ext:lower()] then return false end
                movie=true
            end
        end
        if movie then return true end
    end
    return SongFolderVideo(song)~=nil
end

function DanceStagePlanFor(song)
	local saved = DANCESTAGE_SONG_OVERRIDE
	if song then DANCESTAGE_SONG_OVERRIDE = song end
	local ok, stage = pcall(DSLoader)
	DANCESTAGE_SONG_OVERRIDE = saved
	if not ok or type(stage) ~= "string" then
		Trace("[DanceStage] DanceStagePlanFor: DSLoader が失敗したので DEFAULT に倒します " .. tostring(stage))
		stage = "DEFAULT"
	end
	local video = IsVideoStageName(stage)
	if stage=="NONE" then return {stage=stage,video=false,build=false,disabled=true} end
	if auditedBackground(song)=="movie" then
		return {stage=stage,video=false,build=false,fullScreen=true}
	end
	if not video and A3PreferAssignedStage(song,stage) then
        return {stage=stage,video=false,build=true,preferStage=true}
    end
	local hasBG = false
	if song then pcall(function() hasBG = song:HasBGChanges() and true or false end) end
	local build = (video and hasBG) or (not hasBG)
	-- 2026-09-30: 曲フォルダに動画があり譜面に BGCHANGES が無い曲は、エンジンが譜面の読み込みのときに
	-- その動画を beat 0 から全画面の BGA にする(SMLoader::LoadNoteDataFromSimfile。exe で確定)。
	-- その曲の初回は HasBGChanges がまだ false なので DanceStage が組まれ、動画が始まるまで一瞬見えていた。
	-- 動画ステージ(中に動画を貼る)でなければ組まない。
	local auto = (not video) and (not hasBG) and SongFolderVideo(song) ~= nil
	if auto and AUTO_BGA_NO_STAGE then build = false end
	return { stage = stage, video = video, build = build, autoBGA = auto }
end

-- エンジンが全画面の BGA にする動画(曲フォルダの動画)。無ければ nil。
-- 調整: AUTO_BGA_NO_STAGE = false で従来どおり(初回も DanceStage を組む)
AUTO_BGA_NO_STAGE = true
function SongFolderVideo(song)
	if not song then return nil end
	local found = nil
	pcall(function()
		for _, f in ipairs(FILEMAN:GetDirListing(song:GetSongDir(), false, false) or {}) do
			local ext = string.lower(string.match(f, "%.([^%.]+)$") or "")
			if AUTO_BGA_EXT[ext] then found = f break end
		end
	end)
	return found
end

-- 全画面の BGA(曲フォルダの動画)がこの曲で出るか。出るなら動画の開始拍を返す(出ないなら nil)。
-- ScreenGameplay underlay.lua が「動画が始まるまで黒」に使う。
function SongFullscreenBGAStartBeat(song)
	if not song then return nil end
	if not PREFSMAN:GetPreference('SongBackgrounds') then return nil end
	local okV, vs = pcall(VideoStage)
	if okV and vs then return nil end
	local hasBG = false
	pcall(function() hasBG = song:HasBGChanges() and true or false end)
	if not hasBG then
		if SongFolderVideo(song) then return 0 end
		return nil
	end
	-- 2 回目以降(エンジンが割り当て済み)/ 譜面に書いてある曲: 最初の変化が動画ならその拍
	local beat = nil
	pcall(function()
		local ch = song:GetBGChanges()
		local c = ch and ch[1]
		if c and type(c.file1) == "string" then
			local ext = string.lower(string.match(c.file1, "%.([^%.]+)$") or "")
			if AUTO_BGA_EXT[ext] then beat = tonumber(c.start_beat) or 0 end
		end
	end)
	return beat
end

-- 全画面の BGA を**テーマが代わりに再生する**曲か(2026-10-09。ループさせずに最後のコマで止めるため)。
-- エンジンの BGA は動画が曲より短いと頭からループし、Lua から止める口が無い。
-- 対象: 単曲 / SongBackgrounds が On / 動画ステージでない / 全画面の動画が 1 本だけ
--   (譜面に BGCHANGES が無く曲フォルダに動画がある = エンジンの自動割り当て、または BGCHANGES が動画 1 件だけ)。
-- BGCHANGES が複数・lua(GOLD RUSH 等)・画像のときは従来どおりエンジンに任せる。
-- 戻り値: { path = 動画の絶対パス, beat = 再生を始める拍 } または nil。
-- 調整: SONG_BGA_TAKEOVER = false で従来どおり(エンジンの BGA。ループする)
SONG_BGA_TAKEOVER = true
SONG_BGA_COURSE = true    -- コース / 段位でも曲ごとにテーマで再生する(2026-10-11)。false で従来(コースはエンジン)

-- 譜面ファイル(.ssc / .sm)に直接書かれた #BGCHANGES / #FGCHANGES。読めなければ nil。
-- IMPORTANT(2026-10-11): Song:HasBGChanges() はその曲の初回は false を返すことがある(曲キャッシュが
--   BGCHANGES を保存せず、譜面の読み直しで後から入るため。→ docs/random-song.md F-15)。
--   GOLD RUSH(#BGCHANGES = goldrushbg.lua)がこれで「BGCHANGES の無い曲」と判定され、テーマが
--   曲フォルダの最初の動画 (AC) を流し、音源は lua を通らず別に抽選されて音と映像がずれた(2026-10-10 本番)。
--   → 判定はまず譜面ファイルの文字を見る。曲ごとに 1 回だけ読む。
local SIMFILE_CHANGES = {}
function SongSimfileChanges(song)
	if not song then return nil end
	local okP, path = pcall(function() return song:GetSongFilePath() end)
	if not okP or type(path) ~= "string" or path == "" then return nil end
	if SIMFILE_CHANGES[path] ~= nil then return SIMFILE_CHANGES[path] or nil end
	local text = nil
	pcall(function()
		local f = RageFileUtil.CreateRageFile()
		if f:Open(path, 1) then text = f:Read() f:Close() end
		f:destroy()
	end)
	if type(text) ~= "string" then SIMFILE_CHANGES[path] = false return nil end
	-- 明示された背景だけを開始前画像に使う(エンジンの自動推定とは区別)。
	text = string.gsub(text, "//[^\r\n]*", "")
	local background = string.match(text, "#[Bb][Aa][Cc][Kk][Gg][Rr][Oo][Uu][Nn][Dd]:([^;]*);")
	if background then background = string.match(background, "^%s*(.-)%s*$") end
	local out = { bg = {}, fg = {}, background = background }
	for tagName, body in string.gmatch(text, "#(%a+CHANGES%d?):([^;]*);") do
		local kind = string.upper(string.sub(tagName, 1, 2))
		local list = (kind == "FG") and out.fg or out.bg
		for entry in string.gmatch(body, "[^,]+") do
			local beat, file = string.match(entry, "^%s*([%-%d%.]+)%s*=%s*([^=]*)")
			if file then
				file = string.gsub(file, "^%s+", "")
				file = string.gsub(file, "%s+$", "")
				if file ~= "" then list[#list + 1] = { beat = tonumber(beat) or 0, file = file, layer = string.upper(tagName) } end
			end
		end
	end
	SIMFILE_CHANGES[path] = out
	return out
end

-- 2026-10-20: 明示的な画像があり、主BGCHANGESが途中から始まる曲だけ。
-- HasBGChangesは初回キャッシュでfalseになり得るため、譜面の宣言で判定する。
-- -nosongbg-単独は背景変化とみなさず、動画の自動割当/DanceStageを維持する。
function SongInitialBackground(song)
	local sc = SongSimfileChanges(song)
	if not sc or not sc.background or sc.background == "" then return nil end
	local ext = string.lower(string.match(sc.background, "%.([^%.]+)$") or "")
	if not ({ png=true, jpg=true, jpeg=true, bmp=true, gif=true })[ext] then return nil end
	local beat = nil
	for _, entry in ipairs(sc.bg) do
		if entry.layer == "BGCHANGES" and string.lower(entry.file) ~= "-nosongbg-" then
			if beat == nil or entry.beat < beat then beat = entry.beat end
		end
	end
	if not beat or beat <= 0 then return nil end
	local path = song:GetSongDir() .. sc.background
	if not FILEMAN:DoesFileExist(path) then return nil end
	return { path = path, beat = beat }
end

function SongBGATakeover(song)
	if not SONG_BGA_TAKEOVER then return nil end
	if not song or GAMESTATE:IsCourseMode() then return nil end
	if not PREFSMAN:GetPreference('SongBackgrounds') then return nil end
	local okV, vs = pcall(VideoStage)
	if okV and vs then return nil end
	return SongBGATakeoverInner(song, song:GetSongDir())
end

-- コース / 段位の曲ごとの決定(2026-10-11)。背景レイヤー(DanceStage の読み直し)と _GameplayMovie(動画)の
-- 両方が CurrentSongChanged で呼ぶ。**同じ曲の 2 回目の呼び出しは同じ答え**(DanceStage が RANDOM のとき
-- DSLoader が呼ぶたびに変わるので、1 回だけ決めて共有する)。
--   戻り値: { plan = DanceStagePlanFor の結果(DanceStages のときだけ), takeover = SongBGATakeoverInner の結果 or nil,
--            songBackgrounds = エンジンの曲の背景を出すか }
local COURSE_DECIDE = { key = nil, res = nil }
local TAKEOVER_CACHE = {}
function CourseSongDecide(song)
	if not song then return nil end
	local dir = song:GetSongDir()
	local idx = -1
	pcall(function() idx = GAMESTATE:GetCourseSongIndex() end)
	local key = dir .. "#" .. tostring(idx) .. "#" .. tostring(GetUserPref("OptionRowGameplayBackground")) .. "#" .. tostring(GetUserPref("SelectDanceStage"))
	key = key .. "#" .. A3DanceStageMode()
	if COURSE_DECIDE.key == key and COURSE_DECIDE.res then return COURSE_DECIDE.res end
	local res = { plan = nil, takeover = nil, songBackgrounds = true }
	if GetUserPref("OptionRowGameplayBackground") == 'DanceStages' and type(DanceStagePlanFor) == "function" then
		local okP, plan = pcall(DanceStagePlanFor, song)
		if okP and type(plan) == "table" then res.plan = plan end
	end
	local video = res.plan and (res.plan.video or res.plan.preferStage)
	if SONG_BGA_TAKEOVER and SONG_BGA_COURSE and not video then
		local cacheKey = dir.."#"..tostring(GetUserPref("OptionRowGameplayBackground"))
			.."#"..tostring(GetUserPref("SelectDanceStage")).."#"..A3DanceStageMode()
		if TAKEOVER_CACHE[cacheKey] == nil then
			local okT, t = pcall(SongBGATakeoverInner, song, dir)
			if not okT then Trace("[SongBGA] コースの判定に失敗 " .. tostring(t)) t = nil end
			TAKEOVER_CACHE[cacheKey] = t or false
		end
		res.takeover = TAKEOVER_CACHE[cacheKey] or nil
	end
	res.songBackgrounds = (not video) and (res.takeover == nil)
	COURSE_DECIDE.key, COURSE_DECIDE.res = key, res
	return res
end

function SongBGATakeoverInner(song, dir)
	local hasBG = false
	pcall(function() hasBG = song:HasBGChanges() and true or false end)
	local file, beat = nil, nil
	-- 譜面ファイルに BGCHANGES / FGCHANGES が書いてあれば、そちらで決める
	local sc = SongSimfileChanges(song)
	local route, preferred, start = auditedBackground(song)
	if route=="stage" and A3PreferAssignedStage(song) then return nil end
	if not route then preferred, start = fullScreenOverride(song, sc) end
	if preferred then
		file, beat = preferred, start
	elseif sc and (#sc.bg > 0 or #sc.fg > 0) then
		if #sc.fg > 0 or #sc.bg ~= 1 then
			return nil
		end
		local e = sc.bg[1]
		local ext = string.lower(string.match(e.file, "%.([^%.]+)$") or "")
		if not AUTO_BGA_EXT[ext] then
			return nil
		end
		file, beat = e.file, e.beat
	elseif not hasBG then
		file = SongFolderVideo(song)
		beat = 0
	else
		pcall(function()
			local ch = song:GetBGChanges()
			if type(ch) ~= "table" or #ch ~= 1 then return end
			local c = ch[1]
			if type(c.file1) ~= "string" then return end
			local ext = string.lower(string.match(c.file1, "%.([^%.]+)$") or "")
			if not AUTO_BGA_EXT[ext] then return end
			file = c.file1
			beat = tonumber(c.start_beat) or 0
		end)
	end
	if not file then return nil end
	local path = dir .. file
	if not FILEMAN:DoesFileExist(path) then return nil end
	local okD, dur = pcall(VideoDurationSeconds, path)
	if not okD then Trace("[SongBGA] 動画の長さの読み取りに失敗 " .. tostring(dur)) dur = nil end
	return { path = path, beat = beat or 0, dur = dur }
end

-- 動画ファイルの長さ(秒)。AVI(strh の映像 / 無ければ avih)と MP4(mvhd)だけ。分からなければ nil。
-- IMPORTANT: RageFile:ReadBytes は最初の 0x00 で切れる(lua_pushstring)ので、1 バイトずつ読み、
--   空文字 = 0x00 とみなす(Tell が進んだかで EOF と区別する)。ヘッダーだけなので数百回で済む。
function VideoDurationSeconds(path)
	local f = RageFileUtil.CreateRageFile()
	if not f:Open(path, 1) then f:destroy() return nil end
	local function byteAt(pos)
		f:Seek(pos)
		local c = f:ReadBytes(1)
		if c == nil or c == "" then
			if f:Tell() > pos then return 0 end
			return nil
		end
		return string.byte(c)
	end
	local function u32le(pos)
		local v = 0
		for i = 3, 0, -1 do
			local b = byteAt(pos + i)
			if not b then return nil end
			v = v * 256 + b
		end
		return v
	end
	local function u32be(pos)
		local v = 0
		for i = 0, 3 do
			local b = byteAt(pos + i)
			if not b then return nil end
			v = v * 256 + b
		end
		return v
	end
	local function tag(pos)
		local t = {}
		for i = 0, 3 do
			local b = byteAt(pos + i)
			if not b then return nil end
			t[#t + 1] = string.char(b)
		end
		return table.concat(t)
	end
	local result = nil
	local ok, err = pcall(function()
		if tag(0) == "RIFF" and tag(8) == "AVI " then
			-- ヘッダー(先頭 4KB)から avih と映像の strh を探す
			local usPerFrame, totalFrames, sDur = nil, nil, nil
			for pos = 12, 4096 do
				local b = byteAt(pos)
				if b == nil then break end
				if b == 0x61 and tag(pos) == "avih" then
					usPerFrame = u32le(pos + 8)
					totalFrames = u32le(pos + 8 + 16)
				elseif b == 0x73 and tag(pos) == "strh" and tag(pos + 8) == "vids" then
					local scale = u32le(pos + 8 + 20)
					local rate = u32le(pos + 8 + 24)
					local length = u32le(pos + 8 + 32)
					if scale and rate and length and rate > 0 then sDur = length * scale / rate end
					break
				end
			end
			if sDur and sDur > 0 then result = sDur
			elseif usPerFrame and totalFrames and usPerFrame > 0 then result = totalFrames * usPerFrame / 1000000 end
		elseif tag(4) == "ftyp" then
			-- MP4: 最上位の箱をたどって moov → mvhd
			local function walk(from, to, want)
				local pos = from
				for _ = 1, 64 do
					if to and pos + 8 > to then return nil end
					local size = u32be(pos)
					local t = tag(pos + 4)
					if not size or not t then return nil end
					local hdr = 8
					if size == 1 then
						local hi, lo = u32be(pos + 8), u32be(pos + 12)
						if not hi or not lo then return nil end
						size = hi * 4294967296 + lo
						hdr = 16
					end
					if t == want then return pos, pos + hdr, pos + size end
					if size < hdr then return nil end
					pos = pos + size
				end
				return nil
			end
			local _, moovData, moovEnd = walk(0, nil, "moov")
			if moovData then
				local _, mv = walk(moovData, moovEnd, "mvhd")
				if mv then
					local ver = byteAt(mv)
					local scale, d
					if ver == 1 then
						scale = u32be(mv + 20)
						local hi, lo = u32be(mv + 24), u32be(mv + 28)
						if hi and lo then d = hi * 4294967296 + lo end
					else
						scale = u32be(mv + 12)
						d = u32be(mv + 16)
					end
					if scale and d and scale > 0 then result = d / scale end
				end
			end
		end
	end)
	f:Close()
	f:destroy()
	if not ok then Trace("[SongBGA] 長さの解析で例外 " .. tostring(err)) return nil end
	return result
end

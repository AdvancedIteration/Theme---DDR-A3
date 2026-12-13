--Thank you for using this project.
--Please consider all the effort that has been made, so remember to play fair.
--Enjoy! See you later alligator.
--Author: Enciso0720
--Last Update: 20220126
local StagesFolder="/DanceStages/"

-- 2026-10-29: OutFox 0.5 の Lua は 5.4。DanceStages の Loader は「_VERSION に 5.3 があれば OutFox」として
-- 中の動画の速さを決め、違えば StepMania 5(Lua 5.1)向けに 1/18〜1/32 倍速で流す
-- (0.5.0 で動画ステージの動画がコマ送りになっていた)。ステージのファイルを読む間と On の間だけ
-- _VERSION を "Lua 5.3" に見せる。0.4.19(Lua 5.3)と StepMania(Lua 5.1)では何もしない。
local STAGE_VERSION_SHIM = (_VERSION ~= "Lua 5.1" and _VERSION ~= "Lua 5.3")
local REAL_VERSION = _VERSION
local stageMovieSync=nil
local function ShimVersion(on)
	if STAGE_VERSION_SHIM then _VERSION = on and "Lua 5.3" or REAL_VERSION end
end
local function LoadStageFile(path)
	if STAGE_VERSION_SHIM then Trace("[DanceStage] " .. path .. " を _VERSION=Lua 5.3 として読み込みます(実際は " .. REAL_VERSION .. ")") end
	ShimVersion(true)
	local ok, def = pcall(LoadActor, path)
	ShimVersion(false)
	if not ok then error(def, 0) end
	return stageMovieSync and stageMovieSync.Wrap(def) or def
end

local t = Def.ActorFrame{
	Name = "DanceStageRoot";   -- コースの曲替わりで ScreenGameplay background/default.lua が探す
	SPos = GAMESTATE:GetSongPosition();

	OnCommand=function(self)
		self:Center():fov(gFOV());
		Camera = self
		if not (HasVideo() and _VERSION == "Lua 5.1") then Camera:SetUpdateFunction(SlowMotion) end
		-- 子の OnCommand で _VERSION を見るステージがある((X) CAPTURE ME)。最後の子が戻し、次のフレームでも戻す
		ShimVersion(true)
		self:queuecommand("StageVersionRestore")
	end;
	StageVersionRestoreCommand=function(self) ShimVersion(false) end;
};
------- DANCESTAGE LOADER -------
-- 2026-09-26: 計画は DanceStagePlanFor(Scripts/07 DanceStages.lua)で 1 回だけ決める。
--   ① 旧コードは GAMESTATE:GetCurrentSong() を直に呼び、デモ画面(曲が未確定)で毎回 nil エラーになっていた
--   ② コースで曲ごとに読み直すとき、読み直す曲は DANCESTAGE_SONG_OVERRIDE で渡される(DanceStageCurSong が返す)
local DanceStage, BuildStage
local planSong = DanceStageCurSong()
if not planSong then
	-- 曲が取れない(デモ画面の読み込み時)。以前はここでエラーになって何も組まれなかったので、同じく組まない
	DanceStage, BuildStage = "DEFAULT", false
	Trace("[DanceStage] 曲が取れないのでステージを組みません")
elseif DANCESTAGE_COURSE_LOAD_DECISION then
	local decision = DANCESTAGE_COURSE_LOAD_DECISION
	DanceStage = decision.plan.stage
	BuildStage = decision.plan.build and not decision.takeover
elseif type(DanceStagePlanFor) == "function" then
	local plan = DanceStagePlanFor(planSong)
	DanceStage, BuildStage = plan.stage, plan.build
else
	DanceStage = DSLoader()
	local song = GAMESTATE:GetCurrentSong()
	local hasBG = song and song:HasBGChanges() or false
	BuildStage = (VideoStage() and hasBG) or (not hasBG)
end
if BuildStage == false and type(SongFolderVideo) == "function" and SongFolderVideo(planSong) then
	Trace("[DanceStage] ステージを組みません(全画面の動画 " .. tostring(SongFolderVideo(planSong)) .. ")")
end
DANCESTAGE_LOADED_STAGE = BuildStage and DanceStage or ""   -- 今組んだステージ(組まなかったら "")
-- 今のステージを組んだときの曲(2026-10-30。コースで同じステージが続いても曲が替われば読み直すため)
DANCESTAGE_LOADED_SONG = ""
if BuildStage and planSong then
	pcall(function() DANCESTAGE_LOADED_SONG = planSong:GetSongDir() end)
end

if BuildStage then
	if type(CreateDanceStageMovieSync)=="function" then stageMovieSync=CreateDanceStageMovieSync(planSong) end
	
------- DANCESTAGE LOADER 1 -------

if type(DDRCaptureBlocked)=='function' and DDRCaptureBlocked(DanceStage) then
 Trace('[CaptureSafety] unpatched 0.5.0: no-seek fallback')
 t[#t+1]=LoadStageFile(THEME:GetPathB('', '_CaptureNoSeek'))
else
 t[#t+1] = LoadStageFile(StagesFolder..DanceStage.."/LoaderA.lua" )
end

-------------- CHARACTERS --------------
-- Missing selectors/motions are handled per character, before native model load.
local charactersWanted=GAMESTATE:IsDemonstration()
for _,pn in ipairs(GAMESTATE:GetEnabledPlayers()) do
    if CharacterReadPref(pn)~="None" then charactersWanted=true end
end
if charactersWanted then t[#t+1]=LoadActor("Characters")
else Listed={};Motion=nil end

------- DANCESTAGE LOADER 2 -------

if FILEMAN:DoesFileExist(StagesFolder..DanceStage.."/LoaderB.lua") then
	t[#t+1] = LoadStageFile(StagesFolder..DanceStage.."/LoaderB.lua" )
end

------- CAMERA -------

	t[#t+1] = LoadStageFile(StagesFolder..DanceStage.."/Cameras.lua" )


	CamRan=1
	local CameraRandomList = {}
	
	for i = 1, NumCameras do
		CameraRandomList[i] = i
	end
	
	for i = 1, NumCameras do
		local CamRandNumber = math.random(1,NumCameras)
		local TempRand = CameraRandomList[i]
			CameraRandomList[i] = CameraRandomList[CamRandNumber]
			CameraRandomList[CamRandNumber] = TempRand
	end


	t[#t+1] = Def.Quad{
		OnCommand=function(self)
			self:visible(false)
			:queuemessage("Camera"..CameraRandomList[6]):sleep(WaitTime[CameraRandomList[6]]):queuecommand("TrackTime");
		end;
		TrackTimeCommand=function(self)
		DEDICHAR:SetTimingData()
		self:sleep(1/60)
		self:queuemessage("Camera"..CameraRandomList[CamRan]):sleep(WaitTime[CameraRandomList[CamRan]])
			CurrentStageCamera = CurrentStageCamera
				CamRan=CamRan+1
				if CamRan==NumCameras then
					CamRan = 1
				end
			self:queuecommand("TrackTime")
		end,
	};
end;

if stageMovieSync then t[#t+1]=stageMovieSync.Controller end

-- 最後の子: On の間だけ "Lua 5.3" に見せていた _VERSION を戻す(上の OnCommand を参照)
t[#t+1] = Def.Actor{ OnCommand=function() ShimVersion(false) end };

-- Resolve this before native Models are constructed. A C++/driver exception
-- during Draw cannot be recovered with pcall around LoadActor.
if DDRCharacterMotions and DDRCharacterMotions.UnsafeScene then
 local record=DDRCharacterMotions.UnsafeScene(t,DANCESTAGE_LOADED_STAGE)
 if record then
  Trace('[ModelSafety] normal background fallback stage='..record.stage..' motion='..record.motion..' crash='..record.stamp)
  DANCESTAGE_LOADED_STAGE='';Listed={};Motion=nil
  return Def.ActorFrame{Name='DanceStageRoot',LoadActor(THEME:GetPathB('ScreenGameplay','background/Background'))}
 end
end

return t;

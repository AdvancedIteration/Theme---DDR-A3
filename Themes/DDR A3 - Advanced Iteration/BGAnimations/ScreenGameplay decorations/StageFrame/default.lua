-- DDR SELECTION の版スキン(→ docs/ddr-selection.md「段階 2b-3」)。X2 は上部のフレームを X2 の画像(緑の STAGE 帯)にし、
-- ステージ名の文字をその黒い箱(画像内 x 178..332 / y 27..51 の実測)の中に置く。モデル(GOLD / WHITE)は見ない。
-- 素材: StageFrame/DDRSelection/<skin>/frame.png(X2 の StageFrame.png の bbox 385..896 x 7..67 を切り出したもの)
-- 2026-09-30: ENCORE EXTRA が黒い箱(X2 の frame.png で x 168..336 = 画面 112px)からはみ出していた。
-- 画面上の幅 = txtMaxW x txtZoomX(1.333)。78 で 104px(左右 4px ずつ余白)。短い語(1st / FINAL)は縮まない
local TXT_MAXW_SEL = 78
local SKIN_DIM = {
	-- 元テーマ X2 の配置どおり等倍 0.667(画像 1280x724 の帯 y 7..67 → 画面 y 4.7..44.7、幅 341)。
	-- IMPORTANT: 本家のスクショに合わせて幅 227 に縮めたら**ゲージのフレームとパズルのように噛み合わなくなった**
	-- (2026-09-16 ユーザー指摘)。ゲージ側(over.png 546x54 → 幅 364、右端 x 約 364)と帯の左端(x 257)が重なる元の比率を保つこと。
	-- ステージ名は黒い箱(画像内 x 178..332 / y 27..51)の中に**マゼンタ**の文字
	-- X2 / 2014(Inori 版原典。1280x720 を 0.667 倍): StageFrame normal.png(X2 504x60 / 2014 550x66)を (cx, TOP+36 / TOP+32) に。
	--   ステージ名の文字は原典のフォント(StageNum 24px / _arial Bold 24px の複製)を zoomx 2 / zoomy 1 で (cx, TOP+45) に白
	X2 = { frameCX = SCREEN_CENTER_X, frameY = 36 * 2/3 - 30 * 2/3, imgH = 60, frameZoomX = 2/3, frameZoomY = 2/3,
	       boxCX = 255.5, boxCY = (45 - 6) , txtZoomX = 2 * 2/3, txtZoomY = 1 * 2/3, txtMaxW = TXT_MAXW_SEL, txtColor = "1,1,1,1", txtFont = "DDRSelection X2 stagetext" },
	["2014"] = { frameCX = SCREEN_CENTER_X, frameY = 32 * 2/3 - 33 * 2/3, imgH = 66, frameZoomX = 2/3, frameZoomY = 2/3,
	       boxCX = 255.5, boxCY = (45 - 32 + 33), txtZoomX = 2 * 2/3, txtZoomY = 1 * 2/3, txtMaxW = TXT_MAXW_SEL, txtColor = "1,1,1,1", txtFont = "DDRSelection 2014 stagetext" },
}
local FRAME_PATH = THEME:GetPathB("ScreenGameplay", "decorations/StageFrame/" .. Model() .. "frame", true)
if FRAME_PATH == "" then FRAME_PATH = nil end
local FRAME_X, FRAME_Y, FRAME_ZOOM = SCREEN_CENTER_X, SCREEN_TOP+27, 0.667
-- 1st(IR。2026-09-17 段階 3b): 画像は無く、原典 _stageframe のとおり「1st」(_system1)と「STAGE」(credits normal)の 2 つの文字。
-- 原典 640x480: フレーム (CENTER_X, TOP+60)、「1st」は x -48 / y -19 左ぞろえ、「STAGE」は x 4。x は 1.333 倍
local TEXT_SKIN = {
	["1st"] = { sx = 853 / 640, y = SCREEN_TOP + 60, stageX = -48, stageY = -19, wordX = 4, stageFont = "DDRSelection 1st system", wordFont = "DDRSelection 1st label", twoLine = true },
}
-- SuperNOVA2(2026-09-17 段階 4b): 上部のフレームは lifeframe の全幅フレーム(STAGE の文字入り)なのでここでは出さず、
-- 小さいステージ名画像(原典 ScreenGameplay stage N.png 90x14。位置 (322, 32) を 1.333 倍)だけを出す。文字は出さない
-- IMPORTANT: 2026-09-17 実機で lifeframe の全幅フレーム(draworder 99)に覆われて見えなかったので、小画像は lifeframe/default.lua の
--   SKIN_DIM.SuperNOVA2.stageImage で描く。ここは「何も出さない」ためだけの空の表(hideAll)
local IMG_STAGE = {
	SuperNOVA2 = { hideAll = true },
	Extreme = { hideAll = true },
}
local IMG_MODE = nil
do
	local skin = (type(DDRSelectionSkin) == "function") and DDRSelectionSkin() or nil
	local I = skin and IMG_STAGE[skin]
	if I and I.hideAll then
		IMG_MODE = I Trace("[DDRSelection] ステージフレームは出さない(lifeframe 側で描く) skin=" .. skin)
	elseif I and type(DDRSelectionStageShort) == "function" then
		local p = ""
		pcall(function() p = THEME:GetPathB("ScreenGameplay", "decorations/StageFrame/DDRSelection/" .. skin .. "/" .. DDRSelectionStageShort(), true) end)
		if p ~= "" then IMG_MODE = I IMG_MODE.path = p Trace("[DDRSelection] ステージフレーム(小画像) skin=" .. skin) end
	end
end
local TEXT_MODE = nil
do
	local skin = (type(DDRSelectionSkin) == "function") and DDRSelectionSkin() or nil
	local T = skin and TEXT_SKIN[skin]
	if T then
		local f1, f2 = "", ""
		pcall(function() f1 = THEME:GetPathF("", T.stageFont, true) end)
		pcall(function() f2 = THEME:GetPathF("", T.wordFont, true) end)
		if f1 ~= "" and f2 ~= "" then TEXT_MODE = T Trace("[DDRSelection] ステージフレーム(文字だけ) skin=" .. skin) end
	end
end
local FRAME_ZOOM_X, FRAME_ZOOM_Y = nil, nil
local STAGE_FONT = "_impact 32px"
local TXT_X, TXT_Y, TXT_ZX, TXT_ZY, TXT_MAXW, TXT_COLOR = _screen.cx, SCREEN_TOP+35, 0.55, 0.52, 135, "1,1,1,1"
do
	local skin = (type(DDRSelectionSkin) == "function") and DDRSelectionSkin() or nil
	local D = skin and SKIN_DIM[skin]
	if D then
		local p = ""
		pcall(function() p = THEME:GetPathB("ScreenGameplay", "decorations/StageFrame/DDRSelection/" .. skin .. "/frame", true) end)
		if p ~= "" then
			FRAME_PATH = p
			FRAME_X, FRAME_Y = D.frameCX, D.frameY + (D.imgH or 60) / 2 * D.frameZoomY        -- 画像の中心
			if D.txtFont then
				local fp = ""
				pcall(function() fp = THEME:GetPathF("", D.txtFont, true) end)
				if fp ~= "" then STAGE_FONT = D.txtFont end
			end
			FRAME_ZOOM_X, FRAME_ZOOM_Y = D.frameZoomX, D.frameZoomY
			TXT_X = D.frameCX + (D.boxCX - 255.5) * D.frameZoomX
			TXT_Y = D.frameY + D.boxCY * D.frameZoomY
			TXT_ZX, TXT_ZY, TXT_MAXW, TXT_COLOR = D.txtZoomX, D.txtZoomY, D.txtMaxW, D.txtColor
			Trace("[DDRSelection] ステージフレーム skin=" .. skin)
		else
			Trace("[DDRSelection] ステージフレームの素材が無いので従来のまま skin=" .. tostring(skin))
		end
	end
end

return Def.ActorFrame {
	Def.Sprite{
		Condition=(TEXT_MODE == nil and IMG_MODE == nil),
		InitCommand=function(s)
			if FRAME_PATH then s:Load(FRAME_PATH) end
			s:x(FRAME_X):y(FRAME_Y)
			if FRAME_ZOOM_X then s:zoomx(FRAME_ZOOM_X):zoomy(FRAME_ZOOM_Y) else s:zoom(FRAME_ZOOM) end
		end,
	};
	Def.Sprite{
		Condition=(IMG_MODE ~= nil and IMG_MODE.path ~= nil),
		InitCommand=function(s)
			if not (IMG_MODE and IMG_MODE.path) then return end
			s:Load(IMG_MODE.path):x(IMG_MODE.x * IMG_MODE.sx):y(IMG_MODE.y):zoomx(IMG_MODE.zoomX):zoomy(IMG_MODE.zoomY)
		end,
	};
	Def.BitmapText{
		Condition=(TEXT_MODE ~= nil),
		Font=TEXT_MODE and TEXT_MODE.wordFont or "_impact 32px",
		InitCommand=function(s)
			if not TEXT_MODE then return end
			s:x(_screen.cx + TEXT_MODE.wordX * TEXT_MODE.sx):y(TEXT_MODE.y):settext("STAGE")
		end,
	};
	Def.ActorFrame {
		(TEXT_MODE and LoadFont(TEXT_MODE.stageFont) or LoadFont(STAGE_FONT)) .. {
		InitCommand=cmd(playcommand,"Set");
		CurrentSongChangedMessageCommand=cmd(playcommand,"Set");
		CurrentCourseChangedMessageCommand=cmd(playcommand,"Set");
		CurrentStepsP1ChangedMessageCommand=cmd(playcommand,"Set");
		CurrentStepsP2ChangedMessageCommand=cmd(playcommand,"Set");
		CurrentTraiP1ChangedMessageCommand=cmd(playcommand,"Set");
		CurrentTraiP2ChangedMessageCommand=cmd(playcommand,"Set");
		SetCommand=function(self)
			if GAMESTATE:IsCourseMode() then
				if not STATSMAN:GetCurStageStats() then return end
				local mpStats = STATSMAN:GetCurStageStats():GetPlayerStageStats( GAMESTATE:GetMasterPlayerNumber() )
				local songsPlayed = mpStats:GetSongsPassed() + 1
				local maxStages = GAMESTATE:GetCurrentCourse():GetEstimatedNumStages()
				-- COURSE_MODE : 「1 / 2」ではなく通常プレイと同じ 1st~FINAL 表記にする
				local ordinals = {"1st","2nd","3rd","4th","5th","6th"}
				local stageText
				if songsPlayed >= maxStages then
					stageText = "FINAL"
				else
					stageText = ordinals[songsPlayed] or (songsPlayed.."th")
				end
				if string.len(stageText) >= 5 then
					stageText = string.upper(stageText)
				end
				self:settextf(stageText);
			else
				if GAMESTATE:GetCurrentSong():GetDisplayFullTitle() == "LET'S CHECK YOUR LEVEL!" or (type(LCYLActive) == "function" and LCYLActive()) then
					self:settextf("CHECKING")
				elseif GAMESTATE:GetCurrentSong():GetDisplayFullTitle() == "Lesson by DJ" then
					self:settextf("HOW TO PLAY")
				elseif GAMESTATE:IsDemonstration() then
					self:settextf("1st");
				elseif GAMESTATE:IsEventMode() then
					self:settextf("EVENT");
				else
					local thed_stage= thified_curstage_index(false)

					-- DIY版Extra/Encore Extraステージ中は、強制的に上書きする
					-- (thified_curstage_indexはネイティブのGetCurrentStage()に依存しており、
					--  AddStageToPlayer()で追加したステージでも常に"Final"を返してしまうため)
					if ManualExtraStageLevel == 1 then
						thed_stage = "Extra1"
					elseif ManualExtraStageLevel == 2 then
						thed_stage = "Extra2"
					end
					
					if thed_stage == "Extra1" then
						thed_stage = "EXTRA";
					elseif thed_stage == "Extra2" then
						thed_stage = "ENCORE EXTRA"
					end
					if string.len(thed_stage) >= 5 then
						thed_stage=string.upper(thed_stage);
					end
					self:settextf(thed_stage)
				end
			end;
			if IMG_MODE then self:visible(false) return end
			if TEXT_MODE then
				self:halign(0):valign(0.5):zoom(1):x(_screen.cx + TEXT_MODE.stageX * TEXT_MODE.sx):y(TEXT_MODE.y + TEXT_MODE.stageY):diffuse(color("1,1,1,1"))
				-- 2 語のステージ名(ENCORE EXTRA)は 1 行だと右の 2P ゲージまで伸びるので 2 行にする(2026-09-30 ユーザー指定)。
				-- 下の行を従来の行の位置に置き、上へ積む。STAGE の文字と同じ中心にそろえる
				local txt = self:GetText() or ""
				if TEXT_MODE.twoLine and string.find(txt, " ") then
					self:settext((string.gsub(txt, " ", "\n")))
					local h = self:GetHeight() or 0
					local oneLine = h / 2
					self:halign(0.5):valign(1):x(_screen.cx + TEXT_MODE.wordX * TEXT_MODE.sx)
						:y(TEXT_MODE.y + TEXT_MODE.stageY + oneLine / 2)
				end
				return
			end
			self:zoomx(TXT_ZX):zoomy(TXT_ZY):maxwidth(TXT_MAXW):x(TXT_X):y(TXT_Y):diffuse(color(TXT_COLOR))
		end;
		};
	};
};
-- ゲームプレイの専用背景動画(DDR SELECTION の 18 曲 / Lesson by DJ)。ScreenGameplay underlay.lua が読む。
-- 2026-09-30: 以前は ScreenGameplay background で描いていたが、本体の「背景の明るさ」(Preferences の BGBrightness。
--   この環境 0.7)の暗幕が曲の背景の上にかかり、その下の background レイヤーの動画まで暗くなっていた。
--   underlay は暗幕より上・矢印より下なので、本体の明るさ設定に関係なく動画の元の明るさで出る(ユーザー選択 A 案)。
--   本体の設定は書き換えない。背景レイヤーは黒だけを出す(DanceStage は出さない)。
-- 調整値はここの定数だけを触ること。
local BGV_START_AT = 0.0    -- 音楽の何秒から映像を動かすか(0 = 曲頭。マイナスで前倒し)
local BGV_FADE_IN  = 0.0    -- 映像が出るときのフェード(0 = 即座)
local ITG_MOVIE_AUDIT = type(ProductFamily)=="function" and ProductFamily()=="ITGmania"
local ITG_FIRST_FRAME_DELAY = 0.08 -- Trial: upload allowance after rate=1; no decoder readiness API.
local BGV_LOOP     = false  -- 動画が曲より短いときに繰り返すか。false = 最後のコマで止めて静止画のまま見せる
                            -- (2026-09-25 ユーザー指定。多くの動画は白へのフェードや 1 枚絵で終わるため)。
                            -- IMPORTANT: 止まったコマが消える / 黒くなるようなら true に戻して切り分ける
-- IMPORTANT: 素材は **640x480 の中に 16:9 をレターボックスしたもの**(実測: 上下 60px ずつが黒帯、
--   絵は 640x360)。FullScreen() は 4:3 を 16:9 の画面いっぱいに引き伸ばすので**横に潰れる**。
--   true にすると **横幅だけ画面に合わせ、縦は縦横比のまま(画面からはみ出す)**ので、
--   焼き込まれた黒帯が画面の外へ出て 16:9 の絵がぴったり収まる(ユーザー指定)。
--   素材を 16:9 で作り直したときは false(FullScreen)でよい。
local BGV_FIT_WIDTH = true

-- 曲の BGA(songMode)の 4:3 などの横の余り(2026-10-09 ユーザー指定「両端をぼかした動画で埋める」)。
-- 2026-10-09(2 回目): 「縮小してから引き伸ばす」ぼかし(ユーザー選択)。同じ動画(テクスチャ共有 = デコード 1 回)を
--   小さな描画先(ActorFrameTexture。FILL_BLUR_W x FILL_BLUR_H)に毎フレーム描き、それを画面いっぱいに引き伸ばす。
--   引き伸ばすときに画素の間がなめらかにつながるのでぼけて見える。WAIEI2 の Graphics/_Filter blur と同じ手。
--   描画先が作れないときは、ずらした半透明のコピーを重ねる方式(初版)に自動で戻る。
-- FILL_ENABLE = false で従来どおり引き伸ばし。
local FILL_ENABLE   = true
local FILL_ASPECT   = 16 / 9 - 0.05   -- これより縦長の動画だけ(16:9 は従来どおり全画面)
local FILL_BLUR_W   = 32              -- 描画先の横の画素数。小さいほど強くぼける(縦は 16:9 で自動)
local FILL_OFFSETS  = { { -8, -8 }, { 8, -8 }, { -8, 8 }, { 8, 8 }, { 0, 0 } }   -- 予備: ずらし(px)
local FILL_ALPHA    = 0.35            -- 予備: コピー 1 枚の濃さ
local FILL_DIM      = 0.45            -- 埋めた部分を暗くする黒の濃さ
local END_MARGIN    = 0.05            -- 動画の長さより何秒早く消すか(最後のコマが残るのを避ける)

local movie = (type(DDRSelectionBackgroundMovie) == "function") and DDRSelectionBackgroundMovie() or nil
if not movie and type(LessonByDJMovie) == "function" then movie = LessonByDJMovie() end
-- 2026-10-09: 曲の全画面 BGA をテーマが代わりに再生する(ループさせない)。判定と元の BGA を切るのは underlay。
--   見た目を変えないため、エンジンの BGA と同じく画面いっぱいに引き伸ばし、
--   本体の「背景の明るさ」(BGBrightness)と同じ暗さの黒を上に重ねる(このレイヤーは本体の暗幕より上のため)。
--   開始は BGCHANGES の拍(エンジンの自動割り当ては beat 0)。それまでは黒。
local songMode = false
local startBeat = 0
local dimAlpha = 0
local endSec = nil   -- 曲の BGA の長さ(秒)。終わったら映像を消して黒にする(2026-10-09 ユーザー指定)。分からなければ最後のコマで止まる
local function ReadDim()
	local okB, b = pcall(function() return PREFSMAN:GetPreference("BGBrightness") end)
	if okB and type(b) == "number" then dimAlpha = math.max(0, math.min(1, 1 - b)) end
end
if not movie and type(GAMEPLAY_SONG_BGA) == "table" and type(GAMEPLAY_SONG_BGA.path) == "string" then
	movie = GAMEPLAY_SONG_BGA.path
	startBeat = tonumber(GAMEPLAY_SONG_BGA.beat) or 0
	songMode = true
	ReadDim()
	endSec = tonumber(GAMEPLAY_SONG_BGA.dur)
end
-- 2026-10-11: コース / 段位でも曲ごとにテーマが再生する(4:3 の両端のぼかしをコースにも)。
--   ScreenGameplay はコース 1 本で 1 回しか作られないので、CurrentSongChanged(エンジンが曲の背景を読み直すより前)で
--   CourseSongDecide(Scripts/07 DanceStages.lua)を見て、動画を読み直す / 隠す。SongBackgrounds もここで書く
--   (背景レイヤーの DanceStage の読み直しも同じ答えを書くので、配達の順に依存しない)。
local courseMode = (not movie) and GAMESTATE:IsCourseMode() and type(CourseSongDecide) == "function"
	and SONG_BGA_TAKEOVER == true and SONG_BGA_COURSE == true
if courseMode then songMode = true ReadDim() end
if not movie and not courseMode then return Def.Actor{} end
if movie then
	Trace("[BGMovie] 背景動画を暗幕より上に描きます: " .. movie .. (songMode and (" (曲の BGA beat=" .. startBeat .. " 暗さ=" .. dimAlpha .. ")") or ""))
else
	Trace("[BGMovie] コース: 曲ごとに背景動画を判定します(暗さ=" .. dimAlpha .. ")")
end
do
	local started = false
	local elapsed = 0
	local ended = false
	local fill = false
	local active = (movie ~= nil)   -- コースで今の曲をテーマが再生しているか
	local armed = true              -- コース: 曲が始まる前の拍を一度見てから動かす(前の曲の拍で即座に始めない)
    -- ModernFFMPEG anchors gameplay movie time at first decode. Loading during
    -- the negative music lead-in makes resume jump ahead by that lead-in.
    -- Standalone song movies are first loaded at their declared start beat.
    local deferredDriver = false
    if type(ProductVersion)=="function" then
        local ok,version=pcall(ProductVersion)
        deferredDriver=ok and tostring(version):match("^0%.5")~=nil
    end
    -- 0.4 uses MiniFFMpeg: retain its established preloaded-movie path.
    local pendingMovie = (songMode and not courseMode and deferredDriver) and movie or nil

-- 本体の大きさ。fill(両端を埋めるか)を決める
local function LayoutMain(s, layoutSong)
	if ITG_MOVIE_AUDIT then s:stoptweening() end -- discard a previous course song's pending reveal
	s:Center():diffusealpha(0)
	fill = false
	local fitted = false
	local ok, w, h = pcall(function() return s:GetWidth(), s:GetHeight() end)
	local sized = ok and type(w) == "number" and type(h) == "number" and w > 0 and h > 0
	if BGV_FIT_WIDTH and not songMode and sized then
		s:zoomto(SCREEN_WIDTH, SCREEN_WIDTH * h / w)
		fitted = true
	elseif songMode and sized and type(SongBackgroundVideoLayout)=="function" then
        -- Song takeover and course takeover already exclude the selected video stage.
        local song=layoutSong or GAMESTATE:GetCurrentSong()
        local mode=SongBackgroundVideoLayout(song,w,h,false)
        if mode=="fit_width" then
            s:zoomto(SCREEN_WIDTH,SCREEN_WIDTH*h/w)
            fitted=true
        elseif mode=="fit_height_black" or mode=="fit_height_blur" then
            s:zoomto(SCREEN_HEIGHT*w/h,SCREEN_HEIGHT)
            fitted=true
            fill=mode=="fit_height_blur" and FILL_ENABLE
        elseif mode=="native_wide" then
            s:FullScreen()
            fitted=true
        end
        if mode then Trace("[BGMovieLayout] " .. tostring(song:GetDisplayFullTitle()) .. " " .. mode) end
    end
    if not fitted and songMode and FILL_ENABLE and sized and (w/h)<FILL_ASPECT then
		-- 縦横比のまま縦いっぱい。横の余りは BGFill が埋める
		s:zoomto(SCREEN_HEIGHT * w / h, SCREEN_HEIGHT)
		fitted = true
		fill = true
		Trace(string.format("[BGMovie] %dx%d なので両端を埋めます", w, h))
	end
	if not fitted then s:FullScreen() end
	-- 曲が始まるまでは止めておく(音と映像の頭をそろえる)。
	-- IMPORTANT: RageTexture:position() で合わせ直してはいけない(→ docs/ddr-selection.md。
	--            av_seek_frame が BACKWARD|ANY で飛ぶので高速再生 + ループになる)。
	pcall(function()
		local tex = s:GetTexture()
		tex:rate(0)
		tex:loop(BGV_LOOP)
	end)
end

-- 埋める層に本体と同じテクスチャを持たせる(本体を読み込んだ後に呼ぶ)
local function SetupFill(root)
	local main = root:GetChild("DDRSelectionBG")
	local fillFrame = root:GetChild("BGFill")
	local aft = root:GetChild("BGBlurAFT")
	if fillFrame then
		fillFrame:diffusealpha(0)
		local v = fillFrame:GetChild("BGBlurView")
		if v then v:visible(false) end
		for i = 1, #FILL_OFFSETS do
			local c = fillFrame:GetChild("BGFillCopy" .. i)
			if c then c:visible(false) end
		end
	end
	if main and fillFrame and fill then
		if aft then aft:visible(true) end
		local okT, tex = pcall(function() return main:GetTexture() end)
		local w, h = main:GetWidth(), main:GetHeight()
		-- 縮小して引き伸ばす方式: 描画先の中のコピーに動画を持たせ、表示用の絵に描画先を貼る
		local blurOK = false
		if aft and okT and tex then
			blurOK = pcall(function()
				local bw, bh = FILL_BLUR_W, FILL_BLUR_W * 9 / 16
				local c = aft:GetChild("BGBlurSrc")
				c:SetTexture(tex)
				c:zoomto(bw, bw * h / w)
				c:xy(bw / 2, bh / 2)
				local atex = aft:GetTexture()
				if not atex then error("描画先のテクスチャが無い") end
				local d = fillFrame:GetChild("BGBlurView")
				d:SetTexture(atex)
				d:zoomto(SCREEN_WIDTH, SCREEN_HEIGHT):Center():visible(true)
			end)
		end
		if blurOK then
			Trace("[BGMovie] 両端は縮小して引き伸ばす方式でぼかします " .. FILL_BLUR_W .. "px")
		else
			-- 予備: ずらし重ね
			if aft then aft:visible(false) end
			Trace("[BGMovie] 描画先が使えないので、ずらし重ねで埋めます")
			for i = 1, #FILL_OFFSETS do
				local c = fillFrame:GetChild("BGFillCopy" .. i)
				if c and okT and tex then
					c:SetTexture(tex)
					c:zoomto(SCREEN_WIDTH, SCREEN_WIDTH * h / w)
					c:xy(SCREEN_CENTER_X + FILL_OFFSETS[i][1], SCREEN_CENTER_Y + FILL_OFFSETS[i][2])
					c:visible(true)
				end
			end
		end
	elseif aft then
		aft:visible(false)   -- 埋めない動画では描画先も描かない
	end
end

-- 黒・暗さ・本体・埋める層の表示をまとめて切り替える(コース用)
local function ShowLayers(root, on)
	for _, name in ipairs({ "BGBlack", "DDRSelectionBG", "BGFill" }) do
		local c = root:GetChild(name)
		if c then c:visible(on) end
	end
	local aft = root:GetChild("BGBlurAFT")
	if aft and not on then aft:visible(false) end
	local dim = root:GetChild("BGDim")
	if dim then dim:visible(on and dimAlpha > 0) end
end

return Def.ActorFrame{
	InitCommand=function(s)
		started, elapsed, ended = false, 0, false
		if courseMode and not movie then
			active, armed = false, false
			ShowLayers(s, false)
		else
			SetupFill(s)
		end
		s:SetUpdateFunction(function(self, dt)
			if ended or not active then return end
			if started then
				if endSec then
					elapsed = elapsed + (dt or 0)
					if elapsed >= endSec - END_MARGIN then
						ended = true
						local spr = self:GetChild("DDRSelectionBG")
						if spr then spr:visible(false) end
						local ff = self:GetChild("BGFill")
						if ff then ff:visible(false) end
						local af = self:GetChild("BGBlurAFT")
						if af then af:visible(false) end
						Trace("[BGMovie] 動画が終わったので黒にします " .. string.format("%.2f", elapsed) .. " 秒")
					end
				end
				return
			end
			if songMode then
				local beat = -9999
				pcall(function() beat = GAMESTATE:GetSongPosition():GetSongBeat() end)
				if beat < startBeat then armed = true return end
				if not armed then return end
			else
				local sec = -9999
				pcall(function() sec = GAMESTATE:GetSongPosition():GetMusicSeconds() end)
				if sec < BGV_START_AT then return end
			end
			local spr = self:GetChild("DDRSelectionBG")
			if not spr then return end
            if pendingMovie then
                local path=pendingMovie
                local ok,err=pcall(function()
                    spr:Load(path)
                    LayoutMain(spr)
                end)
                if not ok then
                    ended=true
                    ShowLayers(self,false)
                    Trace("[BGMovie] deferred load failed " .. tostring(path) .. " " .. tostring(err))
                    return
                end
                pendingMovie=nil
                SetupFill(self)
                Trace("[BGMovie] loaded at start beat " .. tostring(startBeat) .. " " .. tostring(path))
            end
            started = true
			if ITG_MOVIE_AUDIT then
				Trace("[MovieCompat] gameplay rate=1 music="..tostring(GAMESTATE:GetSongPosition():GetMusicSeconds())
					.." beat="..tostring(GAMESTATE:GetSongPosition():GetSongBeat()).." movie="..tostring(movie))
			end
			-- 映像を動かし始める(rate が無い環境では最初から流れている = pcall で握る)
			pcall(function() spr:GetTexture():rate(1) end)
			if ITG_MOVIE_AUDIT then
				spr:sleep(ITG_FIRST_FRAME_DELAY):queuecommand("ITGMovieReveal")
			else
				if BGV_FADE_IN > 0 then spr:linear(BGV_FADE_IN):diffusealpha(1) else spr:diffusealpha(1) end
				local ff = self:GetChild("BGFill")
				if ff and fill then ff:diffusealpha(1) end
			end
		end)
	end,
	-- コース: 曲が変わるたびに判定して読み直す
	CurrentSongChangedMessageCommand=function(s)
		if not courseMode then return end
		local song = GAMESTATE:GetCurrentSong()
		if not song then return end
		local d = CourseSongDecide(song)
		if not d then return end
		PREFSMAN:SetPreference('SongBackgrounds', d.songBackgrounds)
		local spr = s:GetChild("DDRSelectionBG")
		-- 前の曲の動画は止める(隠れたまま裏でデコードし続けないように)
		if ITG_MOVIE_AUDIT and spr then spr:stoptweening():diffusealpha(0) end
		if spr and active then pcall(function() spr:GetTexture():rate(0) end) end
		started, elapsed, ended, armed = false, 0, false, false
		local t = d.takeover
		if not t or not spr then
			active = false
			ShowLayers(s, false)
			Trace("[BGMovie] コース: この曲はテーマの動画を使いません " .. tostring(song:GetDisplayFullTitle()))
			return
		end
		local ok, err = pcall(function()
			spr:Load(t.path)
			LayoutMain(spr, song)
		end)
		if not ok then
			active = false
			ShowLayers(s, false)
			PREFSMAN:SetPreference('SongBackgrounds', true)
			Trace("[BGMovie] コース: 動画を読めませんでした " .. tostring(t.path) .. " " .. tostring(err))
			return
		end
		startBeat = tonumber(t.beat) or 0
		endSec = tonumber(t.dur)
		active = true
		ShowLayers(s, true)
		SetupFill(s)
		Trace("[BGMovie] コース: 背景動画 " .. tostring(t.path) .. " beat=" .. startBeat .. " 長さ=" .. tostring(endSec))
	end,
	Def.Quad{
		Name = "BGBlack",
		InitCommand=function(s) s:FullScreen():diffuse(Color.Black) end,
	};
	-- 縮小用の描画先(画面には何も描かない。毎フレーム中身を小さなテクスチャへ描く)。
	-- IMPORTANT: BGFill(初めは透明)の外に置く。親の透明度が描き込みに乗るのを避けるため
	Def.ActorFrameTexture{
		Name = "BGBlurAFT",
		InitCommand=function(s)
			s:SetTextureName("SongBGABlur" .. tostring(math.random(10000000)))
			s:SetWidth(FILL_BLUR_W)
			s:SetHeight(FILL_BLUR_W * 9 / 16)
			s:EnableAlphaBuffer(false)
			s:Create()
		end,
		Def.Sprite{ Name = "BGBlurSrc" },
	};
	-- 横の余りを埋める層(Init は親の Init でテクスチャを受け取る。それまでは何も出さない)
	(function()
		local f = Def.ActorFrame{ Name = "BGFill", InitCommand=function(s) s:diffusealpha(0) end }
		f[#f + 1] = Def.Sprite{ Name = "BGBlurView", InitCommand=function(s) s:visible(false) end }
		for i = 1, #FILL_OFFSETS do
			f[#f + 1] = Def.Sprite{ Name = "BGFillCopy" .. i, InitCommand=function(s) s:diffusealpha(FILL_ALPHA):visible(false) end }
		end
		f[#f + 1] = Def.Quad{ InitCommand=function(s) s:FullScreen():diffuse(Color.Black):diffusealpha(FILL_DIM) end }
		return f
	end)(),
	Def.Sprite{
		Name="DDRSelectionBG",
		ITGMovieRevealCommand=function(s)
			if not ITG_MOVIE_AUDIT or not active or ended then return end
			s:diffusealpha(1)
			local ff=s:GetParent():GetChild("BGFill")
			if ff and fill then ff:diffusealpha(1) end
			Trace("[MovieFirstFrame] gameplay reveal allowance="..ITG_FIRST_FRAME_DELAY.." movie="..tostring(movie))
		end,
		InitCommand=function(s)
            if pendingMovie then s:diffusealpha(0) return end
			if not movie then s:diffusealpha(0) return end   -- コース: 曲が決まってから読む
			s:Load(movie)
			LayoutMain(s)
		end,
	};
	-- 曲の BGA のときだけ: 本体の背景の明るさと同じ暗さ
	Def.Quad{
		Name = "BGDim",
		Condition = songMode and dimAlpha > 0,
		InitCommand=function(s) s:FullScreen():diffuse(Color.Black):diffusealpha(dimAlpha) end,
	};
}
end

-- ITGmania: song movies on the stage's screens share one texture. Start it
-- with the song, and let only one Sprite advance that shared movie clock.
-- StageMovies, jackets and other engines retain their loader's behavior.
function CreateDanceStageMovieSync(song)
	if type(ProductFamily)~="function" or ProductFamily()~="ITGmania" or not song then return nil end
	local music=song:GetMusicPath()
	if type(music)~="string" then return nil end
	local function canonical(p) return string.lower((string.gsub(p,"\\","/"))) end
	local movie=nil
	for _,ext in ipairs({"mp4","avi","mov","m2ts","m2v","wmv","mpg","mpeg"}) do
		local path=string.sub(music,1,-4)..ext
		if FILEMAN:DoesFileExist(path) then movie=path break end
	end
	if not movie then return nil end
	local movieKey=canonical(movie)
	local startBeat=0
	if type(SongSimfileChanges)=="function" then
		local changes=SongSimfileChanges(song)
		local found=nil
		for _,entry in ipairs(changes and changes.bg or {}) do
			local path=entry.file or ""
			if string.sub(path,1,1)~="/" then path=song:GetSongDir()..path end
			if canonical(path)==movieKey and (not found or entry.beat<found) then found=entry.beat end
		end
		startBeat=found or 0
	end
	local groups,byTexture={},{}
	local unsupported=false
	local function register(sprite)
		if type(sprite.SetDecodeMovie)~="function" then
			if not unsupported then Trace("[StageMovieSync] unsupported SetDecodeMovie "..movie) end
			unsupported=true
			return
		end
		local tex=sprite:GetTexture()
		if not tex then return end
		local key=tostring(tex)
		local group=byTexture[key]
		if not group then
			group={texture=tex,owner=sprite,sprites={}}
			byTexture[key]=group;groups[#groups+1]=group
			tex:rate(0)
			-- Reset once per texture, including cached textures from a preceding song.
			tex:position(0)
		end
		group.sprites[#group.sprites+1]=sprite
		sprite:SetDecodeMovie(false):visible(false)
		tex:rate(0)
	end
	local function wrap(def)
		if type(def)~="table" then return def end
		if type(def.Texture)=="string" and canonical(def.Texture)==movieKey then
			local init,on=def.InitCommand,def.OnCommand
			def.InitCommand=function(s,...)
				if init then init(s,...) end
				register(s)
			end
			def.OnCommand=function(s,...)
				if on then on(s,...) end
				if type(s.SetDecodeMovie)=="function" then s:SetDecodeMovie(false):visible(false);s:GetTexture():rate(0) end
			end
		end
		for _,child in ipairs(def) do wrap(child) end
		return def
	end
	local started,revealed=false,false
	local revealElapsed=0
	local armed=not GAMESTATE:IsCourseMode()
	local controller=Def.ActorFrame{
		OnCommand=function(s)
			local count=0
			for _,g in ipairs(groups) do count=count+#g.sprites;g.texture:rate(0) end
			Trace("[StageMovieSync] armed sprites="..count.." textures="..#groups.." beat="..startBeat.." movie="..movie)
			s:SetUpdateFunction(function(self,dt)
				if #groups==0 or unsupported then self:SetUpdateFunction(nil);return end
				if GAMESTATE:GetCurrentSong()~=song then return end
				local pos=GAMESTATE:GetSongPosition()
				if not started then
					if pos:GetSongBeat()<startBeat then armed=true;return end
					if not armed then return end
					for _,g in ipairs(groups) do g.owner:SetDecodeMovie(true);g.texture:rate(1) end
					started=true
					Trace("[StageMovieSync] start music="..pos:GetMusicSeconds().." beat="..pos:GetSongBeat().." movie="..movie)
					return
				end
				-- Match the verified ITGmania fullscreen movie upload allowance.
				revealElapsed=revealElapsed+(dt or 0)
				if not revealed and revealElapsed>=0.08 then
					for _,g in ipairs(groups) do for _,sprite in ipairs(g.sprites) do sprite:visible(true) end end
					revealed=true
					Trace("[StageMovieSync] reveal music="..pos:GetMusicSeconds().." movie="..movie)
					self:SetUpdateFunction(nil)
				end
			end)
		end,
	}
	return {Wrap=wrap,Controller=controller}
end

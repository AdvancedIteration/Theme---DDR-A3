-- Attract mode never joins a player or mutates profile options.
local now=...
local notes={{23,4},{25,1},{27,3},{27.5,3},{29,2},{29.5,2},{32,3},{32.5,3},{33,3},{38,2,40}}
local buttons={"Left","Down","Up","Right"}
local skin=LessonDefaultSkin():lower()
local sch=skin:lower()=="sch-normal-rainbow"
local guidelines=GuideLineCommonMode()
local bodyHeight=skin:lower()=="default" and 32 or 128
local capHeight=skin:lower()=="default" and 32 or 64
local segments=math.ceil(256/bodyHeight)
local function art(path)
	return THEME:GetPathB("ScreenGameplay","decorations/"..path)
end
local angles={90,0,180,-90}
-- Some engines shadow the outer Player thread variable with nil when
-- loading a skin before anyone has joined. Supply the side only during
-- synchronous NoteSkin construction, including nested LoadActor calls.
local function skinActor(pn,button,part)
    local previousVar=Var
    Var=function(key)
        if key=="Player" then return previousVar(key) or pn end
        return previousVar(key)
    end
    local ok,actor=pcall(function()
        return NOTESKIN:LoadActorForNoteSkin(button,part,skin)
    end)
    Var=previousVar
    if ok and type(actor)=="table" then return actor end
    Trace("[LessonDemo] "..skin.." "..button.." "..part.." unavailable: "..tostring(actor))
end
local function arrow(col,part,pn)
	if sch then
		local path=NOTESKIN:GetPathForNoteSkin("_down","tap note model",skin)
		return Def.Model{Name="Tap",Meshes=path,Materials=path,Bones=path,
			InitCommand=function(s) s:rotationz(angles[col]):cullmode("CullMode_None"):ztest(false):zwrite(false) end}
	end
	if skin:lower()=="default" then
		return Def.Sprite{Texture=NOTESKIN:GetPathForNoteSkin("",part=="Receptor" and "_receptor" or "_arrow",skin),
			InitCommand=function(s) s:pause():setstate(0):rotationz(angles[col]) end}
	end
	return skinActor(pn,buttons[col],part) or Def.Actor{}
end
local function receptor(col,pn)
	if sch then
		-- The gameplay receptor queries a live player's NoteField. Use its
		-- own sheet here with an independent beat clock.
		return Def.Sprite{
			Name="Face",Texture=NOTESKIN:GetPathForNoteSkin("_Down","Go Receptor",skin),
			InitCommand=function(s) s:pause():setstate(2):rotationz(angles[col]) end,
		}
	end
	return arrow(col,"Receptor",pn)
end
-- Full Beginner chart: 44 judged rows and one hold end.
local function updateScore(self,count,finished)
    self:GetParent():GetChild("LessonHUD"):playcommand("LessonScore",{
        score=DDRScoreFromCounts(45,count,0,0,0,finished and 1 or 0,0)
    })
end
local t=Def.ActorFrame{}
for side=1,2 do
	local left=side==1
	local x=left and 187 or SCREEN_WIDTH-187
	local pn=left and PLAYER_1 or PLAYER_2
	local function lane(i) return (i-2.5)*64 end
	local field=Def.ActorFrame{
		Def.Sprite{Name="Filter",Texture=art("ScreenFilter/single"),InitCommand=function(s) s:y(SCREEN_CENTER_Y):zoom(.67):diffusealpha(LessonFilterAlpha()):visible(false) end},
	}
	if guidelines~="Off" then
		for i=0,8 do
			field[#field+1]=Def.Quad{
				Name="Bar"..i,InitCommand=function(s) s:setsize(256,1.5):visible(false) end,
			}
		end
	end
	for i=1,4 do
		field[#field+1]=Def.ActorFrame{
			Name="Zone"..i,InitCommand=function(s) s:xy(lane(i),80) end,receptor(i,pn)
		}
	end
	-- Tile the four-beat hold at the skin’s native scale. Keep the
	-- terminal chevron anchored to the tail as the sustained part shortens.
	for _,state in ipairs({"Inactive","Active"}) do
		local hold=Def.ActorFrame{Name=state,InitCommand=function(s) s:x(lane(2)):visible(false) end}
		for k=1,segments do
			hold[#hold+1]=Def.Sprite{
				Name="Body"..k,Texture=NOTESKIN:GetPathForNoteSkin("Down","Hold Body "..state,skin),
				InitCommand=function(s) s:valign(1):zoomto(64,bodyHeight) end,
			}
		end
		hold[#hold+1]=Def.Sprite{
			Name="Cap",Texture=NOTESKIN:GetPathForNoteSkin("Down","Hold BottomCap "..state,skin),
			InitCommand=function(s) s:valign(0):zoomto(64,capHeight) end,
		}
		if sch then
			hold[#hold+1]=Def.Sprite{
				Name="Head",Texture=NOTESKIN:GetPathForNoteSkin("Down","Hold Head "..state,skin),
				InitCommand=function(s) s:pause():setstate(0):zoomto(64,64) end,
			}
		end
		field[#field+1]=hold
	end
	for i,n in ipairs(notes) do
		field[#field+1]=Def.ActorFrame{
			Name="Note"..i,InitCommand=function(s) s:x(lane(n[2])) end,(sch and n[3]) and Def.Actor{} or arrow(n[2],"Tap Note",pn)
		}
	end
	-- Replay perfect inputs locally. ScreenAttract has no joined players.
	local explosions={}
	for col,button in ipairs(buttons) do
        local actor=skinActor(pn,button,"Explosion")
        if actor then
			field[#field+1]=Def.ActorFrame{
				Name="Effect"..col, InitCommand=function(s) s:xy(lane(col),80) end,actor,
			}
			explosions[col]=true
		end
		if left then Trace("[LessonDemo] "..button.." explosion="..tostring(explosions[col] or false)) end
	end
	local holding=false
	field[#field+1]=Def.Sprite{
		Name="Judge",Texture=THEME:GetPathG("Player","judgment/Judgment Normal"),
		InitCommand=function(s) s:y(165):pause():setstate(0):diffusealpha(0) end,
		MarvelousCommand=THEME:GetMetric("Judgment","JudgmentW1Command"),
	}
	field[#field+1]=Def.ActorFrame{
		Name="Combo",InitCommand=function(s) s:y(SCREEN_CENTER_Y+38) end,
		LoadActor(THEME:GetPathG("Player","combo")),
	}
	local previous=0
	field.InitCommand=function(s)
		s:x(x):SetUpdateFunction(function(self)
			local sec=now()
			local ready=LessonFieldReady(sec)
			local phase=(sec*2)%1
			local pulse=phase<.1 or phase>=.9
			self:GetChild("Filter"):visible(ready)
			if guidelines~="Off" then
				local beat=sec*2-(guidelines=="Border" and .5 or 0)
				for i=0,8 do
					local y=80+(i-1-beat%1)*64
					self:GetChild("Bar"..i):visible(ready):y(y):diffusealpha((math.floor(beat)+i-1)%4==0 and .85 or .25)
				end
			end
			local count,hit,zone=0,-5,0
			for i,n in ipairs(notes) do
				local gap=(n[1]-sec)*128
				local y=80+(n[3] and math.max(0,gap) or gap)
				local visible=sec<(n[3] or n[1]) and y<SCREEN_HEIGHT+35
				local note=self:GetChild("Note"..i):y(y):visible(visible)
				if sch and visible and not n[3] then
					-- AnimationLength=2 beats at 120 BPM, even when no song is joined.
					note:GetChild("Tap"):position(sec%1)
				end
				if n[3] then
					local tail=80+(n[3]-sec)*128
					local cap=tail-(sch and 32 or 0)
					local active=gap<=0
					for _,state in ipairs({"Inactive","Active"}) do
						local show=(active==(state=="Active")) and sec<n[3] and y<SCREEN_HEIGHT+35
						local hold=self:GetChild(state):visible(show)
						if show then
							for k=1,segments do
								local edge=cap-bodyHeight*(k-1)
								hold:GetChild("Body"..k):y(edge):visible(edge>y):croptop(math.min(1,math.max(0,1-(edge-y)/bodyHeight)))
							end
							hold:GetChild("Cap"):y(cap):croptop(math.max(0,(y-cap)/capHeight))
							if sch then hold:GetChild("Head"):y(y) end
						end
					end
				end
				if gap<=0 then count,hit,zone=i,n[1],n[2] end
			end
			local dt=sec-hit
			for i=1,4 do
				local a=math.max(0,1-dt*6)
				local receptor=self:GetChild("Zone"..i)
				if sch then receptor:GetChild("Face"):setstate(ready and (pulse and 0 or 1) or 2) end
				local hitGlow=not explosions[i] and i==zone and (holding and .65 or a) or 0
				local blink=not sch and ready and pulse and .38 or 0
				receptor:glow({1,1,1,math.max(hitGlow,blink)})
				receptor:zoom(i==zone and 1-.1*math.min(1,math.max(0,1-(dt-1/60)*15)) or 1)
			end
			local hold=notes[#notes]
			local down=sec>=hold[1] and sec<hold[3]
			if down~=holding and explosions[hold[2]] then
				local effect=self:GetChild("Effect"..hold[2])
                effect:playcommand(down and "HoldingOn" or "HoldingOff")
                if not down then effect:playcommand("Held") end
			end
			if left and (count~=previous or (holding and not down)) then
                updateScore(self,count,sec>=hold[3])
            end
            holding=down
			if count~=previous then
				if explosions[zone] then
					local effect=self:GetChild("Effect"..zone)
					effect:playcommand("Bright"):playcommand("W1")
				end
				previous=count
				self:GetChild("Judge"):finishtweening():y(165):playcommand("Marvelous")
				self:GetChild("Combo"):playcommand("Combo",{Combo=count})
			end
        end)
    end
    t[#t+1]=field
end
t[#t+1]=Def.ActorFrame{
    Name="LessonHUD",
    LoadActor(art("StageFrame"),"lesson-demo"),
    LoadActor(art("lifeframe"),PLAYER_1,"lesson-demo"),
    LoadActor(art("lifeframe"),PLAYER_2,"lesson-demo"),
    LoadActor(art("ScoreFrame"),"lesson-demo"),
}
return t

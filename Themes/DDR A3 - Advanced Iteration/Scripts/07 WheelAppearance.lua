DDRWheelAppearance = {
    WhiteHold=2/30, WhiteFade=6/30, WhiteZoom=0.96,
    BodyFrom=0.50, BodyGrow=4/30, MaxStep=1/30,
    -- Growth fractions control spread/haze; the pulse fade uses source time.
    PulseEnd=0.75, PulseSpreadX=1.55, PulseSpreadY=1.30,
    HazeImageEnd=0.75, HazeFrameEnd=0.90,
    HazeHaloAlpha=0.65, HaloFadeStart=0.35, HaloEnd=0.94,
    HaloBaseZoom=0.94, HaloSpread=1.08,
    BarHold=3/30, BarFade=5/30,
    BadgeStart=8/30, BadgeReveal=2/30, BadgeSettle=2/30,
    BandReveal=1/30, DetailsGrow=2/30, -- Expand each badge vertically about its own final center.
    BadgeFromX=-0.36, BadgeShiftX=0.225, BadgeShiftY=1.00,
    BadgeCropFrom=0.81, BadgeCropTo=0.225,
}
local A=DDRWheelAppearance
function A.Held(params)
    return math.max(0,math.min(A.WhiteHold,tonumber(params and params.whiteHeld) or 0))
end
function A.White(self,params)
    if self.appearanceControlled then return end
    self:stoptweening():diffusealpha(1):sleep(A.WhiteHold-A.Held(params))
        :linear(A.WhiteFade):diffusealpha(0)
end
local function BadgePose(self,t)
    local x,y=self.appearanceBadgeX,self.appearanceBadgeY
    local w,h=self.appearanceBadgeW,self.appearanceBadgeH
    if self.appearanceVersionBand then
        local start=A.BadgeStart+A.BadgeReveal+A.BadgeSettle
        local p=math.max(0,math.min(1,(t-start)/A.BandReveal))
        self:xy(x,y):cropleft(0):cropright(0):cropbottom(1-p):diffusealpha(t>=start and 1 or 0)
        return
    end
    if t>=A.BadgeStart+A.BadgeReveal+A.BadgeSettle then
        self:xy(x,y):cropleft(0):cropright(0):diffusealpha(1)
        return
    end
    local p=math.max(0,math.min(1,(t-A.BadgeStart)/A.BadgeReveal))
    self:xy(x+w*(A.BadgeFromX+(A.BadgeShiftX-A.BadgeFromX)*p),y+h*A.BadgeShiftY)
        :cropleft(A.BadgeCropFrom+(A.BadgeCropTo-A.BadgeCropFrom)*p):cropright(0)
        :diffusealpha(t>=A.BadgeStart and 1 or 0)
end
local function ClearHaze(haze)
    if not haze then return end
    if haze.image then haze.image:visible(false):diffusealpha(0) end
    if haze.frame then haze.frame:visible(false):glow(1,1,1,0) end
    if haze.halo then haze.halo:visible(false):zoom(A.HaloBaseZoom):diffusealpha(0) end
end
local function Progress(value,first,last)
    return math.max(0,math.min(1,(value-first)/(last-first)))
end
local function ShowDetails(self,shown,refresh,growth)
    if type(self.GetChild)~="function" then return end
    -- Only the containers are gated. Individual chart/FLARE visibility stays intact.
    for _,name in ipairs({"DifficultyBadges","FlareBadges","ExtraBadges"}) do
        local group=self:GetChild(name)
        if group then
            group:visible(shown)
            if shown and refresh then group:playcommand("WheelDetailsReady") end
            if growth~=nil then group:playcommand("WheelDetailsScale",{growth=growth}) end
        end
    end
end
local function Paint(self,state)
    local t=state.elapsed
    local p=Progress(t,A.WhiteHold,A.WhiteHold+A.BodyGrow)
    -- Keep the accepted growth, including one pose just before full size.
    -- A 30Hz/long frame must not collapse that pose into the final-size frame.
    if not state.clearPoseShown and p>=A.HaloEnd then
        p=A.HaloEnd
        state.clearPoseShown=true
    end
    self:zoom(A.BodyFrom+(1-A.BodyFrom)*p):diffusealpha(t>=A.WhiteHold and 1 or 0)
    if state.white then
        -- Keep the spreading light above the card until NEW/the band starts.
        local fade=Progress(t,A.WhiteHold,A.WhiteHold+A.WhiteFade)
        local spread=Progress(p,0,A.PulseEnd)
        if fade<1 then
            state.white:zoomx(A.WhiteZoom+(A.PulseSpreadX-A.WhiteZoom)*spread)
                :zoomy(A.WhiteZoom+(A.PulseSpreadY-A.WhiteZoom)*spread):diffusealpha(1-fade)
        else
            -- Restore the next opening's initial pulse size while invisible.
            state.white:diffusealpha(0):zoom(A.WhiteZoom)
        end
    end
    if state.haze and not state.hazeEnded then
        if p>=A.HaloEnd then
            ClearHaze(state.haze)
            state.hazeEnded=true
        else
            local h=state.haze
            local image=1-Progress(p,0,A.HazeImageEnd)
            local frame=1-Progress(p,0,A.HazeFrameEnd)
            local halo=A.HazeHaloAlpha*(1-Progress(p,A.HaloFadeStart,A.HaloEnd))
            if h.image then h.image:visible(image>0):diffusealpha(image) end
            if h.frame then h.frame:visible(frame>0):glow(1,1,1,frame) end
            if h.halo then
                h.halo:visible(halo>0):zoom(A.HaloBaseZoom*(1+(A.HaloSpread-1)*Progress(p,0,A.HaloEnd)))
                    :diffusealpha(halo)
            end
        end
    end
    for _,badge in ipairs(state.badges) do BadgePose(badge,t) end
    local detailsStart=A.BadgeStart+A.BadgeReveal+A.BadgeSettle
    if not state.detailsFinished and t>=detailsStart then
        local growth=Progress(t,detailsStart,detailsStart+A.DetailsGrow)
        ShowDetails(self,true,not state.detailsShown,growth)
        state.detailsShown=true
        state.detailsFinished=growth>=1
    end
end

function A.ResetContent(self)
    self:SetUpdateFunction(nil)
    local state=self.appearanceTimeline
    if state then
        ClearHaze(state.haze)
        for _,badge in ipairs(state.badges) do A.ResetBadge(badge) end
        if state.white then
            state.white.appearanceControlled=nil
            state.white:stoptweening():zoom(A.WhiteZoom):diffusealpha(0)
        end
    end
    self.appearanceTimeline=nil
    ShowDetails(self,true,false,1)
    self:stoptweening():visible(true):zoom(1):diffusealpha(1)
end
function A.Content(self,params,white)
    A.ResetContent(self)
    local haze
    if type(self.GetChild)=="function" then
        haze={image=self:GetChild("JacketHaze"),frame=self:GetChild("FrameHaze"),halo=self:GetChild("GrowingHaze")}
    end
    local state={elapsed=A.Held(params),first=true,white=white,badges={},haze=haze}
    self.appearanceTimeline=state
    self:stoptweening():visible(true)
    ShowDetails(self,false,false,0)
    if white then white:stoptweening();white.appearanceControlled=true end
    Paint(self,state)
    self:SetUpdateFunction(function(actor,dt)
        -- This update may carry the delta from the synchronous jacket loading
        -- that finished before the animation was created. Do not consume it.
        if state.first then state.first=false;return end
        state.elapsed=state.elapsed+math.max(0,math.min(tonumber(dt) or 0,A.MaxStep))
        Paint(actor,state)
        if state.elapsed>=math.max(A.WhiteHold+A.BodyGrow,A.WhiteHold+A.WhiteFade,
            A.BadgeStart+A.BadgeReveal+A.BadgeSettle+A.DetailsGrow) then
            state.done=true
            actor.appearanceTimeline=nil
            if state.white then state.white.appearanceControlled=nil end
            actor:SetUpdateFunction(nil)
        end
    end)
end
function A.ResetBadge(self)
    if self.appearanceBadgeX~=nil then
        self:stoptweening():xy(self.appearanceBadgeX,self.appearanceBadgeY)
    end
    self:cropleft(0):cropright(0):cropbottom(0):diffusealpha(1)
end
function A.Badge(self,params)
    A.ResetBadge(self)
    local x,y=self:GetX(),self:GetY()
    self.appearanceBadgeX,self.appearanceBadgeY=x,y
    local w=self:GetWidth()*self:GetZoomX()
    local h=self:GetHeight()*self:GetZoomY()
    self.appearanceBadgeW,self.appearanceBadgeH=w,h
    local parent=type(self.GetParent)=="function" and self:GetParent() or nil
    local state=parent and parent.appearanceTimeline
    if state and not state.done then
        self:stoptweening()
        state.badges[#state.badges+1]=self
        BadgePose(self,state.elapsed)
        return
    end
    if self.appearanceVersionBand then
        local start=A.BadgeStart+A.BadgeReveal+A.BadgeSettle
        self:stoptweening():xy(x,y):cropleft(0):cropright(0):cropbottom(1):diffusealpha(0)
            :sleep(math.max(0,start-A.Held(params))):diffusealpha(1)
            :linear(A.BandReveal):cropbottom(0)
        return
    end
    -- Cropping and X translation keep the left reveal edge stationary while
    -- the letters slide right. The final step restores the complete badge.
    self:stoptweening():xy(x+w*A.BadgeFromX,y+h*A.BadgeShiftY)
        :cropleft(A.BadgeCropFrom):cropright(0):diffusealpha(0)
        :sleep(math.max(0,A.BadgeStart-A.Held(params))):diffusealpha(1)
        :linear(A.BadgeReveal):x(x+w*A.BadgeShiftX):cropleft(A.BadgeCropTo)
        :sleep(A.BadgeSettle):xy(x,y):cropleft(0)
end

-- Shared face for the native MenuTimer and the independent screen timers.
-- The atlases use the existing timer art with the approved warning colors and glow.
local RENDER_ZOOM = 0.646
local WARNING_SECONDS = 10
local FRAME_RATE = 30
local DIGIT_WHITE = {[-3]=.01,[-2]=.06,[-1]=.14,[0]=.27,[1]=.19,[2]=.10,[3]=.04,[4]=.025,
    [5]=.01,[6]=.0067,[7]=.0033}

-- Preserve the shared star art, with a feathered white/yellow core in native
-- geometry. Small color steps avoid a visible mask edge in OutFox 0.5.0.
function DDRStarVisual(path,additive)
    local rings={
        {0,{1,1,1,1}},{2.2,{1,1,1,1}},{3.1,{1,.999,.95,1}},
        {4,{1,.995,.76,1}},{4.9,{1,.99,.43,1}},{5.8,{1,.985,.13,1}},
        {6.7,{1,.98,.04,.65}},{7.8,{1,.98,.04,0}},
    }
    local vertices={}
    local function point(ring,side)
        local angle=side*math.pi/3
        return {{math.cos(angle)*ring[1],math.sin(angle)*ring[1],0},ring[2]}
    end
    for i=1,#rings-1 do for side=0,5 do
        local a,b=point(rings[i],side),point(rings[i],side+1)
        local c,d=point(rings[i+1],side),point(rings[i+1],side+1)
        for _,v in ipairs({a,c,d,a,d,b})do vertices[#vertices+1]=v end
    end end
    return Def.ActorFrame{
        Def.Sprite{ Name='StarArt',Texture=path,InitCommand=function(s)
            if additive then s:blend('BlendMode_Add')end
        end },
        Def.ActorMultiVertex{
            Name='SoftStarCore',
            InitCommand=function(s)
                s:SetDrawState{Mode='DrawMode_Triangles'};s:SetVertices(vertices)
                if additive then s:blend('BlendMode_Add')end
            end,
        },
    }
end

function MenuTimerSetVisualTime(timer, seconds)
    timer:GetChild("ClockFace"):playcommand("TimerSeconds", { seconds = seconds })
end

-- Native Stop can replace a positive remaining time with zero before Off
-- finishes fading. A normal expiry must be reachable during this update.
function MenuTimerForcedZero(previous, seconds, elapsed)
    return seconds <= 0 and previous and previous >= 1 and previous > (elapsed or 0) + .10
end

function MenuTimerVisual(native, modelOverride, warningAt)
    local warningThreshold = warningAt or WARNING_SECONDS
    local white = modelOverride == "blue" or (not modelOverride and MenuTimerNumberFont() == "BlueTimerNumbers")
    local model = white and "blue" or "gold"
    local received, lastSeconds, initialValue, zeroAge
    local frame, flashFrame, normalGlow, warningGlow, digits
    local host
    local plate,front
    local drawn, stoppedEarly

    local function Sprite(name, texture, state, shown, additive)
        return Def.Sprite {
            Name = name,
            Texture = THEME:GetPathG("", "MenuTimer frame/" .. model .. "_timer_" .. texture),
            InitCommand = function(s)
                s:pause():setstate(state):visible(shown)
                if additive then s:blend("BlendMode_Add"):diffusealpha(0) end
            end,
        }
    end

    local function DrawDigits(pair, value, warning, pulse, inset, opacity, whiteGlow)
        for i = 1, 2 do
            local digit = i == 1 and math.floor(value/10) or value%10
            local x = (i == 1 and -1 or 1) * (22.5 - inset)
            local main, tint, highlight = pair[i][1], pair[i][2], pair[i][3]
            local state = digit + (warning and 10 or 0)
            main:x(x):setstate(state):diffusealpha(opacity)
            tint:x(x):setstate(digit+20):diffusealpha(warning and pulse*opacity or 0)
            highlight:x(x):setstate(state):diffusealpha(whiteGlow*opacity)
        end
    end

    local function DigitLayers(self, name)
        return {self:GetChild(name), self:GetChild(name.."Tint"), self:GetChild(name.."Highlight")}
    end

    local function Update(self, dt)
        if not frame then
            frame = self:GetChild("Base")
            plate=self:GetChild("ColorPlate");front=self:GetChild("ColorFront")
            flashFrame = self:GetChild("FlashBase")
            normalGlow = self:GetChild("NormalGlow")
            warningGlow = self:GetChild("WarningGlow")
            digits = {
                {DigitLayers(self,"Tens"), DigitLayers(self,"Ones")},
                {DigitLayers(self,"NextTens"), DigitLayers(self,"NextOnes")},
            }
            if native then
                local parent = self:GetParent()
                if parent and type(parent.GetSeconds) == "function" then host = parent end
            end
        end

        local seconds = received
        if host then seconds = host:GetSeconds() end
        if type(seconds) ~= "number" then
            self:visible(false)
            lastSeconds, initialValue, zeroAge = nil, nil, nil
            return
        end
        seconds = math.max(0, seconds)
        if host then
            if not drawn and seconds == 0 then return end
            if MenuTimerForcedZero(lastSeconds, seconds, dt) then stoppedEarly = true end
            if stoppedEarly then
                if seconds == 0 then self:visible(false);return end
                lastSeconds, initialValue, zeroAge, stoppedEarly = nil, nil, nil, nil
            end
        end
        if seconds == lastSeconds and (seconds > 0 or zeroAge >= 10/FRAME_RATE) then return end
        local integer = math.ceil(seconds)
        local value = math.min(99, integer)
        local progress = integer - seconds
        local phase = math.floor(progress*FRAME_RATE + .5)
        if progress > .5 then phase = phase-FRAME_RATE end

        if lastSeconds == nil or seconds > lastSeconds+.001 then initialValue = integer end
        if integer ~= initialValue then initialValue = nil end
        if value > 0 then
            zeroAge = nil
        else
            zeroAge = zeroAge and zeroAge+dt or 0
            phase = math.floor(zeroAge*FRAME_RATE+.5)
        end
        lastSeconds = seconds
        if integer == initialValue and phase >= 0 then phase = 10 end

        local signed=value==0 and zeroAge or (progress>.5 and progress-1 or progress)
        if integer==initialValue then signed=.33 end -- entry/reset starts with readable, fully spread digits
        local width=.18
        -- Use the same boundary window for the entire flash, including its lead-in.
        local warning = value <= warningThreshold or
            (value == warningThreshold+1 and signed >= -width and signed < 0)
        frame:setstate(warning and 1 or 0)
        local age=math.max(0,signed)
        local shape=math.max(0,1-math.abs(signed)/width)
        if phase==10 then shape=0 end
        local tone=warning and {1,.04,.08,1} or white and {0.18,1,.65,1} or {1,1,.02,1}
        local z=.87+math.min(age/width,1)*.27
        plate:setstate(0):glow{tone[1],tone[2],tone[3],shape}:zoom(z):diffusealpha(0)
        local cover=.60
        front:setstate(0):glow{tone[1],tone[2],tone[3],shape*cover*math.max(0,1-age/.07)}:zoom(z):diffusealpha(0)
        frame:glow{1,warning and .12 or 1,warning and .16 or (white and 1 or .60),shape*.20}
        for _,pair in ipairs(digits)do for _,digit in ipairs(pair)do
         digit[1]:glow{1,1,1,shape*.10};digit[2]:glow{1,1,1,shape*.10}
        end end
        flashFrame:diffusealpha(0)

        local pulse = .5 + .5*math.cos(2*math.pi*(progress-.16))
        local crossfade = phase == -1 and value > 0
        local inset = signed>=0 and math.max(0,1-signed/.10)*7 or 0
        local whiteGlow = DIGIT_WHITE[phase] or 0
        DrawDigits(digits[1], value, warning, pulse, crossfade and 2 or inset, crossfade and .60 or 1, whiteGlow)
        DrawDigits(digits[2], math.max(0, value-1), warning, 1, 6, crossfade and .40 or 0, whiteGlow)

        local showGlow = phase >= -3 and phase < 10
        normalGlow:visible(showGlow and not warning)
        warningGlow:visible(showGlow and warning)
        if showGlow then
            local glow = warning and warningGlow or normalGlow
            glow:setstate(phase+4)
        end
        if host and not drawn then
            -- Keep the engine's digits until the replacement has drawn successfully.
            for _, name in ipairs({"Text1", "Text2"}) do
                local original = host:GetChild(name)
                if original then original:visible(false) end
            end
        end
        drawn = true
        self:visible(true)
    end

    return Def.ActorFrame {
        Name = "ClockFace",
        InitCommand = function(self)
            self:xy(4.5,18):zoom(RENDER_ZOOM):visible(false):SetUpdateFunction(Update)
        end,
        TimerSecondsCommand = function(self, args)
            received = args.seconds
            if received == nil and not native then self:visible(false) end
            if args.warningAt~=nil then warningThreshold=args.warningAt end
            if args.reset then lastSeconds,initialValue,zeroAge=nil,nil,nil end
        end,
        Sprite("Base", "base 3x1", 0, true),
        Sprite("FlashBase", "base 3x1", 2, true),
        Sprite("ColorPlate", "base 3x1", 0, true),
        Sprite("NormalGlow", "normal_glow 4x4", 0, false),
        Sprite("WarningGlow", "warning_glow 4x4", 0, false),
        Sprite("Tens", "digits 5x6", 0, true),
        Sprite("TensTint", "digits 5x6", 20, true),
        Sprite("TensHighlight", "digit_highlight 4x5", 0, true, true),
        Sprite("Ones", "digits 5x6", 0, true),
        Sprite("OnesTint", "digits 5x6", 20, true),
        Sprite("OnesHighlight", "digit_highlight 4x5", 0, true, true),
        Sprite("NextTens", "digits 5x6", 0, true),
        Sprite("NextTensTint", "digits 5x6", 20, true),
        Sprite("NextTensHighlight", "digit_highlight 4x5", 0, true, true),
        Sprite("NextOnes", "digits 5x6", 0, true),
        Sprite("NextOnesTint", "digits 5x6", 20, true),
        Sprite("NextOnesHighlight", "digit_highlight 4x5", 0, true, true),
        Sprite("ColorFront", "base 3x1", 0, true),
    }
end

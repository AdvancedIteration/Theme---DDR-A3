-- Shared face for the native MenuTimer and the independent screen timers.
-- The atlases use the existing timer art with the approved warning colors and glow.
local RENDER_ZOOM = 0.646
local WARNING_SECONDS = 10
local FRAME_RATE = 30
local WHITE_FLASH = {[-3]=1,[-2]=1,[-1]=1,[0]=1,[1]=1,[2]=.84,[3]=.68,[4]=.53,
    [5]=.38,[6]=.23,[7]=.17,[8]=.12,[9]=.06}
local DIGIT_WHITE = {[-3]=.01,[-2]=.06,[-1]=.14,[0]=.27,[1]=.19,[2]=.10,[3]=.04,[4]=.025,
    [5]=.01,[6]=.0067,[7]=.0033}

function MenuTimerSetVisualTime(timer, seconds)
    timer:GetChild("ClockFace"):playcommand("TimerSeconds", { seconds = seconds })
end

function MenuTimerVisual(native, modelOverride, warningAt)
    local warningThreshold = warningAt or WARNING_SECONDS
    local white = modelOverride == "blue" or (not modelOverride and MenuTimerNumberFont() == "BlueTimerNumbers")
    local model = white and "blue" or "gold"
    local received, lastSeconds, initialValue, zeroAge
    local frame, flashFrame, normalGlow, warningGlow, digits
    local host
    local drawn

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

        local warning = value <= warningThreshold or (value == warningThreshold+1 and phase >= -3 and phase < 0)
        frame:setstate(warning and 1 or 0)
        local flash = white and warning and WHITE_FLASH[phase] or 0
        flashFrame:diffusealpha(flash)

        local pulse = .5 + .5*math.cos(2*math.pi*(progress-.16))
        local crossfade = phase == -1 and value > 0
        local inset = phase == 0 and 4 or phase == 1 and 3 or phase == 2 and 1 or 0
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
        TimerSecondsCommand = function(self, args) received = args.seconds end,
        Sprite("Base", "base 3x1", 0, true),
        Sprite("FlashBase", "base 3x1", 2, true),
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
    }
end

-- A native graphic: cap pixels keep their proportions; only the middle stretches.
local spec=...
local w,h=spec.width,spec.height
local scale=h/spec.sourceHeight
local cap=spec.cap*scale
local frame=Def.ActorFrame {Name=spec.name,InitCommand=function(a) a:xy(325,0) end}
local slices={
    {"Left",-w/2+cap/2,cap,0,spec.cap/spec.sourceWidth},
    {"Middle",0,w-2*cap,spec.cap/spec.sourceWidth,1-spec.cap/spec.sourceWidth},
    {"Right",w/2-cap/2,cap,1-spec.cap/spec.sourceWidth,1},
}
for _,part in ipairs(slices) do
    frame[#frame+1]=Def.Sprite {Name=part[1],Texture=THEME:GetPathB("","ScreenSelectLanguage decorations/"..spec.texture),
        InitCommand=function(a)
            local span=part[5]-part[4]
            local fullWidth=part[3]/span
            local offset=((part[4]+part[5])/2-0.5)*fullWidth
            a:xy(part[2]-offset,0):zoomto(fullWidth,h):cropleft(part[4]):cropright(1-part[5])
            if spec.additive then a:blend("BlendMode_Add") end
        end}
end
for key,value in pairs(spec.commands or {}) do frame[key]=value end
return frame

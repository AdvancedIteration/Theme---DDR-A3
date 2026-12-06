-- Keep the original lettering; replace only the irregular bitmap end masks.
local BAR_WIDTH = 902
local BAR_HEIGHT = 48
local BAR_CORNER = 10
local BAR_ALPHA = 229 / 255

local function CautionBar(texture, footer)
  local halfW, halfH = BAR_WIDTH / 2, BAR_HEIGHT / 2
  local shade = footer and {254 / 255, 234 / 255, 0, BAR_ALPHA}
    or {1, 235 / 255, 0, BAR_ALPHA}
  local vertices = {}
  for _, side in ipairs({-1, 1}) do
    local points = {
      {side * (halfW - BAR_CORNER), -halfH},
      {side * halfW, -halfH + BAR_CORNER},
      {side * halfW, halfH},
      {side * (halfW - BAR_CORNER), halfH},
    }
    for _, index in ipairs({1, 2, 3, 1, 3, 4}) do
      local point = points[index]
      vertices[#vertices+1] = {{point[1], footer and -point[2] or point[2], 0}, shade}
    end
  end
  return Def.ActorFrame{
    LoadActor(texture)..{
      InitCommand=function(s)
        s:cropleft(BAR_CORNER / BAR_WIDTH):cropright(BAR_CORNER / BAR_WIDTH)
      end,
    },
    Def.ActorMultiVertex{
      InitCommand=function(s)
        s:SetDrawState{Mode="DrawMode_Triangles"}
        s:SetVertices(vertices)
      end,
    },
  }
end

local t = Def.ActorFrame{};

t[#t+1] = Def.ActorFrame{
  InitCommand=cmd(Center;zoom,0.667);
  Def.Quad{
    InitCommand=cmd(diffusealpha,0;setsize,900,385;diffuse,color("#dddfe0"));
    OnCommand=cmd(zoomy,0;sleep,0.6;linear,0.1;zoomy,1;diffusealpha,1;linear,0.1;diffusealpha,0.75;linear,0.1;diffuse,color("0.25,0.25,0.35,0.25");blend,Blend.Multiply);
    LevelConvertCautionLeaveMessageCommand=cmd(stoptweening;queuecommand,"GoOff");
    GoOffCommand=cmd(linear,0.1;blend,Blend.Normal;zoomx,2;zoomy,0;diffuse,color("#dddfe0");diffusealpha,1);
  };
  LoadActor(Language().."txt.png")..{
    InitCommand=cmd(diffusealpha,0);
    OnCommand=cmd(zoomy,0;sleep,0.6;diffusealpha,1;linear,0.1;zoomy,1);
    LevelConvertCautionLeaveMessageCommand=cmd(stoptweening;linear,0.1;zoomx,1.5;zoomy,0;diffusealpha,0);
  };
  Def.ActorFrame{
    LevelConvertCautionLeaveMessageCommand=cmd(stoptweening;diffusealpha,0);
    LoadActor("header eff.png")..{
      InitCommand=cmd(y,-214;diffusealpha,0;zoomx,0.94);
      OnCommand=cmd(sleep,0.7;queuecommand,"Anim");
      AnimCommand=cmd(zoomy,1;sleep,0.2;linear,0.4;diffusealpha,1;linear,0.7;zoomy,1.3;diffusealpha,0;queuecommand,"Anim");
      LevelConvertCautionLeaveMessageCommand=cmd(stoptweening;diffusealpha,0);
    };
    LoadActor("header eff.png")..{
      InitCommand=cmd(y,214;diffusealpha,0;zoomx,0.94;);
      OnCommand=cmd(sleep,0.7;queuecommand,"Anim");
      AnimCommand=cmd(zoomy,-1;sleep,0.2;linear,0.4;diffusealpha,1;linear,0.7;zoomy,-1.3;diffusealpha,0;queuecommand,"Anim");
      LevelConvertCautionLeaveMessageCommand=cmd(stoptweening;diffusealpha,0);
    };
  };
  CautionBar("footer.png", true)..{
    InitCommand=cmd(diffusealpha,0);
    OnCommand=cmd(y,0;zoomx,2;sleep,0.5;diffusealpha,1;linear,0.1;zoomx,1;linear,0.1;y,214);
    LevelConvertCautionLeaveMessageCommand=cmd(stoptweening;linear,0.1;zoomx,2;y,0;sleep,0.05;diffusealpha,0);
  };
  CautionBar("header.png", false)..{
    InitCommand=cmd(diffusealpha,0);
    OnCommand=cmd(y,0;zoomx,2;sleep,0.5;diffusealpha,1;linear,0.1;zoomx,1;linear,0.1;y,-214);
    LevelConvertCautionLeaveMessageCommand=cmd(stoptweening;linear,0.1;zoomx,2;y,0;sleep,0.05;diffusealpha,0);
  };
};

t[#t+1] = LoadActor(THEME:GetPathB("", "_LevelConvertCautionGate"));
return t;

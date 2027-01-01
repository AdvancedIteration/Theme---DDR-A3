-- Pass an absolute virtual directory, cabinet name and a clock in song seconds.
local root,variant,clock=...
local keys=dofile(root..'Camera.lua')
local fx=dofile(root..'Pulse.lua')
local function mesh(name,file,bones)
 local path=root..file..'.txt'
 return Def.Model{Name=name,Meshes=path,Materials=path,Bones=bones and root..bones or path,
  InitCommand=function(s) s:cullmode('CullMode_None'):ztest(true):zwrite(true) end}
end
local back=Def.ActorFrame{Name='Stage',InitCommand=function(s) s:rotationy(180) end}
local function add(id,file,x,y,z,scale,additive,angle)
 local part=mesh(id,'Map_'..file)
 part.OnCommand=function(s)
  s:xy(x,-y):z(z):zoom(scale):rotationy(angle or 0)
  if additive then s:zwrite(false):blend('BlendMode_Add') end
 end
 back[#back+1]=part
end
add('A1','A1',.96,7.1,10.15,2.1)
add('A2','A2',.96,28.35,10.15,2.1,true)
for i=0,3 do add('Rim'..i,'Rim'..i,.846,6.73,7.86,1.721) end
add('C1','C1',.98,6.64,9.15,1.985)
add('C2','C2',.98,6.64,9.15,1.985)
-- Twelve-sided reflected bands, moved independently below the cut-out floor.
local strips={}
for _,band in ipairs({{9,0},{19,.043},{29,.101},{30,.052},{32,.052},{33,.101},{42,.053},{50,0}}) do
 local radius,gain=band[1]/math.cos(math.pi/12),band[2]
 local row={}
 for n=0,12 do
  local a=(n+.5)*math.pi/6
  row[n+1]={{radius*math.sin(a),0,radius*math.cos(a)},{gain,gain,gain,1}}
 end
 strips[#strips+1]=row
end
back[#back+1]=Def.ActorMultiVertex{Name='Reflection',InitCommand=function(s)
 local vertices={}
 for i=2,#strips do
  for j=1,12 do
   for _,p in ipairs({strips[i-1][j],strips[i][j],strips[i][j+1],strips[i-1][j+1]}) do vertices[#vertices+1]=p end
  end
 end
 s:SetVertices(vertices):SetDrawState{Mode='DrawMode_Quads',First=1,Num=#vertices}
 s:blend('BlendMode_Add'):cullmode('CullMode_None'):ztest(true):zwrite(false)
end}
add('Face','Face',.98,6.64,9.15,1.985)
for _,id in ipairs({'D','L','R'}) do add(id,id,.78,7.05,4.9,2) end
local rings={{-15.824,17.927},{-21.674,10.142},{-14.744,3.527},{-.299,10.997},{15.226,17.927},{21.076,10.142},{14.146,3.527},{48.64,5.147,-7.51,30},{-49.695,5.105,-6.11,-30}}
-- Draw the moving light on the speaker, sharing the enclosure transform.
-- The bright lip and the falloff use separate radii, sharing a single pulse.
local function haloVertices()
 local verts={}
 local bands={{.66,0,0,0},{.69,.90,.62,.035},{.73,1,.90,.055},
              {.87,1,.77,.03},{.96,1,.88,.13},{.978,1,1,.65},{1,0,0,0}}
 for j=2,#bands do
  for k=0,63 do
   for _,q in ipairs({{j-1,k},{j,k},{j,k+1},{j-1,k+1}}) do
    local b=bands[q[1]]
    local a=q[2]*math.pi/32
    local gain=.90+.10*math.cos(a*3)^4
    verts[#verts+1]={{5.926*b[1]*math.cos(a),5.957*b[1]*math.sin(a),0},{b[2],gain*b[3],b[4],1}}
   end
  end
 end
 return verts
end
local haloMesh=haloVertices()
local function halo(i,p)
 return Def.ActorMultiVertex{Name='Ring'..i,InitCommand=function(s)
  s:SetVertices(haloMesh):SetDrawState{Mode='DrawMode_Quads',First=1,Num=#haloMesh}
  s:x(.78+2*p[1]):rotationy(-(p[4] or 0)):ztest(true):zwrite(false):cullmode('CullMode_None'):blend('BlendMode_Add')
 end}
end
for i,p in ipairs(rings) do back[#back+1]=halo(i,p) end
for i=1,#fx.beams do
 add('Lamp'..i,'E',0,0,0,2.15)
 back[#back+1]=Def.ActorMultiVertex{Name='Beam'..i,InitCommand=function(s)
  s:SetDrawState{Mode='DrawMode_QuadStrip'}:blend('BlendMode_Add'):ztest(true):zwrite(false):cullmode('CullMode_None')
 end}
end
-- Soft contact under the deck in world coordinates (positive Y down).
local contact=Def.ActorMultiVertex{Name='Contact',InitCommand=function(s)
 local verts={}
 local function corner(i,d)
  local a=(i==1 or i==4) and -1 or 1
  local b=i<=2 and -1 or 1
  local alpha=.30*math.exp(-3*d)+.16*math.exp(-.85*d)
  return {{a*(5.18+d),.985,-.855+b*(6.405+d)},{0,0,0,alpha}}
 end
 local inner=0
 for _,outer in ipairs({.15,.35,.7,1.2,2,3.5,6}) do
  for i=1,4 do
   local j=i%4+1
   for _,v in ipairs({corner(i,inner),corner(j,inner),corner(j,outer),corner(i,outer)}) do verts[#verts+1]=v end
  end
  inner=outer
 end
 s:SetVertices(verts):SetDrawState{Mode='DrawMode_Quads',First=1,Num=#verts}
 s:cullmode('CullMode_None'):ztest(true):zwrite(false)
end}
local function smooth(x)
 x=math.max(0,math.min(1,x))
 return x*x*(3-2*x)
end
-- Only the normal music-select route opts into the character add-on.
-- Unknown hosts and attract clocks keep the self-contained instructor.
local route='demo'
if type(LessonMediaClock)=='function' and clock==LessonMediaClock then
 route=type(GuestHowToPlayArmed)=='function' and not GuestHowToPlayArmed() and 'select' or 'login'
end
local motions=DDRCharacterMotions
local function selected()
 if route~='select' or not motions or not IsLessonByDJ or not IsLessonByDJ()
  or not GetUserPref or GetUserPref('OptionRowGameplayBackground')~='DanceStages'
  or not DanceStageDisabled or DanceStageDisabled() then return end
 local addon='/Characters/DanceRepo/SongDance/'
 local file=addon..'Lesson/Init.lua'
 if FILEMAN:DoesFileExist(file) then return assert(loadfile(file))()(addon,motions,variant) end
end
local ok,cast=pcall(selected)
if not ok then
 if Trace then Trace('[LessonCast] fallback '..tostring(cast)) end
 cast=nil
end
if type(cast)~='table' or not cast.body or not cast.name or cast.rate~=2 then cast=nil end
local body=cast and cast.body or mesh('Rage','Rage05','LessonMotion.txt')
local modelRate=cast and cast.rate or 1
if Trace then Trace('[LessonCast] route='..route..' actor='..(cast and cast.name or 'Rage05')) end
if motions then
 -- Cut-ins are built after the underlay. Never change player preferences.
 motions.LessonCast=cast
 if cast then
  body.OffCommand=function() if motions.LessonCast==cast then motions.LessonCast=nil end end
 end
end
body.OnCommand=function(self) self:loop(false):rate(0) end
local follow={{98.0, 0.0}, {98.033333, -0.058965}, {98.066667, -0.112878}, {98.1, -0.161234}, {98.133333, -0.203527}, {98.166667, -0.23925}, {98.2, -0.267899}, {98.233333, -0.288968}, {98.266667, -0.30195}, {98.3, -0.306339}, {98.333333, -0.301631}, {98.366667, -0.288978}, {98.4, -0.271972}, {98.433333, -0.251464}, {98.466667, -0.228209}, {98.5, -0.202961}, {98.533333, -0.176474}, {98.566667, -0.147844}, {98.6, -0.106993}, {98.633333, -0.053611}, {98.666667, 0.010099}, {98.7, 0.081932}, {98.733333, 0.159684}, {98.766667, 0.241151}, {98.8, 0.32413}, {98.833333, 0.421104}, {98.866667, 0.541693}, {98.9, 0.679639}, {98.933333, 0.831855}, {98.966667, 0.991899}, {99.0, 1.151904}, {99.033333, 1.304005}, {99.066667, 1.440336}, {99.1, 1.553032}, {99.133333, 1.634226}, {99.166667, 1.676054}, {99.2, 1.678803}, {99.233333, 1.671952}, {99.266667, 1.659974}, {99.3, 1.643955}, {99.333333, 1.624983}, {99.366667, 1.604144}, {99.4, 1.582526}, {99.433333, 1.562196}, {99.466667, 1.548517}, {99.5, 1.520581}, {99.533333, 1.478521}, {99.566667, 1.42672}, {99.6, 1.369563}, {99.633333, 1.311432}, {99.666667, 1.256712}, {99.7, 1.209788}, {99.733333, 1.175041}, {99.766667, 1.156857}, {99.8, 1.159619}, {99.833333, 1.187712}, {99.866667, 1.234063}, {99.9, 1.276463}, {99.933333, 1.321569}, {99.966667, 1.370668}, {100.0, 1.421789}, {100.033333, 1.472963}, {100.066667, 1.522221}, {100.1, 1.567592}, {100.133333, 1.607108}, {100.166667, 1.638798}, {100.2, 1.660694}, {100.233333, 1.671841}, {100.266667, 1.674421}, {100.3, 1.669131}, {100.333333, 1.656519}, {100.366667, 1.637133}, {100.4, 1.611699}, {100.433333, 1.581465}, {100.466667, 1.547716}, {100.5, 1.511733}, {100.533333, 1.4748}, {100.566667, 1.438199}, {100.6, 1.403213}, {100.633333, 1.370139}, {100.666667, 1.336822}, {100.7, 1.303175}, {100.733333, 1.269275}, {100.766667, 1.235195}, {100.8, 1.201013}, {100.833333, 1.166802}, {100.866667, 1.13264}, {100.9, 1.098601}, {100.933333, 1.064762}, {100.966667, 1.031197}, {101.0, 0.997982}, {101.033333, 0.962518}, {101.066667, 0.922596}, {101.1, 0.879413}, {101.133333, 0.833634}, {101.166667, 0.785812}, {101.2, 0.736499}, {101.233333, 0.686249}, {101.266667, 0.635615}, {101.3, 0.585149}, {101.333333, 0.535406}, {101.366667, 0.486938}, {101.4, 0.437934}, {101.433333, 0.386412}, {101.466667, 0.334396}, {101.5, 0.283946}, {101.533333, 0.237121}, {101.566667, 0.195109}, {101.6, 0.154502}, {101.633333, 0.115848}, {101.666667, 0.080536}, {101.7, 0.049953}, {101.733333, 0.02549}, {101.766667, 0.008534}, {101.8, 0.000475}, {101.833333, 0.0}, {101.866667, 0.0}, {101.9, 0.0}, {101.933333, 0.0}, {101.966667, 0.0}, {102.0, 0.0}, {102.033333, 0.0}, {102.066667, 0.0}, {102.1, 0.0}, {102.133333, 0.0}, {102.166667, 0.0}, {102.2, 0.0}, {102.233333, 0.0}, {102.266667, 0.0}, {102.3, 0.0}, {102.333333, 0.0}, {102.366667, 0.0}, {102.4, 0.0}, {102.433333, 0.0}, {102.466667, 0.0}, {102.5, 0.0}, {102.533333, 0.0}, {102.566667, 0.0}, {102.6, 0.0}, {102.633333, 0.0}, {102.666667, 0.0}, {102.7, 0.0}, {102.733333, 0.0}, {102.766667, 0.0}, {102.8, 0.0}, {102.833333, 0.0}, {102.866667, 0.0}, {102.9, 0.0}, {102.933333, 0.0}, {102.966667, 0.0}, {103.0, 0.0}, {103.033333, 0.0}, {103.066667, 0.0}, {103.1, 0.0}}

local function ease(x) return .5-.5*math.cos(math.pi*math.max(0,math.min(1,x))) end
local j=2
local focal=SCREEN_HEIGHT/(2*math.tan(math.rad(15.893)))
local function sample(keys,x)
 for i=2,#keys do
  local a,b=keys[i-1],keys[i]
  if x<=b[1] then return a[2]+(b[2]-a[2])*math.max(0,(x-a[1])/(b[1]-a[1])) end
 end
 return keys[#keys][2]
end
local releaseKeys={{1e-06,2.345987},{1.0,1.293653},{1.333333,0.23785},{2.0,-0.02203},{2.666666,-0.012449},{3.333333,0.00312},{4.0,0.047726},{4.666666,0.052263},{5.333333,0.0568},{6.0,0.096728},{6.666666,0.13484},{7.333333,0.165693},{8.0,0.201991},{8.666666,0.250992},{9.333333,0.305439},{10.0,0.334477},{10.666666,0.397998},{11.333333,0.447},{12.0,0.492372},{12.666666,0.563152},{13.333332,0.612154},{14.0,0.681119},{14.666666,0.728306},{15.333334,0.800901},{16.0,0.866237},{16.666666,0.926128},{17.333332,0.986019},{18.0,1.056799},{18.666666,1.125764},{19.333332,1.198359},{20.0,1.267325},{20.666666,1.341735},{21.333332,1.379848},{22.0,1.501445},{22.666666,1.554077},{23.333332,1.643006},{24.0,1.713786},{24.666668,1.793641},{25.333332,1.853532},{26.0,1.947906},{26.666664,2.016871},{27.333332,2.087652},{28.0,2.160247},{28.666666,2.227398},{29.333332,2.283478},{30.0,2.345987}}
local enclosureKeys={{0.0,-0.001893},{1.99998,-0.006792},{2.99997,-0.011324},{3.99996,-0.015121},{4.99995,-0.017815},{5.99994,-0.01904},{6.999929,-0.018427},{7.99992,-0.01561},{8.99991,-0.010221},{9.9999,-0.001893},{10.99989,0.008953},{11.999881,0.018741},{12.99987,0.023106},{13.999861,0.017683},{14.999849,-0.001893},{15.99984,-0.036307},{16.99983,-0.07152},{17.999821,-0.08981},{18.999809,-0.073456},{19.9998,-0.004739},{20.99979,0.121376},{21.999781,0.259182},{22.999771,0.350287},{23.999762,0.351789},{24.99975,0.282758},{25.999741,0.177759},{26.999731,0.071353},{27.999722,-0.001893},{28.999712,-0.018823},{30.0,-0.001893}}
local attacks={{0,1},{1,.5},{2,.08},{3,0},{5,.035},{15,.11},{26,.18},{28,.20},{29,.38},{30,1}}
local accents={{0,.08},{1,.33},{2,.45},{3,.37},{6,.2},{12,.08},{23,0},{29,0},{30,.08}}
local pulses={{0,.5},{1,.91},{2.4,1},{4,.87},{6,.56},{8,.23},{10,0},{12,-.29},{16,0},{20,.09},{24,0},{28,-.03},{29,0},{30.5,.5}}
local sizeKeys={{7,1.15},{9.5,1.16},{11.5,1.15},{13,1.025},{15,1.02},{18,.99},{41,.985},{46,1.055},{51,.986},{84,.986},{89,.988},{93,1.02},{96,1.015},{97,1.03},{99,1.15},{101,1.13}}
local heights={{7,-.85},{9,-1.18},{11.5,-1.15},{13,0},{97,0},{99,-.19},{101,.025}}
local zoomKeys={{7,.19},{11,.24},{13,0},{96,0},{97,.09},{99,1},{101,1}}
local function update(self)
 local t=math.min(103.1,math.max(0,clock()))
 while j<#keys and t>keys[j][1] do j=j+1 end
 while j>2 and t<keys[j-1][1] do j=j-1 end
 local a,b=keys[j-1],keys[j]
 local u=math.max(0,math.min(1,(t-a[1])/(b[1]-a[1])))
 local function v(i) return a[i]+u*(b[i]-a[i]) end
 local az,dist=v(2),v(4)
 self:z(focal-dist)
 local pitch=self:GetChild('Pitch'):rotationx(v(3))
 local yaw=pitch:GetChild('Yaw'):rotationy(az)
 local world=yaw:GetChild('World'):y(v(5))
 local s=world:GetChild('Stage')
 local endMix=ease((t-97.48)/1.24)
 local adj=ease((t-96.45)/2.06)
 local r=math.max(0,math.min(1,(t-100.9)/1.4))
 local lift=3.38*r*r*(3-2*r)
 if t>=98 then
  local frame=(t-98)*30
  local k=math.min(#follow-1,math.floor(frame)+1)
  lift=lift+follow[k][2]+(frame-k+1)*(follow[k+1][2]-follow[k][2])
 end
 local speed=90/fx.period
 local phase=((t-7.103)*speed+(93-(100.628-7.103)*speed)*math.max(0,math.min(1,(t-17)/77)))%1
 local power=sample(attacks,phase*30)
 local release=sample(releaseKeys,(phase*30+1.58)%30)/2.346
 local glow=sample(accents,phase*30)
 local floor=(30*t-fx.floor[2])/fx.floor[1]%1
 local bounce=sample(pulses,floor*30.5)
 local size=sample(sizeKeys,t)
 local height=sample(heights,t)
 if t<13 then height=height*(1-smooth((t-5)/2)) end
 local opacity=smooth((t-6)/1.8)*(1-smooth((t-13)/2))
 world:GetChild('Contact'):visible(opacity>0):diffusealpha(opacity)
 s:GetChild('Face'):zoomx(1.985*size):zoomz(1.985*size):xy(1.01768*size-.04,-6.64-1.985*height):z(9.6967*size-.55)
 s:GetChild('C1'):diffuse({.57,.57,.57,1}):y(-6.64+1.24*bounce)
 s:GetChild('Reflection'):y(7.06+1.24*bounce-1.89*sample(zoomKeys,t))
 for n=0,3 do
  s:GetChild('Rim'..n):visible(math.cos(math.rad(az)-n*math.pi/2)>-.16)
 end
 s:GetChild('A1'):zoomy(2.1*(1-.144667*endMix)):y(-7.1-lift-.54*endMix)
 local i=math.min(t*7.5,#fx.led-1)
 local k=math.floor(i)+1
 s:GetChild('A2'):zoomy(72/43.178):y(-28.35-fx.led[k]-(i%1)*((fx.led[k+1] or fx.led[k])-fx.led[k])):diffuse(color('#ff4488'))
 local sy=7.05+2.61831*adj+lift
 -- The cabinet recoils on the same 30-frame cycle as the illuminated lip.
 local sz=4.9+4.9559*adj+2*sample(enclosureKeys,(phase*30+23)%30)
 local dx,dz=math.sin(math.rad(az)),math.cos(math.rad(az))
 local visible={D=dz>-.18,L=dx<.26,R=dx>-.26}
 for id,on in pairs(visible) do s:GetChild(id):visible(on):y(-sy):z(sz):diffuse({.82,.82,.82,1}) end
 for n,p in ipairs(rings) do
  local scale=p[3] and 2.035 or math.abs(p[1])>20 and .572 or .792
  local id=n==8 and 'R' or n==9 and 'L' or 'D'
  -- Keep the ring on the far side of the camera cut, as in the preview.
  local depth=dist+((.78+2*p[1])*dx+(sz+2*(p[3] or 26.39))*dz)*math.cos(math.rad(v(3)))+(v(5)-sy-2*p[2])*math.sin(math.rad(v(3)))
  s:GetChild('Ring'..n):visible(visible[id] and depth>dist*.66):zoom(2*scale*(1-.243*power-.015*release)):y(-sy-2*p[2]):z(sz+2*(p[3] or 26.39)):diffusealpha((scale>1 and .53 or .41)+glow)
 end
 for n,track in ipairs(fx.beams) do
  local idx=(t-track[1])*30
  local pts=track[2]
  local on=idx>=0 and idx<#pts
  local lamp=s:GetChild('Lamp'..n):visible(on)
  local beam=s:GetChild('Beam'..n):visible(on)
  if on then
   local f=math.floor(idx)+1
   local pt,nextpt=pts[f],pts[f+1] or pts[f]
   local function q(k) return pt[k]+(idx%1)*(nextpt[k]-pt[k]) end
   lamp:xy(-q(1),-q(2)):z(-q(3)):rotationy(25+50*math.sin(t*2.08-2.65)):position(0)
   local verts={}
   for _,u in ipairs({0,.55,1}) do
    for _,sign in ipairs({-1,1}) do
     local w=sign*(.045+1.205*u)
     verts[#verts+1]={{-q(1)*(1-u)-q(4)*u-q(7)*w,-q(2)*(1-u)-q(5)*u,-q(3)*(1-u)-q(6)*u-q(9)*w},{1,.02,.11,.72*q(10)*(u==1 and 0 or 1)}}
    end
   end
   beam:SetVertices(verts):SetDrawState{Mode='DrawMode_QuadStrip',First=1,Num=#verts}
  end
 end
 world:GetChild('Rage'):position(math.min(102.09,t)*modelRate)
end
local scene=Def.ActorFrame{
 InitCommand=function(s) s:Center():fov(math.deg(2*math.atan(SCREEN_WIDTH/(2*focal)))):SetUpdateFunction(update) end,
 Def.ActorFrame{Name='Pitch',Def.ActorFrame{Name='Yaw',Def.ActorFrame{Name='World',back,contact,mesh('Deck',variant),body}}}
}

-- A NoteField can contain depth-tested meshes. Never leave the stage's
-- depth surface active when the engine draws the receptors or hold caps.
return Def.ActorFrame{
 scene,
 Def.Quad{InitCommand=function(s)
  s:xy(-4,-4):zoomto(1,1):blend('BlendMode_NoEffect'):clearzbuffer(true):ztest(false):zwrite(false)
 end}
}

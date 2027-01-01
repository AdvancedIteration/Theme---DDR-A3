-- Draw the existing scenery and cast, with one blank panel, before the normal view.
return function(scene,ctx)
    local function log(s) Trace("[CMLive] "..s) end
    local function stock(why) log("stock: "..why);return scene end
    local renderer=tostring(PREFSMAN:GetPreference("VideoRenderers")):lower()
    if renderer:match("^d3d") or renderer:match("^direct") then return stock(renderer) end
    if DISPLAY.SupportsRenderToTexture and not DISPLAY:SupportsRenderToTexture() then return stock("no render target") end
    local function find(p)
        for i,a in ipairs(p) do
            if type(a)=="table" then
                if #a>50 then
                    local n=0
                    for j,b in ipairs(a) do if b.Texture then n=n+1 end end
                    local k=#a
                    if not a[k].Texture then k=k-1 end
                    if n>=25 and a[k].Texture then return p,i,k end
                end
                local parent,j,k=find(a)
                if parent then return parent,j,k end
            end
        end
    end
    local parent,index,k=find(scene)
    if not parent then return stock("no panel") end
    local set,cast=parent[index],parent[index+1]
    if not Def.ActorFrameTexture or not Def.ActorProxy then return stock("unsupported") end
    if not cast or cast.Camera1MessageCommand or not Listed or #Listed==0 or #cast==0 then return stock("no cast") end
    local dancers=#Listed
    local panel=table.remove(set,k)
    table.insert(parent,index+1,panel)
    local r={}
    local function bind(def,key)
        local old=def.InitCommand
        def.InitCommand=function(s,...)
            r[key]=s
            if old then old(s,...) end
        end
    end
    bind(set,"set");bind(cast,"cast");bind(scene,"main");bind(panel,"screen")
    local lens=Def.ActorFrame{Name="CMView",InitCommand=function(s) r.lens=s end,
        Def.ActorFrame{Name="CMPitch",InitCommand=function(s) r.pitch=s end,
            Def.ActorFrame{Name="CMYaw",InitCommand=function(s) r.yaw=s end,
                Def.ActorFrame{Name="CMAim",InitCommand=function(s) r.aim=s end,
                    Def.ActorProxy{InitCommand=function(s) r.room=s end},
                    Def.Quad{InitCommand=function(s) s:xy(0,-59):z(125):zoomto(150,80):diffuse(0,0,0,1):clearzbuffer(true):cullmode("CullMode_None") end},
                    Def.ActorProxy{InitCommand=function(s) r.dancer=s end}
                }
            }
        }
    }
    local aft=Def.ActorFrameTexture{Name="CMTake",InitCommand=function(s)
        r.aft=s
        s:SetWidth(512):SetHeight(256):EnableDepthBuffer(true):Create()
        s:visible(false)
    end,lens}
    local function clamp(a,x,b) return math.max(a,math.min(b,x)) end
    local function focal(fov) return SCREEN_WIDTH/(2*math.tan(math.rad(fov*.5))) end
    local fallbackF=focal(gFOV())
    -- On these engines GetRotation* yields the END of the tween. Use the
    -- actual interpolated position of each CAPTURE ME pan for its angle.
    local shot
    local baseZ=WideScale(300,400)
    local function angles(m)
        local x,z=m:GetY()-SCREEN_CENTER_Y-10,m:GetZ()-baseZ
        local function amount(a) return clamp(0,a,1) end
        if shot==1 then return -10+15*amount((25-z)/45),180
        elseif shot==2 then return -20*amount(x/20),180
        elseif shot==3 then local u=amount((20-z)/50);return 10*u,-130-20*u
        elseif shot==6 then return -5*amount((z+100)/60),180
        elseif shot==8 then return -30+20*amount((40-x)/30),180
        elseif shot==9 then return -10,-120-45*amount((15-x)/7)
        elseif shot==10 then return -10,-205-50*amount((15-x)/7) end
        return m:GetRotationX(),m:GetRotationY()
    end
    -- Actual cast includes P2 and up to three mates, even without GenericDance.
    local multi=dancers>1
    local size=not multi and Size and Size[1] or 1
    local height=({7.8,19.5,21,24,27})[dancers] or 28
    local function sync()
        local m=r.main
        local F=m.GetFOV and focal(m:GetFOV()) or fallbackF
        local d=math.max(2,F-m:GetZ())
        local tracked=r.world and r.world:GetRotationY()~=0
        local h=clamp(height,d*SCREEN_HEIGHT/F/3.55,30)*size
        local aim=clamp(0,(h/size-8)/21,1)
        local x,y,z=0,(11.25-2.7*aim)*size,0
        if multi then
            -- Keep the back row and outer dancers inside the screen even when
            -- the main camera sweeps past the first row. The bearing is shared.
            d=math.max(d,dancers>2 and 44 or 26)
            y=9.15+clamp(0,(dancers-2)*.40,1.2)
        elseif ctx and ctx.follow then
            local hx,_,hz,head=ctx.follow()
            x,z=hx,hz
            if head then y=y+clamp(-4,head-11.5*size,1.2)*.72 end
        end
        local rx,ry
        if tracked then rx,ry=0,0 else rx,ry=angles(m) end
        -- An upward pan recentred on the upper body can otherwise place the
        -- virtual eye below the floor. Keep its bearing, reduce the distance
        -- and recompute focal length so floor shadows stay below the feet.
        local pitch=tracked and r.gp:GetRotationX() or rx
        local rise=-math.sin(math.rad(pitch))
        if rise>.001 then d=math.min(d,math.max(5,(y-1.5)/rise)) end
        local f=d*SCREEN_HEIGHT/h
        r.lens:Center():fov(math.deg(2*math.atan(SCREEN_WIDTH/(2*f)))):z(f-d)
            :rotationx(rx):rotationy(ry):rotationz(m:GetRotationZ())
        r.pitch:rotationx(tracked and pitch or 0)
        r.yaw:rotationy(tracked and r.gy:GetRotationY() or 0)
        r.aim:xy(tracked and -x or x,y):z(tracked and -z or z):rotationy(tracked and 180 or 0)
    end
    local watch=Def.ActorFrame{Name="CMSync",OnCommand=function(s)
        r.gp=r.main:GetChild("GenericPitch")
        if r.gp then r.gy=r.gp:GetChild("GenericYaw") end
        if r.gy then r.world=r.gy:GetChild("GenericWorld") end
        if not r.aft:GetTexture() then log("no texture");return end
        r.room:SetTarget(r.set)
        r.dancer:SetTarget(r.cast)
        r.screen:SetTexture(r.aft:GetTexture()):SetSize(-150,80)
        log("active "..renderer.." cast="..dancers.." "..tostring(r.cast).." "..tostring(r.screen).." rig="..tostring(r.world))
        sync()
        r.aft:visible(true)
        s:SetUpdateFunction(sync)
    end}
    for i=1,12 do
        local number=i
        watch["Camera"..number.."MessageCommand"]=function() shot=number end
    end
    local out=Def.ActorFrame{Name="CMOutput"}
    if scene[1] and scene[1].Name=="ModelUVGuard" then out[1]=table.remove(scene,1) end
    out[#out+1]=aft
    out[#out+1]=scene
    out[#out+1]=watch
    return out
end

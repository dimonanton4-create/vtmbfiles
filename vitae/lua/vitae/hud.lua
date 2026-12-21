local V=Vitae
local visible=CreateClientConVar('vitae_hud','1',true,false)
local warning=Color(255,94,93)
local feedEmpty=Material('vitae/bloodbar_empty')
local feedFull=Material('vitae/bloodbar_full')
local vignette=Material('vitae/feed_vignette.png','smooth')
local feedDim=CreateClientConVar('vitae_feed_dim','1',true,false,'Затемнение краёв при питании',0,1)
local cues={'vitae/feed_failed_sated.wav','vitae/feed_attempt_failed.wav'}
local track,previousPool,nextWarning=nil,nil,0
local function silence()
    if track then track:Stop() track=nil end
end
net.Receive('Vitae.Cue',function()
    local soundName=cues[net.ReadUInt(2)]
    if soundName then silence() surface.PlaySound(soundName) end
end)
-- Audio follows the server flag, not frame painting or HUD visibility.
hook.Add('Think','Vitae.Audio',function()
    local p=LocalPlayer()
    if not IsValid(p) or not p:Alive() then
        silence()
        previousPool=nil
        return
    end
    local pool=V.Get(p)
    if p:GetNWBool('vitae.feed',false) then
        if not track then
            track=CreateSound(p,'vitae/feed_forced.wav')
            if track then track:PlayEx(0.8,100) end
        end
    else
        silence()
        if previousPool and previousPool>V.Low and pool<=V.Low and CurTime()>=nextWarning then
            surface.PlaySound('vitae/need_blood.wav')
            nextWarning=CurTime()+9
        end
    end
    previousPool=pool
end)
hook.Add('ShutDown','Vitae.Audio',silence)
hook.Add('OnReloaded','Vitae.Audio',silence)
local hudScale=CreateClientConVar('vitae_hud_scale','1',true,false,'Vitae HUD scale',0.65,1.4)

local vtmb=CreateClientConVar('vitae_hud_vtmb','1',true,false,'1: плавный цвет здоровья, 0: три цвета по проценту HP',0,1)
local function pixel(n) return math.floor(n+0.5) end

-- Упрощённый режим: пороги в долях от максимального HP.
local HP_YELLOW=0.50
local HP_RED=0.25

-- Окрашиваем и основу, и анимированную текстуру жидкости VTMB.
local hpBlue={base=Color(19,138,204),tint=Color(100,210,255)}
local hpYellow={base=Color(241,197,17),tint=Color(255,239,95)}
local hpRed={base=Color(212,23,32),tint=Color(255,87,73)}
local function healthPalette(ratio)
    if ratio<=HP_RED then return hpRed end
    if ratio<=HP_YELLOW then return hpYellow end
    return hpBlue
end

-- Режим VTMB. Примерные оттенки с кадров игры, с поправкой на яркость VTF.
local stops={
    {0,  255, 56, 42},
    {14, 204, 88, 68},
    {37, 112, 90, 92},
    {66,  77,144,158},
    {100,117,228,255}
}
-- Палитра строится один раз. В HUDPaint никаких новых Color.
local shades={}
for i=2,#stops do
    local a,b=stops[i-1],stops[i]
    for hp=a[1],b[1] do
        local t=(hp-a[1])/(b[1]-a[1])
        local r=pixel(a[2]+(b[2]-a[2])*t)
        local g=pixel(a[3]+(b[3]-a[3])*t)
        local bch=pixel(a[4]+(b[4]-a[4])*t)
        shades[hp]={base=Color(pixel(r*0.58),pixel(g*0.58),pixel(bch*0.58)),tint=Color(r,g,bch)}
    end
end

-- Native 128x1024 artwork: crown, channel and medallion have different offsets.
local health={frame=Material('vitae/healthbarframe'),fill=Material('vitae/healthbarfill'),
    back=Material('vitae/healthbarfillbg'),icon=Material('vitae/healthbariconbg'),
    x=18,crown=214,neck=320,base=694,top=46,last=430,iconX=64}
local blood={frame=Material('vitae/bloodbarframe'),fill=Material('vitae/bloodbarfill'),
    icon=Material('vitae/bloodbariconbg'),x=88,crown=219,neck=280,base=668,top=52,last=452,iconX=62}
local function label(text,x,y,c)
    draw.SimpleTextOutlined(text,'DermaDefaultBold',x,y,c,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER,1,color_black)
end
local function active(p)
    return visible:GetBool() and IsValid(p)
end
local function ready(g)
    return not g.frame:IsError() and not g.fill:IsError()
end
-- The server also sends a percentage while just looking at an NPC.
local function feedingPercent(p)
    if not p:Alive() or not p:GetNWBool('vitae.feed',false) then return -1 end
    return p:GetNWInt('vitae.percent',-1)
end
local weaponPreview=include('vitae/weapon_preview.lua')
local weaponNumbers=Material('vitae/weapon_numbers.png','smooth mips noclamp')
local weaponEmblem=Material('vitae/weapon_emblem.png','smooth mips')
local function count(n)
    if type(n)=='number' and n>=0 and n<math.huge then return math.floor(n) end
end
local function readAmmo(p,w)
    local custom=w.CustomAmmoDisplay and w:CustomAmmoDisplay()
    local clip,reserve,alt,altReserve,cap,ammoType
    if type(custom)=='table' then
        if custom.Draw==false then return end
        clip,reserve=count(custom.PrimaryClip),count(custom.PrimaryAmmo)
        alt,altReserve=count(custom.SecondaryClip),count(custom.SecondaryAmmo)
        cap=count(custom.PrimaryMaxClip) or count(w:GetMaxClip1())
    else
        if w.DrawAmmo==false then return end
        ammoType=w:GetPrimaryAmmoType()
        local other=w:GetSecondaryAmmoType()
        cap=count(w:GetMaxClip1())
        local a,b=w:Clip1(),w:Clip2()
        if ammoType>=0 then reserve=count(p:GetAmmoCount(ammoType)) end
        if other>=0 then altReserve=count(p:GetAmmoCount(other)) end
        if a>0 or (cap or 0)>0 then clip=count(a) end
        if b>0 or w:GetMaxClip2()>0 then alt=count(b) end
    end
    local secondary=not (clip or reserve) and (alt or altReserve)~=nil
    if secondary then
        clip,reserve,cap=alt,altReserve,count(w:GetMaxClip2())
    end
    if not (clip or reserve) then return end
    local upper=clip and tostring(clip)
    if clip and cap and cap>0 then upper=upper..'/'..tostring(cap) end
    return upper,reserve and tostring(reserve),secondary
end
local lastFrame,lastPlayer,lastWeapon=-1,nil,nil
local upperText,lowerText,isSecondary
local function weaponFor(p)
    if not active(p) or not p:Alive() or not ready(health) then return end
    local w=p:GetActiveWeapon()
    if not IsValid(w) then return end
    local n=FrameNumber()
    if n~=lastFrame or p~=lastPlayer or w~=lastWeapon then
        lastFrame,lastPlayer,lastWeapon=n,p,w
        upperText,lowerText,isSecondary=nil,nil,nil
        if not weaponNumbers:IsError() then
            local ok,a,b,secondary=pcall(readAmmo,p,w)
            if ok then upperText,lowerText,isSecondary=a,b,secondary end
        end
    end
    return w,upperText,lowerText,isSecondary
end
-- Keep the sampled cream tint even at zero. Scale long numbers to the opening.
local function numberRow(text,cx,cy,s,limit)
    if not text then return end
    local n=#text
    local units=n*13-(text:find('/',1,true) and 4 or 0)
    local k=math.min(math.max(8,11*s/1.414)/11,limit*s/units)
    local h=math.max(1,pixel(11*k))
    local x,y=cx-units*k*.5,pixel(cy-h*.5)
    for j=1,n do
        local index=string.byte(text,j)-48
        local slash=index==-1
        local u=(slash and 10 or index)*44+6
        local step=(slash and 9 or 13)*k
        local left=pixel(x+.5*k)
        local width=math.max(1,pixel(x+step-.5*k)-left)
        surface.DrawTexturedRectUV(left,y,width,h,u/512,16/64,(u+(slash and 21 or 32))/512,48/64)
        x=x+step
    end
end
local function drawWeapon(model,upper,lower,x,y,s)
    local base=y+pixel(450*s)
    local cx=x+pixel(63*s)
    local cy=base+pixel(72*s)
    if model then
        local size=pixel(94*s)
        surface.SetMaterial(model)
        surface.SetDrawColor(255,255,255,255)
        surface.DrawTexturedRect(cx-pixel(size/2),cy-pixel(size/2),size,size)
    end
    if not upper and not lower then return end
    surface.SetMaterial(weaponNumbers)
    surface.SetDrawColor(204,204,153,255)
    if model then
        numberRow(upper,cx,base+43.5*s,s,46)
        numberRow(lower,cx+pixel(s),base+100*s,s,52)
    else
        -- No model: centre the available rows instead of leaving a blank slot.
        local gap=(upper and lower) and pixel(10*s) or 0
        numberRow(upper,cx,cy-gap,s*1.32,44)
        numberRow(lower,cx,cy+gap,s*1.32,44)
    end
end

hook.Add('HUDShouldDraw','Vitae.Health',function(name)
    -- Do not suppress the default HUD unless we really have a replacement.
    if name=='CHudAmmo' or name=='CHudSecondaryAmmo' then
        local w,upper,lower,secondary=weaponFor(LocalPlayer())
        -- Keep the game's secondary readout if the medallion shows the primary.
        if w and (upper or lower) and name==(secondary and 'CHudSecondaryAmmo' or 'CHudAmmo') then return false end
        return
    end
    if name=='CHudHealth' and active(LocalPlayer()) and ready(health) then return false end
    if name=='CHudCrosshair' then
        local p=LocalPlayer()
        if active(p) and feedingPercent(p)>=0 then return false end
    end
end)
local function texture(mat,x,y,w,h,r,g,b)
    surface.SetMaterial(mat)
    surface.SetDrawColor(r or 255,g or 255,b or 255,255)
    surface.DrawTexturedRect(x,y,w,h)
end
local function gauge(g,x,y,s,ratio,weapon)
    if not ready(g) then return end
    local size=pixel(128*s)
    local top,base,bottom=y+pixel(86*s),y+pixel(450*s),y+pixel(580*s)
    local left=x+pixel(g.x*size/128)
    local w=pixel((g.x+22)*size/128)-pixel(g.x*size/128)
    local h=base+pixel(40*s)-top
    local backing=(weapon and not weaponEmblem:IsError()) and weaponEmblem or g.icon
    if not backing:IsError() then
        texture(backing,x+pixel((g.iconX-64)*s),base+pixel(8*s),size,size)
    end
    ratio=math.Clamp(ratio,0,1)
    if g==blood then
        -- The actual opening begins in the crown at frame row 277 and
        -- ends at 697. Extend the liquid under the opaque metal at both
        -- ends. The frame's own filtered alpha is the curved edge mask.
        local glassTop=top-math.max(1,pixel((top-y)*4/(g.neck-g.crown)))
        local glassEnd=base+math.max(1,pixel((bottom-base)*31/130))
        h=glassEnd-glassTop
        local filled=ratio>0 and math.max(1,pixel(h*ratio)) or 0
        surface.SetDrawColor(22,5,9,255)
        surface.DrawRect(left,glassTop,w,h)
        if filled>0 then
            local start=glassEnd-filled
            surface.SetDrawColor(57,3,10,255)
            surface.DrawRect(left,start,w,filled)
            surface.SetMaterial(g.fill)
            surface.SetDrawColor(255,255,255,255)
            surface.DrawTexturedRectUV(left,start,w,filled,21/64,
                (g.last-filled/h*(g.last-g.top))/512,43/64,g.last/512)
        end
    else
        local filled=ratio>0 and math.max(1,pixel(h*ratio)) or 0
        local start=top+h-filled
        local palette=vtmb:GetBool() and shades[pixel(ratio*100)] or healthPalette(ratio)
        local function channel(l,t,width,height)
            if height<=0 or width<=0 then return end
            render.SetScissorRect(l,t,l+width,t+height,true)
            surface.SetDrawColor(0,0,0,255)
            surface.DrawRect(left,top,w,h)
            if not g.back:IsError() then
                surface.SetMaterial(g.back)
                surface.SetDrawColor(45,85,110,255)
                surface.DrawTexturedRectUV(left,top,w,h,20/64,46/512,44/64,466/512)
            else
                surface.SetDrawColor(22,5,9,255)
                surface.DrawRect(left,top,w,h)
            end
            if filled==0 or start>=t+height then return end
            surface.SetDrawColor(palette.base)
            surface.DrawRect(left,start,w,filled)
            surface.SetDrawColor(palette.tint)
            surface.SetMaterial(g.fill)
            surface.DrawTexturedRectUV(left,start,w,filled,21/64,
                (g.last-filled/h*(g.last-g.top))/512,43/64,g.last/512)
        end
        -- The existing diagonal cut on the left gauge stays unchanged.
        local tail=math.max(1,pixel(14*s))
        channel(left,top,w,h-tail)
        for i=0,tail-1 do
            channel(left,top+h-tail+i,math.max(1,pixel(w*(1-(i+.5)/tail))),1)
        end
    end
    render.SetScissorRect(0,0,0,0,false)
    surface.SetMaterial(g.frame)
    surface.SetDrawColor(255,255,255,255)
    local function section(a,b,u,v)
        surface.DrawTexturedRectUV(x,a,size,b-a,0,u/1024,1,v/1024)
    end
    section(y,top,g.crown,g.neck)
    section(top,base,g.neck,g.base)
    section(base,bottom,g.base,g.base+130)
end
local function drawFeed(sw,sh,s,percent)
    local w,h=pixel(512*s),pixel(64*s)
    local x,y=pixel((sw-w)/2),pixel(sh*0.10-29*s)
    percent=math.Clamp(percent,0,100)
    if feedEmpty:IsError() or feedFull:IsError() then
        label(percent..'%',sw/2,sh*0.10,color_white)
        return
    end
    -- Both textures include the frame. Only columns [75,435) hold liquid.
    -- Split at the same screen pixel and UV to avoid stretching or double shadows.
    local cut=pixel(w*(75+360*percent/100)/512)
    local u=cut/w
    surface.SetDrawColor(255,255,255,255)
    surface.SetMaterial(feedFull)
    surface.DrawTexturedRectUV(x,y,cut,h,0,0,u,1)
    surface.SetMaterial(feedEmpty)
    surface.DrawTexturedRectUV(x+cut,y,w-cut,h,u,0,1,1)
end
hook.Add('HUDPaint','Vitae.Gauge',function()
    -- Never leave the engine HUD (including weapon selection) clipped on death.
    render.SetScissorRect(0,0,0,0,false)
    local p=LocalPlayer()
    if not active(p) then return end
    local alive=p:Alive()
    local sw,sh=ScrW(),ScrH()
    local s=math.min(sh/1080,sw/1440)*hudScale:GetFloat()
    local x=math.max(1,pixel(2*s))
    local y=sh-pixel(580*s)-math.max(1,pixel(4*s))
    local right=sw-x-pixel(128*s)
    local pool=V.Get(p)
    local percent=feedingPercent(p)
    if percent>=0 and not vignette:IsError() and feedDim:GetFloat()>0 then
        surface.SetMaterial(vignette)
        surface.SetDrawColor(255,255,255,pixel(255*feedDim:GetFloat()))
        surface.DrawTexturedRect(0,0,sw,sh)
    end
    local w,upper,lower=weaponFor(p)
    local model=weaponPreview(w)
    gauge(health,x,y,s,alive and p:Health()/math.max(1,p:GetMaxHealth()) or 0,model or upper or lower)
    gauge(blood,right,y,s,pool/V.Max)
    if not alive then return end
    drawWeapon(model,upper,lower,x,y,s)
    if pool<=V.Low then label('ГОЛОД',math.min(sw-24,right+64*s),y-10,warning) end
    if percent>=0 then drawFeed(sw,sh,s*1080/768,percent) end
end)

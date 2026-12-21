-- Client only. One reusable transparent target, never a guessed weapon sprite.
local enabled=CreateClientConVar('vitae_weapon_model','1',true,false,
    '1: модель активного оружия в медальоне, 0: только боеприпасы',0,1)
local side=256
local target,material
local lastWeapon,lastPath,lastSkin,lastFinish,preview,nextCheck
local function invalidate()
    lastWeapon,lastPath,lastSkin,lastFinish,preview,nextCheck=nil,nil,nil,nil,nil,0
end
invalidate()
hook.Add('OnScreenSizeChanged','Vitae.WeaponPreview',invalidate)
hook.Add('OnReloaded','Vitae.WeaponPreview',invalidate)

local function modelPath(w)
    -- An explicitly hidden SWEP model must not turn into a default gun or a viewmodel.
    local declared=w.WorldModel
    if w:IsScripted() and declared=='' then return end
    local path=w:GetWeaponWorldModel()
    if type(path)~='string' or path=='' then path=declared end
    if type(path)~='string' or path=='' then
        if w:IsScripted() then return end
        path=w:GetModel()
    end
    if type(path)~='string' then return end
    path=path:lower():gsub('\\','/')
    if not path:match('^models/.+%.mdl$') or path:find('..',1,true) then return end
    if path=='models/error.mdl' or path:find('/w_null',1,true) or path:find('/c_arms',1,true)
        or path:find('/c_hands',1,true) or path:find('/v_hands',1,true) then return end
    return path
end

local function initTarget()
    if not target then target=GetRenderTarget('vitae_active_weapon_rt_256',side,side) end
    if not target or target:IsError() then return false end
    if not material then
        material=CreateMaterial('vitae_active_weapon_mat_256','UnlitGeneric',{
            ['$basetexture']=target:GetName(),['$translucent']='1',['$ignorez']='1',
            ['$vertexcolor']='1',['$vertexalpha']='1',['$nolod']='1'
        })
    end
    return material and not material:IsError()
end

-- Requested zoom relative to the original camera. 1 restores the original view.
local previewScale=1.20
local slope=math.tan(math.rad(10))
local function fitDistance(half,aim)
    local f,r,u=aim:Forward(),aim:Right(),aim:Up()
    local dist=2
    -- Keep the original 94% width and 46% height between the ammo rows.
    for i=-1,1,2 do for j=-1,1,2 do for k=-1,1,2 do
        local v=Vector(i*half.x,j*half.y,k*half.z)
        local extent=math.max(math.abs(r:Dot(v))/.94,math.abs(u:Dot(v))/.46)
        dist=math.max(dist,extent/slope-f:Dot(v),1.5-f:Dot(v))
    end end end
    return dist
end

local function camera(ent)
    local lo,hi=ent:GetModelRenderBounds()
    local half=(hi-lo)*.5
    local size=half:Length()
    if not (size>.01 and size<10000) then return end
    local yaw=half.y>half.x and 174 or 84
    local roll=-9
    if half.z>math.max(half.x,half.y) then
        yaw=half.y>half.x and 84 or 174
        roll=-98
    end
    local aim=Angle(6,yaw,roll)
    local dist=fitDistance(half,aim)
    -- A flatter side view frees vertical space without stretching the model.
    local t=math.min(1,math.max(0,(previewScale-1)/.20))
    if t>0 then
        local flatter=Angle(6-5*t,yaw+4*t,roll+7*t)
        local safe=fitDistance(half,flatter)
        if safe<dist then
            aim=flatter
            dist=math.max(safe,dist/previewScale)
        end
    end
    return (lo+hi)*.5-aim:Forward()*dist,aim,dist+size+16
end

local function bake(path,skin,finish)
    if not (util.IsValidModel(path) or file.Exists(path,'GAME')) or not initTarget() then return end
    local ent=ClientsideModel(path,RENDERGROUP_OPAQUE)
    if not IsValid(ent) then return end
    local pushed,started,lighting,depth,alpha=false,false,false,false,false
    local ok,drawn=pcall(function()
        ent:SetNoDraw(true)
        if ent:GetModel()=='models/error.mdl' then return end
        ent:SetPos(Vector(0,0,0))
        ent:SetAngles(Angle(0,0,0))
        if skin>0 and skin<ent:SkinCount() then ent:SetSkin(skin) end
        if finish~='' then ent:SetMaterial(finish) end
        local pos,aim,far=camera(ent)
        if not pos then return end
        render.PushRenderTarget(target,0,0,side,side)
        pushed=true
        render.OverrideAlphaWriteEnable(true,true)
        alpha=true
        render.Clear(0,0,0,0,true,true)
        cam.Start3D(pos,aim,20,0,0,side,side,.5,far)
        started=true
        render.SetWriteDepthToDestAlpha(false)
        depth=true
        render.SuppressEngineLighting(true)
        lighting=true
        render.ResetModelLighting(.64,.64,.66)
        render.SetModelLighting(4,1.2,1.15,1.07)
        render.SetModelLighting(3,.9,.95,1.08)
        ent:SetupBones()
        ent:DrawModel()
        return true
    end)
    -- Always unwind the camera, lighting and target, including after a broken model.
    if lighting then
        render.ResetModelLighting(1,1,1)
        render.SuppressEngineLighting(false)
    end
    if depth then render.SetWriteDepthToDestAlpha(true) end
    if started then cam.End3D() end
    if alpha then render.OverrideAlphaWriteEnable(false,false) end
    if pushed then render.PopRenderTarget() end
    if IsValid(ent) then ent:Remove() end
    if ok and drawn then return material end
end

local function refresh(w)
    local path=modelPath(w)
    if not path then lastPath,preview=nil,nil return end
    local skin=w:GetSkin() or 0
    local finish=w:GetMaterial() or ''
    if path~=lastPath or skin~=lastSkin or finish~=lastFinish then
        lastPath,lastSkin,lastFinish=path,skin,finish
        preview=nil
        preview=bake(path,skin,finish)
    end
end

-- Called only from HUDPaint, never from HUDShouldDraw. Switching clears stale art immediately.
return function(w)
    if not enabled:GetBool() or not IsValid(w) then
        if lastWeapon then invalidate() end
        return
    end
    local now=RealTime()
    if w~=lastWeapon then invalidate() lastWeapon=w end
    if now>=nextCheck then
        nextCheck=now+.25
        local ok=pcall(refresh,w)
        if not ok then preview=nil end
    end
    return preview
end

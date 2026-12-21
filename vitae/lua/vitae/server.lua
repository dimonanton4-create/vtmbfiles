local V = Vitae
local states = {}
local function cue(p,s,id)
    if CurTime()<(s.nextCue or 0) then return end
    s.nextCue=CurTime()+2.2
    net.Start('Vitae.Cue')
    net.WriteUInt(id,2)
    net.Send(p)
end
local function positive(n)
    return type(n)=='number' and n>0 and n<math.huge and n%1==0
end
local function reset(p)
    states[p] = {regen=CurTime()+5, ready=0}
    p:SetNWInt('vitae.pool', math.min(V.Start,V.Max))
    p:SetNWBool('vitae.feed', false)
end
hook.Add('PlayerSpawn','Vitae.Spawn', reset)
hook.Add('PlayerDisconnected','Vitae.Drop',function(p) states[p]=nil end)
hook.Add('PlayerDeath','Vitae.Death',function(p)
    states[p]=nil
    p:SetNWBool('vitae.feed',false)
end)
for _,p in ipairs(player.GetAll()) do if p:Alive() then reset(p) end end

function V.Add(p,n)
    if not states[p] or not p:Alive() or not positive(n) then return 0 end
    local gain = math.min(n,V.Max-V.Get(p))
    if gain>0 then p:SetNWInt('vitae.pool', V.Get(p)+gain) end
    return gain
end
function V.Spend(p,n)
    if not states[p] or not p:Alive() or not positive(n) or V.Get(p)<n then return false end
    p:SetNWInt('vitae.pool',V.Get(p)-n)
    return true
end
function V.Heal(p,n)
    if p:Alive() and p:Health()<p:GetMaxHealth() then
        p:SetHealth(math.min(p:GetMaxHealth(),p:Health()+n))
    end
end
concommand.Add('vitae_mend',function(p)
    local s=states[p]
    if not s or CurTime()<(s.mend or 0) or p:Health()>=p:GetMaxHealth() then return end
    if V.Spend(p,1) then
        s.mend=CurTime()+2
        V.Heal(p,10)
        p:EmitSound('items/smallmedkit1.wav',50,85)
    end
end)
local function stop(p,s)
    if not s.target then return end
    s.target=nil
    p:SetNWBool('vitae.feed',false)
end
local function update(p,s,now)
    if now>=s.regen then
        s.regen=now+5
        V.Heal(p,1)
    end
    local target=V.Target(p)
    local percent=target and math.min(100, math.ceil(100*target:Health()/math.max(1,target:GetMaxHealth()))) or -1
    if percent~=s.percent then
        s.percent=percent
        p:SetNWInt('vitae.percent',percent)
    end
    local held=p:KeyDown(IN_WALK) and p:KeyDown(IN_USE)
    if held and not s.held and target and V.Get(p)>=V.Max then cue(p,s,1) end
    s.held=held
    if not held or p:InVehicle() or
        p:IsFrozen() or V.Get(p)>=V.Max or now<s.ready then return stop(p,s) end
    if not target then return stop(p,s) end
    if s.target~=target then
        s.target=target
        s.tick=now+V.Interval
        p:SetNWBool('vitae.feed',true)
        return
    end
    if now<s.tick then return end
    s.tick=now+V.Interval
    if target:GetEnemy()==p and math.random()<0.25 then
        s.ready=now+1.5
        cue(p,s,2)
        p:ChatPrint('Цель вырвалась')
        return stop(p,s)
    end
    local hp=target:Health()
    target:TakeDamage(math.ceil(target:GetMaxHealth()/6),p,p)
    if IsValid(target) and target:Health()>=hp then return stop(p,s) end
    if V.Add(p,1)>0 then
        V.Heal(p,4)
    end
    if not IsValid(target) or target:Health()<=0 or V.Get(p)>=V.Max then stop(p,s) end
end
local nextUpdate=0
hook.Add('Think','Vitae.Pulse',function()
    local now=CurTime()
    if now<nextUpdate then return end
    nextUpdate=now+0.05
    for p,s in pairs(states) do
        if IsValid(p) and p:Alive() then update(p,s,now) end
    end
end)
hook.Add('PlayerUse','Vitae.NoTalk',function(p,e)
    if p:KeyDown(IN_WALK) and e:IsNPC() then return false end
end)

-- Server modules register a cost and an effect. False rejects the cast and refunds it.
function V.Register(id,cost,effect)
    assert(type(id)=='string' and not V.Disciplines[id] and positive(cost) and type(effect)=='function')
    V.Disciplines[id]={cost=cost,effect=effect}
end
function V.Cast(p,id)
    local d=V.Disciplines[id]
    if not d or not V.Spend(p,d.cost) then return false end
    local ok,result=pcall(d.effect,p)
    if not ok or result==false then
        V.Add(p,d.cost)
        if not ok then ErrorNoHalt(tostring(result)..'\n') end
        return false
    end
    return true
end
for _,name in ipairs(file.Find('vitae/disciplines/*.lua','LUA')) do
    include('vitae/disciplines/'..name)
end

if SERVER then
    AddCSLuaFile()
    AddCSLuaFile('vitae/hud.lua')
    AddCSLuaFile('vitae/weapon_preview.lua')
    util.AddNetworkString('Vitae.Cue')
    for _,name in ipairs({'feed_forced','feed_attempt_failed','feed_failed_sated','need_blood'}) do
        resource.AddFile('sound/vitae/'..name..'.wav')
    end
    -- AddFile also sends the VTF with the same base name as each VMT.
    for _,name in ipairs({'healthbarframe','healthbarfill','healthbarfillbg','healthbariconbg',
                          'bloodbarframe','bloodbarfill','bloodbariconbg',
                          'bloodbar_empty','bloodbar_full'}) do
        resource.AddFile('materials/vitae/'..name..'.vmt')
    end
    resource.AddFile('materials/vitae/feed_vignette.png')
    for _,name in ipairs({'weapon_numbers','weapon_emblem'}) do
        resource.AddFile('materials/vitae/'..name..'.png')
    end
end
Vitae = {Max = 15, Start = 8, Interval = 0.8, Range = 95, Low = 3, Disciplines = {}}
local V = Vitae
function V.Get(p) return p:GetNWInt('vitae.pool', 0) end
function V.Target(p)
    local tr = p:GetEyeTrace()
    local ent = tr.Entity
    if IsValid(ent) and ent:IsNPC() and ent:Health() > 0 and
        ent:GetBloodColor() == BLOOD_COLOR_RED and
        p:GetShootPos():DistToSqr(tr.HitPos) <= V.Range ^ 2 then return ent end
end
if SERVER then include('vitae/server.lua') else include('vitae/hud.lua') end

local function pack(id, name, amount, tint)
    local def = {Type='anim', Base='base_anim', PrintName=name, Category='Vitae', Spawnable=true}
    if SERVER then
        function def:Initialize()
            self:SetModel('models/healthvial.mdl')
            self:SetColor(tint)
            self:PhysicsInit(SOLID_VPHYSICS)
            self:SetMoveType(MOVETYPE_VPHYSICS)
            self:SetSolid(SOLID_VPHYSICS)
            self:SetUseType(SIMPLE_USE)
            local phys = self:GetPhysicsObject()
            if IsValid(phys) then phys:Wake() end
        end
        function def:Use(p)
            if self.used or not IsValid(p) or not p:IsPlayer() or not p:Alive() then return end
            if V.Get(p) >= V.Max and p:Health() >= p:GetMaxHealth() then return end
            self.used = true
            V.Add(p, amount)
            V.Heal(p, 5)
            p:EmitSound('items/smallmedkit1.wav', 55)
            self:Remove()
        end
    else
        function def:Draw() self:DrawModel() end
    end
    scripted_ents.Register(def, 'vitae_' .. id)
end
pack('pack', 'Кровь · +3', 3, Color(225,42,58))
pack('blue', 'Голубая кровь · +5', 5, Color(80,150,255))
pack('elder', 'Кровь старейшины · полный запас', V.Max, Color(250,181,62))

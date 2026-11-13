-- Zyra Adminmenu client framework compatibility facade
Bridge = Bridge or {}
local framework
local requested=string.lower(tostring(Config.Framework or 'auto'))
if requested=='auto' then
    if GetResourceState('qbx_core')=='started' then framework='qbox' elseif GetResourceState('qb-core')=='started' then framework='qbcore' else framework='esx' end
elseif requested=='qb' or requested=='qb-core' then framework='qbcore' elseif requested=='qbx' or requested=='qbx_core' then framework='qbox' else framework=requested end

local pending, seq = {}, 0
RegisterNetEvent('zyra_adminmenu:bridge:callbackResult',function(id,...)
    local cb=pending[id]; if not cb then return end; pending[id]=nil; cb(...)
end)
function Bridge.TriggerCallback(name,cb,...)
    seq=seq+1; local id=('%s:%s'):format(GetPlayerServerId(PlayerId()),seq); pending[id]=cb
    TriggerServerEvent('zyra_adminmenu:bridge:callback',name,id,...)
end
function Bridge.Notify(msg,t)
    t=t or 'inform'
    if GetResourceState('ox_lib')=='started' and lib and lib.notify then lib.notify({description=msg,type=(t=='primary' and 'inform' or t),position='top'})
    elseif framework=='qbcore' then local ok,c=pcall(function() return exports['qb-core']:GetCoreObject() end); if ok and c then c.Functions.Notify(msg,t) end
    elseif framework=='qbox' then local ok=pcall(function() exports.qbx_core:Notify(msg,t) end); if not ok then SetNotificationTextEntry('STRING');AddTextComponentString(msg);DrawNotification(false,false) end
    elseif framework=='esx' then TriggerEvent('esx:showNotification',msg)
    else SetNotificationTextEntry('STRING');AddTextComponentString(msg);DrawNotification(false,false) end
end
RegisterNetEvent('zyra_adminmenu:client:notify',Bridge.Notify)
RegisterNetEvent('QBCore:Notify',Bridge.Notify)

local function shared(kind)
    if framework=='qbcore' then local ok,c=pcall(function() return exports['qb-core']:GetCoreObject() end); return ok and c.Shared[kind] or {} end
    if framework=='qbox' then
        local ok,v
        if kind=='Items' then ok,v=pcall(function() return exports.qbx_core:GetItems() end)
        elseif kind=='Jobs' then ok,v=pcall(function() return exports.qbx_core:GetJobs() end)
        else ok,v=pcall(function() return exports.qbx_core:GetVehiclesByName() end) end
        return ok and v or {}
    elseif framework=='esx' then
        local ok,e=pcall(function() return exports['es_extended']:getSharedObject() end)
        if not ok or not e then return {} end
        if kind=='Jobs' then local ok2,v=pcall(function() return e.GetJobs and e.GetJobs() or e.Jobs end); return ok2 and v or {} end
        if kind=='Items' then local ok2,v=pcall(function() return e.GetItems and e.GetItems() or e.Items end); return ok2 and v or {} end
        return Config.VehicleCatalog or {}
    end
    return {}
end
QBCore={Functions={Notify=Bridge.Notify,TriggerCallback=Bridge.TriggerCallback},Shared=setmetatable({}, {__index=function(_,k) return shared(k) end})}

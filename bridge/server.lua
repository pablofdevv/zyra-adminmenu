-- Zyra Adminmenu unified framework bridge (QBCore / ESX Legacy / Qbox)
Bridge = Bridge or {}

local framework, core = nil, nil
local callbacks = {}

local aliases = { qb='qbcore', ['qb-core']='qbcore', qbcore='qbcore', esx='esx', qbox='qbox', qbx='qbox', ['qbx_core']='qbox', auto='auto' }
local requested = aliases[string.lower(tostring(Config.Framework or 'auto'))] or 'auto'

local function started(name) return GetResourceState(name) == 'started' end
local function detect()
    if requested == 'auto' then
        if started('qbx_core') then framework = 'qbox'
        elseif started('qb-core') then framework = 'qbcore'
        elseif started('es_extended') then framework = 'esx' end
    else framework = requested end

    if framework == 'qbcore' then
        assert(started('qb-core'), '[zyra_adminmenu] Config.Framework=qbcore but qb-core is not started')
        core = exports['qb-core']:GetCoreObject()
    elseif framework == 'esx' then
        assert(started('es_extended'), '[zyra_adminmenu] Config.Framework=esx but es_extended is not started')
        core = exports['es_extended']:getSharedObject()
    elseif framework == 'qbox' then
        assert(started('qbx_core'), '[zyra_adminmenu] Config.Framework=qbox but qbx_core is not started')
    else
        error('[zyra_adminmenu] No supported framework detected. Start qbx_core, qb-core or es_extended before this resource.')
    end
    -- print(('[zyra_adminmenu] ^2Framework active: %s^0'):format(framework))
end
detect()

function Bridge.GetFramework() return framework end
function Bridge.GetCore() return core end

local function qboxPlayer(src)
    local ok, player = pcall(function() return exports.qbx_core:GetPlayer(src) end)
    return ok and player or nil
end
function Bridge.GetPlayer(src)
    src = tonumber(src)
    if not src then return nil end
    if framework == 'qbcore' then return core.Functions.GetPlayer(src) end
    if framework == 'esx' then return core.GetPlayerFromId(src) end
    return qboxPlayer(src)
end

local function normalizePlayer(src, raw)
    if not raw then return nil end
    if framework ~= 'esx' then return raw end
    local job = raw.job or (raw.getJob and raw.getJob()) or {}
    local accounts = {}
    for _, a in ipairs(raw.getAccounts and raw.getAccounts() or {}) do accounts[a.name] = a.money end
    local pdata = {
        source = src,
        citizenid = raw.identifier,
        license = raw.identifier,
        charinfo = { firstname = raw.get and raw.get('firstName') or '', lastname = raw.get and raw.get('lastName') or '' },
        job = { name = job.name or 'unemployed', label = job.label or job.name, grade = tonumber(job.grade) or 0, grade_name = job.grade_name },
        gang = { name = 'none', label = 'None', grade = 0 },
        money = { cash = accounts.money or (raw.getMoney and raw.getMoney()) or 0, bank = accounts.bank or 0 },
        metadata = {}, inventory = raw.getInventory and raw.getInventory() or {}
    }
    local funcs = {}
    funcs.AddMoney = function(account, amount, reason)
        if account == 'cash' and raw.addMoney then raw.addMoney(amount, reason) else raw.addAccountMoney(account == 'cash' and 'money' or account, amount, reason) end
        return true
    end
    funcs.RemoveMoney = function(account, amount, reason)
        if account == 'cash' and raw.removeMoney then raw.removeMoney(amount, reason) else raw.removeAccountMoney(account == 'cash' and 'money' or account, amount, reason) end
        return true
    end
    funcs.AddItem = function(item, amount, slot, info)
        amount = tonumber(amount) or 1
        if started('ox_inventory') then return exports.ox_inventory:AddItem(src, item, amount, info, slot) end
        if started('qs-inventory') then return exports['qs-inventory']:AddItem(src, item, amount, slot, info) end
        if started('qb-inventory') then return exports['qb-inventory']:AddItem(src, item, amount, slot, info) end
        if raw.addInventoryItem then raw.addInventoryItem(item, amount); return true end
        return false
    end
    funcs.RemoveItem = function(item, amount, slot)
        amount = tonumber(amount) or 1
        if started('ox_inventory') then return exports.ox_inventory:RemoveItem(src, item, amount, nil, slot) end
        if started('qs-inventory') then return exports['qs-inventory']:RemoveItem(src, item, amount, slot) end
        if started('qb-inventory') then return exports['qb-inventory']:RemoveItem(src, item, amount, slot) end
        if raw.removeInventoryItem then raw.removeInventoryItem(item, amount); return true end
        return false
    end
    funcs.GetItemByName = function(item)
        if started('ox_inventory') then local c=exports.ox_inventory:Search(src,'count',item) or 0; return c>0 and {name=item,amount=c,count=c} or nil end
        if started('qs-inventory') then local i=exports['qs-inventory']:GetItemByName(src, item); return i end
        local i=raw.getInventoryItem and raw.getInventoryItem(item)
        if not i or (i.count or i.amount or 0)<=0 then return nil end
        i.amount = i.amount or i.count
        return i
    end
    funcs.ClearInventory = function()
        if started('ox_inventory') then exports.ox_inventory:ClearInventory(src); return true end
        if started('qs-inventory') then exports['qs-inventory']:ClearInventory(src); return true end
        if started('qb-inventory') then exports['qb-inventory']:ClearInventory(src); return true end
        if started('chezza-inventory') then exports['chezza-inventory']:ClearInventory(src); return true end
        for _, i in ipairs(raw.getInventory and raw.getInventory() or {}) do if (i.count or i.amount or 0)>0 then raw.removeInventoryItem(i.name, i.count or i.amount) end end
        return true
    end
    funcs.SetJob = function(jobName, grade) raw.setJob(jobName, tonumber(grade) or 0); return true end
    return { PlayerData = pdata, Functions = funcs, _raw = raw }
end

function Bridge.GetCompatPlayer(src) return normalizePlayer(tonumber(src), Bridge.GetPlayer(src)) end
function Bridge.GetIdentifier(src)
    local p=Bridge.GetCompatPlayer(src); return p and p.PlayerData and p.PlayerData.citizenid or nil
end
function Bridge.GetName(src)
    local p=Bridge.GetCompatPlayer(src); local ci=p and p.PlayerData and p.PlayerData.charinfo or {}
    local n=((ci.firstname or '')..' '..(ci.lastname or '')):gsub('^%s*(.-)%s*$','%1')
    return n~='' and n or GetPlayerName(src) or 'Unknown'
end
function Bridge.GetJob(src) local p=Bridge.GetCompatPlayer(src); return p and p.PlayerData.job.name or 'unemployed' end
function Bridge.GetAllPlayers() local t={} for _,s in ipairs(GetPlayers()) do s=tonumber(s); t[#t+1]={src=s,id=s,name=Bridge.GetName(s)} end return t end

function Bridge.GetItems()
    if started('ox_inventory') then
        local items = exports.ox_inventory:Items()
        if items then return items end
    end
    if framework=='qbcore' then return core.Shared.Items or {} end
    if framework=='qbox' then local ok,v=pcall(function() return exports.qbx_core:GetItems() end); return ok and v or {} end
    local out={}; local items=(core.GetItems and core.GetItems()) or core.Items or {}; for k,v in pairs(items or {}) do out[k]={name=k,label=v.label or k,weight=v.weight or 0} end; return out
end
function Bridge.GetJobs()
    if framework=='qbcore' then return core.Shared.Jobs or {} end
    if framework=='qbox' then local ok,v=pcall(function() return exports.qbx_core:GetJobs() end); return ok and v or {} end
    local jobs=(core.GetJobs and core.GetJobs()) or core.Jobs or {}; local out={}
    for k,v in pairs(jobs or {}) do
        out[k]={label=v.label or k,grades={}}
        for g,d in pairs(v.grades or {}) do out[k].grades[tostring(g)]={name=d.name or d.label or tostring(g),label=d.label or d.name or tostring(g),payment=d.salary or d.payment or 0} end
    end
    return out
end
function Bridge.GetVehicles()
    if framework=='qbcore' then return core.Shared.Vehicles or {} end
    if framework=='qbox' then local ok,v=pcall(function() return exports.qbx_core:GetVehiclesByName() end); return ok and v or {} end
    return Config.VehicleCatalog or {}
end

function Bridge.Notify(src,msg,nType)
    nType=nType or 'primary'
    TriggerClientEvent('zyra_adminmenu:client:notify',src,msg,nType)
end
function Bridge.SetJob(src,job,grade) local p=Bridge.GetCompatPlayer(src); return p and p.Functions.SetJob(job,grade) or false end
function Bridge.AddMoney(src,amount,account) local p=Bridge.GetCompatPlayer(src); return p and p.Functions.AddMoney(account or 'cash',amount,'zyra_adminmenu') or false end
function Bridge.RemoveMoney(src,amount,account) local p=Bridge.GetCompatPlayer(src); return p and p.Functions.RemoveMoney(account or 'cash',amount,'zyra_adminmenu') or false end
function Bridge.AddItem(src,item,amount,info) local p=Bridge.GetCompatPlayer(src); return p and p.Functions.AddItem(item,amount,nil,info) or false end
function Bridge.RemoveItem(src,item,amount) local p=Bridge.GetCompatPlayer(src); return p and p.Functions.RemoveItem(item,amount) or false end
function Bridge.HasItem(src,item,amount) local p=Bridge.GetCompatPlayer(src); local i=p and p.Functions.GetItemByName(item); return i and (i.amount or i.count or 0)>=(amount or 1) or false end
function Bridge.GetBalance(src) local p=Bridge.GetCompatPlayer(src); local m=p and p.PlayerData.money or {}; return (m.cash or 0)+(m.bank or 0) end
function Bridge.IsMechanic(src) local j=Bridge.GetJob(src); for _,x in ipairs(Config.MechanicJobs or {}) do if j==x then return true end end return false end
function Bridge.CountMechanics() local n=0 for _,s in ipairs(GetPlayers()) do if Bridge.IsMechanic(tonumber(s)) then n=n+1 end end return n end
function Bridge.PayBill(src,amount) return Bridge.AddMoney(src,amount,(Config.Billing and Config.Billing.payTo) or 'bank') end

-- Framework-independent callback transport
function Bridge.CreateCallback(name, fn) callbacks[name]=fn end
RegisterNetEvent('zyra_adminmenu:bridge:callback', function(name, requestId, ...)
    local src=source; local fn=callbacks[name]
    if not fn then TriggerClientEvent('zyra_adminmenu:bridge:callbackResult',src,requestId,nil); return end
    local replied=false
    local function cb(...) if replied then return end; replied=true; TriggerClientEvent('zyra_adminmenu:bridge:callbackResult',src,requestId,...) end
    local ok,err=pcall(fn,src,cb,...)
    if not ok then print(('[zyra_adminmenu] callback %s failed: %s'):format(name,err)); cb(nil) end
end)

-- QBCore-compatible facade consumed by the legacy panel code.
QBCore = {
    Functions = {
        GetPlayer = Bridge.GetCompatPlayer,
        CreateCallback = Bridge.CreateCallback,
    },
    Shared = setmetatable({}, {__index=function(_,k) if k=='Items' then return Bridge.GetItems() elseif k=='Jobs' then return Bridge.GetJobs() elseif k=='Vehicles' then return Bridge.GetVehicles() end end})
}

-- Load/join aliases for all three ecosystems.
local function onLoaded(src)
    src=tonumber(src or source); if src then TriggerEvent('zyra_adminmenu:server:playerLoaded',src) end
end
RegisterNetEvent('QBCore:Server:PlayerLoaded', function() onLoaded(source) end)
RegisterNetEvent('QBCore:Server:OnPlayerLoaded', function() onLoaded(source) end)
RegisterNetEvent('esx:playerLoaded', function(playerId) onLoaded(playerId or source) end)
RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function() onLoaded(source) end)
AddEventHandler('playerJoining', function() local src=source; SetTimeout(8000,function() if GetPlayerName(src) then onLoaded(src) end end) end)
RegisterNetEvent('QBCore:Notify', function(msg,t) Bridge.Notify(source,msg,t) end)

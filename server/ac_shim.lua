-- ═══════════════════════════════════════════════════════════════
--  COMPAT SHIM — conecta el anti-cheat Zyra con el panel (Zyra Store)
--  Nuestro anticheat.lua espera: AdminLevel, DiscordLog, BanPlayer,
--  Config.AntiCheat, exports.zyra_adminmenu:*  y Bridge.*.
--  Aquí los proveemos usando la infraestructura del panel.
-- ═══════════════════════════════════════════════════════════════

-- ── Config del anti-cheat (bloque propio, no toca el Config del panel) ──
Config = Config or {}
-- (Config.AntiCheat se define en config_ac.lua, shared)

-- ── AdminLevel: mapea los grupos del panel a mod/admin/owner ────
-- El anti-cheat solo necesita saber "¿es staff exento?" y el nivel.
function AdminLevel(src)
    if not src or src <= 0 then return nil end
    local lic = nil
    for _, id in ipairs(GetPlayerIdentifiers(src) or {}) do
        if id:sub(1, 8) == 'license:' then lic = id break end
    end
    if not lic then return nil end
    -- Reutiliza la lógica del panel si está disponible
    if _G.ZyraPanel_IsAllowed and _G.ZyraPanel_IsAllowed(lic) then
        if _G.ZyraPanel_IsOwner and _G.ZyraPanel_IsOwner(lic) then return 'owner' end
        local perms = _G.ZyraPanel_PermsByLicense and _G.ZyraPanel_PermsByLicense(lic)
        if perms and perms.ban_player then return 'admin' end
        return 'mod'
    end
    return nil
end

-- ── DiscordLog: usa el webhook del panel si existe ─────────────
function DiscordLog(title, description, isAC)
    local hook = Config.Webhook or Config.DiscordWebhook or (Config.AntiCheat and Config.AntiCheat.webhook)
    if not hook or hook == '' then return end
    PerformHttpRequest(hook, function() end, 'POST', json.encode({
        embeds = { {
            title = title,
            description = description,
            color = isAC and 15158332 or 3447003,
            footer = { text = 'Zyra Store · Anti-Cheat 🦆' },
        } },
    }), { ['Content-Type'] = 'application/json' })
end

-- ── BanPlayer: crea el ban en la tabla del panel (zyrastore_bans) ──
function BanPlayer(src, reason, minutes)
    minutes = minutes or 0
    local name = GetPlayerName(src) or 'desconocido'
    -- Delega en el sistema de bans del panel si expone el helper
    if _G.ZyraPanel_CreateBan then
        _G.ZyraPanel_CreateBan(src, reason, minutes)
    else
        if _G.ZyraFarewell then
            _G.ZyraFarewell(src, ('\n🛡️ Baneado por el anti-cheat.\nMotivo: %s'):format(reason))
        else
            DropPlayer(src, ('\n🛡️ Baneado por el anti-cheat.\nMotivo: %s'):format(reason))
        end
    end
    DiscordLog('🔨 Ban automático', ('**%s** baneado por anti-cheat\nMotivo: %s'):format(name, reason), true)
end

-- ── Exports que espera anticheat.lua ───────────────────────────
exports('DiscordLog', DiscordLog)
exports('BanPlayer', function(target, reason, minutes) BanPlayer(target, reason, minutes) end)

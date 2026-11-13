function Locale(key, ...)
    local lang = Locales[Config.Locale] or Locales['en'] or {}
    local str = lang[key] or ((Locales['en'] or {})[key]) or ('MISSING_LOCALE:' .. key)
    if select('#', ...) > 0 then return str:format(...) end
    return str
end

function NuiLocale()
    local lang = Locales[Config.Locale] or Locales['en'] or {}
    return Config.Locale or 'en', lang.ui or {}
end

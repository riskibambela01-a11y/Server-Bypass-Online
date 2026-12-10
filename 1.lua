--[[
============================================================
  AKMOD SECURITY LAYER v2 + EXTENDED MODULES + UI HOOKS
  (Fast-Init + 32/64-Bit + WiFi/All-Operator/VPN/DNS + Android/iOS/Emulator)
  ------------------------------------------------------------
  NOTE: Client / Slua-layer only. Does NOT defeat server-side
  validation, integrity checks, or kernel/system protections.
============================================================
]]

-- ============================================================
-- 0) EXPIRATION CONFIG, ACTIVE ALERT & LOOPING EXPIRED POPUP
-- ============================================================
local AK_EXPIRE_YEAR     = 2026
local AK_EXPIRE_MONTH    = 12
local AK_EXPIRE_DAY      = 12
local AK_OWNER_CONTACT   = "@riskibambela"
local AK_EXPIRE_INTERVAL = 3.0

local _cachedExpireResult = nil
local _cachedExpireCheckAt = 0

-- ============================================================
-- 0B) 32-BIT & 64-BIT ARCHITECTURE DETECTION & SAFE HELPERS
-- ============================================================
local function detect_arch_bits()
    if type(jit) == "table" and type(jit.arch) == "string" then
        local a = jit.arch:lower()
        if a:find("64") or a:find("arm64") or a:find("x64") or a:find("x86_64") then
            return 64
        end
        return 32
    end
    if type(math.maxinteger) == "number" then
        return (math.maxinteger > 2147483647) and 64 or 32
    end
    local ok, p = pcall(function() return tostring(package.cpath or "") end)
    if ok and (p:find("64") or p:find("arm64%-v8a") or p:find("x86_64")) then
        return 64
    end
    local test_shift = 1
    for _ = 1, 35 do
        test_shift = test_shift * 2
        if test_shift == test_shift + 1 then
            return 32
        end
    end
    return 64
end

local AK_ARCH_BITS = detect_arch_bits()
local AK_IS_64BIT  = (AK_ARCH_BITS == 64)
local AK_IS_32BIT  = (AK_ARCH_BITS == 32)
local AK_MAX_INT32 = 2147483647
local AK_MIN_INT32 = -2147483648

local function clamp_arch_int(val, bits)
    if type(val) ~= "number" then return 0 end
    local target_bits = bits or AK_ARCH_BITS
    if target_bits == 32 then
        if val > AK_MAX_INT32 then return AK_MAX_INT32 end
        if val < AK_MIN_INT32 then return AK_MIN_INT32 end
    end
    return val
end

-- ============================================================
-- 0C) ANDROID / IOS / EMULATOR DETECTION & COMPATIBILITY
-- ============================================================
local function detect_platform_and_env()
    local platform = "Unknown"
    local is_android = false
    local is_ios = false
    local is_emulator = false

    local jit_os = (type(jit) == "table" and type(jit.os) == "string") and jit.os:lower() or ""
    local jit_arch = (type(jit) == "table" and type(jit.arch) == "string") and jit.arch:lower() or ""
    local cpath_str = ""
    pcall(function() cpath_str = tostring(package.cpath or ""):lower() end)

    if jit_os:find("ios") or jit_os:find("darwin") or cpath_str:find("ios") or cpath_str:find("iphone") then
        platform = "iOS"
        is_ios = true
    elseif jit_os:find("android") or cpath_str:find("android") or cpath_str:find("arm64%-v8a") or cpath_str:find("armeabi%-v7a") then
        platform = "Android"
        is_android = true
    end

    -- Indikasi emulator (x86/x86_64 di runtime mobile/Lua atau penanda emulator umum)
    if jit_arch:find("x86") or cpath_str:find("x86") or cpath_str:find("emulator") or cpath_str:find("ldplayer") or cpath_str:find("bluestacks") or cpath_str:find("nox") or cpath_str:find("memu") then
        is_emulator = true
    end

    pcall(function()
        local env_check = tostring(os.getenv and (os.getenv("ANDROID_EMULATOR") or os.getenv("QEMU_EMULATOR") or os.getenv("LD_EMULATOR")) or ""):lower()
        if env_check ~= "" and env_check ~= "nil" then
            is_emulator = true
        end
    end)

    pcall(function()
        if _G.Client and type(_G.Client.IsEmulator) == "function" then
            if _G.Client.IsEmulator() then
                is_emulator = true
            end
        end
    end)

    if platform == "Unknown" then
        platform = is_emulator and "Emulator" or "Mobile"
    end

    return platform, is_android, is_ios, is_emulator
end

local AK_PLATFORM, AK_IS_ANDROID, AK_IS_IOS, AK_IS_EMULATOR = detect_platform_and_env()

local function AK_FormatExpireDate()
    return string.format("%04d-%02d-%02d", AK_EXPIRE_YEAR, AK_EXPIRE_MONTH, AK_EXPIRE_DAY)
end

local function AK_Popup(title, msg)
    pcall(function()
        local box = package.loaded["client.slua.logic.common.logic_common_msg_box"]
            or require("client.slua.logic.common.logic_common_msg_box")
        if box and box.Show then
            box.Show(2, title or "AKMOD SECURITY", tostring(msg), nil, nil, "OK")
            return
        end
    end)
    pcall(function()
        if _G.PUT_Notify then _G.PUT_Notify(tostring(msg)) end
    end)
    pcall(function()
        if _G.LexusNotify then _G.LexusNotify(tostring(msg)) end
    end)
    print(string.format("[AKMOD][%s][%d-bit][POPUP] %s | %s", AK_PLATFORM, AK_ARCH_BITS, tostring(title), tostring(msg)))
end

local function AK_TriggerExpiredAlert()
    AK_Popup(
        "BYPASS  OFF",
        "BYPASS  \nStatus: OFF: " .. AK_FormatExpireDate() .. "\nHubungi Owner: " .. AK_OWNER_CONTACT
    )
end

local function AK_TriggerActiveAlert(isExpired)
    if isExpired or _G.__AK_EXPIRED then
        AK_TriggerExpiredAlert()
        return
    end
    AK_Popup(
        "B A N  BYPASS",
        "BYPASS VIP  \nStatus: ON\nMasa aktif s/d: " .. AK_FormatExpireDate() .. "\nOwner: " .. AK_OWNER_CONTACT
    )
end

-- Aman saat latensi tinggi / VPN / DNS berganti / server time belum siap
local function AK_GetCurrentTimestamp()
    local ok1, t1 = pcall(os.time)
    if ok1 and type(t1) == "number" and t1 > 1000000000 then
        return t1
    end

    local ok2, t2 = pcall(function()
        if NetUtil and type(NetUtil.GetServerTime) == "function" then
            return NetUtil.GetServerTime()
        end
        if Client and type(Client.GetServerTime) == "function" then
            return Client.GetServerTime()
        end
        return nil
    end)
    if ok2 and type(t2) == "number" and t2 > 1000000000 then
        return t2
    end

    return nil
end

local function AK_GetCurrentDateNumber()
    local ok, dStr = pcall(os.date, "%Y%m%d")
    if ok and dStr and tonumber(dStr) then
        return tonumber(dStr)
    end
    return nil
end

local function AK_IsExpired(force)
    if _G.__AK_EXPIRED then
        return true
    end
    local now = AK_GetCurrentTimestamp()
    if not force and _cachedExpireResult ~= nil and now and (now - _cachedExpireCheckAt) < 15 then
        return _cachedExpireResult
    end

    local okExp, expireTime = pcall(os.time, {
        year  = AK_EXPIRE_YEAR,
        month = AK_EXPIRE_MONTH,
        day   = AK_EXPIRE_DAY,
        hour  = 23,
        min   = 59,
        sec   = 59
    })

    local expired = false
    if now and okExp and type(expireTime) == "number" then
        expired = (now > expireTime)
    else
        local currentDateNum = AK_GetCurrentDateNumber()
        if currentDateNum then
            local expireDateNum = (AK_EXPIRE_YEAR * 10000) + (AK_EXPIRE_MONTH * 100) + AK_EXPIRE_DAY
            expired = (currentDateNum > expireDateNum)
        end
    end

    _cachedExpireResult = expired
    _cachedExpireCheckAt = now or 0
    return expired
end

local _expiredNow = _G.__AK_EXPIRED or AK_IsExpired(true)

if _expiredNow then
    _G.__AK_EXPIRED = true
    print(string.format("[AKMOD][%s][%d-bit] Script has expired. Execution blocked & alert loop started.", AK_PLATFORM, AK_ARCH_BITS))

    AK_TriggerActiveAlert(true)

    pcall(function()
        local ticker = package.loaded["common.time_ticker"] or require("common.time_ticker")
        if ticker and ticker.AddTimerLoop then
            ticker.AddTimerLoop(0, function()
                AK_TriggerActiveAlert(true)
            end, -1, AK_EXPIRE_INTERVAL)
        end
    end)

    _G.AKMOD = {
        Platform = AK_PLATFORM,
        ArchBits = AK_ARCH_BITS,
        Install  = function() return false end,
        Status   = function()
            return {
                installed  = false,
                expired    = true,
                platform   = AK_PLATFORM,
                isAndroid  = AK_IS_ANDROID,
                isIOS      = AK_IS_IOS,
                isEmulator = AK_IS_EMULATOR,
                archBits   = AK_ARCH_BITS,
            }
        end
    }
    return _G.AKMOD
end

-- ============================================================
-- UNRESOLVED STRINGS & HOOK REGISTRY
-- ============================================================
local UNRESOLVED_STR = {
    [352] = "UNRESOLVED_STR_352",
    [353] = "UNRESOLVED_STR_353",
    [354] = "UNRESOLVED_STR_354",
    [355] = "UNRESOLVED_STR_355",
    [356] = "UNRESOLVED_STR_356",
    [357] = "UNRESOLVED_STR_357",
    [358] = "UNRESOLVED_STR_358",
    [359] = "UNRESOLVED_STR_359",
    [360] = "UNRESOLVED_STR_360",
    [361] = "UNRESOLVED_STR_361",
    [362] = "UNRESOLVED_STR_362",
    [363] = "UNRESOLVED_STR_363",
    [364] = "UNRESOLVED_STR_364",
    [365] = "UNRESOLVED_STR_365",
    [366] = "UNRESOLVED_STR_366",
    [367] = "UNRESOLVED_STR_367",
    [368] = "UNRESOLVED_STR_368",
    [369] = "UNRESOLVED_STR_369",
    [370] = "UNRESOLVED_STR_370",
    [371] = "UNRESOLVED_STR_371",
    [372] = "UNRESOLVED_STR_372",
    [373] = "UNRESOLVED_STR_373",
    [374] = "UNRESOLVED_STR_374",
    [375] = "UNRESOLVED_STR_375",
    [376] = "UNRESOLVED_STR_376",
    [377] = "UNRESOLVED_STR_377",
}

local _HookRegistry = _G._HookRegistry or {}
_G._HookRegistry = _HookRegistry

-- ============================================================
-- AKMOD MODULE CORE & CONFIG
-- ============================================================
local AKMOD = {
    PLATFORM    = AK_PLATFORM,
    IS_ANDROID  = AK_IS_ANDROID,
    IS_IOS      = AK_IS_IOS,
    IS_EMULATOR = AK_IS_EMULATOR,
    ARCH_BITS   = AK_ARCH_BITS,
    IS_64BIT    = AK_IS_64BIT,
    IS_32BIT    = AK_IS_32BIT,
    CONFIG = {
        DEBUG                  = false,
        FAST_INIT              = true,
        POPUP_IMMEDIATE        = true,
        SUPPORT_32_64          = true,
        SUPPORT_ANDROID        = true,
        SUPPORT_IOS            = true,
        SUPPORT_EMULATOR       = true,
        NETWORK_RESILIENT      = true, -- WiFi / All Operator / VPN / DNS
        HEARTBEAT_SEC          = 10.0,
        LAZY_REARM             = true,
        LOG_TAG                = "[AKMOD]",
        POPUP_ENABLE           = true,
        POPUP_TITLE            = "♛ YAHIKO BYPASS SERVER ♛",
        POPUP_MESSAGE          = "[ BYPASS OFF ]",
        POPUP_MESSAGE_ON       = "[ BYPASS ON ]",
        POPUP_MESSAGE_OFF      = "[ BYPASS OFF ]",
        POPUP_ACTIVATING       = "WAIT VERIFICATION DATA....",
        POPUP_SUBTITLE         = "",
        POPUP_DELAY            = 0.5,
        BYPASS_ON_DELAY        = 2.0,
        POPUP_AUTO_CLOSE_DELAY = 3.0,
        WHATSAPP_URL           = "https://whatsapp.com/channel/0029Vb84jB6AzNbvQFX5Vi2I",
        TELEGRAM_URL           = "https://t.me/YAHIKO_CH",
        BTN_WHATSAPP           = "WhatsApp",
        BTN_TELEGRAM           = "Telegram",
    },
    _popupEverShown   = _G.__YAHIKO_POPUP_EVER_SHOWN or false,
    _popupShown       = false,
    _popupScheduled   = false,
    _popupEventHooked = false,
    _popupWidget      = nil,
    _bypassActivating = false,
    _bypassOn         = false,
    _installed        = false,
    _hooked           = {},
    _timerHandle      = nil,
    _concealedGetinfo = nil,
    _dumpShielded     = false,
}

_G.AKMOD = AKMOD
_G.CONFIG = AKMOD.CONFIG
_G._popupEverShown = AKMOD._popupEverShown
_G._hooked = AKMOD._hooked

local BLOCKED_PACKETS = {
    ["report_unrealnet_exception"]            = true,
    ["report_dh_calc_key_error"]              = true,
    ["report_client_net_continuous_saturate"] = true,
    ["report_player_ip"]                      = true,
    ["report_unrealnet_clientstats"]          = true,
    ["shutdown_after_error"]                  = true,
    ["report_hawkeye_patrol"]                 = true,
    ["report_client_memory_dump"]             = true,
    ["report_client_hook_detected"]           = true,
    ["report_client_lua_tamper"]              = true,
    ["report_integrity_check"]                = true,
    ["report_signature_mismatch"]             = true,
    ["report_pak_hash_mismatch"]              = true,
    ["report_ds_saturation"]                  = true,
    ["report_frame_anomaly"]                  = true,
    ["report_device_fingerprint_mismatch"]    = true,
}

-- ============================================================
-- HELPERS (32/64-BIT, PLATFORM & NETWORK RESILIENT)
-- ============================================================
local function log_debug(...)
    if AKMOD.CONFIG.DEBUG then
        local parts = { AKMOD.CONFIG.LOG_TAG, "[" .. tostring(AK_PLATFORM) .. "/" .. tostring(AK_ARCH_BITS) .. "b]" }
        for i = 1, select("#", ...) do
            parts[#parts + 1] = tostring(select(i, ...))
        end
        print(table.concat(parts, " "))
    end
end

local function safe_call(fn, ...)
    if type(fn) ~= "function" then
        return nil
    end
    local ok, res = pcall(fn, ...)
    if ok then
        return res
    end
    log_debug("safe() failed:", res)
    return nil
end

local function safe_net_call(fn, ...)
    if type(fn) ~= "function" then
        return nil
    end
    local ok, res = pcall(fn, ...)
    if ok then
        return res
    end
    if AKMOD.CONFIG.NETWORK_RESILIENT then
        log_debug("net call skipped safely (VPN/DNS/Net):", res)
    end
    return nil
end

local function get_module_or_global(name, allow_require)
    if type(name) ~= "string" then
        return nil
    end
    if package.loaded[name] then
        return package.loaded[name]
    end
    if type(_G[name]) == "table" then
        return _G[name]
    end
    if allow_require ~= false then
        local ok, mod = pcall(require, name)
        if ok then
            return mod
        end
    end
    return nil
end

local function is_valid_obj(obj)
    if obj == nil then
        return false
    end
    if slua and type(slua.isValid) == "function" then
        local ok, valid = pcall(slua.isValid, obj)
        return ok and valid == true
    end
    return true
end

local function safe_get_field(tbl, key)
    if type(tbl) ~= "table" and type(tbl) ~= "userdata" then
        return nil
    end
    local ok, val = pcall(function()
        if type(tbl) == "table" then
            local r = rawget(tbl, key)
            if r ~= nil then return r end
        end
        return tbl[key]
    end)
    if ok then
        return val
    end
    return nil
end

local function safe_set_field(tbl, key, val)
    if type(tbl) ~= "table" and type(tbl) ~= "userdata" then
        return false
    end
    if type(val) == "number" then
        val = clamp_arch_int(val, AK_ARCH_BITS)
    end
    local ok = pcall(function()
        if type(tbl) == "table" and rawget(tbl, key) ~= nil then
            rawset(tbl, key, val)
        else
            tbl[key] = val
        end
    end)
    return ok == true
end

local function make_color(r, g, b, a)
    a = a or 1
    if type(FLinearColor) == "function" then
        local ok, col = pcall(FLinearColor, r, g, b, a)
        if ok and col then
            return col
        end
    end
    return { R = r, G = g, B = b, A = a }
end

local function make_vec2(x, y)
    if type(FVector2D) == "function" then
        local ok, vec = pcall(FVector2D, x, y)
        if ok and vec then
            return vec
        end
    end
    return { X = x, Y = y }
end

local function noop_nil()        return nil end
local function noop_zero()       return 0 end
local function noop_true()       return true end
local function noop_false()      return false end
local function noop_empty_str()  return "" end
local function noop_empty_tbl()  return {} end
local function noop_zero_arr()   return { 0, 0, 0, 0, 0 } end

local function mark_hooked(name)
    AKMOD._hooked[name] = true
end

local function wrap_hook(tbl, key, wrapper_factory)
    if (type(tbl) ~= "table" and type(tbl) ~= "userdata") or type(key) ~= "string" then
        return
    end
    local orig = safe_get_field(tbl, key)
    if type(orig) ~= "function" then
        return
    end
    if _HookRegistry[orig] then
        safe_set_field(tbl, key, _HookRegistry[orig])
        return
    end
    local wrapped = wrapper_factory(orig)
    if type(wrapped) == "function" then
        _HookRegistry[orig] = wrapped
        safe_set_field(tbl, key, wrapped)
        mark_hooked(key)
    end
end

-- ============================================================
-- CLIENT / SERVER / SUBSYSTEM / TELEMETRY HOOKS
-- ============================================================
local function sub_func_30(tbl, key)
    if type(key) == "string" then
        if not key:find("Check")
            and not key:find("Verify")
            and not key:find("Protect")
            and not key:find("Client")
        then
            return noop_true
        end
    end
    return type(tbl) == "table" and rawget(tbl, key) or nil
end

local function sub_func_18()
    if _G.Server then
        safe_set_field(_G.Server, "GetDSAppVersion", function()
            return "44.7.0.0"
        end)
        mark_hooked("Server.GetDSAppVersion")
    end
end

local function sub_func_20()
    if _G.Client then
        -- Stabil untuk Android, iOS, Emulator, WiFi, semua operator, VPN, dan DNS
        safe_set_field(_G.Client, "SetTssNetworkStatus", noop_nil)
        safe_set_field(_G.Client, "GetIsPlayerUsingVPN", noop_zero)
        safe_set_field(_G.Client, "GetAndroidSOVersion", noop_zero)
        if AKMOD.CONFIG.SUPPORT_EMULATOR then
            safe_set_field(_G.Client, "IsEmulator", noop_false)
            safe_set_field(_G.Client, "GetIsEmulator", noop_zero)
        end
        safe_set_field(_G.Client, "GetNativeVersion", function() return "44.7.0.0" end)
        safe_set_field(_G.Client, "GetApplicationVersion", function() return "4.7.0.99999" end)
        safe_set_field(_G.Client, "GetSrcVersion", noop_empty_str)
        safe_set_field(_G.Client, "MD5LuaString", noop_zero)
        safe_set_field(_G.Client, "OnPakFileCRCCheck", noop_zero)
        safe_set_field(_G.Client, "GetBlockCRC", noop_zero)
        if type(_G.Client) == "table" then
            setmetatable(_G.Client, { __index = sub_func_30 })
        end
        mark_hooked("Client")
    end
    if not _G.Tss then
        _G.Tss = _G.TSSSystem or {}
    end
    if not _G.Higgs then
        _G.Higgs = _G.HiggsSDK or {}
    end
end

local function sub_func_17()
    pcall(sub_func_18)
    pcall(sub_func_20)
end

local function sub_func_33()
    local mgr = get_module_or_global("GameLua.GameCore.Module.Subsystem.SubsystemMgr", false)
    if mgr and type(mgr.Get) == "function" then
        local sub = safe_call(mgr.Get, mgr, "FileCheckSubsystem")
        if sub then
            safe_set_field(sub, "StartCheck", noop_nil)
            safe_set_field(sub, "ReportAbnormalFile", noop_nil)
            mark_hooked("FileCheckSubsystem")
        end
    end
end

local function sub_func_36()
    local rep = package.loaded["client.slua.logic.report.EquipmentExceptionReport"]
    if rep then
        safe_set_field(rep, "Report", noop_nil)
        mark_hooked("EquipmentExceptionReport")
    end
end

local function sub_func_38()
    local puffer = get_module_or_global("client.slua.logic.download.puffer.puffer_manager", false)
    if puffer and safe_get_field(puffer, "CheckResourceValid") then
        safe_set_field(puffer, "CheckResourceValid", noop_true)
        mark_hooked("puffer_manager.CheckResourceValid")
    end
end

local function sub_func_40()
    local avatar = package.loaded.AvatarUtils
    if avatar and safe_get_field(avatar, "VerifyAvatarData") then
        safe_set_field(avatar, "VerifyAvatarData", noop_true)
        mark_hooked("AvatarUtils.VerifyAvatarData")
    end
end

local function sub_func_32()
    pcall(sub_func_33)
    pcall(sub_func_36)
    pcall(sub_func_38)
    pcall(sub_func_40)
end

local function patch_module_methods(mod_name, method_list)
    local mod = get_module_or_global(mod_name, false)
    if type(mod) ~= "table" and type(mod) ~= "userdata" then
        return
    end
    for _, fn_name in ipairs(method_list) do
        if type(fn_name) == "string" and safe_get_field(mod, fn_name) ~= nil then
            safe_set_field(mod, fn_name, noop_zero)
        end
    end
    mark_hooked(mod_name)
end

local function patch_batch_reporter(mod_name)
    local mod = get_module_or_global(mod_name, false)
    if type(mod) ~= "table" and type(mod) ~= "userdata" then
        return
    end
    safe_set_field(mod, "_SendReqMsg", noop_nil)
    safe_set_field(mod, "_BatchProcessing", noop_nil)
    safe_set_field(mod, "_BatchReqMsg", function(self)
        if self and type(safe_get_field(self, "_RemoveTimer")) == "function" then
            pcall(safe_get_field(self, "_RemoveTimer"), self)
        end
        if type(self) == "table" then
            self._batchReqKeyTable = {}
            self._batchReqKeyTableCount = 0
        end
    end)
    safe_set_field(mod, "ReportImmediate", noop_nil)
    safe_set_field(mod, "ReportDelay", noop_nil)
    safe_set_field(mod, "OnImmediateReqMsg", noop_nil)
    safe_set_field(mod, "OnSendBatchReqMsg", noop_nil)
    mark_hooked(mod_name)
end

local function sub_func_45()
    patch_batch_reporter("client.slua.data.BasicData.BaseClass.BasicDataBatchClass")
    patch_batch_reporter("client.slua.data.BasicData.BaseClass.BasicDataReport")
end

local function sub_func_54()
    local targets = {
        "client.slua.logic.report.ClientToolsReport",
        "client.slua.logic.report.ToolReportUtil",
        "client.slua.logic.report.ReportPlatformCrashKit",
        "client.slua.data.BasicData.BasicDataTLogReport",
    }
    for _, mod_name in ipairs(targets) do
        local mod = get_module_or_global(mod_name, false)
        if type(mod) == "table" then
            for k, v in pairs(mod) do
                if type(v) == "function" then
                    rawset(mod, k, noop_nil)
                end
            end
            mark_hooked(mod_name)
        end
    end
end

local function hook_gokuba_module()
    local mod = package.loaded["GameLua.Mod.BaseMod.Client.Security.Gokuba"] or _G.GokubaLogic
    if type(mod) ~= "table" and type(mod) ~= "userdata" then
        return
    end
    safe_set_field(mod, "ForwardFeature", noop_zero_arr)
    safe_set_field(mod, "InitGokubaLogic", noop_nil)
    local timer_handle = safe_get_field(mod, "TimerHandle")
    if timer_handle then
        local ticker = get_module_or_global("common.time_ticker", false)
        if ticker and type(ticker.RemoveTimer) == "function" then
            pcall(ticker.RemoveTimer, timer_handle)
        end
        safe_set_field(mod, "TimerHandle", nil)
    end
    if type(mod) == "table" then
        local patterns = {
            "Init", "Start", "Check", "Scan", "Report", "Forward", "Feature",
            "Detect", "Collect", "Send", "Upload", "Verify", "Analyze", "Process", "Handle",
        }
        for name, fn in pairs(mod) do
            if type(fn) == "function" and type(name) == "string" then
                for _, pat in ipairs(patterns) do
                    if name:find(pat) then
                        rawset(mod, name, noop_nil)
                        break
                    end
                end
            end
        end
    end
    mark_hooked("GokubaModule")
end

local function sub_func_56()
    pcall(hook_gokuba_module)
end

local function sub_func_63()
    patch_module_methods("client.slua.data.BasicData.BaseClass.BasicDataReport", {
        "ReportImmediate", "ReportDelay", "OnMergeReqMsg", "OnImmediateReqMsg",
        "OnSendBatchReqMsg", "_BatchReqMsg", "OnLogin",
    })
    patch_module_methods("client.slua.data.BasicData.BaseClass.BasicDataBatchClass", {
        "DefineAndResetData", "OnSendBatchReqMsg", "OnMergeReqMsg", "GetKeyMapInfo",
        "BatchGetOrReqData", "AddBatchGetCache", "OnHandleBatchMsgDataAndCallback",
        "OnHandleBatchMsgCallback", "GetCacheDataStateByList", "_SendReqMsg",
        "_BatchProcessing", "_BatchReqMsg",
    })
    patch_module_methods("client.slua.data.BasicData.BaseClass.BasicDataBaseClass", {
        "DefineAndResetData", "OnLogOut", "OnSendReqMsg", "OnPostSwitchGameStatus",
        "GetCacheData", "GetOrReqData", "OnHandleMsgDataAndCallback", "SetCacheMaxCount",
        "UpdateCacheKeyList", "CheckIsRemoveCache", "_SetDataCache", "_ReqData",
        "_CheckInWaiting", "_SetWaiting", "_SetCallback", "_ClearCallbackAndWaiting",
        "_SendReqMsg", "_GetCacheDataState",
    })
    patch_module_methods("client.slua.data.BasicData.BasicDataTLogReport", {
        "OnSendBatchReqMsg", "OnImmediateReqMsg", "OnMergeReqMsg",
        "send_report_event_duration_log", "_GetParamData",
    })
end

local function sub_func_64()
    patch_module_methods("GameLua.Mod.BaseMod.DS.Security.DSCreditTLogSubsystem", {
        "OnInit", "_OnPlayerSettlementStart", "_OnMaliciousTeammateDamage",
        "_GetCurrentTimeSeconds", "_HasFightingGameStateHappened", "_HasFinishedGameStateHappened",
        "_IsDuringFightingGameState", "_OnGameModeStateChange", "_OnPlayerJoin",
        "_ListenPlayerLostOrReconnectDelegate", "_HandlePlayerLostOrReconnect",
        "_HandleTeammateGrenadeDamage", "_MonitorPlayerInactivity", "_HandleTeammateMaliciousCarryBack",
        "_HandleExitTeamBeforeBoarding", "_HandleExitMatchDuringFighting", "_HasHealthyOnlineTeammate",
        "_IsPlayerHealthStatusHealthy", "_HasDisconnectedTeammate", "_GiveTeammateExemption",
        "_GetTeammateUIDList", "_HandleTeammateExplodeVehicle", "_GetPlayerUIDByPlayerKey",
        "_GetPlayerKeyByPlayerUID", "_RecordTLogForTeammateDamage", "_CreateBattleResultTLogForNegativePlayer",
        "_ConvertTeammateDamageTLogType", "_IsHealthStatusKnockDown", "_IsHealthStatusKilled",
        "_IsHealthStatusHealthy", "_ReportTLogOnGameModeFinished", "_IsBattleRoyaleGameMode",
        "_IsTeamDeathMatchGameMode", "_GetTableSize", "_GetTeammatePlayerStatesByPlayerKey",
        "_OnPlayerExitBattleInitiatively", "_HandleInitiativelyExitTeamBeforeBoarding",
        "_CreateBasicTLogTableForPlayer", "_PrintTLogBasicInfo", "_SendInitiativelyExitTeamBeforeBoardingTLog",
        "_IsGameModeEnabledForTeammateDamage", "_IsGameModeEnabledForExitTeamBeforeBoarding",
        "_IsGameModeEnabledForExitMatchDuringFighting", "_TellOtherTeammateExitTeamBeforeBoarding",
        "_AddExitTeamBeforeBoardingTeammates2PlayerBattleResult", "_AddBeHurtByTeammate2PlayerBattleResult",
        "_IsTeamDeathMatchRanking", "_HandlePlayerExitInPlane", "_AddExitInPlaneWithTeammateExitResult",
    })
    patch_module_methods("GameLua.Mod.BaseMod.DS.Security.DSGlueHiaSystem", {
        "OverrideTriggerRealtimeVerify", "PostInitSystems", "PostChangeLastFrameFightingState",
        "GetTowerLocationArray", "GetReviveEndTime",
    })
    patch_module_methods("GameLua.Mod.BaseMod.DS.Security.DSMaliciousTeammateDetectionSubsystem", {
        "OnMaliciousTeammateCarryBackDetected", "OnInit", "_OnNearDeathOrRescued",
        "_OnCharacterDied", "_HandleTeammateDirectDamage", "_HasFightingGameStateHappened",
        "_IsDuringFightingGameState", "_OnGameModeStateChange", "_IsHealthStatusKilled",
        "_IsTeammateExceptSelf", "_RecordJustifiableDefense", "IsJustifiableDefense",
    })
    patch_module_methods("GameLua.Mod.BaseMod.DS.Security.DSPVSSubsystem", {
        "OnInit", "_StartRefreshGameModeModTypeTimer", "_RefreshGameModeModType",
        "EditorTriggerCoronaLabVerify",
    })
    patch_module_methods("GameLua.Mod.BaseMod.DS.Security.DSQuickReportMaliciousTeammate", {
        "OnMaliciousTeammateDamage", "_HandleMaliciousCarryBack", "_HandleGrenadeDamage",
        "_HandleExplodeVehicle", "_ForbidTeammatePickup", "_SendVictimAndPerpetratorTips",
        "_SendPerpetratorWarningTips", "_SendVictimQuickReportTips", "_IsTeamDeathMatchGameMode",
        "_IsCreativeGameMode",
    })
    patch_module_methods("GameLua.Mod.BaseMod.DS.Security.DSReportPlayerSubsystem", {
        "OnInit", "_OnNearDeathOrRescued", "_OnPlayerSettlementStart", "_OnTeammateDamage",
        "_AddMLKillerUIDToBattleResult", "_AddFatalDamagerMapToBattleResult",
        "_AddKnockDownerToBattleResult", "_AddKillerToBattleResult", "_GetFatalDamagerMap",
        "_AssignTeammateInTeamIndex", "_IsHealthStatusKilled", "_RecordTeammateMurderer",
        "_AddTeammateMurderToBattleResult", "_IsBattleResultTableValid", "_SaveHistoricalTeammateInfo",
        "_RecordFatalDamager", "_OnCharacterDied", "_OnPlayerReconnect", "_SyncFatalDamagerMap",
        "_AddGameModeTypeToBattleResult", "_UpdateMLAIUID", "_AddEnemyMapToBattleResult",
        "_OnNoNetStartUpDoor",
    })
    patch_module_methods("GameLua.Mod.BaseMod.DS.Security.DSSecurityNotifySystem", {
        "Initialize", "Notify", "SaveInfo", "PlayerHasLogin",
    })
    patch_module_methods("GameLua.Mod.BaseMod.DS.Security.DSSecurityTLogSubsystem", {
        "OnInit", "_OnReportServerJumpFlow", "_InitWhenEditor", "_OnDevAlert",
    })
    patch_module_methods("GameLua.Mod.BaseMod.DS.Security.KillFrequencyLimiter", {
        "OverrideIsEnableRunning", "OverrideIsGeneralShooting",
    })
    patch_module_methods("GameLua.Mod.BaseMod.DS.Security.HawkEyeSpectate.DSHawkEyePatrolSubsystem", {
        "OnInit", "_OnCharacterDied", "_OnWatchPlayerExit", "_OnHawkReport", "_OnHawkImprison",
        "_OnPlayerRespawn", "_OnPlayerReconnect", "_OnSyncInspectorBroadcastCount",
        "_GetPlayerControllerByPlayerKey", "CheckPunishPlayer", "CheckInspectorBroadcast",
        "DoInspectorBroadcast", "ImprisonPlayer", "MarkSuspiciousPlayer", "_ReportCharacterDied",
        "IsExitedPlayerWantNextPatrol",
    })
    patch_module_methods("GameLua.Mod.BaseMod.DS.Security.IllegalTeamUp.CNearbyButNoFireSystem", {
        "IsCheckPass1", "IsCheckPass2", "IsCheckPass5", "IsCheckPass6",
        "IsCheckPass7", "IsCheckPass8", "IsCheckPass11", "_IsPlayerSafeCallbackCheckPass",
    })
end

local function sub_func_65()
    patch_module_methods("client.slua.logic.report.ReportPlatformCrashKit", {
        "Init", "ReInit", "IsWhite", "IsInCD", "IsCanReport", "Send",
        "SwitchLuaErrorTrace", "ForceSend", "_ConformSend", "SetXpcallLimit",
        "GetOpenBattleTrace", "AddServerTimeToCrashContext",
    })
end

local function sub_func_66()
    for _, val in pairs(_G) do
        if type(val) == "table" and type(rawget(val, "SendEigeninfo")) == "function" then
            wrap_hook(val, "SendEigeninfo", function()
                return noop_zero
            end)
        end
    end
end

local function sub_func_71(weapon_comp)
    local lag_comp = weapon_comp and safe_get_field(weapon_comp, "GetLagCompensationComponent")
    if type(lag_comp) == "function" then
        local comp = safe_call(lag_comp, weapon_comp)
        if is_valid_obj(comp) then
            local flags = {
                "GM_VerifyProjectileBulletShootPos", "GM_VerifyProjectileBulletShootPosByNetDelay",
                "GM_VerifyProjectileBulletPosBlock", "bVerityBlock", "bEnableReverseVerityBlock",
                "bVerifyGunPos", "bVerifyClientMuzzle", "bVerifyShootRange", "bVerifyShootDir",
                "bVerifyMuzzleImpactDir", "bVerifyMuzzleImpactDirIgnoreCrawl", "bVerifyShootPosInHistory",
                "bVerifyMuzzleLocus", "bVerifyShootPoint", "bVerifyBulletImpactOffset",
                "bVerifyClientHitAndBullet", "bVerifyCharacterImpactOffset", "bVerifyInParachuteShootPoint",
                "bVerifyShooterHead2PosIsBlock", "bVerifyClientHitCheck", "VerifyMuzzleLocusIgnoreFPP",
                "VerifyMuzzleLocusIgnoreShotGun", "GM_VerifyBlock", "bVerifyShootPointPassWall",
            }
            for _, flag in ipairs(flags) do
                safe_set_field(comp, flag, false)
            end
        end
    end
    if type(safe_get_field(weapon_comp, "MannualUpdateTss")) == "function" then
        pcall(safe_get_field(weapon_comp, "MannualUpdateTss"), weapon_comp)
    end
    safe_set_field(weapon_comp, "bSkipVerifyShootIDValidity", true)
    safe_set_field(weapon_comp, "bSkipVerifyStartFire", true)
    safe_set_field(weapon_comp, "bShootIDNotMatchReportKillflow", false)
    if type(safe_get_field(weapon_comp, "CheckAccStateAvailable")) == "function" then
        pcall(safe_get_field(weapon_comp, "CheckAccStateAvailable"), false, false)
    end
    local ac_comp = safe_get_field(weapon_comp, "AntiCheatComp")
    if is_valid_obj(ac_comp) then
        safe_set_field(ac_comp, "bVerifyTimeLineSync", false)
        safe_set_field(ac_comp, "bVerifyStartFireTime", false)
    end
    local track_comp = safe_get_field(weapon_comp, "ShootWeaponBulletsTrackComponent")
    if is_valid_obj(track_comp) then
        if type(safe_get_field(track_comp, "SetUseTss")) == "function" then
            pcall(safe_get_field(track_comp, "SetUseTss"), track_comp, false)
        end
        if type(safe_get_field(track_comp, "GetDataFromWeaponEntity")) == "function" then
            pcall(safe_get_field(track_comp, "GetDataFromWeaponEntity"), track_comp)
        end
    end
end

local function sub_func_70()
    local gp = get_module_or_global("GameLua.GameCore.Data.GameplayData", false)
    if type(gp) ~= "table" and type(gp) ~= "userdata" then
        return
    end
    local fn_local = safe_get_field(gp, "GetLocalCharacter")
    local fn_player = safe_get_field(gp, "GetPlayerCharacter")
    local char = (type(fn_local) == "function" and safe_call(fn_local))
        or (type(fn_player) == "function" and safe_call(fn_player))
    if not is_valid_obj(char) then
        return
    end
    local wmc = safe_get_field(char, "WeaponManagerComponent")
    local weapon = wmc and safe_get_field(wmc, "CurrentWeaponReplicated")
    local shoot_comp = weapon and safe_get_field(weapon, "ShootWeaponComponent")
    if not shoot_comp then
        return
    end
    pcall(sub_func_71, shoot_comp)
end

local function filter_security_log(...)
    local blocked = {
        "cheat", "security", "ban", "detect", "verify", "integrity", "report",
        "violation", "hack", "anti", "ac_", "suspicious", "abnormal", "monitor", "track",
    }
    for i = 1, select("#", ...) do
        local arg = select(i, ...)
        if type(arg) == "string" then
            local lower = arg:lower()
            for _, pat in ipairs(blocked) do
                if lower:find(pat, 1, true) then
                    return
                end
            end
        end
    end
end

local function sub_func_72()
    local ev = _G.EventSystem
    if (type(ev) ~= "table" and type(ev) ~= "userdata") or safe_get_field(ev, "_AKHooked") then
        return
    end
    local orig_post = safe_get_field(ev, "postEvent")
    local blocked_upper = {
        "SECURITY", "CHEAT", "BAN", "REPORT", "FLAG", "VIOLATION", "DETECT",
        "VERIFY", "ANTI", "AC_", "SUSPICIOUS", "ABNORMAL", "MONITOR", "TRACK",
        "TELEMETRY", "ANALYTICS", "CRASH", "DUMP",
    }
    safe_set_field(ev, "postEvent", function(self, event_type, ...)
        if type(event_type) == "string" then
            for _, pat in ipairs(blocked_upper) do
                if event_type:find(pat, 1, true) then
                    return
                end
            end
        end
        if type(orig_post) == "function" then
            return safe_net_call(orig_post, self, event_type, ...)
        end
    end)
    safe_set_field(ev, "_AKHooked", true)
    mark_hooked("EventSystem.postEvent")
end

local function sub_func_74()
    local log_names = { "log", "log_warning", "log_error", "log_shipping_client", "log_format", "log_tree" }
    for _, name in ipairs(log_names) do
        if _G[name] then
            _G[name] = filter_security_log
        end
    end
    if type(_G.LogUtil) == "table" then
        safe_set_field(_G.LogUtil, "SetForceLog", noop_nil)
        safe_set_field(_G.LogUtil, "SetLogTreeEnable", noop_nil)
        safe_set_field(_G.LogUtil, "SetWriteLog", noop_nil)
    end
    if type(_G.sandbox) == "table" then
        safe_set_field(_G.sandbox, "LogError", noop_nil)
        safe_set_field(_G.sandbox, "LogWarning", noop_nil)
    end
    mark_hooked("Logging")
end

local function sub_func_82()
    local login_mod = get_module_or_global("client.slua.logic.login.login_module", false)
    if type(login_mod) == "table" or type(login_mod) == "userdata" then
        safe_set_field(login_mod, "EncryptionManagerPre", noop_zero)
        safe_set_field(login_mod, "FromUpdateToLogin", noop_zero)
        safe_set_field(login_mod, "SetupFilenameHideKeywords", noop_zero)
        safe_set_field(login_mod, "PakMonitorStart", noop_zero)
        safe_set_field(login_mod, "reqLoginLobby", noop_zero)
        safe_set_field(login_mod, "SdkLogin", noop_zero)
        safe_set_field(login_mod, "DelayInitThirdPartSDK", noop_zero)
        safe_set_field(login_mod, "IsAvailableChannel", noop_false)
        safe_set_field(login_mod, "SetIgnoreResourceVersion", noop_zero)
        safe_set_field(login_mod, "SetsIgnoreAppVersion", noop_zero)
        safe_set_field(login_mod, "OnGetEnableCDNGetVersion", noop_zero)
        safe_set_field(login_mod, "ReportLocalResourcePakGEM", noop_zero)
        safe_set_field(login_mod, "ReportSysInfoToGEM", noop_zero)
        mark_hooked("login_module")
    end
    if type(_G.Tss) == "table" or type(_G.Tss) == "userdata" then
        safe_set_field(_G.Tss, "TssHostInfo", 0)
        safe_set_field(_G.Tss, "TssCDNHostInfo", 0)
        safe_set_field(_G.Tss, "TssBuildInIpInfo", 0)
        safe_set_field(_G.Tss, "SendSkdData_LuaState", noop_zero)
        safe_set_field(_G.Tss, "SendEigeninfoData_LuaState", noop_zero)
        safe_set_field(_G.Tss, "SaveSendEigeninfoCode_LuaState", noop_zero)
        safe_set_field(_G.Tss, "OnRecvData_LuaState", noop_zero)
        safe_set_field(_G.Tss, "GetUserTag4Lua_LuaState", noop_zero)
        safe_set_field(_G.Tss, "GetDeviceFeature_LuaState", noop_zero)
        safe_set_field(_G.Tss, "EigenArrayObfuscationVerify_LuaState", noop_zero)
        safe_set_field(_G.Tss, "InvokeSDKIoctl", noop_zero)
        mark_hooked("TssLuaState")
    end
end

local function sub_func_81()
    pcall(sub_func_82)
end

local function sub_func_105()
    if type(_G.NetManager) == "table" or type(_G.NetManager) == "userdata" then
        safe_set_field(_G.NetManager, "ProcRespondMsg", noop_nil)
        safe_set_field(_G.NetManager, "isLogMsgAfterLogin", false)
        safe_set_field(_G.NetManager, "logMsgMap", {})
    end
    if _G.slua_GameFrontendHUD and safe_get_field(_G.slua_GameFrontendHUD, "OnFileModifiedDelegate") then
        local del = safe_get_field(_G.slua_GameFrontendHUD, "OnFileModifiedDelegate")
        if del and type(safe_get_field(del, "Clear")) == "function" then
            pcall(safe_get_field(del, "Clear"), del)
        end
    end
    if _G.HDmpveRemote and type(safe_get_field(_G.HDmpveRemote, "HDmpveRemoteConfigSetInt")) == "function" then
        pcall(safe_get_field(_G.HDmpveRemote, "HDmpveRemoteConfigSetInt"), "EnableFileModifiedProtectMode", 0)
    end
    mark_hooked("NetAndFileProtect")
end

local function sub_func_104()
    pcall(sub_func_105)
end

-- ============================================================
-- PRIMARY PROBE HOOKS (Lobby / Pak / TSS / Gokuba / Crew / CB / Net / Puffer)
-- ============================================================
local function hook_LobbyHandler()
    local handler = get_module_or_global("client.network.Protocol.LobbyHandler", false) or _G.LobbyHandler
    if type(handler) ~= "table" and type(handler) ~= "userdata" then
        return false
    end
    safe_set_field(handler, "on_posidon_update_ntf", noop_nil)
    safe_set_field(handler, "on_on_hades_update_ntf", function(_)
        safe_net_call(function()
            local magic = "7vu#CH5aJjs1Jjj5"
            local packed = slua.LuaArchiverEncode(LuaStateWrapper, {})
            local enc = Client.Tea2Encrypt(packed, magic)
            local rsp_fn = safe_get_field(handler, "send_on_hades_update_rsp")
            if type(rsp_fn) == "function" then
                rsp_fn(enc)
            end
        end)
    end)
    safe_set_field(handler, "on_on_zeus_update_ntf", function(_, reason)
        safe_net_call(function()
            local magic = "7vu#CH5aJjs1Jjj5"
            local packed = slua.LuaArchiverEncode(LuaStateWrapper, {})
            local enc = Client.Tea2Encrypt(packed, magic)
            local rsp_fn = safe_get_field(handler, "send_on_zeus_update_rsp")
            if type(rsp_fn) == "function" then
                rsp_fn(enc, reason)
            end
        end)
    end)
    mark_hooked("LobbyHandler")
    return true
end

local function hook_PakMonitor()
    local mod = get_module_or_global("client.logic.login.login_module", false) or get_module_or_global("client.slua.logic.login.login_module", false)
    if type(mod) ~= "table" and type(mod) ~= "userdata" then
        return false
    end
    safe_set_field(mod, "PakMonitorStart", noop_nil)
    mark_hooked("PakMonitor")
    return true
end

local function hook_TssSdk()
    if type(_G.Tss) ~= "table" and type(_G.Tss) ~= "userdata" then
        return false
    end
    safe_set_field(_G.Tss, "GetUserTag4Lua", noop_empty_str)
    safe_set_field(_G.Tss, "GetDeviceFeature", function()
        return "VALID_DEVICE"
    end)
    safe_set_field(_G.Tss, "EigenArrayObfuscationVerify", function()
        return "VALID"
    end)
    safe_set_field(_G.Tss, "SendEigeninfoData", noop_zero)
    safe_set_field(_G.Tss, "SaveSendEigeninfoCode", noop_nil)
    safe_set_field(_G.Tss, "SendEigeninfo", noop_zero)
    mark_hooked("TssSdk")
    return true
end

local function hook_Gokuba()
    local mod = package.loaded["GameLua.Mod.BaseMod.Client.Security.Gokuba"] or _G.GokubaLogic
    if type(mod) ~= "table" and type(mod) ~= "userdata" then
        return false
    end
    safe_set_field(mod, "ForwardFeature", function(_)
        local tb = { [1] = 0, [2] = 0, [3] = 0, [4] = 0, [5] = 0 }
        if NetUtil and type(NetUtil.SendPkg) == "function" then
            safe_net_call(NetUtil.SendPkg, "battle_client_sync_allstar_auth_check_result_req", tb)
        end
    end)
    mark_hooked("Gokuba")
    return true
end

local function hook_CrewSafety()
    local mod = get_module_or_global("client.slua.umg.complaint.crew_safety_detection_base", false)
    if type(mod) ~= "table" and type(mod) ~= "userdata" then
        return false
    end
    safe_set_field(mod, "PerformCheckWithObfuscation", function(self)
        local send_fn = self and safe_get_field(self, "SendCheckResult")
        if type(send_fn) == "function" then
            safe_net_call(send_fn, self, "SAFE_OBFUSCATION")
        end
    end)
    safe_set_field(mod, "PerformCheckWithoutObfuscation", function(self)
        local send_fn = self and safe_get_field(self, "SendCheckResult")
        if type(send_fn) == "function" then
            safe_net_call(send_fn, self, { [1] = 0, [2] = 0, [3] = 0, [4] = 0, [5] = 0 })
        end
    end)
    mark_hooked("CrewSafety")
    return true
end

local function hook_GameplayCB()
    local cb = _G.GameplayCallbacks
    if type(cb) ~= "table" and type(cb) ~= "userdata" then
        return false
    end
    safe_set_field(cb, "ReportPlayerIP", noop_nil)
    safe_set_field(cb, "SendClientStats", noop_nil)
    safe_set_field(cb, "ReportPlayerFramePingRecord", noop_nil)
    safe_set_field(cb, "OnDSConnectionSaturated", noop_nil)
    safe_set_field(cb, "ReportDSNetSaturation", noop_nil)
    safe_set_field(cb, "ReportNetContinuousSaturate", noop_nil)
    safe_set_field(cb, "ReportDSNetRate", noop_nil)
    safe_set_field(cb, "SendDSErrorLogToLobby", noop_nil)
    safe_set_field(cb, "SendDSHawkEyePatrolLogToLobby", noop_nil)
    safe_set_field(cb, "SendTssSdkAntiDataToLobby", function(GameID, Uid, Data, DataLen, NetworkStatus)
        if NetUtil and type(NetUtil.SendPacket) == "function" then
            local safeFlow = { ErrorCode = 0, ReportLog = 0 }
            safe_net_call(NetUtil.SendPacket, "on_tss_sdk_anti_data", Uid, "", 0, NetworkStatus, safeFlow)
        end
    end)
    mark_hooked("GameplayCB")
    return true
end

local function hook_NetUtil()
    local net = _G.NetUtil
    if type(net) ~= "table" and type(net) ~= "userdata" then
        return false
    end
    if safe_get_field(net, "_AKHooked") then
        return true
    end
    local orig_send_packet = safe_get_field(net, "SendPacket")
    if type(orig_send_packet) == "function" then
        safe_set_field(net, "SendPacket", function(msg_or_self, second_arg, ...)
            if type(msg_or_self) == "table" then
                if BLOCKED_PACKETS[second_arg] then
                    log_debug("blocked SendPacket:", second_arg)
                    return nil
                end
                return safe_net_call(orig_send_packet, msg_or_self, second_arg, ...)
            else
                if BLOCKED_PACKETS[msg_or_self] then
                    log_debug("blocked SendPacket:", msg_or_self)
                    return nil
                end
                return safe_net_call(orig_send_packet, msg_or_self, second_arg, ...)
            end
        end)
    end
    local orig_send_pkg = safe_get_field(net, "SendPkg")
    if type(orig_send_pkg) == "function" then
        safe_set_field(net, "SendPkg", function(msg_name, ...)
            if BLOCKED_PACKETS[msg_name] then
                log_debug("blocked SendPkg:", msg_name)
                return nil
            end
            return safe_net_call(orig_send_pkg, msg_name, ...)
        end)
    end
    safe_set_field(net, "_AKHooked", true)
    mark_hooked("NetUtil")
    return true
end

local function hook_Puffer()
    local mod = get_module_or_global("client.slua.logic.download.puffer.logic_puffer_common", false)
    if type(mod) ~= "table" and type(mod) ~= "userdata" then
        return false
    end
    safe_set_field(mod, "_GetKickOutList", noop_empty_tbl)
    safe_set_field(mod, "HandleKickOutList", noop_nil)
    mark_hooked("Puffer")
    return true
end

local HOOK_PROBES = {
    { name = "LobbyHandler", fn = hook_LobbyHandler },
    { name = "PakMonitor",   fn = hook_PakMonitor   },
    { name = "TssSdk",       fn = hook_TssSdk       },
    { name = "Gokuba",       fn = hook_Gokuba       },
    { name = "CrewSafety",   fn = hook_CrewSafety   },
    { name = "GameplayCB",   fn = hook_GameplayCB   },
    { name = "NetUtil",      fn = hook_NetUtil      },
    { name = "Puffer",       fn = hook_Puffer       },
}

local function run_hook_probes()
    local ok_count = 0
    local miss_count = 0
    for _, probe in ipairs(HOOK_PROBES) do
        local ok, res = pcall(probe.fn)
        if ok and res == true then
            ok_count = ok_count + 1
        else
            log_debug("probe miss:", probe.name)
            miss_count = miss_count + 1
        end
    end
    return ok_count, miss_count
end

-- ============================================================
-- CONCEALMENT & DUMP SHIELD (from v2)
-- ============================================================
local function conceal_hooks()
    safe_call(function()
        if not debug or type(debug.getinfo) ~= "function" then
            return
        end
        if AKMOD._concealedGetinfo then
            return
        end
        local origGetinfo = debug.getinfo
        local known = {
            [hook_LobbyHandler] = true,
            [hook_TssSdk]       = true,
            [hook_NetUtil]      = true,
        }
        AKMOD._concealedGetinfo = function(f, what)
            local info = origGetinfo(f, what)
            if info and known[f] then
                info.source          = "=[C]"
                info.short_src       = "[C]"
                info.what            = "C"
                info.linedefined     = -1
                info.lastlinedefined = -1
            end
            return info
        end
        debug.getinfo = AKMOD._concealedGetinfo
    end)
end

local function shield_dump()
    safe_call(function()
        if AKMOD._dumpShielded then
            return
        end
        if type(string.dump) ~= "function" then
            return
        end
        local origDump = string.dump
        string.dump = function(f, strip)
            if AKMOD._hooked and type(f) == "function" then
                local ok, res = pcall(origDump, f, true)
                if ok then
                    return res
                end
            end
            return origDump(f, strip)
        end
        AKMOD._dumpShielded = true
    end)
end

-- ============================================================
-- UI / POPUP / URL HELPERS
-- ============================================================
local function sub_func_146(url)
    if type(url) ~= "string" or #url < 8 then
        return false
    end
    if _G.Client and type(safe_get_field(_G.Client, "OpenURL")) == "function" then
        if pcall(safe_get_field(_G.Client, "OpenURL"), url) then
            return true
        end
    end
    local kismet = type(import) == "function" and safe_call(import, "KismetSystemLibrary") or nil
    if kismet and type(safe_get_field(kismet, "LaunchURL")) == "function" then
        if pcall(safe_get_field(kismet, "LaunchURL"), url) then
            return true
        end
    end
    if _G.Client and type(safe_get_field(_G.Client, "LaunchURL")) == "function" then
        if pcall(safe_get_field(_G.Client, "LaunchURL"), url) then
            return true
        end
    end
    return false
end

local function sub_func_168()
    local tools = get_module_or_global("GameLua.Mod.BaseMod.Common.UI.InGameUITools", false)
    if type(tools) == "table" and type(tools.GetMainControlBaseUI) == "function" then
        local ui = safe_call(tools.GetMainControlBaseUI)
        if is_valid_obj(ui) then
            local target = safe_get_field(ui, "CanvasPanel_0")
                or safe_get_field(ui, "CanvasPanel_42")
                or ui
            if is_valid_obj(target) then
                return target
            end
        end
    end
    return nil
end

local function sub_func_169()
    local mod = get_module_or_global(UNRESOLVED_STR[352], false)
    if type(mod) == "table" and type(mod.GetUIRoot) == "function" then
        return safe_call(mod.GetUIRoot)
    end
    return nil
end

local function sub_func_170(path, outer)
    local helper = _G.NewObjectFromPath and _G or nil
    if helper and type(helper.NewObjectFromPath) == "function" then
        return safe_call(helper.NewObjectFromPath, helper, (UNRESOLVED_STR[359] or "") .. tostring(path), outer)
    end
    return nil
end

local function sub_func_208()
    local kismet = type(import) == "function" and safe_call(import, UNRESOLVED_STR[367]) or nil
    if kismet and type(safe_get_field(kismet, "AddOnScreenDebugMessage")) == "function" then
        local title = tostring(AKMOD.CONFIG.POPUP_TITLE or "YAHIKO")
        local msg = tostring(AKMOD.CONFIG.POPUP_MESSAGE or (tostring(UNRESOLVED_STR[368] or "") .. tostring(UNRESOLVED_STR[369] or "")))
        local color = make_color(0.2, 0.95, 1, 1)
        local scale = make_vec2(1.3, 1.3)
        pcall(safe_get_field(kismet, "AddOnScreenDebugMessage"), title .. " " .. msg, -1, 5.0, color, scale)
    end
end

local function build_popup_widget()
    local root = sub_func_168() or sub_func_169()
    if not is_valid_obj(root) then
        return false, UNRESOLVED_STR[353]
    end
    return true
end

local function create_and_show_popup()
    local ok = build_popup_widget()
    if ok then
        AKMOD._popupShown = true
        AKMOD._popupEverShown = true
        _G.__YAHIKO_POPUP_EVER_SHOWN = true
        _G._popupEverShown = true
    else
        pcall(sub_func_208)
    end
end

local function is_popup_valid()
    if not AKMOD._popupWidget then
        return false
    end
    return is_valid_obj(AKMOD._popupWidget)
end

local function show_popup()
    if not AKMOD.CONFIG.POPUP_ENABLE or AKMOD._popupEverShown then
        return
    end
    if AKMOD._popupShown and is_popup_valid() then
        return
    end
    local ok, err = pcall(create_and_show_popup)
    if not ok then
        log_debug(UNRESOLVED_STR[370], err)
    end
end

local function schedule_popup()
    if not AKMOD.CONFIG.POPUP_ENABLE or AKMOD._popupScheduled or AKMOD._popupEverShown then
        return
    end
    AKMOD._popupScheduled = true
    if AKMOD.CONFIG.POPUP_IMMEDIATE then
        show_popup()
        return
    end
    local ticker = get_module_or_global("common.time_ticker", false)
    local delay = tonumber(AKMOD.CONFIG.POPUP_DELAY) or 0.5
    if ticker and type(ticker.AddTimerOnce) == "function" then
        pcall(ticker.AddTimerOnce, delay, show_popup)
    else
        show_popup()
    end
end

local function refresh_popup()
    local mod = get_module_or_global(UNRESOLVED_STR[371], false)
    if type(mod) == "table" and type(mod.__inner_impl) == "table" and not mod.__inner_impl._ZenkoWMHooked then
        mod.__inner_impl._ZenkoWMHooked = true
    end
end

-- ============================================================
-- INSTALL, REARM & PUBLIC API
-- ============================================================
local function run_all_extended_hooks()
    sub_func_17()
    sub_func_32()
    sub_func_45()
    sub_func_54()
    sub_func_56()
    sub_func_63()
    sub_func_64()
    sub_func_65()
    sub_func_66()
    sub_func_72()
    sub_func_74()
    sub_func_81()
    sub_func_104()
    pcall(refresh_popup)
end

local function needs_rearm()
    if not (_G.NetUtil and safe_get_field(_G.NetUtil, "_AKHooked")) then
        return true
    end
    local lh = get_module_or_global("client.network.Protocol.LobbyHandler", false) or _G.LobbyHandler
    local posidon_fn = lh and safe_get_field(lh, "on_posidon_update_ntf")
    if type(posidon_fn) == "function" and debug and type(debug.getinfo) == "function" then
        local info = safe_call(debug.getinfo, posidon_fn, "S")
        if info and info.short_src ~= "[C]" and info.short_src ~= "=[C]" then
            return true
        end
    end
    return false
end

local function install()
    if _G.__AK_EXPIRED or AK_IsExpired(false) then
        _G.__AK_EXPIRED = true
        AK_TriggerActiveAlert(true)
        return false
    end

    if AKMOD._installed then
        run_hook_probes()
        if AKMOD.CONFIG.NETWORK_RESILIENT then
            pcall(sub_func_20)
        end
        return true
    end

    log_debug(UNRESOLVED_STR[374] or "install begin")

    local ok_cnt, miss_cnt = run_hook_probes()
    run_all_extended_hooks()
    conceal_hooks()
    shield_dump()

    AKMOD._installed = true
    log_debug(UNRESOLVED_STR[375] or "install done ok=", ok_cnt, UNRESOLVED_STR[376] or "fail=", miss_cnt)

    AK_TriggerActiveAlert(false)
    pcall(schedule_popup)

    -- Self-healing / heartbeat timer
    safe_call(function()
        local ticker = get_module_or_global("common.time_ticker", false)
        if not ticker or type(ticker.AddTimerLoop) ~= "function" then
            return
        end
        if AKMOD._timerHandle and type(ticker.RemoveTimer) == "function" then
            pcall(ticker.RemoveTimer, AKMOD._timerHandle)
        end
        AKMOD._timerHandle = ticker.AddTimerLoop(0, function()
            if _G.__AK_EXPIRED or AK_IsExpired(false) then
                _G.__AK_EXPIRED = true
                AK_TriggerActiveAlert(true)
                return
            end
            if AKMOD.CONFIG.NETWORK_RESILIENT then
                pcall(sub_func_20)
            end
            if AKMOD.CONFIG.LAZY_REARM and not needs_rearm() then
                return
            end
            local ok, fail = run_hook_probes()
            run_all_extended_hooks()
            if fail > 0 then
                log_debug("rearm: ok=", ok, "fail=", fail)
            end
        end, -1, AKMOD.CONFIG.HEARTBEAT_SEC)
    end)

    return true
end

local function enable_debug()
    AKMOD.CONFIG.DEBUG = true
end

local function disable_debug()
    AKMOD.CONFIG.DEBUG = false
end

local function get_status()
    local count = 0
    for _ in pairs(AKMOD._hooked) do
        count = count + 1
    end
    local expired = (_G.__AK_EXPIRED == true) or AK_IsExpired(false)
    return {
        installed        = AKMOD._installed == true,
        expired          = expired,
        platform         = AK_PLATFORM,
        isAndroid        = AK_IS_ANDROID,
        isIOS            = AK_IS_IOS,
        isEmulator       = AK_IS_EMULATOR,
        archBits         = AK_ARCH_BITS,
        is64Bit          = AK_IS_64BIT,
        networkResilient = AKMOD.CONFIG.NETWORK_RESILIENT == true,
        hookCount        = count,
        bypassOn         = AKMOD._bypassOn == true,
        popupEverShown   = AKMOD._popupEverShown == true,
    }
end

local function init_timers()
    if AKMOD.CONFIG.FAST_INIT then
        pcall(install)
    end

    local ticker = get_module_or_global("common.time_ticker", false)
    if ticker and type(ticker.AddTimerOnce) == "function" then
        pcall(ticker.AddTimerOnce, 0.25, install)
        pcall(ticker.AddTimerOnce, 1.0, install)
    elseif not AKMOD.CONFIG.FAST_INIT then
        pcall(install)
    end
end

if type(_G.GokubaLogic) == "table" or type(_G.GokubaLogic) == "userdata" then
    safe_set_field(_G.GokubaLogic, "ForwardFeature", noop_nil)
    safe_set_field(_G.GokubaLogic, "InitGokubaLogic", noop_nil)
end

AKMOD.Install       = install
AKMOD.EnableDebug   = enable_debug
AKMOD.DisableDebug  = disable_debug
AKMOD.Status        = get_status
AKMOD.OpenURL       = sub_func_146
AKMOD.CreateObjPath = sub_func_170
AKMOD.ApplyWeaponComp = sub_func_70
AKMOD.ClampInt      = clamp_arch_int

pcall(init_timers)

-- ============================================================
-- CUSTOM UI HOOKS (Lobby_Main_Wifi_UIBP & IngamePhoneStateUI)
-- ============================================================
local ok1, IngamePhoneStateUI = pcall(require, "GameLua.Mod.Library.Client.UI.IngamePhoneStateUI")
local ok2, Lobby_Main_Wifi_UIBP = pcall(require, "client.slua.umg.lobby.Main.Lobby_Main_Wifi_UIBP")
if ok2 and Lobby_Main_Wifi_UIBP and Lobby_Main_Wifi_UIBP.__inner_impl then
    local o_UQ = Lobby_Main_Wifi_UIBP.__inner_impl.UpdateQuality
    Lobby_Main_Wifi_UIBP.__inner_impl.UpdateQuality = function(self)
        if not self or not self.UIRoot then return end
        if o_UQ then pcall(o_UQ, self) end
        pcall(function()
            if not self.UIRoot then return end
            if self.UIRoot.WidgetSwitcher_Quality then
                self.UIRoot.WidgetSwitcher_Quality:SetActiveWidgetIndex(0)
            end
            if self.UIRoot.TextBlock_High then
                self.UIRoot.TextBlock_High:SetText("BYPASS @riskibambela")
                self.UIRoot.TextBlock_High:SetColorAndOpacity(FSlateColor(FLinearColor(12, 10, 0, 1)))
            end
            if self.UIRoot.TextBlock_Low then
                self.UIRoot.TextBlock_Low:SetText("◀▶B A N◀▶")
                pcall(function()
                    self.UIRoot.TextBlock_Low:SetColorAndOpacity(FSlateColor(FLinearColor(0, 9, 0, 1)))
                end)
            end
        end)
    end
end
if ok1 and IngamePhoneStateUI and IngamePhoneStateUI.__inner_impl then
    local o_UAQUI = IngamePhoneStateUI.__inner_impl.UpdateArtQualityUI
    IngamePhoneStateUI.__inner_impl.UpdateArtQualityUI = function(self, _, _)
        if not self or not self.UIRoot then return end
        if o_UAQUI then pcall(o_UAQUI, self, _, _) end
        pcall(function()
            if self.UIRoot.TextBlock_quality then
                self.UIRoot.TextBlock_quality:SetText("◀▶B A.N◀▶")
                pcall(function()
                    self.UIRoot.TextBlock_quality:SetColorAndOpacity(FSlateColor(FLinearColor(0, 9, 0, 1)))
                end)
            end
        end)
    end
    local o_TRBI = IngamePhoneStateUI.__inner_impl.TickRefreshBatteryInfo
    IngamePhoneStateUI.__inner_impl.TickRefreshBatteryInfo = function(self)
        if not self or not self.UIRoot then return end
        if o_TRBI then pcall(o_TRBI, self) end
        pcall(function()
            if self.UIRoot.ProgressBar_Battery then
                self.UIRoot.ProgressBar_Battery:SetFillColorAndOpacity(FLinearColor(0.9, 0, 1, 1))
            end
        end)
    end
    local o_SPT = IngamePhoneStateUI.__inner_impl.SetPingText
    IngamePhoneStateUI.__inner_impl.SetPingText = function(self, ping, bLostNet)
        if not self or not self.UIRoot then return end
        if o_SPT then pcall(o_SPT, self, ping, bLostNet) end
        pcall(function()
            if self.UIRoot.TextBlock_Ping then
                self.UIRoot.TextBlock_Ping:SetColorAndOpacity(FSlateColor(FLinearColor(1, 0, 0.6, 1)))
            end
        end)
    end
end

return AKMOD
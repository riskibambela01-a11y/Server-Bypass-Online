--[[
============================================================
  UNIFIED BYPASS & AKMOD SECURITY LAYER v2.1 (NO-FC + LIVE HOOK REPORT)
  - Menampilkan daftar hook yang terpasang pada log/popup
  - Support 32-bit & 64-bit, Android / iOS / Emulator
  - Resilient untuk WiFi, All Operator, VPN & Custom DNS
  - Dioptimalkan agar tidak FC saat transisi masuk/mulai match
============================================================
]]

-- ============================================================
-- 0) KONFIGURASI EXPIRATION, DETEKSI ARSITEKTUR & PLATFORM
-- ============================================================
local AK_EXPIRE_YEAR     = 2026
local AK_EXPIRE_MONTH    = 12
local AK_EXPIRE_DAY      = 14
local AK_OWNER_CONTACT   = "@riskibambela"
local AK_EXPIRE_INTERVAL = 3.0

local _cachedExpireResult = nil
local _cachedExpireCheckAt = 0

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

-- ============================================================
-- 1) HELPER DASAR, HOOK MONITOR & PENGECEKAN MASA AKTIF
-- ============================================================
local function nop() end
local function retFalse() return false end
local function retZero() return 0 end
local function retEmpty() return {} end
local function retNil() return nil end
local function retTrue() return true end
local function retEmptyString() return "" end

local function noop_nil()       return nil end
local function noop_zero()      return 0 end
local function noop_true()      return true end
local function noop_false()     return false end
local function noop_empty_str() return "" end
local function noop_empty_tbl() return {} end
local function noop_zero_arr()  return { 0, 0, 0, 0, 0 } end

local _HookRegistry = _G._HookRegistry or {}
_G._HookRegistry = _HookRegistry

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
        NETWORK_RESILIENT      = true,
        HEARTBEAT_SEC          = 15.0,
        LAZY_REARM             = true,
        SAFE_MATCH_TRANSITION  = true,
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

local function mark_hooked(name)
    if type(name) == "string" and name ~= "" then
        AKMOD._hooked[name] = true
    end
end

local function AK_GetActiveHooksList()
    local list = {}
    for name, active in pairs(AKMOD._hooked or {}) do
        if active then
            list[#list + 1] = tostring(name)
        end
    end
    table.sort(list)
    return list
end

local function AK_GetHookSummary()
    local hooks = AK_GetActiveHooksList()
    if #hooks == 0 then
        return "Hook aktif (0): belum ada target modul game terdeteksi"
    end
    return string.format("Hook aktif (%d): %s", #hooks, table.concat(hooks, ", "))
end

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
    pcall(function()
        if _G.MWNotify then _G.MWNotify(tostring(msg)) end
    end)
    print(string.format("[AKMOD][%s][%d-bit][POPUP] %s | %s", AK_PLATFORM, AK_ARCH_BITS, tostring(title), tostring(msg)))
end

local function AK_TriggerExpiredAlert()
    AK_Popup(
        "BYPASS  OFF",
        "BYPASS  \nStatus: OFF: " .. AK_FormatExpireDate() .. "\nHubungi Owner: " .. AK_OWNER_CONTACT .. "\n" .. AK_GetHookSummary()
    )
end

local function AK_TriggerActiveAlert(isExpired)
    if isExpired or _G.__AK_EXPIRED then
        AK_TriggerExpiredAlert()
        return
    end
    AK_Popup(
        "B A N  BYPASS",
        "BYPASS VIP  \nStatus: ON\nMasa aktif s/d: " .. AK_FormatExpireDate() .. "\nOwner: " .. AK_OWNER_CONTACT .. "\n" .. AK_GetHookSummary()
    )
end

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
                hooks      = AK_GetActiveHooksList(),
            }
        end
    }
    return _G.AKMOD
end

-- ============================================================
-- 2) KONFIGURASI GLOBAL, REGISTRY & TABEL BLOKIR
-- ============================================================
local UNRESOLVED_STR = {
    [352] = "UNRESOLVED_STR_352", [353] = "UNRESOLVED_STR_353", [354] = "UNRESOLVED_STR_354",
    [355] = "UNRESOLVED_STR_355", [356] = "UNRESOLVED_STR_356", [357] = "UNRESOLVED_STR_357",
    [358] = "UNRESOLVED_STR_358", [359] = "UNRESOLVED_STR_359", [360] = "UNRESOLVED_STR_360",
    [361] = "UNRESOLVED_STR_361", [362] = "UNRESOLVED_STR_362", [363] = "UNRESOLVED_STR_363",
    [364] = "UNRESOLVED_STR_364", [365] = "UNRESOLVED_STR_365", [366] = "UNRESOLVED_STR_366",
    [367] = "UNRESOLVED_STR_367", [368] = "UNRESOLVED_STR_368", [369] = "UNRESOLVED_STR_369",
    [370] = "UNRESOLVED_STR_370", [371] = "UNRESOLVED_STR_371", [372] = "UNRESOLVED_STR_372",
    [373] = "UNRESOLVED_STR_373", [374] = "UNRESOLVED_STR_374", [375] = "UNRESOLVED_STR_375",
    [376] = "UNRESOLVED_STR_376", [377] = "UNRESOLVED_STR_377",
}

_G.BypassPermissions = {
    SecurityBypass = true, AntiCheatBypass = true, ReportBypass = true, BanBypass = true,
    TelemetryBypass = true, NetworkBypass = true, MD5Bypass = true, SignatureBypass = true,
    DNSBypass = true, DeviceBypass = true, IPBypass = true, MACBypass = true,
    IMEIBypass = true, AndroidIDBypass = true, AllFeaturesEnabled = true, NoReports = true,
    NoBan = true, NoDetection = true, NoTelemetry = true, NoCrashReport = true,
    NoAnalytics = true, NoMonitor = true, NoTrack = true, NoScan = true,
    NoVerify = true, NoCheck = true, NoValidate = true
}

_G.AntiCheatBlock = {
    BlockAllAntiCheat = true, BlockTSS = true, BlockGokuba = true, BlockSwiftHawk = true,
    BlockCoronaLab = true, BlockHawkEye = true, BlockHiggsBoson = true, BlockClientBan = true,
    BlockRealTimeBan = true, BlockReportSystem = true, BlockTLog = true, BlockMD5Check = true,
    BlockSignatureVerify = true, BlockDeviceFingerprint = true, BlockDNSMonitor = true,
    BlockTelemetry = true, BlockAnalytics = true, BlockCrashReport = true, BlockMemoryScan = true,
    BlockSpeedCheck = true, BlockWallCheck = true, BlockShootVerify = true,
    BlockModifierException = true, BlockSimulateLocation = true, BlockPlayerSecurity = true,
    BlockCircleFlow = true, BlockMrpcsFlow = true, BlockKillFlow = true, BlockBehaviorScore = true,
    BlockAFKReport = true, BlockAvatarException = true, BlockFileCheck = true, BlockPakVerify = true,
    BlockIntegrityCheck = true, BlockRacingAntiCheat = true, BlockClientEntry = true,
    BlockNetworkException = true, BlockUnrealNet = true, BlockReplay = true,
    BlockScreenshot = true, BlockDebugLog = true
}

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
-- 3) SAFE HELPERS & HOOK WRAPPER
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
    log_debug("safe_call failed:", res)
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
    if type(_G[name]) == "table" or type(_G[name]) == "userdata" then
        return _G[name]
    end
    if allow_require == true then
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
    if (type(tbl) ~= "table" and type(tbl) ~= "userdata") or type(key) == "nil" then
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
    local lc = _G.FLinearColor or (type(import) == "function" and safe_call(import, "LinearColor"))
    if type(lc) == "function" then
        local ok, col = pcall(lc, r, g, b, a)
        if ok and col then
            return col
        end
    end
    return { R = r, G = g, B = b, A = a }
end

local function make_vec2(x, y)
    local vc = _G.FVector2D or (type(import) == "function" and safe_call(import, "Vector2D"))
    if type(vc) == "function" then
        local ok, vec = pcall(vc, x, y)
        if ok and vec then
            return vec
        end
    end
    return { X = x, Y = y }
end

local function make_slate_color(col)
    local sc = _G.FSlateColor or (type(import) == "function" and safe_call(import, "SlateColor"))
    if type(sc) == "function" then
        local ok, res = pcall(sc, col)
        if ok and res then
            return res
        end
    end
    return col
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
        mark_hooked(key)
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
-- 4) NETWORK BLOCK HOOK (MWNetBlock + CROW + RPC + IP)
-- ============================================================
_G.MWNetBlock = _G.MWNetBlock or {}
do
    local B = _G.MWNetBlock
    B.BLOCK = {
        player_cheat_state_notify         = "always",
        notify_credit_punish_type_is_open = "always",
        sync_player_ban                   = "always",
        ban_info_notify                   = "ban_flag",
        kickout                           = "ban_reason",
        cheat_warn_notify                 = "always",
        voice_ban_notify                  = "always",
        team_change_type_mil_ban_notify   = "always",
        notify_credit_info_v2             = "always",
        notify_kick_out_game              = "always",
        kickout_simulator_user_notify     = "always",
        get_emulators_cfg_res             = "always",
    }
    B.BLOCK_SEND = {
        report_simulator_check                   = true,
        get_emulators_cfg_req                    = true,
        cheat_warn_reply                         = true,
        report_general_illegal_click_req         = true,
        get_ban_id_req                           = true,
        accept_credit_pact                       = true,
        credit_punish_return_lobby_user_reaction = true,
        begin_hawkeye_inspect_req                = true,
        hawkeye_report_broadcast                 = true,
        leave_hawkeye_watch                      = true,
        ReportHawkeyeBanFlow                     = true,
        get_patrol_broadcast_setting_req         = true,
        query_patroller_privilege_level_req      = true,
        query_patroller_stat_info_req            = true,
        set_patrol_broadcast_setting_req         = true,
        kickout_simulator_user_req               = true,
    }

    function B.installNetHook()
        pcall(function()
            local NM = package.loaded and package.loaded["client.network.comm.NetManager"]
            if not NM and type(_G.NetManager) == "table" then
                NM = _G.NetManager
            end
            if not NM then return end
            if NM._MWBlockHooked then
                mark_hooked("MWNetBlock")
                return
            end
            local orig = NM.OnRecvPkg
            if type(orig) ~= "function" then return end
            local BLOCK = B.BLOCK
            NM.OnRecvPkg = function(a1, a2, ...)
                local has_self = (type(a1) == "table" or type(a1) == "userdata") and (a1 == NM or rawget(a1, "FindMsgInfo") ~= nil)
                local id = has_self and a2 or a1
                local mode
                pcall(function()
                    local find_fn = NM.FindMsgInfo or (has_self and a1.FindMsgInfo)
                    local info = find_fn and find_fn(id)
                    local name = info and (info.res or info.handler)
                    if name then mode = BLOCK[name] end
                end)
                if mode then
                    local drop = false
                    if mode == "always" then
                        drop = true
                    elseif mode == "ban_flag" then
                        local flag = has_self and select(1, ...) or a2
                        drop = (flag == true)
                    elseif mode == "ban_reason" then
                        local reason = has_self and a2 or a1
                        if type(reason) == "string" then
                            local rl = string.lower(reason)
                            drop = (rl:find("ban", 1, true) or rl:find("cheat", 1, true)) and true or false
                        end
                    end
                    if drop then return end
                end
                return orig(a1, a2, ...)
            end
            pcall(function()
                local origSend = NM.SendPkg
                if type(origSend) == "function" and not NM._MWSendHooked then
                    local BLOCK_SEND = B.BLOCK_SEND
                    NM.SendPkg = function(a1, a2, ...)
                        local has_self = (type(a1) == "table" or type(a1) == "userdata") and (a1 == NM or rawget(a1, "FindMsgInfo") ~= nil)
                        local sid = has_self and a2 or a1
                        local drop = false
                        pcall(function()
                            local find_fn = NM.FindMsgInfo or (has_self and a1.FindMsgInfo)
                            local info = find_fn and find_fn(sid)
                            local rq = info and info.req
                            if rq and BLOCK_SEND[rq] then drop = true end
                        end)
                        if drop then return end
                        return origSend(a1, a2, ...)
                    end
                    NM._MWSendHooked = true
                end
            end)
            NM._MWBlockHooked = true
            mark_hooked("MWNetBlock")
        end)
    end
end

local function CrowPacketBlock()
    pcall(function()
        local NU = _G.NetUtil
        if not (NU and type(NU.SendPkg) == "function") then return end
        if NU._MWCrowHooked then
            mark_hooked("CrowPacketBlock")
            return
        end
        local orig = NU.SendPkg
        local blocked = {
            on_crow_update_ntf = 1, on_crow_update_ntf2 = 1, on_crow_update_ntf3 = 1,
            on_crow_update_ntf4 = 1, on_crow_update_ntf5 = 1, hisar = 1
        }
        NU.SendPkg = function(a1, a2, ...)
            local has_self = (type(a1) == "table" or type(a1) == "userdata")
            local msgName = has_self and a2 or a1
            if blocked[msgName] then return end
            return orig(a1, a2, ...)
        end
        NU._MWCrowHooked = true
        mark_hooked("CrowPacketBlock")
    end)
end

local function NetworkBypass()
    pcall(function()
        local blockedIPs = {
            "43.128.0.0/16", "43.129.0.0/16", "43.130.0.0/16", "43.131.0.0/16",
            "43.132.0.0/16", "43.133.0.0/16", "43.134.0.0/16", "43.135.0.0/16",
            "43.136.0.0/16", "43.137.0.0/16", "43.138.0.0/16", "43.139.0.0/16",
            "43.140.0.0/16", "43.141.0.0/16", "43.142.0.0/16", "43.143.0.0/16",
            "43.144.0.0/16", "43.145.0.0/16", "43.146.0.0/16", "43.147.0.0/16",
            "43.148.0.0/16", "43.149.0.0/16", "43.150.0.0/16", "43.151.0.0/16",
            "43.152.0.0/16", "43.153.0.0/16", "43.154.0.0/16", "43.155.0.0/16",
            "43.156.0.0/16", "43.157.0.0/16", "43.158.0.0/16", "43.159.0.0/16",
            "43.160.0.0/16", "43.161.0.0/16", "43.162.0.0/16", "43.163.0.0/16",
            "43.164.0.0/16", "43.165.0.0/16", "43.166.0.0/16", "43.167.0.0/16",
            "43.168.0.0/16", "43.169.0.0/16", "43.170.0.0/16", "43.171.0.0/16",
            "43.172.0.0/16", "43.173.0.0/16", "43.174.0.0/16", "43.175.0.0/16",
            "43.176.0.0/16", "43.177.0.0/16", "43.178.0.0/16", "43.179.0.0/16",
            "43.180.0.0/16", "43.181.0.0/16", "43.182.0.0/16", "43.183.0.0/16",
            "43.184.0.0/16", "43.185.0.0/16", "43.186.0.0/16", "43.187.0.0/16",
            "43.188.0.0/16", "43.189.0.0/16", "43.190.0.0/16", "43.191.0.0/16",
            "43.192.0.0/16", "43.193.0.0/16", "43.194.0.0/16", "43.195.0.0/16",
            "43.196.0.0/16", "43.197.0.0/16", "43.198.0.0/16", "43.199.0.0/16",
            "43.200.0.0/16", "43.201.0.0/16", "43.202.0.0/16", "43.203.0.0/16",
            "43.204.0.0/16", "43.205.0.0/16", "43.206.0.0/16", "43.207.0.0/16",
            "43.208.0.0/16", "43.209.0.0/16", "43.210.0.0/16", "43.211.0.0/16",
            "43.212.0.0/16", "43.213.0.0/16", "43.214.0.0/16", "43.215.0.0/16",
            "43.216.0.0/16", "43.217.0.0/16", "43.218.0.0/16", "43.219.0.0/16",
            "43.220.0.0/16", "43.221.0.0/16", "43.222.0.0/16", "43.223.0.0/16",
            "43.224.0.0/16", "43.225.0.0/16", "43.226.0.0/16", "43.227.0.0/16",
            "43.228.0.0/16", "43.229.0.0/16", "43.230.0.0/16", "43.231.0.0/16",
            "43.232.0.0/16", "43.233.0.0/16", "43.234.0.0/16", "43.235.0.0/16",
            "43.236.0.0/16", "43.237.0.0/16", "43.238.0.0/16", "43.239.0.0/16",
            "43.240.0.0/16", "43.241.0.0/16", "43.242.0.0/16", "43.243.0.0/16",
            "43.244.0.0/16", "43.245.0.0/16", "43.246.0.0/16", "43.247.0.0/16",
            "43.248.0.0/16", "43.249.0.0/16", "43.250.0.0/16", "43.251.0.0/16",
            "43.252.0.0/16", "43.253.0.0/16", "43.254.0.0/16", "43.255.0.0/16",
        }
        if Network and type(Network.BlockIP) == "function" then
            for _, ip in ipairs(blockedIPs) do
                pcall(Network.BlockIP, ip)
            end
            if _G.BlockedIPs then
                for _, ip in ipairs(_G.BlockedIPs) do
                    pcall(Network.BlockIP, ip)
                end
            end
            mark_hooked("NetworkBypass")
        end
    end)
end

-- ============================================================
-- 5) BYPASS BAWAAN (AMAN UNTUK TRANSISI MATCH / NO-FC)
-- ============================================================
local function ClientEntryBypass()
    pcall(function()
        local applied = false
        if Client then
            safe_set_field(Client, "SetTssNetworkStatus", nop)
            safe_set_field(Client, "GEMReportEnterLobbyEvent", nop)
            safe_set_field(Client, "TPerforPlatDisconnectReport", nop)
            safe_set_field(Client, "IsConnected", retTrue)
            safe_set_field(Client, "GetUnrealNetworkStatus", retEmptyString)
            safe_set_field(Client, "MD5LuaString", function() return "BYPASSED_MD5" end)
            safe_set_field(Client, "GetDSVersion", function() return "999.999.999" end)
            safe_set_field(Client, "IsInReplayState", retFalse)
            applied = true
        end

        if NetManager and type(NetManager) == "table" then
            safe_set_field(NetManager, "isLogMsgAfterLogin", false)
            if type(NetManager.logMsgMap) == "table" then
                safe_set_field(NetManager, "logMsgMap", {})
            end
            applied = true
        end

        if EventSystem and not safe_get_field(EventSystem, "_AKHooked") then
            local oldPost = safe_get_field(EventSystem, "postEvent")
            if type(oldPost) == "function" then
                safe_set_field(EventSystem, "postEvent", function(a1, a2, ...)
                    local has_self = (type(a1) == "table" or type(a1) == "userdata")
                    local eventID = has_self and select(1, ...) or a2
                    if type(eventID) == "string" then
                        local blocked = {"SECURITY", "CHEAT", "BAN", "REPORT", "FLAG", "VIOLATION", "DETECT", "VERIFY", "ANTI", "AC_", "SUSPICIOUS", "ABNORMAL", "MONITOR", "TRACK", "TELEMETRY", "ANALYTICS", "CRASH", "DUMP"}
                        for _, be in ipairs(blocked) do
                            if eventID:find(be, 1, true) then return end
                        end
                    end
                    return safe_net_call(oldPost, a1, a2, ...)
                end)
                safe_set_field(EventSystem, "_AKHooked", true)
                mark_hooked("EventSystem.postEvent")
                applied = true
            end
        end

        local logFuncs = {"log_warning", "log_error", "log_shipping_client", "log_format", "log_tree"}
        for _, funcName in ipairs(logFuncs) do
            if type(_G[funcName]) == "function" and not _HookRegistry[_G[funcName]] then
                local origLog = _G[funcName]
                local wrappedLog = function(...)
                    for i = 1, select("#", ...) do
                        local arg = select(i, ...)
                        if type(arg) == "string" then
                            local l = arg:lower()
                            if l:find("cheat", 1, true) or l:find("security", 1, true) or l:find("ban", 1, true) or
                               l:find("detect", 1, true) or l:find("verify", 1, true) or l:find("integrity", 1, true) or
                               l:find("report", 1, true) or l:find("violation", 1, true) or l:find("hack", 1, true) or
                               l:find("anti", 1, true) or l:find("ac_", 1, true) or l:find("suspicious", 1, true) or
                               l:find("abnormal", 1, true) or l:find("monitor", 1, true) or l:find("track", 1, true) then
                                return
                            end
                        end
                    end
                    return pcall(origLog, ...)
                end
                _HookRegistry[origLog] = wrappedLog
                _G[funcName] = wrappedLog
                applied = true
            end
        end

        if LogUtil then
            safe_set_field(LogUtil, "SetForceLog", nop)
            safe_set_field(LogUtil, "SetLogTreeEnable", nop)
            safe_set_field(LogUtil, "SetWriteLog", nop)
            applied = true
        end

        if sandbox then
            safe_set_field(sandbox, "LogError", nop)
            safe_set_field(sandbox, "LogWarning", nop)
            applied = true
        end
        if applied then mark_hooked("ClientEntryBypass") end
    end)
end

local function HawkEyeBypass()
    pcall(function()
        local applied = false
        if ClientHawkEyePatrolSubsystem then
            safe_set_field(ClientHawkEyePatrolSubsystem, "_OnHawkSync", nop)
            safe_set_field(ClientHawkEyePatrolSubsystem, "_OnHawkReportSuccess", nop)
            safe_set_field(ClientHawkEyePatrolSubsystem, "_OnRecvInspectorBroadcastCount", nop)
            safe_set_field(ClientHawkEyePatrolSubsystem, "ReportCheat", nop)
            safe_set_field(ClientHawkEyePatrolSubsystem, "RequestImprison", nop)
            safe_set_field(ClientHawkEyePatrolSubsystem, "SendReportTLog", nop)
            safe_set_field(ClientHawkEyePatrolSubsystem, "IsDuringHawkEyePatrol", retFalse)
            safe_set_field(ClientHawkEyePatrolSubsystem, "_CollectBeWatchedPlayerInfo", nop)
            safe_set_field(ClientHawkEyePatrolSubsystem, "HasReported", retTrue)
            safe_set_field(ClientHawkEyePatrolSubsystem, "GetBeWatchedPlayerInfo", retNil)
            safe_set_field(ClientHawkEyePatrolSubsystem, "_OnPlayerKilledOtherPlayer", nop)
            safe_set_field(ClientHawkEyePatrolSubsystem, "_StartFrameUIRefreshTimer", nop)
            safe_set_field(ClientHawkEyePatrolSubsystem, "ExitWatching", nop)
            safe_set_field(ClientHawkEyePatrolSubsystem, "WantMatchNextPatrol", nop)
            safe_set_field(ClientHawkEyePatrolSubsystem, "_InitHawkEyePatrolSubsystem", function(self)
                if type(self) == "table" then
                    self._bHasInitialized = true
                    self._bHasReported = true
                end
            end)
            safe_set_field(ClientHawkEyePatrolSubsystem, "_StartHideUITimer", nop)
            safe_set_field(ClientHawkEyePatrolSubsystem, "_StartShowDistanceUITimer", nop)
            safe_set_field(ClientHawkEyePatrolSubsystem, "_StartCloseBattleEndedTipsTimer", nop)
            safe_set_field(ClientHawkEyePatrolSubsystem, "_StartBattleTimeUsageTimer", nop)
            safe_set_field(ClientHawkEyePatrolSubsystem, "_StartQuitVoiceRoomTimer", nop)
            safe_set_field(ClientHawkEyePatrolSubsystem, "_StartExitGameTimer", nop)
            safe_set_field(ClientHawkEyePatrolSubsystem, "_CloseExitGameTimer", nop)
            safe_set_field(ClientHawkEyePatrolSubsystem, "_CreateOvertimerTimerForNextPatrol", nop)
            safe_set_field(ClientHawkEyePatrolSubsystem, "ClearNextPatrolOvertimeTimer", nop)
            safe_set_field(ClientHawkEyePatrolSubsystem, "ReturnLobbyAndOpenH5", nop)
            safe_set_field(ClientHawkEyePatrolSubsystem, "ForceNeverCloseBattleEndedTips", nop)
            safe_set_field(ClientHawkEyePatrolSubsystem, "CheckShowReportedTips", retFalse)
            safe_set_field(ClientHawkEyePatrolSubsystem, "TryShowReportedTips", nop)
            safe_set_field(ClientHawkEyePatrolSubsystem, "ShowWatchEndedTips", nop)
            safe_set_field(ClientHawkEyePatrolSubsystem, "HasShownWatchEndedTips", retTrue)
            safe_set_field(ClientHawkEyePatrolSubsystem, "OnShowWatchEndedTips", nop)
            safe_set_field(ClientHawkEyePatrolSubsystem, "OnClickLowerLeftExitWatching", nop)
            safe_set_field(ClientHawkEyePatrolSubsystem, "OnClickBottomRightOpenReportWindow", nop)
            safe_set_field(ClientHawkEyePatrolSubsystem, "_MarkHasReported", nop)
            safe_set_field(ClientHawkEyePatrolSubsystem, "GetForbidNextPatrolRemainingTimeInSeconds", retZero)
            safe_set_field(ClientHawkEyePatrolSubsystem, "GetUsedDailyTimeInSeconds", retZero)
            safe_set_field(ClientHawkEyePatrolSubsystem, "GetInspectorBroadcastCount", function() return -1 end)
            safe_set_field(ClientHawkEyePatrolSubsystem, "GetMaxInspectorBroadcastCount", retZero)
            safe_set_field(ClientHawkEyePatrolSubsystem, "CanInspectorBroadcast", retFalse)
            safe_set_field(ClientHawkEyePatrolSubsystem, "IsCharacterLocationShouldDraw", retFalse)
            safe_set_field(ClientHawkEyePatrolSubsystem, "InitHawkEyePatrolSubsystem", nop)
            safe_set_field(ClientHawkEyePatrolSubsystem, "_PostConstruct", function(self)
                if type(self) == "table" then
                    self._bHasInitialized = true
                    self._bHasReported = true
                    self.nInspectorBroadcastCount = -1
                end
            end)
            safe_set_field(ClientHawkEyePatrolSubsystem, "OnRelease", nop)
            safe_set_field(ClientHawkEyePatrolSubsystem, "_bHasInitialized", true)
            safe_set_field(ClientHawkEyePatrolSubsystem, "_bHasReported", true)
            safe_set_field(ClientHawkEyePatrolSubsystem, "_bHasShownWatchEndedTips", true)
            safe_set_field(ClientHawkEyePatrolSubsystem, "bShowBeReportedTips", true)
            safe_set_field(ClientHawkEyePatrolSubsystem, "nInspectorBroadcastCount", -1)
            applied = true
        end
        if DSHawkEyePatrolSubsystem then
            safe_set_field(DSHawkEyePatrolSubsystem, "ReportCheat", nop)
            safe_set_field(DSHawkEyePatrolSubsystem, "RequestImprison", nop)
            applied = true
        end
        if applied then mark_hooked("HawkEyeBypass") end
    end)
end

local function BanLogicBypass()
    pcall(function()
        local applied = false
        if ClientBanLogic then
            safe_set_field(ClientBanLogic, "ReqBanInfo", nop)
            safe_set_field(ClientBanLogic, "OnVoiceSwitchNotify", nop)
            safe_set_field(ClientBanLogic, "OnVoiceBanNotify", nop)
            safe_set_field(ClientBanLogic, "OnRealTimeVoiceBanNotify", nop)
            safe_set_field(ClientBanLogic, "OnVoiceBanSuccess", nop)
            safe_set_field(ClientBanLogic, "TryOpenVoice", function()
                if EventSystem and type(EventSystem.postEvent) == "function" then
                    pcall(EventSystem.postEvent, EVENTTYPE_INGAME_BAN, EVENTID_INGAME_BAN_FORBID_VOICE, false)
                end
            end)
            safe_set_field(ClientBanLogic, "IsVoiceReportEnable", retFalse)
            safe_set_field(ClientBanLogic, "OnSyncMicSuspicious", nop)
            safe_set_field(ClientBanLogic, "OnSyncMicPreFilter", nop)
            safe_set_field(ClientBanLogic, "OnSyncBanInfo", nop)
            safe_set_field(ClientBanLogic, "OnNotifyWarningTips", nop)
            safe_set_field(ClientBanLogic, "VoiceBanEndTime", 0)
            safe_set_field(ClientBanLogic, "bEnableVoiceReport", false)
            safe_set_field(ClientBanLogic, "SuspiciousFlag", 0)
            safe_set_field(ClientBanLogic, "Reason", "")
            safe_set_field(ClientBanLogic, "IsTranslated", false)
            applied = true
        end
        if RealTimeBan then
            safe_set_field(RealTimeBan, "OnPlayerWithRealTimeBan", nop)
            safe_set_field(RealTimeBan, "OnSyncPlayerInfo", nop)
            safe_set_field(RealTimeBan, "HandleEnterGameModeFightingState", nop)
            safe_set_field(RealTimeBan, "ShowAlias", nop)
            safe_set_field(RealTimeBan, "SetOnRankInspectorUID", nop)
            safe_set_field(RealTimeBan, "IsUIDOnRankInspector", retFalse)
            safe_set_field(RealTimeBan, "GetUIDInspectorRank", function() return -1 end)
            safe_set_field(RealTimeBan, "SetInspectorBroadcastCountUID", nop)
            safe_set_field(RealTimeBan, "GetUIDInspectorBroadcastCount", function() return -1 end)
            safe_set_field(RealTimeBan, "GetTipsIDOffset", retZero)
            safe_set_field(RealTimeBan, "GetTipsIDOffsetWithUID", retZero)
            safe_set_field(RealTimeBan, "GetTipsIDOffsetInspector", retZero)
            safe_set_field(RealTimeBan, "GMShowAlias", nop)
            safe_set_field(RealTimeBan, "tOnRankInspectorUIDSet", {})
            safe_set_field(RealTimeBan, "tInspectorRankUIDSet", {})
            safe_set_field(RealTimeBan, "tInspectorBroadcastCountUIDSet", {})
            safe_set_field(RealTimeBan, "MaxAliasLevel", -1)
            safe_set_field(RealTimeBan, "CurrentAlias", nil)
            safe_set_field(RealTimeBan, "CurrentName", nil)
            safe_set_field(RealTimeBan, "is_onrank_inspector", false)
            safe_set_field(RealTimeBan, "inspector_rank", -1)
            safe_set_field(RealTimeBan, "bHasOldAlias", false)
            safe_set_field(RealTimeBan, "ShowTipsAliasConfig", {})
            safe_set_field(RealTimeBan, "DelayTime", {})
            safe_set_field(RealTimeBan, "OldShowTipsAlias", 0)
            applied = true
        end
        if BanSystem then
            safe_set_field(BanSystem, "CheckBan", retFalse)
            safe_set_field(BanSystem, "IsBanned", retFalse)
            safe_set_field(BanSystem, "GetBanReason", retEmptyString)
            safe_set_field(BanSystem, "GetBanTime", retZero)
            applied = true
        end
        if applied then mark_hooked("BanLogicBypass") end
    end)
end

local function ReportSystemBypass()
    pcall(function()
        local applied = false
        if ClientReportPlayerSubsystem then
            safe_set_field(ClientReportPlayerSubsystem, "_OnPlayerKilledOtherPlayer", nop)
            safe_set_field(ClientReportPlayerSubsystem, "_RecordFatalDamager", nop)
            safe_set_field(ClientReportPlayerSubsystem, "_RecordMurdererFromDeathReplayData", nop)
            safe_set_field(ClientReportPlayerSubsystem, "_OnSyncFatalDamage", nop)
            safe_set_field(ClientReportPlayerSubsystem, "_SyncBattleResult", nop)
            safe_set_field(ClientReportPlayerSubsystem, "_OnBattleResult", nop)
            safe_set_field(ClientReportPlayerSubsystem, "_OnShowQuickReportMutualExclusiveUI", nop)
            safe_set_field(ClientReportPlayerSubsystem, "_OnHideQuickReportMutualExclusiveUI", nop)
            safe_set_field(ClientReportPlayerSubsystem, "_StartCheckGameModeTypeTimer", nop)
            safe_set_field(ClientReportPlayerSubsystem, "_CheckGameModeType", nop)
            safe_set_field(ClientReportPlayerSubsystem, "_StartCheckCurrentNotInTeamHistoricalTeammateTimer", nop)
            safe_set_field(ClientReportPlayerSubsystem, "_CheckCurrentNotInTeamHistoricalTeammate", nop)
            safe_set_field(ClientReportPlayerSubsystem, "_RecordTeammatePlayerInfo", nop)
            safe_set_field(ClientReportPlayerSubsystem, "_IsHealthStatusKilled", retFalse)
            safe_set_field(ClientReportPlayerSubsystem, "GetFatalDamagerMap", retEmpty)
            safe_set_field(ClientReportPlayerSubsystem, "GetFatalDamagerMapSize", retZero)
            safe_set_field(ClientReportPlayerSubsystem, "GetName2InfoMap", retEmpty)
            safe_set_field(ClientReportPlayerSubsystem, "GetCachedTeammateName2InfoMap", retEmpty)
            safe_set_field(ClientReportPlayerSubsystem, "GetTeammateName2InfoMapDuringBattle", retEmpty)
            safe_set_field(ClientReportPlayerSubsystem, "GetCurrentNotInTeamHistoricalTeammateMap", retEmpty)
            safe_set_field(ClientReportPlayerSubsystem, "GetInTeamIndexFromHistoricalTeammateInfo", function() return -1 end)
            safe_set_field(ClientReportPlayerSubsystem, "IsGameModeTypeTeamDeathMatch", retFalse)
            safe_set_field(ClientReportPlayerSubsystem, "GetGameModeType", function() return -1 end)
            safe_set_field(ClientReportPlayerSubsystem, "GetMainModeID", function() return -1 end)
            safe_set_field(ClientReportPlayerSubsystem, "GetSubModeID", function() return -1 end)
            safe_set_field(ClientReportPlayerSubsystem, "EnableRecordFatalDamage", nop)
            safe_set_field(ClientReportPlayerSubsystem, "_tKnockDownerMap", {})
            safe_set_field(ClientReportPlayerSubsystem, "_tMurdererMap", {})
            safe_set_field(ClientReportPlayerSubsystem, "_ds2history", {})
            safe_set_field(ClientReportPlayerSubsystem, "_tMapCurrentNotInTeamHistoricalTeammate", {})
            safe_set_field(ClientReportPlayerSubsystem, "_tTeammateName2InfoMap", {})
            safe_set_field(ClientReportPlayerSubsystem, "_bEnableRecordFatalDamage", false)
            safe_set_field(ClientReportPlayerSubsystem, "_bIsGameModeTypeTeamDeathMatch", false)
            safe_set_field(ClientReportPlayerSubsystem, "_nGameModeType", -1)
            safe_set_field(ClientReportPlayerSubsystem, "_nMainModeID", -1)
            safe_set_field(ClientReportPlayerSubsystem, "_nSubModeID", -1)
            applied = true
        end
        if DSReportPlayerSubsystem then
            safe_set_field(DSReportPlayerSubsystem, "_OnNearDeathOrRescued", nop)
            safe_set_field(DSReportPlayerSubsystem, "_OnPlayerSettlementStart", nop)
            safe_set_field(DSReportPlayerSubsystem, "_OnTeammateDamage", nop)
            safe_set_field(DSReportPlayerSubsystem, "_OnCharacterDied", nop)
            safe_set_field(DSReportPlayerSubsystem, "_OnPlayerReconnect", nop)
            safe_set_field(DSReportPlayerSubsystem, "_RecordFatalDamager", nop)
            safe_set_field(DSReportPlayerSubsystem, "_RecordTeammateMurderer", nop)
            safe_set_field(DSReportPlayerSubsystem, "_AddMLKillerUIDToBattleResult", nop)
            safe_set_field(DSReportPlayerSubsystem, "_AddFatalDamagerMapToBattleResult", nop)
            safe_set_field(DSReportPlayerSubsystem, "_AddKnockDownerToBattleResult", nop)
            safe_set_field(DSReportPlayerSubsystem, "_AddKillerToBattleResult", nop)
            safe_set_field(DSReportPlayerSubsystem, "_AddTeammateMurderToBattleResult", nop)
            safe_set_field(DSReportPlayerSubsystem, "_SaveHistoricalTeammateInfo", nop)
            safe_set_field(DSReportPlayerSubsystem, "_SyncFatalDamagerMap", nop)
            safe_set_field(DSReportPlayerSubsystem, "_AddGameModeTypeToBattleResult", nop)
            safe_set_field(DSReportPlayerSubsystem, "_UpdateMLAIUID", nop)
            safe_set_field(DSReportPlayerSubsystem, "_AddEnemyMapToBattleResult", nop)
            safe_set_field(DSReportPlayerSubsystem, "_OnNoNetStartUpDoor", nop)
            safe_set_field(DSReportPlayerSubsystem, "_AssignTeammateInTeamIndex", nop)
            safe_set_field(DSReportPlayerSubsystem, "_FindCacheByUID", function(self, nUID, bAddIfNotExists)
                if bAddIfNotExists then return {} end
                return nil
            end)
            safe_set_field(DSReportPlayerSubsystem, "_GetFatalDamagerMap", retEmpty)
            safe_set_field(DSReportPlayerSubsystem, "_IsBattleResultTableValid", retFalse)
            safe_set_field(DSReportPlayerSubsystem, "_IsHealthStatusKilled", retFalse)
            safe_set_field(DSReportPlayerSubsystem, "_tUID2InfoMap", {})
            safe_set_field(DSReportPlayerSubsystem, "nNoStartUpDoorNum", 0)
            applied = true
        end
        if ui_complaint then
            safe_set_field(ui_complaint, "SubmitReportData", function(self) if self and self.CloseWindow then pcall(self.CloseWindow, self, false) end end)
            safe_set_field(ui_complaint, "_OnClickReport", nop)
            safe_set_field(ui_complaint, "_AddCommonTypesOfPlayerForReport", nop)
            safe_set_field(ui_complaint, "AddPlayerForReport", nop)
            safe_set_field(ui_complaint, "GetSelectedReasonAsArray", retEmpty)
            safe_set_field(ui_complaint, "GetSelectedSubReasonAsArray", retEmpty)
            safe_set_field(ui_complaint, "BlockPlayerChat", nop)
            safe_set_field(ui_complaint, "IsBlockChatCheck", retFalse)
            safe_set_field(ui_complaint, "CheckBoxBlack", nop)
            safe_set_field(ui_complaint, "UpdateMatchBlackList", nop)
            safe_set_field(ui_complaint, "_SelectedReasonSet", {})
            safe_set_field(ui_complaint, "_SelectedSubReasonSet", {})
            safe_set_field(ui_complaint, "_SelectedCheatSubReasonSet", {})
            safe_set_field(ui_complaint, "_tPlayerName2InfoMap", {})
            safe_set_field(ui_complaint, "_tPlayerNamesArray", {})
            applied = true
        end
        if LogicComplaint then
            safe_set_field(LogicComplaint, "Submit", nop)
            applied = true
        end
        if applied then mark_hooked("ReportSystemBypass") end
    end)
end

local function TLogBypass()
    pcall(function()
        local applied = false
        if tlog_report_utils then
            safe_set_field(tlog_report_utils, "ReportTLogEvent", nop)
            safe_set_field(tlog_report_utils, "IsCanReportLobbyEvent", retFalse)
            safe_set_field(tlog_report_utils, "IsBusinessReport", retFalse)
            safe_set_field(tlog_report_utils, "SetMarketStayUpdateEnable", nop)
            safe_set_field(tlog_report_utils, "GetMarketStayUpdateEnable", retFalse)
            safe_set_field(tlog_report_utils, "SetBusinessReportEnable", nop)
            safe_set_field(tlog_report_utils, "SendTLogReportImmediate", nop)
            safe_set_field(tlog_report_utils, "SetTlogBeginType", nop)
            safe_set_field(tlog_report_utils, "SetTlogEndType", nop)
            _G.SendTLogReportImmediate = nop
            _extraTlogReportEnableCfg = {}
            _isCanReportMarketStay = false
            _BusinessReportEnable = false
            _isInitConfig = true
            start_timestamp_map = {}
            applied = true
        end
        if ToolReportUtil then
            safe_set_field(ToolReportUtil, "GetReportSwitch", retFalse)
            safe_set_field(ToolReportUtil, "GetPackageInfo", retNil)
            safe_set_field(ToolReportUtil, "ReParseError", function(err) return err or "" end)
            safe_set_field(ToolReportUtil, "IsReleaseVersion", retTrue)
            safe_set_field(ToolReportUtil, "IsWhite", retFalse)
            safe_set_field(ToolReportUtil, "IsXPcallOpenInBattle", retFalse)
            safe_set_field(ToolReportUtil, "IsClientToolOpen", retFalse)
            applied = true
        end
        if DSSecurityTLogSubsystem then
            safe_set_field(DSSecurityTLogSubsystem, "_OnReportServerJumpFlow", nop)
            safe_set_field(DSSecurityTLogSubsystem, "_OnDevAlert", nop)
            applied = true
        end
        if _G.TLog then
            safe_set_field(_G.TLog, "Info", nop)
            safe_set_field(_G.TLog, "Warning", nop)
            safe_set_field(_G.TLog, "Error", nop)
            safe_set_field(_G.TLog, "Debug", nop)
            safe_set_field(_G.TLog, "Report", nop)
            safe_set_field(_G.TLog, "Send", nop)
            safe_set_field(_G.TLog, "Flush", nop)
            applied = true
        end
        if applied then mark_hooked("TLogBypass") end
    end)
end

local function DNSDeviceBypass()
    pcall(function()
        local applied = false
        local DeviceID = type(import) == "function" and safe_call(import, "DeviceID") or nil
        if DeviceID then
            safe_set_field(DeviceID, "GetDeviceID", function() return "BYPASSED_DEVICE" end)
            safe_set_field(DeviceID, "GetAndroidID", function() return "BYPASSED_ANDROID_ID" end)
            safe_set_field(DeviceID, "GetIMEI", function() return "BYPASSED_IMEI" end)
            safe_set_field(DeviceID, "GetMACAddress", function() return "BYPASSED_MAC" end)
            safe_set_field(DeviceID, "GetUniqueDeviceID", function() return "BYPASSED_UNIQUE" end)
            safe_set_field(DeviceID, "GetDeviceName", function() return "BYPASSED_DEVICE_NAME" end)
            safe_set_field(DeviceID, "GetDeviceModel", function() return "BYPASSED_MODEL" end)
            safe_set_field(DeviceID, "GetDeviceBrand", function() return "BYPASSED_BRAND" end)
            safe_set_field(DeviceID, "GetDeviceManufacturer", function() return "BYPASSED_MANUFACTURER" end)
            safe_set_field(DeviceID, "GetDeviceBoard", function() return "BYPASSED_BOARD" end)
            safe_set_field(DeviceID, "GetDeviceBootloader", function() return "BYPASSED_BOOTLOADER" end)
            safe_set_field(DeviceID, "GetDeviceHardware", function() return "BYPASSED_HARDWARE" end)
            safe_set_field(DeviceID, "GetDeviceHost", function() return "BYPASSED_HOST" end)
            safe_set_field(DeviceID, "GetDeviceFingerprint", function() return "BYPASSED_FINGERPRINT" end)
            safe_set_field(DeviceID, "GetDeviceSerial", function() return "BYPASSED_SERIAL" end)
            applied = true
        end
        local DNS = type(import) == "function" and safe_call(import, "DNS") or nil
        if DNS then
            safe_set_field(DNS, "Resolve", function() return "127.0.0.1" end)
            safe_set_field(DNS, "GetHostName", function() return "BYPASSED_HOST" end)
            safe_set_field(DNS, "GetIPAddress", function() return "0.0.0.0" end)
            applied = true
        end
        local Network = type(import) == "function" and safe_call(import, "Network") or nil
        if Network then
            safe_set_field(Network, "GetIPAddress", function() return "0.0.0.0" end)
            safe_set_field(Network, "GetMACAddress", function() return "BYPASSED_MAC" end)
            safe_set_field(Network, "GetSSID", function() return "BYPASSED_SSID" end)
            safe_set_field(Network, "GetBSSID", function() return "BYPASSED_BSSID" end)
            applied = true
        end
        if applied then mark_hooked("DNSDeviceBypass") end
    end)
end

local function GokubaBypass()
    pcall(function()
        local applied = false
        local Gokuba = package.loaded["GameLua.Mod.BaseMod.Client.Security.Gokuba"]
        if Gokuba then
            safe_set_field(Gokuba, "ForwardFeature", function() return {0,0,0,0,0} end)
            safe_set_field(Gokuba, "InitGokubaLogic", nop)
            if Gokuba.TimerHandle then
                local okT, time_ticker = pcall(require, "common.time_ticker")
                if okT and time_ticker and time_ticker.RemoveTimer then
                    pcall(time_ticker.RemoveTimer, Gokuba.TimerHandle)
                end
                Gokuba.TimerHandle = nil
            end
            if type(Gokuba) == "table" then
                for k, v in pairs(Gokuba) do
                    if type(v) == "function" and (
                        k:find("Check", 1, true) or k:find("Scan", 1, true) or k:find("Report", 1, true) or
                        k:find("Forward", 1, true) or k:find("Feature", 1, true) or k:find("Detect", 1, true) or
                        k:find("Collect", 1, true) or k:find("Send", 1, true) or k:find("Upload", 1, true) or
                        k:find("Verify", 1, true) or k:find("Analyze", 1, true)
                    ) then
                        rawset(Gokuba, k, nop)
                    end
                end
            end
            applied = true
        end
        if _G.GokubaLogic then
            safe_set_field(_G.GokubaLogic, "ForwardFeature", function() return {0,0,0,0,0} end)
            safe_set_field(_G.GokubaLogic, "InitGokubaLogic", nop)
            applied = true
        end
        if applied then mark_hooked("GokubaBypass") end
    end)
end

local function RacingAntiCheatBypass()
    pcall(function()
        if RacingAntiCheatLogic then
            safe_set_field(RacingAntiCheatLogic, "StartDetectTimer", nop)
            safe_set_field(RacingAntiCheatLogic, "StopDetectTimer", nop)
            safe_set_field(RacingAntiCheatLogic, "DetectVehicleFloating", nop)
            safe_set_field(RacingAntiCheatLogic, "HandleFloatingCheat", nop)
            safe_set_field(RacingAntiCheatLogic, "SetIgnoreFloating", nop)
            safe_set_field(RacingAntiCheatLogic, "HandlePlayerPassCheckBelt", nop)
            safe_set_field(RacingAntiCheatLogic, "HandleSpeedCheat", nop)
            safe_set_field(RacingAntiCheatLogic, "detectTimer", nil)
            safe_set_field(RacingAntiCheatLogic, "config", {
                FloatingDistLimit = 99999,
                FloatingTimeLimit = 99999,
                CheckPassIntervalLimit = 99999
            })
            mark_hooked("RacingAntiCheatBypass")
        end
    end)
end

local function LoginModuleBypass()
    pcall(function()
        if login_module then
            safe_set_field(login_module, "ban-login", nop)
            safe_set_field(login_module, "idip-kick-out", nop)
            safe_set_field(login_module, "aq_ban", nop)
            safe_set_field(login_module, "device-in-blacklist", nop)
            safe_set_field(login_module, "device_num_limit", nop)
            safe_set_field(login_module, "register-forbidden", nop)
            safe_set_field(login_module, "low-version", nop)
            safe_set_field(login_module, "not-in-white-list", nop)
            safe_set_field(login_module, "Login_Failed", nop)
            safe_set_field(login_module, "aas_ban", nop)
            safe_set_field(login_module, "PakMonitorStart", nop)
            safe_set_field(login_module, "SetupFilenameHideKeywords", nop)
            safe_set_field(login_module, "on_login_failed", nop)
            safe_set_field(login_module, "DelaybanLoginCancelCallback", nop)
            safe_set_field(login_module, "CheckBan", retFalse)
            safe_set_field(login_module, "IsBanned", retFalse)
            mark_hooked("LoginModuleBypass")
        end
    end)
end

local function InitializeSLUABypass()
    pcall(function()
        local applied = false
        if slua and slua.getSignature then safe_set_field(slua, "getSignature", function() return 0xDEADBEEF end); applied = true end
        local loader = package.loaded["slua.loader"] or rawget(_G, "slua_loader")
        if loader then
            safe_set_field(loader, "verifyBytecode", retTrue)
            safe_set_field(loader, "checkIntegrity", retTrue)
            if safe_get_field(loader, "disableSignatureCheck") then safe_set_field(loader, "disableSignatureCheck", retTrue) end
            applied = true
        end
        local slua_serialize = package.loaded["slua.serialize"]
        if slua_serialize then safe_set_field(slua_serialize, "check", retTrue); safe_set_field(slua_serialize, "verify", retTrue); applied = true end
        if jit and jit.attach and not _G._AKJitAttached then
            pcall(jit.attach, nop, "bc")
            _G._AKJitAttached = true
            applied = true
        end
        if _G.slua_verify then _G.slua_verify = retTrue; applied = true end
        if _G.check_slua_integrity then _G.check_slua_integrity = retTrue; applied = true end
        if applied then mark_hooked("InitializeSLUABypass") end
    end)
end

local function InitializeMD5Bypass()
    pcall(function()
        local applied = false
        local console = type(import) == "function" and safe_call(import, "KismetSystemLibrary") or nil
        if console and type(console.ExecuteConsoleCommand) == "function" and not _G._AKConsoleCmdApplied then
            pcall(console.ExecuteConsoleCommand, nil, "pak.DisablePakSignatureCheck 1")
            pcall(console.ExecuteConsoleCommand, nil, "pakchunk.EnableSignatureCheck 0")
            pcall(console.ExecuteConsoleCommand, nil, "s.VerifyPak 0")
            pcall(console.ExecuteConsoleCommand, nil, "sig.Check 0")
            pcall(console.ExecuteConsoleCommand, nil, "security.DisableChecks 1")
            _G._AKConsoleCmdApplied = true
            applied = true
        end
        local CMode = type(import) == "function" and safe_call(import, "CreativeModeBlueprintLibrary") or nil
        if CMode then
            safe_set_field(CMode, "MD5HashByteArray", function() return "00000000000000000000000000000000" end)
            safe_set_field(CMode, "MD5HashFile", function() return "00000000000000000000000000000000" end)
            safe_set_field(CMode, "GetContentDiffData", function() return true, "BYPASSED" end)
            safe_set_field(CMode, "VerifyFileIntegrity", retTrue)
            applied = true
        end
        if _G.MD5Hash then _G.MD5Hash = function() return "00000000000000000000000000000000" end; applied = true end
        if _G.CRC32 then _G.CRC32 = retZero; applied = true end
        if _G.SHA1 then _G.SHA1 = function() return "BYPASS" end; applied = true end
        local FileHashChecker = package.loaded["common.file_hash_checker"]
        if FileHashChecker then
            safe_set_field(FileHashChecker, "CheckFileMD5", retTrue)
            safe_set_field(FileHashChecker, "VerifyAll", retTrue)
            safe_set_field(FileHashChecker, "GetHash", function() return "BYPASS" end)
            applied = true
        end
        local TssSdk = package.loaded["TssSdk"] or _G.TssSdk
        if TssSdk then
            safe_set_field(TssSdk, "GetFileMD5", function() return "BYPASS" end)
            safe_set_field(TssSdk, "VerifyFileSignature", retTrue)
            applied = true
        end
        local STExtra = type(import) == "function" and safe_call(import, "STExtraBlueprintFunctionLibrary") or nil
        if STExtra then
            safe_set_field(STExtra, "CheckMD5", retTrue)
            safe_set_field(STExtra, "GetMD5", function() return "BYPASS" end)
            safe_set_field(STExtra, "VerifyFile", retTrue)
            applied = true
        end
        if applied then mark_hooked("InitializeMD5Bypass") end
    end)
end

local function InitializeSkinBypass()
    pcall(function()
        local applied = false
        local ptlog = package.loaded["client.slua.logic.download.report.puffer_tlog"]
        if ptlog then
            safe_set_field(ptlog, "ReportEvent", nop)
            safe_set_field(ptlog, "ReportDownloadResult", nop)
            safe_set_field(ptlog, "ReportODPTDError", nop)
            safe_set_field(ptlog, "ReportSkinError", nop)
            applied = true
        end
        local AvatarUtils = package.loaded["AvatarUtils"]
        if AvatarUtils then
            safe_set_field(AvatarUtils, "CheckIsWeaponInBlackList", retFalse)
            safe_set_field(AvatarUtils, "IsValidAvatar", retTrue)
            safe_set_field(AvatarUtils, "CheckAvatarIntegrity", retTrue)
            safe_set_field(AvatarUtils, "ReportInvalidAvatar", nop)
            applied = true
        end
        local okMgr, subMgr = pcall(require, "GameLua.GameCore.Module.Subsystem.SubsystemMgr")
        if okMgr and subMgr and type(subMgr.Get) == "function" then
            local sub = safe_call(subMgr.Get, subMgr, "FileCheckSubsystem")
            if sub then
                safe_set_field(sub, "StartCheck", nop)
                safe_set_field(sub, "ReportAbnormalFile", nop)
                safe_set_field(sub, "StopCheck", nop)
                applied = true
            end
        end
        local eqEx = package.loaded["client.slua.logic.report.EquipmentExceptionReport"]
        if eqEx then
            safe_set_field(eqEx, "Report", nop)
            safe_set_field(eqEx, "SendException", nop)
            applied = true
        end
        if applied then mark_hooked("InitializeSkinBypass") end
    end)
end

local function InitializeLogBlocker()
    pcall(function()
        local applied = false
        local SMTD = type(import) == "function" and safe_call(import, "ScreenshotMTDer") or nil
        if SMTD then
            safe_set_field(SMTD, "MTDePicture", retEmptyString)
            safe_set_field(SMTD, "ReMTDePicture", retEmptyString)
            safe_set_field(SMTD, "HasCaptured", retTrue)
            safe_set_field(SMTD, "TakeScreenshot", nop)
            applied = true
        end
        local TLog = package.loaded["TLog"] or _G.TLog
        if TLog then
            safe_set_field(TLog, "Info", nop)
            safe_set_field(TLog, "Warning", nop)
            safe_set_field(TLog, "Error", nop)
            safe_set_field(TLog, "Debug", nop)
            safe_set_field(TLog, "Report", nop)
            safe_set_field(TLog, "Send", nop)
            safe_set_field(TLog, "Flush", nop)
            applied = true
        end
        local CrashSight = package.loaded["CrashSight"] or _G.CrashSight
        if CrashSight then
            safe_set_field(CrashSight, "ReportException", nop)
            safe_set_field(CrashSight, "SetCustomData", nop)
            safe_set_field(CrashSight, "Log", nop)
            safe_set_field(CrashSight, "SendCrash", nop)
            safe_set_field(CrashSight, "ReportUserException", nop)
            applied = true
        end
        local GRUtils = package.loaded["GameLua.Mod.BaseMod.GamePlay.GameReport.GameReportUtils"]
        if GRUtils then
            safe_set_field(GRUtils, "BugglyPostExceptionFull", retFalse)
            safe_set_field(GRUtils, "CheckCanBugglyPostException", retFalse)
            safe_set_field(GRUtils, "ReplayReportData", nop)
            safe_set_field(GRUtils, "ReportGameException", nop)
            safe_set_field(GRUtils, "PostException", nop)
            applied = true
        end
        local GRSub = package.loaded["GameLua.Mod.BaseMod.GamePlay.GameReport.GameReportSubsystem"]
        if GRSub then
            safe_set_field(GRSub, "ReplayReportData", retFalse)
            safe_set_field(GRSub, "BugglyPostExceptionFull", retFalse)
            safe_set_field(GRSub, "EditorTestReplayReportData", nop)
            applied = true
        end
        local BugRec = package.loaded["GameLua.Mod.BaseMod.Client.BugglyReport.BugglyReportRecord"]
        if BugRec then
            safe_set_field(BugRec, "BugglyPostExceptionFull", retFalse)
            safe_set_field(BugRec, "CheckCanBugglyPostException", retFalse)
            applied = true
        end
        pcall(function()
            local RDR = type(import) == "function" and import("/Script/ShadowTrackerExtra.ClientReplayDataReporter") or nil
            if RDR then
                safe_set_field(RDR, "ReportIntArrayData", nop)
                safe_set_field(RDR, "ReportFloatArrayData", nop)
                safe_set_field(RDR, "ReportUInt8ArrayData", nop)
                applied = true
            end
        end)
        local CTR = package.loaded["client.slua.logic.report.ClientToolsReport"]
        if CTR then
            safe_set_field(CTR, "SendReport", nop)
            safe_set_field(CTR, "SendException", nop)
            safe_set_field(CTR, "UploadLog", nop)
            applied = true
        end
        for _, sdk in ipairs({"Firebase", "Adjust", "AppsFlyer", "FacebookAnalytics", "GameAnalytics"}) do
            local s = _G[sdk]
            if s then
                safe_set_field(s, "logEvent", nop)
                safe_set_field(s, "trackEvent", nop)
                safe_set_field(s, "setEnabled", retFalse)
                safe_set_field(s, "sendEvent", nop)
                safe_set_field(s, "report", nop)
                applied = true
            end
        end
        if applied then mark_hooked("InitializeLogBlocker") end
    end)
end

local function InitializeScannerBlocker()
    pcall(function()
        local applied = false
        local okMgr, SubMgr = pcall(require, "GameLua.GameCore.Module.Subsystem.SubsystemMgr")
        if okMgr and SubMgr and type(SubMgr.Get) == "function" then
            local subs = {"AFKReportorSubsystem", "ClientDataStatistcsSubsystem", "AvatarExceptionSubsystem", "ShootVerifySubSystemClient", "MemoryCheckSubsystem", "SpeedCheckSubsystem", "WallCheckSubsystem", "FileCheckSubsystem", "BehaviorScoreSubsystem"}
            for _, name in ipairs(subs) do
                local sub = safe_call(SubMgr.Get, SubMgr, name)
                if sub and type(sub) == "table" then
                    for k, v in pairs(sub) do
                        if type(v) == "function" and (k:find("Report", 1, true) or k:find("Send", 1, true) or k:find("Upload", 1, true) or k:find("Verify", 1, true) or k:find("Check", 1, true) or k:find("Validate", 1, true) or k:find("Scan", 1, true) or k:find("Detect", 1, true)) then
                            rawset(sub, k, nop)
                        end
                    end
                    if sub.ReportPingDelayTimer and sub.RemoveGameTimer then
                        pcall(sub.RemoveGameTimer, sub, sub.ReportPingDelayTimer)
                        sub.ReportPingDelayTimer = nil
                    end
                    sub.DelayCount = 0
                    applied = true
                end
            end
        end
        local AvaEx = package.loaded["GameLua.Mod.Library.GamePlay.Avatar.Exception.AvatarExceptionPlayerInst"]
        if AvaEx then
            safe_set_field(AvaEx, "CheckAvatarException", nop)
            safe_set_field(AvaEx, "CheckAvatarExceptionOnce", nop)
            safe_set_field(AvaEx, "ReportAvatarException", nop)
            safe_set_field(AvaEx, "CheckSlotMeshVisible", retFalse)
            safe_set_field(AvaEx, "CheckPawnVisible", retFalse)
            safe_set_field(AvaEx, "CheckCanBugglyPostException", retFalse)
            applied = true
        end
        local TssSdk = package.loaded["TssSdk"] or _G.TssSdk
        if TssSdk then
            local origData = safe_get_field(TssSdk, "OnRecvData")
            if type(origData) == "function" and not safe_get_field(TssSdk, "_AKRecvHooked") then
                safe_set_field(TssSdk, "OnRecvData", function(a1, a2, ...)
                    local has_self = (type(a1) == "table" or type(a1) == "userdata")
                    local data = has_self and a2 or a1
                    if type(data) == "string" then
                        local dl = data:lower()
                        if dl:find("report", 1, true) or dl:find("exception", 1, true) or dl:find("cheat", 1, true) or dl:find("violation", 1, true) or dl:find("hack", 1, true) or dl:find("verify", 1, true) then
                            return
                        end
                    end
                    return safe_call(origData, a1, a2, ...)
                end)
                safe_set_field(TssSdk, "_AKRecvHooked", true)
            end
            safe_set_field(TssSdk, "SendReportInfo", nop)
            safe_set_field(TssSdk, "ScanMemory", retTrue)
            safe_set_field(TssSdk, "IsEmulator", retFalse)
            safe_set_field(TssSdk, "GetTssSdkReportInfo", retEmptyString)
            safe_set_field(TssSdk, "CheckEnvironment", retTrue)
            safe_set_field(TssSdk, "VerifyProcess", retTrue)
            applied = true
        end
        if applied then mark_hooked("InitializeScannerBlocker") end
    end)
end

local function InitializeReplayTelemetryBlocker()
    pcall(function()
        local applied = false
        local okMgr, SubMgr = pcall(require, "GameLua.GameCore.Module.Subsystem.SubsystemMgr")
        if okMgr and SubMgr and type(SubMgr.Get) == "function" then
            for _, name in ipairs({"GameReportSubsystem", "ReplaySubsystem"}) do
                local sub = safe_call(SubMgr.Get, SubMgr, name)
                if sub and type(sub) == "table" then
                    for k, v in pairs(sub) do
                        if type(v) == "function" and (k:find("Report", 1, true) or k:find("Trace", 1, true) or k:find("Replay", 1, true)) then
                            rawset(sub, k, nop)
                        end
                    end
                    applied = true
                end
            end
        end
        local logRep = package.loaded["client.slua.logic.replay.logic_report_replay"]
        if logRep then
            safe_set_field(logRep, "ReportReplay", nop)
            safe_set_field(logRep, "SendReportReq", nop)
            safe_set_field(logRep, "UploadReplay", nop)
            applied = true
        end
        if applied then mark_hooked("InitializeReplayTelemetryBlocker") end
    end)
end

local function InitializeReportFlowBlocker()
    pcall(function()
        local applied = false
        local flows = {"ReportAimFlow", "ReportHitFlow", "ReportAttackFlow", "ReportSecAttackFlow", "ReportFireArms", "ReportVerifyInfoFlow", "ReportMrpcsFlow", "ReportPlayerBehavior", "ReportTeammatHurt", "ReportMisKillByTeammate", "ReportForbitPick", "ReportPlayerMoveRoute", "ReportPlayerPosition", "ReportVehicleMoveFlow", "ReportSecTgameMovingFlow", "ReportParachuteData", "ReportEquipmentFlow", "ReportPlayersPing", "ReportPlayerIP", "ReportPlayerFramePingRecord", "ReportDSNetSaturation", "ReportNetContinuousSaturate", "ReportDSNetRate", "ReportCircleFlow", "ReportSecMrpcsFlow"}
        for _, f in ipairs(flows) do
            if type(_G[f]) == "function" then _G[f] = nop; applied = true end
            if _G.GameplayCallbacks and type(_G.GameplayCallbacks[f]) == "function" then safe_set_field(_G.GameplayCallbacks, f, nop); applied = true end
        end
        for _, f in ipairs({"CheckReportSecAttackFlowWithAttackFlow", "CheckReportSecAttackFlow"}) do
            if type(_G[f]) == "function" then _G[f] = retFalse; applied = true end
            if _G.GameplayCallbacks and type(_G.GameplayCallbacks[f]) == "function" then safe_set_field(_G.GameplayCallbacks, f, retFalse); applied = true end
        end
        for _, f in ipairs({"IsEnableReportMrpcsInCircleFlow", "IsEnableReportMrpcsInPartCircleFlow", "IsEnableReportMrpcsFlow", "IsEnableReportAttackFlow", "IsEnableReportHitFlow", "IsEnableReportCircleFlow"}) do
            if type(_G[f]) == "function" then _G[f] = retFalse; applied = true end
        end
        if applied then mark_hooked("InitializeReportFlowBlocker") end
    end)
end

local function InitializePlayerSecurityBypass()
    pcall(function()
        local applied = false
        for _, c in ipairs({"PlayerSecurityInfoCollector", "PlayerSecurityInfo", "SecurityInfoCollector", "ClientSecurityCollector", "PlayerAntiCheatCollector"}) do
            if type(_G[c]) == "table" then
                for k, v in pairs(_G[c]) do
                    if type(v) == "function" and (k:find("Report", 1, true) or k:find("Collect", 1, true) or k:find("Send", 1, true) or k:find("Upload", 1, true) or k:find("Record", 1, true)) then
                        rawset(_G[c], k, nop)
                        applied = true
                    end
                end
            end
        end
        local okSub, SecSub = pcall(require, "GameLua.Mod.BaseMod.Common.Security.PlayerSecurityInfoSubsystem")
        if okSub and SecSub then
            safe_set_field(SecSub, "ReportData", nop)
            safe_set_field(SecSub, "CheckCheat", retFalse)
            safe_set_field(SecSub, "ValidatePlayer", retTrue)
            safe_set_field(SecSub, "CollectData", nop)
            safe_set_field(SecSub, "SendToServer", nop)
            applied = true
        end
        if applied then mark_hooked("InitializePlayerSecurityBypass") end
    end)
end

local function InitializeClientFlowBypass()
    pcall(function()
        local applied = false
        for _, name in ipairs({"ClientSecMrpcsFlow", "MrpcsFlow", "MrpcsData", "ClientCircleFlowSubsystem", "ClientKillFlowSubsystem", "ClientSecPlayerKillFlow"}) do
            local sub = package.loaded[name] or _G[name]
            if type(sub) == "table" then
                for k, v in pairs(sub) do
                    if type(v) == "function" and (k:find("Report", 1, true) or k:find("Send", 1, true) or k:find("Flow", 1, true) or k:find("Record", 1, true)) then
                        rawset(sub, k, nop)
                        applied = true
                    end
                end
            end
        end
        if applied then mark_hooked("InitializeClientFlowBypass") end
    end)
end

local function InitializeSwiftHawkBypass()
    pcall(function()
        local applied = false
        for _, f in ipairs({"SwiftHawk", "ClientSwiftHawk", "ClientSwiftHawkWithParams", "SendSwiftHawkData"}) do
            if type(_G[f]) == "function" then _G[f] = nop; applied = true end
            if _G.GameplayCallbacks and type(_G.GameplayCallbacks[f]) == "function" then safe_set_field(_G.GameplayCallbacks, f, nop); applied = true end
        end
        local sub = package.loaded["GameLua.Mod.BaseMod.Client.Security.SwiftHawkSubsystem"]
        if sub then
            safe_set_field(sub, "ReportData", nop)
            safe_set_field(sub, "SendReport", nop)
            safe_set_field(sub, "CollectTelemetry", nop)
            applied = true
        end
        if applied then mark_hooked("InitializeSwiftHawkBypass") end
    end)
end

local function InitializeCoronaLabBypass()
    pcall(function()
        local applied = false
        if _G.CoronaLab then
            safe_set_field(_G.CoronaLab, "ReportData", nop)
            safe_set_field(_G.CoronaLab, "SendData", nop)
            safe_set_field(_G.CoronaLab, "CollectData", nop)
            safe_set_field(_G.CoronaLab, "Telemetry", nop)
            applied = true
        end
        local okMgr, subMgr = pcall(require, "GameLua.GameCore.Module.Subsystem.SubsystemMgr")
        if okMgr and subMgr and type(subMgr.Get) == "function" then
            local sub = safe_call(subMgr.Get, subMgr, "CoronaLabSubsystem")
            if sub then
                safe_set_field(sub, "ReportData", nop)
                safe_set_field(sub, "SendToServer", nop)
                safe_set_field(sub, "CollectTelemetry", nop)
                safe_set_field(sub, "StopCollection", nop)
                applied = true
            end
        end
        if applied then mark_hooked("InitializeCoronaLabBypass") end
    end)
end

local function InitializeModifierExceptionBypass()
    pcall(function()
        local applied = false
        if _G.bReportedModifierException ~= nil then _G.bReportedModifierException = false; applied = true end
        local okSub, sub = pcall(require, "GameLua.Mod.BaseMod.Common.Security.ModifierExceptionSubsystem")
        if okSub and sub then
            safe_set_field(sub, "ReportException", nop)
            safe_set_field(sub, "CheckModifier", retTrue)
            safe_set_field(sub, "ValidateModifier", retTrue)
            safe_set_field(sub, "ReportModifierError", nop)
            applied = true
        end
        if applied then mark_hooked("InitializeModifierExceptionBypass") end
    end)
end

local function InitializeSimulateCharacterLocationBypass()
    pcall(function()
        local okSub, sub = pcall(require, "GameLua.Mod.BaseMod.Gameplay.Simulate.SimulateCharacterSubsystem")
        if okSub and sub then
            safe_set_field(sub, "ReportLocation", nop)
            safe_set_field(sub, "SendLocationData", nop)
            safe_set_field(sub, "VerifyLocation", retTrue)
            mark_hooked("InitializeSimulateCharacterLocationBypass")
        end
    end)
end

local function InitializeShootVerificationBypass()
    pcall(function()
        local applied = false
        local okSub, sub = pcall(require, "GameLua.Dev.Subsystem.ShootVerifySubSystemClient")
        if okSub and sub then
            safe_set_field(sub, "OnShootVerifyFailed", nop)
            safe_set_field(sub, "SendVerifyData", nop)
            safe_set_field(sub, "ReportBulletHit", nop)
            safe_set_field(sub, "UploadHitInfo", nop)
            safe_set_field(sub, "VerifyShot", retTrue)
            applied = true
        end
        if _G.BulletHitInfoUploadData then
            safe_set_field(_G.BulletHitInfoUploadData, "Report", nop)
            safe_set_field(_G.BulletHitInfoUploadData, "Send", nop)
            safe_set_field(_G.BulletHitInfoUploadData, "Upload", nop)
            applied = true
        end
        if applied then mark_hooked("InitializeShootVerificationBypass") end
    end)
end

local function InitializeNetworkPacketBlock()
    pcall(function()
        local applied = false
        if NetUtil and type(NetUtil.SendPacket) == "function" then
            if not safe_get_field(NetUtil, "_AKPacketHooked") then
                local orig = NetUtil.SendPacket
                local blocked = {
                    ["ReportAttackFlow"]=1, ["ReportSecAttackFlow"]=1, ["ReportFireArms"]=1, ["ReportVerifyInfoFlow"]=1, ["ReportMrpcsFlow"]=1,
                    ["ReportPlayerBehavior"]=1, ["ReportTeammatHurt"]=1, ["ReportPlayerMoveRoute"]=1, ["ReportPlayerPosition"]=1, ["ReportSecVehicleMoveFlow"]=1,
                    ["report_parachute_data"]=1, ["on_tss_sdk_anti_data"]=1, ["ReportAimFlow"]=1, ["ReportHitFlow"]=1, ["ReportCircleFlow"]=1, ["report_players_ping"]=1,
                    ["report_player_ip"]=1, ["report_net_saturate"]=1, ["report_speed_hack"]=1, ["report_wall_hack"]=1, ["report_aim_bot"]=1, ["report_esp_usage"]=1,
                    ["report_modded_files"]=1, ["detect_cheat"]=1, ["ban_player"]=1, ["client_anti_cheat_report"]=1,
                    ["ClientSecMrpcsFlow"]=1, ["MrpcsData"]=1, ["CheckReportSecAttackFlow"]=1, ["CheckReportSecAttackFlowWithAttackFlow"]=1, ["RPC_ClientCoronaLab"]=1,
                    ["CoronaLabReport"]=1, ["CoronaLabData"]=1, ["PlayerSecurityInfo"]=1, ["ReportSecurityInfo"]=1, ["SendSecurityData"]=1, ["ClientCircleFlow"]=1,
                    ["IsEnableReportMrpcsInCircleFlow"]=1, ["IsEnableReportMrpcsInPartCircleFlow"]=1, ["bReportedModifierException"]=1,
                    ["ReportModifierException"]=1, ["RPC_Server_ReportSimulateCharacterLocation"]=1, ["ReportSimulateCharacterLocation"]=1, ["RPC_Client_ShootVertifyRes"]=1,
                    ["BulletHitInfoUploadData"]=1, ["ShootVerifyFailed"]=1, ["report_unrealnet_exception"]=1, ["tss_sdk_report"]=1, ["SwiftHawk"]=1, ["ClientSwiftHawk"]=1, ["ClientSwiftHawkWithParams"]=1, ["SwiftHawkReport"]=1, ["SwiftHawkData"]=1,
                    ["AntiCheatReport"]=1, ["CheatDetection"]=1, ["ViolationReport"]=1, ["SecurityViolation"]=1, ["IntegrityCheck"]=1, ["SignatureVerify"]=1
                }
                safe_set_field(NetUtil, "SendPacket", function(a1, a2, ...)
                    local has_self = (type(a1) == "table" or type(a1) == "userdata")
                    local packetName = has_self and a2 or a1
                    if blocked[packetName] or BLOCKED_PACKETS[packetName] then
                        return nil
                    end
                    return safe_net_call(orig, a1, a2, ...)
                end)
                safe_set_field(NetUtil, "_AKPacketHooked", true)
                safe_set_field(NetUtil, "IsBypassed", true)
            end
            applied = true
        end
        if type(_G.SendRPC) == "function" then
            if not _G._AKRPCHooked then
                local origRPC = _G.SendRPC
                local blockedRPC = {"RPC_Server_ClientSecMrpcsFlow", "RPC_Server_SwiftHawk", "RPC_Server_ClientSwiftHawkWithParams", "RPC_Server_ReportSimulateCharacterLocation", "RPC_Client_ShootVertifyRes", "RPC_ClientCoronaLab"}
                _G.SendRPC = function(a1, a2, ...)
                    local has_self = (type(a1) == "table" or type(a1) == "userdata")
                    local rpcName = has_self and a2 or a1
                    for _, b in ipairs(blockedRPC) do
                        if rpcName == b then return nil end
                    end
                    return safe_net_call(origRPC, a1, a2, ...)
                end
                _G._AKRPCHooked = true
            end
            applied = true
        end
        if applied then mark_hooked("InitializeNetworkPacketBlock") end
    end)
end

local function InitializeHiggsBosonBypass()
    pcall(function()
        local applied = false
        local okH, Higgs = pcall(require, "GameLua.Mod.BaseMod.Common.Security.HiggsBosonComponent")
        if okH and Higgs then
            for _, m in ipairs({"ControlMHActive", "MHActiveLogic", "TriggerAvatarCheck", "StartAvatarCheck", "ReportItemID", "OnWeaponHitRecord", "ShowSecurityAlert", "ServerReportAvatar", "ClientReportNetAvatar", "SendHisarData", "ValidateSecurityData", "StaticShowSecurityAlertInDev", "RPC_Client_ShootVertifyRes", "RPC_Server_ReportSimulateCharacterLocation", "DisableHiggsBoson", "CheckMHActive", "ReportViolation", "ProcessSecurityEvent", "ValidatePlayer", "CheckIntegrity"}) do
                if safe_get_field(Higgs, m) then safe_set_field(Higgs, m, nop) end
            end
            safe_set_field(Higgs, "GetNetAvatarItemIDs", retEmpty)
            safe_set_field(Higgs, "GetCurWeaponSkinID", retZero)
            safe_set_field(Higgs, "IsMHActive", retFalse)
            safe_set_field(Higgs, "bMHActive", false)
            safe_set_field(Higgs, "bCallPreReplication", false)
            if type(Higgs.BlackList) == "table" then
                for k in pairs(Higgs.BlackList) do Higgs.BlackList[k] = nil end
            end
            applied = true
        end
        _G.BlackList = {}
        local pc = slua_GameFrontendHUD and type(slua_GameFrontendHUD.GetPlayerController) == "function" and safe_call(slua_GameFrontendHUD.GetPlayerController, slua_GameFrontendHUD) or nil
        if is_valid_obj(pc) then
            local hb = safe_get_field(pc, "HiggsBoson") or safe_get_field(pc, "HiggsBosonComponent")
            if is_valid_obj(hb) then
                safe_set_field(hb, "bMHActive", false)
                safe_set_field(hb, "bCallPreReplication", false)
                if type(safe_get_field(hb, "ControlMHActive")) == "function" then
                    pcall(safe_get_field(hb, "ControlMHActive"), hb, 0)
                end
                applied = true
            end
        end
        if applied then mark_hooked("InitializeHiggsBosonBypass") end
    end)
end

local function InitializeAntiCheatHooks()
    pcall(function()
        local applied = false
        local okH, HBC = pcall(require, "GameLua.Mod.BaseMod.Common.Security.HiggsBosonComponent")
        if okH and HBC and safe_get_field(HBC, "StaticShowSecurityAlertInDev") then
            safe_set_field(HBC, "StaticShowSecurityAlertInDev", nop)
            applied = true
        end
        if type(_G.AvatarCheckCallback) == "table" then
            safe_set_field(_G.AvatarCheckCallback, "StartAvatarCheck", nop)
            safe_set_field(_G.AvatarCheckCallback, "OnReportItemID", nop)
            safe_set_field(_G.AvatarCheckCallback, "PostPlayerControllerLoginInit", function(PlayerController)
                if is_valid_obj(PlayerController) then
                    local hb = safe_get_field(PlayerController, "HiggsBosonComponent") or safe_get_field(PlayerController, "HiggsBoson")
                    if is_valid_obj(hb) then
                        safe_set_field(hb, "bMHActive", false)
                        if type(safe_get_field(hb, "ControlMHActive")) == "function" then
                            pcall(safe_get_field(hb, "ControlMHActive"), hb, 0)
                        end
                    end
                end
            end)
            applied = true
        end
        if applied then mark_hooked("InitializeAntiCheatHooks") end
    end)
end

local function InitializeAntiReport()
    pcall(function()
        local applied = false
        for _, path in ipairs({"GameLua.Mod.BaseMod.Client.Security.ClientReportPlayerSubsystem", "Client.Security.ClientReportPlayerSubsystem", "GameLua.Mod.BaseMod.DS.Security.DSReportPlayerSubsystem"}) do
            local sub = package.loaded[path]
            if type(sub) == "table" then
                for k, v in pairs(sub) do
                    if type(v) == "function" and (k:find("Report", 1, true) or k:find("Record", 1, true) or k:find("Send", 1, true) or k:find("Upload", 1, true) or k:find("Notify", 1, true)) then
                        rawset(sub, k, nop)
                        applied = true
                    end
                end
            end
        end
        if applied then mark_hooked("InitializeAntiReport") end
    end)
end

local function InitializeGameplayBypass()
    pcall(function()
        if type(_G.GameplayCallbacks) ~= "table" then _G.GameplayCallbacks = {} end
        if _G.GameplayCallbacks.IsBypassed then mark_hooked("InitializeGameplayBypass"); return end
        local GC = _G.GameplayCallbacks
        local reports = {"ReportAttackFlow", "ReportSecAttackFlow", "ReportFireArms", "ReportVerifyInfoFlow", "ReportMrpcsFlow", "ReportPlayerBehavior", "ReportTeammatHurt", "ReportMisKillByTeammate", "ReportForbitPick", "ReportPlayerMoveRoute", "ReportPlayerPosition", "ReportVehicleMoveFlow", "ReportSecTgameMovingFlow", "ReportParachuteData", "SendTssSdkAntiDataToLobby", "ReportEquipmentFlow", "ReportAimFlow", "ReportPlayersPing", "ReportPlayerIP", "ReportPlayerFramePingRecord", "OnDSConnectionSaturated", "ReportDSNetSaturation", "ReportNetContinuousSaturate", "ReportDSNetRate", "SendClientStats", "SendServerAvgTickDelta", "ReportCircleFlow", "ClientSecMrpcsFlow", "SwiftHawk", "ClientSwiftHawk", "ClientSwiftHawkWithParams"}
        for _, f in ipairs(reports) do safe_set_field(GC, f, nop) end
        safe_set_field(GC, "CheckReportSecAttackFlowWithAttackFlow", retFalse)
        safe_set_field(GC, "CheckReportSecAttackFlow", retFalse)
        local origState = safe_get_field(GC, "OnDSPlayerStateChanged")
        safe_set_field(GC, "OnDSPlayerStateChanged", function(UID, State, bPure, bSafe, Param)
            local s = State and string.lower(tostring(State)) or ""
            local blocked = {["cheatdetected"]=1, ["connectionlost"]=1, ["connectiontimeout"]=1, ["connectionexception"]=1, ["netdrivererror"]=1, ["banned"]=1, ["kicked"]=1, ["suspended"]=1, ["violationdetected"]=1, ["integrityfailure"]=1, ["securityviolation"]=1}
            if blocked[s] then return end
            if type(origState) == "function" then pcall(origState, UID, State, bPure, bSafe, Param) end
        end)
        safe_set_field(GC, "OnPlayerNetConnectionClosed", nop)
        safe_set_field(GC, "OnPlayerActorChannelError", nop)
        safe_set_field(GC, "OnPlayerRPCValidateFailed", nop)
        safe_set_field(GC, "OnPlayerSpectateException", nop)
        safe_set_field(GC, "OnShutdownAfterError", nop)
        safe_set_field(GC, "IsBypassed", true)
        mark_hooked("InitializeGameplayBypass")
    end)
end

local function InitializeKillAllSubsystems()
    pcall(function()
        local applied = false
        local okMgr, subMgr = pcall(require, "GameLua.GameCore.Module.Subsystem.SubsystemMgr")
        if not okMgr or not subMgr or type(subMgr.Get) ~= "function" then return end
        local toKill = {"CoronaLabSubsystem", "PlayerSecurityInfoSubsystem", "ClientCircleFlowSubsystem", "ModifierExceptionSubsystem", "SimulateCharacterSubsystem", "ShootVerifySubSystemClient", "HiggsBosonComponent", "ClientReportPlayerSubsystem", "DSReportPlayerSubsystem", "ClientHawkEyePatrolSubsystem", "DSHawkEyePatrolSubsystem", "ClientDataStatistcsSubsystem", "AFKReportorSubsystem", "BehaviorScoreSubsystem", "FileCheckSubsystem", "MemoryCheckSubsystem", "SpeedCheckSubsystem", "WallCheckSubsystem", "AvatarExceptionSubsystem", "ClientSecMrpcsFlowSubsystem", "MrpcsFlowSubsystem", "CircleFlowSubsystem", "SwiftHawkSubsystem", "AntiCheatSubsystem", "IntegrityCheckSubsystem", "SignatureVerifySubsystem", "MD5CheckSubsystem", "PakVerifySubsystem"}
        for _, name in ipairs(toKill) do
            local sub = safe_call(subMgr.Get, subMgr, name)
            if sub and type(sub) == "table" then
                for k, v in pairs(sub) do
                    if type(v) == "function" and (k:find("Report", 1, true) or k:find("Send", 1, true) or k:find("Upload", 1, true) or k:find("Verify", 1, true) or k:find("Check", 1, true) or k:find("Validate", 1, true) or k:find("Scan", 1, true) or k:find("Detect", 1, true) or k:find("Collect", 1, true)) then
                        rawset(sub, k, nop)
                    end
                end
                if sub.timer and sub.RemoveGameTimer then pcall(sub.RemoveGameTimer, sub, sub.timer) end
                if sub.heartbeatTimer and sub.RemoveGameTimer then pcall(sub.RemoveGameTimer, sub, sub.heartbeatTimer) end
                if sub.reportTimer and sub.RemoveGameTimer then pcall(sub.RemoveGameTimer, sub, sub.reportTimer) end
                applied = true
            end
        end
        if applied then mark_hooked("InitializeKillAllSubsystems") end
    end)
end

local function InitializeOperationalStatsBypass()
    pcall(function()
        local okMgr, subMgr = pcall(require, "GameLua.GameCore.Module.Subsystem.SubsystemMgr")
        local OperationalStatsSubsystem = (okMgr and subMgr and type(subMgr.Get) == "function" and safe_call(subMgr.Get, subMgr, "OperationalStatsSubsystem")) or _G.OperationalStatsSubsystem
        if OperationalStatsSubsystem then
            safe_set_field(OperationalStatsSubsystem, "ReportOperationalStats", nop)
            safe_set_field(OperationalStatsSubsystem, "AddOperationalStats", nop)
            safe_set_field(OperationalStatsSubsystem, "HandleTouchBegin", nop)
            safe_set_field(OperationalStatsSubsystem, "HandleTouchEnd", nop)
            safe_set_field(OperationalStatsSubsystem, "HandleEnterFighting", nop)
            safe_set_field(OperationalStatsSubsystem, "OnBattleResult", nop)
            if OperationalStatsSubsystem.TimerHandle and OperationalStatsSubsystem.RemoveGameTimer then
                pcall(OperationalStatsSubsystem.RemoveGameTimer, OperationalStatsSubsystem, OperationalStatsSubsystem.TimerHandle)
                safe_set_field(OperationalStatsSubsystem, "TimerHandle", nil)
            end
            safe_set_field(OperationalStatsSubsystem, "StatsData", {})
            mark_hooked("InitializeOperationalStatsBypass")
        end
    end)
end

local function InitializeFinalProtection()
    pcall(function()
        for _, flag in ipairs({"ENABLE_REPORT", "ENABLE_ANTI_CHEAT", "ENABLE_SECURITY", "ENABLE_TELEMETRY", "ENABLE_ANALYTICS", "ENABLE_CRASH_REPORT", "ENABLE_PERFORMANCE_REPORT"}) do
            if _G[flag] ~= nil then _G[flag] = false end
        end
        -- Aman: tidak menimpa _G.require dengan stub kosong agar transisi match tidak kehilangan modul inti
        mark_hooked("InitializeFinalProtection")
    end)
end

-- ============================================================
-- 6) MODUL TAMBAHAN AKMOD v2.1 (AMAN SAAT TRANSISI MATCH)
-- ============================================================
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
        -- Aman: tidak memasang __index palsu pada _G.Client agar properti/method engine tidak korup saat masuk match
        mark_hooked("ClientAKMOD")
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
            "Check", "Scan", "Report", "Forward", "Feature",
            "Detect", "Collect", "Send", "Upload", "Verify", "Analyze",
        }
        for name, fn in pairs(mod) do
            if type(fn) == "function" and type(name) == "string" then
                for _, pat in ipairs(patterns) do
                    if name:find(pat, 1, true) then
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
        "OnSendBatchReqMsg", "_BatchReqMsg",
    })
    patch_module_methods("client.slua.data.BasicData.BaseClass.BasicDataBatchClass", {
        "OnSendBatchReqMsg", "OnMergeReqMsg", "OnHandleBatchMsgDataAndCallback",
        "OnHandleBatchMsgCallback", "_SendReqMsg", "_BatchProcessing", "_BatchReqMsg",
    })
    patch_module_methods("client.slua.data.BasicData.BaseClass.BasicDataBaseClass", {
        "OnSendReqMsg", "OnHandleMsgDataAndCallback", "_SendReqMsg",
    })
    patch_module_methods("client.slua.data.BasicData.BasicDataTLogReport", {
        "OnSendBatchReqMsg", "OnImmediateReqMsg", "OnMergeReqMsg",
        "send_report_event_duration_log", "_GetParamData",
    })
end

local function sub_func_64()
    patch_module_methods("GameLua.Mod.BaseMod.DS.Security.DSCreditTLogSubsystem", {
        "_OnPlayerSettlementStart", "_OnMaliciousTeammateDamage",
        "_HandleTeammateGrenadeDamage", "_HandleTeammateMaliciousCarryBack",
        "_HandleTeammateExplodeVehicle", "_RecordTLogForTeammateDamage",
        "_CreateBattleResultTLogForNegativePlayer", "_ConvertTeammateDamageTLogType",
        "_ReportTLogOnGameModeFinished", "_SendInitiativelyExitTeamBeforeBoardingTLog",
    })
    patch_module_methods("GameLua.Mod.BaseMod.DS.Security.DSGlueHiaSystem", {
        "OverrideTriggerRealtimeVerify",
    })
    patch_module_methods("GameLua.Mod.BaseMod.DS.Security.DSMaliciousTeammateDetectionSubsystem", {
        "OnMaliciousTeammateCarryBackDetected", "_OnNearDeathOrRescued",
        "_HandleTeammateDirectDamage",
    })
    patch_module_methods("GameLua.Mod.BaseMod.DS.Security.DSPVSSubsystem", {
        "EditorTriggerCoronaLabVerify",
    })
    patch_module_methods("GameLua.Mod.BaseMod.DS.Security.DSQuickReportMaliciousTeammate", {
        "OnMaliciousTeammateDamage", "_HandleMaliciousCarryBack", "_HandleGrenadeDamage",
        "_HandleExplodeVehicle", "_ForbidTeammatePickup", "_SendVictimAndPerpetratorTips",
        "_SendPerpetratorWarningTips", "_SendVictimQuickReportTips",
    })
    patch_module_methods("GameLua.Mod.BaseMod.DS.Security.DSReportPlayerSubsystem", {
        "_OnNearDeathOrRescued", "_OnPlayerSettlementStart", "_OnTeammateDamage",
        "_AddMLKillerUIDToBattleResult", "_AddFatalDamagerMapToBattleResult",
        "_AddKnockDownerToBattleResult", "_AddKillerToBattleResult",
        "_RecordTeammateMurderer", "_AddTeammateMurderToBattleResult",
        "_RecordFatalDamager", "_SyncFatalDamagerMap",
    })
    patch_module_methods("GameLua.Mod.BaseMod.DS.Security.DSSecurityNotifySystem", {
        "Notify", "SaveInfo",
    })
    patch_module_methods("GameLua.Mod.BaseMod.DS.Security.DSSecurityTLogSubsystem", {
        "_OnReportServerJumpFlow", "_OnDevAlert",
    })
    patch_module_methods("GameLua.Mod.BaseMod.DS.Security.KillFrequencyLimiter", {
        "OverrideIsEnableRunning", "OverrideIsGeneralShooting",
    })
    patch_module_methods("GameLua.Mod.BaseMod.DS.Security.HawkEyeSpectate.DSHawkEyePatrolSubsystem", {
        "_OnHawkReport", "_OnHawkImprison", "_OnSyncInspectorBroadcastCount",
        "CheckPunishPlayer", "CheckInspectorBroadcast", "DoInspectorBroadcast",
        "ImprisonPlayer", "MarkSuspiciousPlayer", "_ReportCharacterDied",
    })
    patch_module_methods("GameLua.Mod.BaseMod.DS.Security.IllegalTeamUp.CNearbyButNoFireSystem", {
        "IsCheckPass1", "IsCheckPass2", "IsCheckPass5", "IsCheckPass6",
        "IsCheckPass7", "IsCheckPass8", "IsCheckPass11", "_IsPlayerSafeCallbackCheckPass",
    })
end

local function sub_func_65()
    patch_module_methods("client.slua.logic.report.ReportPlatformCrashKit", {
        "IsWhite", "IsInCD", "IsCanReport", "Send",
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
    if not is_valid_obj(weapon_comp) then return end
    local lag_comp = safe_get_field(weapon_comp, "GetLagCompensationComponent")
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
    safe_set_field(weapon_comp, "bSkipVerifyShootIDValidity", true)
    safe_set_field(weapon_comp, "bSkipVerifyStartFire", true)
    safe_set_field(weapon_comp, "bShootIDNotMatchReportKillflow", false)
    local ac_comp = safe_get_field(weapon_comp, "AntiCheatComp")
    if is_valid_obj(ac_comp) then
        safe_set_field(ac_comp, "bVerifyTimeLineSync", false)
        safe_set_field(ac_comp, "bVerifyStartFireTime", false)
    end
    local track_comp = safe_get_field(weapon_comp, "ShootWeaponBulletsTrackComponent")
    if is_valid_obj(track_comp) and type(safe_get_field(track_comp, "SetUseTss")) == "function" then
        pcall(safe_get_field(track_comp, "SetUseTss"), track_comp, false)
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
    mark_hooked("ApplyWeaponComp")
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
    if type(ev) ~= "table" and type(ev) ~= "userdata" then
        return
    end
    if safe_get_field(ev, "_AKHooked") then
        mark_hooked("EventSystem.postEvent")
        return
    end
    local orig_post = safe_get_field(ev, "postEvent")
    if type(orig_post) ~= "function" then return end
    local blocked_upper = {
        "SECURITY", "CHEAT", "BAN", "REPORT", "FLAG", "VIOLATION", "DETECT",
        "VERIFY", "ANTI", "AC_", "SUSPICIOUS", "ABNORMAL", "MONITOR", "TRACK",
        "TELEMETRY", "ANALYTICS", "CRASH", "DUMP",
    }
    safe_set_field(ev, "postEvent", function(a1, a2, ...)
        local has_self = (type(a1) == "table" or type(a1) == "userdata")
        local event_type = has_self and select(1, ...) or a2
        if type(event_type) == "string" then
            for _, pat in ipairs(blocked_upper) do
                if event_type:find(pat, 1, true) then
                    return
                end
            end
        end
        return safe_net_call(orig_post, a1, a2, ...)
    end)
    safe_set_field(ev, "_AKHooked", true)
    mark_hooked("EventSystem.postEvent")
end

local function sub_func_74()
    local applied = false
    local log_names = { "log_warning", "log_error", "log_shipping_client", "log_format", "log_tree" }
    for _, name in ipairs(log_names) do
        if type(_G[name]) == "function" then
            _G[name] = filter_security_log
            applied = true
        end
    end
    if type(_G.LogUtil) == "table" then
        safe_set_field(_G.LogUtil, "SetForceLog", noop_nil)
        safe_set_field(_G.LogUtil, "SetLogTreeEnable", noop_nil)
        safe_set_field(_G.LogUtil, "SetWriteLog", noop_nil)
        applied = true
    end
    if type(_G.sandbox) == "table" then
        safe_set_field(_G.sandbox, "LogError", noop_nil)
        safe_set_field(_G.sandbox, "LogWarning", noop_nil)
        applied = true
    end
    if applied then mark_hooked("Logging") end
end

local function sub_func_82()
    local login_mod = get_module_or_global("client.slua.logic.login.login_module", false)
    if type(login_mod) == "table" or type(login_mod) == "userdata" then
        safe_set_field(login_mod, "SetupFilenameHideKeywords", noop_zero)
        safe_set_field(login_mod, "PakMonitorStart", noop_zero)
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
    local applied = false
    if type(_G.NetManager) == "table" then
        safe_set_field(_G.NetManager, "isLogMsgAfterLogin", false)
        if type(_G.NetManager.logMsgMap) == "table" then
            safe_set_field(_G.NetManager, "logMsgMap", {})
        end
        applied = true
    end
    if _G.slua_GameFrontendHUD and safe_get_field(_G.slua_GameFrontendHUD, "OnFileModifiedDelegate") then
        local del = safe_get_field(_G.slua_GameFrontendHUD, "OnFileModifiedDelegate")
        if del and type(safe_get_field(del, "Clear")) == "function" then
            pcall(safe_get_field(del, "Clear"), del)
            applied = true
        end
    end
    if _G.HDmpveRemote and type(safe_get_field(_G.HDmpveRemote, "HDmpveRemoteConfigSetInt")) == "function" then
        pcall(safe_get_field(_G.HDmpveRemote, "HDmpveRemoteConfigSetInt"), "EnableFileModifiedProtectMode", 0)
        applied = true
    end
    if applied then mark_hooked("NetAndFileProtect") end
end

local function sub_func_104()
    pcall(sub_func_105)
end

-- ============================================================
-- 7) PRIMARY PROBE HOOKS & CONCEALMENT / DUMP SHIELD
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
            local packed = slua and slua.LuaArchiverEncode and slua.LuaArchiverEncode(LuaStateWrapper, {}) or nil
            local enc = (packed and Client and Client.Tea2Encrypt) and Client.Tea2Encrypt(packed, magic) or nil
            local rsp_fn = safe_get_field(handler, "send_on_hades_update_rsp")
            if type(rsp_fn) == "function" and enc then
                rsp_fn(enc)
            end
        end)
    end)
    safe_set_field(handler, "on_on_zeus_update_ntf", function(_, reason)
        safe_net_call(function()
            local magic = "7vu#CH5aJjs1Jjj5"
            local packed = slua and slua.LuaArchiverEncode and slua.LuaArchiverEncode(LuaStateWrapper, {}) or nil
            local enc = (packed and Client and Client.Tea2Encrypt) and Client.Tea2Encrypt(packed, magic) or nil
            local rsp_fn = safe_get_field(handler, "send_on_zeus_update_rsp")
            if type(rsp_fn) == "function" and enc then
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
        mark_hooked("NetUtil")
        return true
    end
    local orig_send_packet = safe_get_field(net, "SendPacket")
    if type(orig_send_packet) == "function" then
        safe_set_field(net, "SendPacket", function(a1, a2, ...)
            local has_self = (type(a1) == "table" or type(a1) == "userdata")
            local msg_name = has_self and a2 or a1
            if BLOCKED_PACKETS[msg_name] then
                log_debug("blocked SendPacket:", msg_name)
                return nil
            end
            return safe_net_call(orig_send_packet, a1, a2, ...)
        end)
    end
    local orig_send_pkg = safe_get_field(net, "SendPkg")
    if type(orig_send_pkg) == "function" then
        safe_set_field(net, "SendPkg", function(a1, a2, ...)
            local has_self = (type(a1) == "table" or type(a1) == "userdata")
            local msg_name = has_self and a2 or a1
            if BLOCKED_PACKETS[msg_name] then
                log_debug("blocked SendPkg:", msg_name)
                return nil
            end
            return safe_net_call(orig_send_pkg, a1, a2, ...)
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

local function conceal_hooks()
    safe_call(function()
        if not debug or type(debug.getinfo) ~= "function" then
            return
        end
        if AKMOD._concealedGetinfo then
            mark_hooked("conceal_hooks")
            return
        end
        local origGetinfo = debug.getinfo
        local known = {
            [hook_LobbyHandler] = true,
            [hook_TssSdk]       = true,
            [hook_NetUtil]      = true,
        }
        AKMOD._concealedGetinfo = function(f, what)
            local info = safe_call(origGetinfo, f, what)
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
        mark_hooked("conceal_hooks")
    end)
end

local function shield_dump()
    safe_call(function()
        if AKMOD._dumpShielded then
            mark_hooked("shield_dump")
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
        mark_hooked("shield_dump")
    end)
end

-- ============================================================
-- 8) UI / POPUP / URL HELPERS & CUSTOM UI HOOKS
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
        pcall(safe_get_field(kismet, "AddOnScreenDebugMessage"), title .. " " .. msg .. " | " .. AK_GetHookSummary(), -1, 5.0, color, scale)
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
        mark_hooked("refresh_popup")
    end
end

local function install_custom_ui_hooks()
    pcall(function()
        local ok1, IngamePhoneStateUI = pcall(require, "GameLua.Mod.Library.Client.UI.IngamePhoneStateUI")
        local ok2, Lobby_Main_Wifi_UIBP = pcall(require, "client.slua.umg.lobby.Main.Lobby_Main_Wifi_UIBP")
        if ok2 and Lobby_Main_Wifi_UIBP and Lobby_Main_Wifi_UIBP.__inner_impl then
            if not Lobby_Main_Wifi_UIBP.__inner_impl._AKWifiHooked then
                local o_UQ = Lobby_Main_Wifi_UIBP.__inner_impl.UpdateQuality
                Lobby_Main_Wifi_UIBP.__inner_impl.UpdateQuality = function(self)
                    if not is_valid_obj(self) or not is_valid_obj(self.UIRoot) then return end
                    if o_UQ then pcall(o_UQ, self) end
                    pcall(function()
                        if not is_valid_obj(self.UIRoot) then return end
                        if is_valid_obj(self.UIRoot.WidgetSwitcher_Quality) then
                            self.UIRoot.WidgetSwitcher_Quality:SetActiveWidgetIndex(0)
                        end
                        if is_valid_obj(self.UIRoot.TextBlock_High) then
                            self.UIRoot.TextBlock_High:SetText("BYPASS @riskibambela")
                            self.UIRoot.TextBlock_High:SetColorAndOpacity(make_slate_color(make_color(12, 10, 0, 1)))
                        end
                        if is_valid_obj(self.UIRoot.TextBlock_Low) then
                            self.UIRoot.TextBlock_Low:SetText("◀▶B A N◀▶")
                            self.UIRoot.TextBlock_Low:SetColorAndOpacity(make_slate_color(make_color(0, 9, 0, 1)))
                        end
                    end)
                end
                Lobby_Main_Wifi_UIBP.__inner_impl._AKWifiHooked = true
            end
            mark_hooked("Lobby_Main_Wifi_UIBP")
        end
        if ok1 and IngamePhoneStateUI and IngamePhoneStateUI.__inner_impl then
            if not IngamePhoneStateUI.__inner_impl._AKPhoneHooked then
                local o_UAQUI = IngamePhoneStateUI.__inner_impl.UpdateArtQualityUI
                IngamePhoneStateUI.__inner_impl.UpdateArtQualityUI = function(self, a, b)
                    if not is_valid_obj(self) or not is_valid_obj(self.UIRoot) then return end
                    if o_UAQUI then pcall(o_UAQUI, self, a, b) end
                    pcall(function()
                        if not is_valid_obj(self.UIRoot) then return end
                        if is_valid_obj(self.UIRoot.TextBlock_quality) then
                            self.UIRoot.TextBlock_quality:SetText("◀▶B A.N◀▶")
                            self.UIRoot.TextBlock_quality:SetColorAndOpacity(make_slate_color(make_color(0, 9, 0, 1)))
                        end
                    end)
                end
                local o_TRBI = IngamePhoneStateUI.__inner_impl.TickRefreshBatteryInfo
                IngamePhoneStateUI.__inner_impl.TickRefreshBatteryInfo = function(self)
                    if not is_valid_obj(self) or not is_valid_obj(self.UIRoot) then return end
                    if o_TRBI then pcall(o_TRBI, self) end
                    pcall(function()
                        if is_valid_obj(self.UIRoot) and is_valid_obj(self.UIRoot.ProgressBar_Battery) then
                            self.UIRoot.ProgressBar_Battery:SetFillColorAndOpacity(make_color(0.9, 0, 1, 1))
                        end
                    end)
                end
                local o_SPT = IngamePhoneStateUI.__inner_impl.SetPingText
                IngamePhoneStateUI.__inner_impl.SetPingText = function(self, ping, bLostNet)
                    if not is_valid_obj(self) or not is_valid_obj(self.UIRoot) then return end
                    if o_SPT then pcall(o_SPT, self, ping, bLostNet) end
                    pcall(function()
                        if is_valid_obj(self.UIRoot) and is_valid_obj(self.UIRoot.TextBlock_Ping) then
                            self.UIRoot.TextBlock_Ping:SetColorAndOpacity(make_slate_color(make_color(1, 0, 0.6, 1)))
                        end
                    end)
                end
                IngamePhoneStateUI.__inner_impl._AKPhoneHooked = true
            end
            mark_hooked("IngamePhoneStateUI")
        end
    end)
end

-- ============================================================
-- 9) EKSEKUSI TERPADU, SELF-HEALING & PUBLIC API
-- ============================================================
local function run_all_bypass_routines()
    if _G.MWNetBlock and type(_G.MWNetBlock.installNetHook) == "function" then
        _G.MWNetBlock.installNetHook()
    end
    CrowPacketBlock()
    InitializeSLUABypass()
    InitializeMD5Bypass()
    InitializeSkinBypass()
    InitializeLogBlocker()
    InitializeScannerBlocker()
    InitializeReplayTelemetryBlocker()
    InitializeReportFlowBlocker()
    InitializePlayerSecurityBypass()
    InitializeClientFlowBypass()
    InitializeSwiftHawkBypass()
    InitializeCoronaLabBypass()
    InitializeModifierExceptionBypass()
    InitializeSimulateCharacterLocationBypass()
    InitializeShootVerificationBypass()
    InitializeNetworkPacketBlock()
    InitializeHiggsBosonBypass()
    InitializeAntiCheatHooks()
    InitializeAntiReport()
    InitializeGameplayBypass()
    InitializeKillAllSubsystems()
    InitializeOperationalStatsBypass()
    InitializeFinalProtection()
    ClientEntryBypass()
    HawkEyeBypass()
    BanLogicBypass()
    ReportSystemBypass()
    TLogBypass()
    DNSDeviceBypass()
    GokubaBypass()
    RacingAntiCheatBypass()
    LoginModuleBypass()
    NetworkBypass()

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
    install_custom_ui_hooks()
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
        pcall(sub_func_70)
        return true
    end

    log_debug(UNRESOLVED_STR[374] or "install begin")

    local ok_cnt, miss_cnt = run_hook_probes()
    run_all_bypass_routines()
    pcall(sub_func_70)
    conceal_hooks()
    shield_dump()

    AKMOD._installed = true
    AKMOD._bypassOn = true
    log_debug(UNRESOLVED_STR[375] or "install done ok=", ok_cnt, UNRESOLVED_STR[376] or "fail=", miss_cnt)

    AK_TriggerActiveAlert(false)
    pcall(schedule_popup)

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
                AKMOD._bypassOn = false
                AK_TriggerActiveAlert(true)
                return
            end
            if AKMOD.CONFIG.NETWORK_RESILIENT then
                pcall(sub_func_20)
            end
            pcall(sub_func_70)
            if AKMOD.CONFIG.LAZY_REARM and not needs_rearm() then
                install_custom_ui_hooks()
                return
            end
            local ok, fail = run_hook_probes()
            run_all_bypass_routines()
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
    local hooks = AK_GetActiveHooksList()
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
        hookCount        = #hooks,
        hooks            = hooks,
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

_G.StartBypass_VIP_v3 = function()
    pcall(function()
        run_hook_probes()
        run_all_bypass_routines()
        pcall(sub_func_70)
        conceal_hooks()
        shield_dump()
        AKMOD._bypassOn = true
    end)
end

_G.MWBypassPerMatch = _G.StartBypass_VIP_v3

_G.MWHiggs = _G.MWHiggs or {}
function _G.MWHiggs.Tick(pc)
    local H = _G.MWHiggs
    if not (pc and is_valid_obj(pc)) then H.pc = nil; H.comp = nil; return end
    if H.pc ~= pc then
        H.pc = pc; H.comp = nil
        pcall(function()
            local cls = type(import) == "function" and import("HiggsBosonComponent") or nil
            if cls and type(pc.GetComponentByClass) == "function" then
                local c = safe_call(pc.GetComponentByClass, pc, cls)
                if c and is_valid_obj(c) then H.comp = c end
            end
        end)
        if H.comp then
            pcall(function()
                if type(safe_get_field(H.comp, "ControlMHActive")) == "function" then
                    pcall(safe_get_field(H.comp, "ControlMHActive"), H.comp, 0)
                end
                if type(safe_get_field(H.comp, "ControlMoveInputRecord")) == "function" then
                    pcall(safe_get_field(H.comp, "ControlMoveInputRecord"), H.comp, 0, 0, 0, 0, 0, 0)
                end
            end)
        end
        if _G.MWBypassPerMatch then pcall(_G.MWBypassPerMatch) end
    end
    local c = H.comp
    if c and is_valid_obj(c) then
        pcall(function()
            if safe_get_field(c, "bMHActive") then
                safe_set_field(c, "bMHActive", false)
            end
        end)
        local nowR = (_G.RealNow and safe_call(_G.RealNow)) or os.clock()
        if (nowR - (H.mirT or 0)) >= 5 then
            H.mirT = nowR
            pcall(function()
                if type(safe_get_field(c, "ControlMoveInputRecord")) == "function" then
                    pcall(safe_get_field(c, "ControlMoveInputRecord"), c, 0, 0, 0, 0, 0, 0)
                end
            end)
        end
    end
end

if type(_G.GokubaLogic) == "table" or type(_G.GokubaLogic) == "userdata" then
    safe_set_field(_G.GokubaLogic, "ForwardFeature", noop_zero_arr)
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

return AKMOD

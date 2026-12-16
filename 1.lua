--[[
============================================================
  AKMOD SECURITY LAYER v2 + EXTENDED MODULES + UI HOOKS
  - Expiration check + active status alert + looping expired popup
  - Lobby / Pak / TSS / Gokuba / CrewSafety / Puffer / Net hooks
  - Extended subsystem, telemetry, log & UI helpers
  - Integrated legacy bypasses (DNS/Device/Net/Higgs/SLUA/MD5/etc.)
  - Live active hook counter & list notification
  - Lobby_Main_Wifi_UIBP & IngamePhoneStateUI customization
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
local AK_EXPIRE_DAY      = 17
local AK_OWNER_CONTACT   = "@riskibambela"
local AK_EXPIRE_INTERVAL = 3.0

local function AK_FormatExpireDate()
    return string.format("%04d-%02d-%02d", AK_EXPIRE_YEAR, AK_EXPIRE_MONTH, AK_EXPIRE_DAY)
end

local function AK_GetHookList()
    local hooked = (_G.AKMOD and _G.AKMOD._hooked) or _G._hooked or {}
    local list = {}
    for k, v in pairs(hooked) do
        if v then
            list[#list + 1] = tostring(k)
        end
    end
    table.sort(list)
    return list
end

local function AK_GetHookInfoText()
    local list = AK_GetHookList()
    if #list == 0 then
        return "Hook Aktif: 0"
    end
    return string.format("Hook Aktif (%d): %s", #list, table.concat(list, ", "))
end

local function AK_Popup(title, msg)
    pcall(function()
        local box = require("client.slua.logic.common.logic_common_msg_box")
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
    print("[AKMOD][POPUP] " .. tostring(title) .. " | " .. tostring(msg))
end

local function AK_NotifyHookCount(reason)
    local list = AK_GetHookList()
    local summary = string.format(
        "[AKMOD][HOOKS] %s -> %d hook aktif | %s",
        tostring(reason or "UPDATE"),
        #list,
        #list > 0 and table.concat(list, ", ") or "none"
    )
    print(summary)
    pcall(function()
        if _G.PUT_Notify then _G.PUT_Notify(summary) end
    end)
    pcall(function()
        if _G.LexusNotify then _G.LexusNotify(summary) end
    end)
    pcall(function()
        if _G.MWNotify then _G.MWNotify(summary) end
    end)
    pcall(function()
        if type(import) == "function" then
            local okK, kismet = pcall(import, "KismetSystemLibrary")
            if okK and kismet and type(kismet.AddOnScreenDebugMessage) == "function" then
                local col = (type(FLinearColor) == "function") and FLinearColor(0.1, 1.0, 0.4, 1) or { R = 0.1, G = 1.0, B = 0.4, A = 1 }
                local scl = (type(FVector2D) == "function") and FVector2D(1.15, 1.15) or { X = 1.15, Y = 1.15 }
                pcall(kismet.AddOnScreenDebugMessage, summary, -1, 4.0, col, scl)
            end
        end
    end)
end

local function AK_TriggerExpiredAlert()
    AK_Popup(
        "BYPASS  OFF",
        "BYPASS  \nStatus: OFF: " .. AK_FormatExpireDate() .. "\nHubungi Owner: " .. AK_OWNER_CONTACT .. "\n" .. AK_GetHookInfoText()
    )
end

local function AK_TriggerActiveAlert(isExpired)
    if isExpired or _G.__AK_EXPIRED then
        AK_TriggerExpiredAlert()
        return
    end
    AK_Popup(
        "B A N  BYPASS",
        "BYPASS  VIP \nStatus: ON\nMasa aktif s/d: " .. AK_FormatExpireDate() .. "\nOwner: " .. AK_OWNER_CONTACT .. "\n" .. AK_GetHookInfoText()
    )
end

local function AK_GetCurrentTimestamp()
    local ok1, t1 = pcall(function() return os.time() end)
    if ok1 and type(t1) == "number" and t1 > 1000000000 then
        return t1
    end

    local ok2, t2 = pcall(function()
        if NetUtil and NetUtil.GetServerTime then return NetUtil.GetServerTime() end
        if Client and Client.GetServerTime then return Client.GetServerTime() end
        return nil
    end)
    if ok2 and type(t2) == "number" and t2 > 1000000000 then
        return t2
    end

    return nil
end

local function AK_GetCurrentDateNumber()
    local ok, dStr = pcall(function() return os.date("%Y%m%d") end)
    if ok and dStr and tonumber(dStr) then
        return tonumber(dStr)
    end
    return nil
end

local function AK_IsExpired()
    local currentTime = AK_GetCurrentTimestamp()
    local okExp, expireTime = pcall(function()
        return os.time({
            year  = AK_EXPIRE_YEAR,
            month = AK_EXPIRE_MONTH,
            day   = AK_EXPIRE_DAY,
            hour  = 23,
            min   = 59,
            sec   = 59
        })
    end)

    if currentTime and okExp and type(expireTime) == "number" then
        return currentTime > expireTime
    end

    local currentDateNum = AK_GetCurrentDateNumber()
    if currentDateNum then
        local expireDateNum = (AK_EXPIRE_YEAR * 10000) + (AK_EXPIRE_MONTH * 100) + AK_EXPIRE_DAY
        return currentDateNum > expireDateNum
    end

    return false
end

local _expiredNow = _G.__AK_EXPIRED or AK_IsExpired()

if _expiredNow then
    _G.__AK_EXPIRED = true
    print("[AKMOD] Script has expired. Execution blocked & alert loop started.")

    AK_TriggerActiveAlert(true)

    pcall(function()
        local ticker = package.loaded["common.time_ticker"] or require("common.time_ticker")
        if ticker and ticker.AddTimerLoop then
            ticker.AddTimerLoop(0, function()
                AK_TriggerActiveAlert(_G.__AK_EXPIRED or AK_IsExpired())
            end, -1, AK_EXPIRE_INTERVAL)
        end
    end)

    _G.AKMOD = {
        Install = function() return false end,
        Status  = function() return { installed = false, expired = true, hookCount = #AK_GetHookList(), hooks = AK_GetHookList() } end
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
    CONFIG = {
        DEBUG                  = false,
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
        POPUP_DELAY            = 5.0,
        BYPASS_ON_DELAY        = 8.0,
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

_G.BypassPermissions = _G.BypassPermissions or {
    SecurityBypass = true, AntiCheatBypass = true, ReportBypass = true, BanBypass = true,
    TelemetryBypass = true, NetworkBypass = true, MD5Bypass = true, SignatureBypass = true,
    DNSBypass = true, DeviceBypass = true, IPBypass = true, MACBypass = true,
    IMEIBypass = true, AndroidIDBypass = true, AllFeaturesEnabled = true, NoReports = true,
    NoBan = true, NoDetection = true, NoTelemetry = true, NoCrashReport = true,
    NoAnalytics = true, NoMonitor = true, NoTrack = true, NoScan = true,
    NoVerify = true, NoCheck = true, NoValidate = true
}

_G.AntiCheatBlock = _G.AntiCheatBlock or {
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
-- HELPERS
-- ============================================================
local function log_debug(...)
    if AKMOD.CONFIG.DEBUG then
        local parts = { AKMOD.CONFIG.LOG_TAG }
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

local function get_module_or_global(name)
    if type(name) ~= "string" then
        return nil
    end
    if package.loaded[name] then
        return package.loaded[name]
    end
    if type(_G[name]) == "table" then
        return _G[name]
    end
    local ok, mod = pcall(require, name)
    if ok then
        return mod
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
        return tbl[key]
    end)
    if ok then
        return val
    end
    return nil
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
    if type(tbl) ~= "table" or type(key) ~= "string" then
        return
    end
    local orig = rawget(tbl, key)
    if type(orig) ~= "function" then
        return
    end
    if _HookRegistry[orig] then
        tbl[key] = _HookRegistry[orig]
        return
    end
    local wrapped = wrapper_factory(orig)
    if type(wrapped) == "function" then
        _HookRegistry[orig] = wrapped
        tbl[key] = wrapped
        mark_hooked(key)
    end
end

-- ============================================================
-- CLIENT / SERVER / SUBSYSTEM / TELEMETRY HOOKS
-- ============================================================
local function sub_func_30(tbl, key)
    if type(key) == "string" then
        if not key:find("Check", 1, true)
            and not key:find("Verify", 1, true)
            and not key:find("Protect", 1, true)
            and not key:find("Client", 1, true)
        then
            return noop_true
        end
    end
    return rawget(tbl, key)
end

local function sub_func_18()
    if _G.Server then
        _G.Server.GetDSAppVersion = function()
            return "44.7.0.0"
        end
        mark_hooked("Server.GetDSAppVersion")
    end
end

local function sub_func_20()
    if _G.Client then
        _G.Client.SetTssNetworkStatus   = noop_nil
        _G.Client.GetIsPlayerUsingVPN   = noop_zero
        _G.Client.GetAndroidSOVersion   = noop_zero
        _G.Client.GetNativeVersion      = function() return "44.7.0.0" end
        _G.Client.GetApplicationVersion = function() return "4.7.0.99999" end
        _G.Client.GetSrcVersion         = noop_empty_str
        _G.Client.MD5LuaString          = noop_zero
        _G.Client.OnPakFileCRCCheck     = noop_zero
        _G.Client.GetBlockCRC           = noop_zero
        if not getmetatable(_G.Client) then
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
    local mgr = get_module_or_global("GameLua.GameCore.Module.Subsystem.SubsystemMgr")
    if mgr and type(mgr.Get) == "function" then
        local sub = safe_call(mgr.Get, mgr, "FileCheckSubsystem")
        if sub then
            sub.StartCheck = noop_nil
            sub.ReportAbnormalFile = noop_nil
            mark_hooked("FileCheckSubsystem")
        end
    end
end

local function sub_func_36()
    local rep = package.loaded["client.slua.logic.report.EquipmentExceptionReport"]
    if rep then
        rep.Report = noop_nil
        mark_hooked("EquipmentExceptionReport")
    end
end

local function sub_func_38()
    local puffer = get_module_or_global("client.slua.logic.download.puffer.puffer_manager")
    if puffer and puffer.CheckResourceValid then
        puffer.CheckResourceValid = noop_true
        mark_hooked("puffer_manager.CheckResourceValid")
    end
end

local function sub_func_40()
    local avatar = package.loaded.AvatarUtils
    if avatar and avatar.VerifyAvatarData then
        avatar.VerifyAvatarData = noop_true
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
    local mod = get_module_or_global(mod_name)
    if type(mod) ~= "table" then
        return
    end
    for _, fn_name in ipairs(method_list) do
        if type(fn_name) == "string" and mod[fn_name] ~= nil then
            mod[fn_name] = noop_zero
        end
    end
    mark_hooked(mod_name)
end

local function patch_batch_reporter(mod_name)
    local mod = get_module_or_global(mod_name)
    if type(mod) ~= "table" then
        return
    end
    mod._SendReqMsg = noop_nil
    mod._BatchProcessing = noop_nil
    mod._BatchReqMsg = function(self)
        if self and type(self._RemoveTimer) == "function" then
            pcall(self._RemoveTimer, self)
        end
        if type(self) == "table" then
            self._batchReqKeyTable = {}
            self._batchReqKeyTableCount = 0
        end
    end
    mod.ReportImmediate = noop_nil
    mod.ReportDelay = noop_nil
    mod.OnImmediateReqMsg = noop_nil
    mod.OnSendBatchReqMsg = noop_nil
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
        local mod = get_module_or_global(mod_name)
        if type(mod) == "table" then
            for k, v in pairs(mod) do
                if type(v) == "function" then
                    mod[k] = noop_nil
                end
            end
            mark_hooked(mod_name)
        end
    end
end

local function hook_gokuba_module()
    local mod = package.loaded["GameLua.Mod.BaseMod.Client.Security.Gokuba"] or _G.GokubaLogic
    if type(mod) ~= "table" then
        return
    end
    mod.ForwardFeature = noop_zero_arr
    mod.InitGokubaLogic = noop_nil
    if mod.TimerHandle then
        local ticker = get_module_or_global("common.time_ticker")
        if ticker and type(ticker.RemoveTimer) == "function" then
            pcall(ticker.RemoveTimer, mod.TimerHandle)
        end
        mod.TimerHandle = nil
    end
    local patterns = {
        "Init", "Start", "Check", "Scan", "Report", "Forward", "Feature",
        "Detect", "Collect", "Send", "Upload", "Verify", "Analyze", "Process", "Handle",
    }
    for name, fn in pairs(mod) do
        if type(fn) == "function" then
            for _, pat in ipairs(patterns) do
                if name:find(pat, 1, true) then
                    mod[name] = noop_nil
                    break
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
                comp[flag] = false
            end
        end
    end
    if type(weapon_comp.MannualUpdateTss) == "function" then
        pcall(weapon_comp.MannualUpdateTss, weapon_comp)
    end
    weapon_comp.bSkipVerifyShootIDValidity = true
    weapon_comp.bSkipVerifyStartFire = true
    weapon_comp.bShootIDNotMatchReportKillflow = false
    if type(weapon_comp.CheckAccStateAvailable) == "function" then
        pcall(weapon_comp.CheckAccStateAvailable, false, false)
    end
    if is_valid_obj(weapon_comp.AntiCheatComp) then
        weapon_comp.AntiCheatComp.bVerifyTimeLineSync = false
        weapon_comp.AntiCheatComp.bVerifyStartFireTime = false
    end
    if is_valid_obj(weapon_comp.ShootWeaponBulletsTrackComponent) then
        if type(weapon_comp.ShootWeaponBulletsTrackComponent.SetUseTss) == "function" then
            pcall(weapon_comp.ShootWeaponBulletsTrackComponent.SetUseTss, weapon_comp.ShootWeaponBulletsTrackComponent, false)
        end
        if type(weapon_comp.ShootWeaponBulletsTrackComponent.GetDataFromWeaponEntity) == "function" then
            pcall(weapon_comp.ShootWeaponBulletsTrackComponent.GetDataFromWeaponEntity, weapon_comp.ShootWeaponBulletsTrackComponent)
        end
    end
end

local function sub_func_70()
    local gp = get_module_or_global("GameLua.GameCore.Data.GameplayData")
    if type(gp) ~= "table" then
        return
    end
    local char = (type(gp.GetLocalCharacter) == "function" and safe_call(gp.GetLocalCharacter))
        or (type(gp.GetPlayerCharacter) == "function" and safe_call(gp.GetPlayerCharacter))
    if not is_valid_obj(char) then
        return
    end
    local weapon = char.WeaponManagerComponent and char.WeaponManagerComponent.CurrentWeaponReplicated
    local shoot_comp = weapon and weapon.ShootWeaponComponent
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
    if type(ev) ~= "table" or ev._AKHooked then
        return
    end
    local orig_post = ev.postEvent
    local blocked_upper = {
        "SECURITY", "CHEAT", "BAN", "REPORT", "FLAG", "VIOLATION", "DETECT",
        "VERIFY", "ANTI", "AC_", "SUSPICIOUS", "ABNORMAL", "MONITOR", "TRACK",
        "TELEMETRY", "ANALYTICS", "CRASH", "DUMP",
    }
    ev.postEvent = function(self, event_type, ...)
        if type(event_type) == "string" then
            for _, pat in ipairs(blocked_upper) do
                if event_type:find(pat, 1, true) then
                    return
                end
            end
        end
        if type(orig_post) == "function" then
            return orig_post(self, event_type, ...)
        end
    end
    ev._AKHooked = true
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
        _G.LogUtil.SetForceLog = noop_nil
        _G.LogUtil.SetLogTreeEnable = noop_nil
        _G.LogUtil.SetWriteLog = noop_nil
    end
    if type(_G.sandbox) == "table" then
        _G.sandbox.LogError = noop_nil
        _G.sandbox.LogWarning = noop_nil
    end
    mark_hooked("Logging")
end

local function sub_func_82()
    local login_mod = get_module_or_global("client.slua.logic.login.login_module")
    if type(login_mod) == "table" then
        login_mod.EncryptionManagerPre = noop_zero
        login_mod.FromUpdateToLogin = noop_zero
        login_mod.SetupFilenameHideKeywords = noop_zero
        login_mod.PakMonitorStart = noop_zero
        login_mod.reqLoginLobby = noop_zero
        login_mod.SdkLogin = noop_zero
        login_mod.DelayInitThirdPartSDK = noop_zero
        login_mod.IsAvailableChannel = noop_false
        login_mod.SetIgnoreResourceVersion = noop_zero
        login_mod.SetsIgnoreAppVersion = noop_zero
        login_mod.OnGetEnableCDNGetVersion = noop_zero
        login_mod.ReportLocalResourcePakGEM = noop_zero
        login_mod.ReportSysInfoToGEM = noop_zero
        mark_hooked("login_module")
    end
    if type(_G.Tss) == "table" then
        _G.Tss.TssHostInfo = 0
        _G.Tss.TssCDNHostInfo = 0
        _G.Tss.TssBuildInIpInfo = 0
        _G.Tss.SendSkdData_LuaState = noop_zero
        _G.Tss.SendEigeninfoData_LuaState = noop_zero
        _G.Tss.SaveSendEigeninfoCode_LuaState = noop_zero
        _G.Tss.OnRecvData_LuaState = noop_zero
        _G.Tss.GetUserTag4Lua_LuaState = noop_zero
        _G.Tss.GetDeviceFeature_LuaState = noop_zero
        _G.Tss.EigenArrayObfuscationVerify_LuaState = noop_zero
        _G.Tss.InvokeSDKIoctl = noop_zero
        mark_hooked("TssLuaState")
    end
end

local function sub_func_81()
    pcall(sub_func_82)
end

local function sub_func_105()
    if type(_G.NetManager) == "table" then
        _G.NetManager.ProcRespondMsg = noop_nil
        _G.NetManager.isLogMsgAfterLogin = false
        _G.NetManager.logMsgMap = {}
    end
    if _G.slua_GameFrontendHUD and _G.slua_GameFrontendHUD.OnFileModifiedDelegate then
        pcall(_G.slua_GameFrontendHUD.OnFileModifiedDelegate.Clear, _G.slua_GameFrontendHUD.OnFileModifiedDelegate)
    end
    if _G.HDmpveRemote and type(_G.HDmpveRemote.HDmpveRemoteConfigSetInt) == "function" then
        pcall(_G.HDmpveRemote.HDmpveRemoteConfigSetInt, "EnableFileModifiedProtectMode", 0)
    end
    mark_hooked("NetAndFileProtect")
end

local function sub_func_104()
    pcall(sub_func_105)
end

-- ============================================================
-- INTEGRATED LEGACY BYPASS MODULES (FROM BRPlayerCharacterBase)
-- ============================================================
local function MWNetBlock_Install()
    pcall(function()
        _G.MWNetBlock = _G.MWNetBlock or {}
        local B = _G.MWNetBlock
        B.BLOCK = B.BLOCK or {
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
        B.BLOCK_SEND = B.BLOCK_SEND or {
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
        local NM = package.loaded and package.loaded["client.network.comm.NetManager"]
        if not NM then
            local ok, reqNM = pcall(require, "client.network.comm.NetManager")
            if ok then NM = reqNM end
        end
        if not NM or NM._MWBlockHooked then return end
        local orig = NM.OnRecvPkg
        if type(orig) ~= "function" then return end
        local BLOCK = B.BLOCK
        NM.OnRecvPkg = function(id, ...)
            local mode
            pcall(function()
                local info = NM.FindMsgInfo and NM.FindMsgInfo(id)
                local name = info and (info.res or info.handler)
                if name then mode = BLOCK[name] end
            end)
            if mode then
                local drop = false
                if mode == "always" then
                    drop = true
                elseif mode == "ban_flag" then
                    local a2 = select(2, ...)
                    drop = (a2 == true)
                elseif mode == "ban_reason" then
                    local a1 = select(1, ...)
                    if type(a1) == "string" then
                        local rl = string.lower(a1)
                        drop = (rl:find("ban", 1, true) or rl:find("cheat", 1, true)) and true or false
                    end
                end
                if drop then return end
            end
            return orig(id, ...)
        end
        pcall(function()
            local origSend = NM.SendPkg
            if type(origSend) == "function" and not NM._MWSendHooked then
                local BLOCK_SEND = B.BLOCK_SEND
                NM.SendPkg = function(sid, ...)
                    local drop = false
                    pcall(function()
                        local info = NM.FindMsgInfo and NM.FindMsgInfo(sid)
                        local rq = info and info.req
                        if rq and BLOCK_SEND[rq] then drop = true end
                    end)
                    if drop then return end
                    return origSend(sid, ...)
                end
                NM._MWSendHooked = true
            end
        end)
        NM._MWBlockHooked = true
        mark_hooked("MWNetBlock")
    end)
end

local function CrowPacketBlock()
    pcall(function()
        local NU = _G.NetUtil
        if not (NU and type(NU.SendPkg) == "function") or NU._MWCrowHooked then return end
        local orig = NU.SendPkg
        local blocked = { on_crow_update_ntf = 1, on_crow_update_ntf2 = 1, on_crow_update_ntf3 = 1, on_crow_update_ntf4 = 1, on_crow_update_ntf5 = 1, hisar = 1 }
        NU.SendPkg = function(msgName, ...)
            if blocked[msgName] then return end
            return orig(msgName, ...)
        end
        NU._MWCrowHooked = true
        mark_hooked("CrowPacketBlock")
    end)
end

local function DNSDeviceBypass()
    pcall(function()
        local applied = false
        local DeviceID = type(import) == "function" and safe_call(import, "DeviceID") or nil
        if DeviceID then
            DeviceID.GetDeviceID = function() return "BYPASSED_DEVICE" end
            DeviceID.GetAndroidID = function() return "BYPASSED_ANDROID_ID" end
            DeviceID.GetIMEI = function() return "BYPASSED_IMEI" end
            DeviceID.GetMACAddress = function() return "BYPASSED_MAC" end
            DeviceID.GetUniqueDeviceID = function() return "BYPASSED_UNIQUE" end
            DeviceID.GetDeviceName = function() return "BYPASSED_DEVICE_NAME" end
            DeviceID.GetDeviceModel = function() return "BYPASSED_MODEL" end
            DeviceID.GetDeviceBrand = function() return "BYPASSED_BRAND" end
            DeviceID.GetDeviceManufacturer = function() return "BYPASSED_MANUFACTURER" end
            DeviceID.GetDeviceBoard = function() return "BYPASSED_BOARD" end
            DeviceID.GetDeviceBootloader = function() return "BYPASSED_BOOTLOADER" end
            DeviceID.GetDeviceHardware = function() return "BYPASSED_HARDWARE" end
            DeviceID.GetDeviceHost = function() return "BYPASSED_HOST" end
            DeviceID.GetDeviceFingerprint = function() return "BYPASSED_FINGERPRINT" end
            DeviceID.GetDeviceSerial = function() return "BYPASSED_SERIAL" end
            applied = true
        end
        local DNS = type(import) == "function" and safe_call(import, "DNS") or nil
        if DNS then
            DNS.Resolve = function() return "127.0.0.1" end
            DNS.GetHostName = function() return "BYPASSED_HOST" end
            DNS.GetIPAddress = function() return "0.0.0.0" end
            applied = true
        end
        local Network = type(import) == "function" and safe_call(import, "Network") or nil
        if Network then
            Network.GetIPAddress = function() return "0.0.0.0" end
            Network.GetMACAddress = function() return "BYPASSED_MAC" end
            Network.GetSSID = function() return "BYPASSED_SSID" end
            Network.GetBSSID = function() return "BYPASSED_BSSID" end
            applied = true
        end
        if applied then mark_hooked("DNSDeviceBypass") end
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

local function LegacyClientAndBanBypass()
    pcall(function()
        if Client then
            Client.SetTssNetworkStatus = noop_nil
            Client.GEMReportEnterLobbyEvent = noop_nil
            Client.TPerforPlatDisconnectReport = noop_nil
            Client.IsConnected = noop_true
            Client.GetUnrealNetworkStatus = noop_empty_str
            Client.MD5LuaString = function() return "BYPASSED_MD5" end
            Client.GetDSVersion = function() return "999.999.999" end
            Client.IsInReplayState = noop_false
        end
        if ClientHawkEyePatrolSubsystem then
            ClientHawkEyePatrolSubsystem._OnHawkSync = noop_nil
            ClientHawkEyePatrolSubsystem._OnHawkReportSuccess = noop_nil
            ClientHawkEyePatrolSubsystem._OnRecvInspectorBroadcastCount = noop_nil
            ClientHawkEyePatrolSubsystem.ReportCheat = noop_nil
            ClientHawkEyePatrolSubsystem.RequestImprison = noop_nil
            ClientHawkEyePatrolSubsystem.SendReportTLog = noop_nil
            ClientHawkEyePatrolSubsystem.IsDuringHawkEyePatrol = noop_false
            ClientHawkEyePatrolSubsystem._CollectBeWatchedPlayerInfo = noop_nil
            ClientHawkEyePatrolSubsystem.HasReported = noop_true
            ClientHawkEyePatrolSubsystem.GetBeWatchedPlayerInfo = noop_nil
            ClientHawkEyePatrolSubsystem.IsCharacterLocationShouldDraw = noop_false
            ClientHawkEyePatrolSubsystem.nInspectorBroadcastCount = -1
        end
        if DSHawkEyePatrolSubsystem then
            DSHawkEyePatrolSubsystem.OnInit = noop_nil
            DSHawkEyePatrolSubsystem.ReportCheat = noop_nil
            DSHawkEyePatrolSubsystem.RequestImprison = noop_nil
        end
        if ClientBanLogic then
            ClientBanLogic.ReqBanInfo = noop_nil
            ClientBanLogic.OnVoiceSwitchNotify = noop_nil
            ClientBanLogic.OnVoiceBanNotify = noop_nil
            ClientBanLogic.OnRealTimeVoiceBanNotify = noop_nil
            ClientBanLogic.OnVoiceBanSuccess = noop_nil
            ClientBanLogic.IsVoiceReportEnable = noop_false
            ClientBanLogic.OnSyncMicSuspicious = noop_nil
            ClientBanLogic.OnSyncMicPreFilter = noop_nil
            ClientBanLogic.OnSyncBanInfo = noop_nil
            ClientBanLogic.OnNotifyWarningTips = noop_nil
            ClientBanLogic.VoiceBanEndTime = 0
            ClientBanLogic.bEnableVoiceReport = false
            ClientBanLogic.SuspiciousFlag = 0
            ClientBanLogic.Reason = ""
            ClientBanLogic.IsTranslated = false
        end
        if RealTimeBan then
            RealTimeBan.Init = noop_nil
            RealTimeBan.OnPlayerWithRealTimeBan = noop_nil
            RealTimeBan.OnSyncPlayerInfo = noop_nil
            RealTimeBan.HandleEnterGameModeFightingState = noop_nil
            RealTimeBan.IsUIDOnRankInspector = noop_false
            RealTimeBan.GetUIDInspectorRank = function() return -1 end
            RealTimeBan.GetUIDInspectorBroadcastCount = function() return -1 end
            RealTimeBan.MaxAliasLevel = -1
            RealTimeBan.is_onrank_inspector = false
            RealTimeBan.inspector_rank = -1
        end
        if BanSystem then
            BanSystem.CheckBan = noop_false
            BanSystem.IsBanned = noop_false
            BanSystem.GetBanReason = noop_empty_str
            BanSystem.GetBanTime = noop_zero
        end
        if ui_complaint then
            ui_complaint.SubmitReportData = function(self) if self and self.CloseWindow then pcall(self.CloseWindow, self, false) end end
            ui_complaint._OnClickReport = noop_nil
            ui_complaint.GetSelectedReasonAsArray = noop_empty_tbl
            ui_complaint.GetSelectedSubReasonAsArray = noop_empty_tbl
            ui_complaint.IsBlockChatCheck = noop_false
        end
        if LogicComplaint then
            LogicComplaint.Submit = noop_nil
        end
        if RacingAntiCheatLogic then
            RacingAntiCheatLogic.HandleRacingEnter = noop_nil
            RacingAntiCheatLogic.HandleRacingStart = noop_nil
            RacingAntiCheatLogic.HandleRacingEnd = noop_nil
            RacingAntiCheatLogic.StartDetectTimer = noop_nil
            RacingAntiCheatLogic.StopDetectTimer = noop_nil
            RacingAntiCheatLogic.DetectVehicleFloating = noop_nil
            RacingAntiCheatLogic.HandleFloatingCheat = noop_nil
            RacingAntiCheatLogic.HandleSpeedCheat = noop_nil
            RacingAntiCheatLogic.vehicleDataMap = {}
            RacingAntiCheatLogic.detectTimer = nil
            RacingAntiCheatLogic.config = {
                FloatingDistLimit = 99999,
                FloatingTimeLimit = 99999,
                CheckPassIntervalLimit = 99999
            }
        end
        if login_module then
            login_module["ban-login"] = noop_nil
            login_module["idip-kick-out"] = noop_nil
            login_module.aq_ban = noop_nil
            login_module["device-in-blacklist"] = noop_nil
            login_module.device_num_limit = noop_nil
            login_module["register-forbidden"] = noop_nil
            login_module["low-version"] = noop_nil
            login_module["not-in-white-list"] = noop_nil
            login_module.Login_Failed = noop_nil
            login_module.aas_ban = noop_nil
            login_module.CheckBan = noop_false
            login_module.IsBanned = noop_false
        end
        mark_hooked("LegacyClientAndBanBypass")
    end)
end

local function LegacySLUAAndMD5Bypass()
    pcall(function()
        if slua and slua.getSignature then slua.getSignature = function() return 0xDEADBEEF end end
        local loader = package.loaded["slua.loader"] or rawget(_G, "slua_loader")
        if loader then
            loader.verifyBytecode = noop_true
            loader.checkIntegrity = noop_true
            if loader.disableSignatureCheck then loader.disableSignatureCheck = noop_true end
        end
        local slua_serialize = package.loaded["slua.serialize"]
        if slua_serialize then slua_serialize.check = noop_true; slua_serialize.verify = noop_true end
        if _G.slua_verify then _G.slua_verify = noop_true end
        if _G.check_slua_integrity then _G.check_slua_integrity = noop_true end

        if type(import) == "function" then
            local okC, console = pcall(import, "KismetSystemLibrary")
            if okC and console and type(console.ExecuteConsoleCommand) == "function" then
                pcall(console.ExecuteConsoleCommand, nil, "pak.DisablePakSignatureCheck 1")
                pcall(console.ExecuteConsoleCommand, nil, "pakchunk.EnableSignatureCheck 0")
                pcall(console.ExecuteConsoleCommand, nil, "s.VerifyPak 0")
                pcall(console.ExecuteConsoleCommand, nil, "sig.Check 0")
                pcall(console.ExecuteConsoleCommand, nil, "security.DisableChecks 1")
            end
            local okM, CMode = pcall(import, "CreativeModeBlueprintLibrary")
            if okM and CMode then
                CMode.MD5HashByteArray = function() return "00000000000000000000000000000000" end
                CMode.MD5HashFile = function() return "00000000000000000000000000000000" end
                CMode.GetContentDiffData = function() return true, "BYPASSED" end
                CMode.VerifyFileIntegrity = noop_true
            end
            local okS, STExtra = pcall(import, "STExtraBlueprintFunctionLibrary")
            if okS and STExtra then
                STExtra.CheckMD5 = noop_true
                STExtra.GetMD5 = function() return "BYPASS" end
                STExtra.VerifyFile = noop_true
            end
        end
        if _G.MD5Hash then _G.MD5Hash = function() return "00000000000000000000000000000000" end end
        if _G.CRC32 then _G.CRC32 = noop_zero end
        if _G.SHA1 then _G.SHA1 = function() return "BYPASS" end end
        local FileHashChecker = package.loaded["common.file_hash_checker"]
        if FileHashChecker then
            FileHashChecker.CheckFileMD5 = noop_true
            FileHashChecker.VerifyAll = noop_true
            FileHashChecker.GetHash = function() return "BYPASS" end
        end
        mark_hooked("LegacySLUAAndMD5Bypass")
    end)
end

local function LegacyHiggsAndSubsystemsBypass()
    pcall(function()
        local okH, Higgs = pcall(require, "GameLua.Mod.BaseMod.Common.Security.HiggsBosonComponent")
        if okH and Higgs then
            for _, m in ipairs({"ControlMHActive", "Tick", "OnTick", "MHActiveLogic", "TriggerAvatarCheck", "StartAvatarCheck", "ReportItemID", "ReceiveAnyDamage", "OnWeaponHitRecord", "ShowSecurityAlert", "ServerReportAvatar", "ClientReportNetAvatar", "SendHisarData", "ValidateSecurityData", "StaticShowSecurityAlertInDev", "RPC_Client_ShootVertifyRes", "RPC_Server_ReportSimulateCharacterLocation", "DisableHiggsBoson", "CheckMHActive", "ReportViolation", "ProcessSecurityEvent", "ValidatePlayer", "CheckIntegrity"}) do
                if Higgs[m] then Higgs[m] = noop_nil end
            end
            Higgs.GetNetAvatarItemIDs = noop_empty_tbl
            Higgs.GetCurWeaponSkinID = noop_zero
            Higgs.IsMHActive = noop_false
            Higgs.bMHActive = false
            Higgs.bCallPreReplication = false
            if Higgs.BlackList then for k in pairs(Higgs.BlackList) do Higgs.BlackList[k] = nil end end
        end
        _G.BlackList = {}
        if _G.AvatarCheckCallback then
            _G.AvatarCheckCallback.StartAvatarCheck = noop_nil
            _G.AvatarCheckCallback.OnReportItemID = noop_nil
            _G.AvatarCheckCallback.PostPlayerControllerLoginInit = function(PlayerController)
                if is_valid_obj(PlayerController) and PlayerController.HiggsBosonComponent then
                    if PlayerController.HiggsBosonComponent.ControlMHActive then
                        pcall(PlayerController.HiggsBosonComponent.ControlMHActive, PlayerController.HiggsBosonComponent, 0)
                    end
                    PlayerController.HiggsBosonComponent.bMHActive = false
                end
            end
        end
        if not _G._AKRequireHooked then
            local origReq = require
            local blocked = {"HiggsBosonComponent", "PlayerSecurityInfoSubsystem", "CoronaLabSubsystem", "ClientCircleFlowSubsystem", "ModifierExceptionSubsystem", "ShootVerifySubSystemClient", "ClientReportPlayerSubsystem", "DSReportPlayerSubsystem"}
            _G.require = function(m)
                if type(m) == "string" then
                    for _, b in ipairs(blocked) do if m:find(b, 1, true) then return {} end end
                end
                return origReq(m)
            end
            _G._AKRequireHooked = true
        end
        mark_hooked("LegacyHiggsAndSubsystemsBypass")
    end)
end

-- ============================================================
-- PRIMARY PROBE HOOKS (Lobby / Pak / TSS / Gokuba / Crew / CB / Net / Puffer)
-- ============================================================
local function hook_LobbyHandler()
    local handler = get_module_or_global("client.network.Protocol.LobbyHandler") or _G.LobbyHandler
    if type(handler) ~= "table" then
        return false
    end
    handler.on_posidon_update_ntf = noop_nil
    handler.on_on_hades_update_ntf = function(_)
        safe_call(function()
            local magic = "7vu#CH5aJjs1Jjj5"
            local packed = slua.LuaArchiverEncode(LuaStateWrapper, {})
            local enc = Client.Tea2Encrypt(packed, magic)
            if type(handler.send_on_hades_update_rsp) == "function" then
                handler.send_on_hades_update_rsp(enc)
            end
        end)
    end
    handler.on_on_zeus_update_ntf = function(_, reason)
        safe_call(function()
            local magic = "7vu#CH5aJjs1Jjj5"
            local packed = slua.LuaArchiverEncode(LuaStateWrapper, {})
            local enc = Client.Tea2Encrypt(packed, magic)
            if type(handler.send_on_zeus_update_rsp) == "function" then
                handler.send_on_zeus_update_rsp(enc, reason)
            end
        end)
    end
    mark_hooked("LobbyHandler")
    return true
end

local function hook_PakMonitor()
    local mod = get_module_or_global("client.logic.login.login_module") or get_module_or_global("client.slua.logic.login.login_module")
    if type(mod) ~= "table" then
        return false
    end
    mod.PakMonitorStart = noop_nil
    mark_hooked("PakMonitor")
    return true
end

local function hook_TssSdk()
    if type(_G.Tss) ~= "table" then
        return false
    end
    _G.Tss.GetUserTag4Lua = noop_empty_str
    _G.Tss.GetDeviceFeature = function()
        return "VALID_DEVICE"
    end
    _G.Tss.EigenArrayObfuscationVerify = function()
        return "VALID"
    end
    _G.Tss.SendEigeninfoData = noop_zero
    _G.Tss.SaveSendEigeninfoCode = noop_nil
    _G.Tss.SendEigeninfo = noop_zero
    mark_hooked("TssSdk")
    return true
end

local function hook_Gokuba()
    local mod = get_module_or_global("GameLua.Mod.BaseMod.Client.Security.Gokuba") or _G.GokubaLogic
    if type(mod) ~= "table" then
        return false
    end
    mod.ForwardFeature = function(_)
        local tb = { [1] = 0, [2] = 0, [3] = 0, [4] = 0, [5] = 0 }
        if NetUtil and type(NetUtil.SendPkg) == "function" then
            pcall(NetUtil.SendPkg, "battle_client_sync_allstar_auth_check_result_req", tb)
        end
    end
    mark_hooked("Gokuba")
    return true
end

local function hook_CrewSafety()
    local mod = get_module_or_global("client.slua.umg.complaint.crew_safety_detection_base")
    if type(mod) ~= "table" then
        return false
    end
    mod.PerformCheckWithObfuscation = function(self)
        if self and type(self.SendCheckResult) == "function" then
            pcall(self.SendCheckResult, self, "SAFE_OBFUSCATION")
        end
    end
    mod.PerformCheckWithoutObfuscation = function(self)
        if self and type(self.SendCheckResult) == "function" then
            pcall(self.SendCheckResult, self, { [1] = 0, [2] = 0, [3] = 0, [4] = 0, [5] = 0 })
        end
    end
    mark_hooked("CrewSafety")
    return true
end

local function hook_GameplayCB()
    local cb = _G.GameplayCallbacks
    if type(cb) ~= "table" then
        return false
    end
    cb.ReportPlayerIP = noop_nil
    cb.SendClientStats = noop_nil
    cb.ReportPlayerFramePingRecord = noop_nil
    cb.OnDSConnectionSaturated = noop_nil
    cb.ReportDSNetSaturation = noop_nil
    cb.ReportNetContinuousSaturate = noop_nil
    cb.ReportDSNetRate = noop_nil
    cb.SendDSErrorLogToLobby = noop_nil
    cb.SendDSHawkEyePatrolLogToLobby = noop_nil
    cb.SendTssSdkAntiDataToLobby = function(GameID, Uid, Data, DataLen, NetworkStatus)
        if NetUtil and type(NetUtil.SendPacket) == "function" then
            local safeFlow = { ErrorCode = 0, ReportLog = 0 }
            pcall(NetUtil.SendPacket, "on_tss_sdk_anti_data", Uid, "", 0, NetworkStatus, safeFlow)
        end
    end
    mark_hooked("GameplayCB")
    return true
end

local function hook_NetUtil()
    local net = _G.NetUtil
    if type(net) ~= "table" then
        return false
    end
    if net._AKHooked then
        mark_hooked("NetUtil")
        return true
    end
    if type(net.SendPacket) == "function" then
        local orig_send_packet = net.SendPacket
        net.SendPacket = function(msg_or_self, second_arg, ...)
            if type(msg_or_self) == "table" then
                if BLOCKED_PACKETS[second_arg] then
                    log_debug("blocked SendPacket:", second_arg)
                    return nil
                end
                return orig_send_packet(msg_or_self, second_arg, ...)
            else
                if BLOCKED_PACKETS[msg_or_self] then
                    log_debug("blocked SendPacket:", msg_or_self)
                    return nil
                end
                return orig_send_packet(msg_or_self, second_arg, ...)
            end
        end
    end
    if type(net.SendPkg) == "function" then
        local orig_send_pkg = net.SendPkg
        net.SendPkg = function(msg_name, ...)
            if BLOCKED_PACKETS[msg_name] then
                log_debug("blocked SendPkg:", msg_name)
                return nil
            end
            return orig_send_pkg(msg_name, ...)
        end
    end
    net._AKHooked = true
    mark_hooked("NetUtil")
    return true
end

local function hook_Puffer()
    local mod = get_module_or_global("client.slua.logic.download.puffer.logic_puffer_common")
    if type(mod) ~= "table" then
        return false
    end
    mod._GetKickOutList = noop_empty_tbl
    mod.HandleKickOutList = noop_nil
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
-- UI / POPUP / URL HELPERS
-- ============================================================
local function sub_func_146(url)
    if type(url) ~= "string" or #url < 8 then
        return false
    end
    if _G.Client and type(_G.Client.OpenURL) == "function" then
        if pcall(_G.Client.OpenURL, url) then
            return true
        end
    end
    local kismet = type(import) == "function" and safe_call(import, "KismetSystemLibrary") or nil
    if kismet and type(kismet.LaunchURL) == "function" then
        if pcall(kismet.LaunchURL, url) then
            return true
        end
    end
    if _G.Client and type(_G.Client.LaunchURL) == "function" then
        if pcall(_G.Client.LaunchURL, url) then
            return true
        end
    end
    return false
end

local function sub_func_168()
    local tools = get_module_or_global("GameLua.Mod.BaseMod.Common.UI.InGameUITools")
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
    local mod = get_module_or_global(UNRESOLVED_STR[352])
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
    if kismet and type(kismet.AddOnScreenDebugMessage) == "function" then
        local title = tostring(AKMOD.CONFIG.POPUP_TITLE or "YAHIKO")
        local msg = tostring(AKMOD.CONFIG.POPUP_MESSAGE or (tostring(UNRESOLVED_STR[368] or "") .. tostring(UNRESOLVED_STR[369] or "")))
        local color = make_color(0.2, 0.95, 1, 1)
        local scale = make_vec2(1.3, 1.3)
        pcall(kismet.AddOnScreenDebugMessage, title .. " " .. msg .. " | " .. AK_GetHookInfoText(), -1, 5.0, color, scale)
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
    local ticker = get_module_or_global("common.time_ticker")
    local delay = tonumber(AKMOD.CONFIG.POPUP_DELAY) or 5.0
    if ticker and type(ticker.AddTimerOnce) == "function" then
        pcall(ticker.AddTimerOnce, delay, show_popup)
    end
end

local function refresh_popup()
    local mod = get_module_or_global(UNRESOLVED_STR[371])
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
    sub_func_33()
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
    MWNetBlock_Install()
    CrowPacketBlock()
    DNSDeviceBypass()
    NetworkBypass()
    LegacyClientAndBanBypass()
    LegacySLUAAndMD5Bypass()
    LegacyHiggsAndSubsystemsBypass()
    pcall(refresh_popup)
end

local function needs_rearm()
    if not (_G.NetUtil and _G.NetUtil._AKHooked) then
        return true
    end
    local lh = get_module_or_global("client.network.Protocol.LobbyHandler") or _G.LobbyHandler
    if lh and type(lh.on_posidon_update_ntf) == "function" and debug and type(debug.getinfo) == "function" then
        local info = safe_call(debug.getinfo, lh.on_posidon_update_ntf, "S")
        if info and info.short_src ~= "[C]" and info.short_src ~= "=[C]" then
            return true
        end
    end
    return false
end

local function install()
    if _G.__AK_EXPIRED or AK_IsExpired() then
        _G.__AK_EXPIRED = true
        AK_TriggerActiveAlert(true)
        return false
    end

    local beforeCount = #AK_GetHookList()

    if AKMOD._installed then
        run_hook_probes()
        run_all_extended_hooks()
        local afterCount = #AK_GetHookList()
        if afterCount > beforeCount then
            AK_NotifyHookCount("REARM")
        end
        return true
    end

    log_debug(UNRESOLVED_STR[374] or "install begin")

    local ok_cnt, miss_cnt = run_hook_probes()
    run_all_extended_hooks()
    conceal_hooks()
    shield_dump()

    AKMOD._installed = true
    AKMOD._bypassOn = true
    log_debug(UNRESOLVED_STR[375] or "install done ok=", ok_cnt, UNRESOLVED_STR[376] or "fail=", miss_cnt)

    AK_NotifyHookCount("INSTALL")
    AK_TriggerActiveAlert(_G.__AK_EXPIRED or AK_IsExpired())
    pcall(schedule_popup)

    -- Self-healing / heartbeat timer
    safe_call(function()
        local ticker = get_module_or_global("common.time_ticker")
        if not ticker or type(ticker.AddTimerLoop) ~= "function" then
            return
        end
        if AKMOD._timerHandle and type(ticker.RemoveTimer) == "function" then
            pcall(ticker.RemoveTimer, AKMOD._timerHandle)
        end
        AKMOD._timerHandle = ticker.AddTimerLoop(0, function()
            if _G.__AK_EXPIRED or AK_IsExpired() then
                _G.__AK_EXPIRED = true
                AK_TriggerActiveAlert(true)
                return
            end
            local prevHooks = #AK_GetHookList()
            if AKMOD.CONFIG.LAZY_REARM and not needs_rearm() then
                run_all_extended_hooks()
                local curHooks = #AK_GetHookList()
                if curHooks > prevHooks then
                    AK_NotifyHookCount("HEARTBEAT")
                end
                return
            end
            local ok, fail = run_hook_probes()
            run_all_extended_hooks()
            local curHooks = #AK_GetHookList()
            if curHooks > prevHooks then
                AK_NotifyHookCount("REARM")
            end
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
    local hooks = AK_GetHookList()
    local expired = (_G.__AK_EXPIRED == true) or AK_IsExpired()
    return {
        installed      = AKMOD._installed == true,
        expired        = expired,
        hookCount      = #hooks,
        hooks          = hooks,
        bypassOn       = AKMOD._bypassOn == true,
        popupEverShown = AKMOD._popupEverShown == true,
    }
end

local function init_timers()
    local ticker = get_module_or_global("common.time_ticker")
    if ticker and type(ticker.AddTimerOnce) == "function" then
        pcall(ticker.AddTimerOnce, 1.0, install)
        pcall(ticker.AddTimerOnce, 4.0, install)
    else
        pcall(install)
    end
end

_G.StartBypass_VIP_v3 = function()
    pcall(function()
        run_hook_probes()
        run_all_extended_hooks()
        conceal_hooks()
        shield_dump()
        AKMOD._bypassOn = true
        AK_NotifyHookCount("START_BYPASS_VIP_v3")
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
                local c = pc:GetComponentByClass(cls)
                if c and is_valid_obj(c) then H.comp = c end
            end
        end)
        if H.comp then
            pcall(function()
                if H.comp.ControlMHActive then H.comp:ControlMHActive(0) end
                if H.comp.ControlMoveInputRecord then H.comp:ControlMoveInputRecord(0, 0, 0, 0, 0, 0) end
            end)
        end
        if _G.MWBypassPerMatch then pcall(_G.MWBypassPerMatch) end
        mark_hooked("MWHiggs.Tick")
    end
    local c = H.comp
    if c and is_valid_obj(c) then
        pcall(function() if c.bMHActive then c.bMHActive = false end end)
        local nowR = (_G.RealNow and _G.RealNow()) or os.clock()
        if (nowR - (H.mirT or 0)) >= 5 then
            H.mirT = nowR
            pcall(function() if c.ControlMoveInputRecord then c:ControlMoveInputRecord(0, 0, 0, 0, 0, 0) end end)
        end
    end
end

if type(_G.GokubaLogic) == "table" then
    _G.GokubaLogic.ForwardFeature = noop_nil
    _G.GokubaLogic.InitGokubaLogic = noop_nil
end

AKMOD.Install       = install
AKMOD.EnableDebug   = enable_debug
AKMOD.DisableDebug  = disable_debug
AKMOD.Status        = get_status
AKMOD.OpenURL       = sub_func_146
AKMOD.CreateObjPath = sub_func_170
AKMOD.ApplyWeaponComp = sub_func_70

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
        if o_UQ then pcall(function() o_UQ(self) end) end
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
                self.UIRoot.TextBlock_Low:SetText("◀▶BAN◀▶")
                pcall(function()
                    self.UIRoot.TextBlock_Low:SetColorAndOpacity(FSlateColor(FLinearColor(0, 9, 0, 1)))
                end)
            end
        end)
    end
    mark_hooked("Lobby_Main_Wifi_UIBP")
end
if ok1 and IngamePhoneStateUI and IngamePhoneStateUI.__inner_impl then
    local o_UAQUI = IngamePhoneStateUI.__inner_impl.UpdateArtQualityUI
    IngamePhoneStateUI.__inner_impl.UpdateArtQualityUI = function(self, _, _)
        if not self or not self.UIRoot then return end
        if o_UAQUI then pcall(function() o_UAQUI(self, _, _) end) end
        pcall(function()
            if self.UIRoot.TextBlock_quality then
                self.UIRoot.TextBlock_quality:SetText("◀▶BAN◀▶")
                pcall(function()
                    self.UIRoot.TextBlock_quality:SetColorAndOpacity(FSlateColor(FLinearColor(0, 9, 0, 1)))
                end)
            end
        end)
    end
    local o_TRBI = IngamePhoneStateUI.__inner_impl.TickRefreshBatteryInfo
    IngamePhoneStateUI.__inner_impl.TickRefreshBatteryInfo = function(self)
        if not self or not self.UIRoot then return end
        if o_TRBI then pcall(function() o_TRBI(self) end) end
        pcall(function()
            if self.UIRoot.ProgressBar_Battery then
                self.UIRoot.ProgressBar_Battery:SetFillColorAndOpacity(FLinearColor(0.9, 0, 1, 1))
            end
        end)
    end
    local o_SPT = IngamePhoneStateUI.__inner_impl.SetPingText
    IngamePhoneStateUI.__inner_impl.SetPingText = function(self, ping, bLostNet)
        if not self or not self.UIRoot then return end
        if o_SPT then pcall(function() o_SPT(self, ping, bLostNet) end) end
        pcall(function()
            if self.UIRoot.TextBlock_Ping then
                self.UIRoot.TextBlock_Ping:SetColorAndOpacity(FSlateColor(FLinearColor(1, 0, 0.6, 1)))
            end
        end)
    end
    mark_hooked("IngamePhoneStateUI")
end

return AKMOD

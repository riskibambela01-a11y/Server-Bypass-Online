--[[
============================================================
  AKMOD SECURITY LAYER v2 + EXTENDED MODULES (Merged)
  - Expiration check + active status alert + looping expired popup
  - Lobby / Pak / TSS / Gokuba / CrewSafety / Puffer / Net hooks
  - Extended subsystem, telemetry, log & UI helpers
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

local function AK_FormatExpireDate()
    return string.format("%04d-%02d-%02d", AK_EXPIRE_YEAR, AK_EXPIRE_MONTH, AK_EXPIRE_DAY)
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
    print("[AKMOD][POPUP] " .. tostring(title) .. " | " .. tostring(msg))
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
        "BYPASS   \nStatus: ON\nMasa aktif s/d: " .. AK_FormatExpireDate() .. "\nOwner: " .. AK_OWNER_CONTACT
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

    return true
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
        Status  = function() return { installed = false, expired = true } end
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
        if not key:find("Check")
            and not key:find("Verify")
            and not key:find("Protect")
            and not key:find("Client")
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
        setmetatable(_G.Client, { __index = sub_func_30 })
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
                if name:find(pat) then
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
    if type(ev) ~= "table" then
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
        pcall(kismet.AddOnScreenDebugMessage, title .. " " .. msg, -1, 5.0, color, scale)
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

    if AKMOD._installed then
        run_hook_probes()
        return true
    end

    log_debug(UNRESOLVED_STR[374] or "install begin")

    local ok_cnt, miss_cnt = run_hook_probes()
    run_all_extended_hooks()
    conceal_hooks()
    shield_dump()

    AKMOD._installed = true
    log_debug(UNRESOLVED_STR[375] or "install done ok=", ok_cnt, UNRESOLVED_STR[376] or "fail=", miss_cnt)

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
    local expired = (_G.__AK_EXPIRED == true) or AK_IsExpired()
    return {
        installed      = AKMOD._installed == true,
        expired        = expired,
        hookCount      = count,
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



-- GOKUBA UI CUSTOMIZATION ONLY
-- Standalone UI patch: no bypass, security, or gameplay hooks.
-- Load this after the game Lua environment is initialized.
-- ============================================================

local unpack_fn = table.unpack or unpack
local function pack(...)
    return { n = select('#', ...), ... }
end

local function safe_call(fn, ...)
    if type(fn) ~= "function" then return false end
    local args = pack(...)
    local ok, result = pcall(function()
        return pack(fn(unpack_fn(args, 1, args.n)))
    end)
    if not ok then return false end
    return true, result
end

local function make_linear(r, g, b, a)
    local ok, value = pcall(function() return FLinearColor(r, g, b, a) end)
    if ok then return value end
    return nil
end

local function make_slate(r, g, b, a)
    local linear = make_linear(r, g, b, a)
    if not linear then return nil end
    local ok, value = pcall(function() return FSlateColor(linear) end)
    if ok then return value end
    return nil
end

local YELLOW = make_slate(1, 1, 0, 1)
local GREEN  = make_slate(0, 1, 0, 1)
local PINK   = make_slate(1, 0, 0.6, 1)
local PURPLE = make_linear(0.9, 0, 1, 1)

local function set_text(widget, value)
    if not widget then return end
    safe_call(function() widget:SetText(value) end)
end

local function set_color(widget, color)
    if not widget or not color then return end
    safe_call(function() widget:SetColorAndOpacity(color) end)
end

local function install_method(impl, method_name, marker, after_call)
    if type(impl) ~= "table" or type(impl[method_name]) ~= "function" then
        return false
    end
    if impl[marker] then return true end

    local original = impl[method_name]
    impl[marker] = true
    impl[method_name] = function(self, ...)
        -- Always let the game's original UI method run, even before UIRoot exists.
        local args = pack(...)
        local result = pack(original(self, unpack_fn(args, 1, args.n)))
        pcall(function() after_call(self, unpack_fn(args, 1, args.n)) end)
        return unpack_fn(result, 1, result.n)
    end
    return true
end

local function install_ui_hooks()
    local installed_any = false

    local ok_wifi, wifi = pcall(require, "client.slua.umg.lobby.Main.Lobby_Main_Wifi_UIBP")
    if ok_wifi and wifi and type(wifi.__inner_impl) == "table" then
        installed_any = install_method(
            wifi.__inner_impl,
            "UpdateQuality",
            "__GokubaUI_UpdateQualityInstalled",
            function(self)
                local root = self and self.UIRoot
                if not root then return end
                pcall(function()
                    if root.WidgetSwitcher_Quality then
                        root.WidgetSwitcher_Quality:SetActiveWidgetIndex(0)
                    end
                end)
                set_text(root.TextBlock_High, "Telegram @riskibambela")
                set_color(root.TextBlock_High, YELLOW)
                set_text(root.TextBlock_Low, "◀▶DRAGON◀▶")
                set_color(root.TextBlock_Low, GREEN)
            end
        ) or installed_any
    end

    local ok_phone, phone = pcall(require, "GameLua.Mod.Library.Client.UI.IngamePhoneStateUI")
    if ok_phone and phone and type(phone.__inner_impl) == "table" then
        local impl = phone.__inner_impl
        installed_any = install_method(
            impl, "UpdateArtQualityUI", "__GokubaUI_UpdateArtQualityInstalled",
            function(self)
                local root = self and self.UIRoot
                if root then
                    set_text(root.TextBlock_quality, "◀▶DRAGON◀▶")
                    set_color(root.TextBlock_quality, GREEN)
                end
            end
        ) or installed_any

        installed_any = install_method(
            impl, "TickRefreshBatteryInfo", "__GokubaUI_BatteryInstalled",
            function(self)
                local root = self and self.UIRoot
                if root and root.ProgressBar_Battery and PURPLE then
                    safe_call(function() root.ProgressBar_Battery:SetFillColorAndOpacity(PURPLE) end)
                end
            end
        ) or installed_any

        installed_any = install_method(
            impl, "SetPingText", "__GokubaUI_PingInstalled",
            function(self)
                local root = self and self.UIRoot
                if root then set_color(root.TextBlock_Ping, PINK) end
            end
        ) or installed_any
    end

    return installed_any
end

local WATERMARK_TEXT = "Telegram @riskibambela"
local function watermark_enabled()
    local cfg = _G.rizky_Config
    if type(cfg) == "table" and type(cfg.Get) == "function" then
        local ok, value = pcall(cfg.Get, "WATERMARK", nil)
        if ok and value ~= nil then return value == 1 or value == true end
    end
    return true
end

local function apply_watermark(widget, visibility)
    if not widget then return end
    if not watermark_enabled() then
        if visibility then safe_call(function() widget:SetWidgetVisibility(visibility.Collapsed) end) end
        return
    end

    if visibility then
        safe_call(function() widget:SetWidgetVisibility(visibility.SelfHitTestInvisible) end)
    end
    set_text(widget, WATERMARK_TEXT)
    set_color(widget, YELLOW)

    safe_call(function()
        if type(FVector2D) == "function" and widget.SetRenderScale then
            widget:SetRenderScale(FVector2D(1, 1))
        end
        local font = widget.Font
        if font then
            font.Size = 12.5
            if widget.SetFont then widget:SetFont(font) end
        end
        local justify = import("ETextJustify")
        if justify and widget.SetJustification then
            widget:SetJustification(justify.Right)
        end
    end)
end

local function hide_widget(widget, visibility)
    if not widget then return end
    if visibility then safe_call(function() widget:SetWidgetVisibility(visibility.Collapsed) end) end
    safe_call(function() widget:SetRenderOpacity(0) end)
end

local function apply_watermark_ui()
    local visibility = nil
    pcall(function()
        visibility = (UEnums and UEnums.ESlateVisibility) or _G.ESlateVisibility
    end)
    if not visibility then return end

    local ok_tools, tools = pcall(require, "GameLua.Mod.BaseMod.Common.UI.InGameUITools")
    if ok_tools and tools and type(tools.GetMainControlBaseUI) == "function" then
        local ok_main, main = pcall(tools.GetMainControlBaseUI)
        if ok_main and main then
            hide_widget(main.TextBlock_BID, visibility)
            apply_watermark(main.TextBlock_Hour, visibility)
        end
    end

    pcall(function()
        if UIManager and UIManager.UI_Config_InGame and
           UIManager.UI_Config_InGame.BIDHourUI and UIManager.GetUI then
            local ui = UIManager.GetUI(UIManager.UI_Config_InGame.BIDHourUI)
            if ui and ui.UIRoot then
                hide_widget(ui.UIRoot.TextBlock_BID, visibility)
                apply_watermark(ui.UIRoot.TextBlock_Hour, visibility)
            end
        end
    end)
end

local phone_text = "WeWeLola"
_G.PhoneStateTextChanger = {
    SetText = function(value)
        if value == nil then return end
        phone_text = tostring(value)
        pcall(function()
            local tools = require("GameLua.Mod.BaseMod.Common.UI.InGameUITools")
            local main = tools and tools.GetMainControlBaseUI and tools.GetMainControlBaseUI()
            if main and main.TextBlock_Hour then set_text(main.TextBlock_Hour, phone_text) end
        end)
    end,
    GetText = function() return phone_text end,
}

local function ui_install_tick()
    -- Hook installation is lightweight and only needs a slower retry cadence.
    pcall(install_ui_hooks)
end

local function watermark_tick()
    -- The game refreshes the native clock label periodically. Re-apply the
    -- watermark more frequently so the native text cannot visibly flash through.
    pcall(apply_watermark_ui)
end

-- Retry hook installation at a low frequency; refresh only the watermark more
-- frequently to avoid the one-second collision with the game's clock update.
local ticker = _G.Mytimer_ticker
local timer_started = false
if ticker and type(ticker.AddTimerLoop) == "function" then
    local ok_install = pcall(ticker.AddTimerLoop, 1, ui_install_tick, -1, 1)
    local ok_watermark = pcall(ticker.AddTimerLoop, 0.15, watermark_tick, -1, 1)
    timer_started = ok_install or ok_watermark
end
if not timer_started then
    local ok_timer, timer = pcall(require, "common.time_ticker")
    if ok_timer and timer and type(timer.AddTimerLoop) == "function" then
        pcall(timer.AddTimerLoop, 1, ui_install_tick, -1, 1)
        pcall(timer.AddTimerLoop, 0.15, watermark_tick, -1, 1)
    end
end

-- Apply immediately as well; periodic callbacks handle late-loaded/recreated UI.
ui_install_tick()
watermark_tick()

return AKMOD

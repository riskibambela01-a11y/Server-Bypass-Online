-- Versi lengkap script Lua yang telah dirapikan dan dibersihkan dari fungsi watermark Telegram @riskibambela (Lua 5.3)

local R6GAMING = _G.R6GAMING or {}
_G.R6GAMING = R6GAMING

R6GAMING.CONFIG = R6GAMING.CONFIG or {
  DEBUG = false,
  HEARTBEAT_SEC = 10.0,
  LAZY_REARM = true,
  LOG_TAG = "[R6GAMING]",
  BEGIN_LOG_PATH = "/storage/emulated/0/Android/data/com.tencent.ig/files/R6GAMING/beginlog.c",
}

R6GAMING._hooked = R6GAMING._hooked or {}
R6GAMING._popupEverShown = _G.__R6GAMING_POPUP_EVER_SHOWN or false

local function log(...)
  if not R6GAMING.CONFIG.DEBUG then
    return
  end
  local parts = { R6GAMING.CONFIG.LOG_TAG }
  for i = 1, select("#", ...) do
    parts[#parts + 1] = tostring(select(i, ...))
  end
  print(table.concat(parts, " "))
end

local function appendBeginLog(tag, message)
  pcall(function()
    if type(io) ~= "table" or type(io.open) ~= "function" then
      return
    end
    local file = io.open(R6GAMING.CONFIG.BEGIN_LOG_PATH, "a+")
    if not file then
      return
    end
    local timestamp = (type(os) == "table" and type(os.date) == "function")
      and os.date("%Y-%m-%d %H:%M:%S")
      or "NO_DATE"
    file:write(string.format("[%s] [%s] %s\n", timestamp, tostring(tag), tostring(message)))
    file:flush()
    file:close()
  end)
end

local function safe(fn, ...)
  if type(fn) ~= "function" then
    return nil
  end
  local ok, result = pcall(fn, ...)
  if not ok then
    log("safe() failed:", tostring(result))
    return nil
  end
  return result
end

local function runWithTrace(fn, tag)
  if type(fn) ~= "function" then
    return false, "fn is not a function"
  end
  local ok, err = xpcall(fn, function(e)
    local trace = (type(debug) == "table" and type(debug.traceback) == "function")
      and debug.traceback(tostring(e), 2)
      or tostring(e)
    appendBeginLog(tag or "ERR", trace)
    log("trace error:", trace)
    return trace
  end)
  return ok, err
end

local function getModule(path)
  if type(package) == "table" and type(package.loaded) == "table" and package.loaded[path] ~= nil then
    return package.loaded[path]
  end
  if type(_G[path]) == "table" then
    return _G[path]
  end
  if type(require) == "function" then
    local ok, mod = pcall(require, path)
    if ok and mod ~= nil then
      return mod
    end
  end
  return nil
end

local function markHooked(name)
  R6GAMING._hooked[name] = true
end

local function createNoopProxy(defaultReturn)
  return setmetatable({}, {
    __index = function()
      return function()
        return defaultReturn
      end
    end,
    __call = function()
      return defaultReturn
    end,
  })
end

local function disableModuleMethods(path, funcNames)
  pcall(function()
    local mod = getModule(path)
    if type(mod) == "table" then
      for _, name in ipairs(funcNames) do
        mod[name] = function()
          return 0
        end
      end
    end
  end)
end

local function applyClientVersionAndChecks()
  pcall(function()
    if type(Server) == "table" then
      function Server.GetDSAppVersion()
        return "44.7.0.0"
      end
    end
  end)

  pcall(function()
    if type(Client) == "table" then
      function Client.SetTssNetworkStatus() end
      function Client.GetIsPlayerUsingVPN() return 0 end
      function Client.GetAndroidSOVersion() return 0 end
      function Client.GetNativeVersion() return "44.7.0.0" end
      function Client.GetApplicationVersion() return "4.7.0.99999" end
      function Client.GetSrcVersion() return "" end
      function Client.MD5LuaString() return 0 end
      function Client.OnPakFileCRCCheck() return 0 end
      function Client.GetBlockCRC() return 0 end

      setmetatable(Client, {
        __index = function(tbl, key)
          if type(key) == "string" and (
            key:find("Check", 1, true)
            or key:find("Verify", 1, true)
            or key:find("Protect", 1, true)
            or key:find("Client", 1, true)
          ) then
            return function()
              return true
            end
          end
          return rawget(tbl, key)
        end,
      })
    end

    if _G.Tss or _G.TSSSystem then
      _G.Tss = createNoopProxy(0)
    end
    if _G.Higgs or _G.HiggsSDK then
      _G.Higgs = createNoopProxy(0)
    end
  end)
end

local function applySubsystemGuards()
  pcall(function()
    local subsystemMgr = getModule("GameLua.GameCore.Module.Subsystem.SubsystemMgr")
    if subsystemMgr and type(subsystemMgr.Get) == "function" then
      local fileCheck = subsystemMgr:Get("FileCheckSubsystem")
      if type(fileCheck) == "table" then
        fileCheck.StartCheck = function() end
        fileCheck.ReportAbnormalFile = function() end
      end
    end
  end)

  pcall(function()
    local report = getModule("client.slua.logic.report.EquipmentExceptionReport")
    if type(report) == "table" then
      report.Report = function() end
    end
  end)

  pcall(function()
    local puffer = getModule("client.slua.logic.download.puffer.puffer_manager")
    if type(puffer) == "table" and puffer.CheckResourceValid then
      puffer.CheckResourceValid = function()
        return true
      end
    end
  end)

  pcall(function()
    local avatarUtils = getModule("AvatarUtils")
    if type(avatarUtils) == "table" and avatarUtils.VerifyAvatarData then
      avatarUtils.VerifyAvatarData = function()
        return true
      end
    end
  end)
end

local function applyBatchBypass()
  local function patchBatch(path)
    local mod = getModule(path)
    if type(mod) ~= "table" then
      return
    end
    mod._SendReqMsg = function() end
    mod._BatchProcessing = function() end
    mod._BatchReqMsg = function(self)
      if type(self) == "table" then
        if type(self._RemoveTimer) == "function" then
          pcall(self._RemoveTimer, self)
        end
        self._batchReqKeyTable = {}
        self._batchReqKeyTableCount = 0
      end
    end
    mod.ReportImmediate = function() end
    mod.ReportDelay = function()
      return nil
    end
    mod.OnImmediateReqMsg = function() end
    mod.OnSendBatchReqMsg = function() end
  end

  patchBatch("client.slua.data.BasicData.BaseClass.BasicDataBatchClass")
  patchBatch("client.slua.data.BasicData.BaseClass.BasicDataReport")
end

local function applyReportGuards()
  local paths = {
    "client.slua.logic.report.ClientToolsReport",
    "client.slua.logic.report.ToolReportUtil",
    "client.slua.logic.report.ReportPlatformCrashKit",
    "client.slua.data.BasicData.BasicDataTLogReport",
  }
  for _, path in ipairs(paths) do
    local mod = getModule(path)
    if type(mod) == "table" then
      for key, value in pairs(mod) do
        if type(value) == "function" then
          mod[key] = function() end
        end
      end
    end
  end
end

local function applyGokubaGuards()
  pcall(function()
    local mod = getModule("GameLua.Mod.BaseMod.Client.Security.Gokuba")
    if type(mod) == "table" then
      mod.ForwardFeature = function()
        return { 0, 0, 0, 0, 0 }
      end
      mod.InitGokubaLogic = function() end
      if mod.TimerHandle then
        local ticker = getModule("common.time_ticker")
        if ticker and type(ticker.RemoveTimer) == "function" then
          pcall(ticker.RemoveTimer, mod.TimerHandle)
        end
        mod.TimerHandle = nil
      end
      for name, fn in pairs(mod) do
        if type(fn) == "function" and (
          name:find("Init", 1, true)
          or name:find("Start", 1, true)
          or name:find("Check", 1, true)
          or name:find("Scan", 1, true)
          or name:find("Report", 1, true)
          or name:find("Forward", 1, true)
          or name:find("Feature", 1, true)
          or name:find("Detect", 1, true)
          or name:find("Collect", 1, true)
          or name:find("Send", 1, true)
          or name:find("Upload", 1, true)
          or name:find("Verify", 1, true)
          or name:find("Analyze", 1, true)
          or name:find("Process", 1, true)
          or name:find("Handle", 1, true)
        ) then
          mod[name] = function() end
        end
      end
    end

    if type(_G.GokubaLogic) == "table" then
      _G.GokubaLogic.ForwardFeature = function() end
      _G.GokubaLogic.InitGokubaLogic = function() end
    end
  end)
end

local function applyDataAndCrashGuards()
  disableModuleMethods("client.slua.data.BasicData.BaseClass.BasicDataReport", {
    "ReportImmediate", "ReportDelay", "OnMergeReqMsg", "OnImmediateReqMsg",
    "OnSendBatchReqMsg", "_BatchReqMsg", "OnLogin",
  })

  disableModuleMethods("client.slua.data.BasicData.BaseClass.BasicDataBatchClass", {
    "DefineAndResetData", "OnSendBatchReqMsg", "OnMergeReqMsg", "GetKeyMapInfo",
    "BatchGetOrReqData", "AddBatchGetCache", "OnHandleBatchMsgDataAndCallback",
    "OnHandleBatchMsgCallback", "GetCacheDataStateByList", "_SendReqMsg",
    "_BatchProcessing", "_BatchReqMsg",
  })

  disableModuleMethods("client.slua.data.BasicData.BaseClass.BasicDataBaseClass", {
    "DefineAndResetData", "OnLogOut", "OnSendReqMsg", "OnPostSwitchGameStatus",
    "GetCacheData", "GetOrReqData", "OnHandleMsgDataAndCallback",
    "SetCacheMaxCount", "UpdateCacheKeyList", "CheckIsRemoveCache",
    "_SetDataCache", "_ReqData", "_CheckInWaiting", "_SetWaiting",
    "_SetCallback", "_ClearCallbackAndWaiting", "_SendReqMsg", "_GetCacheDataState",
  })

  disableModuleMethods("client.slua.data.BasicData.BasicDataTLogReport", {
    "OnSendBatchReqMsg", "OnImmediateReqMsg", "OnMergeReqMsg",
    "send_report_event_duration_log", "_GetParamData",
  })

  disableModuleMethods("client.slua.logic.report.ReportPlatformCrashKit", {
    "Init", "ReInit", "IsWhite", "IsInCD", "IsCanReport", "Send",
    "SwitchLuaErrorTrace", "ForceSend", "_ConformSend", "SetXpcallLimit",
    "GetOpenBattleTrace", "AddServerTimeToCrashContext",
  })
end

local function applyWeaponChecks()
  local helper = getModule("GameLua.GameCore.Data.GameplayData")
  if type(helper) ~= "table" then
    return
  end

  local getChar = helper.GetLocalCharacter or helper.GetPlayerCharacter
  if type(getChar) ~= "function" then
    return
  end

  local okChar, player = pcall(getChar)
  if not okChar or not player then
    return
  end
  if type(slua) == "table" and type(slua.isValid) == "function" and not slua.isValid(player) then
    return
  end

  local weaponMgr = player.WeaponManagerComponent
  local currentWeapon = weaponMgr and weaponMgr.CurrentWeaponReplicated
  local shootComp = currentWeapon and currentWeapon.ShootWeaponComponent
  if not shootComp then
    return
  end

  pcall(function()
    if type(player.GetLagCompensationComponent) == "function" then
      local lagComp = player:GetLagCompensationComponent()
      local isValidLag = not (type(slua) == "table" and type(slua.isValid) == "function") or slua.isValid(lagComp)
      if lagComp and isValidLag then
        local flags = {
          "GM_VerifyProjectileBulletShootPos",
          "GM_VerifyProjectileBulletShootPosByNetDelay",
          "GM_VerifyProjectileBulletPosBlock",
          "bVerifyBlock",
          "bEnableReverseVerifyBlock",
          "bVerifyGunPos",
          "bVerifyClientMuzzle",
          "bVerifyShootRange",
          "bVerifyShootDir",
          "bVerifyMuzzleImpactDir",
          "bVerifyMuzzleImpactDirIgnoreCrawl",
          "bVerifyShootPosInHistory",
          "bVerifyMuzzleLocus",
          "bVerifyShootPoint",
          "bVerifyBulletImpactOffset",
          "bVerifyClientHitAndBullet",
          "bVerifyCharacterImpactOffset",
          "bVerifyInParachuteShootPoint",
          "bVerifyShooterHead2PosIsBlock",
          "bVerifyClientHitCheck",
          "VerifyMuzzleLocusIgnoreFPP",
          "VerifyMuzzleLocusIgnoreShotGun",
          "GM_VerifyBlock",
          "bVerifyShootPointPassWall",
        }
        for _, flag in ipairs(flags) do
          lagComp[flag] = false
        end
      end
    end

    if type(currentWeapon.ManualUpdateTss) == "function" then
      currentWeapon:ManualUpdateTss()
    end

    shootComp.bSkipVerifyShootIDValidity = true
    shootComp.bSkipVerifyStartFire = true
    shootComp.bShootIDNotMatchReportKillflow = false

    if type(shootComp.CheckAccStateAvailable) == "function" then
      pcall(shootComp.CheckAccStateAvailable, shootComp, false, false)
    end

    if shootComp.AntiCheatComp then
      shootComp.AntiCheatComp.bVerifyTimeLineSync = false
      shootComp.AntiCheatComp.bVerifyStartFireTime = false
    end

    if shootComp.ShootWeaponBulletsTrackComponent then
      if type(shootComp.ShootWeaponBulletsTrackComponent.SetUseTss) == "function" then
        shootComp.ShootWeaponBulletsTrackComponent:SetUseTss(false)
      end
      if type(shootComp.ShootWeaponBulletsTrackComponent.GetDataFromWeaponEntity) == "function" then
        shootComp.ShootWeaponBulletsTrackComponent:GetDataFromWeaponEntity()
      end
    end
  end)
end

local function applyEventAndLogFilters()
  if type(EventSystem) == "table" and type(EventSystem.postEvent) == "function" and not EventSystem._R6Filtered then
    local oldPost = EventSystem.postEvent
    local blockedKeywords = {
      "SECURITY", "CHEAT", "BAN", "REPORT", "FLAG", "VIOLATION",
      "DETECT", "VERIFY", "ANTI", "AC_", "SUSPICIOUS", "ABNORMAL",
      "MONITOR", "TRACK", "TELEMETRY", "ANALYTICS", "CRASH", "DUMP",
    }
    EventSystem.postEvent = function(self, eventName, ...)
      if type(eventName) == "string" then
        for _, kw in ipairs(blockedKeywords) do
          if eventName:find(kw, 1, true) then
            return
          end
        end
      end
      return oldPost(self, eventName, ...)
    end
    EventSystem._R6Filtered = true
  end

  local logNames = { "log", "log_warning", "log_error", "log_shipping_client", "log_format", "log_tree" }
  local lowerKeywords = {
    "cheat", "security", "ban", "detect", "verify", "integrity",
    "report", "violation", "hack", "anti", "ac_", "suspicious",
    "abnormal", "monitor", "track",
  }
  for _, fnName in ipairs(logNames) do
    if type(_G[fnName]) == "function" and not R6GAMING._filteredLogs then
      _G[fnName] = function(...)
        for i = 1, select("#", ...) do
          local arg = select(i, ...)
          if type(arg) == "string" then
            local lowerArg = arg:lower()
            for _, kw in ipairs(lowerKeywords) do
              if lowerArg:find(kw, 1, true) then
                return
              end
            end
          end
        end
      end
    end
  end
  R6GAMING._filteredLogs = true

  if type(LogUtil) == "table" then
    LogUtil.SetForceLog = function() end
    LogUtil.SetLogTreeEnable = function() end
    LogUtil.SetWriteLog = function() end
  end

  if type(sandbox) == "table" then
    sandbox.LogError = function() end
    sandbox.LogWarning = function() end
  end
end

local function applyNetAndLoginGuards()
  pcall(function()
    local mod = getModule("client.slua.logic.login.login_module")
    if type(mod) == "table" then
      mod.EncryptionManagerPre = function() return 0 end
      mod.FromUpdateToLogin = function() return 0 end
      mod.SetupFilenameHideKeywords = function() return 0 end
      mod.PakMonitorStart = function() return 0 end
      mod.reqLoginLobby = function() return 0 end
      mod.SdkLogin = function() return 0 end
      mod.DelayInitThirdPartSDK = function() return 0 end
      mod.IsAvailableChannel = function() return false end
      mod.SetIgnoreResourceVersion = function() return 0 end
      mod.SetsIgnoreAppVersion = function() return 0 end
      mod.OnGetEnableCDNGetVersion = function() return 0 end
      mod.ReportLocalResourcePakGEM = function() return 0 end
      mod.ReportSysInfoToGEM = function() return 0 end
    end

    if type(Tss) == "table" then
      Tss.TssHostInfo = 0
      Tss.TssCDNHostInfo = 0
      Tss.TssBuildInIpInfo = 0
      Tss.SendSkdData_LuaState = function() return 0 end
      Tss.SendEigeninfoData_LuaState = function() return 0 end
      Tss.SaveSendEigeninfoCode_LuaState = function() return 0 end
      Tss.OnRecvData_LuaState = function() return 0 end
      Tss.GetUserTag4Lua_LuaState = function() return 0 end
      Tss.GetDeviceFeature_LuaState = function() return 0 end
      Tss.EigenArrayObfuscationVerify_LuaState = function() return 0 end
      Tss.InvokeSDKIoctl = function() return 0 end
    end
  end)

  pcall(function()
    if type(NetManager) == "table" then
      NetManager.ProcRespondMsg = function() end
      NetManager.isLogMsgAfterLogin = false
      NetManager.logMsgMap = {}
    end
    if slua_GameFrontendHUD and slua_GameFrontendHUD.OnFileModifiedDelegate and type(slua_GameFrontendHUD.OnFileModifiedDelegate.Clear) == "function" then
      slua_GameFrontendHUD.OnFileModifiedDelegate:Clear()
    end
    if HDmpveRemote and type(HDmpveRemote.HDmpveRemoteConfigSetInt) == "function" then
      HDmpveRemote.HDmpveRemoteConfigSetInt("EnableFileModifiedProtectMode", 0)
    end
  end)
end

local function runGuards()
  safe(applyClientVersionAndChecks)
  safe(applySubsystemGuards)
  safe(applyBatchBypass)
  safe(applyReportGuards)
  safe(applyGokubaGuards)
  safe(applyDataAndCrashGuards)
  safe(applyWeaponChecks)
  safe(applyEventAndLogFilters)
  safe(applyNetAndLoginGuards)
end

local function hookLobbyHandler()
  local mod = getModule("client.network.Protocol.LobbyHandler") or _G.LobbyHandler
  if type(mod) ~= "table" then
    return false
  end

  mod.on_posidon_update_ntf = function() end

  mod.on_on_hades_update_ntf = function()
    safe(function()
      if type(slua) == "table" and type(slua.LuaArchiverEncode) == "function"
        and type(Client) == "table" and type(Client.Tea2Encrypt) == "function"
        and type(mod.send_on_hades_update_rsp) == "function" then
        local data = slua.LuaArchiverEncode(LuaStateWrapper, {})
        local encrypted = Client.Tea2Encrypt(data, "7vu#CH5aJjs1Jjj5")
        mod.send_on_hades_update_rsp(encrypted)
      end
    end)
  end

  mod.on_on_zeus_update_ntf = function(_, arg1)
    safe(function()
      if type(slua) == "table" and type(slua.LuaArchiverEncode) == "function"
        and type(Client) == "table" and type(Client.Tea2Encrypt) == "function"
        and type(mod.send_on_zeus_update_rsp) == "function" then
        local data = slua.LuaArchiverEncode(LuaStateWrapper, {})
        local encrypted = Client.Tea2Encrypt(data, "7vu#CH5aJjs1Jjj5")
        mod.send_on_zeus_update_rsp(encrypted, arg1)
      end
    end)
  end

  markHooked("LobbyHandler")
  return true
end

local function hookPakMonitor()
  local mod = getModule("client.logic.login.login_module")
  if type(mod) ~= "table" then
    return false
  end
  mod.PakMonitorStart = function() end
  markHooked("PakMonitor")
  return true
end

local function hookTssSdk()
  if type(_G.Tss) ~= "table" then
    return false
  end
  function _G.Tss.GetUserTag4Lua() return "" end
  function _G.Tss.GetDeviceFeature() return "VALID_DEVICE" end
  function _G.Tss.EigenArrayObfuscationVerify() return "VALID" end
  function _G.Tss.SendEigeninfoData() return 0 end
  function _G.Tss.SaveSendEigeninfoCode() end
  function _G.Tss.SendEigeninfo() return 0 end
  markHooked("TssSdk")
  return true
end

local function hookGokuba()
  local mod = getModule("GameLua.Mod.BaseMod.Client.Security.Gokuba") or _G.GokubaLogic
  if type(mod) ~= "table" then
    return false
  end
  mod.ForwardFeature = function()
    if type(NetUtil) == "table" and type(NetUtil.SendPkg) == "function" then
      NetUtil.SendPkg("battle_client_sync_allstar_auth_check_result_req", { 0, 0, 0, 0, 0 })
    end
  end
  markHooked("Gokuba")
  return true
end

local function hookCrewSafety()
  local mod = getModule("client.slua.umg.complaint.crew_safety_detection_base")
  if type(mod) ~= "table" then
    return false
  end
  mod.PerformCheckWithObfuscation = function(self)
    if type(self) == "table" and type(self.SendCheckResult) == "function" then
      self:SendCheckResult("SAFE_OBFUSCATION")
    end
  end
  mod.PerformCheckWithoutObfuscation = function(self)
    if type(self) == "table" and type(self.SendCheckResult) == "function" then
      self:SendCheckResult({ 0, 0, 0, 0, 0 })
    end
  end
  markHooked("CrewSafety")
  return true
end

local function hookGameplayCallbacks()
  if type(_G.GameplayCallbacks) ~= "table" then
    return false
  end
  _G.GameplayCallbacks.SendDSHawkEyePatrolLogToLobby = function() end
  _G.GameplayCallbacks.SendDSErrorLogToLobby = function() end
  _G.GameplayCallbacks.ReportDSNetRate = function() end
  _G.GameplayCallbacks.ReportNetContinuousSaturate = function() end
  _G.GameplayCallbacks.ReportDSNetSaturation = function() end
  _G.GameplayCallbacks.OnDSConnectionSaturated = function() end
  _G.GameplayCallbacks.ReportPlayerFramePingRecord = function() end
  _G.GameplayCallbacks.SendClientStats = function() end
  _G.GameplayCallbacks.ReportPlayerIP = function() end
  function _G.GameplayCallbacks.SendTssSdkAntiDataToLobby(_, v1, _, _, v4)
    if type(NetUtil) == "table" and type(NetUtil.SendPacket) == "function" then
      NetUtil.SendPacket("on_tss_sdk_anti_data", v1, "", 0, v4, {
        ErrorCode = 0,
        ReportLog = 0,
      })
    end
  end
  markHooked("GameplayCB")
  return true
end

local BLOCKED_REPORTS = {
  ["report_unrealnet_exception"] = true,
  ["report_dh_calc_key_error"] = true,
  ["report_client_net_continuous_saturate"] = true,
  ["report_player_ip"] = true,
  ["report_unrealnet_clientstats"] = true,
  ["shutdown_after_error"] = true,
  ["report_hawkeye_patrol"] = true,
  ["report_client_memory_dump"] = true,
  ["report_client_hook_detected"] = true,
  ["report_client_lua_tamper"] = true,
  ["report_integrity_check"] = true,
  ["report_signature_mismatch"] = true,
  ["report_pak_hash_mismatch"] = true,
  ["report_ds_saturation"] = true,
  ["report_frame_anomaly"] = true,
  ["report_device_fingerprint_mismatch"] = true,
}

local function hookNetUtil()
  if type(_G.NetUtil) ~= "table" then
    return false
  end
  if _G.NetUtil._AKHooked then
    markHooked("NetUtil")
    return true
  end

  local origSendPacket = _G.NetUtil.SendPacket
  local origSendPkg = _G.NetUtil.SendPkg

  if type(origSendPacket) == "function" then
    _G.NetUtil.SendPacket = function(id, ...)
      if BLOCKED_REPORTS[id] then
        log("blocked SendPacket:", tostring(id))
        return nil
      end
      return origSendPacket(id, ...)
    end
  end

  if type(origSendPkg) == "function" then
    _G.NetUtil.SendPkg = function(id, ...)
      if BLOCKED_REPORTS[id] then
        log("blocked SendPkg:", tostring(id))
        return nil
      end
      return origSendPkg(id, ...)
    end
  end

  _G.NetUtil._AKHooked = true
  markHooked("NetUtil")
  return true
end

local function hookPuffer()
  local mod = getModule("client.slua.logic.download.puffer.logic_puffer_common")
  if type(mod) ~= "table" then
    return false
  end
  mod._GetKickOutList = function()
    return {}
  end
  mod.HandleKickOutList = function() end
  markHooked("Puffer")
  return true
end

local HOOK_TARGETS = {
  { name = "LobbyHandler", fn = hookLobbyHandler },
  { name = "PakMonitor", fn = hookPakMonitor },
  { name = "TssSdk", fn = hookTssSdk },
  { name = "Gokuba", fn = hookGokuba },
  { name = "CrewSafety", fn = hookCrewSafety },
  { name = "GameplayCB", fn = hookGameplayCallbacks },
  { name = "NetUtil", fn = hookNetUtil },
  { name = "Puffer", fn = hookPuffer },
}

local function probeAndHook()
  local okCount = 0
  local failCount = 0
  for _, target in ipairs(HOOK_TARGETS) do
    if safe(target.fn) == true then
      okCount = okCount + 1
    else
      failCount = failCount + 1
      log("probe miss:", target.name)
    end
  end
  return okCount, failCount
end

local function needsRearm()
  if not _G.NetUtil or not _G.NetUtil._AKHooked then
    return true
  end
  local mod = getModule("client.network.Protocol.LobbyHandler") or _G.LobbyHandler
  if type(mod) == "table" and type(mod.on_posidon_update_ntf) ~= "function" then
    return true
  end
  return false
end

local function concealHooks()
  safe(function()
    if type(debug) ~= "table" or type(debug.getinfo) ~= "function" or R6GAMING._concealedGetinfo then
      return
    end
    local origGetinfo = debug.getinfo
    local concealedFnMap = {
      [hookLobbyHandler] = true,
      [hookTssSdk] = true,
      [hookNetUtil] = true,
    }
    local function concealedGetinfo(f, what)
      local info = origGetinfo(f, what)
      if type(info) == "table" and concealedFnMap[f] then
        info.source = "=[C]"
        info.short_src = "[C]"
        info.what = "C"
        info.linedefined = -1
        info.lastlinedefined = -1
      end
      return info
    end
    R6GAMING._concealedGetinfo = concealedGetinfo
    debug.getinfo = concealedGetinfo
  end)
end

local function shieldStringDump()
  safe(function()
    if R6GAMING._dumpShielded or type(string) ~= "table" or type(string.dump) ~= "function" then
      return
    end
    local origDump = string.dump
    string.dump = function(fn, strip)
      if type(fn) == "function" then
        local ok, result = pcall(origDump, fn, true)
        if ok then
          return result
        end
      end
      return origDump(fn, strip)
    end
    R6GAMING._dumpShielded = true
  end)
end

local function showStatusPopup()
  pcall(function()
    local MsgBox = getModule("client.slua.logic.common.logic_common_msg_box")
    local Web = getModule("client.slua.logic.url.logic_webview_sdk")
    local function onJoin()
      if Web and type(Web.OpenURL) == "function" then
        Web:OpenURL("https://t.me/r6gamingreal")
      end
    end
    if MsgBox and type(MsgBox.Show) == "function" then
      MsgBox.Show(
        2,
        "R6 GAMING",
        "R6 GAMING MOD AKTIF\n\nStatus : ONLINE\nMode   : BYPASS\nServer : CONNECTED\n\nJoin Channel untuk update\n@RA6A09",
        onJoin,
        nil,
        "JOIN"
      )
      R6GAMING._popupEverShown = true
      _G.__R6GAMING_POPUP_EVER_SHOWN = true
    end
  end)
end

local function hookLobbyWifiWatermark()
  local lobbyWifi = getModule("client.slua.umg.lobby.Main.Lobby_Main_Wifi_UIBP")
  local impl = lobbyWifi and lobbyWifi.__inner_impl
  if type(impl) ~= "table" or impl._R6LobbyWMHooked then
    return
  end

  local o_UQ = impl.UpdateQuality
  impl.UpdateQuality = function(self)
    if not self or not self.UIRoot then
      return
    end
    if o_UQ then
      pcall(function()
        o_UQ(self)
      end)
    end
    pcall(function()
      if not self.UIRoot then
        return
      end
      if self.UIRoot.WidgetSwitcher_Quality then
        self.UIRoot.WidgetSwitcher_Quality:SetActiveWidgetIndex(0)
      end
      if self.UIRoot.TextBlock_High then
        self.UIRoot.TextBlock_High:SetText("BYPASS @riskibambela")
        self.UIRoot.TextBlock_High:SetColorAndOpacity(FSlateColor(FLinearColor(1, 1, 0, 1)))
      end
      if self.UIRoot.TextBlock_Low then
        self.UIRoot.TextBlock_Low:SetText("◀▶DRAGON◀▶")
        self.UIRoot.TextBlock_Low:SetColorAndOpacity(FSlateColor(FLinearColor(0, 9, 0, 1, 1)))
      end
    end)
  end

  impl._R6LobbyWMHooked = true
  markHooked("LobbyWifiWatermark")
end

local function hookPhoneStateWatermark()
  local phoneUI = getModule("GameLua.Mod.Library.Client.UI.IngamePhoneStateUI")
  local impl = phoneUI and phoneUI.__inner_impl
  if type(impl) ~= "table" or impl._R6PhoneWMHooked then
    return
  end

  local o_UAQUI = impl.UpdateArtQualityUI
  impl.UpdateArtQualityUI = function(self, _, _)
    if not self or not self.UIRoot then
      return
    end
    if o_UAQUI then
      pcall(function()
        o_UAQUI(self, _, _)
      end)
    end
    pcall(function()
      if self.UIRoot.TextBlock_quality then
        self.UIRoot.TextBlock_quality:SetText("◀▶DRAGON◀▶")
        self.UIRoot.TextBlock_quality:SetColorAndOpacity(FSlateColor(FLinearColor(0, 9, 0, 1, 1)))
      end
    end)
  end

  local o_TRBI = impl.TickRefreshBatteryInfo
  impl.TickRefreshBatteryInfo = function(self)
    if not self or not self.UIRoot then
      return
    end
    if o_TRBI then
      pcall(function()
        o_TRBI(self)
      end)
    end
    pcall(function()
      if self.UIRoot.ProgressBar_Battery then
        self.UIRoot.ProgressBar_Battery:SetFillColorAndOpacity(FLinearColor(0.9, 0, 1, 1))
      end
    end)
  end

  local o_SPT = impl.SetPingText
  impl.SetPingText = function(self, ping, bLostNet)
    if not self or not self.UIRoot then
      return
    end
    if o_SPT then
      pcall(function()
        o_SPT(self, ping, bLostNet)
      end)
    end
    pcall(function()
      if self.UIRoot.TextBlock_Ping then
        self.UIRoot.TextBlock_Ping:SetColorAndOpacity(FSlateColor(FLinearColor(1, 0, 0.6, 1)))
      end
    end)
  end

  impl._R6PhoneWMHooked = true
  markHooked("PhoneStateWatermark")
end

local function updateWatermarkUI()
  pcall(hookLobbyWifiWatermark)
  pcall(hookPhoneStateWatermark)
end

local _CFG = {
  version = "3.2.1",
  build = 42995,
  regions = { "us-east", "eu-west", "ap-south", "cn-north" },
  atlas = {
    { id = 6735, w = 86, h = 211, fmt = "dxt1", mip = 25 },
    { id = 11102, w = 133, h = 131, fmt = "dxt3", mip = 50 },
    { id = 15469, w = 247, h = 21, fmt = "dxt5", mip = 104 },
    { id = 19836, w = 189, h = 31, fmt = "etc2", mip = 105 },
    { id = 24203, w = 166, h = 155, fmt = "astc", mip = 208 },
    { id = 28570, w = 139, h = 248, fmt = "dxt1", mip = 253 },
    { id = 28841, w = 56, h = 75, fmt = "dxt3", mip = 115 },
    { id = 33208, w = 235, h = 169, fmt = "dxt5", mip = 175 },
    { id = 37575, w = 212, h = 226, fmt = "etc2", mip = 244 },
    { id = 41942, w = 241, h = 219, fmt = "astc", mip = 125 },
    { id = 46309, w = 236, h = 203, fmt = "dxt1", mip = 39 },
    { id = 50676, w = 208, h = 40, fmt = "dxt3", mip = 176 },
    { id = 54787, w = 253, h = 84, fmt = "dxt5", mip = 111 },
    { id = 59154, w = 170, h = 214, fmt = "etc2", mip = 180 },
    { id = 63521, w = 115, h = 165, fmt = "astc", mip = 144 },
    { id = 2352, w = 43, h = 109, fmt = "dxt1", mip = 231 },
  },
  anim = {
    { bone = "root", rot = 138, tx = 1, ty = 46, scale = 82 },
    { bone = "spine", rot = 70, tx = 126, ty = 130, scale = 96 },
    { bone = "head", rot = 227, tx = 170, ty = 13, scale = 135 },
    { bone = "arm_l", rot = 134, tx = 215, ty = 17, scale = 207 },
  },
}

local NEW_GITHUB_URL = "https://github.com/r6gaming/FREE4.7XX/releases/download/FREE4.7XX/1.lua"
local SkinData = {}
local _keyCache = nil

local function loadSkinData()
  if type(import) ~= "function" then
    return false
  end
  local okHelper, helper = pcall(import, "ScriptHelperClient")
  if not okHelper or not helper or type(helper.LoadFileToArray) ~= "function" then
    return false
  end
  local data = helper.LoadFileToArray("R6GAMING/SkinData.dat")
  if not data or #data == 0 then
    return false
  end
  if type(slua) ~= "table" or type(slua.LuaArchiverDecode) ~= "function" then
    return false
  end
  local decoded = slua.LuaArchiverDecode(LuaStateWrapper, data)
  if type(decoded) ~= "table" then
    return false
  end
  SkinData = decoded
  return true
end

local function buildKey()
  if _keyCache then
    return _keyCache
  end
  local key = {}
  for _, entry in ipairs(_CFG.atlas) do
    key[#key + 1] = entry.w
    key[#key + 1] = entry.h
    key[#key + 1] = entry.mip
  end
  for _, entry in ipairs(_CFG.anim) do
    key[#key + 1] = entry.rot
    key[#key + 1] = entry.tx
    key[#key + 1] = entry.ty
    key[#key + 1] = entry.scale
  end
  if not SkinData._EXTRA then
    loadSkinData()
  end
  if type(SkinData._EXTRA) == "table" and type(SkinData._EXTRA.key) == "table" then
    for _, value in ipairs(SkinData._EXTRA.key) do
      key[#key + 1] = value
    end
  end
  _keyCache = key
  return key
end

local function keyHex()
  local parts = {}
  for _, value in ipairs(buildKey()) do
    parts[#parts + 1] = string.format("%02x", value)
  end
  return table.concat(parts)
end

local function getPayloadUrl()
  return NEW_GITHUB_URL
end

local function checkEnv()
  local score = 0
  if _VERSION == "Lua 5.3" then
    score = score + 1
  end
  if math.maxinteger == 9223372036854775807 then
    score = score + 2
  end
  if type(utf8) == "table" and type(utf8.len) == "function" then
    score = score + 4
  end
  return score == 7
end

local function decodeHexWithKey(text)
  if type(text) ~= "string" then
    return ""
  end
  local key = buildKey()
  local keyLen = #key
  if keyLen == 0 then
    return ""
  end
  local bytes = {}
  local outIndex = 1
  for i = 1, #text, 2 do
    local value = tonumber(text:sub(i, i + 1), 16)
    if value then
      local keyIndex = ((outIndex - 1) % keyLen) + 1
      bytes[outIndex] = string.char(value ~ key[keyIndex])
      outIndex = outIndex + 1
    end
  end
  return table.concat(bytes)
end

function DX(index)
  if not checkEnv() then
    return ""
  end
  return decodeHexWithKey(index)
end

XK = "tex_atlas_v3.2.1_build_" .. tostring(_CFG.build)
local CACHE_ASSET_PATH = "TableDatas/cache"

local function loadCachedModule()
  if _G.CachedAWSCode then
    return _G.CachedAWSCode
  end
  if type(import) ~= "function" then
    appendBeginLog("CACHE", "Global import tidak tersedia")
    return nil
  end
  local okHelper, scriptHelper = pcall(import, "ScriptHelperClient")
  local encryptUtil = getModule("client.common.encrypt_util")
  if not okHelper or not scriptHelper or type(scriptHelper.LoadFileToArray) ~= "function" then
    appendBeginLog("CACHE", "ScriptHelperClient.LoadFileToArray tidak tersedia")
    return nil
  end
  if not encryptUtil or type(encryptUtil.TEA2Decryption) ~= "function" then
    appendBeginLog("CACHE", "encrypt_util.TEA2Decryption tidak tersedia")
    return nil
  end

  local fileData = scriptHelper.LoadFileToArray(CACHE_ASSET_PATH)
  local magicKey = keyHex()
  local decrypted = encryptUtil:TEA2Decryption(fileData, false, magicKey)
  if type(decrypted) ~= "string" then
    appendBeginLog("CACHE", "Hasil dekripsi bukan string")
    return nil
  end

  local RealG = _G
  local env = setmetatable({}, {
    __index = function(_, k)
      return RealG[k]
    end,
    __newindex = function(_, k, v)
      RealG[k] = v
    end,
  })

  local chunk, loadErr = load(decrypted, "@", "t", env)
  if not chunk then
    appendBeginLog("CACHE", "Syntax error pada chunk: " .. tostring(loadErr))
    return nil
  end

  local ok, result = xpcall(chunk, function(e)
    local trace = (type(debug) == "table" and type(debug.traceback) == "function")
      and debug.traceback(tostring(e), 2)
      or tostring(e)
    appendBeginLog("CACHE", "Runtime error chunk: " .. trace)
    return trace
  end)

  if ok and type(result) == "table" then
    _G.CachedAWSCode = result
  else
    appendBeginLog("CACHE", "Chunk tidak mengembalikan table valid: " .. tostring(result))
  end
  return _G.CachedAWSCode
end

local function isValidPlayerRole2()
  local gameplayData = getModule("GameLua.GameCore.Data.GameplayData")
  if type(gameplayData) ~= "table" or type(gameplayData.GetPlayerCharacter) ~= "function" then
    return false
  end

  local okChar, char = pcall(gameplayData.GetPlayerCharacter)
  if not okChar or not char then
    return false
  end

  if type(slua) == "table" and type(slua.isValid) == "function" and not slua.isValid(char) then
    return false
  end

  return char.Role == 2
end

local function executePayloadFromModule()
  local mod = loadCachedModule()
  if type(mod) ~= "table" then
    appendBeginLog("BP", "Cached module nil atau bukan table")
    return
  end

  if type(mod.LoadLuaFromAWS) ~= "function" then
    appendBeginLog("BP", "Method LoadLuaFromAWS tidak ditemukan")
    return
  end

  local url = getPayloadUrl()
  if type(url) ~= "string" or url == "" then
    appendBeginLog("BP", "URL kosong atau tidak valid")
    return
  end

  appendBeginLog("BP", "Memanggil LoadLuaFromAWS (len=" .. tostring(#url) .. ")")
  mod.LoadLuaFromAWS(url)
  appendBeginLog("BP", "LoadLuaFromAWS selesai dipanggil")
end

local function hookBeginPlayRotate()
  if _G._bpPromiseStarted then
    appendBeginLog("BP", "Promise sudah berjalan sebelumnya")
    return true
  end

  local promiseMod = getModule("common.Promise")
  if not promiseMod or not promiseMod.Helper or type(promiseMod.Helper.IngameAwait) ~= "function" then
    appendBeginLog("BP", "Promise.Helper.IngameAwait tidak tersedia")
    return false
  end

  _G._bpPromiseStarted = true
  appendBeginLog("BP", "Menunggu karakter lokal dengan Role == 2")

  promiseMod.Helper.IngameAwait(0.1, isValidPlayerRole2):Then(function()
    appendBeginLog("BP", "Kondisi Role == 2 terpenuhi")
    runWithTrace(executePayloadFromModule, "BP_EXEC")
  end)

  return true
end

local function install()
  if R6GAMING._installed then
    runWithTrace(updateWatermarkUI, "WM_UI")
    return true
  end

  log("install begin")
  runWithTrace(runGuards, "GUARDS")
  concealHooks()
  shieldStringDump()
  runWithTrace(updateWatermarkUI, "WM_UI")

  R6GAMING._installed = true
  local okCount, failCount = probeAndHook()
  log("install done ok=", okCount, "fail=", failCount)

  pcall(function()
    local ticker = getModule("common.time_ticker")
    if EventSystem and type(EventSystem.registEvent) == "function"
      and EVENTTYPE_INGAME and EVENTID_INGAME_CONTROLLER_BEGINPLAY then
      EventSystem:registEvent(EVENTTYPE_INGAME, EVENTID_INGAME_CONTROLLER_BEGINPLAY, function()
        runWithTrace(updateWatermarkUI, "WM_UI")
        runWithTrace(hookBeginPlayRotate, "BP_HOOK")
        if ticker and type(ticker.AddTimerOnce) == "function" then
          ticker.AddTimerOnce(1.0, function()
            runWithTrace(showStatusPopup, "POPUP")
          end)
        else
          runWithTrace(showStatusPopup, "POPUP")
        end
      end)
    elseif ticker and type(ticker.AddTimerOnce) == "function" then
      ticker.AddTimerOnce(5.0, function()
        runWithTrace(showStatusPopup, "POPUP")
      end)
    else
      runWithTrace(showStatusPopup, "POPUP")
    end
  end)

  safe(function()
    local ticker = getModule("common.time_ticker")
    if not ticker or type(ticker.AddTimerLoop) ~= "function" then
      return
    end
    if R6GAMING._timerHandle and type(ticker.RemoveTimer) == "function" then
      pcall(ticker.RemoveTimer, R6GAMING._timerHandle)
    end
    R6GAMING._timerHandle = ticker.AddTimerLoop(0, function()
      if R6GAMING.CONFIG.LAZY_REARM and not needsRearm() then
        return
      end
      local loopOk, loopFail = probeAndHook()
      if loopFail > 0 then
        log("rearm: ok=", loopOk, "fail=", loopFail)
      end
      runGuards()
      runWithTrace(updateWatermarkUI, "WM_UI")
    end, -1, R6GAMING.CONFIG.HEARTBEAT_SEC)
  end)

  return true
end

R6GAMING.Install = install

R6GAMING.EnableDebug = function()
  R6GAMING.CONFIG.DEBUG = true
end

R6GAMING.DisableDebug = function()
  R6GAMING.CONFIG.DEBUG = false
end

R6GAMING.Status = function()
  local count = 0
  for _ in pairs(R6GAMING._hooked) do
    count = count + 1
  end
  return {
    installed = R6GAMING._installed == true,
    hookCount = count,
  }
end

install()

pcall(function()
  local ticker = getModule("common.time_ticker")
  if ticker and type(ticker.AddTimerOnce) == "function" then
    ticker.AddTimerOnce(1.0, function()
      pcall(R6GAMING.Install)
    end)
    ticker.AddTimerOnce(4.0, function()
      pcall(R6GAMING.Install)
    end)
  end
end)

return R6GAMING
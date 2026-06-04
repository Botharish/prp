local PlayerCache = {}

function InitializePlayerData(stateId)
    local playerData = exports.oxmysql:single_async("SELECT xp, repLimit FROM boosting_users WHERE stateId = ?", { stateId })
    if not playerData then return end
    
    local xpValue = playerData.xp or 0
    PlayerCache[stateId] = { 
        xp = xpValue, 
        level = GetBoostingLevelByStateId(stateId, true), 
        repLimit = playerData.repLimit and json.decode(playerData.repLimit) or {} 
    }
end

function GetBoostingLevel(source)
    local stateId = bridge.fw.getIdentifier(source)
    if not stateId then return 1 end
    
    if not PlayerCache[stateId] then
        InitializePlayerData(stateId)
    end
    
    if PlayerCache[stateId] and PlayerCache[stateId].level then
        return PlayerCache[stateId].level
    end
    return GetBoostingLevelByStateId(stateId) or 1
end

function GetBoostingLevelByStateId(stateId, skipCache)
    if not stateId then return 1 end
    
    if PlayerCache[stateId] and not skipCache then
        return PlayerCache[stateId].level
    end
    
    local xpResult = exports.oxmysql:single_async("SELECT xp FROM boosting_users WHERE stateId = ?", { stateId })
    if not xpResult then return 1 end
    
    local currentXp = xpResult.xp or 0
    for i = #Config.BoostingLevels, 1, -1 do
        if currentXp >= Config.BoostingLevels[i].value then
            return i
        end
    end
    return 1
end

function GetBoostingLevelAndXpByStateId(stateId)
    if not stateId then return 1, 0 end
    
    if not PlayerCache[stateId] then
        InitializePlayerData(stateId)
    end
    
    if PlayerCache[stateId] then
        return PlayerCache[stateId].level, PlayerCache[stateId].xp
    end
    return 1, 0
end

function GetBoostingLevelAndXp(source)
    local stateId = bridge.fw.getIdentifier(source)
    if not stateId then return 1, 0 end
    return GetBoostingLevelAndXpByStateId(stateId)
end

function AddBoostingXp(source, amount)
    local stateId = bridge.fw.getIdentifier(source)
    if not stateId then return end
    AddBoostingXpByStateId(stateId, amount)
end

function GetRepLimitByStateId(stateId)
    if not stateId then return {} end
    
    if not PlayerCache[stateId] then
        InitializePlayerData(stateId)
    end
    
    return PlayerCache[stateId] and PlayerCache[stateId].repLimit or {}
end

function GetRepLimit(source)
    local stateId = bridge.fw.getIdentifier(source)
    if not stateId then return {} end
    return GetRepLimitByStateId(stateId)
end

function AddBoostingXpByStateId(stateId, amount)
    InitializePlayerData(stateId)
    local newXp = PlayerCache[stateId].xp + amount
    
    exports.oxmysql:update_async("UPDATE boosting_users SET xp = ? WHERE stateId = ?", { newXp, stateId })
    
    PlayerCache[stateId].xp = newXp
    PlayerCache[stateId].level = GetBoostingLevelByStateId(stateId, true)
end

function RemoveBoostingXp(source, amount)
    local stateId = bridge.fw.getIdentifier(source)
    if not stateId then return end
    RemoveBoostingXpByStateId(stateId, amount)
end

function RemoveBoostingXpByStateId(stateId, amount)
    InitializePlayerData(stateId)
    local newXp = math.max(0, PlayerCache[stateId].xp - amount)
    
    exports.oxmysql:update_async("UPDATE boosting_users SET xp = ? WHERE stateId = ?", { newXp, stateId })
    
    PlayerCache[stateId].xp = newXp
    PlayerCache[stateId].level = GetBoostingLevelByStateId(stateId, true)
end

function GetBoostingXp(source)
    local stateId = bridge.fw.getIdentifier(source)
    if not stateId then return 0 end
    
    if not PlayerCache[stateId] then
        InitializePlayerData(stateId)
    end
    
    return PlayerCache[stateId] and PlayerCache[stateId].xp or 0
end

function GetBoostingXpByStateId(stateId)
    if not stateId then return 0 end
    
    if not PlayerCache[stateId] then
        InitializePlayerData(stateId)
    end
    
    return PlayerCache[stateId] and PlayerCache[stateId].xp or 0
end

function GetXpLimit(source)
    local currentLevel = GetBoostingLevel(source)
    return Config.BoostingLevels[currentLevel] and Config.BoostingLevels[currentLevel].repLimit or 9999999
end

function GetXpLimitByStateId(stateId)
    local currentLevel = GetBoostingLevelByStateId(stateId)
    return Config.BoostingLevels[currentLevel] and Config.BoostingLevels[currentLevel].repLimit or 9999999
end

function CheckXpLimit(source, amount)
    local stateId = bridge.fw.getIdentifier(source)
    return CheckXpLimitByStateId(stateId, amount)
end

function CheckXpLimitByStateId(stateId, amount)
    if not stateId then return 0 end
    
    InitializePlayerData(stateId)
    local xpLimit = GetXpLimitByStateId(stateId)
    local dailyLimitConfig = {
        reputation = xpLimit,
        time = 86400, 
    }
    
    local cache = PlayerCache[stateId]
    if not cache.repLimit or not cache.repLimit.time then
        if amount > dailyLimitConfig.reputation then
            amount = dailyLimitConfig.reputation
        end
        cache.repLimit = {
            reputation = amount,
            time = os.time()
        }
    else
        if os.time() - cache.repLimit.time > dailyLimitConfig.time then
            cache.repLimit = {
                reputation = 0,
                time = os.time()
            }
        end
        
        if cache.repLimit.reputation >= dailyLimitConfig.reputation and os.time() - cache.repLimit.time < dailyLimitConfig.time then
            return 0
        end
        
        if cache.repLimit.reputation + amount > dailyLimitConfig.reputation then
            amount = dailyLimitConfig.reputation - cache.repLimit.reputation
        end
        cache.repLimit.reputation = cache.repLimit.reputation + amount
    end
    
    exports.oxmysql:update_async("UPDATE boosting_users SET repLimit = ? WHERE stateId = ?", { json.encode(cache.repLimit), stateId })
    return amount
end

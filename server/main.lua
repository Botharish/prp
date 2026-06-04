IsRevertMode = false
PlayerUsernames = {}

function RegisterInventoryHooks()
    for itemName, _ in pairs(Config.Items) do
        if string.starts(itemName, "boosting_contract_") then
            bridge.fw.registerItemUse(itemName, function(source, item)
                RedeemContract(source, item)
            end)
        end
        if string.starts(itemName, "boosting_vinscratch_") then
            bridge.fw.registerItemUse(itemName, function(source, item)
                RedeemVinScratch(source, item)
            end)
        end
    end

    bridge.fw.registerItemUse("boosting_tablet", function(source, _)
        local playerData, stateId = GetPlayerData(source)
        local activeContract, players = GetActiveContract(source)
        TriggerClientEvent("prp-boosting:openTablet", source, playerData, stateId, activeContract, players)
    end)
end

Citizen.CreateThread(function()
    RegisterInventoryHooks()
end)

RegisterCommand("boosting_setrevert", function(source, args, _)
    if source == 0 then
        IsRevertMode = tonumber(args[1]) == 1
        print("Revert mode set to: " .. tostring(IsRevertMode))
    end
end, false)

RegisterCommand("boosting_regeneratetargets", function(source, _, _)
    if source == 0 then
        local activeContracts = MySQL.query.await("SELECT * FROM boosting_contracts WHERE DELETED = 0 AND FINISHED = 0")
        local processedCount = 0
        local updatedTargetCount = 0
        local totalTasksCount = 0
        local contractsWithTasks = {}

        print("Loading all active boosting contracts tasks...")
        for _, contract in ipairs(activeContracts) do
            local tasks = MySQL.query.await("SELECT * FROM boosting_contracts_tasks WHERE contractId = ? AND active = 0",
                { contract.id })
            contractsWithTasks[contract.id] = { tasks = tasks, contract = contract }
            totalTasksCount = totalTasksCount + #tasks
        end

        print("Loaded all tasks, total: " .. totalTasksCount)

        for _, data in pairs(contractsWithTasks) do
            for _, task in ipairs(data.tasks) do
                if task.name ~= "__EMPTY__" then
                    if not task.name or not RegisteredMissions[task.name] then
                        print("Mission not found: " .. tostring(task.name or "none"))
                        goto nextTask
                    end

                    local missionMetadata = RegisteredMissions[task.name]:GetMetadata(data.contract)
                    local newTargetValue = 1

                    if missionMetadata.genTarget then
                        if type(missionMetadata.genTarget) == "table" then
                            newTargetValue = math.random(missionMetadata.genTarget[1], missionMetadata.genTarget[2])
                        else
                            newTargetValue = missionMetadata.genTarget
                        end
                    end

                    updatedTargetCount = updatedTargetCount +
                    MySQL.update.await(
                    "UPDATE boosting_contracts_tasks SET target = @target WHERE id = @missionId AND active = 0", {
                        ["@missionId"] = task.id,
                        ["@target"] = newTargetValue,
                    })
                end

                processedCount = processedCount + 1
                if processedCount % 5000 == 0 then
                    print("Progress update: " .. processedCount .. "/" .. totalTasksCount)
                    Citizen.Wait(0)
                end
                ::nextTask::
            end
        end
        print("Finished! Updated " .. updatedTargetCount .. " mission targets.")
    end
end, false)

function RemovePlayerCurrency(stateId, currency, amount, title, description, moneySource)
    local isCrypto = Config.AllowedCrypto[currency]
    if not isCrypto and currency ~= "BANK" then return false end
    if amount < 0 then return false end

    if currency == "BANK" then
        amount = math.floor(amount)
        local source = bridge.fw.getSrcFromIdentifier(stateId)
        if not source then return false end

        local success = bridge.fw.removeMoney(source, "bank", amount, title)
        if success and GetResourceState("") == "started" then
            local phoneNumber = exports[""]:GetEquippedPhoneNumber(source)
            if phoneNumber then
                exports[""]:AddTransaction(phoneNumber, -amount, title or "Boosting Transaction")
                exports[""]:SendNotification(phoneNumber, {
                    app = "Wallet",
                    title = "Payment Sent",
                    content = string.format("You paid $%s for %s", amount, title or "Boosting"),
                    icon = "fas fa-wallet"
                })
            end
        end
        return success
    end
    
    return false
end

function AddPlayerCurrency(stateId, currency, amount, title, description, moneySource)
    local isCrypto = Config.AllowedCrypto[currency]
    if not isCrypto and currency ~= "BANK" then return false end
    if amount < 0 then return false end

    if currency == "BANK" then
        amount = math.floor(amount)
        local source = bridge.fw.getSrcFromIdentifier(stateId)
        if not source then return false end

        local success = bridge.fw.addMoney(source, "bank", amount, title)
        if success and GetResourceState("") == "started" then
            local phoneNumber = exports[""]:GetEquippedPhoneNumber(source)
            if phoneNumber then
                exports[""]:AddTransaction(phoneNumber, amount, title or "Boosting Reward")
                exports[""]:SendNotification(phoneNumber, {
                    app = "Wallet",
                    title = "Payment Received",
                    content = string.format("You received $%s for %s", amount, title or "Boosting"),
                    icon = "fas fa-wallet"
                })
            end
        end
        return success
    end
    
    return false
end

function Round(num, numDecimalPlaces)
    local mult = 10 ^ (numDecimalPlaces or 0)
    return math.floor(num * mult + 0.5) / mult
end

function isAdmin(playerId)
    return bridge.fw.isAdmin(playerId)
end

function GetPlayerData(source)
    local stateId = bridge.fw.getIdentifier(source)
    if not stateId then return nil end

    if not PlayerUsernames[stateId] then
        return nil, stateId
    end

    local currentLevel, currentXp = GetBoostingLevelAndXpByStateId(stateId)
    local repLimitData = GetRepLimitByStateId(stateId)

    return {
        stateId = stateId,
        nickname = PlayerUsernames[stateId],
        level = currentLevel,
        xp = currentXp,
        repLimit = repLimitData
    }, stateId
end

lib.callback.register("prp-boosting:getPlayerData", function(source)
    return GetPlayerData(source)
end)

lib.callback.register("prp-boosting:createAccount", function(source, nickname)
    local stateId = bridge.fw.getIdentifier(source)

    if nickname:match("%W") then
        return { success = false, error = locale("INVALID_CHARACTERS_IN_NAME") }
    end

    if string.len(nickname) < 3 or string.len(nickname) > 32 then
        return { success = false, error = locale("USERNAME_LENGTH_WARNING") }
    end

    local insertId = nil
    pcall(function()
        insertId = MySQL.insert.await("INSERT INTO boosting_users (stateId, username) VALUES (@stateId, @username)", {
            ["@stateId"] = stateId,
            ["@username"] = nickname
        })
    end)

    if insertId then
        PlayerUsernames[stateId] = nickname
        local level, xp = GetBoostingLevelAndXpByStateId(stateId)
        local repLimit = GetRepLimitByStateId(stateId)

        TriggerClientEvent("prp-kct:boosting:setUsername", source, {
            stateId = stateId,
            nickname = nickname,
            level = level,
            xp = xp,
            repLimit = repLimit
        })
    end

    return { success = insertId ~= nil, error = insertId and nil or locale("SOMEONE_HAS_THIS_USERNAME") }
end)

lib.callback.register("prp-boosting:saveSettings", function(source, nickname)
    local stateId = bridge.fw.getIdentifier(source)

    if nickname:match("%W") then
        return { success = false, error = locale("INVALID_CHARACTERS_IN_NAME") }
    end

    if string.len(nickname) < 3 or string.len(nickname) > 32 then
        return { success = false, error = locale("USERNAME_LENGTH_WARNING") }
    end

    local usernameExists = MySQL.scalar.await("SELECT COUNT(*) FROM boosting_users WHERE username = ? AND stateId != ?",
        { nickname, stateId }) > 0
    if usernameExists then
        return { success = false, error = locale("SOMEONE_HAS_THIS_USERNAME") }
    end

    local updateCount = MySQL.update.await("UPDATE boosting_users SET username = ? WHERE stateId = ?",
        { nickname, stateId })
    if updateCount > 0 then
        PlayerUsernames[stateId] = nickname
    end

    return { success = updateCount > 0, error = updateCount == 0 and locale("SOMEONE_HAS_THIS_USERNAME") }
end)

Citizen.CreateThread(function()
    Citizen.Wait(1000)
    local allUsers = MySQL.query.await("SELECT * FROM boosting_users")
    for _, user in ipairs(allUsers) do
        PlayerUsernames[user.stateId] = user.username
    end
end)

function Logger(source, category, text, data)
    
end

function LoggerBySid(stateId, category, text, data)
    if Config.Webhook == "" then return end
    bridge.log.send(Config.Webhook, category, text, data)
end

exports("GetUserNickname", function(stateId)
    return PlayerUsernames[stateId]
end)

exports("GetUserRepLimits", function(stateId)
    local repLimitJson = MySQL.scalar.await("SELECT repLimit FROM boosting_users WHERE stateId = ?", { stateId }) or "{}"
    local repLimitData = json.decode(repLimitJson)
    local currentLevel = GetBoostingLevelByStateId(stateId)
    local maxRep = Config.BoostingLevels[currentLevel] and Config.BoostingLevels[currentLevel].repLimit or 9999999

    repLimitData.maxReputation = maxRep
    return repLimitData
end)

lib.callback.register("prp-boosting:getPrestigeData", function(source)
    local stateId = bridge.fw.getIdentifier(source)
    local currentLevel = GetBoostingLevelByStateId(stateId)
    local userData = MySQL.single.await("SELECT * FROM boosting_users WHERE stateId = ?", { stateId })

    local result = {}
    local prestigeInfo = json.decode(userData.prestigeData or "{}")

    if currentLevel >= Config.PrestigeLevel then
        result.canUnlockPrestige = true
        result.prestiges = prestigeInfo.availableUnlocks or GeneratePrestigeUnlocksForPlayer(stateId, prestigeInfo)
    end

    return result, currentLevel
end)

function GeneratePrestigeUnlocksForPlayer(stateId, prestigeInfo)
    local newUnlocks = {}
    prestigeInfo = prestigeInfo or {}
    local prestigeLevel = prestigeInfo.level or 1

    for i = 1, 3 do
        table.insert(newUnlocks, WeightedRandom(Config.PrestigeUnlocks[prestigeLevel]))
    end

    prestigeInfo.availableUnlocks = newUnlocks
    MySQL.update.await("UPDATE boosting_users SET prestigeData = ? WHERE stateId = ?",
        { json.encode(prestigeInfo), stateId })

    return newUnlocks
end

lib.callback.register("prp-boosting:unlockPrestige", function(source, unlockName)
    local stateId = bridge.fw.getIdentifier(source)
    if not stateId then return { success = false, error = locale("PLAYER_NOT_FOUND") } end

    local userData = MySQL.single.await("SELECT * FROM boosting_users WHERE stateId = ?", { stateId })
    local prestigeInfo = json.decode(userData.prestigeData or "{}")
    local currentUnlocks = prestigeInfo.availableUnlocks

    if not currentUnlocks then return { success = false, error = locale("NO_UNLOCKS_AVAILABLE") } end

    local selectedUnlock = nil
    for _, unlock in ipairs(currentUnlocks) do
        if unlock.name == unlockName then
            selectedUnlock = unlock
            break
        end
    end

    if not selectedUnlock then return { success = false, error = locale("NO_UNLOCKS_AVAILABLE") } end

    local currentLevel = GetBoostingLevelByStateId(stateId)
    if currentLevel < Config.PrestigeLevel then
        return { success = false, error = locale("BELOW_REQUIRED_PRESTIGE_LEVEL", Config.PrestigeLevel) }
    end

    local currentXp = GetBoostingXpByStateId(stateId)
    RemoveBoostingXpByStateId(stateId, currentXp)

    prestigeInfo.availableUnlocks = nil
    prestigeInfo.level = (prestigeInfo.level or 1) + 1
    prestigeInfo.unlocks = prestigeInfo.unlocks or {}
    prestigeInfo.unlocks[selectedUnlock.name] = true

    MySQL.update.await("UPDATE boosting_users SET prestigeData = ? WHERE stateId = ?",
        { json.encode(prestigeInfo), stateId })

    return { success = true, unlock = selectedUnlock }
end)

Citizen.CreateThread(function()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `boosting_users` (
            `stateId` varchar(255) NOT NULL,
            `username` varchar(50) NOT NULL DEFAULT '',
            `repLimit` longtext DEFAULT '{}',
            `prestigeData` longtext DEFAULT '{}',
            `xp` int(11) DEFAULT 0,
            PRIMARY KEY (`stateId`),
            UNIQUE KEY `username` (`username`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_520_ci;
    ]])

    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `boosting_contracts` (
            `id` int(11) NOT NULL AUTO_INCREMENT,
            `contractType` varchar(50) DEFAULT 'boosting',
            `vehicleModel` varchar(50) DEFAULT 'boosting',
            `vehicleClass` varchar(50) DEFAULT 'boosting',
            `reward` int(10) unsigned DEFAULT NULL,
            `cryptoName` varchar(50) DEFAULT 'BANK',
            `experience` int(11) DEFAULT NULL,
            `owner` varchar(255) DEFAULT NULL,
            `active` tinyint(4) NOT NULL DEFAULT 0,
            `deleted` tinyint(4) NOT NULL DEFAULT 0,
            `finished` tinyint(4) DEFAULT 0,
            `isAdmin` tinyint(4) DEFAULT 0,
            PRIMARY KEY (`id`),
            KEY `FK_boosting_contracts_characters` (`owner`),
            KEY `vehicleModel` (`vehicleModel`),
            KEY `vehicleClass` (`vehicleClass`),
            KEY `active` (`active`),
            KEY `deleted` (`deleted`),
            KEY `finished` (`finished`)
        ) ENGINE=InnoDB AUTO_INCREMENT=44 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_520_ci;
    ]])

    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `boosting_contracts_tasks` (
            `id` int(10) unsigned NOT NULL AUTO_INCREMENT,
            `contractId` int(11) NOT NULL,
            `name` varchar(50) DEFAULT NULL,
            `type` varchar(50) DEFAULT NULL,
            `progress` int(11) DEFAULT 0,
            `target` int(11) DEFAULT 10,
            `finished` tinyint(4) DEFAULT 0,
            `vehicleClass` varchar(50) DEFAULT NULL,
            `addonData` longtext DEFAULT '{}',
            `active` tinyint(4) NOT NULL DEFAULT 0,
            `availableTimestamp` datetime DEFAULT NULL,
            PRIMARY KEY (`id`),
            KEY `FK__boosting_contracts` (`contractId`),
            KEY `vehicleClass` (`vehicleClass`),
            KEY `active` (`active`),
            CONSTRAINT `FK__boosting_contracts` FOREIGN KEY (`contractId`) REFERENCES `boosting_contracts` (`id`) ON DELETE NO ACTION ON UPDATE NO ACTION
        ) ENGINE=InnoDB AUTO_INCREMENT=105 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_520_ci;
    ]])

    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `boosting_listings` (
            `id` int(11) NOT NULL AUTO_INCREMENT,
            `type` varchar(50) NOT NULL DEFAULT 'bin',
            `contractId` int(11) NOT NULL DEFAULT 0,
            `price` int(11) NOT NULL DEFAULT 0,
            `cryptoName` varchar(50) NOT NULL DEFAULT 'BANK',
            `authorStateId` varchar(255) NOT NULL DEFAULT '',
            `active` tinyint(4) NOT NULL DEFAULT 1,
            `endTimestamp` datetime DEFAULT NULL,
            `winnerStateId` varchar(255) DEFAULT NULL,
            `createdAt`     datetime    default current_timestamp() null,
            PRIMARY KEY (`id`),
            KEY `type` (`type`),
            KEY `contractId` (`contractId`),
            KEY `authorStateId` (`authorStateId`),
            KEY `active` (`active`),
            KEY `endTimestamp` (`endTimestamp`),
            KEY `winnerStateId` (`winnerStateId`),
            CONSTRAINT `FK__boosting_contracts_listings` FOREIGN KEY (`contractId`) REFERENCES `boosting_contracts` (`id`) ON DELETE NO ACTION ON UPDATE NO ACTION
        ) ENGINE=InnoDB AUTO_INCREMENT=17 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_520_ci;
    ]])

    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `boosting_listings_bids` (
            `id` int(11) NOT NULL AUTO_INCREMENT,
            `listingId` int(11) NOT NULL DEFAULT 0,
            `price` int(11) NOT NULL DEFAULT 0,
            `authorStateId` varchar(255) NOT NULL DEFAULT '',
            `timestamp` datetime NOT NULL DEFAULT current_timestamp(),
            `returned` tinyint(4) DEFAULT 0,
            PRIMARY KEY (`id`),
            KEY `listingId` (`listingId`),
            KEY `authorStateId` (`authorStateId`),
            KEY `timestamp` (`timestamp`),
            KEY `returned` (`returned`),
            CONSTRAINT `FK__boosting_listings_bid` FOREIGN KEY (`listingId`) REFERENCES `boosting_listings` (`id`) ON DELETE NO ACTION ON UPDATE NO ACTION
        ) ENGINE=InnoDB AUTO_INCREMENT=24 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_520_ci;
    ]])

    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `boosting_unlocks` (
            `stateId` varchar(255) NOT NULL,
            `contracts` longtext CHARACTER SET utf8mb4 COLLATE utf8mb4_bin NOT NULL,
            `unlocked` int(11) DEFAULT NULL,
            `selectedIndex` int(11) DEFAULT NULL,
            `createdAt` datetime DEFAULT current_timestamp(),
            UNIQUE KEY `boosting_unlocks_stateId_uindex` (`stateId`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_520_ci;
    ]])

    MySQL.query.await(
    "ALTER TABLE `boosting_contracts` ADD INDEX IF NOT EXISTS `vehicleModel` (`vehicleModel`), ADD INDEX IF NOT EXISTS `vehicleClass` (`vehicleClass`)")
    MySQL.insert.await("INSERT IGNORE INTO `boosting_users` (stateId, username) VALUES (0, 'System')")

    MySQL.query.await([[
        ALTER TABLE `boosting_contracts` ADD COLUMN IF NOT EXISTS `startTimestamp` datetime DEFAULT NULL AFTER `isAdmin`;
    ]])

    MySQL.query.await([[
        ALTER TABLE `boosting_contracts` ADD COLUMN IF NOT EXISTS `addonData` longtext DEFAULT '{}' AFTER `startTimestamp`;
    ]])
end)

RegisterNetEvent("prp-boosting:containerOpening", function(netId1, netId2)
    local entity1 = NetworkGetEntityFromNetworkId(netId1)
    local entity2 = NetworkGetEntityFromNetworkId(netId2)
    if not DoesEntityExist(entity1) or not DoesEntityExist(entity2) then return end

    SetEntityRemoteSyncedScenesAllowed(entity1, true)
    SetEntityRemoteSyncedScenesAllowed(entity2, true)
end)

function string.starts(str, start)
    return string.sub(str, 1, string.len(start)) == start
end

RegisterCommand("clearboostingcooldown", function(source, args, _)
    if source ~= 0 and not bridge.fw.isAdmin(source) then
        return
    end

    local targetId = tonumber(args[1]) or source
    if targetId == 0 then return end

    local _, stateId = GetPlayerData(targetId)
    if stateId then
        local success = exports["prp-bridge"]:resetCooldownByIdentifier(stateId, "boosting")
        if success then
            if source ~= 0 then
                bridge.fw.notify(source, 'success', "Boosting cooldown cleared for ID " .. targetId)
            else
                print("Boosting cooldown cleared for ID " .. targetId)
            end
        else
            if source ~= 0 then
                bridge.fw.notify(source, 'error', "No active boosting cooldown for ID " .. targetId)
            else
                print("No active boosting cooldown for ID " .. targetId)
            end
        end
    end
end, true)


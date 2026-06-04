CurrentUsbId = nil
ActionHistory = {}

Citizen.CreateThread(function()
    ActionHistory = lib.callback.await("prp-boosting:requestActionHistory", 500)
    bridge.inv.registerDisplayMetaData({
        name = "Name"
    })
end)

function SendAppAction(app, action, payload)
    SendNUIMessage({
        event = "sendAppEvent",
        app = app,
        action = action,
        payload = payload
    })
end

RegisterNetEvent("prp-boosting:openTablet", function(playerData, stateId, activeContract, players)
    OpenTablet(playerData, stateId, activeContract, players)
end)

function OpenTablet(playerData, stateId, activeContract, players)
    SendAppAction("boosting", "setVisible", true)
    SetNuiFocus(true, true)
    
    SendAppAction("root", "setPlayerData", {
        stateId = stateId
    })
    
    if playerData then
        local currentLevel = playerData.level or 1
        local levelXp = Config.BoostingLevels[currentLevel] and Config.BoostingLevels[currentLevel].value or 0
        local nextLevelXp = Config.BoostingLevels[currentLevel + 1] and Config.BoostingLevels[currentLevel + 1].value or 0
        
        SendAppAction("boosting", "setPlayerData", {
            stateId = stateId,
            nickname = playerData.nickname,
            experience = {
                xp = playerData.xp or 0,
                currentLevel = currentLevel,
                currentLevelXp = levelXp,
                nextLevelXp = nextLevelXp,
                repLimit = playerData.repLimit
            }
        })
    end
    
    if activeContract then
        SendAppAction("boosting", "setActiveContract", {
            contract = activeContract,
            ownerStateId = activeContract.ownerStateId,
            started = true,
            players = players,
            maxPlayers = activeContract.maxPlayers or 4
        })
    end
    
    SendAppAction("boosting", "setActionHistory", ActionHistory)
end

RegisterCommand("boosting", function()
    local playerData, stateId = lib.callback.await("prp-boosting:getPlayerData", 500)
    local activeContract, players = lib.callback.await("prp-boosting:getActiveContract", 500)
    OpenTablet(playerData, stateId, activeContract, players)
end, false)

RegisterNetEvent("prp-boosting:addActionHistory", function(historyItem)
    table.insert(ActionHistory, historyItem)
    if #ActionHistory > 15 then
        table.remove(ActionHistory, 1)
    end
    SendAppAction("boosting", "setActionHistory", ActionHistory)
end)

RegisterNetEvent("prp-kct:boosting:setUsername", function(data)
    local currentLevel = data.level or 1
    local levelXp = Config.BoostingLevels[currentLevel] and Config.BoostingLevels[currentLevel].value or 0
    local nextLevelXp = Config.BoostingLevels[currentLevel + 1] and Config.BoostingLevels[currentLevel + 1].value or 0
    
    SendAppAction("boosting", "setPlayerData", {
        stateId = data.stateId,
        nickname = data.nickname,
        experience = {
            xp = data.xp or 0,
            currentLevel = currentLevel,
            currentLevelXp = levelXp,
            nextLevelXp = nextLevelXp,
            repLimit = data.repLimit
        }
    })
end)

RegisterNUICallback("root:close", function(data, cb)
    SendAppAction("boosting", "setVisible", false)
    SetNuiFocus(false, false)
    cb({ success = true })
end)

RegisterNUICallback("boosting:loadOwnedContracts", function(data, cb)
    cb(lib.callback.await("prp-boosting:loadOwnedContracts", 500))
end)

RegisterNUICallback("boosting:loadUnlockContracts", function(data, cb)
    cb(lib.callback.await("prp-boosting:loadUnlocks", 500))
end)

RegisterNUICallback("boosting:unlockedContracts", function(data, cb)
    cb(lib.callback.await("prp-boosting:unlockedContracts", 500, data))
end)

RegisterNUICallback("boosting:selectContract", function(data, cb)
    cb(lib.callback.await("prp-boosting:selectContract", 500, data.index, CurrentUsbId))
end)

RegisterNUICallback("boosting:invitePlayer", function(data, cb)
    cb(lib.callback.await("prp-boosting:invitePlayer", 500, data.username))
end)

RegisterNUICallback("boosting:kickPlayer", function(data, cb)
    TriggerServerEvent("prp-groups:server:kick", data.stateId)
    cb({ success = true })
end)

RegisterNUICallback("boosting:usbTransferContract", function(data, cb)
    cb(lib.callback.await("prp-boosting:usbTransferContract", 500, data.sourceUsbId, data.targetUsbId, data.contractId))
end)

RegisterNUICallback("boosting:deleteListing", function(data, cb)
    cb(lib.callback.await("prp-boosting:deleteListing", 500, data.listingId))
end)

RegisterNUICallback("boosting:loadMarketYour", function(data, cb)
    cb(lib.callback.await("prp-boosting:loadMarketYour"))
end)

RegisterNUICallback("boosting:loadMarket", function(data, cb)
    cb(lib.callback.await("prp-boosting:loadMarket", 500, data.offset, data.history, data.query, data.class))
end)

RegisterNUICallback("boosting:loadMarketMetaData", function(data, cb)
    cb(lib.callback.await("prp-boosting:loadMarketMetaData"))
end)

RegisterNUICallback("boosting:loadListing", function(data, cb)
    cb(lib.callback.await("prp-boosting:loadListing", 500, data.id))
end)

RegisterNUICallback("boosting:placeBid", function(data, cb)
    cb(lib.callback.await("prp-boosting:placeBid", 500, data.listingId, data.price))
end)

RegisterNUICallback("boosting:saveSettings", function(data, cb)
    cb(lib.callback.await("prp-boosting:saveSettings", 500, data.nickname))
end)

RegisterNUICallback("boosting:createAccount", function(data, cb)
    cb(lib.callback.await("prp-boosting:createAccount", 500, data.nickname))
end)

RegisterNUICallback("boosting:transferContract", function(data, cb)
    cb(lib.callback.await("prp-boosting:transferContract", 500, data.contractId, data.username))
end)

RegisterNUICallback("boosting:addMarketContract", function(data, cb)
    cb(lib.callback.await("prp-boosting:addMarketContract", 500, data.contractId, data.type, data.price))
end)

RegisterNUICallback("boosting:buyContract", function(data, cb)
    cb(lib.callback.await("prp-boosting:buyContract", 500, data.listingId))
end)

RegisterNUICallback("boosting:startContract", function(data, cb)
    cb(lib.callback.await("prp-boosting:startContract", 500, data.contractId))
end)

RegisterNUICallback("boosting:startMission", function(data, cb)
    cb(lib.callback.await("prp-boosting:startMission", 500, data.missionId))
end)

RegisterNUICallback("boosting:stopMission", function(data, cb)
    cb(lib.callback.await("prp-boosting:stopMission", 500, data.missionId))
end)

RegisterNUICallback("boosting:cancelContract", function(data, cb)
    cb(lib.callback.await("prp-boosting:cancelContract", 500, data.contractId))
end)

RegisterNUICallback("boosting:loadContract", function(data, cb)
    cb(lib.callback.await("prp-boosting:loadContract", 500, data.id))
end)

RegisterNUICallback("boosting:adminCreateContract", function(data, cb)
    cb(lib.callback.await("prp-boosting:adminCreateContract", 500, data))
end)

RegisterNUICallback("boosting:loadBoostingHistory", function(data, cb)
    cb(lib.callback.await("prp-boosting:loadBoostingHistory", 500, CurrentUsbId, data.query, data.offset))
end)

RegisterNUICallback("boosting:loadLevelData", function(data, cb)
    local prestigeData, level = lib.callback.await("prp-boosting:getPrestigeData", 500)
    local result = {
        unlocks = {}
    }
    for levelIdx, levelData in ipairs(Config.BoostingLevels) do
        if levelData.description then
            table.insert(result.unlocks, {
                level = levelIdx,
                locked = levelIdx > level,
                description = levelIdx <= level and levelData.description or nil
            })
        end
    end
    cb(result)
end)

RegisterNUICallback("boosting:unlockPrestige", function(data, cb)
    cb(lib.callback.await("prp-boosting:unlockPrestige", 500, data.prestige))
end)

RegisterNUICallback("boosting:deleteContract", function(data, cb)
    cb(lib.callback.await("prp-boosting:deleteContract", 500, data.contractId))
end)

RegisterNetEvent("prp-boosting:setActiveContract", function(activeContract, players)
    local payload = nil
    if activeContract then
        payload = {
            contract = activeContract,
            ownerStateId = activeContract.ownerStateId,
            started = true,
            players = players,
            maxPlayers = activeContract.maxPlayers or 4
        }
    end
    SendAppAction("boosting", "setActiveContract", payload)
end)

RegisterNUICallback("getLocale", function(data, cb)
    cb({ lang = lib.getLocaleKey() })
end)

Citizen.CreateThread(function()
    SendAppAction("boosting", "setActiveContract", nil)
end)

exports("SetAdminData", function()
    local adminData = lib.callback.await("prp-boosting:getAdminData", 500)
    local vehicles = {}
    for _, modelHash in pairs(GetAllVehicleModels()) do
        local displayName = GetDisplayNameFromVehicleModel(modelHash)
        local label = GetLabelText(displayName)
        if label == "NULL" or label == "" then
            label = displayName
        end
        table.insert(vehicles, {
            label = label,
            name = displayName
        })
    end
    adminData.vehicles = vehicles
    SendAppAction("boosting", "setAdminData", adminData)
end)

lib.callback.register("prp-boosting:getStreetName", function(coords)
    local streetHash1, streetHash2 = GetStreetNameAtCoord(coords.x, coords.y, coords.z)
    local streetName1 = GetStreetNameFromHashKey(streetHash1)
    local streetName2 = GetStreetNameFromHashKey(streetHash2)
    local zoneLabel = GetLabelText(GetNameOfZone(coords.x, coords.y, coords.z))
    return {
        main = streetName1,
        cross = streetName2,
        area = zoneLabel
    }
end)

lib.callback.register("prp-boosting:verifyOutfit", function(outfits)
    if not outfits then return true end
    local playerPed = PlayerPedId()
    local playerModel = GetEntityModel(playerPed)
    local matchingModel = nil
    
    for modelName, data in pairs(outfits) do
        if joaat(modelName) == playerModel then
            matchingModel = modelName
            break
        end
    end
    
    if not matchingModel then return true end
    
    local outfit = outfits[matchingModel]
    if outfit.components then
        if outfit.components.torso2 and not outfit.components.torso2[GetPedDrawableVariation(playerPed, 11)] then
            return false
        end
        if outfit.components.torso and not outfit.components.torso[GetPedDrawableVariation(playerPed, 3)] then
            return false
        end
        if outfit.components.legs and not outfit.components.legs[GetPedDrawableVariation(playerPed, 4)] then
            return false
        end
    end
    
    return true
end)

lib.callback.register("prp-boosting:playMinigame", function(minigameType, data)
    return bridge.minigames.play(minigameType, data)
end)

lib.callback.register("prp-boosting:cancelMinigame", function()
    bridge.minigames.stop()
end)

lib.callback.register("prp-boosting:progressBar", function(label, duration, animDict, animName, canCancel, taskName)
    local animation = nil
    if type(animName) == "table" then
        animation = animName
    else
        animation = {
            task = taskName ~= "none" and taskName or nil,
            animDict = animDict ~= "none" and animDict or nil,
            anim = animName ~= "none" and animName or nil
        }
    end
    
    return bridge.fw.progressBar({
        name = "boosting_progress",
        duration = duration,
        label = label,
        useWhileDead = false,
        canCancel = canCancel,
        ignoreModifier = true,
        controlDisables = {
            disableMovement = true,
            disableCarMovement = true,
            disableMouse = false,
            disableCombat = true,
        },
        animation = animation,
        disarm = true,
    })
end)

lib.callback.register("prp-boosting:playAnim", function(animDict, animName, flag, waitFinish)
    local playerPed = PlayerPedId()
    if not DoesAnimDictExist(animDict) then return false end
    
    if not HasAnimDictLoaded(animDict) then
        RequestAnimDict(animDict)
        while not HasAnimDictLoaded(animDict) do
            Citizen.Wait(100)
        end
    end
    
    TaskPlayAnim(playerPed, animDict, animName, 8.0, 8.0, -1, flag or 0, 0, false, false, false)
    
    if waitFinish then
        Citizen.Wait(300)
        local startTime = GetGameTimer()
        while IsEntityPlayingAnim(playerPed, animDict, animName, 3) do
            if GetGameTimer() - startTime > 60000 then break end
            Citizen.Wait(100)
        end
    end
    
    return true
end)

RegisterNetEvent("prp-boosting:setUndriveable", function(vehNetId, state)
    local vehicle = NetToVeh(vehNetId)
    if DoesEntityExist(vehicle) then
        SetVehicleUndriveable(vehicle, state)
    end
end)


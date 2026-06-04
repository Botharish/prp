CurrentMission = {}
Mission = {}
Mission.__index = Mission

RegisterNetEvent("prp-boosting:setMissionId", function(missionId, contractId, vehicleModel)
    if not missionId then
        if CurrentMission and CurrentMission.Destroy then
            CurrentMission:Destroy()
        end
        return
    end
    
    if CurrentMission and next(CurrentMission) then
        CurrentMission:Destroy()
    end
    
    CurrentMission = setmetatable({}, Mission)
    CurrentMission:Start(missionId, contractId, vehicleModel)
    
    local groupName = "boosting_" .. missionId
    if not DoesRelationshipGroupExist(joaat(groupName)) then
        AddRelationshipGroup(groupName)
    end
    
    local groupHash = joaat(groupName)
    SetRelationshipBetweenGroups(5, groupHash, 633606181)
    SetRelationshipBetweenGroups(5, 633606181, groupHash)
    SetPedRelationshipGroupHash(PlayerPedId(), groupHash)
end)

RegisterNetEvent("prp-boosting:clearBlips", function()
    if CurrentMission then
        if CurrentMission.blips then
            for k, blip in pairs(CurrentMission.blips) do
                if DoesBlipExist(blip) then
                    RemoveBlip(blip)
                end
            end
        end
        if CurrentMission.radiusBlips then
            for k, data in pairs(CurrentMission.radiusBlips) do
                if DoesBlipExist(data.area) then RemoveBlip(data.area) end
                if DoesBlipExist(data.blip) then RemoveBlip(data.blip) end
            end
        end
    end
end)

RegisterNetEvent("prp-boosting:setMissionBlip", function(...)
    if CurrentMission then
        CurrentMission:AddBlip(...)
    end
end)

function Mission:RemoveBlip(id)
    if not self.blips or not self.blips[id] then return end
    if DoesBlipExist(self.blips[id]) then
        RemoveBlip(self.blips[id])
    end
    self.blips[id] = nil
end

function Mission:AddBlip(id, label, coords, sprite, color, showRoute)
    if not self.blips then self.blips = {} end
    if self.blips[id] then
        self:RemoveBlip(id)
    end
    
    local blip = AddBlipForCoord(coords.x, coords.y, coords.z)
    SetBlipSprite(blip, sprite)
    SetBlipColour(blip, color)
    SetBlipAsShortRange(blip, true)
    SetBlipScale(blip, 0.8)
    
    BeginTextCommandSetBlipName("STRING")
    AddTextComponentString(label)
    EndTextCommandSetBlipName(blip)
    
    if showRoute then
        SetBlipRoute(blip, true)
    end
    
    self.blips[id] = blip
end

RegisterNetEvent("prp-boosting:setMissionRadiusBlip", function(...)
    if CurrentMission then
        CurrentMission:AddRadiusBlip(...)
    end
end)

function Mission:RemoveRadiusBlip(id)
    if not self.radiusBlips or not self.radiusBlips[id] then return end
    local data = self.radiusBlips[id]
    if DoesBlipExist(data.area) then RemoveBlip(data.area) end
    if DoesBlipExist(data.blip) then RemoveBlip(data.blip) end
    self.radiusBlips[id] = nil
end

function Mission:AddRadiusBlip(id, label, coords, radius, sprite, color)
    if not self.radiusBlips then self.radiusBlips = {} end
    if self.radiusBlips[id] then
        self:RemoveRadiusBlip(id)
    end
    
    local area = AddBlipForRadius(coords.x, coords.y, coords.z, radius + 0.1)
    local blip = AddBlipForCoord(coords.x, coords.y, coords.z)
    
    SetBlipSprite(blip, sprite)
    SetBlipColour(blip, color)
    SetBlipColour(area, color)
    SetBlipAlpha(area, 128)
    SetBlipAsShortRange(blip, true)
    SetBlipScale(blip, 0.8)
    
    BeginTextCommandSetBlipName("STRING")
    AddTextComponentString(label)
    EndTextCommandSetBlipName(blip)
    
    self.radiusBlips[id] = { area = area, blip = blip }
end

function Mission:Start(missionId, contractId, vehicleModel)
    self.missionId = missionId
    self.contractId = contractId
    self.vehicleModel = vehicleModel
end

function Mission:Destroy()
    if self.radiusBlips then
        for id, _ in pairs(self.radiusBlips) do
            self:RemoveRadiusBlip(id)
        end
    end
    
    if self.missionId then
        local groupHash = joaat("boosting_" .. self.missionId)
        if DoesRelationshipGroupExist(groupHash) then
            RemoveRelationshipGroup(groupHash)
        end
    end
    
    if self.previewVehicle and DoesEntityExist(self.previewVehicle) then
        DeleteEntity(self.previewVehicle)
    end
    
    CurrentMission = setmetatable({}, Mission)
end

RegisterNetEvent("prp-boosting:placeVehOnGround", function(netId)
    local timeout = 0
    while not NetworkDoesNetworkIdExist(netId) and timeout < 30 do
        timeout = timeout + 1
        Citizen.Wait(100)
    end
    
    local vehicle = NetworkGetEntityFromNetworkId(netId)
    timeout = 0
    while not DoesEntityExist(vehicle) and timeout < 30 do
        timeout = timeout + 1
        Citizen.Wait(0)
    end
    
    if DoesEntityExist(vehicle) then
        SetVehicleOnGroundProperly(vehicle)
    end
end)

VehicleTargets = {}

RegisterNetEvent("prp-boosting:addVehicleTarget", function(missionId, entity, interactionId, data)
    local name = string.format("%s_%s_%s", missionId, entity, interactionId)
    VehicleTargets[name] = entity
    
    bridge.target.addEntity(entity, {
        {
            name = name,
            label = data.label,
            icon = data.icon,
            onSelect = function()
                TriggerServerEvent(data.event, CurrentMission.missionId, missionId, entity)
            end,
            canInteract = function()
                return CurrentMission and CurrentMission.missionId == missionId
            end
        }
    })
end)

RegisterNetEvent("prp-boosting:removeVehicleTarget", function(missionId, entity, interactionId)
    local name = string.format("%s_%s_%s", missionId, entity, interactionId)
    if VehicleTargets[name] then
        bridge.target.removeEntity(VehicleTargets[name], name)
        VehicleTargets[name] = nil
    end
end)

RegisterNetEvent("prp-boosting:syncVehicleTargets", function(data)
    for name, entity in pairs(VehicleTargets) do
        bridge.target.removeEntity(entity, name)
    end
    VehicleTargets = {}
    
    for missionId, entities in pairs(data) do
        for entity, interactions in pairs(entities) do
            for interactionId, interactionData in pairs(interactions) do
                local name = string.format("%s_%s_%s", missionId, entity, interactionId)
                VehicleTargets[name] = entity
                
                bridge.target.addEntity(entity, {
                    {
                        name = name,
                        label = interactionData.label,
                        icon = interactionData.icon,
                        onSelect = function()
                            TriggerServerEvent(interactionData.event, CurrentMission.missionId, missionId, entity)
                        end,
                        canInteract = function()
                            return CurrentMission and CurrentMission.missionId == missionId
                        end
                    }
                })
            end
        end
    end
end)

RegisterNetEvent("prp-boosting:removeMissionVehTargets", function(missionId)
    local toRemove = {}
    for name, entity in pairs(VehicleTargets) do
        for id in name:gmatch("[^_]+") do
            if tonumber(id) == tonumber(missionId) then
                bridge.target.removeEntity(entity, name)
                table.insert(toRemove, name)
            end
            break
        end
    end
    for _, name in ipairs(toRemove) do
        VehicleTargets[name] = nil
    end
end)

RegisterNetEvent("prp-boosting:setVehicleDoor", function(netId, doorIndex, open)
    while not NetworkDoesNetworkIdExist(netId) do Citizen.Wait(0) end
    local vehicle = NetworkGetEntityFromNetworkId(netId)
    while not DoesEntityExist(vehicle) do Citizen.Wait(0) end
    
    if not NetworkHasControlOfEntity(vehicle) then
        NetworkRequestControlOfEntity(vehicle)
        while not NetworkHasControlOfEntity(vehicle) do Citizen.Wait(0) end
    end
    
    if open then
        SetVehicleDoorOpen(vehicle, doorIndex, false, false)
    else
        SetVehicleDoorShut(vehicle, doorIndex, false)
    end
end)

lib.callback.register("prp-boosting:isVehicleTotaled", function(netId)
    while not NetworkDoesNetworkIdExist(netId) do Citizen.Wait(0) end
    local vehicle = NetworkGetEntityFromNetworkId(netId)
    while not DoesEntityExist(vehicle) do Citizen.Wait(0) end
    
    return not IsVehicleDriveable(vehicle, false)
end)

RegisterNetEvent("prp-boosting:explodeVehicle", function(netId)
    while not NetworkDoesNetworkIdExist(netId) do Citizen.Wait(0) end
    local vehicle = NetworkGetEntityFromNetworkId(netId)
    while not DoesEntityExist(vehicle) do Citizen.Wait(0) end
    
    if not NetworkHasControlOfEntity(vehicle) then
        NetworkRequestControlOfEntity(vehicle)
        while not NetworkHasControlOfEntity(vehicle) do Citizen.Wait(0) end
    end
    
    SetVehicleEngineHealth(vehicle, -1000.0)
    SetVehiclePetrolTankHealth(vehicle, -1000.0)
    SetVehicleExplodesOnHighExplosionDamage(vehicle, true)
    NetworkExplodeVehicle(vehicle, true, false, false)
end)

lib.callback.register("prp-boosting:getVehicleProperties", function(netId)
    while not NetworkDoesNetworkIdExist(netId) do Citizen.Wait(0) end
    local vehicle = NetworkGetEntityFromNetworkId(netId)
    while not DoesEntityExist(vehicle) do Citizen.Wait(0) end
    
    return lib.getVehicleProperties(vehicle)
end)

RegisterNetEvent("prp-boosting:setPreviewVehicle", function(coords)
    if not coords then
        if CurrentMission.previewVehicle and DoesEntityExist(CurrentMission.previewVehicle) then
            DeleteEntity(CurrentMission.previewVehicle)
        end
        return
    end
    
    if CurrentMission.previewVehicle and DoesEntityExist(CurrentMission.previewVehicle) then
        DeleteEntity(CurrentMission.previewVehicle)
    end
    
    if not CurrentMission or not CurrentMission.vehicleModel then return end
    
    LoadModel(CurrentMission.vehicleModel)
    local vehicle = CreateVehicle(CurrentMission.vehicleModel, coords.x, coords.y, coords.z, coords.w, false, false)
    SetEntityAsMissionEntity(vehicle, true, true)
    SetVehicleDoorsLocked(vehicle, 2)
    FreezeEntityPosition(vehicle, true)
    SetEntityAlpha(vehicle, 51)
    SetEntityCollision(vehicle, false, false)
    CurrentMission.previewVehicle = vehicle
end)

RegisterNetEvent("prp-boosting:playAnim", function(animDict, animName, flag, waitTime)
    local playerPed = PlayerPedId()
    if IsEntityPlayingAnim(playerPed, animDict, animName, 3) then return end
    
    RequestAnimDict(animDict)
    while not HasAnimDictLoaded(animDict) do Citizen.Wait(0) end
    
    TaskPlayAnim(playerPed, animDict, animName, 8.0, -8.0, flag or -1, waitTime or 1, 0.0, false, false, false)
end)

RegisterNetEvent("prp-boosting:stopAnim", function(animDict, animName)
    local playerPed = PlayerPedId()
    if IsEntityPlayingAnim(playerPed, animDict, animName, 3) then
        StopAnimTask(playerPed, animDict, animName, 1.0)
    end
end)

AddStateBagChangeHandler("AfterBoostingMechanic", nil, function(bagName, key, value, _unused, replicated)
    if not LocalPlayer.state.loggedIn then return end
    
    local netIdStr = bagName:gsub("entity:", "")
    if NetworkDoesEntityExistWithNetworkId(tonumber(netIdStr)) then
        local vehicle = NetToVeh(tonumber(netIdStr))
        if DoesEntityExist(vehicle) then
            local brakeForce = GetVehicleHandlingFloat(vehicle, "CHandlingData", "fBrakeForce")
            SetVehicleHandlingFloat(vehicle, "CHandlingData", "fBrakeForce", brakeForce * 0.2)
            
            local steerLock = GetVehicleHandlingFloat(vehicle, "CHandlingData", "fSteeringLock")
            SetVehicleHandlingFloat(vehicle, "CHandlingData", "fSteeringLock", steerLock * 0.9)
            
            local tractionCurve = GetVehicleHandlingFloat(vehicle, "CHandlingData", "fTractionCurveMax")
            SetVehicleHandlingFloat(vehicle, "CHandlingData", "fTractionCurveMax", tractionCurve * 0.9)
            
            local clutchRate = GetVehicleHandlingFloat(vehicle, "CHandlingData", "fClutchChangeRateScaleUpShift")
            SetVehicleHandlingFloat(vehicle, "CHandlingData", "fClutchChangeRateScaleUpShift", clutchRate * 2.5)
            
            local driveForce = GetVehicleHandlingFloat(vehicle, "CHandlingData", "fInitialDriveForce")
            SetVehicleHandlingFloat(vehicle, "CHandlingData", "fInitialDriveForce", driveForce * 0.6)
            
            local driveInertia = GetVehicleHandlingFloat(vehicle, "CHandlingData", "fDriveInertia")
            SetVehicleHandlingFloat(vehicle, "CHandlingData", "fDriveInertia", driveInertia * 0.7)
        end
    end
end)

RegisterNetEvent("prp-boosting:setVehicleUndriveable", function(netId)
    while not NetworkDoesNetworkIdExist(netId) do Citizen.Wait(0) end
    local vehicle = NetworkGetEntityFromNetworkId(netId)
    while not DoesEntityExist(vehicle) do Citizen.Wait(0) end
    
    if not NetworkHasControlOfEntity(vehicle) then
        NetworkRequestControlOfEntity(vehicle)
        while not NetworkHasControlOfEntity(vehicle) do Citizen.Wait(0) end
    end
    
    SetVehicleUndriveable(vehicle, true)
    SetVehicleFuelLevel(vehicle, 0.0)
end)

local wheelTypes = {
    "sport", "muscle", "lowrider", "suv", "off_road", "tuner", "bike", "high_end", 
    "bennys_original", "bennys_bespoke", "open_wheel", "street", "track"
}

function ApplyRandomTuning(vehicle)
    if not vehicle then return end
    SetVehicleModKit(vehicle, 0)
    
    local wheelTypeIdx = math.random(1, #wheelTypes)
    SetVehicleWheelType(vehicle, wheelTypeIdx)
    
    local isBike = IsThisModelABike(GetEntityModel(vehicle))
    local numWheelMods = GetNumVehicleMods(vehicle, 23)
    
    if numWheelMods > 0 then
        local modIdx = math.random(1, numWheelMods)
        local customTires = math.random(1, 100) > 85
        SetVehicleMod(vehicle, 23, modIdx, customTires)
        if isBike then
            SetVehicleMod(vehicle, 24, modIdx, customTires)
        end
    end
    
    for modType = 0, 49 do
        if modType ~= 23 and modType ~= 24 then
            local toggleMods = { [20] = 65, [22] = 85, neon = 85, interiorColour = 90 }
            if toggleMods[modType] then
                local chance = math.random(1, 100)
                local enabled = chance >= toggleMods[modType]
                ToggleVehicleMod(vehicle, modType, enabled)
                
                if enabled then
                    if modType == 20 then
                        SetVehicleTyreSmokeColor(vehicle, math.random(0, 255), math.random(0, 255), math.random(0, 255))
                    elseif modType == 22 then
                        SetVehicleXenonLightsColor(vehicle, math.random(0, 12))
                    end
                else
                    if modType == 20 then
                        SetVehicleTyreSmokeColor(vehicle, 255, 255, 255)
                    elseif modType == 22 then
                        SetVehicleXenonLightsColor(vehicle, 255)
                    end
                end
            else
                local numMods = GetNumVehicleMods(vehicle, modType)
                if numMods > 0 then
                    SetVehicleMod(vehicle, modType, math.random(1, numMods))
                end
            end
        end
    end
    
    local neonChance = math.random(1, 100)
    local neonEnabled = neonChance >= 85
    for i = 0, 3 do
        SetVehicleNeonLightEnabled(vehicle, i, neonEnabled)
    end
    if neonEnabled then
        SetVehicleNeonLightsColour(vehicle, math.random(0, 255), math.random(0, 255), math.random(0, 255))
    end
    
    local color = math.random(0, 159)
    SetVehicleColours(vehicle, color, color)
    
    local interiorChance = math.random(1, 100)
    if interiorChance >= 90 then
        SetVehicleInteriorColor(vehicle, color)
    else
        SetVehicleInteriorColor(vehicle, 255)
    end
end

RegisterNetEvent("prp-boosting:randomVehicleTuning", function(netId)
    while not NetworkDoesNetworkIdExist(netId) do Citizen.Wait(0) end
    local vehicle = NetworkGetEntityFromNetworkId(netId)
    while not DoesEntityExist(vehicle) do Citizen.Wait(0) end
    
    if not NetworkHasControlOfEntity(vehicle) then
        NetworkRequestControlOfEntity(vehicle)
        local startTime = GetGameTimer()
        while not NetworkHasControlOfEntity(vehicle) and GetGameTimer() - startTime < 1500 do
            Citizen.Wait(0)
        end
    end
    
    ApplyRandomTuning(vehicle)
end)


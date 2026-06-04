Mission = {}
Mission.__index = Mission

RegisteredMissions = {}
Missions = {}
MissionObjectId = 0
MissionObjects = {}

function LoadMission(contractId, taskId, stateId)
    contractId = tostring(contractId)
    if Missions[taskId] then return Missions[taskId] end
    
    local contract = LoadBoostingContract(contractId)
    if not contract then return nil end
    
    local taskData = nil
    local taskIdx = -1
    for idx, task in pairs(contract.missions) do
        if tonumber(task.id) == taskId then
            taskData = task
            taskIdx = idx
            break
        end
    end
    
    if not taskData then return nil end
    if not RegisteredMissions[taskData.name] then return nil end
    
    local self = {}
    self.missionName = taskData.name
    self.contractId = contractId
    self.contract = contract
    self.taskId = taskId
    self.stateId = stateId
    self.taskContractId = taskIdx
    self.addonData = json.decode(taskData.addonData)
    self.localObjects = {}
    self.vehTargets = {}
    self.startTime = os.time()

    self = setmetatable(self, RegisteredMissions[self.missionName])
    Missions[taskId] = self
    return Missions[taskId]
end

function Mission:Start(stateId)
    local contract = LoadBoostingContract(self.contractId)
    if not contract then return end
    
    local group = exports["prp-bridge"]:GetGroupFromMemberByIdentifier(stateId)
    if not group then
        local newGroup = exports["prp-bridge"]:CreateGroup(bridge.fw.getSrcFromIdentifier(stateId))
        if not newGroup.success then return end
        group = newGroup.group
    end
    
    LoadedBoostingContracts[self.contractId].groupId = group.getUuid()
    self:SendEventToMembers("prp-boosting:setMissionId", self.taskId, self.contractId, joaat(LoadedBoostingContracts[self.contractId].vehicleModel))
    self:SendEventToMembers("prp-boosting:clearBlips")
    
    Citizen.CreateThread(function()
        self:OnStart(stateId, contract, LoadedBoostingContracts[self.contractId].groupId)
        self.enableTick = true
    end)
    
    if not self:GetMetadata().dontLockGroup then
        group.setLocked(true)
    end
    
    LoadedBoostingContracts[self.contractId].missions[self.taskContractId].active = true
    self.started = true
    self.groupId = LoadedBoostingContracts[self.contractId].groupId
    
    MySQL.update.await("UPDATE boosting_contracts_tasks SET active = 1 WHERE id = ?", { self.taskId })
    
    LoadedBoostingContracts[self.contractId].activeMission = self.taskContractId
    LoadedBoostingContracts[self.contractId]:UpdateActive()
end

function Mission:Destroy(stateId, dontDelete)
    local contract = LoadBoostingContract(self.contractId)
    if not contract then return end
    
    self:SendEventToMembers("prp-boosting:clearBlips")
    
    if next(self.localObjects) then
        TriggerClientEvent("prp-boosting:removeMissionObjects", -1, self.taskId, true)
    end 
    if next(self.vehTargets) then
        TriggerClientEvent("prp-boosting:removeMissionVehTargets", -1, self.taskId)
    end
    
    self:SendEventToMembers("prp-boosting:setMissionId")
    
    if self.npcNetIds and next(self.npcNetIds) then
        for _, netId in pairs(self.npcNetIds) do
            local entity = NetworkGetEntityFromNetworkId(netId)
            if DoesEntityExist(entity) and GetEntityType(entity) == 1 then
                DeleteEntity(entity)
            end
        end
    end
    
    self:OnDestroy(stateId, contract, LoadedBoostingContracts[self.contractId].groupId)
    self.groupId = nil
    self.started = false
    LoadedBoostingContracts[self.contractId].activeMission = nil
    
    if not dontDelete then
        Missions[self.taskId] = nil
    end
end

function Mission:Finish()
    self.enableTick = false
    local updateCount = MySQL.update.await("UPDATE boosting_contracts_tasks SET finished = 1, active = 0 WHERE id = ?", { self.taskId })
    
    LoadedBoostingContracts[self.contractId].missions[self.taskContractId].active = false
    if updateCount > 0 then
        LoadedBoostingContracts[self.contractId].missions[self.taskContractId].finished = true
        self.finished = true
        if self.OnFinish then
            self:OnFinish()
        end
        self:Destroy(self.stateId, true)
    end
    
    local nextTaskIdx = self.taskContractId + 1
    local nextTaskIdx = self.taskContractId + 1
    if LoadedBoostingContracts[self.contractId].missions[nextTaskIdx] then
        local nextTask = LoadedBoostingContracts[self.contractId].missions[nextTaskIdx]
        local currentTaskData = LoadedBoostingContracts[self.contractId].missions[self.taskContractId]
        
        if currentTaskData.nextMissionCooldown then
            local vehClass = LoadedBoostingContracts[self.contractId].vehicleClass
            local cooldown = currentTaskData.nextMissionCooldown[vehClass] or currentTaskData.nextMissionCooldown["default"]
            nextTask.availableTimestamp = os.time() + cooldown
            
            MySQL.update.await("UPDATE boosting_contracts_tasks SET availableTimestamp = FROM_UNIXTIME(?) WHERE id = ?", { 
                nextTask.availableTimestamp, nextTask.id 
            })
        end
        
        local shouldAutoStart = (not nextTask.availableTimestamp) and nextTask.autoStart or false
        if shouldAutoStart then
            local nextMissionObj = LoadMission(self.contractId, nextTask.id, self.stateId)
            if nextMissionObj then
                nextMissionObj:Start(self.stateId)
            end
        end
    else
        LoadedBoostingContracts[self.contractId]:Finish()
    end
end

function Mission:Cancel()
    local updateCount = MySQL.update.await("UPDATE boosting_contracts_tasks SET active = 0 WHERE id = ?", { self.taskId })
    self.enableTick = false
    
    if updateCount > 0 then
        LoadedBoostingContracts[self.contractId].missions[self.taskContractId].active = false
        self:Destroy(self.stateId, true)
        
        local veh = LoadedBoostingContracts[self.contractId].vehEntity
        if veh and DoesEntityExist(veh) then
            Entity(veh).state.Deleted = true
            DeleteEntity(veh)
        end
        LoadedBoostingContracts[self.contractId].vehEntity = nil
    end
    LoadedBoostingContracts[self.contractId]:UpdateActive()
end

function Mission:GetProgress()
    return LoadedBoostingContracts[self.contractId].missions[self.taskContractId].progress
end

function Mission:GetTarget()
    return LoadedBoostingContracts[self.contractId].missions[self.taskContractId].target
end

function Mission:IsAnyMemberCloseToCoords(coords, distance)
    local group = self:GetMissionGroup()
    if not group then return false end
    
    local members = group.getMembers()
    for _, memberData in pairs(members) do
        local playerPed = GetPlayerPed(memberData.src)
        if DoesEntityExist(playerPed) then
            local playerCoords = GetEntityCoords(playerPed)
            if #(playerCoords - coords) < distance then
                return true
            end
        end
    end
    return false
end

function Mission:AddProgress(count)
    count = count or 1
    local updateCount = MySQL.update.await("UPDATE boosting_contracts_tasks SET progress = progress + ? WHERE id = ?", { count, self.taskId })
    
    if updateCount > 0 then
        local task = LoadedBoostingContracts[self.contractId].missions[self.taskContractId]
        task.progress = task.progress + count
        if task.progress >= task.target then
            self:Finish()
        end
    end
    
    if self.OnProgress then
        self:OnProgress(LoadedBoostingContracts[self.contractId].missions[self.taskContractId].progress)
    end
    LoadedBoostingContracts[self.contractId]:UpdateActive()
end

function Mission:SpawnVehicle(source, coords, modelHash, stayAfterMission)
    local vehData = SpawnVeh(source, modelHash, coords)
    if not vehData or not vehData.veh then return nil end
    
    while not DoesEntityExist(vehData.veh) do
        Citizen.Wait(100)
    end
    
    LoadedBoostingContracts[self.contractId].spawnedVehicles = LoadedBoostingContracts[self.contractId].spawnedVehicles or {}
    LoadedBoostingContracts[self.contractId].spawnedVehicles[vehData.VIN] = vehData.veh
    
    if stayAfterMission then
        LoadedBoostingContracts[self.contractId].vehStayAfterMission = LoadedBoostingContracts[self.contractId].vehStayAfterMission or {}
        LoadedBoostingContracts[self.contractId].vehStayAfterMission[vehData.VIN] = stayAfterMission
    end

    return vehData.veh
end

function Mission:SpawnContractVehicle(source, coords)
    if Config.Debug then
        print(string.format("[DEBUG] Spawning boosting vehicle: %s at %s", LoadedBoostingContracts[self.contractId].vehicleModel, tostring(coords)))
        self:SendEventToMembers("prp-boosting:setMissionBlip", "debug_veh_" .. self.taskId, "DEBUG: Vehicle", coords.xyz, 225, 1, false)
    end

    local model = LoadedBoostingContracts[self.contractId].vehicleModel
    local modelHash = tonumber(model) or (type(model) == "string" and joaat(model)) or model
    local vehData = SpawnVeh(source, modelHash, coords)
    if not vehData or not vehData.veh then return nil end

    while not DoesEntityExist(vehData.veh) do Citizen.Wait(100) end
    while NetworkGetEntityOwner(vehData.veh) == -1 do Citizen.Wait(100) end

    LoadedBoostingContracts[self.contractId].vehEntity = vehData.veh
    Entity(vehData.veh).state.isBoostingVehicle = self.contractId

    local vehicleClass = LoadedBoostingContracts[self.contractId].vehicleClass
    if vehicleClass == "A" or vehicleClass == "S" then
        TriggerClientEvent("prp-boosting:randomVehicleTuning", source, NetworkGetNetworkIdFromEntity(vehData.veh))
    end

    return vehData.veh
end

function Mission:GetMissionGroup()
    local groupUuid = LoadedBoostingContracts[self.contractId].groupId
    local group = exports["prp-bridge"]:GetGroupByUuid(groupUuid)
    
    if not group then
        local ownerSrc = bridge.fw.getSrcFromIdentifier(LoadedBoostingContracts[self.contractId].ownerStateId)
        local newGroup = exports["prp-bridge"]:CreateGroup(ownerSrc)
        if not newGroup.success then return nil end
        group = newGroup.group
        LoadedBoostingContracts[self.contractId].groupId = group.getUuid()
    end
    return group
end

function Mission:SendSMSMessage(message, number, contactName)
    local group = self:GetMissionGroup()
    if not group then return end
    
    if number == nil then
        if not LoadedBoostingContracts[self.contractId].contractNumber then
            LoadedBoostingContracts[self.contractId].contractNumber = string.format("%d-%d-%d", math.random(1000, 9999), math.random(1000, 9999), math.random(1000, 9999))
        end
        number = LoadedBoostingContracts[self.contractId].contractNumber
    end
    
    local members = group.getMembers()
    for _, memberData in pairs(members) do
        if bridge.phone and bridge.phone.sendMessage then
            bridge.phone.sendMessage(memberData.src, number, message)
        else
            bridge.fw.notify(memberData.src, "info", message)
        end
    end
end

function Mission:SendEventToMembers(eventName, ...)
    local msg = msgpack.pack_args(...)
    local msgLen = msg:len()
    local group = self:GetMissionGroup()
    if not group then return end
    
    local members = group.getMembers()
    for _, memberData in pairs(members) do
        if memberData.src and DoesPlayerExist(memberData.src) then
            TriggerClientEventInternal(eventName, memberData.src, msg, msgLen)
        end
    end
end

function Mission:SendNotificationToMembers(notifyType, title)
    local group = self:GetMissionGroup()
    if not group then return end
    
    local members = group.getMembers()
    for _, memberData in pairs(members) do
        bridge.fw.notify(memberData.src, notifyType, title)
    end
end

function Mission:GetMembers()
    local group = self:GetMissionGroup()
    return group and group.getMembers() or {}
end

function Mission:Fail(failContract, dontRemoveVeh)
    self:Cancel()
    if failContract then
        LoadedBoostingContracts[self.contractId]:Fail(dontRemoveVeh)
    else
        LoadedBoostingContracts[self.contractId]:OnMissionCancel(self.taskContractId)
    end
end

function Mission:CreateLocalObject(model, coords, freeze, placeOnGround, visibleForMembers)
    MissionObjectId = MissionObjectId + 1
    local objectId = MissionObjectId
    MissionObjects[objectId] = { missionId = self.taskId, model = model, coords = coords, freeze = freeze, placeOnGround = placeOnGround }
    
    if visibleForMembers then
        self:SendEventToMembers("prp-boosting:createLocalObject", objectId, MissionObjects[objectId])
    else
        TriggerClientEvent("prp-boosting:createLocalObject", -1, objectId, MissionObjects[objectId])
    end
    
    self.localObjects[objectId] = true
    return objectId
end

function Mission:CreateLocalPed(model, coords, freeze, placeOnGround, visibleForMembers)
    MissionObjectId = MissionObjectId + 1
    local objectId = MissionObjectId
    MissionObjects[objectId] = { missionId = self.taskId, model = model, coords = coords, freeze = freeze, placeOnGround = placeOnGround, type = "ped" }
    
    if visibleForMembers then
        self:SendEventToMembers("prp-boosting:createLocalObject", objectId, MissionObjects[objectId])
    else
        TriggerClientEvent("prp-boosting:createLocalObject", -1, objectId, MissionObjects[objectId])
    end
    
    self.localObjects[objectId] = true
    return objectId
end

function Mission:RemoveLocalObject(objectId)
    if MissionObjects[objectId] then
        MissionObjects[objectId] = nil
        TriggerClientEvent("prp-boosting:removeLocalObject", -1, objectId)
        self.localObjects[objectId] = nil
    end
end

function Mission:RemoveLocalPed(objectId)
    return self:RemoveLocalObject(objectId)
end

function Mission:SetLocalObjectAnim(objectId, anim)
    if MissionObjects[objectId] then
        MissionObjects[objectId].anim = anim
        TriggerClientEvent("prp-boosting:setLocalObjectAnim", -1, objectId, anim)
    end
end

function Mission:AddLocalObjectTarget(objectId, targetName, targetOptions)
    if MissionObjects[objectId] then
        if not MissionObjects[objectId].targets then MissionObjects[objectId].targets = {} end
        MissionObjects[objectId].targets[targetName] = targetOptions
        TriggerClientEvent("prp-boosting:addLocalObjectTarget", -1, objectId, targetName, targetOptions)
    end
end

function Mission:RemoveLocalObjectTarget(objectId, targetName)
    if MissionObjects[objectId] then
        if MissionObjects[objectId].targets and MissionObjects[objectId].targets[targetName] then
            MissionObjects[objectId].targets[targetName] = nil
            TriggerClientEvent("prp-boosting:removeLocalObjectTarget", -1, objectId, targetName)
        end
    end
end

function Mission:AddTargetOnVehicle(vehNetId, targetName, targetOptions)
    if not self.vehTargets then self.vehTargets = {} end
    if not self.vehTargets[vehNetId] then self.vehTargets[vehNetId] = {} end
    self.vehTargets[vehNetId][targetName] = targetOptions
    TriggerClientEvent("prp-boosting:addVehicleTarget", -1, self.taskId, vehNetId, targetName, targetOptions)
end

function Mission:RemoveTargetOnVehicle(vehNetId, targetName)
    if not self.vehTargets then return end
    if self.vehTargets[vehNetId] then
        self.vehTargets[vehNetId][targetName] = nil
        TriggerClientEvent("prp-boosting:removeVehicleTarget", -1, self.taskId, vehNetId, targetName)
    end
end

function Mission:Timeout()
    self:Cancel()
    LoadedBoostingContracts[self.contractId]:Fail()
end

function Mission:NpcCheck(npcLocations, forceSpawn, guardDistance, neutral)
    local npcConfig = Config.NpcConfig[LoadedBoostingContracts[self.contractId].vehicleClass]
    if self.npcSpawned or not npcConfig then return end
    
    local pedsToSpawn = {}
    for _, coords in pairs(npcLocations) do
        if math.random(1, 100) <= npcConfig.spawnChance or forceSpawn then
            local weaponHash = WeightedRandom(npcConfig.weapons, "weapon")
            local pedModel = WeightedRandom(npcConfig.models, "model")
            table.insert(pedsToSpawn, { coords = coords, weapon = weaponHash, model = pedModel, guardDistance = guardDistance, isNeutral = neutral })
        end
    end
    
    local ownerSource = bridge.fw.getSrcFromIdentifier(self.stateId)
    if not ownerSource then return end
    
    local netIds = lib.callback.await("prp-boosting:spawnPeds", ownerSource, pedsToSpawn, self.taskId)
    if netIds then
        self.npcNetIds = netIds
        self.npcSpawned = true
    end
end

function Mission:SetNpcsAggresive()
    if not self.npcNetIds then return end
    for _, netId in pairs(self.npcNetIds) do
        local entity = NetworkGetEntityFromNetworkId(netId)
        if DoesEntityExist(entity) then
            TriggerClientEvent("prp-boosting:setPedAggresive", NetworkGetEntityOwner(entity), netId)
        end
    end
end

function Mission:StartLocalPedDialog(source, objectId, pedName, title, dialog, options)
    local dialogData = {
        id = "__BOOSTING__" .. self.contractId .. "__" .. self.taskId,
        center = true,
        pedName = pedName,
        title = title,
        dialog = dialog,
        options = options,
    }

    return lib.callback.await("prp-boosting:startPedDialog", source, objectId, dialogData)
end

Citizen.CreateThread(function()
    local tickId = 0
    while true do
        tickId = (tickId + 1) % 101
        for _, mission in pairs(Missions) do
            local contract = LoadedBoostingContracts[mission.contractId]
            if contract and contract.missions[mission.taskContractId].active and mission.OnTick and mission.enableTick and not mission.performingTick then
                Citizen.CreateThread(function()
                    mission.performingTick = true
                    local success, err = pcall(mission.OnTick, mission, mission.stateId, contract, mission.taskId, tickId)
                    mission.performingTick = false
                    if not success then
                        print("ERROR DURING MISSION TICK", err)
                        mission:Fail()
                    end
                end)
            end
            
            if mission:GetMetadata().timeout and os.time() - mission.startTime > mission:GetMetadata().timeout then
                mission:Timeout()
            end
        end
        Citizen.Wait(100)
    end
end)

AddEventHandler("onResourceStop", function(resourceName)
    if resourceName == GetCurrentResourceName() then
        for _, mission in pairs(Missions) do
            mission:Destroy(mission.stateId)
        end
    end
end)

function GetActiveMissionByStateId(stateId)
    local identifier = tostring(stateId)
    local contractId = ContractMembers[identifier]
    if not contractId then return nil end
    
    local contract = LoadBoostingContract(contractId)
    if not contract then return nil end
    
    for _, task in pairs(contract.missions) do
        if task.active then
            return LoadMission(contract.id, task.id, identifier)
        end
    end
end

RegisterNetEvent("prp-characters:server:characterSelected", function(source, stateId)
    Citizen.Wait(300)
    TriggerClientEvent("prp-boosting:syncMissionObjects", source, MissionObjects)
    
    local vehicleTargets = {}
    for objId, objData in pairs(MissionObjects) do
        if objData.vehTargets then
            vehicleTargets[objId] = objData.vehTargets
        end
    end
    
    if next(vehicleTargets) then
        TriggerClientEvent("prp-boosting:syncVehicleTargets", source, vehicleTargets)
    end
end)

AddEventHandler("prp-base:activityCompleted", function(source, activityName, count)
    local stateId = bridge.fw.getIdentifier(source)
    local mission = GetActiveMissionByStateId(stateId)
    if mission and mission.OnActivityEvent then
        mission:OnActivityEvent(stateId, activityName, count)
    end
end)

function SpawnVeh(src, model, coords)
    local vehicle, plate = exports["prp-bridge"]:SpawnTemporaryVehicle({
        model = model,
        coords = coords.xyz,
        heading = coords.w,
        plate = lib.string.random("........"):upper()
    })

    if not vehicle then
        if Config.Debug then
            print("[DEBUG] prp-bridge:SpawnTemporaryVehicle failed to spawn vehicle for model: " .. tostring(model))
        end
        return nil
    end

    local vin = lib.string.random("................."):upper()
    local vehState = Entity(vehicle).state
    vehState.VIN = vin
    bridge.vfuel.set(src, vehicle, 100)
    SetEntityOrphanMode(vehicle, 2)

    return { veh = vehicle, VIN = vin }
end

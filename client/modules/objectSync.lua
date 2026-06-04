local MissionObject = {}
MissionObject.__index = MissionObject

MissionObjects = {}
local isObjectThreadRunning = false

RegisterNetEvent("prp-boosting:createLocalObject", function(objectId, data)
    if MissionObjects[objectId] then
        MissionObjects[objectId]:Destroy()
    end
    
    local obj = setmetatable(data, MissionObject)
    obj.objectId = objectId
    MissionObjects[objectId] = obj
    
    if not isObjectThreadRunning then
        EnsureObjectThread()
    end
end)

RegisterNetEvent("prp-boosting:removeLocalObject", function(objectId)
    if MissionObjects[objectId] then
        MissionObjects[objectId]:Destroy()
    end
end)

RegisterNetEvent("prp-boosting:removeMissionObjects", function(missionId)
    for _, obj in pairs(MissionObjects) do
        if obj.missionId == missionId then
            obj.markAsDestroy = true
        end
    end
end)

RegisterNetEvent("prp-boosting:syncMissionObject", function(objects)
    objects = objects or {}
    for objectId, data in pairs(objects) do
        if MissionObjects[objectId] then
            MissionObjects[objectId]:Destroy()
        end
        local obj = setmetatable(data, MissionObject)
        obj.objectId = objectId
        MissionObjects[objectId] = obj
    end
end)

RegisterNetEvent("prp-boosting:setLocalObjectAnim", function(objectId, animData)
    if MissionObjects[objectId] then
        MissionObjects[objectId]:SetAnim(animData)
    end
end)

RegisterNetEvent("prp-boosting:addLocalObjectTarget", function(objectId, targetName, targetData)
    local obj = MissionObjects[objectId]
    if obj then
        obj.targets = obj.targets or {}
        obj:AddTarget(targetName, targetData)
    end
end)

RegisterNetEvent("prp-boosting:removeLocalObjectTarget", function(objectId, targetName)
    if MissionObjects[objectId] then
        MissionObjects[objectId]:RemoveTarget(targetName)
    end
end)

function EnsureObjectThread()
    if isObjectThreadRunning then return end
    isObjectThreadRunning = true
    
    Citizen.CreateThread(function()
        while next(MissionObjects) do
            local playerCoords = GetEntityCoords(PlayerPedId())
            
            for _, obj in pairs(MissionObjects) do
                local distance = #(playerCoords - obj.coords.xyz)
                
                if not obj.entity then
                    if distance < 300.0 then
                        obj:Spawn()
                    end
                elseif distance > 300.0 then
                    obj:DeleteEntity()
                end
            end
            
            Citizen.Wait(100)
        end
        isObjectThreadRunning = false
    end)
end

function MissionObject:Spawn()
    if not LoadModel(self.model) then return end
    
    if self.type == "ped" then
        self.entity = CreatePed(0, self.model, self.coords.xyz, self.coords.w, false, false)
    else
        self.entity = CreateObject(self.model, self.coords.xyz, false, false, false)
    end
    
    while not DoesEntityExist(self.entity) do Citizen.Wait(0) end
    
    SetEntityHeading(self.entity, self.coords.w)
    
    if self.freeze then
        FreezeEntityPosition(self.entity, true)
    end
    
    if self.placeOnGround then
        PlaceObjectOnGroundProperly(self.entity)
    end
    
    if self.anim then
        LoadAnimDict(self.anim.dict)
        if self.type == "ped" then
            TaskPlayAnim(self.entity, self.anim.dict, self.anim.name, 1.0, 1.0, -1, self.anim.loop, 1, 0, 0, 0)
        else
            PlayEntityAnim(self.entity, self.anim.name, self.anim.dict, 1.0, self.anim.loop, self.anim.stayInAnim, 0, 0.0, 0)
        end
    end
    
    if self.targets then
        for targetName, targetData in pairs(self.targets) do
            targetData.id = bridge.target.addLocalEntity(self.entity, {
                {
                    name = targetName,
                    icon = targetData.icon,
                    label = targetData.label,
                    onSelect = function()
                        TriggerServerEvent(targetData.event, self.missionId, self.objectId)
                    end,
                    canInteract = function()
                        return CurrentMission and CurrentMission.missionId == self.missionId
                    end
                }
            })
        end
    end
end

function MissionObject:DeleteEntity()
    if self.targets then
        for targetName, _ in pairs(self.targets) do
            bridge.target.removeLocalEntity(self.entity, targetName)
        end
    end
    
    if self.entity and DoesEntityExist(self.entity) then
        DeleteEntity(self.entity)
    end
    
    self.entity = nil
    
    if self.markAsDestroy then
        MissionObjects[self.objectId] = nil
    end
end

function MissionObject:Destroy()
    self:DeleteEntity()
    MissionObjects[self.objectId] = nil
end

function MissionObject:SetAnim(animData)
    if not animData and self.anim then
        StopEntityAnim(self.entity, self.anim.name, self.anim.dict, 0.0)
    end
    
    self.anim = animData
    if self.anim and self.entity and DoesEntityExist(self.entity) then
        LoadAnimDict(self.anim.dict)
        PlayEntityAnim(self.entity, self.anim.name, self.anim.dict, 1.0, self.anim.loop, self.anim.stayInAnim, 0, 0.0, 0)
    end
end

function MissionObject:AddTarget(targetName, targetData)
    self.targets[targetName] = targetData
    if self.entity then
        bridge.target.addLocalEntity(self.entity, {
            {
                name = targetName,
                icon = targetData.icon,
                label = targetData.label,
                onSelect = function()
                    TriggerServerEvent(targetData.event, self.missionId, self.objectId)
                end,
                canInteract = function()
                    return CurrentMission and CurrentMission.missionId == self.missionId
                end
            }
        })
    end
end

function MissionObject:RemoveTarget(targetName)
    if self.targets[targetName] then
        if self.entity then
            bridge.target.removeLocalEntity(self.entity, targetName)
        end
        self.targets[targetName] = nil
    end
end

function LoadModel(model)
    if IsModelValid(model) then
        RequestModel(model)
        while not HasModelLoaded(model) do Citizen.Wait(0) end
        return true
    end
    return false
end

function LoadAnimDict(dict)
    if not HasAnimDictLoaded(dict) then
        RequestAnimDict(dict)
        while not HasAnimDictLoaded(dict) do Citizen.Wait(0) end
    end
    return true
end

AddEventHandler("onResourceStop", function(resourceName)
    if resourceName == GetCurrentResourceName() then
        for _, obj in pairs(MissionObjects) do
            obj:Destroy()
        end
    end
end)


local isMinigameActive = false
local minigameProgress = 0

RegisterNetEvent("prp-boosting:attachVehicleOnToTrailer", function(trailerNetId, vehicleNetId, offsetData)
    while not NetworkDoesNetworkIdExist(trailerNetId) or not NetworkDoesNetworkIdExist(vehicleNetId) do
        Citizen.Wait(0)
    end
    
    local trailer = NetworkGetEntityFromNetworkId(trailerNetId)
    local vehicle = NetworkGetEntityFromNetworkId(vehicleNetId)
    
    while not DoesEntityExist(trailer) or not DoesEntityExist(vehicle) do
        Citizen.Wait(0)
    end
    
    local trailerRot = GetEntityRotation(trailer)
    SetEntityRotation(vehicle, trailerRot.x + offsetData.rot.x, trailerRot.y + offsetData.rot.y, trailerRot.z + offsetData.rot.z, 2, true)
    
    local boneIndex = 0
    if offsetData.bone then
        boneIndex = GetEntityBoneIndexByName(trailer, offsetData.bone)
        if boneIndex == -1 then boneIndex = 0 end
    end
    
    AttachEntityToEntity(vehicle, trailer, boneIndex, offsetData.coords.x, offsetData.coords.y, offsetData.coords.z, offsetData.rot.y, offsetData.rot.x, offsetData.rot.z, true, true, true, true, 2, true)
end)

RegisterNetEvent("prp-boosting:detachEntity", function(netId)
    while not NetworkDoesNetworkIdExist(netId) do Citizen.Wait(0) end
    local entity = NetworkGetEntityFromNetworkId(netId)
    while not DoesEntityExist(entity) do Citizen.Wait(0) end
    
    DetachEntity(entity, true, true)
end)

AddEventHandler("prp-minigames:buttonMash:sendProgress", function(progress)
    if not isMinigameActive then return end
    if progress > minigameProgress then
        minigameProgress = progress
    end
end)

lib.callback.register("prp-boosting:boltCutterAnim", function(containerNetId)
    while not NetworkDoesNetworkIdExist(containerNetId) do Citizen.Wait(0) end
    local container = NetworkGetEntityFromNetworkId(containerNetId)
    while not DoesEntityExist(container) do Citizen.Wait(0) end
    
    minigameProgress = 0
    isMinigameActive = true
    
    local playerPed = PlayerPedId()
    local playerCoords = GetEntityCoords(playerPed)
    local animDict = "anim@scripted@heist@ig4_bolt_cutters@male@"
    
    local targetPos = GetOffsetFromEntityInWorldCoords(container, 1.0, -7.5, 0.0)
    local scenePos = vector3(targetPos.x, targetPos.y, playerCoords.z + 0.2)
    
    LoadAnimDict(animDict)
    local cutterModel = `ch_prop_ch_bolt_cutter_01`
    local bagModel = `hei_p_m_bag_var22_arm_s`
    
    LoadModel(cutterModel)
    LoadModel(bagModel)
    
    local cutter = CreateObject(cutterModel, playerCoords, true, true, false)
    local bag = CreateObject(bagModel, playerCoords, true, true, false)
    
    Citizen.Wait(50)
    
    Citizen.CreateThread(function()
        bridge.minigames.play("buttonMash", { cpsRequired = 3.0, button = "e" })
    end)
    
    TriggerServerEvent("prp-boosting:containerOpening", NetworkGetNetworkIdFromEntity(cutter), NetworkGetNetworkIdFromEntity(bag))
    
    local scene = NetworkCreateSynchronisedScene(scenePos, GetEntityRotation(container), 2, true, false, 1.0, 0, 1.3)
    NetworkAddPedToSynchronisedScene(playerPed, scene, animDict, "action_male", 4.0, -4.0, 1033, 0, 1000.0, 0)
    NetworkAddEntityToSynchronisedScene(cutter, scene, animDict, "action_cutter", 1.0, -1.0, 1148846080)
    NetworkAddEntityToSynchronisedScene(bag, scene, animDict, "action_bag", 1.0, -1.0, 1148846080)
    
    NetworkStartSynchronisedScene(scene)
    Citizen.Wait(3000)
    
    local success = minigameProgress >= 1.0
    bridge.minigames.stop()
    
    if success then
        Citizen.Wait(2750)
    end
    
    isMinigameActive = false
    NetworkStopSynchronisedScene(scene)
    DeleteEntity(bag)
    DeleteEntity(cutter)
    
    return success
end)

lib.callback.register("prp-boosting:isCarInTrailer", function(trailerNetId, vehicleNetId)
    while not NetworkDoesNetworkIdExist(trailerNetId) or not NetworkDoesNetworkIdExist(vehicleNetId) do
        Citizen.Wait(0)
    end
    
    local trailer = NetworkGetEntityFromNetworkId(trailerNetId)
    local vehicle = NetworkGetEntityFromNetworkId(vehicleNetId)
    
    while not DoesEntityExist(trailer) or not DoesEntityExist(vehicle) do
        Citizen.Wait(0)
    end
    
    return IsEntityTouchingEntity(vehicle, trailer)
end)


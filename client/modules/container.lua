local containerModels = {
    `p_angle_grinder_01_s`,
    `prop_cs_heist_bag_02`
}

RegisterNetEvent("prp-boosting:containerOpen", function(coords)
    while not RequestScriptAudioBank("dlc_tuner/dlc_tuner_generic", false) do
        Citizen.Wait(0)
    end
    
    local animDict = "anim@scripted@player@mission@tunf_train_ig1_container_p1@male@"
    RequestAnimDict(animDict)
    while not HasAnimDictLoaded(animDict) do Citizen.Wait(0) end
    
    for _, model in ipairs(containerModels) do
        RequestModel(model)
        while not HasModelLoaded(model) do Citizen.Wait(0) end
    end
    
    local playerPed = PlayerPedId()
    if GetCurrentPedWeapon(playerPed, false) ~= `WEAPON_UNARMED` then
        SetCurrentPedWeapon(playerPed, `WEAPON_UNARMED`, true)
    end
    
    local grinder = CreateObject(`p_angle_grinder_01_s`, coords.x, coords.y, coords.z, true, true, true)
    local bag = CreateObject(`prop_cs_heist_bag_02`, coords.x, coords.y, coords.z, true, true, true)
    
    TriggerServerEvent("prp-boosting:containerOpening", NetworkGetNetworkIdFromEntity(grinder), NetworkGetNetworkIdFromEntity(bag))
    
    local scene = NetworkCreateSynchronisedScene(coords.x, coords.y, coords.z, 0.0, 0.0, coords.w, 2, false, false, 1.0, 0, 1.0)
    NetworkAddPedToSynchronisedScene(playerPed, scene, animDict, "action", 1.0, -4.0, 1, 16, 1148846080, 0)
    NetworkAddEntityToSynchronisedScene(grinder, scene, animDict, "action_angle_grinder", 4.0, -4.0, 13)
    NetworkAddEntityToSynchronisedScene(bag, scene, animDict, "action_bag", 4.0, -4.0, 13)
    
    NetworkStartSynchronisedScene(scene)
    
    local particleEffect = nil
    
    while true do
        local scenePhase = GetSynchronizedScenePhase(NetworkGetLocalSceneFromNetworkId(scene))
        if scenePhase >= 0.99 then
            break
        end
        
        if HasAnimEventFired(playerPed, -1953940906) then
            if not HasNamedPtfxAssetLoaded("scr_tn_tr") then
                RequestNamedPtfxAsset("scr_tn_tr")
                while not HasNamedPtfxAssetLoaded("scr_tn_tr") do Citizen.Wait(0) end
            end
            
            if not DoesParticleFxLoopedExist(particleEffect) then
                UseParticleFxAsset("scr_tn_tr")
                particleEffect = StartNetworkedParticleFxLoopedOnEntity("scr_tn_tr_angle_grinder_sparks", grinder, 0.0, 0.25, 0.0, 0.0, 0.0, 0.0, 1.0)
            end
        elseif HasAnimEventFired(playerPed, -258875766) then
            if DoesParticleFxLoopedExist(particleEffect) then
                StopParticleFxLooped(particleEffect, false)
                particleEffect = nil
            end
        end
        
        Citizen.Wait(0)
    end
    
    DeleteEntity(grinder)
    DeleteEntity(bag)
    
    for _, model in ipairs(containerModels) do
        SetModelAsNoLongerNeeded(model)
    end
end)


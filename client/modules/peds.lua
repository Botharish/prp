Citizen.CreateThread(function()
    AddRelationshipGroup("boosting_guard")
end)

lib.callback.register("prp-boosting:spawnPeds", function(pedsData)
    local spawnedPedNetIds = {}
    
    for _, data in pairs(pedsData) do
        if LoadModel(data.model) then
            local ped = CreatePed(0, data.model, data.coords.xyz, data.coords.w, true, true)
            
            if not data.isNeutral then
                SetPedRelationshipGroupHash(ped, joaat("boosting_guard"))
            end
            
            SetPedCombatAttributes(ped, 46, true)
            SetPedCombatAttributes(ped, 5, true)
            SetPedCanRagdoll(ped, false)
            SetPedCanRagdollFromPlayerImpact(ped, false)
            
            if data.weapon and data.weapon ~= `WEAPON_UNARMED` then
                GiveWeaponToPed(ped, data.weapon, 9999, false, true)
                SetPedInfiniteAmmo(ped, true, data.weapon)
                SetCurrentPedWeapon(ped, data.weapon, true)
            end
            
            while not DoesEntityExist(ped) do Citizen.Wait(0) end
            
            if data.guardDistance and data.guardDistance > 0 then
                TaskGuardCurrentPosition(ped, data.guardDistance, data.guardDistance, 1)
            end
            
            table.insert(spawnedPedNetIds, NetworkGetNetworkIdFromEntity(ped))
        end
    end
    
    return spawnedPedNetIds
end)

RegisterNetEvent("prp-boosting:setPedAggresive", function(netId)
    local ped = NetworkGetEntityFromNetworkId(netId)
    if ped and DoesEntityExist(ped) then
        SetPedRelationshipGroupHash(ped, joaat("boosting_guard"))
        SetPedCombatAttributes(ped, 46, true)
        SetPedCombatAttributes(ped, 5, true)
    end
end)

lib.callback.register("prp-boosting:startPedDialog", function(source, data)
    local options = {}
    for i, opt in ipairs(data.options) do
        options[i] = {
            label = opt.text,
            description = opt.description,
            close = true
        }
    end
    
    local p = promise.new()
    lib.registerMenu({
        id = "boosting_ped_dialog",
        title = data.dialog or "",
        options = options,
        onClose = function()
            p:resolve(nil)
        end
    }, function(selected)
        p:resolve(selected)
    end)
    
    lib.showMenu("boosting_ped_dialog")
    return Citizen.Await(p)
end)

RegisterNetEvent("prp-boosting:pedEnterVehicle", function(pedNetId, vehicleNetId, seatIndex)
    local ped = NetworkGetEntityFromNetworkId(pedNetId)
    local vehicle = NetworkGetEntityFromNetworkId(vehicleNetId)
    
    if ped and vehicle and DoesEntityExist(ped) and DoesEntityExist(vehicle) then
        if not NetworkHasControlOfEntity(ped) then
            NetworkRequestControlOfEntity(ped)
            while not NetworkHasControlOfEntity(ped) do Citizen.Wait(0) end
        end
        if not NetworkHasControlOfEntity(vehicle) then
            NetworkRequestControlOfEntity(vehicle)
            while not NetworkHasControlOfEntity(vehicle) do Citizen.Wait(0) end
        end
        
        TaskEnterVehicle(ped, vehicle, 30000, seatIndex, 1.0, 1, 0)
    end
end)

lib.callback.register("prp-boosting:triggerTrap", function(vehicleNetId, pedNetId, targetCoords)
    local vehicle = NetworkGetEntityFromNetworkId(vehicleNetId)
    local ped = NetworkGetEntityFromNetworkId(pedNetId)
    
    if not vehicle or not ped or not DoesEntityExist(vehicle) or not DoesEntityExist(ped) then
        return false
    end
    
    if not NetworkHasControlOfEntity(ped) then
        NetworkRequestControlOfEntity(ped)
        while not NetworkHasControlOfEntity(ped) do Citizen.Wait(0) end
    end
    if not NetworkHasControlOfEntity(vehicle) then
        NetworkRequestControlOfEntity(vehicle)
        while not NetworkHasControlOfEntity(vehicle) do Citizen.Wait(0) end
    end
    
    SetVehicleEngineOn(vehicle, false, true, false)
    TaskVehicleDriveToCoord(ped, vehicle, targetCoords.x, targetCoords.y, targetCoords.z, 10.0, 1, GetEntityModel(vehicle), 16777216, 1.0, true)
    
    local timer = GetGameTimer()
    while #(GetEntityCoords(vehicle).xy - targetCoords.xy) > 4.0 do
        Citizen.Wait(500)
        if GetGameTimer() - timer > 60000 then 
            break
        end
    end
    
    SetVehicleEngineHealth(vehicle, -1000.0)
    SetVehiclePetrolTankHealth(vehicle, -1000.0)
    SetVehicleExplodesOnHighExplosionDamage(vehicle, true)
    NetworkExplodeVehicle(vehicle, true, false, false)
    
    return true
end)


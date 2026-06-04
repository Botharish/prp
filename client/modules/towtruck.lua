local isTowTruckThreadRunning = false

RegisterNetEvent("prp-boosting:towTruckWaitingThread", function(missionId, netId)
    if CurrentMission and CurrentMission.missionId == missionId then
        EnsureTowTruckWaitingThread(missionId, netId)
    end
end)

function EnsureTowTruckWaitingThread(missionId, netId)
    if isTowTruckThreadRunning then return end
    isTowTruckThreadRunning = true
    
    Citizen.CreateThread(function()
        while true do
            if not CurrentMission or CurrentMission.missionId ~= missionId then
                break
            end
            
            local playerPed = PlayerPedId()
            local towTruck = GetVehiclePedIsIn(playerPed, false)
            local targetVehicle = NetworkGetEntityFromNetworkId(netId)
            
            if DoesEntityExist(towTruck) and DoesEntityExist(targetVehicle) then
                if GetEntityAttachedToTowTruck(towTruck) == targetVehicle then
                    TriggerServerEvent("prp-boosting:towTruckAttached", missionId)
                    break
                end
            end
            
            Citizen.Wait(1000)
        end
        isTowTruckThreadRunning = false
    end)
end

lib.callback.register("prp-boosting:isVehicleAttachedToTowTruck", function(netId)
    local playerPed = PlayerPedId()
    local towTruck = GetVehiclePedIsIn(playerPed, false)
    local targetVehicle = NetworkGetEntityFromNetworkId(netId)
    
    if DoesEntityExist(towTruck) and DoesEntityExist(targetVehicle) then
        return GetEntityAttachedToTowTruck(towTruck) == targetVehicle
    end
    
    return false
end)


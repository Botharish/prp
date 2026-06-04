local isCargobobThreadRunning = false

RegisterNetEvent("prp-boosting:cargobobWaitingThread", function(missionId, netId)
    if CurrentMission and CurrentMission.missionId == missionId then
        EnsureCargobobWaitingThread(missionId, netId)
    end
end)

function EnsureCargobobWaitingThread(missionId, netId)
    if isCargobobThreadRunning then return end
    isCargobobThreadRunning = true
    
    Citizen.CreateThread(function()
        while true do
            if not CurrentMission or CurrentMission.missionId ~= missionId then
                break
            end
            
            local playerPed = PlayerPedId()
            local currentVehicle = GetVehiclePedIsIn(playerPed, false)
            local targetVehicle = NetworkGetEntityFromNetworkId(netId)
            
            if DoesEntityExist(currentVehicle) and DoesEntityExist(targetVehicle) then
                if IsVehicleAttachedToCargobob(currentVehicle, targetVehicle) then
                    TriggerServerEvent("prp-boosting:cargobobAttached", missionId)
                    break
                end
            end
            
            Citizen.Wait(1000)
        end
        isCargobobThreadRunning = false
    end)
end

lib.callback.register("prp-boosting:isVehicleAttachedToCargobob", function(netId)
    local playerPed = PlayerPedId()
    local currentVehicle = GetVehiclePedIsIn(playerPed, false)
    local targetVehicle = NetworkGetEntityFromNetworkId(netId)
    
    if DoesEntityExist(currentVehicle) and DoesEntityExist(targetVehicle) then
        return IsVehicleAttachedToCargobob(currentVehicle, targetVehicle)
    end
    
    return false
end)


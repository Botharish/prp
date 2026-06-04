local cachedPlayerPed = PlayerPedId()
lib.onCache("ped", function(ped)
    cachedPlayerPed = ped
end)

local isCaseThreadRunning = false

RegisterNetEvent("prp-boosting:ensureCaseThread", function(vehNetId)
    if not CurrentMission then return end
    CurrentMission.vehNetId = vehNetId
    EnsureCaseThread()
end)

function EnsureCaseThread()
    if isCaseThreadRunning then return end
    isCaseThreadRunning = true
    
    Citizen.CreateThread(function()
        local lastPingTime = 0
        local isRadarEnabled = false
        
        while CurrentMission and next(CurrentMission) do
            local currentWeapon = GetSelectedPedWeapon(cachedPlayerPed)
            local scannerWeapon = `WEAPON_BRIEFCASE`
            
            if currentWeapon == scannerWeapon then
                local currentTime = GetGameTimer()
                if currentTime - lastPingTime > 2000 then
                    if IsPedTryingToEnterALockedVehicle(cachedPlayerPed) then
                        local tryingVehicle = GetVehiclePedIsTryingToEnter(cachedPlayerPed)
                        local targetVehicle = NetworkGetEntityFromNetworkId(CurrentMission.vehNetId)
                        
                        if tryingVehicle == targetVehicle then
                            Citizen.Wait(300)
                            lastPingTime = GetGameTimer()
                            TriggerServerEvent("prp-boosting:caseVehiclePing", CurrentMission.missionId)
                        end
                    end
                end
                
                if not isRadarEnabled then
                    isRadarEnabled = true
                    DisplayRadar(true)
                end
            else
                if not IsPedInAnyVehicle(PlayerPedId(), false) and isRadarEnabled then
                    isRadarEnabled = false
                    DisplayRadar(false)
                end
            end
            
            if currentWeapon == scannerWeapon and not IsPedInAnyVehicle(PlayerPedId(), false) then
                Citizen.Wait(0)
            else
                isRadarEnabled = false
                Citizen.Wait(1000)
            end
        end
        isCaseThreadRunning = false
    end)
end

RegisterNetEvent("prp-boosting:pingCaseBlip", function(coords, radius, color)
    local blip = AddBlipForRadius(coords.x, coords.y, coords.z, radius)
    SetBlipColour(blip, color or 1)
    SetBlipAlpha(blip, 128)
    
    local duration = (radius / 50.0) * 1000
    local startTime = GetGameTimer()
    
    while GetGameTimer() - startTime < duration + 1000 do
        local elapsed = GetGameTimer() - startTime
        local scaleProgress = (elapsed / duration) + 0.2
        local alphaProgress = 1.0 - (elapsed / duration)
        
        SetBlipScale(blip, math.min(radius * scaleProgress, radius))
        SetBlipAlpha(blip, math.max(math.floor(128 * alphaProgress), 0))
        
        Citizen.Wait(0)
    end
    
    Citizen.Wait(500)
    RemoveBlip(blip)
end)


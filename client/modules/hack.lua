local activeTrackers = {}
local isTrackerThreadRunning = false

RegisterNetEvent("prp-boosting:hack:trackerUpdate", function(data)
    local missionId = data[1]
    local netId = data[2]
    local coords = data[3]
    local label = data[4]
    local interval = data[5]
    local color = data[6]
    
    local tracker = activeTrackers[missionId]
    
    if tracker then
        tracker.lastUpdate = GetGameTimer()
        SetBlipCoords(tracker.blip, coords.x, coords.y, coords.z)
    else
        local blip = AddBlipForCoord(coords.x, coords.y, coords.z)
        SetBlipSprite(blip, 227)
        SetBlipColour(blip, color)
        SetBlipScale(blip, 0.8)
        SetBlipAsShortRange(blip, true)
        
        BeginTextCommandSetBlipName("STRING")
        AddTextComponentString(locale("TRACKER_WITH_LABEL", label))
        EndTextCommandSetBlipName(blip)
        
        activeTrackers[missionId] = {
            netId = netId,
            blip = blip,
            lastUpdate = GetGameTimer(),
            pingInterval = interval * 1000
        }
    end
    
    EnsureHackBlipThread()
end)

function EnsureHackBlipThread()
    if isTrackerThreadRunning then return end
    isTrackerThreadRunning = true
    
    Citizen.CreateThread(function()
        while next(activeTrackers) do
            local currentTime = GetGameTimer()
            
            for missionId, tracker in pairs(activeTrackers) do
                local timeSinceUpdate = currentTime - tracker.lastUpdate
                local expireTime = tracker.pingInterval * 2
                
                if timeSinceUpdate > expireTime then
                    RemoveBlip(tracker.blip)
                    activeTrackers[missionId] = nil
                else
                    local alphaFactor = math.min(1.0, 1.0 - ((timeSinceUpdate - tracker.pingInterval) / tracker.pingInterval))
                    SetBlipAlpha(tracker.blip, math.floor(alphaFactor * 255))
                end
            end
            
            Citizen.Wait(100)
        end
        isTrackerThreadRunning = false
    end)
end


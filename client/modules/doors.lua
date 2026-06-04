local doorInteractions = {}

function SetupDoor(doorId, data)
    local doorHash = joaat("boosting_door_" .. doorId)
    AddDoorToSystem(doorHash, data.model, data.coords.x, data.coords.y, data.coords.z, false, false, false)
    DoorSystemSetDoorState(doorHash, 4, false, false)
end

RegisterNetEvent("prp-boosting:setDoorClosed", function(doorId, data)
    SetupDoor(doorId, data)
end)

RegisterNetEvent("prp-boosting:removeDoor", function(doorId)
    local doorHash = joaat("boosting_door_" .. doorId)
    RemoveDoorFromSystem(doorHash)
    
    if doorInteractions[doorId] then
        bridge.target.removeModel({ doorInteractions[doorId] }, "boosting_door_" .. doorId)
        doorInteractions[doorId] = nil
    end
end)

RegisterNetEvent("prp-boosting:setDoorStates", function(doors)
    for doorId, data in pairs(doors) do
        SetupDoor(doorId, data)
    end
end)

RegisterNetEvent("prp-boosting:createDoorInteraction", function(doorId, centerCoords, model, label, eventName)
    if doorInteractions[doorId] then return end
    
    doorInteractions[doorId] = model
    
    bridge.target.addModel({ model }, {
        {
            name = "boosting_door_" .. doorId,
            icon = "fas fa-door-open",
            label = label or "Open Door",
            onSelect = function()
                TriggerServerEvent(eventName, CurrentMission and CurrentMission.missionId, doorId)
            end,
            canInteract = function(entity, distance, coords, name, bone)
                return #(coords - centerCoords) < 10.0
            end
        }
    })
end)


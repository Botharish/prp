local garageInteractions = {}

function SetupGarageDoor(garageId, data)
    local doorHash = joaat("boosting_garage_" .. garageId)
    AddDoorToSystem(doorHash, data.model, data.coords.x, data.coords.y, data.coords.z, false, false, false)
    DoorSystemSetDoorState(doorHash, 4, false, false)
end

RegisterNetEvent("prp-boosting:setGarageClosed", function(garageId, data)
    SetupGarageDoor(garageId, data)
end)

RegisterNetEvent("prp-boosting:removeGarage", function(garageId)
    local doorHash = joaat("boosting_garage_" .. garageId)
    RemoveDoorFromSystem(doorHash)
    
    if garageInteractions[garageId] then
        bridge.target.removeModel({ garageInteractions[garageId] }, "boosting_garage_" .. garageId)
        garageInteractions[garageId] = nil
    end
end)

RegisterNetEvent("prp-boosting:setGarageStates", function(garages)
    for garageId, data in pairs(garages) do
        SetupGarageDoor(garageId, data)
    end
end)

RegisterNetEvent("prp-boosting:createGarageInteraction", function(garageId, centerCoords, model)
    if garageInteractions[garageId] then return end
    
    garageInteractions[garageId] = model
    
    bridge.target.addModel({ model }, {
        {
            name = "boosting_garage_" .. garageId,
            icon = "fas fa-door-open",
            label = locale("OPEN_GARAGE"),
            onSelect = function()
                TriggerServerEvent("prp-boosting:openGarage", CurrentMission and CurrentMission.missionId, garageId)
            end,
            canInteract = function(entity, distance, coords, name, bone)
                return #(coords - centerCoords) < 10.0
            end
        }
    })
end)


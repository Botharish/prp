local chopShopZones = {}

local boneTargetLabels = {
    bonnet = locale("BONE_TARGET_REMOVE_OPTION", locale("Bonnet")),
    boot = locale("BONE_TARGET_REMOVE_OPTION", locale("Boot")),
    door_dside_f = locale("BONE_TARGET_REMOVE_OPTION", locale("Door")),
    door_dside_r = locale("BONE_TARGET_REMOVE_OPTION", locale("Door")),
    door_pside_f = locale("BONE_TARGET_REMOVE_OPTION", locale("Door")),
    door_pside_r = locale("BONE_TARGET_REMOVE_OPTION", locale("Door")),
    wheel_lf = locale("BONE_TARGET_REMOVE_OPTION", locale("Wheel")),
    wheel_lr = locale("BONE_TARGET_REMOVE_OPTION", locale("Wheel")),
    wheel_rf = locale("BONE_TARGET_REMOVE_OPTION", locale("Wheel")),
    wheel_rr = locale("BONE_TARGET_REMOVE_OPTION", locale("Wheel")),
}

local boneProgressData = {
    bonnet = {
        text = locale("REMOVING_PROGRESS", locale("Bonnet")),
        duration = 5000,
        anim = { dict = "mini@repair", clip = "fixing_a_ped" }
    },
    boot = {
        text = locale("REMOVING_PROGRESS", locale("Boot")),
        duration = 5000,
        anim = { dict = "mini@repair", clip = "fixing_a_ped" }
    },
    door_dside_f = {
        text = locale("REMOVING_PROGRESS", locale("Door")),
        duration = 5000,
        anim = "blowtorch2"
    },
    door_dside_r = {
        text = locale("REMOVING_PROGRESS", locale("Door")),
        duration = 5000,
        anim = "blowtorch2"
    },
    door_pside_f = {
        text = locale("REMOVING_PROGRESS", locale("Door")),
        duration = 5000,
        anim = "blowtorch2"
    },
    door_pside_r = {
        text = locale("REMOVING_PROGRESS", locale("Door")),
        duration = 5000,
        anim = "blowtorch2"
    },
    wheel_lf = {
        text = locale("REMOVING_PROGRESS", locale("Wheel")),
        duration = 5000,
        anim = { dict = "anim@amb@clubhouse@tutorial@bkr_tut_ig3@", clip = "machinic_loop_mechandplayer" }
    },
    wheel_lr = {
        text = locale("REMOVING_PROGRESS", locale("Wheel")),
        duration = 5000,
        anim = { dict = "anim@amb@clubhouse@tutorial@bkr_tut_ig3@", clip = "machinic_loop_mechandplayer" }
    },
    wheel_rf = {
        text = locale("REMOVING_PROGRESS", locale("Wheel")),
        duration = 5000,
        anim = { dict = "anim@amb@clubhouse@tutorial@bkr_tut_ig3@", clip = "machinic_loop_mechandplayer" }
    },
    wheel_rr = {
        text = locale("REMOVING_PROGRESS", locale("Wheel")),
        duration = 5000,
        anim = { dict = "anim@amb@clubhouse@tutorial@bkr_tut_ig3@", clip = "machinic_loop_mechandplayer" }
    },
}

lib.callback.register("prp-boosting:filterVehicleBones", function(netId, bones)
    local vehicle = NetworkGetEntityFromNetworkId(netId)
    local filteredBones = {}
    
    for _, boneName in ipairs(bones) do
        if GetEntityBoneIndexByName(vehicle, boneName) ~= -1 then
            table.insert(filteredBones, boneName)
        end
    end
    
    return filteredBones
end)

RegisterNetEvent("prp-boosting:createChopShopInteractions", function(vehicleNetId, shopId, arg2, arg3, bonesToChop, dropOffCoords)
    local targetOptions = {}
    
    for boneName, _ in pairs(bonesToChop) do
        table.insert(targetOptions, {
            name = "boosting-chop-" .. boneName,
            icon = "fas fa-car",
            distance = 1.0,
            label = boneTargetLabels[boneName],
            bones = { boneName },
            canInteract = function(entity, distance, coords, name, bone)
                local state = Entity(entity).state
                if state.cutBones and state.cutBones[boneName] then
                    return false
                end
                return true
            end,
            onSelect = function()
                local progressData = boneProgressData[boneName]
                local animOptions = {}
                
                if type(progressData.anim) == "string" then
                    animOptions = { anim = progressData.anim }
                else
                    animOptions = {
                        animDict = progressData.anim.dict,
                        anim = progressData.anim.clip,
                        flags = 9
                    }
                end
                
                local success = bridge.fw.progressBar({
                    name = "boosting_chop",
                    duration = progressData.duration,
                    label = progressData.text,
                    useWhileDead = false,
                    canCancel = false,
                    controlDisables = {
                        disableMovement = true,
                        disableCarMovement = true,
                        disableMouse = false,
                        disableCombat = false,
                    },
                    animation = animOptions,
                    disarm = false,
                })
                
                if success then
                    TriggerServerEvent("prp-boosting:removeVehicleBone", CurrentMission and CurrentMission.missionId, boneName)
                end
            end
        })
    end
    
    bridge.target.addEntity({ vehicleNetId }, targetOptions)
    
    chopShopZones[shopId] = bridge.target.addSphereZone({
        coords = dropOffCoords,
        name = "boosting_chopshop_giveitem_" .. shopId,
        radius = 2.0,
        drawSprite = true,
        options = {
            {
                name = "boosting_chopshop_giveitem_" .. shopId,
                icon = "fas fa-car",
                label = locale("PLACE_VEHICLE_PART"),
                distance = 2.0,
                onSelect = function()
                    TriggerServerEvent("prp-boosting:placeChoppedPart", CurrentMission and CurrentMission.missionId)
                end
            }
        }
    })
end)

RegisterNetEvent("prp-boosting:removeChopShopInteractions", function(shopId, vehicleNetId, bonesList)
    if chopShopZones[shopId] then
        bridge.target.removeZone(chopShopZones[shopId])
        chopShopZones[shopId] = nil
    end
    
    local targetNames = {}
    for _, boneName in pairs(bonesList) do
        table.insert(targetNames, "boosting-chop-" .. boneName)
    end
    
    bridge.target.removeEntity({ vehicleNetId }, targetNames)
end)


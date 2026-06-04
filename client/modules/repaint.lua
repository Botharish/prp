local repaintZones = {}

RegisterNetEvent("prp-boosting:createRepaintInteraction", function(zoneId, coords, radius)
    repaintZones[zoneId] = bridge.target.addSphereZone({
        coords = coords,
        name = "boosting_repaint_" .. zoneId,
        radius = radius,
        drawSprite = true,
        options = {
            {
                name = "boosting_repaint_" .. zoneId,
                icon = "fas fa-car",
                label = locale("REPAINT_VEHICLE"),
                canInteract = function(entity, distance, coords, name, bone)
                    if entity and DoesEntityExist(entity) and IsEntityAVehicle(entity) then
                        local state = Entity(entity).state
                        if state.isBoostingVehicle and CurrentMission then
                            return state.isBoostingVehicle == CurrentMission.contractId
                        end
                    end
                    return false
                end,
                onSelect = function()
                    local playerPed = PlayerPedId()
                    local sprayCanModel = `prop_tool_spraycan`
                    
                    if not LoadModel(sprayCanModel) then return end
                    
                    local sprayCan = CreateObject(sprayCanModel, GetEntityCoords(playerPed), true, true, true)
                    AttachEntityToEntity(sprayCan, playerPed, GetPedBoneIndex(playerPed, 57005), 0.12, 0.0, -0.04, -70.0, 0.0, -10.0, true, true, false, false, 1, true)
                    
                    local success = bridge.fw.progressBar({
                        name = "boosting_repaint",
                        duration = 10000,
                        label = locale("REPAINTING_VEHICLE"),
                        useWhileDead = false,
                        canCancel = false,
                        controlDisables = {
                            disableMovement = true,
                            disableCarMovement = true,
                            disableMouse = false,
                            disableCombat = false,
                        },
                        animation = {
                            animDict = "switch@franklin@lamar_tagging_wall",
                            anim = "lamar_tagging_exit_loop_lamar",
                            flags = 9,
                        },
                        disarm = false,
                    })
                    
                    if success then
                        TriggerServerEvent("prp-boosting:repaintVehicle", CurrentMission and CurrentMission.missionId)
                    end
                    
                    DeleteEntity(sprayCan)
                end
            }
        }
    })
end)

RegisterNetEvent("prp-boosting:removeRepaintInteraction", function(zoneId)
    if repaintZones[zoneId] then
        bridge.target.removeZone(repaintZones[zoneId])
        repaintZones[zoneId] = nil
    end
end)


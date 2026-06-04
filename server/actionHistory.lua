ActionHistory = {}

lib.callback.register("prp-boosting:requestActionHistory", function(_)
    return ActionHistory
end)

function AddActionHistory(stateId, actionType, vehicleClass, isSuccess)
    local authorNickname = PlayerUsernames[stateId]
    local newEntry = {
        type = actionType,
        class = vehicleClass,
        success = isSuccess,
        authorName = authorNickname,
    }
    
    table.insert(ActionHistory, newEntry)

    if #ActionHistory > 15 then
        table.remove(ActionHistory, 1)
    end

    TriggerClientEvent("prp-boosting:addActionHistory", -1, newEntry) 
end

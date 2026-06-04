lib.callback.register("prp-boosting:getFakeIdData", function()
    local input = lib.inputDialog(locale("FAKE_ID_INPUT_TITLE"), {
        {
            type = "input",
            label = locale("Name"),
            description = locale("FAKE_ID_INPUT_PARAM_1"),
            required = true,
            min = 3,
            max = 50
        },
        {
            type = "number",
            label = "SID",
            description = locale("STATE_ID"),
            required = true
        },
        {
            type = "select",
            label = locale("Sex"),
            options = {
                { value = 0, label = locale("Male") },
                { value = 1, label = locale("Female") }
            }
        }
    })
    
    if not input then return false end
    
    return {
        name = input[1],
        stateId = input[2],
        gender = input[3]
    }
end)


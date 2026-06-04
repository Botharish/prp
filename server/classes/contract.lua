local BoostingContract = {}
BoostingContract.__index = BoostingContract
LoadedBoostingContracts = {}
ContractMembers = {}

function LoadBoostingContract(contractId, existingResult)
    contractId = tostring(contractId)
    if LoadedBoostingContracts[contractId] then return LoadedBoostingContracts[contractId] end
    
    local result = existingResult or MySQL.single.await("SELECT * FROM boosting_contracts WHERE id = ?", { contractId })
    if not result then return nil end
    
    local self = {}
    self.id = tostring(result.id)
    self.fileName = result.vehicleModel .. "_" .. self.id
    self.contractType = result.contractType or "boosting"
    self.contractTypeLabel = self.contractType
    
    local vehData = Config.Vehicles[result.vehicleModel]
    local manufacturer = vehData and vehData.manufacturer or ""
    local label = vehData and vehData.label or locale("Unknown")
    local typeLabel = self.contractType == "boosting" and locale("CONTRACT_BOOSTING_LABEL") or locale("CONTRACT_VIN_SCRATCH_LABEL")
    
    self.contractFullLabel = string.format("%s %s %s", typeLabel, manufacturer, label)
    self.vehicleModel = result.vehicleModel
    self.vehicleModelLabel = string.format("%s %s", manufacturer, label)
    self.vehicleClass = vehData and vehData.class or result.vehicleClass
    
    self.rewards = {
        amount = result.reward or 0,
        cryptoName = result.cryptoName or "",
        experience = result.experience or 0,
    }
    self.ownerStateId = result.owner
    self.missions = {}
    self.prerequisites = {}
    self.deleted = result.deleted == 1
    self.active = result.active == 1
    self.finished = result.finished == 1
    self.timeoutTime = Config.ContractTimeouts[self.contractType][self.vehicleClass] or -1
    self.startTimestamp = result.startTimestamp and result.startTimestamp / 1000 or nil
    self.addonData = result.addonData and json.decode(result.addonData) or {}
    
    if self.startTimestamp and self.startTimestamp < 1 then
        self.startTimestamp = nil
    end
    
    self.timeout = (self.timeoutTime > 0 and self.startTimestamp) and (self.startTimestamp + self.timeoutTime) or nil
    self.requiredLevel = result.isAdmin == 0 and (Config.LevelForClass[self.vehicleClass] or 0) or 0
    
    if self.addonData and self.addonData.timeout and self.addonData.timeout > 0 then
        self.timeoutTime = self.addonData.timeout
        self.timeout = self.startTimestamp and (self.startTimestamp + self.timeoutTime) or nil
    end
    
    self.isHarderHacks = self.addonData and self.addonData.isHarderHacks or false
    self.penaltyPercent = 0
    self.maxPlayers = Config.MaxGroupSize[self.vehicleClass] or Config.MaxGroupSize["default"]

    if self.requiredLevel > 0 then
        table.insert(self.prerequisites, {
            label = "Required Level " .. self.requiredLevel,
            type = "LEVEL",
            value = self.requiredLevel,
            icon = "zap"
        })
    end

    local hasGroupSize = Config.RequiredGroupSize[self.vehicleClass]
    local tasks = MySQL.query.await("SELECT * FROM boosting_contracts_tasks WHERE contractId = ?", { self.id })
    
    for _, task in ipairs(tasks) do
        if task.type == "mission" then
            if RegisteredMissions[task.name] then
                local metadata = RegisteredMissions[task.name]:GetMetadata()
                for key, value in pairs(metadata) do
                    task[key] = value
                end
                task.active = task.active == 1
                task.availableTimestamp = task.availableTimestamp and task.availableTimestamp / 1000 or nil
                task.finished = task.finished == 1
                
                local prerequisites = RegisteredMissions[task.name].GetPrerequisites and RegisteredMissions[task.name]:GetPrerequisites(self) or {}
                for _, prerequisite in ipairs(prerequisites) do
                    if prerequisite.addClassItem then
                        prerequisite.value = prerequisite.value .. self.vehicleClass
                    end
                    if prerequisite.type == "PLAYER_COUNT" then
                        hasGroupSize = (prerequisite.value or 0) > (hasGroupSize or 0) and (prerequisite.value or 0) or hasGroupSize
                    else
                        table.insert(self.prerequisites, prerequisite)
                    end
                end
                table.insert(self.missions, task)
            end
        elseif task.type == "prerequisite" then
            table.insert(self.prerequisites, task)
        end
    end
    
    if hasGroupSize then
        table.insert(self.prerequisites, {
            label = locale("REQUIRED_GROUP_SIZE", hasGroupSize),
            type = "PLAYER_COUNT",
            value = hasGroupSize,
        })
    end
    
    for i = #self.missions, 1, -1 do
        if self.missions[i].active then
            self.missions[i].active = false
            if self.missions[i].isCheckpoint then
                if self.missions[i].holdProgress then
                    MySQL.update.await("UPDATE boosting_contracts_tasks SET active = 0, finished = 0 WHERE id = ?", { self.missions[i].id })
                    self.missions[i].finished = false
                else
                    MySQL.update.await("UPDATE boosting_contracts_tasks SET active = 0, progress = 0, finished = 0 WHERE id = ?", { self.missions[i].id })
                    self.missions[i].progress = 0
                    self.missions[i].finished = false
                end
                break
            else
                self.missions[i].progress = 0
                self.missions[i].finished = false
                MySQL.update.await("UPDATE boosting_contracts_tasks SET active = 0, progress = 0, finished = 0 WHERE id = ?", { self.missions[i].id })
            end
            
            if i > 1 then
                for j = i - 1, 1, -1 do
                    self.missions[j].active = false
                    MySQL.update.await("UPDATE boosting_contracts_tasks SET active = 0, progress = 0, finished = 0 WHERE id = ?", { self.missions[j].id })
                    if self.missions[j].isCheckpoint then
                        if self.missions[j].holdProgress then
                            MySQL.update.await("UPDATE boosting_contracts_tasks SET active = 0, finished = 0 WHERE id = ?", { self.missions[j].id })
                            self.missions[j].finished = false
                        else
                            MySQL.update.await("UPDATE boosting_contracts_tasks SET active = 0, progress = 0, finished = 0 WHERE id = ?", { self.missions[j].id })
                            self.missions[j].progress = 0
                            self.missions[j].finished = false
                        end
                        break
                    else
                        self.missions[j].progress = 0
                        self.missions[j].finished = false
                        MySQL.update.await("UPDATE boosting_contracts_tasks SET active = 0, progress = 0, finished = 0 WHERE id = ?", { self.missions[j].id })
                    end
                end
            end
        end
    end
    
    self = setmetatable(self, BoostingContract)
    LoadedBoostingContracts[self.id] = self
    
    if self.active and self.missions[1] and not self.missions[1].finished and self.missions[1].autoStart then
        local mission = LoadMission(self.id, self.missions[1].id, self.ownerStateId)
        if mission then
            mission:Start(self.ownerStateId)
        end
    end
    
    return self
end

function BoostingContract:OnMissionCancel(taskMissionId)
    for i = taskMissionId, 1, -1 do
        self.missions[i].active = false
        if self.missions[i].isCheckpoint then
            if self.missions[i].holdProgress then
                MySQL.update.await("UPDATE boosting_contracts_tasks SET active = 0, finished = 0 WHERE id = ?", { self.missions[i].id })
                self.missions[i].finished = false
            else
                MySQL.update.await("UPDATE boosting_contracts_tasks SET active = 0, progress = 0, finished = 0 WHERE id = ?", { self.missions[i].id })
                self.missions[i].progress = 0
                self.missions[i].finished = false
            end
            break
        else
            self.missions[i].progress = 0
            self.missions[i].finished = false
            MySQL.update.await("UPDATE boosting_contracts_tasks SET active = 0, progress = 0, finished = 0 WHERE id = ?", { self.missions[i].id })
        end
    end
    if self.groupId then
        local group = exports["prp-bridge"]:GetGroupByUuid(self.groupId)
        if group then
            group.setLocked(false)
        end
    end
    self:UpdateActive()
end

function LoadBoostingContractsForUsb(usbId)
    local contracts = MySQL.query.await("SELECT * FROM boosting_contracts WHERE usbId = ? AND DELETED = 0 AND FINISHED = 0", { usbId })
    local results = {}
    for _, result in ipairs(contracts) do
        table.insert(results, LoadBoostingContract(result.id, result))
    end
    return results
end

function LoadBoostingContractsForPlayer(stateId)
    local contracts = MySQL.query.await("SELECT * FROM boosting_contracts WHERE owner = ? AND DELETED = 0 AND FINISHED = 0", { stateId })
    local results = {}
    for _, result in ipairs(contracts) do
        table.insert(results, LoadBoostingContract(result.id, result))
    end
    return results
end

function BoostingContract:SetActive(active, dontRemoveVeh)
    local updateResult = MySQL.update.await("UPDATE boosting_contracts SET active = ? WHERE id = ?", { active and 1 or 0, self.id })
    if updateResult then
        self.active = active
    end
    
    if active then
        self.startTimestamp = os.time()
        self.timeout = self.timeoutTime > 0 and (self.startTimestamp + self.timeoutTime) or nil
        MySQL.update.await("UPDATE boosting_contracts SET startTimestamp = FROM_UNIXTIME(?) WHERE id = ?", { self.startTimestamp, self.id })
        if self.missions[1] and self.missions[1].autoStart then
            local mission = LoadMission(self.id, self.missions[1].id, self.ownerStateId)
            if mission then
                mission:Start(self.ownerStateId)
            end
        end
    else
        if self.activeMission then
            local mission = LoadMission(self.id, self.missions[self.activeMission].id, self.ownerStateId)
            if mission then
                mission:Cancel(self.ownerStateId)
            end
        end
        if self.groupId then
            local group = exports["prp-bridge"]:GetGroupByUuid(self.groupId)
            if group then
                group.setLocked(false)
            end
        end
        
        if self.vehEntity and DoesEntityExist(self.vehEntity) and not dontRemoveVeh then
            Citizen.CreateThread(function()
                local veh = self.vehEntity
                TriggerClientEvent("prp-boosting:setVehicleUndriveable", NetworkGetEntityOwner(veh), NetworkGetNetworkIdFromEntity(veh))
                Citizen.Wait(60000)
                if DoesEntityExist(veh) then
                    Entity(veh).state.Deleted = true
                    DeleteEntity(veh)
                end
            end)
        end
        
        for _, veh in pairs(self.spawnedVehicles or {}) do
            if self.vehStayAfterMission and self.vehStayAfterMission[veh] then
                local driver = GetPedInVehicleSeat(veh, -1)
                if driver and DoesEntityExist(driver) then
                    local driverSrc = NetworkGetEntityOwner(driver)
                    if driverSrc and driverSrc ~= -1 then
                        bridge.fw.notify(driverSrc, "error", string.format("This vehicle will be removed in %s seconds, please leave the vehicle", self.vehStayAfterMission[veh]))
                    end
                end
                Citizen.SetTimeout(self.vehStayAfterMission[veh] * 1000, function()
                    if DoesEntityExist(veh) then
                        DeleteEntity(veh)
                    end
                end)
            else
                if DoesEntityExist(veh) then
                    Entity(veh).state.Deleted = true
                    DeleteEntity(veh)
                end
            end
        end
    end
    self:UpdateActive()
end

function BoostingContract:Delete()
    local updateResult = MySQL.update.await("UPDATE boosting_contracts SET deleted = 1 WHERE id = ?", { self.id })
    if updateResult then
        self.deleted = true
    end
end

function BoostingContract:Finish()
    if self.finished then return end
    self.finished = true
    
    if self.groupId then
        local group = exports["prp-bridge"]:GetGroupByUuid(self.groupId)
        if group then
            group.setLocked(false)
        end
    end
    
    self:SetActive(false)
    local updateResult = MySQL.update.await("UPDATE boosting_contracts SET finished = 1, active = 0 WHERE id = ?", { self.id })
    if updateResult then
        self.finished = true
        self.active = false
    end

    local ownerSrc = bridge.fw.getSrcFromIdentifier(self.ownerStateId)
    local ownerCoords = GetEntityCoords(GetPlayerPed(ownerSrc))
    local group = exports["prp-bridge"]:GetGroupByUuid(self.groupId)

    local requiredSize = Config.RequiredGroupSize[self.vehicleClass] or 1
    local groupSize = 0
    
    if group then
        local members = group.getMembers()
        for stateId, memberData in pairs(members) do
            if DoesPlayerExist(memberData.src) and #(GetEntityCoords(GetPlayerPed(memberData.src)) - ownerCoords) < 250.0 then
                groupSize = groupSize + 1
            end
        end
    end
    
    if groupSize < requiredSize then
        bridge.fw.notify(ownerSrc, "error", locale("NOT_ENOUGH_MEMBERS_FINISH", requiredSize))
        return
    end

    if self.rewards.amount and self.rewards.amount > 0 then
        if self.penaltyPercent then
            self.rewards.amount = math.floor(self.rewards.amount * (1 - (self.penaltyPercent / 100)))
            MySQL.update.await("UPDATE boosting_contracts SET reward = ? WHERE id = ?", { self.rewards.amount, self.id })
        end
        AddPlayerCurrency(self.ownerStateId, self.rewards.cryptoName, self.rewards.amount, "Boosting Reward", "Boosting Reward", "boosting_contract_reward")
        
        LoggerBySid(self.ownerStateId, "boosting", string.format("Player %s got %s %s for boosting", self.ownerStateId, self.rewards.amount, self.rewards.cryptoName), {
            boosting_eventType = "contract_reward",
            boosting_contractId = self.id,
            boosting_vehicleModel = self.vehicleModel,
            boosting_vehicleClass = self.vehicleClass,
            boosting_reward_amount = self.rewards.amount,
            boosting_reward_cryptoName = self.rewards.cryptoName,
            boosting_ownerStateId = self.ownerStateId,
        })
        
        local gloveboxItems = Config.BoostingGlovebox[self.vehicleClass]
        if gloveboxItems then
            local item = WeightedRandom(gloveboxItems)
            if item and item.name ~= "__NOTHING__" then
                bridge.inv.giveItem(ownerSrc, item.name, math.random(item.count[1], item.count[2]), item.metadata)
            end
        end
    end

    if group then
        local members = group.getMembers()
        for stateId, member in pairs(members) do
            local isNear = #(GetEntityCoords(GetPlayerPed(member.src)) - ownerCoords) < 250.0
            if not isNear and member.src and DoesPlayerExist(member.src) then
                bridge.fw.notify(member.src, "error", locale("NOT_NEAR_OWNER"))
            end
            
            if stateId == self.ownerStateId or Config.ContractsGroupCooldown[self.vehicleClass] then
                exports["prp-bridge"]:startCooldownByIdentifier(stateId, "boosting", Config.ContractsCooldown[self.vehicleClass])
            end
            
            if self.rewards.experience and self.rewards.experience > 0 and isNear then
                local experience = self.rewards.experience
                local memberLevel = GetBoostingLevelByStateId(stateId)
                local lowestLevel, highestModifier = math.huge, 1.0
                
                for level, modifier in pairs(Config.CatchupRepModifier) do
                    if memberLevel < level and level < lowestLevel then
                        lowestLevel = level
                        highestModifier = modifier
                    end
                end
                
                experience = math.floor(experience * highestModifier)
                experience = CheckXpLimitByStateId(stateId, experience)
                
                if experience and experience > 0 then
                    AddBoostingXpByStateId(stateId, experience)
                    
                    if stateId == self.ownerStateId then
                        bridge.fw.notify(member.src, "success", locale("REWARD_RECEIVED_OWNER", self.rewards.amount or 0, experience))
                    else
                        bridge.fw.notify(member.src, "success", locale("REWARD_RECEIVED_MEMBER", experience))
                    end

                    LoggerBySid(stateId, "boosting", string.format("Player %s got %s experience for boosting", stateId, self.id), {
                        boosting_eventType = "contract_experience",
                        boosting_contractId = self.id,
                        boosting_vehicleModel = self.vehicleModel,
                        boosting_vehicleClass = self.vehicleClass,
                        boosting_experience = experience,
                        boosting_ownerStateId = self.ownerStateId,
                    })
                end
            end
            TriggerEvent("prp-base:activityCompleted", member.src, "boosting_" .. self.vehicleClass)
        end
    end

    AddActionHistory(self.ownerStateId, self.contractType == "boosting" and "BOOST" or "VIN_SCRATCH", self.vehicleClass, true)
    self:UpdateActive()
end

function BoostingContract:UpdateActive(targetSource)
    local group = nil
    local ownerSrc = bridge.fw.getSrcFromIdentifier(self.ownerStateId)
    
    if ownerSrc and GetPlayerPing(ownerSrc) > 0 then
        if not self.groupId or not exports["prp-bridge"]:GetGroupByUuid(self.groupId) then
            group = exports["prp-bridge"]:GetGroupFromMemberByIdentifier(self.ownerStateId)
            if not group then
                local newGroup = exports["prp-bridge"]:CreateGroup(ownerSrc)
                if not newGroup.success then return end
                group = newGroup.group
            end
            self.groupId = group.getUuid()
        else
            group = exports["prp-bridge"]:GetGroupByUuid(self.groupId)
        end
    end

    if not self.active then
        for stateId, contractId in pairs(ContractMembers) do
            if contractId == self.id then
                ContractMembers[stateId] = nil
            end
        end
    end
    
    if not group then return end
    
    local players = {}
    local members = group.getMembers()
    for stateId, member in pairs(members) do
        if member.playerId then
            table.insert(players, {
                stateId = stateId,
                nickname = PlayerUsernames[stateId],
                experience = {
                    currentLevel = GetBoostingLevelByStateId(stateId),
                }
            })
        end
        ContractMembers[tostring(stateId)] = self.active and self.id or nil
    end
    
    if targetSource then
        TriggerClientEvent("prp-boosting:setActiveContract", targetSource, self.active and self or nil, players)
    else
        for stateId, member in pairs(members) do
            if member.src and DoesPlayerExist(member.src) then
                TriggerClientEvent("prp-boosting:setActiveContract", member.src, self.active and self or nil, players)
            end
        end
    end
end

function BoostingContract:Fail(dontRemoveVeh)
    if self.groupId then
        local group = exports["prp-bridge"]:GetGroupByUuid(self.groupId)
        if group then
            group.setLocked(false)
            local members = group.getMembers()
            if members then
                for stateId, member in pairs(members) do
                    if stateId == self.ownerStateId or Config.ContractsGroupCooldown[self.vehicleClass] then
                        local cooldown = Config.ContractsCooldown[self.vehicleClass] or 0
                        exports["prp-bridge"]:startCooldownByIdentifier(stateId, "boosting", cooldown)
                    end
                end
            end
        end
    end
    
    LoggerBySid(self.ownerStateId, "boosting", string.format("Boosting contract %s failed", self.id), {
        boosting_eventType = "contract_fail",
        boosting_contractId = self.id,
        boosting_vehicleModel = self.vehicleModel,
        boosting_vehicleClass = self.vehicleClass,
        boosting_ownerStateId = self.ownerStateId,
    })

    AddActionHistory(self.ownerStateId, self.contractType == "boosting" and "BOOSTING" or "VIN_SCRATCH", self.vehicleClass, false)
    self:SetActive(false, dontRemoveVeh)
    self:Delete()
end

lib.callback.register("prp-boosting:loadOwnedContracts", function(source)
    local stateId = bridge.fw.getIdentifier(source)
    return LoadBoostingContractsForPlayer(stateId)
end)

lib.callback.register("prp-boosting:startContract", function(source, contractId)
    local stateId = bridge.fw.getIdentifier(source)
    local contract = LoadBoostingContract(contractId)
    if not contract then return { success = false, error = locale("INVALID_CONTRACT") } end
    if contract.ownerStateId ~= stateId then return { success = false, error = locale("YOU_ARE_NOT_THE_OWNER") } end
    if contract.finished or contract.deleted then return { success = false, error = locale("CONTRACT_IS_FINISHED_OR_DELETED") } end
    
    local onMarketCount = MySQL.scalar.await("SELECT COUNT(*) FROM boosting_listings WHERE contractId = ? AND active = 1", { contractId })
    if onMarketCount > 0 then return { success = false, error = locale("CONTRACT_IS_ON_MARKET") } end
    
    local group = exports["prp-bridge"]:GetGroupFromMemberByIdentifier(stateId)
    if not group then
        local newGroup = exports["prp-bridge"]:CreateGroup(source)
        if not newGroup.success then return { success = false, error = locale("OWNER_NOT_IN_GROUP") } end
        group = newGroup.group
    end
    
    if not group then return { success = false, error = locale("OWNER_NOT_IN_GROUP") } end
    
    local requiredLevel = contract.requiredLevel
    local members = group.getMembers()
    for stateIdMember, memberData in pairs(members) do
        if not memberData.src then return { success = false, error = locale("SOMEONE_NOT_ONLINE") } end
        
        local currentLevel = GetBoostingLevelByStateId(stateIdMember)
        local isOwner = tonumber(contract.ownerStateId) == tonumber(stateIdMember)
        
        if requiredLevel and requiredLevel > 0 and (currentLevel or 0) < (isOwner and requiredLevel or math.floor(requiredLevel / 2)) then
            return { success = false, error = locale("LEVEL_TOO_LOW") }
        end
        
        if stateIdMember == contract.ownerStateId and exports["prp-bridge"]:isCooldownActiveForIdentifier(stateIdMember, "boosting") then
            return { success = false, error = locale("SOMEONE_ON_COOLDOWN") }
        end
    end
    
    local policeRequirement = Config.PolicePowerRequirement[contract.vehicleClass] or Config.PolicePowerRequirement["default"]
    if policeRequirement and policeRequirement > 0 then
        local policePower = exports["prp-bridge"]:GetFreePolicePower()
        if policePower < policeRequirement then
            return { success = false, error = locale("NOT_ENOUGH_COPS") }
        end
    end
    
    LoggerBySid(stateId, "boosting", string.format("Player %s started contractId %s", stateId, contract.id), {
        boosting_eventType = "start_contract",
        boosting_contractId = contract.id,
        boosting_vehicleModel = contract.vehicleModel,
        boosting_vehicleClass = contract.vehicleClass,
        boosting_ownerStateId = contract.ownerStateId
    })
    
    contract:SetActive(true)
    return { success = true }
end)

lib.callback.register("prp-boosting:startMission", function(source, missionId)
    local stateId = bridge.fw.getIdentifier(source)
    local contractIdResult = MySQL.scalar.await("SELECT contractId FROM boosting_contracts_tasks WHERE id = ?", { missionId })
    if not contractIdResult then return { success = false, error = locale("INVALID_MISSION") } end
    
    local contract = LoadBoostingContract(contractIdResult)
    if not contract then return { success = false, error = locale("INVALID_CONTRACT") } end
    if contract.ownerStateId ~= stateId then return { success = false, error = locale("YOU_ARE_NOT_THE_OWNER") } end
    if not contract.active then return { success = false, error = locale("CONTRACT_NOT_STARTED") } end
    
    local selectedMission = nil
    for _, mission in pairs(contract.missions) do
        if mission.id == missionId then
            selectedMission = mission
            break
        end
    end
    
    local group = nil
    if not contract.groupId or not exports["prp-bridge"]:GetGroupByUuid(contract.groupId) then
        group = exports["prp-bridge"]:GetGroupFromMemberByIdentifier(stateId)
        if not group then
            local newGroup = exports["prp-bridge"]:CreateGroup(source)
            if not newGroup.success then return { success = false, error = locale("OWNER_NOT_IN_GROUP") } end
            group = newGroup.group
        end
        contract.groupId = group.getUuid()
    else
        group = exports["prp-bridge"]:GetGroupByUuid(contract.groupId)
    end
    
    if not group then return { success = false, error = locale("OWNER_NOT_IN_GROUP") } end
    if not selectedMission then return { success = false, error = locale("INVALID_MISSION") } end
    
    local task = LoadMission(contractIdResult, missionId, stateId)
    if not task then return { success = false, error = locale("INVALID_MISSION") } end
    if task.active then return { success = false, error = locale("MISSION_ALREADY_STARTED") } end
    
    local requiredLevel = contract.requiredLevel
    local requiredMembers = Config.RequiredGroupSize[contract.vehicleClass]
    local groupSize = 0
    local members = group.getMembers()
    
    for stateIdMember, memberData in pairs(members) do
        if not memberData.src then return { success = false, error = locale("SOMEONE_NOT_ONLINE") } end
        
        local currentLevel = GetBoostingLevelByStateId(stateIdMember)
        local isOwner = tonumber(contract.ownerStateId) == tonumber(stateIdMember)
        
        if requiredLevel and requiredLevel > 0 and currentLevel < (isOwner and requiredLevel or math.floor(requiredLevel / 2)) then
            return { success = false, error = locale("LEVEL_TOO_LOW") }
        end
        
        if stateIdMember == contract.ownerStateId and exports["prp-bridge"]:isCooldownActiveForIdentifier(stateIdMember, "boosting") then
            return { success = false, error = locale("SOMEONE_ON_COOLDOWN") }
        end
        groupSize = groupSize + 1
    end
    
    if requiredMembers and groupSize < requiredMembers then
        return { success = false, error = locale("NOT_ENOUGH_MEMBERS", requiredMembers) }
    end
    
    if selectedMission.availableTimestamp and selectedMission.availableTimestamp > os.time() then
        return { success = false, error = locale("MISSION_NOT_AVAILABLE_YET") }
    end
    
    local policeRequirement = Config.PolicePowerRequirement[contract.vehicleClass] or Config.PolicePowerRequirement["default"]
    if policeRequirement and policeRequirement > 0 then
        local policePower = exports["prp-bridge"]:GetFreePolicePower()
        if policePower < policeRequirement then
            return { success = false, error = locale("NOT_ENOUGH_COPS") }
        end
    end
    
    task:Start(stateId)
    return { success = true }
end)

lib.callback.register("prp-boosting:stopMission", function(source, missionId)
    local stateId = bridge.fw.getIdentifier(source)
    local contractIdResult = MySQL.scalar.await("SELECT contractId FROM boosting_contracts_tasks WHERE id = ?", { missionId })
    if not contractIdResult then return { success = false, error = locale("INVALID_MISSION") } end
    
    local contract = LoadBoostingContract(contractIdResult)
    if not contract then return { success = false, error = locale("INVALID_CONTRACT") } end
    if contract.ownerStateId ~= stateId then return { success = false, error = locale("YOU_ARE_NOT_THE_OWNER") } end
    
    local selectedMission = nil
    for _, mission in pairs(contract.missions) do
        if mission.id == missionId then
            selectedMission = mission
            break
        end
    end
    
    if not selectedMission then return { success = false, error = locale("INVALID_MISSION") } end
    
    local missionData = LoadMission(contractIdResult, missionId, stateId)
    if not missionData then return { success = false, error = locale("INVALID_MISSION") } end
    if not contract.missions[missionData.taskContractId].active then return { success = false, error = "Mission not started" } end
    
    contract.missions[missionData.taskContractId].availableTimestamp = os.time() + Config.MissionCancelCooldown
    missionData:Cancel(stateId)
    
    local group = exports["prp-bridge"]:GetGroupByUuid(contract.groupId)
    if group then
        group.setLocked(false)
    end
    
    MySQL.update.await("UPDATE boosting_contracts_tasks SET availableTimestamp = FROM_UNIXTIME(?) WHERE id = ?", { contract.missions[missionData.taskContractId].availableTimestamp, contract.missions[missionData.taskContractId].id })
    return { success = true }
end)

lib.callback.register("prp-boosting:cancelContract", function(source, contractId)
    local stateId = bridge.fw.getIdentifier(source)
    local contract = LoadBoostingContract(contractId)
    if not contract then return { success = false, error = locale("INVALID_CONTRACT") } end
    if contract.ownerStateId ~= stateId then return { success = false, error = locale("YOU_ARE_NOT_THE_OWNER") } end
    
    for _, missionData in pairs(contract.missions) do
        local task = LoadMission(contractId, missionData.id, stateId)
        if task and task.active then
            task:Destroy(stateId, true)
        end
    end
    
    contract:SetActive(false)
    contract:Delete()
    return { success = true }
end)

lib.callback.register("prp-boosting:loadContract", function(source, contractId)
    local contract = LoadBoostingContract(contractId)
    if not contract then return { success = false, error = locale("INVALID_CONTRACT") } end
    return contract
end)

function GetActiveContract(source)
    local stateId = bridge.fw.getIdentifier(source)
    local contractId = ContractMembers[tostring(stateId)]
    if not contractId then return nil end
    
    local contract = LoadBoostingContract(contractId)
    if not contract then return nil end
    
    local players = {}
    local group = nil
    
    if not contract.groupId or not exports["prp-bridge"]:GetGroupByUuid(contract.groupId) then
        group = exports["prp-bridge"]:GetGroupFromMemberByIdentifier(stateId)
        if not group then
            local newGroup = exports["prp-bridge"]:CreateGroup(source)
            if not newGroup.success then return end
            group = newGroup.group
        end
        contract.groupId = group.getUuid()
    else
        group = exports["prp-bridge"]:GetGroupByUuid(contract.groupId)
    end
    
    if not group then return end
    
    local members = group.getMembers()
    for stateIdMember, memberData in pairs(members or {}) do
        if memberData.src then
            table.insert(players, {
                stateId = stateIdMember,
                nickname = PlayerUsernames[stateIdMember],
                experience = {
                    currentLevel = GetBoostingLevelByStateId(stateIdMember),
                }
            })
        end
    end
    return contract, players
end

lib.callback.register("prp-boosting:getActiveContract", function(source)
    local contract, players = GetActiveContract(source)
    return contract, players
end)

lib.callback.register("prp-boosting:adminCreateContract", function(source, data)
    if not isAdmin(source) then return { success = false, error = locale("NO_PERMISSION") } end
    local stateId = bridge.fw.getIdentifier(source)

    local targetStateId = stateId
    local onMarket = data.isMarket

    if data.targetNickname and string.len(data.targetNickname) > 0 then
        targetStateId = MySQL.scalar.await("SELECT stateId FROM boosting_users WHERE LOWER(username) = ?", { string.lower(data.targetNickname) })
        if not targetStateId then return { success = false, error = locale("USER_NOT_FOUND") } end
    end

    local vehicleData = Config.Vehicles[data.vehicleName]
    if not vehicleData then return { success = false, error = "Invalid vehicle" } end

    local contractType = data.contractType or "boosting"
    local contractAddonData = {
        timeout = data.timeout or -1,
        isHarderHacks = data.isHarderHacks or false,
    }
    
    local insertId = MySQL.insert.await("INSERT INTO boosting_contracts (contractType, vehicleModel, vehicleClass, reward, experience, owner, isAdmin, addonData) VALUES (@contractType, @vehicleModel, @vehicleClass, @reward, @experience, @owner, 1, @addonData)", {
        ["@contractType"] = contractType,
        ["@vehicleModel"] = data.vehicleName,
        ["@vehicleClass"] = vehicleData.class,
        ["@reward"] = data.rewards.amount,
        ["@experience"] = data.rewards.experience,
        ["@owner"] = stateId,
        ["@addonData"] = json.encode(contractAddonData or {})
    })

    if insertId then
        for _, missionData in ipairs(data.missions) do
            local missionConfig = RegisteredMissions[missionData.name]:GetMetadata()
            local missionAddonData = RegisteredMissions[missionData.name].GenerateAddonData and RegisteredMissions[missionData.name]:GenerateAddonData() or {}
            
            local targetValue = 1
            if missionData.target then
                targetValue = missionData.target
            elseif missionConfig.genTarget then
                targetValue = type(missionConfig.genTarget) == "table" and math.random(missionConfig.genTarget[1], missionConfig.genTarget[2]) or missionConfig.genTarget
            end
            
            MySQL.insert.await("INSERT INTO boosting_contracts_tasks (contractId, name, target, type, vehicleClass, addonData) VALUES (@contractId, @name, @target, 'mission', @vehicleClass, @addonData)", {
                ["@contractId"] = insertId,
                ["@name"] = missionData.name,
                ["@target"] = targetValue,
                ["@vehicleClass"] = vehicleData.class,
                ["@addonData"] = json.encode(missionAddonData or {})
            })
        end
        
        bridge.fw.notify(source, "success", locale("CONTRACT_CREATED"))
        
        if onMarket then
            local buyType = data.type or "bin"
            local priceValue = data.price or 0
            local listingId = MySQL.insert.await("INSERT INTO boosting_listings (contractId, authorStateId, `type`, price, endTimestamp) VALUES (@contractId, @authorStateStateId, @buyType, @price, FROM_UNIXTIME(@endTimestamp))", {
                ["@contractId"] = insertId,
                ["@authorStateStateId"] = stateId,
                ["@buyType"] = buyType,
                ["@price"] = priceValue,
                ["@endTimestamp"] = buyType == "auction" and (os.time() + 24 * 60 * 60) or nil
            })
            if buyType == "auction" then
                table.insert(CachedAuctions, MySQL.single.await("SELECT * FROM boosting_listings WHERE id = ?", { listingId }))
            end
        end
        return { success = true }
    end
    return { success = false, error = "Failed to create contract" }
end)

lib.callback.register("prp-boosting:getAdminData", function(source)
    if not isAdmin(source) then return { success = false, error = locale("NO_PERMISSION") } end
    local data = {}
    local missionParts = { "pre", "middle", "steal", "deliver", "vinDeliver" }
    
    for _, part in ipairs(missionParts) do
        data[part .. "Missions"] = {}
        for missionName, missionObj in pairs(RegisteredMissions) do
            for prefix in string.gmatch(missionName, "[^_]+") do
                if prefix == part then
                    table.insert(data[part .. "Missions"], {
                        name = missionName,
                        label = string.format("%s (%s)", missionObj:GetMetadata().label, missionName),
                        target = missionObj:GetMetadata().genTarget ~= nil and 1 or nil
                    })
                end
                break
            end
        end
    end
    return data
end)

lib.callback.register("prp-boosting:invitePlayer", function(source, username)
    local stateId = bridge.fw.getIdentifier(source)
    local targetStateId = MySQL.scalar.await("SELECT stateId FROM boosting_users WHERE LOWER(username) = ?", { string.lower(username) })
    if not targetStateId then return { success = false, error = locale("USER_NOT_FOUND") } end
    
    local contractId = ContractMembers[tostring(stateId)]
    if not contractId then return { success = false, error = locale("NO_ACTIVE_CONTRACT") } end
    
    local targetSource = bridge.fw.getSrcFromIdentifier(targetStateId)
    if not targetSource then return { success = false, error = locale("USER_NOT_FOUND") } end
    
    local contract = LoadBoostingContract(contractId)
    if not contract then return { success = false, error = locale("INVALID_CONTRACT") } end
    if contract.ownerStateId ~= stateId then return { success = false, error = locale("YOU_ARE_NOT_THE_OWNER") } end
    
    if contract.groupId then
        local group = exports["prp-bridge"]:GetGroupByUuid(contract.groupId)
        if group then
            if group.isSrcAMember(targetSource) then
                return { success = false, error = locale("USER_ALREADY_IN_GROUP") }
            end
            group.addMember(targetSource)
        end
    end
    return { success = true }
end)

lib.callback.register("prp-boosting:deleteContract", function(source, contractId)
    local stateId = bridge.fw.getIdentifier(source)
    local contract = LoadBoostingContract(contractId)
    if not contract then return { success = false, error = locale("CONTRACT_NOT_FOUND") } end
    
    if tonumber(contract.ownerStateId) ~= tonumber(stateId) then return { success = false, error = "You can't delete this contract" } end
    
    local onMarketCount = MySQL.scalar.await("SELECT COUNT(*) FROM boosting_listings WHERE contractId = ? AND active = 1", { contractId })
    if onMarketCount > 0 then return { success = false, error = locale("CONTRACT_ON_MARKET") } end
    if contract.active then return { success = false, error = locale("CONTRACT_IS_ACTIVE") } end
    
    contract:Delete()
    if not contract.deleted then return { success = false, error = "Failed to delete contract" } end
    
    LoggerBySid(stateId, "boosting", string.format("Player deleted contract %s", contractId), {
        boosting_eventType = "transfer_contract",
        boosting_contractId = contract.id,
        boosting_vehicleModel = contract.vehicleModel,
        boosting_vehicleClass = contract.vehicleClass,
        boosting_ownerStateId = stateId,
    })
    return { success = true }
end)

RegisterNetEvent("prp-bridge:server:groupMemberAdded", function(source, groupId)
    local stateId = bridge.fw.getIdentifier(source)
    for _, contract in pairs(LoadedBoostingContracts) do
        if contract.groupId == groupId then
            ContractMembers[tostring(stateId)] = contract.id
            contract:UpdateActive()
        end
    end
end)

RegisterNetEvent("prp-bridge:server:groupMemberRemoved", function(source, groupId)
    local stateId = bridge.fw.getIdentifier(source)
    local contractId = ContractMembers[tostring(stateId)]
    if contractId then
        local contract = LoadBoostingContract(contractId)
        ContractMembers[tostring(stateId)] = nil
        if contract and contract.groupId == groupId then
            Citizen.SetTimeout(0, function()
                if stateId == contract.ownerStateId then
                    contract.groupId = nil
                end
                contract:UpdateActive()
            end)
            TriggerClientEvent("prp-boosting:setActiveContract", source, nil, nil)
            if contract.activeMission then
                TriggerClientEvent("prp-boosting:setMissionId", source)
            end
        end
    end
end)

lib.callback.register("prp-boosting:loadBoostingHistory", function(source, usbId, query, offset)
    local results = MySQL.query.await("SELECT * FROM boosting_contracts WHERE (FINISHED = 1 OR DELETED = 1) AND LOWER(vehicleModel) LIKE ? ORDER BY id DESC LIMIT 10 OFFSET ?", { string.lower("%" .. query .. "%"), offset })
    local contracts = {}
    for _, result in ipairs(results) do
        table.insert(contracts, LoadBoostingContract(result.id, result))
    end
    return contracts
end)

Citizen.CreateThread(function()
    Citizen.Wait(1000)
    local activeContracts = MySQL.query.await("SELECT * FROM boosting_contracts WHERE active = 1")
    for _, contract in ipairs(activeContracts) do
        ContractMembers[tostring(contract.owner)] = contract.id
    end
    
    while true do
        local currentTime = os.time()
        for _, contract in pairs(LoadedBoostingContracts) do
            if contract.active and not contract.finished and contract.timeout and contract.timeout < currentTime then
                local ownerSrc = bridge.fw.getSrcFromIdentifier(contract.ownerStateId)
                if ownerSrc then
                    bridge.fw.notify(ownerSrc, "error", locale("CONTRACT_TIMED_OUT"))
                end
                
                if contract.activeMission then
                    local mission = LoadMission(contract.id, contract.missions[contract.activeMission].id, contract.ownerStateId)
                    if mission then
                        mission:Fail(true)
                    else
                        contract:Fail()
                    end
                else
                    contract:Fail()
                end
            end
            
            local lastMissionIdx = nil
            for idx, mission in ipairs(contract.missions) do
                if mission.finished then
                    lastMissionIdx = idx
                end
            end
            
            if lastMissionIdx and contract.missions[lastMissionIdx + 1] then
                local nextMission = contract.missions[lastMissionIdx + 1]
                if nextMission.autoStart and not nextMission.active and nextMission.availableTimestamp and nextMission.availableTimestamp < os.time() then
                    if bridge.fw.getSrcFromIdentifier(contract.ownerStateId) then
                        local missionObj = LoadMission(contract.id, nextMission.id, contract.ownerStateId)
                        if missionObj and not missionObj.started then
                            missionObj:Start(contract.ownerStateId)
                        end
                    end
                end
            end
        end
        Citizen.Wait(1000)
    end
end)

AddEventHandler("onResourceStop", function(resourceName)
    if resourceName == GetCurrentResourceName() then
        for _, contract in pairs(LoadedBoostingContracts) do
            if contract.vehEntity and DoesEntityExist(contract.vehEntity) then
                DeleteEntity(contract.vehEntity)
            end
            for _, spawnedVeh in pairs(contract.spawnedVehicles or {}) do
                if DoesEntityExist(spawnedVeh) then
                    DeleteEntity(spawnedVeh)
                end
            end
        end
    end
end)

exports("FailContract", function(contractId)
    local contract = LoadBoostingContract(contractId)
    if contract then
        if contract.activeMission then
            local mission = LoadMission(contractId, contract.missions[contract.activeMission].id, contract.ownerStateId)
            if mission then
                mission:Fail(true)
            else
                contract:Fail()
            end
        else
            contract:Fail()
        end
    end
end)

-- Pumba Infrastructure v0.60
-- Distribution configuration. Keep existing tier indices for save compatibility.
local distribution = {
    capacities = {800, 2000, 4000, 10000, 20000, 40000},
    costs = {250000, 1000000, 5000000, 15000000, 50000000, 150000000},
    requiredLevel = 12,
    maxChainStages = 11 -- preserves tested configuration; vanilla is 5
}

local function getCrosshairTarget()

    local controller = nil

    for _, pc in ipairs(
        FindAllOf("DCTPlayerController") or {}
    ) do
        if pc:IsValid() and
            pc:GetFullName():find(
                "PersistentLevel.", 1, true
            ) and pc:IsLocalController()
        then
            controller = pc
            break
        end
    end

    assert(controller, "No local controller")

    local camera = controller.PlayerCameraManager

    assert(camera:IsValid(), "No camera manager")

    local start = camera:GetCameraLocation()
    local rotation = camera:GetCameraRotation()

    local pitch = math.rad(rotation.Pitch)
    local yaw = math.rad(rotation.Yaw)

    local distance = 400

    local finish = {
        X = start.X + math.cos(pitch) *
            math.cos(yaw) * distance,
        Y = start.Y + math.cos(pitch) *
            math.sin(yaw) * distance,
        Z = start.Z + math.sin(pitch) * distance
    }

    local library = StaticFindObject(
        "/Script/Engine.Default__KismetSystemLibrary"
    )

    assert(library:IsValid(), "No trace library")

    local hit = {}

    local success = library:LineTraceSingle(
        controller,
        start,
        finish,
        0,
        false,
        {},
        0,
        hit,
        true,
        {R=1,G=0,B=0,A=1},
        {R=0,G=1,B=0,A=1},
        0
    )

    -- print("[PumbaTrace] Hit: " ..
        -- tostring(success) .. "\n")

    if not success then return nil end

    local result = hit

    if hit.OutHit then
        result = hit.OutHit
    end

    local actor = nil

    pcall(function()
        local component = result.Component

        if component then
            local ok, resolved = pcall(function()
                return component:Get()
            end)

            if ok then component = resolved end

            if component and component:IsValid() then
                actor = component:GetOwner()
            end
        end
    end)

    if actor and actor:IsValid() then
        return actor
    end

    for key, value in pairs(hit) do
        print("[PumbaTrace] Result field: " ..
            tostring(key) .. " = " ..
            tostring(value) .. "\n")
    end

    return nil
end



local devices = {
    WaterMain = {
        base = 450,
        field = "CapacityKW"
    },
    MiniReactor = {
        base = 400,
        field = "CapacityKW"
    },
    MicroReactor = {
        base = 160,
        field = "CapacityKW"
    },
    Substation = {
        base = 800,
        field = "CapacityKW"
    },
    TransformerLarge = {
        base = 160,
        field = "CapacityKW"
    },
    Transformer = {
        base = 50,
        field = "CapacityKW"
    },
    CryoPlant = {
        base = 600,
        field = "CapacityKW"
    },
    CoolingTower = {
        base = 2000,
        field = "ServedCapacityKW"
    }
}

local multipliers = {1, 2, 5, 10, 25, 50, 100}
local prices = {0, 2, 5, 15, 50, 150, 500}

local function log(message)
    print("[PumbaIndustrial] " ..
        tostring(message) .. "\n")
end

local function valid(obj)
    return obj and obj:IsValid()
end

local function getDevice(actor)

    if not valid(actor) then return nil end

    local class =
        actor:GetClass():GetFName():ToString()

    local name = class:match("^BP_DCT_(.+)_C$")
    if class == "DCTWaterMain" then
        name = "WaterMain"
    end

    if not name then return nil end

    return devices[name], name
end

local function getState()

    for _, state in ipairs(
        FindAllOf("DCTGameState") or {}
    ) do

        if valid(state) and
            state:GetFullName():find(
                "PersistentLevel.", 1, true
            ) and state:HasAuthority()
        then
            return state
        end
    end

    return nil
end


local displayNames = {
    WaterMain = "Water Main",
    MiniReactor = "Mini Reactor",
    MicroReactor = "Micro Reactor",
    Substation = "Substation",
    TransformerLarge = "Large Transformer",
    Transformer = "Transformer",
    CryoPlant = "Cryo Plant",
    CoolingTower = "Cooling Tower"
}

local function tierName(name, tier)
    return displayNames[name] .. " T" .. tier
end

local function toast(message)

    local ok, err = pcall(function()

        for _, pc in ipairs(
            FindAllOf("DCTPlayerController") or {}
        ) do
            if pc:IsValid() and
                pc:IsLocalController()
            then

                pc:ClientShowToast(
                    0,
                    FName("None"),
                    FText(message),
                    0,
                    0.0
                )

                return
            end
        end
    end)

    if not ok then
        print("[PumbaToast] ERROR: " ..
            tostring(err) .. "\n")
    end
end

local function formatMoney(amount)
    local text = string.format("%.0f", amount)

    while true do
        local count
        text, count = text:gsub(
            "^(-?%d+)(%d%d%d)", "%1,%2"
        )
        if count == 0 then break end
    end

    return "$" .. text
end

local function getTier(actor)

    local name = actor.CustomName:ToString()
    local _, kind = getDevice(actor)
    if not kind then return 1 end
    local prefix = displayNames[kind]

    local tier = tonumber(
        name:match("^PUMBA_IND_T(%d+)$") or
        name:match("^" .. prefix .. " %[T(%d+)%]$") or
        name:match("^" .. prefix .. " T(%d+)$")
    )

    if tier and tier >= 2 and tier <= 7 then
        return tier
    end

    return 1
end

local function getPrice(name, tier)

    if name == "WaterMain" then
        return 5000000 * prices[tier]
    end

    local path =
        "/Game/DCT/Data/DA_Build_" ..
        name .. ".DA_Build_" .. name

    local definition = StaticFindObject(path)

    assert(valid(definition),
        "Missing equipment definition")

    return definition.Cost * prices[tier]
end

local waterBases = {}

local activeWaterBases = {}
local function baseCapacity(actor, device, name)
    if name ~= "WaterMain" then return device.base end
    local state = getState()
    assert(state, "No game state")
    local key = state.Progression.Catalog:GetFullName() .. ":" .. tostring(state.Progression.HallStage)
    if not activeWaterBases[key] then
        local flow = actor.Budget.BudgetLPerMin
        assert(flow > 0, "Water budget not ready")
        activeWaterBases[key] = flow / (next(waterBases) and multipliers[getTier(actor)] or 1)
    end
    return activeWaterBases[key]
end

local function currentCapacity(actor, device, name)
    if name == "WaterMain" then return actor.Budget.BudgetLPerMin end
    return actor[device.field]
end

local function refresh(actor, name)

    if name == "WaterMain" then

        local state = getState()
        assert(state, "No game state")

        local catalog = state.Progression.Catalog
        local tier = getTier(actor)

        catalog.HallStages:ForEach(
            function(index, element)

                local stage = element:get()
                local key = catalog:GetFullName() ..
                    ":" .. tostring(index)

                if not waterBases[key] then
                    waterBases[key] =
                        stage.MainsFlowLPerMin
                end

                stage.MainsFlowLPerMin =
                    waterBases[key] *
                    multipliers[tier]
            end
        )
    end

    if name == "CoolingTower" then
        actor:OnRep_Tower()
    end

    pcall(function()
        actor:OnRep_CustomName()
    end)
end

local function applyTier(actor, device, name, tier)

    if name == "WaterMain" then
        refresh(actor, name)
        return
    end
    actor[device.field] =
        device.base * multipliers[tier]

    assert(
        actor[device.field] ==
        device.base * multipliers[tier],
        "Capacity write failed"
    )

    refresh(actor, name)
end

local function restoreUpgrades()

    if not getState() then return end

    for name, device in pairs(devices) do

        for _, actor in ipairs(
            FindAllOf("DCT" .. name) or {}
        ) do

            local restored, restoreError = pcall(function()

                if not valid(actor) then return end

                if not actor:GetFullName():find(
                    "PersistentLevel.", 1, true
                ) then return end

                local config, exactName =
                    getDevice(actor)

                if not config or exactName ~= name then
                    return
                end

                local marker =
                    actor.CustomName:ToString()

                -- Remove the old unpaid test marker.
                if marker == "PUMBA_TIER_1_TEST" then

                    actor.CustomName = ""
                    applyTier(actor, device, name, 1)

                    log("Removed old test marker")
                    return
                end

                local tier = getTier(actor)

                if tier > 1 then

                    if marker ==
                        "PUMBA_IND_T" .. tier
                    then
                        actor.CustomName =
                            tierName(name, tier)

                        pcall(function()
                            actor:OnRep_CustomName()
                        end)
                    end

                    local expected =
                        baseCapacity(actor, device, name) * multipliers[tier]

                    if currentCapacity(actor, device, name) ~= expected then

                        applyTier(
                            actor, device, name, tier
                        )

                        log("Restored " .. name ..
                            " stage " .. tier)
                    end
                end
            end)
            if not restored then log("Restore error: " .. tostring(restoreError)) end
        end
    end
end

local pendingUpgrade = nil

local function upgrade(purchase)

    local state = getState()

    assert(state, "Host authority required")

    local actor = getCrosshairTarget()

    assert(valid(actor), "No equipment targeted")

    local device, name = getDevice(actor)

    assert(device, "Unsupported equipment")

    local tier = getTier(actor)

    if tier >= #multipliers then
        log(name .. " is already maximum stage")
        return
    end

    local nextTier = tier + 1
    local cost = getPrice(name, nextTier)
    local balance = state:GetCompanyMoney()

    log("Equipment: " .. name)
    log("Current stage: " .. tier)
    log("Next stage: " .. nextTier)
    log("Current capacity: " ..
        tostring(currentCapacity(actor, device, name)))
    log("Next capacity: " ..
        tostring(baseCapacity(actor, device, name) * multipliers[nextTier]))
    log("Upgrade cost: $" .. tostring(cost))
    log("Balance: $" .. tostring(balance))

            if not purchase then

        pendingUpgrade = {
            actor = actor:GetFullName(),
            tier = tier,
            cost = cost,
            expires = os.time() + 15
        }

        local unit = " kW"
        if name == "WaterMain" then
            unit = " L/min"
        end
        local factor = 1

        if name == "CryoPlant" or
            name == "CoolingTower"
        then
            unit = " L/min"
            factor = 0.5
        end

        toast(
            tierName(name, tier) ..
            " > T" .. nextTier ..
            " | " ..
            tostring(baseCapacity(actor, device, name) *
                multipliers[nextTier] * factor) ..
            unit ..
            " | " .. formatMoney(cost) ..
            " | F7 again to confirm (15s)"
        )

        return
    end

        local pending = pendingUpgrade
    pendingUpgrade = nil

    assert(pending,
        "Press F7 to preview first")

    assert(os.time() <= pending.expires,
        "Preview expired. Press F7 again")

    assert(pending.actor == actor:GetFullName(),
        "Equipment changed. Press F7 again")

    assert(pending.tier == tier,
        "Upgrade tier changed")

    assert(pending.cost == cost,
        "Upgrade price changed")

    local oldName = actor.CustomName:ToString()
    local oldCapacity = currentCapacity(actor, device, name)

    assert(
        oldName == "" or
        oldName == "PUMBA_IND_T" .. tier or oldName == tierName(name, tier) or oldName == displayNames[name] .. " [T" .. tier .. "]",
        "Remove custom equipment name first"
    )

    assert(balance >= cost,
        "Insufficient company money")

    local ok, err = pcall(function()

        actor.CustomName =
            tierName(name, nextTier)

        assert(
            getTier(actor) == nextTier,
            "Tier marker write failed"
        )

        applyTier(actor, device, name, nextTier)

        assert(
            state:TrySpendMoney(cost, 5),
            "Payment rejected"
        )
    end)

    if not ok then

        actor.CustomName = oldName
        if name ~= "WaterMain" then actor[device.field] = oldCapacity end

        pcall(function()
            refresh(actor, name)
        end)

        error(err)
    end

        log("PURCHASE SUCCESSFUL")

    toast(
        tierName(name, nextTier) ..
        " upgraded! Paid " ..
        formatMoney(cost)
    )
    log("New balance: $" ..
        tostring(state:GetCompanyMoney()))
end

RegisterKeyBind(Key.F7, function()
    ExecuteInGameThread(function()

        local ok, err = pcall(function()

            local actor = getCrosshairTarget()

            assert(valid(actor), "No equipment targeted")

            local device, name = getDevice(actor)

            assert(device, "Unsupported equipment")

            local confirm =
                pendingUpgrade and
                pendingUpgrade.actor == actor:GetFullName() and
                pendingUpgrade.tier == getTier(actor) and
                os.time() <= pendingUpgrade.expires

            upgrade(confirm == true)

        end)

        if not ok then
            pendingUpgrade = nil
            log("ERROR: " .. tostring(err))

            toast("Upgrade rejected: " ..
                (tostring(err):match(":%d+:%s*(.*)$")
                or tostring(err)))
        end
    end)
end)

-- F8 fallback disabled

LoopAsync(5000, function()

    ExecuteInGameThread(function()
        local ok, err = pcall(restoreUpgrades)

        if not ok then
            log("Restore error: " .. tostring(err))
        end
    end)

    return false
end)

log("v0.60 upgrade recovery loaded")
log("F7 = Preview/Confirm")




local industrialHUD = nil
local industrialCard = nil

local function hideIndustrialHUD()

    if industrialHUD and industrialHUD:IsValid() then
        industrialHUD:SetVisibility(2)
    end
end

local function updateIndustrialHUD()

    local actor = getCrosshairTarget()

    if not actor or not actor:IsValid() then
        hideIndustrialHUD()
        return
    end

    local device, name = getDevice(actor)

    if not device then
        hideIndustrialHUD()
        return
    end

    local tier = getTier(actor)
    local message

    if tier >= #multipliers then

        message = "Industrial Tier " ..
            tier .. " | MAX LEVEL"

    else

        local cost = getPrice(name, tier + 1)
        local capacity =
            baseCapacity(actor, device, name) * multipliers[tier + 1]

        local unit = " kW"
        if name == "WaterMain" then
            unit = " L/min"
        end

        if name == "CryoPlant" or
            name == "CoolingTower"
        then
            capacity = capacity / 2
            unit = " L/min"
        end

        message =
            "[F7] Upgrade to T" .. (tier + 1) ..
            " | " .. tostring(capacity) .. unit ..
            " | " .. formatMoney(cost)
    end

    local card = nil

    for _, obj in ipairs(
        FindAllOf("DCTHudAimCard") or {}
    ) do
        if obj:IsValid() and
            obj:GetFullName():find(
                "/Engine/Transient", 1, true
            )
        then
            card = obj
            break
        end
    end

    if not card then
        hideIndustrialHUD()
        return
    end

    if not industrialHUD or
        not industrialHUD:IsValid() or
        industrialCard ~= card:GetFullName()
    then

        local textClass = StaticFindObject(
            "/Script/UMG.TextBlock"
        )

        industrialHUD = StaticConstructObject(
            textClass,
            card.WidgetTree
        )

        industrialCard = card:GetFullName()

        pcall(function()
            local font = industrialHUD.Font
            font.Size = 14
            industrialHUD:SetFont(font)
        end)
    end

        local parent = industrialHUD:GetParent()

    -- Remove duplicate industrial upgrade labels.
    for i = card.ActionBox:GetChildrenCount() - 1, 0, -1 do
        local child = card.ActionBox:GetChildAt(i)

        if child and child:IsValid() then
            pcall(function()
                local text = child:GetText():ToString()

                if text:find("[F7] Upgrade", 1, true)
                    or text:find("Industrial Tier", 1, true)
                then
                    if child:GetFullName() ~=
                        industrialHUD:GetFullName()
                    then
                        child:RemoveFromParent()
                    end
                end
            end)
        end
    end

    if not parent or not parent:IsValid() then
        card.ActionBox:AddChildToWrapBox(
            industrialHUD
        )
    end

        if pendingUpgrade and
        pendingUpgrade.actor == actor:GetFullName()
        and pendingUpgrade.tier == tier
        and os.time() <= pendingUpgrade.expires
    then
        message = "[F7] CONFIRM | " ..
            formatMoney(pendingUpgrade.cost) ..
            " | " ..
            tostring(pendingUpgrade.expires -
                os.time()) .. "s"
    end

        if tier > 1 and name ~= "WaterMain" then
        local invested = 0

        for t = 2, tier do
            invested = invested + getPrice(name, t)
        end

        message = message ..
            " | Est. total resale: " ..
            formatMoney(getPrice(name, 2) / 2 + math.floor(invested * 0.5))
    end

    industrialHUD:SetText(FText(message))
    industrialHUD:SetVisibility(4)
end

local lastHUDError = ""

LoopAsync(250, function()

    ExecuteInGameThread(function()

        local ok, err = pcall(updateIndustrialHUD)

        if not ok then
            pcall(hideIndustrialHUD)

            if tostring(err) ~= lastHUDError then
                lastHUDError = tostring(err)

                print("[PumbaLiveHUD] ERROR: " ..
                    lastHUDError .. "\n")
            end
        end
    end)

    return false
end)

print("[PumbaLiveHUD] v0.60 loaded\n")






-- Experimental resale integration.
-- Only refund supported upgraded equipment
-- through the native removal callback.

local refundedActors = {}

local hookOK, hookError = pcall(function()

    RegisterHook(
        "/Script/BaquBuild.BaquBuildRules:OnRemoved",

        function(Context, Remover, Entry, RefundAmount)

            local ok, err = pcall(function()

                local state = getState()
                if not state then return end

                local entry = Entry:get()
                local actor = entry.Actor
                local refund = RefundAmount:get()

                if not valid(actor) then return end
                if refund <= 0 then return end

                local device, name = getDevice(actor)

                if not device or
                    name == "WaterMain"
                then
                    return
                end

                local tier = getTier(actor)
                if tier <= 1 then return end

                local key = actor:GetFullName()

                if refundedActors[key] then
                    return
                end

                local invested = 0

                for t = 2, tier do
                    invested =
                        invested + getPrice(name, t)
                end

                local bonus =
                    math.floor(invested * 0.5)

                local before = state:GetCompanyMoney()

                state:AddMoney(bonus, 2)
                refundedActors[key] = true

                log("RESALE BONUS: " ..
                    formatMoney(bonus))

                log("Balance before: " ..
                    tostring(before))

                log("Balance after: " ..
                    tostring(state:GetCompanyMoney()))

                toast("Industrial resale bonus: " ..
                    formatMoney(bonus))

            end)

            if not ok then
                log("Resale error: " .. tostring(err))
            end
        end
    )
end)

if hookOK then
    log("Experimental resale hook registered")
else
    log("Resale hook unavailable: " ..
        tostring(hookError))
end

-- Read-only infrastructure diagnostics.

local function performanceReport()
    ExecuteInGameThread(function()

        local ok, err = pcall(function()

            local state = getState()
            assert(state, "No game state")

            local infra = state.Infrastructure

            log("=== PERFORMANCE REPORT ===")

            for _, field in ipairs({
                "PowerDemandKW",
                "PowerCapacityKW",
                "HeatKW",
                "CoolingCapacityKW",
                "RacksTotal",
                "RacksRunning",
                "RacksThrottled",
                "PowerCostPerSecond",
                "CoolingCostPerSecond"
            }) do

                log(field .. ": " ..
                    tostring(infra[field]))
            end

            for _, main in ipairs(
                FindAllOf("DCTWaterMain") or {}
            ) do

                if valid(main) and
                    main:GetFullName():find(
                        "PersistentLevel.", 1, true
                    )
                then
                    log("Water demand: " ..
                        tostring(
                            main.Budget.WantedLPerMin
                        ))

                    log("Water capacity: " ..
                        tostring(
                            main.Budget.BudgetLPerMin
                        ))

                    log("Water pressure: " ..
                        tostring(main.Budget.Pressure))
                end
            end

            local actor = getCrosshairTarget()

            if valid(actor) then

                local device, name = getDevice(actor)

                if device then
                    log("Target: " .. name)
                    log("Tier: " .. getTier(actor))
                    log("Capacity: " ..
                        tostring(currentCapacity(actor, device, name)))

                    pcall(function()
                        log("Load ratio: " ..
                            tostring(actor:GetLoadRatio()))
                    end)
                end
            end

            log("=== END REPORT ===")

            -- Report is logged without interrupting gameplay.

        end)

        if not ok then
            log("Performance error: " ..
                tostring(err))
        end
    end)
end

RegisterKeyBind(Key.F6, function()
    log("F6 received")
    performanceReport()
end)
RegisterKeyBind(Key.F9, function()
    log("F9 received")
    performanceReport()
end)
LoopAsync(60000, function()
    performanceReport()
    return false
end)
log("v0.60 Industrial Infrastructure Beta loaded")



-- Native distribution: extend settings only, never grant free actor upgrades.
local distributionReady = false
local lastDistributionError = nil
local function initializeDistribution()
    if distributionReady then return end
    local settings = StaticFindObject("/Script/AITycoon.Default__DCTCableSettings")
    assert(valid(settings), "Cable settings not ready")
    local sizes = settings.SplitterSizes
    local costs = settings.SplitterUpgradeCosts
    local levels = settings.SplitterSizeLevels
    local stock = {20, 50, 200, 400}
    assert(sizes:GetArrayNum() >= 4 and sizes:GetArrayNum() <= 10, "Unexpected splitter sizes")
    assert(costs:GetArrayNum() >= 3 and costs:GetArrayNum() <= 9, "Unexpected splitter costs")
    assert(levels:GetArrayNum() >= 4 and levels:GetArrayNum() <= 10, "Unexpected splitter levels")
    sizes:ForEach(function(i, entry)
        if i <= 4 then assert(entry:get() == stock[i], "Vanilla splitter capacity changed") end
    end)
    for i, capacity in ipairs(distribution.capacities) do
        sizes[i + 4] = capacity
        costs[i + 3] = distribution.costs[i]
        levels[i + 4] = distribution.requiredLevel
    end
    assert(sizes:GetArrayNum() == 10 and costs:GetArrayNum() == 9 and levels:GetArrayNum() == 10, "Distribution array length mismatch")
    settings.MaxSplitterStages = distribution.maxChainStages
    distributionReady = true
    log("Native distribution initialized: U upgrades, 40000 kW maximum")
end
local function tryDistribution()
    local ok, err = pcall(initializeDistribution)
    if not ok and tostring(err) ~= lastDistributionError then
        lastDistributionError = tostring(err)
        log("Distribution initialization: " .. lastDistributionError)
    end
end
-- Attempt immediately, then retry on game thread if settings are not ready.
tryDistribution()
LoopAsync(500, function()
    if distributionReady then return true end
    ExecuteInGameThread(tryDistribution)
    return false
end)

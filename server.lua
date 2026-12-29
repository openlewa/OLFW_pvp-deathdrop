local activeDrops = {}
local lastDropAt = {}

local function getPlayer(src)
    return exports['nd-pvp-bridge']:GetPlayer(src)
end

local function notify(src, message, nType)
    exports['nd-pvp-bridge']:Notify(src, message, nType or 'inform')
end

local function removeDropRecord(dropId)
    local entry = activeDrops[dropId]
    if not entry then return end

    activeDrops[dropId] = nil
    TriggerClientEvent('pvp_deathdrop:client:removeDropBlip', -1, dropId)
end

local function removeDropInventory(dropId)
    local inventory = exports.ox_inventory:GetInventory(dropId)
    if not inventory then return nil end

    exports.ox_inventory:RemoveInventory(dropId)
    return true
end

local function isDropEmpty(dropId)
    local items = exports.ox_inventory:GetInventoryItems(dropId)
    if not items then return true end
    return next(items) == nil
end

local function scheduleDropCleanup(dropId, lifetimeMs)
    return SetTimeout(lifetimeMs, function()
        local entry = activeDrops[dropId]
        if not entry then return end

        removeDropInventory(dropId)
        removeDropRecord(dropId)
    end)
end

local function playerItemsToDrop(src)
    local items = exports.ox_inventory:GetInventoryItems(src)
    if not items then return {} end

    local dropItems = {}
    for rawSlot, item in pairs(items) do
        local slot = tonumber(rawSlot)
        if slot and slot > Config.KeepHotbarSlots and item and item.name and item.count and item.count > 0 and item.name ~= 'money' then
            dropItems[#dropItems + 1] = {
                slot = slot,
                name = item.name,
                count = item.count,
                metadata = item.metadata or {}
            }
        end
    end

    table.sort(dropItems, function(a, b)
        return a.slot < b.slot
    end)

    return dropItems
end

local function removeDroppedItemsFromPlayer(src, dropItems)
    for i = 1, #dropItems do
        local row = dropItems[i]
        exports.ox_inventory:RemoveItem(src, row.name, row.count, row.metadata, row.slot, true, true)
    end
end

local function buildDropPayload(src, player, coords)
    local inventoryRows = playerItemsToDrop(src)
    local items = {}

    for i = 1, #inventoryRows do
        local row = inventoryRows[i]
        items[#items + 1] = { row.name, row.count, row.metadata }
    end

    local cash = 0

    if Config.DropCash then
        cash = math.max(exports.ox_inventory:Search(src, 'count', 'money') or 0, 0)
        if cash > 0 then
            items[#items + 1] = { 'money', cash, {} }
        end
    end

    if #items == 0 then
        return nil
    end

    return {
        inventoryRows = inventoryRows,
        items = items,
        coords = vec3(coords.x, coords.y, coords.z),
        cash = cash
    }
end

local function applyCashDrop(src, cashAmount)
    if not Config.DropCash then return end

    local cash = math.max(cashAmount or 0, 0)
    if cash <= 0 then return end
    exports.ox_inventory:RemoveItem(src, 'money', cash, nil, nil, true, true)
end

local function restoreDroppedItemsToPlayer(src, payload)
    for i = 1, #payload.inventoryRows do
        local row = payload.inventoryRows[i]
        exports.ox_inventory:AddItem(src, row.name, row.count, row.metadata, row.slot)
    end

    if Config.DropCash and payload.cash > 0 then
        exports.ox_inventory:AddItem(src, 'money', payload.cash)
    end
end

local function createDeathDrop(src, coords)
    local player = getPlayer(src)
    if not player then return end

    local payload = buildDropPayload(src, player, coords)
    if not payload then return end

    removeDroppedItemsFromPlayer(src, payload.inventoryRows)
    applyCashDrop(src, payload.cash)

    local prefix = Config.DropLabelPrefix or 'Death Drop'
    local dropId = exports.ox_inventory:CustomDrop(
        prefix,
        payload.items,
        payload.coords,
        Config.DropSlots,
        Config.DropWeight
    )

    if not dropId then
        restoreDroppedItemsToPlayer(src, payload)
        notify(src, 'Deathdrop konnte nicht erstellt werden. Items wurden wiederhergestellt.', 'error')
        return
    end

    local lifetimeMs = math.max(1, (Config.DropLifetimeMinutes or 20) * 60 * 1000)
    activeDrops[dropId] = {
        coords = payload.coords
    }
    activeDrops[dropId].expireTimer = scheduleDropCleanup(dropId, lifetimeMs)

    TriggerClientEvent('pvp_deathdrop:client:createDropBlip', -1, dropId, {
        x = payload.coords.x,
        y = payload.coords.y,
        z = payload.coords.z
    })

    notify(src, 'Du hast dein Inventar (außer Hotbar) und Bargeld gedroppt.', 'error')
end

local function syncActiveDropsForPlayer(src)
    for dropId, entry in pairs(activeDrops) do
        TriggerClientEvent('pvp_deathdrop:client:createDropBlip', src, dropId, {
            x = entry.coords.x,
            y = entry.coords.y,
            z = entry.coords.z
        })
    end
end

local function handleDeathDrop(src)
    local now = GetGameTimer()
    local last = lastDropAt[src] or 0
    if now - last < Config.DeathEventCooldownMs then return end
    lastDropAt[src] = now

    SetTimeout(Config.DeathDropDelayMs, function()
        local ped = GetPlayerPed(src)
        if ped == 0 then return end
        local coords = GetEntityCoords(ped)
        if not coords then return end
        createDeathDrop(src, coords)
    end)
end

-- Drops happen only on hospital respawn so an in-place revive keeps items.
-- Drop immediately at the current death coords, before the hospital teleport.
exports('CreateDeathDrop', function(src)
    src = tonumber(src)
    if not src then return false end

    local now = GetGameTimer()
    local last = lastDropAt[src] or 0
    if now - last < Config.DeathEventCooldownMs then return false end
    lastDropAt[src] = now

    local ped = GetPlayerPed(src)
    if ped == 0 then return false end
    local coords = GetEntityCoords(ped)
    if not coords then return false end

    createDeathDrop(src, coords)
    return true
end)

AddEventHandler('ND:characterLoaded', function(player)
    if not player or not player.source then return end
    syncActiveDropsForPlayer(player.source)
end)

RegisterNetEvent('pvp_deathdrop:server:tryCleanupDrop', function(dropId)
    dropId = tostring(dropId or '')
    local entry = activeDrops[dropId]
    if not entry then return end

    if isDropEmpty(dropId) then
        removeDropInventory(dropId)
        removeDropRecord(dropId)
    end
end)

CreateThread(function()
    while true do
        Wait(30000)

        for dropId in pairs(activeDrops) do
            if isDropEmpty(dropId) then
                removeDropInventory(dropId)
                removeDropRecord(dropId)
            elseif not exports.ox_inventory:GetInventory(dropId) then
                removeDropRecord(dropId)
            end
        end
    end
end)

AddEventHandler('playerDropped', function()
    local src = source
    lastDropAt[src] = nil
end)


local dropBlips = {}
local openDropId = nil

local function ensureBlip(dropId, coords)
    if not Config.Blip or not Config.Blip.enabled then return end
    if dropBlips[dropId] then return end

    local blip = AddBlipForCoord(coords.x + 0.0, coords.y + 0.0, coords.z + 0.0)
    SetBlipSprite(blip, Config.Blip.sprite or 1)
    SetBlipDisplay(blip, 4)
    SetBlipScale(blip, Config.Blip.scale or 0.9)
    SetBlipColour(blip, Config.Blip.colour or 3)
    SetBlipAsShortRange(blip, Config.Blip.shortRange == true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentString(Config.Blip.name or 'Death Drop')
    EndTextCommandSetBlipName(blip)

    dropBlips[dropId] = blip
end

local function removeBlip(dropId)
    local blip = dropBlips[dropId]
    if not blip then return end
    if DoesBlipExist(blip) then
        RemoveBlip(blip)
    end
    dropBlips[dropId] = nil
end

RegisterNetEvent('pvp_deathdrop:client:createDropBlip', function(dropId, coords)
    dropId = tostring(dropId or '')
    if dropId == '' or not coords then return end
    ensureBlip(dropId, coords)
end)

RegisterNetEvent('pvp_deathdrop:client:removeDropBlip', function(dropId)
    dropId = tostring(dropId or '')
    if dropId == '' then return end
    removeBlip(dropId)
    if openDropId == dropId then
        openDropId = nil
    end
end)

RegisterNetEvent('ox_inventory:openInventory', function(invType, data)
    if invType == 'drop' then
        local dropId = type(data) == 'table' and data.id or data
        openDropId = dropId and tostring(dropId) or nil
        return
    end

    openDropId = nil
end)

RegisterNetEvent('ox_inventory:closeInventory', function()
    if not openDropId then return end
    local dropId = openDropId
    openDropId = nil
    TriggerServerEvent('pvp_deathdrop:server:tryCleanupDrop', dropId)
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= cache.resource then return end
    for dropId in pairs(dropBlips) do
        removeBlip(dropId)
    end
end)

local menuOpen,spectating,spectateTarget,previousCoords=false,false,nil,nil
local noclipEnabled=false
local noclipEntity=nil
local noclipSpeedIndex=3
local noclipSpeeds={0.5,1.0,2.0,4.0,8.0,16.0}
local remoteNoclipPlayers={}

local function refreshLiveHeadshots(_) end
local function releaseHeadshots() end

RegisterCommand(Config.OpenCommand,function() TriggerServerEvent('cxyzzadmin:requestOpen') end,false)
RegisterKeyMapping(Config.OpenCommand,'Open CxyzzAdmin','keyboard',Config.OpenKey)
RegisterCommand(Config.ReportCommand,function(_,args)
    TriggerServerEvent('cxyzzadmin:createReport',table.concat(args,' '))
end,false)

CreateThread(function()
    Wait(1000)
    if Config.RequireDuty then TriggerEvent('chat:addSuggestion','/'..Config.DutyCommand,'Toggle staff duty') else TriggerEvent('chat:removeSuggestion','/'..Config.DutyCommand) end
    TriggerEvent('chat:addSuggestion','/'..Config.ReportCommand,'Contact the staff team',{
        {name='REASON',help='Explain why you need staff assistance'}
    })
end)
RegisterNetEvent('cxyzzadmin:open',function(data) menuOpen=true;SetNuiFocus(true,true);SendNUIMessage({action='open',data=data});refreshLiveHeadshots(data) end)
RegisterNetEvent('cxyzzadmin:updateData',function(data) SendNUIMessage({action='updateData',data=data});refreshLiveHeadshots(data) end)
RegisterNetEvent('cxyzzadmin:syncData',function(data) SendNUIMessage({action='syncData',data=data});refreshLiveHeadshots(data) end)
RegisterNetEvent('cxyzzadmin:forceClose',function() setNoclipState(false);menuOpen=false;SetNuiFocus(false,false);SendNUIMessage({action='forceClose'});releaseHeadshots() end)
RegisterNetEvent('cxyzzadmin:warning',function(data) SendNUIMessage({action='warning',data=data or {}}) end)
RegisterNUICallback('close',function(_,cb) menuOpen=false;SetNuiFocus(false,false);releaseHeadshots();cb({ok=true}) end)
RegisterNUICallback('refresh',function(_,cb) TriggerServerEvent('cxyzzadmin:refresh');cb({ok=true}) end)
RegisterNUICallback('action',function(d,cb) TriggerServerEvent('cxyzzadmin:action',d.action,tonumber(d.targetId),d.payload or {});cb({ok=true}) end)
RegisterNUICallback('claimReport',function(d,cb) TriggerServerEvent('cxyzzadmin:claimReport',tonumber(d.reportId));cb({ok=true}) end)
RegisterNUICallback('closeReport',function(d,cb) TriggerServerEvent('cxyzzadmin:closeReport',tonumber(d.reportId),d.note or '');cb({ok=true}) end)
RegisterNUICallback('requestBans',function(_,cb) TriggerServerEvent('cxyzzadmin:requestBans');cb({ok=true}) end)
RegisterNUICallback('offlineBan',function(d,cb) TriggerServerEvent('cxyzzadmin:offlineBan',d.cacheKey,d.payload or {});cb({ok=true}) end)
RegisterNUICallback('unban',function(d,cb) TriggerServerEvent('cxyzzadmin:unban',d.banId);cb({ok=true}) end)
RegisterNUICallback('serverCleanup',function(d,cb) TriggerServerEvent('cxyzzadmin:serverCleanup',tostring(d.type or ''));cb({ok=true}) end)
RegisterNetEvent('cxyzzadmin:cleanupResult',function(data) SendNUIMessage({action='cleanupResult',data=data or {}}) end)
RegisterNetEvent('cxyzzadmin:setFrozen',function(state) FreezeEntityPosition(PlayerPedId(),state) end)
RegisterNetEvent('cxyzzadmin:setMuted',function(serverId,state) if MumbleSetVolumeOverrideByServerId then MumbleSetVolumeOverrideByServerId(serverId,state and 0.0 or -1.0) end end)
RegisterNetEvent('cxyzzadmin:requestCoords',function(destination,mode) local c=GetEntityCoords(PlayerPedId());TriggerServerEvent('cxyzzadmin:coordsResponse',destination,mode,{x=c.x,y=c.y,z=c.z}) end)
RegisterNetEvent('cxyzzadmin:teleportCoords',function(c) SetEntityCoords(PlayerPedId(),c.x+0.0,c.y+0.0,c.z+0.5,false,false,false,false) end)
local function stopSpectate(reopen)
    if not spectating then return end

    local ped = PlayerPedId()
    NetworkSetInSpectatorMode(false, ped)
    ClearFocus()
    SetEntityVisible(ped, true, false)
    ResetEntityAlpha(ped)
    SetEntityCollision(ped, true, true)
    FreezeEntityPosition(ped, false)
    SetEntityInvincible(ped, false)
    SetEntityVelocity(ped, 0.0, 0.0, 0.0)

    if previousCoords then
        SetEntityCoordsNoOffset(ped, previousCoords.x, previousCoords.y, previousCoords.z, false, false, false)
        RequestCollisionAtCoord(previousCoords.x, previousCoords.y, previousCoords.z)
    end

    SendNUIMessage({action="spectateStop"})
    local returnId = spectateTarget
    spectating = false
    spectateTarget = nil
    if reopen ~= false then TriggerServerEvent("cxyzzadmin:requestOpen", returnId) end
    previousCoords = nil
end

RegisterNetEvent('cxyzzadmin:spectate', function(id, serverCoords)
    setNoclipState(false)

    id = tonumber(id)
    if not id then return end

    menuOpen = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'forceClose' })

    if spectating then
        stopSpectate(false)
        Wait(150)
    end

    local ownPed = PlayerPedId()
    previousCoords = GetEntityCoords(ownPed)

    FreezeEntityPosition(ownPed, true)
    SetEntityCollision(ownPed, false, false)
    SetEntityInvincible(ownPed, true)
    SetEntityVisible(ownPed, false, false)

    if type(serverCoords) == 'table' and serverCoords.x and serverCoords.y and serverCoords.z then
        local x, y, z = serverCoords.x + 0.0, serverCoords.y + 0.0, serverCoords.z + 0.0
        SetFocusPosAndVel(x, y, z, 0.0, 0.0, 0.0)
        RequestCollisionAtCoord(x, y, z)
    end

    local player, targetPed = -1, 0
    local timeout = GetGameTimer() + 10000
    repeat
        Wait(50)
        player = GetPlayerFromServerId(id)
        if player ~= -1 then
            targetPed = GetPlayerPed(player)
            if targetPed ~= 0 and DoesEntityExist(targetPed) then
                local coords = GetEntityCoords(targetPed)
                SetFocusPosAndVel(coords.x, coords.y, coords.z, 0.0, 0.0, 0.0)
                RequestCollisionAtCoord(coords.x, coords.y, coords.z)
            end
        end
    until (player ~= -1 and targetPed ~= 0 and DoesEntityExist(targetPed)) or GetGameTimer() >= timeout

    if player == -1 or targetPed == 0 or not DoesEntityExist(targetPed) then
        ClearFocus()
        SetEntityVisible(ownPed, true, false)
        SetEntityCollision(ownPed, true, true)
        FreezeEntityPosition(ownPed, false)
        SetEntityInvincible(ownPed, false)
        previousCoords = nil
        TriggerServerEvent("cxyzzadmin:requestOpen", id)
        return
    end

    NetworkSetInSpectatorMode(false, ownPed)
    Wait(50)
    NetworkSetInSpectatorMode(true, targetPed)
    spectating = true
    spectateTarget = id
end)

local nextSpectateUpdate = 0
local function drawSpectateText(text,x,y,scale)
    SetTextFont(4)
    SetTextScale(scale,scale)
    SetTextColour(255,255,255,235)
    SetTextOutline()
    SetTextCentre(false)
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayText(x,y)
end

CreateThread(function()
    while true do
        if spectating then
            local player=GetPlayerFromServerId(spectateTarget)
            if player==-1 then
                stopSpectate()
            else
                local ped=GetPlayerPed(player)
                if ped==0 or not DoesEntityExist(ped) then
                    stopSpectate()
                else
                    local health=math.max(0,GetEntityHealth(ped)-100)
                    local maxHealth=math.max(1,GetEntityMaxHealth(ped)-100)
                    local armour=GetPedArmour(ped)
                    if GetGameTimer() >= nextSpectateUpdate then
                        nextSpectateUpdate = GetGameTimer() + 200
                        SendNUIMessage({action='spectateUpdate',data={name=GetPlayerName(player),id=spectateTarget,health=health,maxHealth=maxHealth,armour=armour,monitoring=false}})
                    end
                    if IsControlJustPressed(0,44) then stopSpectate() end
                end
            end
            Wait(0)
        else
            Wait(500)
        end
    end
end)

RegisterNetEvent('cxyzzadmin:noclipVisibility', function(serverId, enabled)
    serverId = tonumber(serverId)
    if not serverId or serverId == GetPlayerServerId(PlayerId()) then return end
    remoteNoclipPlayers[serverId] = enabled == true or nil
end)

CreateThread(function()
    while true do
        local hasEntries = next(remoteNoclipPlayers) ~= nil
        if not hasEntries then
            Wait(500)
        else
            Wait(0)
            for serverId in pairs(remoteNoclipPlayers) do
                local player = GetPlayerFromServerId(serverId)
                if player ~= -1 then
                    local ped = GetPlayerPed(player)
                    if ped ~= 0 and DoesEntityExist(ped) then
                        SetEntityLocallyInvisible(ped)
                        local vehicle = GetVehiclePedIsIn(ped, false)
                        if vehicle ~= 0 and DoesEntityExist(vehicle) then
                            SetEntityLocallyInvisible(vehicle)
                        end
                    end
                end
            end
        end
    end
end)

local noclipInstructional = nil
local noclipHiddenPed = nil
local noclipHiddenEntity = nil

local function rotationToDirection(rotation)
    local z = math.rad(rotation.z)
    local x = math.rad(rotation.x)
    local cosX = math.abs(math.cos(x))
    return vector3(-math.sin(z) * cosX, math.cos(z) * cosX, math.sin(x))
end

local function requestInstructionalScaleform()
    if noclipInstructional and HasScaleformMovieLoaded(noclipInstructional) then
        return noclipInstructional
    end

    noclipInstructional = RequestScaleformMovie('instructional_buttons')
    while not HasScaleformMovieLoaded(noclipInstructional) do
        Wait(0)
    end
    return noclipInstructional
end

local function addInstructionalButton(scaleform, slot, control, label)
    PushScaleformMovieFunction(scaleform, 'SET_DATA_SLOT')
    PushScaleformMovieFunctionParameterInt(slot)
    ScaleformMovieMethodAddParamPlayerNameString(GetControlInstructionalButton(0, control, true))
    BeginTextCommandScaleformString('STRING')
    AddTextComponentSubstringPlayerName(label)
    EndTextCommandScaleformString()
    PopScaleformMovieFunctionVoid()
end

local function drawNoclipInstructions()
    local scaleform = requestInstructionalScaleform()

    PushScaleformMovieFunction(scaleform, 'CLEAR_ALL')
    PopScaleformMovieFunctionVoid()

    PushScaleformMovieFunction(scaleform, 'TOGGLE_MOUSE_BUTTONS')
    PushScaleformMovieFunctionParameterBool(false)
    PopScaleformMovieFunctionVoid()

    addInstructionalButton(scaleform, 0, 289, 'Toggle NoClip')
    addInstructionalButton(scaleform, 1, 21, ('Speed: %.1fx'):format(noclipSpeeds[noclipSpeedIndex]))
    addInstructionalButton(scaleform, 2, 44, 'Up')
    addInstructionalButton(scaleform, 3, 20, 'Down')
    addInstructionalButton(scaleform, 4, 32, 'Move')

    PushScaleformMovieFunction(scaleform, 'DRAW_INSTRUCTIONAL_BUTTONS')
    PushScaleformMovieFunctionParameterInt(-1)
    PopScaleformMovieFunctionVoid()

    DrawScaleformMovieFullscreen(scaleform, 255, 255, 255, 255, 0)
end

local function setNetworkNoclipVisibility(entity, enabled)
    if not entity or entity == 0 or not DoesEntityExist(entity) then return end

    if enabled then

        NetworkSetEntityInvisibleToNetwork(entity, true)
        SetEntityVisible(entity, false, false)
        SetEntityAlpha(entity, 125, false)
        SetEntityLocallyVisible(entity)
    else
        NetworkSetEntityInvisibleToNetwork(entity, false)
        SetEntityVisible(entity, true, false)
        ResetEntityAlpha(entity)
    end
end

local function restoreSingleNoclipEntity(entity)
    if not entity or entity == 0 or not DoesEntityExist(entity) then return end

    SetEntityVelocity(entity, 0.0, 0.0, 0.0)
    FreezeEntityPosition(entity, false)
    SetEntityCollision(entity, true, true)
    SetEntityInvincible(entity, false)
    setNetworkNoclipVisibility(entity, false)
end

local function restoreNoclipEntity(entity)
    local ped = PlayerPedId()
    local vehicle = IsPedInAnyVehicle(ped, false) and GetVehiclePedIsIn(ped, false) or 0

    restoreSingleNoclipEntity(entity)
    restoreSingleNoclipEntity(vehicle)
    restoreSingleNoclipEntity(ped)

    SetPlayerInvincible(PlayerId(), false)

    noclipHiddenPed = nil
    noclipHiddenEntity = nil
end

local function applyNoclipVisibility(entity, ped)

    setNetworkNoclipVisibility(entity, true)

    if ped ~= entity then
        setNetworkNoclipVisibility(ped, true)
    end

    noclipHiddenEntity = entity
    noclipHiddenPed = ped
end

function setNoclipState(enabled)
    enabled = enabled == true
    if noclipEnabled == enabled then return end

    if not enabled then
        noclipEnabled = false
        local entityToRestore = noclipEntity
        noclipEntity = nil

        restoreNoclipEntity(entityToRestore)
        TriggerServerEvent('cxyzzadmin:noclipStateChanged', false)
        CreateThread(function()
            Wait(0)
            restoreNoclipEntity(entityToRestore)
            Wait(100)
            restoreNoclipEntity(entityToRestore)
        end)
        return
    end

    noclipEnabled = true
    local ped = PlayerPedId()
    noclipEntity = IsPedInAnyVehicle(ped, false) and GetVehiclePedIsIn(ped, false) or ped

    SetEntityVelocity(noclipEntity, 0.0, 0.0, 0.0)
    FreezeEntityPosition(noclipEntity, true)
    SetEntityCollision(noclipEntity, false, false)
    SetEntityInvincible(noclipEntity, true)
    SetPlayerInvincible(PlayerId(), true)
    applyNoclipVisibility(noclipEntity, ped)
    TriggerServerEvent('cxyzzadmin:noclipStateChanged', true)
end

RegisterNetEvent('cxyzzadmin:toggleNoclip', function()
    setNoclipState(not noclipEnabled)
end)

RegisterNetEvent('cxyzzadmin:setNoclip', function(enabled)
    setNoclipState(enabled)
end)

RegisterCommand('+cxyzzadminNoclip', function()
    TriggerServerEvent('cxyzzadmin:requestNoclipToggle')
end, false)
RegisterCommand('-cxyzzadminNoclip', function() end, false)
RegisterKeyMapping('+cxyzzadminNoclip', 'Toggle CxyzzAdmin NoClip', 'keyboard', 'F2')

CreateThread(function()
    while true do
        if not noclipEnabled then
            Wait(400)
        else
            Wait(0)

            if not noclipEnabled then
                goto continue_noclip_loop
            end

            local ped = PlayerPedId()
            local entity = IsPedInAnyVehicle(ped, false) and GetVehiclePedIsIn(ped, false) or ped

            if noclipEntity ~= entity then
                restoreNoclipEntity(noclipEntity)
                noclipEntity = entity
            end

            local coords = GetEntityCoords(entity)
            local camRot = GetGameplayCamRot(2)
            local forward = rotationToDirection(camRot)
            local right = vector3(forward.y, -forward.x, 0.0)
            local movement = vector3(0.0, 0.0, 0.0)
            local speed = noclipSpeeds[noclipSpeedIndex]

            if IsDisabledControlJustPressed(0, 21) then
                noclipSpeedIndex = noclipSpeedIndex + 1
                if noclipSpeedIndex > #noclipSpeeds then noclipSpeedIndex = 1 end
                speed = noclipSpeeds[noclipSpeedIndex]
            end

            if IsDisabledControlPressed(0, 32) then movement = movement + forward end
            if IsDisabledControlPressed(0, 33) then movement = movement - forward end
            if IsDisabledControlPressed(0, 34) then movement = movement - right end
            if IsDisabledControlPressed(0, 35) then movement = movement + right end
            if IsDisabledControlPressed(0, 44) then movement = movement + vector3(0.0, 0.0, 1.0) end
            if IsDisabledControlPressed(0, 20) then movement = movement - vector3(0.0, 0.0, 1.0) end

            if #(movement) > 0.0 then
                movement = movement / #(movement)
                coords = coords + (movement * speed)
            end

            SetEntityVelocity(entity, 0.0, 0.0, 0.0)
            SetEntityRotation(entity, 0.0, 0.0, camRot.z, 2, false)
            SetEntityCoordsNoOffset(entity, coords.x, coords.y, coords.z, true, true, true)
            SetEntityCollision(entity, false, false)
            FreezeEntityPosition(entity, true)
            SetEntityInvincible(entity, true)
            SetPlayerInvincible(PlayerId(), true)
            applyNoclipVisibility(entity, ped)

            DisableControlAction(0, 21, true)
            DisableControlAction(0, 30, true)
            DisableControlAction(0, 31, true)
            DisableControlAction(0, 32, true)
            DisableControlAction(0, 33, true)
            DisableControlAction(0, 34, true)
            DisableControlAction(0, 35, true)
            DisableControlAction(0, 44, true)
            DisableControlAction(0, 20, true)
            DisablePlayerFiring(PlayerId(), true)

            drawNoclipInstructions()
        end

        ::continue_noclip_loop::
    end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName == GetCurrentResourceName() then
        setNoclipState(false)
        if noclipInstructional then
            SetScaleformMovieAsNoLongerNeeded(noclipInstructional)
            noclipInstructional = nil
        end
    end
end)

CreateThread(function()
    local holding = false
    while true do
        if IsControlPressed(0, 22) then
            if not holding then holding = true; SendNUIMessage({action='warningHold',holding=true}) end
        elseif holding then
            holding = false; SendNUIMessage({action='warningHold',holding=false})
        end
        Wait(50)
    end
end)

local function requestEntityControl(entity)
    if not entity or entity==0 or not DoesEntityExist(entity) then return false end
    if NetworkHasControlOfEntity(entity) then return true end
    NetworkRequestControlOfEntity(entity)
    local deadline=GetGameTimer()+750
    while not NetworkHasControlOfEntity(entity) and GetGameTimer()<deadline do Wait(0);NetworkRequestControlOfEntity(entity) end
    return NetworkHasControlOfEntity(entity)
end

local function vehicleHasPlayer(vehicle)
    local seats=GetVehicleModelNumberOfSeats(GetEntityModel(vehicle)) or 0
    for seat=-1,math.max(-1,seats-2) do
        local ped=GetPedInVehicleSeat(vehicle,seat)
        if ped and ped~=0 and IsPedAPlayer(ped) then return true end
    end
    return false
end

RegisterNetEvent('cxyzzadmin:cleanupWorldEntities',function(cleanupType)
    CreateThread(function()
        local pool={}
        if cleanupType=='cars' then pool=GetGamePool('CVehicle')
        elseif cleanupType=='props' then pool=GetGamePool('CObject')
        elseif cleanupType=='peds' then pool=GetGamePool('CPed') end
        for _,entity in ipairs(pool or {}) do
            if DoesEntityExist(entity) then
                local protected=(cleanupType=='cars' and vehicleHasPlayer(entity)) or (cleanupType=='peds' and IsPedAPlayer(entity))
                if not protected and requestEntityControl(entity) then
                    SetEntityAsMissionEntity(entity,true,true)
                    if cleanupType=='cars' then DeleteVehicle(entity) else DeleteEntity(entity) end
                end
            end
            Wait(0)
        end
    end)
end)

RegisterNetEvent('cxyzzadmin:reportCallAlert',function(data)
    SendNUIMessage({action='reportCallAlert',data=data or {}})
end)

RegisterNetEvent('cxyzzadmin:offlineBanResult',function(data)
    SendNUIMessage({action='offlineBanResult',data=data or {}})
end)

RegisterNetEvent('cxyzzadmin:punishmentsCleared', function(data)
    SendNUIMessage({action='punishmentsCleared', data=data or {}})
end)

RegisterNUICallback('clearPunishments',function(data,cb) TriggerServerEvent('cxyzzadmin:clearPunishments',data.targetId);cb({ok=true}) end)

RegisterNetEvent("cxyzzadmin:notification", function(data)
    SendNUIMessage({action="notification", data=data or {}})
end)

RegisterNUICallback('requestPerformance',function(_,cb) if menuOpen then TriggerServerEvent('cxyzzadmin:requestPerformance') end; cb({ok=true}) end)
RegisterNetEvent('cxyzzadmin:performance',function(data) if menuOpen then SendNUIMessage({action='performance',data=data}) end end)

RegisterNetEvent('cxyzzadmin:healPlayer',function()
    local ped=PlayerPedId()
    if not IsEntityDead(ped) then SetEntityHealth(ped,GetEntityMaxHealth(ped)); ClearPedBloodDamage(ped) end
end)
RegisterNetEvent('cxyzzadmin:enterVehicle',function(net,coords)
    local ped=PlayerPedId()
    if spectating then stopSpectate(false) end
    SetEntityCoords(ped,coords.x,coords.y,coords.z+1.0,false,false,false,false)
    local deadline=GetGameTimer()+5000
    while not NetworkDoesEntityExistWithNetworkId(net) and GetGameTimer()<deadline do Wait(50) end
    local v=NetToVeh(net)
    if v~=0 and DoesEntityExist(v) then
        for seat=0,GetVehicleMaxNumberOfPassengers(v)-1 do
            if IsVehicleSeatFree(v,seat) then TaskWarpPedIntoVehicle(ped,v,seat); return end
        end
    end
    SendNUIMessage({action='notification',data={title='Vehicle',message='No free passenger seat available.'}})
end)

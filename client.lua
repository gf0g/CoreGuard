local config = {
    targetServerAddress = "127.0.0.1:30120",
    errorMessage = "Connection error to CoreGuard servers",
    redirectDelay = 5000
}

AddEventHandler('onClientMapStart', function()
    SetNuiFocus(false, false)
end)

AddEventHandler('onClientResourceStart', function(resourceName)
    if GetCurrentResourceName() ~= resourceName then
        return
    end

    Citizen.SetTimeout(config.redirectDelay, function()
        TriggerServerEvent('coreguard:requestRedirect')
    end)
end)

RegisterNetEvent('coreguard:showError')
AddEventHandler('coreguard:showError', function()
    SetNotificationTextEntry('STRING')
    AddTextComponentString(config.errorMessage)
    DrawNotification(false, false)
end)

RegisterNetEvent('coreguard:redirectToServer')
AddEventHandler('coreguard:redirectToServer', function(serverAddress)
    TriggerServerEvent('coreguard:playerRedirected')
    SetNuiFocus(false, false)
    TriggerServerEvent('playerConnecting')
    Citizen.InvokeNative(0x6811A2B6, serverAddress)
end)

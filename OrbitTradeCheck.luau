-- Retired checker. Keep existing loaders valid and close any previous panel.
local player = game:GetService("Players").LocalPlayer
local gui = player and player:FindFirstChildOfClass("PlayerGui")
if gui then
    for _, panel in ipairs(gui:GetChildren()) do
        if panel.Name == "OrbitTradeCheck" and panel:IsA("ScreenGui") then
            panel:Destroy()
        end
    end
end

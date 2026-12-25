-- Read-only direct trade and post-trade hop check.
local players=game:GetService("Players")
local p=players.LocalPlayer
while not p do task.wait(.2) p=players.LocalPlayer end
local env=type(getgenv)=="function" and getgenv() or _G
local pg=p:WaitForChild("PlayerGui")
local prior=pg:FindFirstChild("OrbitTradeCheck")
if prior then prior:Destroy() end
local gui=Instance.new("ScreenGui")
gui.Name="OrbitTradeCheck"
gui.IgnoreGuiInset=true
gui.DisplayOrder=2147483647
gui.Parent=pg
gui.ResetOnSpawn=false
local label=Instance.new("TextButton")
label.Size=UDim2.new(.98,0,.94,0)
label.Position=UDim2.fromScale(.01,.03)
label.TextWrapped=true
label.TextScaled=true
label.BackgroundColor3=Color3.fromRGB(12,22,40)
label.TextColor3=Color3.fromRGB(150,255,224)
label.Parent=gui
Instance.new("UITextSizeConstraint",label).MaxTextSize=18
local last=""
local started=os.clock()
local function snapshot()
    local s=env.EggHubTrade
    if type(s)~="table" then s=nil end
    local panel=pg:FindFirstChild("KadResetPanel")
    local reset=panel and panel:FindFirstChild("RESET",true)
    local errorLabel=panel and panel:FindFirstChild("Status",true)
    local stage=panel and (panel:GetAttribute("KadStage") or (reset and reset.Text) or "Panel found")
    local version=panel and panel:GetAttribute("KadVersion") or (s and s.requestVersion)
    local loaded=game:IsLoaded()
    local client=p:GetAttribute("ClientLoaded")==true
    local points=p:GetAttribute("TimePoints")
    local step=p:GetAttribute("TutorialStep")
    local mainName=s and s.username or "Gurbtwerz"
    local main=players:FindFirstChild(mainName)
    local storage=game:GetService("ReplicatedStorage")
    local folder=storage:FindFirstChild("EggGame")
    local remotes=folder and folder:FindFirstChild("Remotes")
    local remote=remotes and remotes:FindFirstChild("Trade")
    local pending=p:GetAttribute("KadCompletedTradeHop")==game.JobId and game.JobId~=""
    local connected=s and s.connection and s.connection.Connected
    local status
    if errorLabel and errorLabel.Visible then status="Panel error | "..errorLabel.Text
    elseif not loaded then status="Loading game"
    elseif pending then status="Hop pending in this server"
    elseif not panel and not s then status="No Kad panel or visible session"
    elseif not client then status="Waiting for ClientLoaded"
    elseif not remote then status="Waiting for Trade remote"
    elseif not s then status="Panel visible | session not shared yet"
    elseif step~=nil or p:GetAttribute("LocalTutorialRunning") then status="Tutorial active"
    elseif s.lastStep and s.lastStep~="Train" then status="Waiting for tutorial completion"
    elseif points==nil then status="TimePoints unavailable"
    elseif s.inTrade then status="Trade in progress"
    elseif not main then status="Waiting for @"..mainName
    elseif main==p then status="Main account | run this on an alt"
    elseif p:GetAttribute("LocalTradeTo_"..main.UserId)=="complete" then status="Trade completed"
    elseif tonumber(points) and tonumber(points)<(s.minimumPoints or 500) then status="Below trade minimum"
    elseif connected then status="Trade listener active"
    else status="Listener inactive | check history" end
    local rows={
        "@"..p.Name.." | "..math.floor(os.clock()-started).."s | v"..tostring(version or "?"),
        status,
        "Startup | "..tostring(stage or "No panel"),
        "Game "..tostring(loaded).." | Client "..tostring(client).." | Remote "..tostring(remote~=nil),
        "Points "..tostring(points).." / "..tostring(s and s.minimumPoints or 500).." | main here "..tostring(main~=nil),
        "Tutorial "..tostring(step).." | Listener "..(s and tostring(connected==true) or "unknown"),
        "Trade | "..tostring(p:GetAttribute("KadTradeResult") or "No result recorded"),
        "Hop | "..tostring(p:GetAttribute("KadHopStatus") or "No status yet")
    }
    if main and main~=p then
        local id=main.UserId
        table.insert(rows,"Local status | "..tostring(p:GetAttribute("LocalTradeTo_"..id) or "none"))
    end
    return table.concat(rows,"\n")
end
label.Activated:Connect(function()
    if type(setclipboard)=="function" then pcall(setclipboard,last) end
    gui:Destroy()
end)
while gui.Parent do
    local ok,result=pcall(snapshot)
    last=ok and result or ("Checker error | "..tostring(result))
    label.Text=last.."\nTap to copy and close"
    task.wait(1)
end

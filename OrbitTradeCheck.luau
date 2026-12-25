-- Read-only direct trade and post-trade hop check.
local players=game:GetService("Players")
local p=players.LocalPlayer
local env=type(getgenv)=="function" and getgenv() or _G
local s=env.EggHubTrade
local pg=p:WaitForChild("PlayerGui")
local prior=pg:FindFirstChild("OrbitTradeCheck")
if prior then prior:Destroy() end
local gui=Instance.new("ScreenGui")
gui.Name="OrbitTradeCheck"
gui.IgnoreGuiInset=true
gui.DisplayOrder=2147483647
gui.Parent=pg
local label=Instance.new("TextButton")
label.Size=UDim2.new(.98,0,.94,0)
label.Position=UDim2.fromScale(.01,.03)
label.TextWrapped=true
label.TextScaled=true
label.BackgroundColor3=Color3.fromRGB(12,22,40)
label.TextColor3=Color3.fromRGB(150,255,224)
label.Parent=gui
Instance.new("UITextSizeConstraint",label).MaxTextSize=18
local rows={}
local function show(line)
 table.insert(rows,line)
 label.Text=table.concat(rows,"\n").."\nTap to copy and close"
end
label.Activated:Connect(function()
 if type(setclipboard)=="function" then pcall(setclipboard,table.concat(rows,"\n")) end
 gui:Destroy()
end)
show("Trade check | @"..p.Name)
show("Points "..tostring(p:GetAttribute("TimePoints")).." | main here "..tostring(players:FindFirstChild("Gurbtwerz")~=nil))
show("Trade | "..tostring(p:GetAttribute("KadTradeResult") or "No result recorded"))
show("Hop | "..tostring(p:GetAttribute("KadHopStatus") or "No v19 status"))
show("Pending hop here | "..tostring(p:GetAttribute("KadCompletedTradeHop")==game.JobId))
if type(s)~="table" then show("Trade session unavailable in this script environment") return end
show("Configured @"..tostring(s.username).." | version "..tostring(s.requestVersion).." | min "..tostring(s.minimumPoints))
show("Loaded "..tostring(p:GetAttribute("ClientLoaded")).." | tutorial "..tostring(p:GetAttribute("TutorialStep")))
show("Listener "..tostring(s.connection~=nil and s.connection.Connected).." | in trade "..tostring(s.inTrade==true).." | walking "..tostring(s.walking==true))
local main=players:FindFirstChild(s.username or "Gurbtwerz")
if main and main~=p then
    local id=main.UserId
    local ok,exists=pcall(isfile,"EggTrade_"..id.."_"..p.UserId..".txt")
    show("Trade file "..(ok and tostring(exists) or "unavailable").." | status "..tostring(p:GetAttribute("LocalTradeTo_"..id)))
end

-- Run on one alt with kad_old active. One Orbit availability probe, no trade or movement.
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
if type(s)~="table" then show("No active alt trade session visible. Check kad_old.lua.") return end
local main=players:FindFirstChild("Gurbtwerz")
local points=tonumber(p:GetAttribute("TimePoints"))
show("Configured @"..tostring(s.username).." | version "..tostring(s.requestVersion))
show("Points "..tostring(points).." / "..tostring(s.minimumPoints))
show("Loaded "..tostring(p:GetAttribute("ClientLoaded")).." | tutorial "..tostring(p:GetAttribute("TutorialStep")).." | last "..tostring(s.lastStep))
show("Tutorial running "..tostring(p:GetAttribute("LocalTutorialRunning")==true).." | listener "..tostring(s.connection~=nil and s.connection.Connected))
if not main or main==p then show("Run on an alt in the same server as @Gurbtwerz") return end
local id=main.UserId
local ok,exists=pcall(isfile,"EggTrade_"..id.."_"..p.UserId..".txt")
show("Trade file "..(ok and tostring(exists) or "unavailable").." | write "..type(writefile))
show("Status "..tostring(p:GetAttribute("LocalTradeTo_"..id)).." | done "..tostring(p:GetAttribute("EggTradeDone_"..p.UserId.."_"..id)==true or (s.alreadyTraded and s.alreadyTraded[p.UserId]==true)))
show("Stopped "..tostring(s.stopped==true).." | in trade "..tostring(s.inTrade==true).." | walking "..tostring(s.walking==true))
local send=request or http_request or (syn and syn.request)
if type(send)~="function" then show("HTTP unavailable") return end
local http=game:GetService("HttpService")
show("Checking Orbit once...")
local success,result=pcall(function()
 local response=send({Url="https://mutation-tracker.onrender.com/trade-intent",Method="POST",
 Headers={["Content-Type"]="application/json"},Body=http:JSONEncode({probe=true,account=p.UserId,username=p.Name,mainId=id,placeId=game.PlaceId,serverId=game.JobId})})
 if tonumber(response.StatusCode)==403 then return "Orbit does not list this alt online here" end
 if tonumber(response.StatusCode)~=200 then return "Orbit HTTP "..tostring(response.StatusCode) end
 local data=http:JSONDecode(response.Body)
 return data.open==true and "Orbit window OPEN" or "Orbit window CLOSED | main is not accepting now"
end)
if gui.Parent then show(success and result or "Orbit request failed") end

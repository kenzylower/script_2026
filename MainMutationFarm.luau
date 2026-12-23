-- Optional private settings in the local launcher: OrbitPickupWebhook and OrbitHarvestKey. Never commit their values.
-- FARM ORBIT ROUTES | private main
-- Standalone main. Put in auto-execution on GurbPj only, without other movement scripts.
local Noclip=true
local playerClearance=32 -- Return walk only, after pickup confirmation. Zero disables steering.
local playerScanRadius=150
local showPlayerRadius=true
local warningRadius=60
local returnClearance=36 -- Avoid destinations with a player this close.
local treeScanSeconds=5
local dropWaitSeconds=10 -- Maximum after chopping. Collect immediately on a match.
local pickupRetry=.08
local pickupDistance=3
local dropScan=.04
local swingInterval=.6 -- Still wait for Axe.Enabled.
local pickupWebhook=(type(getgenv)=="function" and getgenv() or _G).OrbitPickupWebhook or ""
local pickupWindow=10 -- Retry the same loaded drop after the first interaction.
local secureWaitSeconds=2 -- Starts only on reaching the return waypoint.
-- Smaller numbers win across all eligible servers. Prefer local on ties.
local prioritizeLowerZones=true -- Prefer lower zones only within the same mutation priority.
local mutationPriority={glitched=1,giantHigh=2,divine=3,nebula=4,giantLow=5,astral=6}
local giantMin,giantMax=900,1000
local giantLowMax,giantHighMin=980,990
local giantSearchRadius=100 -- Horizontal studs from the chopped trunk, new matching drops only.
local ignoredZones={[1]=true,[2]=true,[3]=true,[28]=true} -- Remove a zone when it unlocks.
local homes={
    Vector3.new(39.049366, 3.304319, -46.322594),
    Vector3.new(44.398415, 3.454756, -15.193627),
    Vector3.new(45.500626, 3.454757, 16.201191),
    Vector3.new(46.776169, 3.454757, 52.587215),
}
local zones={
Vector3.new(111.27, 3.10, 22.99),
Vector3.new(166.21, 3.10, -1.24),
Vector3.new(220.71, 3.10, 26.47),
Vector3.new(273.60, 3.10, 33.00),
Vector3.new(336.62, 3.10, 7.95),
Vector3.new(383.80, 3.10, 27.06),
Vector3.new(451.09, 3.10, 6.17),
Vector3.new(502.48, 3.10, -3.13),
Vector3.new(554.86, 3.10, -1.95),
Vector3.new(608.36, 3.10, 25.46),
Vector3.new(668.52, 3.10, 24.02),
Vector3.new(721.12, 3.10, 28.90),
Vector3.new(786.96, 3.10, 3.02),
Vector3.new(835.17, 3.10, 1.38),
Vector3.new(892.25, 3.10, 24.57),
Vector3.new(949.20, 5.31, -26.51),
Vector3.new(1002.33, 3.10, 25.82),
Vector3.new(1061.03, 3.10, 28.10),
Vector3.new(1117.13, 3.10, 30.73),
Vector3.new(1174.28, 3.35, 33.08),
Vector3.new(1231.87, 3.10, -20.50),
Vector3.new(1287.28, 3.10, 18.53),
Vector3.new(1343.34, 3.10, -23.57),
Vector3.new(1396.76, 3.10, 22.75),
Vector3.new(1456.49, 3.10, 26.58),
Vector3.new(1507.94, 3.10, 27.18),
Vector3.new(1562.97, 3.10, 29.48),
Vector3.new(1619.24, 3.10, -22.72),
}
local players=game:GetService("Players")
if not game:IsLoaded() then game.Loaded:Wait() end
local player=players.LocalPlayer
while not player do task.wait(.2) player=players.LocalPlayer end
if player.Name:lower()~="gurbpj" or game.PlaceId~=86473586185495 then return end
local env=type(getgenv)=="function" and getgenv() or _G
if env.StopMainMutationFarm then env.StopMainMutationFarm() end
if env.StopMutationFinder then env.StopMutationFinder() end
local pg=player:WaitForChild("PlayerGui")
local gui=Instance.new("ScreenGui")
gui.Name="MainMutationFarm"
gui.ResetOnSpawn=false
gui.DisplayOrder=2147483647
gui.Parent=pg
local box=Instance.new("TextLabel")
box.Size=UDim2.new(.94,0,0,62)
box.Position=UDim2.fromOffset(3,3)
box.BackgroundColor3=Color3.fromRGB(11,20,35)
box.TextColor3=Color3.fromRGB(103,255,211)
box.Font=Enum.Font.GothamBold
box.TextWrapped=true
box.TextScaled=true
box.Text="Waiting for client"
box.Parent=gui
Instance.new("UISizeConstraint",box).MaxSize=Vector2.new(380,62)
Instance.new("UITextSizeConstraint",box).MaxTextSize=14
Instance.new("UICorner",box)
local close=Instance.new("TextButton")
close.AnchorPoint=Vector2.new(1,0)
close.Position=UDim2.new(1,0,1,2)
close.Size=UDim2.fromOffset(70,25)
close.BackgroundColor3=Color3.fromRGB(128,38,56)
close.TextColor3=Color3.new(1,1,1)
close.Text="STOP"
close.Parent=box
local badge=Instance.new("TextLabel")
badge.Name="FruitResult"
badge.Size=UDim2.new(1,0,0,44)
badge.Position=UDim2.new(0,0,1,30)
badge.BackgroundColor3=Color3.fromRGB(11,20,35)
badge.Font=Enum.Font.GothamBold
badge.TextScaled=true
badge.TextWrapped=true
badge.Visible=false
badge.Parent=box
Instance.new("UICorner",badge)
Instance.new("UITextSizeConstraint",badge).MaxTextSize=14
local stopped,cleanup,held,moveConn,tpConn=false
local http=game:GetService("HttpService")
local tp=game:GetService("TeleportService")
local url="https://mutation-tracker.onrender.com"
local send=request or http_request or (syn and syn.request)
local lastMessage
local function say(msg)
    if stopped or msg==lastMessage then return end
    lastMessage=msg
    box.Text="GurbPj  |  Mutation farm\n"..msg
    print("[Farm]",msg)
end
local function avatar()
    local c=player.Character
    local r=c and c:FindFirstChild("HumanoidRootPart")
    local h=c and c:FindFirstChildOfClass("Humanoid")
    if r and h and h.Health>0 then return r,h,c end
end
local function ready()
    return not stopped and player:GetAttribute("ClientLoaded")==true and avatar()~=nil
end
local function stopWalking()
    if moveConn then moveConn:Disconnect() moveConn=nil end
    local _,h=avatar()
    if h then h:Move(Vector3.zero,false) end
end
local function halt()
    stopWalking()
    if held then pcall(function() held:InputHoldEnd() end) held=nil end
    if cleanup then cleanup() cleanup=nil end
end
local noticeLink,pickup
local function stop()
    if stopped then return end
    stopped=true
    halt()
    if tpConn then tpConn:Disconnect() end
    if noticeLink then noticeLink:Disconnect() end
    pickup=nil
    env.StopMainMutationFarm=nil
    if gui.Parent then gui:Destroy() end
end
env.StopMainMutationFarm=stop
close.Activated:Connect(stop)
gui.Destroying:Connect(stop)
-- Apply the measured third-person view once, relative to the current avatar.
task.spawn(function()
    local frame=game:GetService("RunService").RenderStepped
    while not stopped do
        frame:Wait()
        local cam=workspace.CurrentCamera
        local root,h=avatar()
        if ready() and cam and root and cam.CameraSubject==h and cam.CameraType~=Enum.CameraType.Scriptable then
            local lo,hi=player.CameraMinZoomDistance,player.CameraMaxZoomDistance
            local distance=math.clamp(106.03,lo,hi)
            local direction=CFrame.fromOrientation(math.rad(-61.3),math.rad(-88.7),0).LookVector
            local ok,err=pcall(function()
                player.CameraMinZoomDistance=distance
                player.CameraMaxZoomDistance=distance
                cam.FieldOfView=70
                for _=1,3 do
                    if stopped or workspace.CurrentCamera~=cam or cam.CameraSubject~=h or not root.Parent then break end
                    local focus=cam.Focus.Position
                    if (focus-root.Position).Magnitude>10 then focus=root.Position+Vector3.new(0,2,0) end
                    cam.CFrame=CFrame.lookAt(focus-direction*distance,focus)
                    frame:Wait()
                end
            end)
            if math.abs(player.CameraMaxZoomDistance-distance)<.001 then player.CameraMaxZoomDistance=hi end
            if math.abs(player.CameraMinZoomDistance-distance)<.001 then player.CameraMinZoomDistance=lo end
            if not ok then warn("[Farm] Startup camera",err) end
            return
        end
    end
end)
-- Read diagnostics on normal Orbit syncs. A test is never a farm target.
local testBanner=Instance.new("TextLabel")
testBanner.Name="OrbitTest"
testBanner.Size=UDim2.new(1,-74,0,25)
testBanner.Position=UDim2.new(0,0,1,2)
testBanner.BackgroundColor3=Color3.fromRGB(56,55,144)
testBanner.TextColor3=Color3.new(1,1,1)
testBanner.Font=Enum.Font.GothamBold
testBanner.TextScaled=true
testBanner.Visible=false
testBanner.Parent=box
Instance.new("UICorner",testBanner)
Instance.new("UITextSizeConstraint",testBanner).MaxTextSize=14
local lastTestId
local function showTests(data)
    if stopped or type(data)~="table" or type(data.tests)~="table" then return end
    local item=data.tests[1]
    if type(item)~="table" or item.test~=true or type(item.id)~="string"
        or type(item.username)~="string" or lastTestId==item.id then return end
    lastTestId=item.id
    local text="TEST | @"..item.username.." | "..item.id:sub(1,8)
    if #data.tests>1 then text=text.." (+"..(#data.tests-1)..")" end
    testBanner.Text=text
    testBanner.Visible=true
    print("[Orbit]",text)
    task.delay(20,function()
        if not stopped and lastTestId==item.id then testBanner.Visible=false end
    end)
end
local function api(path,data)
    if type(send)~="function" then return nil,"HTTP unavailable" end
    local options={Url=url..path,Method=data and "POST" or "GET",
        Headers={["Content-Type"]="application/json"}}
    if data then options.Body=http:JSONEncode(data) end
    local success,res=pcall(send,options)
    if not success or type(res)~="table" then return nil,"Network error" end
    if tonumber(res.StatusCode)~=200 then return nil,"HTTP "..tostring(res.StatusCode) end
    local decoded,body=pcall(function() return http:JSONDecode(res.Body) end)
    if decoded and type(body)=="table" then return body end
    return nil,"Server waking up"
end
local function startNoclip()
    if not Noclip then return function() end end
    local folder = Instance.new("Folder")
    folder.Name = "TrainingWalkContacts"
    folder.Parent = workspace
    local params = OverlapParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    local previous,character = {},nil
    local function update()
        local r,h,c = avatar()
        if character ~= c then
            folder:ClearAllChildren()
            previous,character = {},c
        end
        if not r or stopped or not gui.Parent then return end
        local excluded={c}
        for _,other in ipairs(players:GetPlayers()) do
            if other~=player and other.Character then table.insert(excluded,other.Character) end
        end
        params.FilterDescendantsInstances = excluded
        local nearby = {}
        for _,part in ipairs(workspace:GetPartBoundsInBox(r.CFrame,Vector3.new(12,5,12),params)) do
            local cf,size = part.CFrame,part.Size
            local top = part.Position.Y + .5*(math.abs(cf.RightVector.Y)*size.X
                + math.abs(cf.UpVector.Y)*size.Y + math.abs(cf.LookVector.Y)*size.Z)
            if part.CanCollide and top > r.Position.Y-1 and part ~= workspace.Terrain then
                nearby[part] = true
                if not previous[part] then
                    local links = {}
                    for _,body in ipairs(c:GetChildren()) do
                        if body:IsA("BasePart") then
                            local link = Instance.new("NoCollisionConstraint")
                            link.Part0,link.Part1 = body,part
                            link.Parent = folder
                            table.insert(links,link)
                        end
                    end
                    previous[part] = links
                end
            end
        end
        for part,links in pairs(previous) do
            if not nearby[part] then
                for _,link in ipairs(links) do link:Destroy() end
                previous[part] = nil
            end
        end
    end
    local elapsed = .1
    local conn = game:GetService("RunService").Stepped:Connect(function(_,dt)
        elapsed = elapsed+dt
        if elapsed >= .1 then elapsed = 0 update() end
    end)
    return function()
        conn:Disconnect()
        folder:Destroy()
    end
end
local function lower(x) return tostring(x or ""):lower() end
local function giant(x) local v=lower(x):gsub("%s+","") return tonumber(v:match("^giant%+?(%d+)%%$") or v:match("^%+?(%d+)%%$")) end
local function kind(x) local v=lower(x):match("^%s*(.-)%s*$") return v:find("glitch",1,true) and "glitched" or v end
local function priority(x)
    local size=giant(x)
    if size then
        if size>=giantHighMin and size<=giantMax then return mutationPriority.giantHigh end
        if size>=giantMin and size<=giantLowMax then return mutationPriority.giantLow end
        return nil
    end
    return mutationPriority[kind(x)]
end
local function eligible(r,expiry)
    if type(r)~="table" or r.test or r.visited or r.placeId~=game.PlaceId
        or r.expiresAt~=expiry or r.cycleStart~=expiry-300 or not zones[r.zone]
        or ignoredZones[r.zone]
        or type(r.fruit)~="string" or r.fruit=="" or type(r.serverId)~="string"
        or #r.serverId~=36 or not r.serverId:match("^[%x%-]+$") then return false end
    return priority(r.mutation)~=nil
end
local function matches(obj,r)
    if not obj then return false end
    local size=giant(r.mutation)
    if size then return tonumber(obj:GetAttribute("Giant"))==size end
    return kind(obj:GetAttribute("Mutation"))==kind(r.mutation)
end
local function position(obj)
    if obj:IsA("BasePart") then return obj.Position end
    local trunk=obj:FindFirstChild("Trunk",true)
    if trunk and trunk:IsA("BasePart") then return trunk.Position end
    if obj:IsA("Model") and obj:FindFirstChildWhichIsA("BasePart",true) then return obj:GetPivot().Position end
    local part=obj:FindFirstChildWhichIsA("BasePart",true)
    return part and part.Position
end
local function flat(a,b) return Vector3.new(a.X-b.X,0,a.Z-b.Z) end
local function treeMatches(t,r)
    local state=t:GetAttribute("State")
    if state and state~="Standing" then return false end
    local f=t:FindFirstChild("HangingFruit",true)
    if not lower(t.Name):find(lower(r.fruit),1,true) and lower(t:GetAttribute("FruitName"))~=lower(r.fruit)
        and not (f and lower(f:GetAttribute("FruitName"))==lower(r.fruit)) then return false end
    if f and not giant(r.mutation) and f:GetAttribute("Mutation")~=nil then return matches(f,r) end
    return matches(f,r) or matches(t,r)
end
local function findTree(r)
    local x=workspace
    for _,k in ipairs({"Lobby","TreeZones","Zone"..r.zone,"Trees"}) do
        x=x:FindFirstChild(k)
        if not x then return end
    end
    local loaded=false
    for _,t in ipairs(x:GetChildren()) do
        if not loaded and position(t) then loaded=true end
        if treeMatches(t,r) and position(t) then return t end
    end
    return nil,loaded
end
local function carryingFruit()
    return pickup~=nil and pickup.carrying==true and not pickup.secured and not stopped
end
local function otherBodies(origin)
    if not carryingFruit() then return {} end
    local bodies={}
    for _,other in ipairs(players:GetPlayers()) do
        local char=other~=player and other.Character
        local body=char and char:FindFirstChild("HumanoidRootPart")
        local hum=char and char:FindFirstChildOfClass("Humanoid")
        if body and (not hum or hum.Health>0) and (not origin or
            (math.abs(body.Position.Y-origin.Y)<10 and flat(body.Position,origin).Magnitude<=playerScanRadius)) then
            table.insert(bodies,body)
        end
    end
    return bodies
end
-- Local-only proximity display. Never adds parts to player characters.
local proximity=Instance.new("TextLabel")
proximity.Visible=false
proximity.Name="NearbyPlayers"
proximity.Position=UDim2.new(0,0,1,2)
proximity.Size=UDim2.new(1,-75,0,25)
proximity.BackgroundColor3=Color3.fromRGB(11,20,35)
proximity.Font=Enum.Font.GothamBold
proximity.TextScaled=true
proximity.Text="Scanning players"
proximity.TextColor3=Color3.new(1,1,1)
proximity.Parent=box
Instance.new("UICorner",proximity)
Instance.new("UITextSizeConstraint",proximity).MaxTextSize=13
local function watchPlayers()
    local disks={}
    local safe=Color3.fromRGB(103,255,211)
    local near=Color3.fromRGB(255,195,70)
    local danger=Color3.fromRGB(255,94,92)
    while not stopped and gui.Parent do
        local root=carryingFruit() and avatar()
        proximity.Visible=carryingFruit()
        testBanner.Position=UDim2.new(0,0,1,proximity.Visible and 77 or 2)
        local seen,nearest,dist,count={},nil,math.huge,0
        if root then
            for _,body in ipairs(otherBodies(root.Position)) do
                local d=flat(body.Position,root.Position).Magnitude
                if d<dist then nearest,dist=body,d end
                if d<=warningRadius then count=count+1 end
                if showPlayerRadius and playerClearance>0 then
                    seen[body]=true
                    local disk=disks[body]
                    if not disk or not disk.Parent then
                        disk=Instance.new("Part")
                        disk.Name="LocalPlayerBuffer"
                        disk.Shape=Enum.PartType.Cylinder
                        disk.Anchored=true
                        disk.CanCollide=false
                        disk.CanTouch=false
                        disk.CanQuery=false
                        disk.CastShadow=false
                        disk.Material=Enum.Material.Neon
                        disk.Size=Vector3.new(.1,2*playerClearance,2*playerClearance)
                        disk.Transparency=.85
                        disks[body]=disk
                    end
                    disk.Color=d<=playerClearance and danger or near
                    disk.CFrame=CFrame.new(body.Position-Vector3.new(0,2.86,0))*CFrame.Angles(0,0,math.pi/2)
                    disk.Parent=workspace.CurrentCamera
                end
            end
        end
        for body,disk in pairs(disks) do
            if not seen[body] then disk:Destroy() disks[body]=nil end
        end
        local closeNow=dist<=playerClearance
        proximity.TextColor3=closeNow and danger or count>0 and near or safe
        if not root then
            proximity.Text="Waiting for character"
        elseif nearest and nearest.Parent then
            local label=closeNow and "DANGER" or count>0 and "NEAR" or "CLEAR"
            proximity.Text=string.format("%s %d  |  %s  |  %.0f studs",label,count,nearest.Parent.Name,dist)
        else
            proximity.Text="CLEAR  |  No players within "..playerScanRadius
        end
        task.wait(.1)
    end
    for _,disk in pairs(disks) do disk:Destroy() end
end
task.spawn(watchPlayers)
local routeRandom=Random.new()
local function chooseHome(current)
    local bodies=otherBodies()
    local clear,best,bestGap={},nil,-1
    for i,point in ipairs(homes) do
        local gap=math.huge
        for _,body in ipairs(bodies) do
            if math.abs(body.Position.Y-point.Y)<10 then
                gap=math.min(gap,flat(body.Position,point).Magnitude)
            end
        end
        if gap>=returnClearance then
            if i==current then return current end
            table.insert(clear,i)
        end
        if gap>bestGap then best,bestGap=i,gap end
    end
    if #clear==0 then return best,true end
    return clear[routeRandom:NextInteger(1,#clear)]
end
-- Compare projected separation on both sides, with a small bias against zigzagging.
local function steer(origin,target,radius,previous,side,speed)
    local delta=flat(target,origin)
    if playerClearance<=0 or delta.Magnitude<=radius then return target end
    local forward=delta.Unit
    local right=Vector3.new(-forward.Z,0,forward.X)
    speed=math.max(1,speed)
    local horizon=math.min(4.0,delta.Magnitude/speed)
    local nearby={}
    for _,body in ipairs(otherBodies(origin)) do
        local rel=flat(body.Position,origin)
        local v=flat(body.AssemblyLinearVelocity,Vector3.zero)
        if rel.Magnitude<=playerClearance+(speed+v.Magnitude)*horizon then
            table.insert(nearby,{rel=rel,v=v,body=body})
        end
    end
    local function risk(dir)
        local cost,worst,blocker=0,0,nil
        for _,item in ipairs(nearby) do
            local closing=dir*speed-item.v
            local t=math.clamp(item.rel:Dot(closing)/math.max(.001,closing:Dot(closing)),0,horizon)
            local gap=(item.rel-closing*t).Magnitude
            local distance=item.rel.Magnitude
            if gap<playerClearance then
                -- Inside a buffer, favor immediate separation even if it requires retreat.
                local penalty=0
                if distance<playerClearance then
                    local after=(item.rel-closing*math.min(.65,horizon)).Magnitude
                    penalty=math.max(0,playerClearance-after)*3+math.max(0,distance-gap)*12
                else
                    penalty=12+(playerClearance-gap)*(1+1/(.25+t))
                end
                cost=cost+penalty
                if penalty>worst then worst,blocker=penalty,item.body end
            end
        end
        return cost,blocker
    end
    local best,blocker=risk(forward)
    if not blocker then return target end
    local heading,chosen=forward,nil
    for _,angle in ipairs({8,16,26,40,58,75,88,100,115,130,145,165,180}) do
        local a=math.rad(angle)
        for sign=-1,1,2 do
            local dir=forward*math.cos(a)+right*(sign*math.sin(a))
            local score=risk(dir)+angle*.006
            if blocker==previous and side and sign~=side then score=score+.6 end
            if score<best then best,heading,chosen=score,dir,sign end
        end
    end
    return origin+heading*math.max(8,speed*.3),blocker,chosen
end
-- Update heading after Roblox's normal controls. Never change WalkSpeed or teleport to a tree.
local function walk(point,radius,valid,seek,checkDrop,follow,avoidPlayers)
    local root,h=avatar()
    if not root then
        return false
    end
    local best,last,scan=math.huge,os.clock(),0
    local nextDrop,found=0,nil
    local done=false
    local aim,blocker,side,nextSteer=point,nil,nil,0
    local function drive()
        if not root.Parent or stopped then
            return
        end
        local delta=flat(point,root.Position)
        done=delta.Magnitude<=radius
        if done then
            h:Move(Vector3.zero,false)
            return
        end
        local heading=flat(aim,root.Position)
        h:Move(heading.Magnitude>.1 and heading.Unit or delta.Unit,false)
    end
    local rs=game:GetService("RunService")
    local tag="MainMutationWalk_"..player.UserId
    rs:BindToRenderStep(tag,Enum.RenderPriority.Input.Value+1,drive)
    moveConn={
        Disconnect=function()
            rs:UnbindFromRenderStep(tag)
        end
    }
    while valid() and avatar()==root do
        local now=os.clock()
        if follow then
            local latest=follow()
            if not latest then break end
            if flat(latest,point).Magnitude>.25 then
                nextSteer,done=0,false
                if avoidPlayers then best,last=math.huge,now end
            end
            point=latest
        end
        local d=flat(point,root.Position).Magnitude
        if checkDrop and now>=nextDrop then
            found=checkDrop()
            if found then
                break
            end
            nextDrop=now+dropScan
        end
        if seek and now>=scan then
            scan=now+.1
            local tree=seek()
            if tree then
                point,radius,seek=position(tree),4,nil
                best,last,done,nextSteer=math.huge,now,false,0
                d=flat(point,root.Position).Magnitude
                say("Target locked | "..tree.Name.." | "..math.floor(d).." studs")
            end
        end
        if d<=radius then
            done=true
            break
        end
        if not avoidPlayers or not carryingFruit() then
            aim=point
        elseif now>=nextSteer then
            aim,blocker,side=steer(root.Position,point,radius,blocker,side,h.WalkSpeed)
            nextSteer=now+.06
        end
        if d < best - 1 then
            best,last=d,now
        end
        if now-last>9 then
            break
        end
        task.wait(.03)
    end
    if moveConn then
        moveConn:Disconnect()
        moveConn=nil
    end
    if not stopped and h.Parent then
        h:Move(Vector3.zero,false)
    end
    local arrived=done and valid() and avatar()==root
    return arrived,found
end
local function drops()
    local f=workspace:FindFirstChild("GroundFruits")
    return f and f:GetChildren() or {}
end
local function canTake(d)
    local owner=d:GetAttribute("OwnerUserId") or d:GetAttribute("OwnerId")
    return not owner or tonumber(owner)==0 or tostring(owner)==tostring(player.UserId)
end
local function cleanText(value)
    local text=lower(value):gsub("<.->",""):gsub("&nbsp;"," "):gsub("%s+"," ")
    return text:match("^%s*(.-)%s*$")
end
local function labelMatch(d,r,external)
    local fruit,mutation=cleanText(r.fruit),cleanText(r.mutation)
    local hasFruit=cleanText(d.Name)==fruit or cleanText(d:GetAttribute("FruitName"))==fruit
    local hasMutation=matches(d,r)
    local function read(container)
        for _,obj in ipairs(container:GetDescendants()) do
            if obj:IsA("TextLabel") and obj.Visible then
                local text=cleanText(obj.Text)
                if text==mutation.." "..fruit then return true end
                if text==fruit then hasFruit=true end
                if kind(text)==kind(mutation) then hasMutation=true end
                if hasFruit and hasMutation then return true end
            end
        end
    end
    if read(d) then return true end
    for _,bill in ipairs(external or {}) do
        local part=bill.Adornee
        if part and (part==d or part:IsDescendantOf(d)) and read(bill) then return true end
    end
    return false
end
local function arrivalMatch(d,r,external)
    local name=lower(d.Name)
    local fruit=lower(r.fruit)
    local attr=d:GetAttribute("Fruit") or d:GetAttribute("FruitName")
    if attr and lower(attr)~=fruit then return false end
    if matches(d,r) then
        return attr~=nil or name==fruit or name:sub(-#fruit-1)==" "..fruit or labelMatch(d,r,external)
    end
    -- Some drops stream the full display name before their attributes.
    local key=giant(r.mutation) and "Giant" or "Mutation"
    local attrValue=d:GetAttribute(key)
    if attrValue~=nil and attrValue~="" and lower(attrValue)~="normal" then return false end
    return name==lower(r.mutation).." "..fruit or labelMatch(d,r,external)
end
local function arrivalDrop(r,anchor,external)
    local root=avatar()
    if not root then return end
    local center=zones[r.zone]
    local best,distance=nil,math.huge
    for _,d in ipairs(drops()) do
        if canTake(d) then
            local p=position(d)
            if p then
                local zone=d:GetAttribute("ZoneId") or d:GetAttribute("Zone")
                local num=zone and tonumber(tostring(zone):match("%d+"))
                local near=flat(p,center).Magnitude<=45
                if near and not num then
                    -- Bound the zone by the midpoint to its neighbors along the forest.
                    local left,right=zones[r.zone-1],zones[r.zone+1]
                    near=(not left or p.X>(left.X+center.X)/2) and (not right or p.X<=(right.X+center.X)/2)
                end
                local dist=flat(root.Position,p).Magnitude
                if (not num or num==r.zone) and (near or num==r.zone or (anchor and flat(p,anchor).Magnitude<=24))
                    and dist<distance and arrivalMatch(d,r,external) then
                    best,distance=d,dist
                end
            end
        end
    end
    return best
end
local cachedLabels,nextLabels={},0
local function scanGround(r,base)
    local direct=arrivalDrop(r,base)
    if direct then return direct end
    if os.clock()>=nextLabels then
        nextLabels=os.clock()+.3
        cachedLabels={}
        for _,obj in ipairs(pg:GetDescendants()) do
            if obj:IsA("BillboardGui") and obj.Enabled and obj.Adornee then
                table.insert(cachedLabels,obj)
            end
        end
    end
    if #cachedLabels>0 then return arrivalDrop(r,base,cachedLabels) end
end
local function findDrop(r,base,before)
    if before and (giant(r.mutation) or 0)>=giantMin then
        local closest,best=nil,math.huge
        for _,d in ipairs(drops()) do
            if not before[d] and canTake(d) and arrivalMatch(d,r) then
                local zone=tonumber(tostring(d:GetAttribute("ZoneId") or d:GetAttribute("Zone")):match("%d+"))
                local from=d:GetAttribute("DropFrom")
                local p=position(d)
                if p and (not zone or zone==r.zone) then
                    local dist=flat(p,base).Magnitude
                    local origin=typeof(from)=="Vector3" and flat(from,base).Magnitude
                    if (origin and origin<=24) or dist<=giantSearchRadius then
                        local score=origin or dist
                        if score<best then closest,best=d,score end
                    end
                end
            end
        end
        if closest then return closest end
        return scanGround(r,base)
    end
    -- Already streamed fruit can acquire its name and mutation after the swing.
    local exact=scanGround(r,base)
    if exact or not before then return exact end
    for _,d in ipairs(drops()) do
        local name=lower(d.Name)
        local p=position(d)
        if not before[d] and p and flat(p,base).Magnitude<=20 and canTake(d)
            and (name:find(lower(r.fruit),1,true) or lower(d:GetAttribute("Fruit") or d:GetAttribute("FruitName"))==lower(r.fruit))
            and (matches(d,r) or (giant(r.mutation) and d:GetAttribute("Giant")==nil)
                or (not giant(r.mutation) and d:GetAttribute("Mutation")==nil)) then return d end
    end
end
-- One message per attempt that received a pickup notice. Update it on secure.
local function publish(state)
    if state.sending or pickupWebhook=="" or stopped then return end
    state.sending=true
    task.spawn(function()
        while not stopped and state.sent~=state.status do
            local status=state.status
            local r=state.report
            local message=string.format("**%s** | %s %s\nZone %d | @%s | <t:%d:T>\nServer ID: `%s`",
                status,r.mutation,r.fruit,r.zone,player.Name,state.at,r.serverId)
            local target=state.id and ("/messages/"..state.id) or "?wait=true"
            local ok,res=pcall(function()
                return send({Url=pickupWebhook..target,Method=state.id and "PATCH" or "POST",
                    Headers={["Content-Type"]="application/json"},
                    Body=http:JSONEncode({content=message,allowed_mentions={parse={}}})})
            end)
            local code=ok and type(res)=="table" and tonumber(res.StatusCode)
            if not code or code<200 or code>=300 then
                warn("[Farm] Discord delivery failed",code or "network")
                if state.id and (not code or code==404 or code==405) then
                    -- Some clients only support POST. Send a separate final update.
                    state.id=nil
                elseif status==state.status then break end
            else
                state.sent=status
                if not state.id then
                    local decoded,id=pcall(function() return http:JSONDecode(res.Body).id end)
                    if decoded and type(id)=="string" and id:match("^%d+$") then state.id=id end
                end
            end
        end
        state.sending=false
    end)
end
local visits
local visitFile="MainMutationVisits_"..player.UserId.."_"..game.PlaceId..".json"
local function recordResult(r,status,reason)
    if stopped or r.serverId~=game.JobId or not visits or visits.cycle~=r.cycleStart then return end
    local old=visits.ids[r.serverId]
    if type(old)=="table" and old.status=="SECURED" then return end
    local row={zone=r.zone,fruit=r.fruit,mutation=r.mutation,status=status,at=os.time()}
    row.reason=reason
    visits.ids[r.serverId]=row
    badge.Text=status.."  |  Z"..r.zone.."  |  "..r.mutation.." "..r.fruit.."\n"..r.serverId
    if reason then badge.Text=badge.Text.."\n"..reason end
    badge.TextColor3=status=="SECURED" and Color3.fromRGB(93,255,166)
        or status=="CARRYING" and Color3.fromRGB(255,214,88)
        or status=="VISITED" and Color3.fromRGB(148,201,255) or Color3.fromRGB(255,154,127)
    badge.Visible=true
    print("[Farm]",status,r.fruit,"Z"..r.zone,r.serverId)
    if type(writefile)=="function" then
        local ok=pcall(function() writefile(visitFile,http:JSONEncode(visits)) end)
        if not ok then warn("[Farm] Could not save local visit file") end
    end
end
-- Private write-only credential. Do not publish this file.
local harvestKey=env.OrbitHarvestKey or ""
local journalPath="OrbitHarvests_"..player.UserId..".json"
local journal=env.OrbitHarvestJournal or {}
env.OrbitHarvestJournal=journal
local function remember(row)
    if type(row)=="table" and type(row.id)=="string" and row.status=="SECURED"
        and type(row.at)=="number" and row.at>os.time()-604800 then
        journal[row.id]=row
    end
end
if type(readfile)=="function" then
    local ok,rows=pcall(function() return http:JSONDecode(readfile(journalPath)) end)
    if ok and type(rows)=="table" then
        for _,row in pairs(rows) do remember(row) end
    end
end
local function saveHarvests()
    local rows={}
    for id,row in pairs(journal) do
        if row.at<=os.time()-604800 then journal[id]=nil else table.insert(rows,row) end
    end
    if type(writefile)~="function" or not pcall(function()
        writefile(journalPath,http:JSONEncode(rows))
    end) then warn("[Orbit] Journal unavailable | unsent harvests may be lost on hop") end
end
local epoch,sending,nextTry=nil,false,0
local function syncHarvests(newEpoch)
    if newEpoch then epoch=newEpoch end
    if harvestKey=="" or sending or stopped or os.clock()<nextTry or not epoch then return end
    local batch={}
    for _,row in pairs(journal) do
        if row.ack~=epoch then
            table.insert(batch,{id=row.id,at=row.at,mutation=row.mutation,fruit=row.fruit,status="SECURED"})
            if #batch==20 then break end
        end
    end
    if #batch==0 then return end
    sending=true
    task.spawn(function()
        local ok,result=pcall(function()
            local res=send({Url=url.."/harvests",Method="POST",Headers={
                ["Content-Type"]="application/json",Authorization="Bearer "..harvestKey
            },Body=http:JSONEncode({events=batch})})
            if tonumber(res.StatusCode)~=200 then return nil end
            return http:JSONDecode(res.Body)
        end)
        if not stopped and ok and type(result)=="table" and type(result.epoch)=="string" then
            epoch=result.epoch
            for _,row in ipairs(batch) do
                if journal[row.id] then journal[row.id].ack=epoch end
            end
            saveHarvests()
            print("[Orbit] Harvests synced | added",result.added)
        elseif not stopped then
            warn("[Orbit] Sync pending | retry in 10s")
            nextTry=os.clock()+10
        end
        sending=false
        if not stopped and #batch==20 then task.defer(syncHarvests) end
    end)
end
local function recordHarvest(state)
    if not state.secured or journal[state.harvestId] then return end
    remember({id=state.harvestId,status="SECURED",at=state.at,mutation=state.report.mutation,fruit=state.report.fruit})
    saveHarvests()
    syncHarvests()
end
local function notice(raw,level)
    local state=pickup
    if state and state.secureDeadline and os.clock()>state.secureDeadline then return end
    if stopped or not state or state.secured or state.report.serverId~=game.JobId or type(raw)~="string" then return end
    local msg=raw:gsub("<.->",""):gsub("%s+"," "):match("^%s*(.-)%s*$"):lower()
    if level=="info" and msg=="run out of the trees to keep it!" then
        if state.carrying then return end
        state.carrying=true
        state.status="Picked up · carrying"
    elseif level=="success" then
        local fruit=msg:match("^(.+) secured!$")
        local expected=lower(state.report.fruit)
        if fruit~=expected and fruit~=lower(state.report.mutation).." "..expected then return end
        state.secured=true
        state.status="Secured"
    else
        return
    end
    state.at=os.time()
    if state.secured then
        local ok=pcall(recordHarvest,state)
        if not ok then warn("[Orbit] Could not record harvest") end
    end
    recordResult(state.report,state.secured and "SECURED" or "CARRYING")
    say(state.status.." | "..state.report.fruit.." | Z"..state.report.zone)
    publish(state)
end
local function watchNotices()
    if noticeLink and noticeLink.Connected then return true end
    local obj=game:GetService("ReplicatedStorage")
    for _,name in ipairs({"EggGame","Remotes","Notify"}) do
        obj=obj:WaitForChild(name,5)
        if not obj or stopped then return false end
    end
    noticeLink=obj.OnClientEvent:Connect(notice)
    return true
end
local function pickupPrompt(d)
    local buy=d:FindFirstChild("BuyPrompt",true)
    if buy and buy:IsA("ProximityPrompt") and buy.Enabled then return buy end
    local first=d:FindFirstChildWhichIsA("ProximityPrompt",true)
    if not first or first.Enabled then return first end
    for _,obj in ipairs(d:GetDescendants()) do
        if obj:IsA("ProximityPrompt") and obj.Enabled then return obj end
    end
    return first
end
local function pickupPosition(d,prompt)
    local source=prompt and prompt.Parent
    if source and source:IsA("Attachment") then return source.WorldPosition end
    if source and source:IsA("BasePart") then return source.Position end
    return position(d)
end
-- Giant fruit attachments can sit far above the character. Walk in XZ,
-- but keep the prompt's own full 3D activation limit.
local function pickupInRange(origin,target,maxDistance,isGiant)
    if isGiant and (origin-target).Magnitude<=maxDistance*.9 then return true end
    return flat(origin,target).Magnitude<=pickupDistance
        and (origin-target).Magnitude<=maxDistance
end
local function collect(d,valid,r)
    local attempt=0
    local isGiant=(giant(r.mutation) or 0)>=giantMin
    local function follow()
        return pickupPosition(d,pickupPrompt(d))
    end
    local track=follow
    local uid=tostring(d:GetAttribute("FruitUid") or "")
    if #uid>100 or not uid:match("^[%w_%-]+$") then uid=http:GenerateGUID(false) end
    local state={report=r,harvestId=uid}
    local retryUntil
    local function available()
        if state.carrying or state.secured then return false end
        if retryUntil and os.clock()>=retryUntil then return false end
        return valid() and d:IsDescendantOf(workspace) and canTake(d)
    end
    local deadline=os.clock()+pickupWindow
    while available() and os.clock()<deadline do
        local prompt=pickupPrompt(d)
        local p=pickupPosition(d,prompt)
        if p and (not prompt or not prompt.Enabled) then
            local root=avatar()
            if root and flat(root.Position,p).Magnitude>4 then
                local reached=walk(p,4,function()
                    local loaded=pickupPrompt(d)
                    return available() and not (loaded and loaded.Enabled)
                end,nil,nil,track)
                local loaded=pickupPrompt(d)
                if not reached and not (loaded and loaded.Enabled) then break end
            end
        elseif p and prompt and prompt.Enabled then
            local root=avatar()
            if root and not pickupInRange(root.Position,p,prompt.MaxActivationDistance,isGiant) then
                local height=math.abs(root.Position.Y-p.Y)
                local max=prompt.MaxActivationDistance
                local range=math.min(1,pickupDistance*.5,math.sqrt(math.max(0,max*max-height*height))*.5)
                local function approach()
                    local current=avatar()
                    local pos=pickupPosition(d,prompt)
                    return available() and current and pos and prompt.Parent and prompt.Enabled
                        and not pickupInRange(current.Position,pos,prompt.MaxActivationDistance,isGiant)
                end
                walk(p,range,approach,nil,nil,track)
                root=avatar()
                p=pickupPosition(d,prompt)
                if not root or not p then break end
            end
            if available() and root and prompt.Parent and prompt.Enabled and pickupInRange(root.Position,p,prompt.MaxActivationDistance,isGiant) then
                stopWalking()
                retryUntil=retryUntil or os.clock()+pickupWindow
                deadline=retryUntil
                attempt=attempt+1
                say(string.format("Collect %s | %.1f/%.1f studs | try %d",d.Name,(root.Position-p).Magnitude,prompt.MaxActivationDistance,attempt))
                local triggered=false
                local link=prompt.Triggered:Connect(function(who)
                    if who==player then triggered=true end
                end)
                local original=prompt.HoldDuration
                local ok=pcall(function()
                    pickup=state
                    prompt.HoldDuration=0
                    held=prompt
                    prompt:InputHoldBegin()
                    prompt:InputHoldEnd()
                    held=nil
                end)
                if held then pcall(function() prompt:InputHoldEnd() end) held=nil end
                pcall(function()
                    if prompt.HoldDuration==0 then prompt.HoldDuration=original end
                end)
                local untilTime=os.clock()+.35
                while ready() and not state.carrying and not state.secured and os.clock()<untilTime
                    and (not triggered or d:IsDescendantOf(workspace)) do task.wait() end
                link:Disconnect()
                if state.carrying or state.secured then return true end
                if not ok then say("Prompt input failed | retrying") end
            end
        end
        if available() then task.wait(pickupRetry) end
    end
    if attempt>0 and not state.carrying and not state.secured then
        local grace=os.clock()+1.5
        while ready() and not state.carrying and not state.secured and os.clock()<grace do task.wait() end
    end
    if state.carrying or state.secured then return true end
    if pickup==state then pickup=nil end
    return false
end
-- A failed pickup must retry the drop, never restart the zone walk.
local function takeDrop(d,valid,r)
    say("Fruit found | collecting "..d.Name)
    stopWalking()
    local previous,zoom,zoomLink
    if (giant(r.mutation) or 0)>=giantMin then
        previous=player.CameraMinZoomDistance
        -- Start at the current view only once the first pickup input has fired.
        local limit
        zoomLink=game:GetService("RunService").RenderStepped:Connect(function(dt)
            local state=pickup
            if stopped or not state or state.report~=r or state.carrying or state.secured then return end
            if player.CameraMinZoomDistance~=(zoom or previous) then return end
            if not limit then
                local camera=workspace.CurrentCamera
                if not camera then return end
                zoom=math.max(previous,(camera.CFrame.Position-camera.Focus.Position).Magnitude)
                limit=math.min(16,zoom+6,player.CameraMaxZoomDistance)
            end
            if zoom>=limit then return end
            player.CameraMinZoomDistance=math.min(limit,zoom+2*math.min(dt,.1))
            zoom=player.CameraMinZoomDistance
        end)
    end
    local ok,got=pcall(collect,d,valid,r)
    if zoomLink then zoomLink:Disconnect() end
    if zoom and zoom>previous and player.CameraMinZoomDistance==zoom then
        player.CameraMinZoomDistance=previous
    end
    if not ok then error(got) end
    if got then return true end
    return false,"Pickup unconfirmed | check bag",true,true
end
-- Final check for late replication and separate BillboardGui labels before leaving.
local function rescueDrop(r)
    local function valid()
        return ready() and game.JobId==r.serverId and os.time()<r.expiresAt
    end
    if not valid() or not noticeLink or not noticeLink.Connected then return false end
    say("Final ground check | Z"..r.zone.." "..r.fruit)
    local deadline=os.clock()+.5
    nextLabels=0
    repeat
        local d=scanGround(r,avatar().Position)
        if d then
            if not cleanup then cleanup=startNoclip() end
            return takeDrop(d,valid,r)
        end
        task.wait(.08)
    until not valid() or os.clock()>=deadline
    return false
end
local function farm(r,recheck)
    local function valid() return ready() and game.JobId==r.serverId and os.time()<r.expiresAt end
    if not watchNotices() then return false,"Notify unavailable" end
    if not valid() then return false,"Expired or interrupted" end
    local tree,loaded
    local function checkDrop()
        return scanGround(r,tree and tree.Parent and position(tree) or nil)
    end
    local nearby=checkDrop()
    local root=avatar()
    local nearPos=nearby and position(nearby)
    if root and nearPos and flat(root.Position,nearPos).Magnitude<=45 then
        cleanup=startNoclip()
        return takeDrop(nearby,valid,r)
    end
    local travel=game:GetService("ReplicatedStorage")
    for _,name in ipairs({"EggGame","Remotes","Travel"}) do
        travel=travel:WaitForChild(name,10)
        if not travel or not valid() then return false,"Travel unavailable or expired" end
    end
    say("Trees | Z"..r.zone.." | "..r.mutation.." "..r.fruit)
    if not recheck then
        travel:FireServer("Trees")
        task.wait(.1)
    end
    if not valid() then return false,"Travel interrupted" end
    cleanup=startNoclip()
    local function seek()
        tree,loaded=findTree(r)
        return tree
    end
    say("Walking to Z"..r.zone.." | "..r.mutation.." "..r.fruit)
    local reached,found=walk(zones[r.zone],12,valid,seek,checkDrop)
    if found then return takeDrop(found,valid,r) end
    if not reached then return false,"Zone walk interrupted" end
    local limit,loadedSince=os.clock()+treeScanSeconds,nil
    while valid() and os.clock()<limit do
        local drop=checkDrop()
        if drop then return takeDrop(drop,valid,r) end
        if tree and tree.Parent and treeMatches(tree,r) and position(tree) then break end
        if seek() then break end
        loadedSince=loaded and (loadedSince or os.clock()) or nil
        task.wait(dropScan)
    end
    if not valid() then return false,"Expired or interrupted" end
    if not tree or not tree.Parent then
        if loadedSince and os.clock()-loadedSince>=3 then
            return false,"No matching tree after scan | possibly taken",true
        end
        return false,"Zone still loading"
    end
    local base=position(tree)
    if not base then return false,"Tree out of reach" end
    reached,found=walk(base,4.5,valid,nil,checkDrop)
    if found then return takeDrop(found,valid,r) end
    if not reached then return false,"Tree out of reach" end
    say("In range | checking axe and tree")
    local before={}
    for _,obj in ipairs(drops()) do before[obj]=true end
    local existing=findDrop(r,base)
    if existing then return takeDrop(existing,valid,r) end
    local nextSwing,hits,ended,axeWait=0,0,nil,nil
    local stopAt=os.clock()+60
    local function waitForDrop(reason)
        stopWalking()
        local deadline=os.clock()+dropWaitSeconds
        nextLabels=0
        say(reason.." | checking ground for "..r.fruit)
        repeat
            if not valid() then break end
            local drop=findDrop(r,base,before)
            if drop then return takeDrop(drop,valid,r) end
            task.wait(dropScan)
        until os.clock()>=deadline
        if not valid() then return false,"Search interrupted or forest reset",true end
        if (giant(r.mutation) or 0)>=giantMin then
            local nearest,why=math.huge,nil
            for _,d in ipairs(drops()) do
                local p=position(d)
                if p and arrivalMatch(d,r) then
                    local dist=flat(p,base).Magnitude
                    if dist<nearest then
                        nearest=dist
                        local zone=tonumber(tostring(d:GetAttribute("ZoneId") or d:GetAttribute("Zone")):match("%d+"))
                        why=not canTake(d) and "other owner" or (zone and zone~=r.zone) and "other zone"
                            or before[d] and "preexisting" or dist>giantSearchRadius and "outside search" or "late drop"
                    end
                end
            end
            if why then
                local late=findDrop(r,base,before)
                if late then return takeDrop(late,valid,r) end
                return false,string.format("%.1f studs from tree | %s",nearest,why),true
            end
            return false,"No matching Giant loaded at timeout",true
        end
        return false,"No matching drop before timeout/reset",true
    end
    while valid() and os.clock()<stopAt do
        local d
        if hits>0 then d=findDrop(r,base,before) else d=findDrop(r,base) end
        if d then return takeDrop(d,valid,r) end
        local livePos=tree.Parent and treeMatches(tree,r) and position(tree)
        if hits>0 and (not livePos or flat(livePos,base).Magnitude>2) then
            -- Leave a short grace period for transient attribute changes. No retargeting.
            ended=ended or os.clock()
            if not tree.Parent or os.clock()-ended>=.15 then
                return waitForDrop("Tree gone")
            end
        elseif not livePos then
            ended=ended or os.clock()
            local replacement=findTree(r)
            if replacement then
                tree=replacement
                ended=nil
            elseif os.clock()-ended>treeScanSeconds then
                return false,"Tree gone | "..hits.." swings | no matching drop",true
            end
        else
            ended=nil
            if hits==0 then base=livePos end
            local root,h,c=avatar()
            if not root then return false,"Character unavailable" end
            local bag=player:FindFirstChildOfClass("Backpack")
            local axe=c:FindFirstChild("Axe") or (bag and bag:FindFirstChild("Axe"))
            if flat(root.Position,base).Magnitude>5 then
                say("Drifted out of range | approaching again")
                local function approach()
                    return valid() and (hits==0 or (tree.Parent and treeMatches(tree,r) and not findDrop(r,base,before)))
                end
                if not walk(base,4,approach) then
                    if hits>0 then return waitForDrop("Approach interrupted") end
                    return false,"Tree approach blocked"
                end
            elseif not axe or axe.Parent~=c or not axe.Enabled then
                if not axeWait then say("Waiting for equipped axe") end
                axeWait=axeWait or os.clock()
                if os.clock()-axeWait>6 then
                    if hits>0 then return waitForDrop("Axe unavailable") end
                    return false,"Axe unavailable after 6s"
                end
                if axe and axe.Parent~=c and os.clock()>=nextSwing then
                    h:EquipTool(axe)
                    nextSwing=os.clock()+.08
                end
            elseif os.clock()>=nextSwing then
                axeWait=nil
                local facing=flat(base,root.Position)
                if facing.Magnitude>.1 then root.CFrame=CFrame.lookAt(root.Position,root.Position+facing) end
                axe:Activate()
                hits=hits+1
                say("Z"..r.zone.." | "..r.mutation.." "..tree.Name.." | swing requested "..hits)
                nextSwing=os.clock()+swingInterval
            end
        end
        task.wait(dropScan)
    end
    if hits>0 then return waitForDrop("Chop ended") end
    return false,"No matching drop before timeout/reset"
end
-- The tracker keeps a report until the forest resets. On arrival, prefer this server.
local pending,failed
tpConn=tp.TeleportInitFailed:Connect(function(who,_,_,place)
    if who==player and place==game.PlaceId and pending then failed=true end
end)
local function hop(r)
    say("Joining Z"..r.zone.." | "..r.mutation.." "..r.fruit)
    pending,failed=true,false
    local ok=pcall(function() tp:TeleportToPlaceInstance(game.PlaceId,r.serverId,player) end)
    local limit=os.clock()+25
    while not stopped and ok and not failed and os.clock()<limit do task.wait(.25) end
    pending=false
    if not stopped then say("Hop failed or timed out | retrying sync") end
end
local function goHome(cycle)
    local function here() return ready() and cycle.serverId==game.JobId end
    while not stopped and game.JobId==cycle.serverId do
        if here() then
            if not cleanup then cleanup=startNoclip() end
            local index,blockedAll=chooseHome()
            if blockedAll and pickup and pickup.secured then
                halt()
                say("Secured | all return points occupied")
                return true
            end
            local nextCheck=os.clock()+.2
            local function destination()
                if carryingFruit() and os.clock()>=nextCheck then
                    local nextIndex,occupied=chooseHome(index)
                    if occupied and pickup and pickup.secured then return nil end
                    if nextIndex~=index then
                        index=nextIndex
                        say("Return point occupied | switching to "..index)
                    end
                    nextCheck=os.clock()+.2
                end
                return homes[index]
            end
            say("Returning to point "..index.." of "..#homes)
            local arrived=walk(homes[index],1.5,here,nil,nil,destination,true)
            if not arrived and pickup and pickup.secured then
                halt()
                say("Secured | return route blocked")
                return true
            end
            if arrived then
                halt()
                say("Reached return point "..index.." | Z"..cycle.zone)
                return true
            end
        end
        halt()
        say("Return blocked | retrying")
        task.wait(.4)
    end
    return false
end
-- A visit means the main reached a reported server. Pickup confirmation is separate.
local blocked={}
local function loadVisits(cycle)
    if visits and visits.cycle==cycle then return end
    blocked={}
    visits=env.MainMutationVisits
    if type(visits)~="table" or visits.cycle~=cycle or type(visits.ids)~="table" then
        visits={cycle=cycle,ids={}}
        if type(readfile)=="function" then
            local ok,saved=pcall(function() return http:JSONDecode(readfile(visitFile)) end)
            if ok and type(saved)=="table" and saved.cycle==cycle and type(saved.ids)=="table" then
                visits.ids=saved.ids
            end
        end
        env.MainMutationVisits=visits
    end
end
local function markVisited(r)
    if stopped or r.serverId~=game.JobId or os.time()>=r.expiresAt then return false end
    local id=r.serverId
    recordResult(r,"VISITED")
    say("Visited Z"..r.zone.." | no return until forest reset")
    task.spawn(function()
        for attempt=1,3 do
            if stopped or os.time()>=r.expiresAt then return end
            local result=api("/visited",{cycleStart=r.cycleStart,serverId=id})
            if result and (tonumber(result.count) or 0)>0 then
                print("[Farm] Tracker confirmed visit",id)
                return
            end
            if attempt<3 then task.wait(1) end
        end
        warn("[Farm] Visit saved locally only",id)
    end)
    return true
end
local function choose(data)
    if type(data)~="table" or type(data.mutations)~="table" or type(data.expiresAt)~="number"
        or data.expiresAt<=os.time() or data.expiresAt>os.time()+305
        or data.cycleStart~=data.expiresAt-300 then return nil,"Waiting for current forest data" end
    loadVisits(data.cycleStart)
    local nextServer,visited,filtered,cooling,late=nil,0,0,0,0
    local bestRank=math.huge
    for _,r in ipairs(data.mutations) do
        if type(r)=="table" and (r.visited or visits.ids[r.serverId]) then
            visited=visited+1
        elseif not eligible(r,data.expiresAt) then
            filtered=filtered+1
        elseif (blocked[r.serverId] or 0)>os.clock() then
            cooling=cooling+1
        elseif r.serverId~=game.JobId and data.expiresAt-os.time()<=15 then
            late=late+1
        else
            local rank=priority(r.mutation)
            local better=rank<bestRank
            if nextServer then
                if prioritizeLowerZones and rank==bestRank and r.zone~=nextServer.zone then
                    better=r.zone<nextServer.zone
                elseif rank==bestRank then
                    better=r.serverId==game.JobId and nextServer.serverId~=game.JobId
                end
            end
            -- Keep eligible local reports ahead of remote ones, preserving priority within each group.
            if nextServer and (r.serverId==game.JobId)~=(nextServer.serverId==game.JobId) then
                better=r.serverId==game.JobId
            end
            if better then
                nextServer,bestRank=r,rank
            end
        end
    end
    if nextServer then return nextServer end
    local summary="Reports: "..#data.mutations.." | "..visited.." visited"
    if filtered>0 then summary=summary.." | "..filtered.." filtered" end
    if cooling>0 then summary=summary.." | "..cooling.." retrying" end
    if late>0 then summary=summary.." | too late to hop" end
    return nil,summary
end
local function showIdle(summary,expiry)
    local left=math.max(0,expiry-os.time())
    say(summary)
    box.Text=summary..string.format("\nScanning | Forest reset in %d:%02d",math.floor(left/60),left%60)
end
local function finishAtWaypoint(state)
    if not state then return end
    state.secureDeadline=os.clock()+secureWaitSeconds
    if not state.secured then
        say("Waiting for "..state.report.fruit.." secured! | up to "..secureWaitSeconds.."s")
    end
    while not stopped and not state.secured and os.clock()<state.secureDeadline do task.wait() end
    if stopped then return end
    pickup=nil
    if not state.secured then
        say("No secured notice after "..secureWaitSeconds.."s | moving on")
        recordResult(state.report,"UNCONFIRMED","No secured notice after "..secureWaitSeconds.."s")
        if state.carrying then
            state.status="Picked up · securing unconfirmed"
            publish(state)
        end
    end
end
local function loop()
    local returning,confirmed
    while not stopped do
        if not ready() then
            say("Waiting for ClientLoaded and character")
            task.wait(.2)
        elseif returning then
            if goHome(returning) then
                returning=nil
                local state=pickup
                finishAtWaypoint(state)
                confirmed=state and state.secured and state or nil
            end
        else
            local data,err=api("/mutations")
            showTests(data)
            if data and type(data.harvestEpoch)=="string" then syncHarvests(data.harvestEpoch) end
            if stopped then return end
            local r,summary=choose(data)
            if confirmed and r and confirmed.sending then
                local untilSent=os.clock()+1
                while not stopped and confirmed.sending and os.clock()<untilSent do task.wait(.05) end
                if stopped then return end
                r,summary=choose(data)
            end
            confirmed=nil
            if not r or not ready() then
                if err or not data or type(data.expiresAt)~="number" then
                    say(err or "Waiting for tracker")
                elseif not r then
                    showIdle(summary,data.expiresAt)
                end
                task.wait(err and 3 or .5)
            elseif r.serverId~=game.JobId then
                hop(r)
                blocked[r.serverId]=os.clock()+25
                task.wait(.25)
            elseif markVisited(r) then
                local ok,got,why,gone,tried=pcall(farm,r)
                if ok and not got and not gone and ready() and game.JobId==r.serverId and os.time()<r.expiresAt then
                    halt()
                    say(why.." | retrying here before switching")
                    task.wait(.15)
                    if ready() and game.JobId==r.serverId and os.time()<r.expiresAt then
                        ok,got,why,gone,tried=pcall(farm,r,true)
                    end
                end
                if stopped then return end
                if ok and not got and not tried then
                    local checked,rescued,reason=pcall(rescueDrop,r)
                    if checked and rescued then
                        got=true
                    elseif checked and reason then
                        why=reason
                    elseif not checked then
                        warn("[Farm] Ground check failed",rescued)
                    end
                end
                if stopped then return end
                if ok and got then
                    returning=r
                    say(pickup and pickup.carrying and "Carrying fruit | returning" or "Returning | checking secure notice")
                elseif ok and gone then
                    halt()
                    recordResult(r,"UNCONFIRMED",why)
                    say(why.." | server visited until reset")
                    task.wait(.25)
                else
                    halt()
                    pickup=nil
                    recordResult(r,"UNCONFIRMED",ok and why or "Farm error | see console")
                    say(tostring(ok and why or got).." | moving to next server")
                    task.wait(.15)
                end
            end
        end
    end
end
task.spawn(function()
    local ok,err=pcall(loop)
    if not ok and not stopped then
        halt()
        say("Stopped | "..tostring(err))
    end
end)
-- END FARM ORBIT ROUTES

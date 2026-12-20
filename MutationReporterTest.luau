-- Standalone alt reporter. Sample announcements always stay local.
local cfg = {
    AllMutations = true, -- false uses the list below
    Mutations = {Glitch=true, Glitched=true, Divine=true, Nebula=true},
}
local player = game:GetService("Players").LocalPlayer
local http = game:GetService("HttpService")
local storage = game:GetService("ReplicatedStorage")
local pg = player:WaitForChild("PlayerGui")
local env = type(getgenv)=="function" and getgenv() or _G
if env.MutationReporterTestStop then env.MutationReporterTestStop() end

-- Reusable report builder. Preserve unknown subjects instead of guessing fruit names.
local known = {"Dark Matter","Candy Cane","Glitched","Glitch","Divine","Nebula","Astral",
    "Void","Frozen","Volcanic","Rainbow","Diamond","Toxic","Gold","Chocolate","Electric",
    "Bloom","Wet","Shiny"}
local function parseSpawn(raw, category, now)
    if category=="Pet" or type(raw)~="string" then return end
    local text = raw:gsub("<.->",""):gsub("&amp;","&"):gsub("&nbsp;"," "):gsub("%s+"," ")
    text = text:match("^%s*(.-)%s*$"):gsub("^%[[^%]]+%]%s*:?%s*","")
    local lower = text:lower()
    if lower:find("hatched",1,true) then return end
    local a,b,zone,tail = lower:match("^an? ()(.-) appeared in zone (%d+)()")
    if not zone or b=="" or tonumber(zone)<1 then return end
    local subject = text:sub(a,a+#b-1)
    local mutation,fruit
    for _,name in ipairs(known) do
        if b:sub(1,#name+1)==name:lower().." " then
            mutation,fruit=name,subject:sub(#name+2)
            break
        end
    end
    if not cfg.AllMutations and not (mutation and cfg.Mutations[mutation]) then return end
    local cycle=math.floor(now/300)*300
    return {
        username=player.Name,serverId=game.JobId,placeId=game.PlaceId,
        subject=subject,mutation=mutation or "Unknown",fruit=fruit,
        zone=tonumber(zone),zoneName=text:sub(tail):match("^%s*%((.-)%)"),
        timestamp=now,cycleStart=cycle,expiresAt=cycle+300,message=text,
    },table.concat({game.JobId,tostring(cycle),b,zone},"|")
end

local gui=Instance.new("ScreenGui")
gui.Name="MutationReporterTest"
gui.ResetOnSpawn=false
gui.DisplayOrder=2147483647
gui.Parent=pg
local panel=Instance.new("Frame")
panel.BackgroundColor3=Color3.fromRGB(12,22,37)
panel.BorderSizePixel=0
panel.Position=UDim2.fromOffset(4,4)
panel.Parent=gui
Instance.new("UICorner",panel)
local function layout()
    local size=gui.AbsoluteSize
    panel.Size=UDim2.fromOffset(math.clamp(size.X-8,1,340),math.clamp(size.Y-8,1,162))
end
local function item(button,text,x,y,w,h)
    local t=Instance.new(button and "TextButton" or "TextLabel")
    t.Size=UDim2.fromScale(w,h)
    t.Position=UDim2.fromScale(x,y)
    t.Text=text
    t.TextScaled=true
    t.TextWrapped=true
    t.Font=Enum.Font.GothamBold
    t.BackgroundTransparency=button and 0 or 1
    t.BackgroundColor3=Color3.fromRGB(36,62,82)
    t.TextColor3=Color3.fromRGB(224,241,255)
    t.Parent=panel
    if button then Instance.new("UICorner",t) end
    return t
end
local title=item(false,"ALT  /  Starting",.03,.04,.8,.14)
title.TextColor3=Color3.fromRGB(83,232,195)
local close=item(true,"X",.85,.03,.12,.16)
local status=item(false,"Listening...",.03,.22,.94,.14)
local detail=item(false,"Waiting for a fruit announcement",.03,.39,.94,.32)
local demo=item(true,"Test sample",.03,.76,.43,.19)
local copy=item(true,"Copy JSON",.49,.76,.48,.19)
local connections,watched,seen,rows={},{},{},{}
local stopped=false
local function listen(signal,fn)
    table.insert(connections,signal:Connect(fn))
end
local function stop()
    if stopped then return end
    stopped=true
    for _,c in ipairs(connections) do c:Disconnect() end
    env.MutationReporterTestStop=nil
    gui:Destroy()
end
env.MutationReporterTestStop=stop
listen(close.Activated,stop)
listen(gui:GetPropertyChangedSignal("AbsoluteSize"),layout)
layout()

-- Only live announcements are uploaded. Store REPORT_TOKEN in the executor workspace.
local tokenOK,token=pcall(function() return readfile("MutationReportToken.txt"):match("^%s*(%S+)%s*$") end)
local send=request or http_request or (syn and syn.request)
local function banner(msg,err)
    if stopped then return end
    title.Text=msg
    title.TextColor3=err and Color3.fromRGB(255,151,118) or Color3.fromRGB(83,232,195)
end
local ready=tokenOK and token and #token>=24 and type(send)=="function"
if ready then banner("ALT  /  Listening")
elseif type(send)~="function" then banner("LOCAL  /  HTTP unavailable",true)
else banner("LOCAL  /  Missing report token",true) end
local function upload(r)
    if not ready or r.test or r.source=="Sample" then return end
    if not r.fruit then banner("LOCAL  /  Unknown mutation",true) return end
    for attempt=1,4 do
        if stopped or os.time()>=r.expiresAt then return end
        banner("Sending  /  Attempt "..attempt)
        local ok,res=pcall(send,{
            Url="https://mutation-tracker.onrender.com/report",Method="POST",
            Headers={Authorization="Bearer "..token,["Content-Type"]="application/json"},
            Body=http:JSONEncode(r)
        })
        if stopped or os.time()>=r.expiresAt then return end
        local code=ok and type(res)=="table" and tonumber(res.StatusCode)
        if code==200 or code==201 then
            local valid,body=pcall(function() return http:JSONDecode(res.Body) end)
            if valid and type(body)=="table" and type(body.duplicate)=="boolean" then
                banner(body.duplicate and "Already reported" or "Report accepted")
                return
            end
        elseif code and code>=400 and code<500 and code~=429 and code~=408 then
            banner("Rejected  /  HTTP "..code,true)
            return
        end
        banner("Unconfirmed  /  "..tostring(code or "network"),true)
        if attempt<4 then task.wait(({5,15,40})[attempt]) end
    end
end
local cycle,preview,duplicates=nil,nil,0
local function tickCycle()
    local current=math.floor(os.time()/300)*300
    if cycle~=current then
        cycle,rows,seen,duplicates,preview=current,{},{},0,nil
        detail.Text="Waiting for a fruit announcement"
        copy.Text="Copy JSON"
    end
    status.Text=string.format("%d live  /  %d repeats  /  %ds left",#rows,duplicates,cycle+300-os.time())
end
local function receive(source,raw,category)
    if stopped then return end
    tickCycle()
    local record,key=parseSpawn(raw,category,os.time())
    if not record then return end
    record.source=source
    if source=="Sample" then
        record.test=true
        preview={record}
    else
        if seen[key] then duplicates=duplicates+1 return end
        seen[key]=true
        table.insert(rows,record)
        task.spawn(upload,record)
        preview=nil
    end
    detail.Text=source.."  /  @"..player.Name.."\n"..record.message
    copy.Text=preview and "Copy sample" or "Copy live JSON"
    tickCycle()
end
listen(demo.Activated,function()
    receive("Sample","A Divine Ember Fig appeared in Zone 20 (Ember Wastes)!")
end)
listen(copy.Activated,function()
    tickCycle()
    local data=preview or rows
    if #data==0 then copy.Text="No reports" return end
    local ok=pcall(function() setclipboard(http:JSONEncode(data)) end)
    copy.Text=ok and "Copied" or "Clipboard unavailable"
    preview=nil
end)
listen(game:GetService("TextChatService").MessageReceived,function(msg)
    if msg.TextSource==nil then receive("Chat",msg.Text) end
end)
local function watch(obj)
    if (obj.Name~="Announce" and obj.Name~="Notify") or watched[obj] or not obj:IsA("RemoteEvent") then return end
    local folder=obj.Parent
    local egg=folder and folder.Parent
    if folder and folder.Name=="Remotes" and egg and egg.Name=="EggGame" and egg.Parent==storage then
        watched[obj]=true
        listen(obj.OnClientEvent,function(raw,_,category) receive(obj.Name,raw,category) end)
    end
end
listen(storage.DescendantAdded,watch)
local egg=storage:FindFirstChild("EggGame")
local folder=egg and egg:FindFirstChild("Remotes")
if folder then for _,obj in ipairs(folder:GetChildren()) do watch(obj) end end
task.spawn(function()
    while not stopped and gui.Parent do tickCycle() task.wait(1) end
    stop()
end)

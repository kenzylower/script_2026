-- Main client for the public tracker. Reports are unverified.
-- Use auto-execute on the main for automatic reopening after a server change.
if not game:IsLoaded() then game.Loaded:Wait() end
local player=game:GetService("Players").LocalPlayer
if not player or player.Name:lower()~="gurbpj" or game.PlaceId~=86473586185495 then return end
local pg=player:WaitForChild("PlayerGui")
local env=type(getgenv)=="function" and getgenv() or _G
if env.StopMutationFinder then env.StopMutationFinder() end
local http=game:GetService("HttpService")
local tp=game:GetService("TeleportService")
local input=game:GetService("UserInputService")
local send=request or http_request or (syn and syn.request)
local url="https://mutation-tracker.onrender.com"
local rgb=Color3.fromRGB
local mint,white,navy,slate=rgb(78,231,202),rgb(228,238,253),rgb(11,20,35),rgb(30,48,72)
local function make(kind,parent,props)
    local o=Instance.new(kind)
    for k,v in pairs(props) do o[k]=v end
    o.Parent=parent
    return o
end
local function box(kind,parent,props)
    local o=make(kind,parent,props)
    o.BorderSizePixel=0
    make("UICorner",o,{CornerRadius=UDim.new(0,6)})
    return o
end
local function label(parent,txt,x,y,w,h,button)
    local o=box(button and "TextButton" or "TextLabel",parent,{
        Position=UDim2.new(x,0,0,y),Size=UDim2.new(w,0,0,h),
        Font=Enum.Font.GothamBold,TextColor3=white,Text=txt,TextScaled=true,
        BackgroundTransparency=button and 0 or 1,BackgroundColor3=slate
    })
    make("UITextSizeConstraint",o,{MaxTextSize=14,MinTextSize=6})
    return o
end
local gui=make("ScreenGui",pg,{Name="MutationFinder",ResetOnSpawn=false,DisplayOrder=2147483647})
local panel=box("Frame",gui,{BackgroundColor3=navy})
local header=label(panel,"MUTATION FINDER",.02,3,.66,26)
header.TextColor3=mint
header.Active=true
local mini=label(panel,"-",.70,4,.13,24,true)
local close=label(panel,"X",.85,4,.13,24,true)
local status=label(panel,"Connecting...",.02,32,.66,23)
local refresh=label(panel,"Refresh",.7,32,.28,23,true)
local list=make("ScrollingFrame",panel,{Position=UDim2.fromOffset(5,60),
    Size=UDim2.new(1,-10,1,-84),BackgroundTransparency=1,BorderSizePixel=0,
    CanvasSize=UDim2.fromOffset(0,0),AutomaticCanvasSize=Enum.AutomaticSize.Y,ScrollBarThickness=4})
make("UIListLayout",list,{Padding=UDim.new(0,4),SortOrder=Enum.SortOrder.LayoutOrder})
local footer=label(panel,"",.02,0,.83,20)
footer.Position=UDim2.new(.02,0,1,-22)
local grip=label(panel,"//",.86,0,.12,20,true)
grip.Position=UDim2.new(.86,0,1,-22)
local links={}
local function listen(signal,fn) table.insert(links,signal:Connect(fn)) end
local stopped,small,drag=false,false,nil
local function stop()
    if stopped then return end
    stopped=true
    for _,c in ipairs(links) do c:Disconnect() end
    env.StopMutationFinder=nil
    gui:Destroy()
end
env.StopMutationFinder=stop
close.Activated:Connect(stop)
local x,y,w,h=4,4,302,268
local function layout()
    local s=gui.AbsoluteSize
    local width=math.min(w,s.X)
    local height=math.min(small and 32 or h,s.Y)
    x=math.clamp(x,0,math.max(0,s.X-width))
    y=math.clamp(y,0,math.max(0,s.Y-height))
    panel.Position=UDim2.fromOffset(x,y)
    panel.Size=UDim2.fromOffset(width,height)
    for _,o in ipairs({status,refresh,list,footer,grip}) do o.Visible=not small end
    mini.Text=small and "+" or "-"
end
listen(gui:GetPropertyChangedSignal("AbsoluteSize"),layout)
layout()
mini.Activated:Connect(function() small=not small layout() end)
local function bindDrag(obj,resize)
    obj.InputBegan:Connect(function(e)
        if e.UserInputType==Enum.UserInputType.MouseButton1 or e.UserInputType==Enum.UserInputType.Touch then
            drag={event=e,p=e.Position,x=x,y=y,size=panel.AbsoluteSize,resize=resize}
        end
    end)
end
bindDrag(header,false)
bindDrag(grip,true)
listen(input.InputEnded,function(e) if drag and drag.event==e then drag=nil end end)
listen(input.InputChanged,function(e)
    if not drag or (e~=drag.event and e.UserInputType~=Enum.UserInputType.MouseMovement) then return end
    local delta=e.Position-drag.p
    if drag.resize then
        w=math.clamp(drag.size.X+delta.X,175,620)
        h=math.clamp(drag.size.Y+delta.Y,136,780)
    else x,y=drag.x+delta.X,drag.y+delta.Y end
    layout()
end)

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
local joining,failed,records=nil,nil,{}
local function clear()
    for _,o in ipairs(list:GetChildren()) do if o:IsA("Frame") then o:Destroy() end end
end
local render
local function join(r)
    if stopped or joining or r.serverId==game.JobId or r.placeId~=game.PlaceId then return end
    if os.time()>=r.expiresAt then status.Text="Expired" return end
    joining=r
    status.Text="Joining Zone "..r.zone
    render()
    local ok=pcall(function() tp:TeleportToPlaceInstance(game.PlaceId,r.serverId,player) end)
    if stopped or joining~=r then return end
    if not ok then
        joining=nil failed=r.serverId status.Text="Join failed" render()
        return
    end
    task.delay(30,function()
        if not stopped and joining==r then
            joining=nil failed=r.serverId status.Text="Join unconfirmed" render()
        end
    end)
end
listen(tp.TeleportInitFailed,function(p,_,_,place)
    if p==player and joining and place==game.PlaceId then
        failed=joining.serverId joining=nil status.Text="Join failed" render()
    end
end)
render=function()
    clear()
    for i,r in ipairs(records) do
        local row=box("Frame",list,{BackgroundColor3=slate,Size=UDim2.new(1,-6,0,52),LayoutOrder=i})
        local name=label(row,r.mutation.." "..r.fruit,.025,3,.65,21)
        name.TextColor3=r.priority==0 and rgb(255,124,145) or mint
        label(row,"Zone "..r.zone.."  /  @"..r.username,.025,26,.65,20)
        local here=r.serverId==game.JobId
        local caption=here and "HERE" or joining==r and "Joining" or failed==r.serverId and "Retry"
            or r.visited and "Visited" or "JOIN"
        local btn=label(row,caption,.70,9,.275,34,true)
        btn.BackgroundColor3=here and navy or rgb(19,116,105)
        if not here then btn.Activated:Connect(function() join(r) end) end
    end
end
-- First check just after the usual announcement, then catch delayed reports.
local firstSync=10
local function nextSync(now)
    local start=now-now%300
    if now<start+firstSync then return start+firstSync end
    if now<start+15 then return start+15 end
    if now<start+25 then return start+25 end
    return start+300+firstSync
end
local busy,nextCheck,expiry=false,0,0
local function sync()
    if stopped or busy or joining then return end
    busy=true
    status.Text="Refreshing..."
    local data,err=api("/mutations")
    if stopped then return end
    local now=os.time()
    busy=false
    nextCheck=math.min(now+10,nextSync(now))
    if not data or type(data.mutations)~="table" or type(data.expiresAt)~="number" then
        status.Text=err or "Invalid response"
        return
    end
    if data.expiresAt<=now then status.Text="Expired response" return end
    expiry=data.expiresAt
    nextCheck=nextSync(now)
    records={}
    local mark=false
    for _,r in ipairs(data.mutations) do
        if r.placeId==game.PlaceId and r.expiresAt==expiry and type(r.serverId)=="string" then
            table.insert(records,r)
            if r.serverId==game.JobId and not r.visited then mark=true end
        end
    end
    render()
    status.Text=#records==0 and "No active reports" or #records.." reports"
    if mark then
        local saved=api("/visited",{cycleStart=data.cycleStart,serverId=game.JobId})
        if not stopped and not saved and expiry==data.expiresAt then status.Text="Visit not saved" end
    end
end
refresh.Activated:Connect(sync)
task.spawn(function()
    while not stopped and gui.Parent do
        local now=os.time()
        if expiry>0 and now>=expiry then
            records={} expiry=0 failed=nil clear()
            status.Text="New cycle"
            nextCheck=math.max(now,now-now%300+firstSync)
        end
        footer.Text=string.format("Reset %d:%02d   /   Sync %ds",math.floor((300-now%300)/60),
            (300-now%300)%60,math.max(0,nextCheck-now))
        if now>=nextCheck and not busy and not joining then task.spawn(sync) end
        task.wait(1)
    end
    stop()
end)

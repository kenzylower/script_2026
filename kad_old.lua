local Config = {
    -- Private Discord destination. Do not publish this file.
    WorldAlerts = {
        Enabled = true,
        ReportToFinder = true, -- Alts publish username and server ID to the public tracker.
        PingEveryoneOnGlitched = true, -- Only Glitched, not Glitch or other mutations.
        ExcludedMutations = {["toxic"]=true, ["electric"]=true, ["shiny"]=true, ["volcanic"]=true, ["gold"]=true, ["wet"]=true, ["bloom"]=true, ["dark matter"]=true, ["rainbow"]=true, ["frozen"]=true, ["diamond"]=true, ["void"]=true},
        GiantMinPercent = 900, GiantLowMax = 980, GiantHighMin = 990, GiantMaxPercent = 1000,
        SharedDedup = true, -- One claim per fruit, zone and five-minute reset across a shared workspace.
        ReporterUsername = "", -- Optional: only this Roblox username sends alerts across separate devices.
        Webhook = "https://discord.com/api/webhooks/1584222886531436624/_DwECsX5aHePlJt_VFbD2xWUILsf4Nx6_Bgir2P86otFF1rPf58CPC91916X0ztu5HbF",
    },
    OrbitMonitor = true, -- On arrival, then once per forest cycle.
    MoveDuplicateAlts = true, -- Keeper stays. Never moves the main.
    DisconnectAfterMutation = true, -- Glitch leaves at any capacity after Orbit confirms. Others require full capacity and Discord too.
    ServerHopAfterTrade = true, -- Trade completion or an eligible balance dropping to zero with the main present.
    DisconnectAfterHarvest = false, -- Legacy option, ignored when hopping is on.
    DisconnectDelay = 2,
    ShowPoints = true,
    HideAntiAFKBanner = true,
    PointsDisplaySeconds = 0, -- Keep visible when resizing. Set to 15 for startup only.
    IdleChop = true, -- Prioritize Drip in Zones 1-9, then random trees in Zones 1-3.
    TreeOffset = 3.5, -- Horizontal distance in studs from the trunk center.
    ChopRange = 5, -- Start swinging anywhere within this horizontal distance.
    AntiAFK = false,
    AutoTutorial = true,
    TutorialRetrySeconds = 12, -- Minimum time between attempts on the same step.
    TutorialEquipDelay = 30, -- Seconds stuck on Feed or PlaceEgg before trying slot 2.
    WalkSpeed = 22, -- Automatic walking only. Set to 0 for the game's normal speed.
    AutoTrade = true, -- Alts send directly to the configured main. The private main handles receiving.
    TradeStartSeconds = {10, 20}, -- Sender delay once the tutorial is clear.
    MinimumPoints = 500, -- Inclusive sender threshold.
    MainUsername = "DevWithJosh",
    -- Optional past trades from before this version, keyed by sender ID.
    -- Example entry inside the braces: [123456789] = true,
    AlreadyTraded = {},
    TeleportToMain = true, -- First approach only. Walk if out of range on retries.
    TradeRetrySeconds = {7, 15}, -- Sampled again for each retry.
}

-- KadReset API v1
-- Auto-execution may start before the player and PlayerGui replicate.
local function waitForPlayer()
    local players=game:GetService("Players")
    local player=players.LocalPlayer
    while not player do
        task.wait(.2)
        player=players.LocalPlayer
    end
    return player
end
local function startHub(__run)
local task = __run.tasks
-- ==============================================================
-- === MASTER TUTORIAL AUTO-COMPLETE SCRIPT (FINAL WORKING) ===
-- ==============================================================
-- Tutorial order:
--  1. Chop the player's tree until the qualifying golden apple appears.
--  2. Pick up the apple.
--  3. Walk to the tutorial's specified position.
--  4. Go to the player's base.
--  5. Find the incubator.
--  6. Put the apple in the incubator.
--  7. Take the egg.
--  8. Place the egg.
--  9. Hatch the egg.
-- 10. Place the pet.
-- 11. Buy the upgrade.
-- 12. Walk to TrainingLog during Train and wait for nil.
-- Client settings and visual cleanup also run on completed accounts.
local plr=waitForPlayer()
local function stage(text)
    if __run.startupStage and not __run.closed then __run.startupStage(text) end
end
stage("Waiting for game load")
if not game:IsLoaded() then game.Loaded:Wait() end
if __run.closed then return end
stage("Starting listeners")

local disconnecting = false
local postTradeHop = false
local function mainPresent()
    for _,p in ipairs(game:GetService("Players"):GetPlayers()) do
        if p.Name:lower()==Config.MainUsername:lower() then return true end
    end
    return false
end
local function disconnectAlt(origin,reason)
    if disconnecting or __run.closed or not plr.Parent or game.JobId~=origin
        or plr.Name:lower()==Config.MainUsername:lower() then return false end
    disconnecting=true
    print("[Alt] Disconnecting | "..reason)
    local ok,err=pcall(function() plr:Kick(reason) end)
    if not ok then
        disconnecting=false
        warn("[Alt] Disconnect failed",err)
    end
    return ok
end
-- World fruit alerts run independently of the tutorial, trades and forest scans.
do
    local cfg = Config.WorldAlerts
    local env = type(getgenv) == "function" and getgenv() or _G
    local old = env.EggHubWorldFruitAlerts
    if old then
        for _,c in ipairs(old.connections) do c:Disconnect() end
    end
    local session = {connections={},seen=old and old.job==game.JobId and old.seen or {},job=game.JobId}
    env.EggHubWorldFruitAlerts = session
    local function live()
        return cfg.Enabled and env.EggHubWorldFruitAlerts == session and plr.Parent ~= nil
            and (cfg.ReporterUsername=="" or cfg.ReporterUsername:lower()==plr.Name:lower())
    end
    local function listen(signal,fn)
        local c=__run.connect(signal,fn)
        table.insert(session.connections,c)
        return c
    end
    -- Match the longest fruit suffix first so new mutation names can contain spaces.
    local fruits={"Apple","Banana","Strawberry","Grapes","Blackberry","Pear","Mango","Pepper",
        "Pineapple","Watermelon","Dragonfruit","Golden Apple","Golden Pepper","Starfruit","Durian",
        "Crystal Pomegranate","Spirit Plum","Storm Cherry","Coral Kiwi","Ember Fig","Frost Peach",
        "Star Coconut","Brass Acorn","Neon Avocado","Iron Pinecone","Plasma Lemon","Zero-G Melon"}
    table.sort(fruits,function(a,b) return #a>#b end)
    local function splitSpawn(label)
        local text=label:lower()
        for _,name in ipairs(fruits) do
            local suffix=name:lower()
            if text==suffix then return end
            if text:sub(-#suffix-1)==" "..suffix then
                return label:sub(1,#label-#suffix-1),label:sub(-#suffix)
            end
        end
        -- A single mutation word followed by an unfamiliar fruit name.
        for _,name in ipairs({"dark matter","candy cane"}) do
            if text:sub(1,#name+1)==name.." " then return label:sub(1,#name),label:sub(#name+2) end
        end
        return label:match("^(%S+) (.+)$")
    end
    local function permitted(name)
        local k=name and name:lower()
        return k and #name<=40 and k~="normal" and k~="unknown" and k~="giant"
            and not k:match("^giant ") and not cfg.ExcludedMutations[k]
            and k:match("^[%a%d][%w '%-]*$")~=nil
    end
    local function allowedGiant(size)
        return size~=nil and ((size>=cfg.GiantMinPercent and size<=cfg.GiantLowMax)
            or (size>=cfg.GiantHighMin and size<=cfg.GiantMaxPercent))
    end
    local function parseSpawn(raw,category)
        if category=="Pet" or type(raw)~="string" then return end
        local text = raw:gsub("<.->",""):gsub("&amp;","&"):gsub("&nbsp;"," "):gsub("%s+"," ")
        text = text:match("^%s*(.-)%s*$"):gsub("^%[[^%]]+%]%s*:?%s*","")
        local lower = text:lower()
        if lower:find("hatched",1,true) then return end
        local start,subject,zone,tail = lower:match("^an? ()(.-) appeared in zone (%d+)()")
        if not zone or subject=="" then return end
        -- Parse the size separately so a plain Giant name never bypasses the minimum.
        local size,offset=subject:match("^giant %+(%d+)%% ()")
        if not size then size,offset=subject:match("^%+?(%d+)%% ()") end
        local mutation,fruit
        if size then
            local percent=tonumber(size)
            if not allowedGiant(percent) or offset>#subject then return end
            mutation="Giant +"..percent.."%"
            fruit=text:sub(start+offset-1,start+#subject-1)
        else
            mutation,fruit=splitSpawn(text:sub(start,start+#subject-1))
            if not fruit or not permitted(mutation) then return end
        end
        local discord = true
        local report
        if cfg.ReportToFinder and plr.Name:lower()~=Config.MainUsername:lower() then
            report = {
                mutation=mutation,fruit=fruit,
                zone=tonumber(zone),zoneName=text:sub(tail):match("^%s*%((.-)%)"),
                username=plr.Name,placeId=game.PlaceId,serverId=session.job,
            }
        end
        local ping=cfg.PingEveryoneOnGlitched and mutation:lower()=="glitched"
        return text,subject.."|"..zone,ping,discord,report
    end
    -- Render deduplicates by server. Discord's shared file claim is intentionally separate.
    local channels={}
    session.lastSpawn="No spawn seen"
    session.lastDelivery="No POST yet"
    session.check=function()
        local count=0
        for _,c in pairs(channels) do if c.Connected then count=count+1 end end
        if not live() or __run.closed or count==0 then return false,"Listener offline" end
        if session.job=="" or game.JobId~=session.job then return false,"Server ID missing" end
        for _,name in ipairs({"Glitched","Giant +990%","Divine","Nebula","Giant +980%","Astral","Giant +985%"}) do
            local _,_,_,discord,r=parseSpawn("A "..name.." Apple appeared in Zone 5 (Test)!")
            if name=="Giant +985%" or cfg.ExcludedMutations[name:lower()] then
                if r or discord then return false,"Gap filter failed" end
            elseif not r or not discord or r.mutation~=name or r.zone~=5 or r.fruit~="Apple" then
                return false,"Filter failed: "..name
            end
        end
        return true,"Listening "..count.."/3 | Filters OK"
    end
    -- Only read back active reports after a matching spawn. No heartbeat.
    local function sendReport(report,delivery)
        local send=request or http_request or (syn and syn.request)
        local function status(message)
            delivery.status=message
            if session.latest==delivery then session.lastDelivery=message end
        end
        if type(send)~="function" then status("HTTP unavailable") return end
        local http=game:GetService("HttpService")
        local payload=http:JSONEncode(report)
        local base="https://mutation-tracker.onrender.com"
        local expiry=report.cycleStart+300
        local function current()
            return live() and not __run.closed and game.JobId==report.serverId and os.time()<expiry
        end
        local function fetch(options)
            local ok,res=pcall(send,options)
            if not ok or type(res)~="table" then return nil end
            local valid,body=pcall(function() return http:JSONDecode(res.Body) end)
            return tonumber(res.StatusCode),valid and type(body)=="table" and body or nil
        end
        local function canonical(value)
            local name=tostring(value):lower()
            if name=="glitch" then return "glitched" end
            return name
        end
        local function matches(row)
            return type(row)=="table" and not row.test and row.cycleStart==report.cycleStart
                and row.placeId==report.placeId and row.zone==report.zone
                and tostring(row.serverId):lower()==report.serverId:lower()
                and canonical(row.mutation)==canonical(report.mutation)
                and tostring(row.fruit):lower()==report.fruit:lower()
        end
        local receipt,reason
        for attempt=1,4 do
            if not current() then status("Expired / stopped") return end
            if not receipt then
                status("POST "..attempt.."/4")
                local code,body=fetch({Url=base.."/report",Method="POST",
                    Headers={["Content-Type"]="application/json",Prefer="return=representation"},Body=payload})
                if not current() then status("Expired / stopped") return end
                if code and code>=400 and code<500 and code~=429 and code~=408 then
                    status("Rejected "..code.." "..tostring(body and body.error or ""))
                    warn("[Finder]",delivery.status)
                    return
                end
                if (code==200 or code==201) and body and body.expiresAt==expiry
                    and type(body.duplicate)=="boolean" then
                    receipt=body.duplicate and "Duplicate" or "New"
                    if matches(body.stored) then
                        status("Verified | "..receipt)
                        print("[Finder]",delivery.status,report.mutation,report.fruit,report.zone)
                        return true
                    end
                end
                reason="POST "..tostring(code or "error")
            end
            -- A timed-out POST can still have been stored. Check before resending.
            local code,data=fetch({Url=base.."/mutations",Method="GET",Headers={["Cache-Control"]="no-cache"}})
            if not current() then status("Expired / stopped") return end
            if code==200 and data and data.cycleStart==report.cycleStart and type(data.mutations)=="table" then
                for _,row in ipairs(data.mutations) do
                    if matches(row) then
                        status("Verified | "..(receipt or "Found"))
                        print("[Finder]",delivery.status,report.mutation,report.fruit,report.zone)
                        return true
                    end
                end
                reason=receipt and "Missing from list" or reason.." | missing"
                receipt=nil
            else
                reason="Read "..tostring(code or "error")
            end
            status(reason.." "..attempt.."/4")
            if attempt<4 then task.wait(math.min(({2,5,12})[attempt],math.max(0,expiry-os.time()))) end
        end
        status("Unconfirmed | "..reason)
        warn("[Finder]",delivery.status,report.mutation,report.fruit)
    end
    local function claim(key,slot)
        if not cfg.SharedDedup or cfg.ReporterUsername~="" then return true end
        if type(readfile)~="function" or type(writefile)~="function" or type(isfile)~="function" then
            warn("[World alerts] No shared file access. Set ReporterUsername to avoid duplicates.")
            return true
        end
        -- Reuse a file for the same fruit and zone instead of creating files every reset.
        local path="WorldFruit_"..key:gsub("[^a-z0-9]+","_"):sub(1,120)..".txt"
        local token=tostring(slot).."|"..tostring(plr.UserId).."|"..game.JobId.."|"..tostring(os.clock())
        task.wait(math.random(50,1500)/1000)
        if not live() then return false end
        local ok,won=pcall(function()
            if isfile(path) then
                local previous=tonumber(readfile(path):match("^(%d+)|"))
                if previous and previous>=slot then return false end
            end
            writefile(path,token)
            -- Let simultaneous writes settle before deciding which client should send.
            task.wait(.35)
            return readfile(path)==token
        end)
        if not ok then
            warn("[World alerts] Shared claim failed. Set ReporterUsername for this executor.")
            return false
        end
        return won
    end
    local function deliver(text,key,slot,receivedAt,pingEveryone,delivery)
        local send = request or http_request or (syn and syn.request)
        if type(send)~="function" then warn("[World alerts] HTTP unavailable") return end
        if not claim(key,slot) then return end
        local http = game:GetService("HttpService")
        if not live() then return end
        local receipt=delivery and (delivery.finished and delivery.status or "Pending | check TEST") or "Not requested"
        local content = text:sub(1,1500):gsub("@","(at)").."\nSent by @"..plr.Name
            .."\nOrbit: "..receipt.." • Z"..(delivery and tostring(delivery.zone) or "?")
            .."\nServer ID (JobId)\n```\n"..session.job.."\n```"
            .."\n<t:"..receivedAt..":d>  <t:"..receivedAt..":T>"
            .."\n"..string.rep("\226\148\128",24)
        local payload = http:JSONEncode({content=(pingEveryone and "@everyone\n" or "")..content,allowed_mentions={parse=pingEveryone and {"everyone"} or {}}})
        for attempt=1,3 do
            if not live() then return end
            local ok,response = pcall(send,{Url=cfg.Webhook,Method="POST",
                Headers={["Content-Type"]="application/json"},Body=payload})
            local code = ok and type(response)=="table" and tonumber(response.StatusCode)
            if code and code>=200 and code<300 then
                print("[World alerts] Delivered",text)
                return true
            end
            if not code or (code~=429 and code<500) or attempt==3 then
                warn("[World alerts] Delivery unconfirmed",code or "HTTP error")
                return
            end
            local delay = attempt*3
            if code==429 then
                local decoded,data = pcall(function() return http:JSONDecode(response.Body) end)
                if decoded and type(data)=="table" then delay=math.max(delay,tonumber(data.retry_after) or 0) end
            end
            task.wait(delay)
        end
    end
    -- Slot eligibility only. Discord and Orbit still receive the normal reports.
    local function eligibleForMain(report)
        local zone=tonumber(report.zone)
        if not zone or zone<4 or zone>27 or report.test then return false end
        local name=report.mutation:lower()
        local size=tonumber(name:match("^giant%s*%+?(%d+)%%$"))
        if size then return allowedGiant(size) end
        return permitted(name)
    end
    local players=game:GetService("Players")
    local monitoredSlot,joinedSlot,glitchSlot
    listen(players.PlayerAdded,function(who)
        if who.Name:lower()==Config.MainUsername:lower() then
            joinedSlot=math.floor(os.time()/300)
        end
    end)
    -- Account check-ins are independent of the real-time fruit listener.
    local protectedSlot
    local function signalRelease(report)
        local send=request or http_request or (syn and syn.request)
        if not report.slotToken or type(send)~="function" then return end
        local done=false
        task.spawn(function()
            local ok,res=pcall(function()
                return send({Method="POST",Url="https://mutation-tracker.onrender.com/slot-release",
                    Headers={["Content-Type"]="application/json"},
                    Body=game:GetService("HttpService"):JSONEncode({serverId=report.serverId:lower(),
                        placeId=game.PlaceId,cycleStart=report.cycleStart,slotToken=report.slotToken})})
            end)
            done=true
            if ok and res and tonumber(res.StatusCode)==200 then print("[Mutation] Orbit recorded slot release intent") end
        end)
        local limit=os.clock()+1
        while not done and live() and os.clock()<limit do task.wait(.05) end
    end
    local function freeSlot(report,slot)
        if not Config.DisconnectAfterMutation or not eligibleForMain(report)
            or plr.Name:lower()==Config.MainUsername:lower() then return end
        if report.mutation:lower():find("glitch",1,true) then glitchSlot=slot end
        if monitoredSlot==slot then return end
        local function watching()
            return live() and not disconnecting and not postTradeHop and session.job~="" and game.JobId==session.job
                and math.floor(os.time()/300)==slot and joinedSlot~=slot and not mainPresent()
                and plr:GetAttribute("EggHubPendingDisconnect")~=session.job
        end
        local function serverFull()
            local limit=tonumber(players.MaxPlayers)
            return limit and limit>0 and #players:GetPlayers()>=limit
        end
        local function canLeave()
            if glitchSlot~=slot and not serverFull() then return false end
            local trade=env.EggHubTrade
            return not (trade and (trade.inTrade or trade.walking
                or (trade.hasPendingTrade and trade.hasPendingTrade())))
        end
        if not watching() then return end
        monitoredSlot=slot
        if not claim("vacancy_"..session.job:lower(),slot) or not watching() then return end
        print("[Mutation] Watching capacity for main until arrival or reset")
        local eligibleSince
        while watching() do
            if canLeave() then
                eligibleSince=eligibleSince or os.clock()
                if os.clock()-eligibleSince>=(glitchSlot==slot and .5 or Config.DisconnectDelay) and watching() and canLeave() then
                    -- Open servers already have space. Avoid adding an Orbit join delay.
                    if serverFull() then signalRelease(report) end
                    if not watching() then return end
                    if canLeave() and disconnectAlt(session.job,glitchSlot==slot and "Glitch report confirmed by Orbit." or "Mutation reported. Server full, freeing a slot for main.") then return end
                    eligibleSince=nil
                end
            else
                eligibleSince=nil
            end
            task.wait(.5)
        end
    end
    local function receive(source,raw,_,category)
        if not live() then return end
        local text,key,pingEveryone,discord,report = parseSpawn(raw,category)
        if type(raw)=="string" and raw:lower():find("appeared in zone",1,true) then
            session.lastSpawn=source.." | "..(report and report.mutation or "filtered")
        end
        if not text then return end
        local receivedAt = os.time()
        local slot = math.floor(receivedAt/300)
        -- Local detection is independent of delivery and duplicate claims.
        if session.job~="" and session.job==game.JobId and (discord or report) then
            plr:SetAttribute("KadFruitCycle",session.job.."|"..slot)
        end
        for id,at in pairs(session.seen) do
            if at~=slot then session.seen[id]=nil end
        end
        if session.seen[key]==slot then return end
        session.seen[key]=slot
        local delivery
        local orbitOK,discordOK,started=false,false,false
        local function confirmedDelivery(channel,success)
            if not success or not report or started then return end
            if channel=="orbit" then orbitOK=true else discordOK=true end
            if orbitOK and (discordOK or report.mutation:lower():find("glitch",1,true)) then
                started=true
                freeSlot(report,slot)
            end
        end
        if report then
            if eligibleForMain(report) then
                protectedSlot=slot
                if Config.DisconnectAfterMutation then
                    report.slotToken=game:GetService("HttpService"):GenerateGUID(false)
                    report.serverFull=players.MaxPlayers>0 and #players:GetPlayers()>=players.MaxPlayers
                end
            end
            report.source=source
            report.timestamp=receivedAt
            report.cycleStart=slot*300
            delivery={status="Pending",zone=report.zone}
            session.latest=delivery
            session.lastDelivery="Pending"
            task.spawn(function()
                local ok,verified=pcall(sendReport,report,delivery)
                if not ok then
                    delivery.status="Report error"
                    if session.latest==delivery then session.lastDelivery=delivery.status end
                    warn("[Finder] Report error")
                end
                delivery.finished=true
                confirmedDelivery("orbit",ok and verified)
            end)
        end
        if discord then
            task.spawn(function() confirmedDelivery("discord",deliver(text,key,slot,receivedAt,pingEveryone,delivery)) end)
        end
    end
    if live() then
        pcall(function()
            channels.Chat=listen(game:GetService("TextChatService").MessageReceived,function(msg)
                if msg.TextSource==nil then receive("Chat",msg.Text) end
            end)
        end)
        local storage=game:GetService("ReplicatedStorage")
        local function watch(obj)
            if not live() or (obj.Name~="Announce" and obj.Name~="Notify") or not obj:IsA("RemoteEvent") then return end
            local folder=obj.Parent
            local egg=folder and folder.Parent
            if folder and folder.Name=="Remotes" and egg and egg.Name=="EggGame" and egg.Parent==storage then
                local source=obj.Name
                channels[source]=listen(obj.OnClientEvent,function(...) receive(source,...) end)
            end
        end
        listen(storage.DescendantAdded,watch)
        local egg=storage:FindFirstChild("EggGame")
        local folder=egg and egg:FindFirstChild("Remotes")
        if folder then for _,obj in ipairs(folder:GetChildren()) do watch(obj) end end
        print("[World alerts] Listening continuously","Discord and Finder filters loaded")
    end
    -- Directory worker
    if Config.OrbitMonitor and plr.Name:lower()~=Config.MainUsername:lower() and session.job~="" then
        local function active()
            return not __run.closed and not disconnecting and plr.Parent~=nil and game.JobId==session.job
                and env.EggHubWorldFruitAlerts==session
        end
        local function canMove()
            if postTradeHop or not active() or not Config.MoveDuplicateAlts or mainPresent()
                or protectedSlot==math.floor(os.time()/300)
                or plr:GetAttribute("KadFruitCycle")==session.job.."|"..math.floor(os.time()/300)
                or plr:GetAttribute("EggHubPendingDisconnect")==session.job
                or plr:GetAttribute("ClientLoaded")~=true or plr:GetAttribute("TutorialStep")~=nil then return false end
            local trade=env.EggHubTrade
            return not (trade and (trade.inTrade or trade.walking or (trade.hasPendingTrade and trade.hasPendingTrade())))
        end
        local function directory(action,target)
            local send=request or http_request or (syn and syn.request)
            if type(send)~="function" or not active() then return end
            local ok,data=pcall(function()
                local http=game:GetService("HttpService")
                local res=send({Url="https://mutation-tracker.onrender.com/directory",Method="POST",
                    Headers={["Content-Type"]="application/json"},
                    Body=http:JSONEncode({action=action,account=plr.UserId,username=plr.Name,placeId=game.PlaceId,
                        serverId=session.job,onlyDuplicate=true,target=target})})
                if tonumber(res.StatusCode)==200 then return http:JSONDecode(res.Body) end
            end)
            if ok and type(data)=="table" then return data end
        end
        local function moveExtra()
            local start=os.clock()
            local reply=directory("reserve")
            if not reply or reply.stay or reply.wait then return end
            local id=reply.target
            if type(id)~="string" or #id~=36 or not id:match("^[%x%-]+$") or id==session.job then return end
            if not canMove() or os.clock()-start>25 then directory("cancel",id) return end
            local service=game:GetService("TeleportService")
            local failed=false
            local conn=__run.connect(service.TeleportInitFailed,function(who,_,_,place)
                if who==plr and place==game.PlaceId then failed=true end
            end)
            local deadline=os.clock()+25
            local sent=pcall(function()
                if not canMove() then return end
                print("[Orbit] Shared server | moving extra alt")
                service:TeleportToPlaceInstance(game.PlaceId,id,plr)
            end)
            while active() and sent and not failed and os.clock()<deadline do task.wait(.5) end
            conn:Disconnect()
            if active() then directory("failed",id) end
        end
        task.spawn(function()
            local lastSlot
            while active() do
                local now=os.time()
                local slot=math.floor(now/300)
                local offset=24+plr.UserId%45
                if lastSlot==nil or (slot~=lastSlot and now%300>=offset) then
                    lastSlot=slot
                    local result=directory("heartbeat")
                    if not active() then return end
                    if not result then
                        warn("[Orbit] Check-in failed | retry next cycle")
                    elseif result.duplicate and Config.MoveDuplicateAlts then
                        print("[Orbit] Shared server | checking availability")
                        -- Local checks only. No directory polling while busy.
                        while active() and not canMove() and math.floor(os.time()/300)==slot do task.wait(2) end
                        if canMove() and math.floor(os.time()/300)==slot then moveExtra() end
                    end
                end
                if active() then task.wait(math.max(1,math.min(300,(lastSlot+1)*300+offset-os.time()))) end
            end
        end)
    end
end
-- End world fruit alerts.

if Config.ServerHopAfterTrade then Config.DisconnectAfterHarvest=false end
local function hopStatus(msg)
    plr:SetAttribute("KadHopStatus",msg)
    print("[Trade]",msg)
end
plr:SetAttribute("KadHopStatus",Config.ServerHopAfterTrade and "Waiting for main trade" or "Hop disabled")
local function hopAfterTrade()
    local origin=game.JobId
    if not Config.ServerHopAfterTrade or postTradeHop or disconnecting or __run.closed or origin==""
        or plr.Name:lower()==Config.MainUsername:lower() then return end
    postTradeHop=true
    plr:SetAttribute("KadCompletedTradeHop",origin)
    hopStatus("Hopping in 2s")
    task.delay(2,function()
        local service=game:GetService("TeleportService")
        local http=game:GetService("HttpService")
        local requestFn=request or http_request or (syn and syn.request)
        local function active()
            return not __run.closed and not disconnecting and plr.Parent and game.JobId==origin
        end
        local function findServers()
            local url="https://games.roblox.com/v1/games/"..game.PlaceId.."/servers/Public?sortOrder=Asc&excludeFullGames=true&limit=100"
            local body
            if type(requestFn)=="function" then
                local response=requestFn({Method="GET",Url=url})
                if tonumber(response.StatusCode)~=200 then return nil,"Server list HTTP "..tostring(response.StatusCode) end
                body=response.Body
            else
                body=game:HttpGet(url)
            end
            local list=http:JSONDecode(body).data
            if type(list)~="table" then return nil,"Server list missing data" end
            local ids={}
            for _,row in ipairs(list) do
                if type(row.id)=="string" and #row.id==36 and row.id:match("^[%x%-]+$")
                    and row.id~=origin and tonumber(row.playing) and tonumber(row.maxPlayers)
                    and tonumber(row.playing)<tonumber(row.maxPlayers) then
                    table.insert(ids,row.id)
                end
            end
            return ids
        end
        local pool,attempt={},0
        while active() do
            attempt=attempt+1
            local reason="No other available server"
            if #pool==0 then
                hopStatus("Checking servers | attempt "..attempt)
                local done,ok,ids,why=false
                task.spawn(function()
                    ok,ids,why=pcall(findServers)
                    done=true
                end)
                local untilTime=os.clock()+15
                while active() and not done and os.clock()<untilTime do task.wait(.25) end
                if not done then reason="Server list timed out"
                elseif not ok then reason="Server list request failed"
                elseif not ids then reason=why or "Server list unavailable"
                else pool=ids end
            end
            if not active() then return end
            if #pool>0 then
                local target=table.remove(pool,math.random(#pool))
                local failed=false
                local link=__run.connect(service.TeleportInitFailed,function(who,result,_,place)
                    if who==plr and place==game.PlaceId then failed=true reason="Teleport failed "..tostring(result) end
                end)
                hopStatus("Joining another server | attempt "..attempt)
                reason="Teleport timed out"
                local ok=pcall(function() service:TeleportToPlaceInstance(game.PlaceId,target,plr) end)
                local deadline=os.clock()+25
                while ok and active() and not failed and os.clock()<deadline do task.wait(.5) end
                link:Disconnect()
                if not ok then reason="Teleport request failed" end
            end
            if not active() then return end
            local delay=math.min(60,10*attempt)
            hopStatus(reason.." | retry in "..delay.."s")
            task.wait(delay)
        end
    end)
end
if plr:GetAttribute("KadCompletedTradeHop")==game.JobId then hopAfterTrade() end

-- Independent of request, offer, confirmation, and tutorial listener state.
-- A balance drop can trigger travel but cannot prove a trade for the history file.
if Config.ServerHopAfterTrade and not postTradeHop and plr.Name:lower()~=Config.MainUsername:lower() then
    local origin=game.JobId
    local minimum=math.max(21,tonumber(Config.MinimumPoints) or 500)
    local previous=tonumber(plr:GetAttribute("TimePoints"))
    local function observeBalance()
        if __run.closed or postTradeHop or disconnecting or not plr.Parent or game.JobId~=origin then return end
        local balance=tonumber(plr:GetAttribute("TimePoints"))
        if not balance or balance<0 then return end
        local before=previous
        previous=balance
        if not before or before<minimum or balance~=0 then return end
        local change="Balance "..before.." -> 0"
        if not mainPresent() then
            plr:SetAttribute("KadTradeResult",change.." | main absent, no hop")
            return
        end
        plr:SetAttribute("KadTradeResult",change.." | main present")
        print("[Trade]",change,"with @"..Config.MainUsername.." present")
        hopAfterTrade()
    end
    __run.connect(plr:GetAttributeChangedSignal("TimePoints"),observeBalance)
    observeBalance()
end

local function leavingAfterHarvest()
    return Config.DisconnectAfterHarvest and plr.Name:lower() ~= Config.MainUsername:lower()
        and plr:GetAttribute("EggHubPendingDisconnect") == game.JobId
end

do
    local env = type(getgenv) == "function" and getgenv() or _G
    local old = env.EggHubHarvest
    if old then old:Disconnect() end
    env.EggHubHarvest = nil
    if not Config.DisconnectAfterHarvest and plr:GetAttribute("EggHubPendingDisconnect") ~= nil then
        plr:SetAttribute("EggHubPendingDisconnect", nil)
    end
    local main = Config.MainUsername
    if Config.DisconnectAfterHarvest and type(main) == "string" and main ~= ""
        and plr.Name:lower() ~= main:lower() then
        local previous = tonumber(plr:GetAttribute("TimePoints"))
        local listener
        local origin = game.JobId
        local function finishHarvest()
            if env.EggHubHarvest~=listener or not leavingAfterHarvest() then return end
            if not disconnectAlt(origin,"Harvest complete. Points decreased with main present.") and not disconnecting
                and not __run.closed and game.JobId==origin then
                plr:SetAttribute("EggHubPendingDisconnect",nil)
            end
        end
        listener = __run.connect(plr:GetAttributeChangedSignal("TimePoints"), function()
            local balance = tonumber(plr:GetAttribute("TimePoints"))
            if not balance or env.EggHubHarvest ~= listener then return end
            local before = previous
            previous = balance
            if disconnecting or leavingAfterHarvest() or not before or balance >= before or not mainPresent() then return end
            plr:SetAttribute("EggHubPendingDisconnect", origin)
            print("[Harvest] Points decreased", before, "->", balance, "disconnect scheduled")
            task.delay(Config.DisconnectDelay, finishHarvest)
        end)
        env.EggHubHarvest = listener
        if leavingAfterHarvest() then
            task.delay(Config.DisconnectDelay, finishHarvest)
        else
            print("[Harvest] Watching TimePoints", previous or "waiting for balance")
        end
    end
end

local function leavingServer()
    return disconnecting or postTradeHop or leavingAfterHarvest()
end

local playerGui = plr:WaitForChild("PlayerGui")

-- Hide just the loader's status panel, leaving its idle connection running.
if Config.HideAntiAFKBanner then
    local env = type(getgenv) == "function" and getgenv() or _G
    for _, connection in ipairs(env.EggHubBannerWatch or {}) do connection:Disconnect() end
    local connections, roots = {}, {}
    env.EggHubBannerWatch = connections
    local function hideBanner(item)
        if not item.Parent then return end
        local text = item.Text:lower():gsub("<.->", ""):gsub("[^%w]", "")
        if not text:find("antiafk", 1, true) or not text:find("hassan", 1, true) then return end
        local panel = item
        while panel.Parent and panel.Parent:IsA("GuiObject") do
            local parent = panel.Parent
            if parent.AbsoluteSize.Y > 100 or parent.Size.Y.Scale >= 0.95 then break end
            panel = parent
        end
        if panel.Visible then
            panel.Visible = false
            table.insert(connections, __run.connect(panel:GetPropertyChangedSignal("Visible"), function()
                if panel.Visible then panel.Visible = false end
            end))
        end
    end
    local function inspect(item)
        if item:IsA("TextLabel") or item:IsA("TextButton") then
            task.defer(function() pcall(hideBanner, item) end)
            task.delay(1, function() pcall(hideBanner, item) end)
        end
    end
    local function watch(root)
        if not root or roots[root] then return end
        roots[root] = true
        table.insert(connections, __run.connect(root.DescendantAdded, inspect))
        for _, item in ipairs(root:GetDescendants()) do
            if item:IsA("TextLabel") or item:IsA("TextButton") then pcall(hideBanner, item) end
        end
    end
    pcall(watch, playerGui)
    pcall(function() watch(game:GetService("CoreGui")) end)
    if type(gethui) == "function" then pcall(function() watch(gethui()) end) end
end

-- External loader only. A failed download must not interrupt startup.
if Config.AntiAFK and not plr:GetAttribute("LocalPasteAntiAFK") then
    plr:SetAttribute("LocalPasteAntiAFK", true)
    task.spawn(function()
        local ok, err = pcall(function()
            local source = game:HttpGet("https://pastebin.com/raw/NC9qhZEr")
            local run, why = loadstring(source)
            if not run then error(why) end
            run()
        end)
        if not ok then
            plr:SetAttribute("LocalPasteAntiAFK", nil)
            warn("[Anti-AFK] Pastebin loader failed", err)
        end
    end)
end

-- Bottom-left launcher marker, independent of tutorial progress.
task.spawn(function()
    local name = "LauncherReadinessMarkerV1"
    local old = playerGui:FindFirstChild(name)
    if old then old:Destroy() end

    local gui = Instance.new("ScreenGui")
    gui.Name = name
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = 2147483646
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Global
    pcall(function()
        gui.ScreenInsets = Enum.ScreenInsets.None
        gui.ClipToDeviceSafeArea = false
    end)

    local canvas = Instance.new("Frame")
    canvas.Name = "Canvas"
    canvas.Size = UDim2.fromScale(1, 1)
    canvas.BackgroundTransparency = 1
    canvas.BorderSizePixel = 0
    canvas.ZIndex = 2147483645
    canvas.Active = false
    canvas.Selectable = false
    canvas.Parent = gui

    local marker = Instance.new("Frame")
    marker.Name = "Marker"
    marker.AnchorPoint = Vector2.new(0, 1)
    marker.Size = UDim2.fromOffset(12, 12)
    marker.Position = UDim2.new(0, 3, 1, -3)
    marker.BackgroundColor3 = Color3.fromRGB(17, 23, 35)
    marker.BorderSizePixel = 0
    marker.ZIndex = 2147483646
    marker.Active = false
    marker.Selectable = false
    marker.Parent = canvas

    local colors = {
        Color3.fromRGB(235, 19, 215),
        Color3.fromRGB(19, 231, 215),
        Color3.fromRGB(245, 221, 35),
        Color3.fromRGB(41, 231, 83),
    }
    local cells = {}
    for index, color in ipairs(colors) do
        local cell = Instance.new("Frame")
        cell.Name = "Cell" .. index
        cell.BorderSizePixel = 0
        cell.BackgroundColor3 = color
        cell.ZIndex = 2147483647
        cell.Size = UDim2.fromOffset(5, 5)
        cell.Position = UDim2.fromOffset(1 + ((index - 1) % 2) * 5, 1 + math.floor((index - 1) / 2) * 5)
        cell.Active = false
        cell.Selectable = false
        cell.Parent = marker
        cells[index] = cell
    end

    local function layout()
        local size = canvas.AbsoluteSize
        local short = math.min(size.X, size.Y)
        if short <= 0 then return end
        local edge = math.clamp(math.floor(short * 0.045 + 0.5), 12, 32)
        edge = edge - edge % 2
        local margin = math.clamp(math.floor(short * 0.015 + 0.5), 3, 12)
        local half = (edge - 2) / 2
        marker.Size = UDim2.fromOffset(edge, edge)
        marker.Position = UDim2.new(0, margin, 1, -margin)
        for index, cell in ipairs(cells) do
            cell.Size = UDim2.fromOffset(half, half)
            cell.Position = UDim2.fromOffset(1 + ((index - 1) % 2) * half, 1 + math.floor((index - 1) / 2) * half)
        end
    end

    __run.connect(canvas:GetPropertyChangedSignal("AbsoluteSize"), layout)
    gui.Parent = playerGui
    layout()
end)

-- Suppress only the game's [World] announcement banner on this client.
local worldNoticeConnections = {}
local noticeSession = type(getgenv) == "function" and getgenv() or _G
for _, connection in ipairs(noticeSession.WorldNoticeConnections or {}) do
    connection:Disconnect()
end
noticeSession.WorldNoticeConnections = worldNoticeConnections

local function watchAnnouncement(gui)
    if not gui:IsA("ScreenGui") or gui.Name ~= "Announcement" then return end
    local suppressedByUs = false
    local function inspect()
        local banner = gui:FindFirstChild("Banner")
        local row = banner and banner:FindFirstChild("Row")
        local label = row and row:FindFirstChild("Text")
        if label and label:IsA("TextLabel") then
            local isWorld = label.Text:find("%[World%]") ~= nil
            if isWorld then
                suppressedByUs = true
                if gui.Enabled then gui.Enabled = false end
            elseif suppressedByUs then
                suppressedByUs = false
                gui.Enabled = true
            end
        end
    end
    local function watchLabel(label)
        if label.Name == "Text" and label:IsA("TextLabel") then
            table.insert(worldNoticeConnections, __run.connect(label:GetPropertyChangedSignal("Text"), inspect))
            inspect()
        end
    end
    for _, item in ipairs(gui:GetDescendants()) do watchLabel(item) end
    table.insert(worldNoticeConnections, __run.connect(gui.DescendantAdded, watchLabel))
    table.insert(worldNoticeConnections, __run.connect(gui:GetPropertyChangedSignal("Enabled"), inspect))
    inspect()
end
for _, gui in ipairs(playerGui:GetChildren()) do watchAnnouncement(gui) end
table.insert(worldNoticeConnections, __run.connect(playerGui.ChildAdded, watchAnnouncement))
print("[World notices] Hidden when received")

-- Hide only falling snow, including replacements after loading.
do
    local function watchSnowfall(source)
        if source.Name ~= "Snowfall" then return end
        local function watchEmitter(emitter)
            if not emitter:IsA("ParticleEmitter") then return end
            local function stopSnow()
                if source.Parent ~= workspace or emitter.Parent ~= source then return end
                if emitter.Enabled then emitter.Enabled = false end
                emitter:Clear()
            end
            __run.connect(emitter:GetPropertyChangedSignal("Enabled"), stopSnow)
            stopSnow()
            print("[Snow] Disabled", emitter:GetFullName())
        end
        __run.connect(source.ChildAdded, watchEmitter)
        for _, child in ipairs(source:GetChildren()) do watchEmitter(child) end
    end

    if not workspace:GetAttribute("LocalSnowWatcherActive") then
        workspace:SetAttribute("LocalSnowWatcherActive", true)
        __run.connect(workspace.ChildAdded, watchSnowfall)
        for _, child in ipairs(workspace:GetChildren()) do watchSnowfall(child) end
    end
end

-- Preserve the nine farming zones on initial load and when zones reappear.
do
    local function watchChildren(parent, callback)
        __run.connect(parent.ChildAdded, callback)
        for _, child in ipairs(parent:GetChildren()) do
            callback(child)
        end
    end

    if not workspace:GetAttribute("LocalFirstThreeZonesActive") then
        workspace:SetAttribute("LocalFirstThreeZonesActive", true)
        watchChildren(workspace, function(lobby)
            if lobby.Name ~= "Lobby" then return end
            watchChildren(lobby, function(zones)
                if zones.Name ~= "TreeZones" then return end
                watchChildren(zones, function(zone)
                    if zone.Parent ~= zones or zone.Name:match("^Zone[123456789]$") then return end
                    if zone.Name:match("^Zone%d+$") then
                        local name = zone.Name
                        zone:Destroy()
                        print("[TreeZones] Removed locally", name)
                    end
                end)
            end)
        end)
    end
end
-- Restore the original speed on arrival, interruption or error.
local speedOwner, originalSpeed
local function restoreSpeed()
    if speedOwner and speedOwner.Parent and speedOwner.WalkSpeed == Config.WalkSpeed then
        speedOwner.WalkSpeed = originalSpeed
    end
    speedOwner = nil
end
__run.restoreSpeed = restoreSpeed
local paths = game:GetService("PathfindingService")
local route = 0
local function walkTo(goal, radius, allowed, inRange)
    local char = plr.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not root or not hum or not allowed() then return false end
    route = route + 1
    local ticket = route
    local function valid()
        return ticket == route and plr.Character == char and root.Parent == char
            and hum.Parent == char and hum.Health > 0 and not root.Anchored and allowed()
    end
    local function finish(ok)
        if ticket == route and root.Parent == char and hum.Parent == char then
            hum:MoveTo(root.Position)
        end
        return ok
    end
    local function near()
        if inRange then return inRange() end
        return (root.Position - goal).Magnitude <= radius
    end
    local function follow(pos, jump, tolerance)
        if not valid() then return false end
        local function reached()
            if near() then return true end
            local d = root.Position - pos
            return math.abs(d.Y) < 5 and d.X*d.X + d.Z*d.Z <= tolerance*tolerance
        end
        -- Skip the path origin before issuing any movement command.
        if not jump and reached() then return true end
        if jump then hum.Jump = true end
        hum:MoveTo(pos)
        local renew = os.clock() + 4
        local deadline = os.clock() + 7 + (pos - root.Position).Magnitude / math.max(hum.WalkSpeed, 1)
        local lastPosition, lastProgress = root.Position, os.clock()
        repeat
            if not valid() then return false end
            if reached() then return true end
            if os.clock() >= renew then
                hum:MoveTo(pos)
                renew = os.clock() + 4
            end
            if (root.Position - lastPosition).Magnitude >= 0.5 then
                lastPosition, lastProgress = root.Position, os.clock()
            elseif os.clock() - lastProgress >= (inRange and 1.5 or 3) then
                return false
            end
            task.wait()
        until os.clock() >= deadline
        return false
    end
    local function followPath(points)
        local jumpAction = Enum.PathWaypointAction.Jump
        local i = 1
        while i <= #points do
            if not valid() or near() then return end
            local point = points[i]
            local jump = point.Action == jumpAction
            -- Coalesce straight segments only. Preserve bends, slopes and jumps.
            if i > 1 and not jump then
                local start = points[i - 1].Position
                local first = point.Position - start
                if first.Magnitude > 0.01 then
                    local direction = first.Unit
                    while i < #points and points[i + 1].Action ~= jumpAction do
                        local delta = points[i + 1].Position - start
                        if delta:Dot(direction) <= (point.Position - start).Magnitude
                            or delta:Cross(direction).Magnitude > 0.35 then break end
                        i = i + 1
                        point = points[i]
                    end
                end
            end
            local tolerance = 1
            if i < #points and not jump and points[i + 1].Action ~= jumpAction then
                tolerance = 2
                if i > 1 then
                    local incoming = point.Position - points[i - 1].Position
                    local outgoing = points[i + 1].Position - point.Position
                    if incoming:Dot(outgoing) > 0.85 * incoming.Magnitude * outgoing.Magnitude then
                        tolerance = 3
                    end
                end
            end
            if not follow(point.Position, jump, tolerance) then return end
            i = i + 1
        end
    end
    local function followRoute()
        if Config.WalkSpeed > hum.WalkSpeed and hum.WalkSpeed > 0 and valid() and not near() then
            speedOwner, originalSpeed = hum, hum.WalkSpeed
            hum.WalkSpeed = Config.WalkSpeed
        end
        for attempt = 1, (inRange and 1 or 3) do
            if not valid() or near() then break end
            -- Approach the edge of a solid object from a walkable side.
            local delta = root.Position - goal
            local flat = Vector3.new(delta.X, 0, delta.Z)
            local side = flat.Magnitude > 0.1 and flat.Unit or Vector3.new(1, 0, 0)
            if attempt == 2 then side = Vector3.new(-side.Z, 0, side.X) end
            if attempt == 3 then side = Vector3.new(side.Z, 0, -side.X) end
            local dest = inRange and goal or goal + side * math.min(3, radius * 0.5)
            local path = paths:CreatePath({AgentCanJump = true, WaypointSpacing = 8})
            local ok = pcall(function() path:ComputeAsync(root.Position, dest) end)
            if not valid() then break end
            if ok and path.Status == Enum.PathStatus.Success then
                followPath(path:GetWaypoints())
            else
                follow(dest, false, 1)
            end
        end
        return valid() and near()
    end
    restoreSpeed()
    local ok, arrived = pcall(followRoute)
    if ticket == route then restoreSpeed() end
    if not ok then warn("[Walk] Route interrupted", arrived) end
    return finish(ok and arrived)
end

-- Aim at ground beside the trunk, even when the model pivot is high up.
local function walkToTree(tree, part, root, allowed)
    local trunk = tree:FindFirstChild("Trunk", true)
    if not trunk or not trunk:IsA("BasePart") then trunk = part end
    local center = trunk.Position
    local function closeEnough()
        local d = root.Position - trunk.Position
        return d.X*d.X + d.Z*d.Z <= Config.ChopRange * Config.ChopRange
    end
    if not allowed() then return false end
    if closeEnough() then return true end
    local delta = root.Position - center
    local flat = Vector3.new(delta.X, 0, delta.Z)
    local front = flat.Magnitude > 0.1 and flat.Unit or Vector3.new(1, 0, 0)
    local side = Vector3.new(-front.Z, 0, front.X)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = {tree, root.Parent}
    params.RespectCanCollide = true
    local function ready()
        return allowed() and trunk.Parent and tree:GetAttribute("State") == "Standing"
    end
    for _, direction in ipairs({front, side, -side, -front}) do
        if not ready() then return false end
        if closeEnough() then return true end
        local spot = center + direction * math.min(Config.TreeOffset, Config.ChopRange)
        local floor = workspace:Raycast(spot + Vector3.new(0, 5, 0), Vector3.new(0, -100, 0), params)
        if floor and floor.Normal.Y > 0.5 then
            -- This point already includes the offset. Don't add the generic approach offset.
            if walkTo(floor.Position, Config.ChopRange, ready, closeEnough) then return true end
        end
    end
    return ready() and closeEnough()
end

-- Trade only after the game has cleared the tutorial.
local tradeEnv = type(getgenv) == "function" and getgenv() or _G
local previous = tradeEnv.EggHubTrade
local function retryDelay()
    return math.random(Config.TradeRetrySeconds[1], Config.TradeRetrySeconds[2])
end
local reuse = Config.AutoTrade and previous and previous.requestVersion == 22 and previous.player == plr
    and previous.configuredMinimum == Config.MinimumPoints
    and previous.username == Config.MainUsername and previous.connection
    and previous.connection.Connected and previous.remote
    and previous.remote:IsDescendantOf(game)
if not reuse and previous and previous.connection then previous.connection:Disconnect() end
if not reuse and previous and previous.pointsListener then previous.pointsListener:Disconnect() end
if not reuse and previous and previous.gateListeners then
    for _, listener in ipairs(previous.gateListeners) do listener:Disconnect() end
end
local session = reuse and previous or {player = plr, username = Config.MainUsername}
session.teleportToMain = Config.TeleportToMain
session.requestVersion = 22
session.configuredMinimum = Config.MinimumPoints
session.minimumPoints = math.max(21, tonumber(Config.MinimumPoints) or 500)
session.alreadyTraded = Config.AlreadyTraded
tradeEnv.EggHubTrade = session
stage("Trade session initialized")

local function tutorialClear()
    return plr:GetAttribute("ClientLoaded") == true
        and plr:GetAttribute("TutorialStep") == nil
        and not plr:GetAttribute("LocalTutorialRunning")
        and (not session.lastStep or session.lastStep == "Train")
end

local function startTrade(ticket)
    local function eligible()
        return tradeEnv.EggHubTrade == session and Config.AutoTrade == true
            and session.ticket == ticket and tutorialClear()
    end
    if not eligible() or leavingServer() then return end
    local players = game:GetService("Players")
    local loadedAt = os.clock()
    local eggGame = game:GetService("ReplicatedStorage"):WaitForChild("EggGame", 15)
    local remotes = eggGame and eggGame:WaitForChild("Remotes", 15)
    local trade = remotes and remotes:WaitForChild("Trade", 15)
    if not trade then
        if eligible() then
            warn("[Trade] Remote missing, retrying shortly")
            task.delay(Config.TutorialRetrySeconds, function() startTrade(ticket) end)
        end
        return
    end
    local mainId
    while eligible() and not mainId do
        for _, player in ipairs(players:GetPlayers()) do
            if player.Name:lower() == Config.MainUsername:lower() then
                mainId = player.UserId
                break
            end
        end
        if not mainId then
            if not session.waitingForMain then
                session.waitingForMain = true
                warn("[Trade] Waiting for @" .. Config.MainUsername .. " in this server")
            end
            task.wait(retryDelay())
        end
    end
    if not mainId then return end
    local receiver = plr.UserId == mainId
    if receiver then
        print("[Trade] Receiver handled by the private main script")
        return
    end
    local function active()
        return eligible()
            and (plr.UserId == mainId) == receiver
            and (plr.Name:lower() == Config.MainUsername:lower()) == receiver
    end
    if not active() then warn("[Trade] Role mismatch or replaced session") return end
    local statusKey = "LocalTradeTo_" .. tostring(mainId)
    -- Each account pair has its own marker, so simultaneous trades cannot
    -- overwrite another sender's history. Both clients record completion.
    local function marker(senderId)
        return "EggTrade_" .. tostring(mainId) .. "_" .. tostring(senderId) .. ".txt"
    end
    local function alreadyTraded(senderId)
        if session.alreadyTraded[senderId] or plr:GetAttribute("EggTradeDone_" .. senderId .. "_" .. mainId) then
            return true
        end
        local ok, exists = pcall(isfile, marker(senderId))
        if not ok or type(exists) ~= "boolean" or type(writefile) ~= "function" then
            warn("[Trade] Cannot check persistent history, skipping this trade")
            return true
        end
        return exists
    end
    local function recordTrade(senderId)
        plr:SetAttribute("EggTradeDone_" .. senderId .. "_" .. mainId, true)
        local ok, err = pcall(function()
            local path = marker(senderId)
            writefile(path, "complete")
            assert(isfile(path), "record missing after write")
        end)
        if not ok then warn("[Trade] Saved for this session only", err) end
    end
    if not receiver and plr:GetAttribute(statusKey)=="complete" then
        hopAfterTrade()
        return
    end
    if not receiver and (plr:GetAttribute(statusKey) or alreadyTraded(plr.UserId)) then
        print("[Trade] Already confirmed or completed, skipping request")
        return
    end
    session.remote = trade
    local current
    local retryPending = false
    local function scheduleRetry()
        if receiver or retryPending or leavingServer() or not active() or plr:GetAttribute(statusKey) then return end
        retryPending = true
        local delay = retryDelay()
        task.delay(delay, function()
            retryPending = false
            if not active() or plr:GetAttribute(statusKey) then return end
            if current and current.preparing then return end
            session.request()
        end)
    end
    local function stopWaitingForPoints()
        if session.pointsListener then
            session.pointsListener:Disconnect()
            session.pointsListener = nil
        end
    end
    local function enoughPoints()
        if leavingServer() then return false end
        local points = tonumber(plr:GetAttribute("TimePoints"))
        if points and points >= session.minimumPoints then
            stopWaitingForPoints()
            return true
        end
        if session.pointsListener then return false end
        print("[Trade] Waiting for points", points or "not loaded", "minimum", session.minimumPoints)
        session.pointsListener = __run.connect(plr:GetAttributeChangedSignal("TimePoints"), function()
            if not session.pointsListener then return end
            if not active() or session.stopped or plr:GetAttribute(statusKey) then
                stopWaitingForPoints()
                return
            end
            local balance = tonumber(plr:GetAttribute("TimePoints"))
            if not balance or balance < session.minimumPoints then return end
            stopWaitingForPoints()
            if not retryPending and not (current and current.preparing) then
                session.request()
            end
        end)
        return false
    end
    local function valid(deal)
        return active() and current == deal and players:GetPlayerByUserId(deal.id) == deal.player
            and deal.id ~= plr.UserId and (receiver or deal.id == mainId)
    end
    session.hasPendingTrade = function()
        return current and valid(current) and (current.preparing or os.clock() < current.expires)
    end
    -- A successful sale may replicate the balance before or after "closed".
    -- Only a confirmed full-points offer to this main arms the backup.
    local pending
    local function settle(deal,source)
        if deal.settled or not deal.preparing or deal.id~=mainId or not deal.player
            or deal.player.Name:lower()~=Config.MainUsername:lower() or receiver then return end
        deal.settled=true
        pending=nil
        current=nil
        session.inTrade=false
        session.pauseUntil=nil
        plr:SetAttribute(statusKey,"complete")
        plr:SetAttribute("KadTradeResult",source)
        print("[Trade] Settled",source)
        hopAfterTrade()
        recordTrade(plr.UserId)
        stopWaitingForPoints()
        if session.connection then session.connection:Disconnect() end
    end
    local function checkBalance()
        local deal=pending
        if not deal or deal.settled or __run.closed or tradeEnv.EggHubTrade~=session
            or os.clock()>deal.untilTime or game.JobId~=deal.origin then return end
        local now=tonumber(plr:GetAttribute("TimePoints"))
        if now and now>=0 and deal.before and deal.offered and deal.offered>=session.minimumPoints
            and deal.before>=deal.offered and deal.before-now>=deal.offered-1 then
            settle(deal,"Confirmed offer | "..deal.before.." -> "..now)
        end
    end
    if not receiver then
        __run.connect(plr:GetAttributeChangedSignal("TimePoints"),checkBalance)
    end
    session.connection = __run.connect(trade.OnClientEvent, function(action, data)
        if not active() then return end
        if receiver and not current then
            print("[Trade] Incoming event", tostring(action), typeof(data), tostring(data))
        end
        if action == "complete" or action == "closed" then
            if not receiver then
                local deal=current or pending
                local partner=type(data)=="table" and (data.partnerId or data.PartnerId or data.partnerUserId or data.PartnerUserId or tonumber(data.partner))
                if partner and tonumber(partner)~=mainId then return end
                if action=="complete" and deal and deal.preparing then
                    settle(deal,"Game confirmed trade")
                    return
                end
                checkBalance()
            end
            if not current then return end
            local finished = current
            current = nil
            session.inTrade = false
            session.pauseUntil = nil
            print("[Trade]", action)
            if receiver and action=="complete" and finished.preparing then recordTrade(finished.id) end
            if not receiver then
                if action=="closed" and plr:GetAttribute(statusKey)=="confirmSent" then plr:SetAttribute(statusKey,nil) end
                if plr:GetAttribute(statusKey) then
                    stopWaitingForPoints()
                    session.connection:Disconnect()
                else
                    scheduleRetry()
                end
            end
            return
        end
        if action == "requested" then
            if not receiver then return end
            -- Once answered, wait for state/closed before considering a new partner.
            if current and current.open then
                if current.preparing or os.clock() < current.expires then return end
                current = nil
            end
            -- A newer invite invalidates an earlier, still unsent answer.
            current = nil
            local raw = data
            if typeof(data) == "Instance" and data:IsA("Player") then
                raw = data.UserId
            elseif type(data) == "table" then
                raw = data.senderId or data.SenderId or data.senderUserId or data.SenderUserId
            end
            local id = tonumber(raw)
            local sender = id and players:GetPlayerByUserId(id)
            if not sender or id == plr.UserId then
                warn("[Trade] Request has no verified sender in this server", tostring(raw))
                return
            end
            print("[Trade] Request from @" .. sender.Name, id)
            if alreadyTraded(id) then
                print("[Trade] Skipping previously traded sender", id)
                return
            end
            local deal = {id = id, player = sender, expires = os.clock() + 7}
            current = deal
            session.pauseUntil = os.clock() + 4
            task.delay(0.25, function()
                if current ~= deal then return end
                if not valid(deal) or alreadyTraded(id) then
                    if current == deal then current = nil end
                    return
                end
                if not valid(deal) then return end
                deal.open = true
                deal.expires = os.clock() + 7 -- Receiver answer timeout stays fixed.
                print("[Trade] Sending answer", id, true)
                trade:FireServer("answer", id, true)
            end)
            return
        end
        local deal = current
        if not deal or not deal.open or not valid(deal) then return end
        if action == "state" and type(data) == "table" then
            local partner = data.partnerId or data.PartnerId or data.partnerUserId or data.PartnerUserId or tonumber(data.partner)
            if partner ~= nil and tonumber(partner) ~= deal.id then
                current = nil
                session.stopped = true
                session.inTrade = false
                session.pauseUntil = nil
                warn("[Trade] Unexpected partner, stopped")
                return
            end
            if not receiver then
                if tonumber(data.partner)~=mainId or deal.player.Name:lower()~=Config.MainUsername:lower() then
                    deal.ready=false
                    deal.matched=false
                    return
                end
                local mine=data.mine
                local function empty(items)
                    return type(items)=="table" and next(items)==nil
                end
                local expected=deal.fruitOffer
                if not expected then
                    if data.readyMine or data.readyTheirs or type(mine)~="table"
                        or tonumber(mine.points)~=0 or tonumber(mine.chocolate)~=0
                        or not empty(mine.pets) or not empty(mine.eggs) or not empty(mine.fruits) then return end
                    local points=tonumber(plr:GetAttribute("TimePoints"))
                    local chocolate=tonumber(plr:GetAttribute("Chocolate"))
                    local bag=plr:FindFirstChild("Backpack")
                    if not points or points<session.minimumPoints or not chocolate or not bag then return end
                    local fruits={}
                    for _,item in ipairs(bag:GetChildren()) do
                        if item.Name=="Sugarplum" or item.Name=="Jolly Chestnut" then
                            table.insert(fruits,item)
                        end
                    end
                    deal.preparing=true
                    session.inTrade=true
                    stopWaitingForPoints()
                    deal.offered=points
                    deal.fruitOffer={points=points,chocolate=chocolate,fruits=fruits,pets={},eggs={}}
                    print("[Trade] Offering",points,"points",chocolate,"chocolate",#fruits,"fruits")
                    trade:FireServer("offer",deal.fruitOffer)
                    return
                end
                -- Compare the server's Tool references with the original offer, even if points tick up.
                local matches=type(mine)=="table" and tonumber(mine.points)==expected.points
                    and tonumber(mine.chocolate)==expected.chocolate and empty(mine.pets)
                    and empty(mine.eggs) and type(mine.fruits)=="table"
                if matches then
                    local seen,count={},0
                    for _,row in pairs(mine.fruits) do
                        local tool=type(row)=="table" and row.Tool or row
                        if tool then seen[tool]=true end
                        count+=1
                    end
                    if count~=#expected.fruits then matches=false end
                    for _,item in ipairs(expected.fruits) do
                        if not seen[item] then matches=false end
                    end
                end
                if not matches then
                    local cancel=deal.ready
                    deal.matched=false
                    deal.ready=false
                    deal.revision=(deal.revision or 0)+1
                    plr:SetAttribute("KadTradeResult","Waiting for matching offer")
                    if cancel then trade:FireServer("ready",false,{points=0,chocolate=0}) end
                    return
                end
                if deal.matched then return end
                deal.matched=true
                local revision=deal.revision
                task.wait(1)
                if valid(deal) and deal.matched and revision==deal.revision then
                    deal.ready=true
                    trade:FireServer("ready",true,{points=expected.points,chocolate=expected.chocolate})
                end
                return
            end
            if deal.preparing then return end
            deal.preparing = true
            stopWaitingForPoints()
            session.inTrade = true
            task.wait(1)
            if valid(deal) then
                deal.ready = true
                trade:FireServer("ready",true,{points=0,chocolate=0})
            end
        elseif action == "ready" and deal.ready and not deal.confirming then
            if data==false or (type(data)=="table" and (data.ready==false or data.bothReady==false)) then return end
            deal.confirming = true
            local revision=deal.revision
            task.wait(1)
            if valid(deal) and deal.ready and revision==deal.revision and (receiver or deal.matched) then
                if not receiver then
                    deal.before=tonumber(plr:GetAttribute("TimePoints"))
                    deal.origin=game.JobId
                    deal.untilTime=os.clock()+15
                    pending=deal
                    plr:SetAttribute(statusKey,"confirmSent")
                    plr:SetAttribute("KadTradeResult","Confirm sent | watching "..tostring(deal.offered).." points")
                    task.delay(15,function()
                        if pending~=deal or deal.settled then return end
                        pending=nil
                        plr:SetAttribute("KadTradeResult","No matching deduction or completion")
                    end)
                end
                trade:FireServer("confirm", deal.id)
            else
                deal.confirming=false
            end
        end
    end)
    if receiver then
        print("[Trade] Receiver listening for requests")
    else
        local approachKey = "EggHubApproached_" .. tostring(mainId)
        function session.request()
            if leavingServer() then return end
            if pending and not current then scheduleRetry() return end
            if not active() or session.walking or session.inTrade or session.stopped or plr:GetAttribute(statusKey) then return end
            if alreadyTraded(plr.UserId) then
                session.connection:Disconnect()
                print("[Trade] Skipping sender with existing trade record")
                return
            end
            if not enoughPoints() then return end
            local main = players:GetPlayerByUserId(mainId)
            if not main or main.Name:lower() ~= Config.MainUsername:lower() then
                current = nil
                scheduleRetry()
                return
            end
            do
                local target = main.Character and main.Character:FindFirstChild("HumanoidRootPart")
                local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
                if not target or not root then
                    warn("[Trade] Waiting for both characters before requesting")
                    scheduleRetry()
                    return
                end
                -- Remember the first approach across retries, respawns and script reloads.
                local first = not plr:GetAttribute(approachKey)
                if first then plr:SetAttribute(approachKey, true) end
                local far = (root.Position - target.Position).Magnitude > 8
                if far and first and session.teleportToMain then
                    session.walking = true
                    print("[Trade] Teleporting once to @" .. main.Name)
                    root.CFrame = target.CFrame * CFrame.new(0, 0, 3)
                    task.wait(1)
                    session.walking = false
                elseif far then
                    session.walking = true
                    print("[Trade] Walking to @" .. main.Name)
                    local ok, arrived = pcall(walkTo, target.Position, 6, function()
                        return active() and not session.inTrade and not session.stopped
                            and not plr:GetAttribute(statusKey) and target.Parent == main.Character
                            and players:GetPlayerByUserId(mainId) == main
                    end)
                    session.walking = false
                    if not ok or not arrived then
                        scheduleRetry()
                        return
                    end
                end
                if not active() or session.inTrade then return end
                if not root.Parent or not target.Parent or root.Parent ~= plr.Character
                    or target.Parent ~= main.Character or (root.Position - target.Position).Magnitude > 8 then
                    warn("[Trade] Arrival unconfirmed, retrying later")
                    scheduleRetry()
                    return
                end
            end
            if not active() or session.stopped or plr:GetAttribute(statusKey)
                or (current and current.preparing) then return end
            if players:GetPlayerByUserId(mainId) ~= main then scheduleRetry() return end
            if alreadyTraded(plr.UserId) then return end
            if not enoughPoints() then
                session.pauseUntil = nil
                return
            end
            if leavingServer() or session.inTrade then return end
            local a=plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
            local b=main.Character and main.Character:FindFirstChild("HumanoidRootPart")
            if players:GetPlayerByUserId(mainId)~=main or not a or not b or (a.Position-b.Position).Magnitude>8 then
                scheduleRetry()
                return
            end
            print("[Trade] Direct request to", main.Name)
            current = {id = mainId, player = main, open = true, expires = os.clock() + Config.TradeRetrySeconds[2] + 2}
            trade:FireServer("request", mainId)
            scheduleRetry()
        end
        local due = loadedAt + math.random(Config.TradeStartSeconds[1], Config.TradeStartSeconds[2])
        local remaining = math.max(0, due - os.clock())
        print("[Trade] First request scheduled in", math.ceil(remaining), "seconds")
        task.delay(math.max(0, remaining), function()
            session.request()
        end)
    end
end

-- Cancel pending callbacks if a tutorial arrives late, even with AutoTutorial off.
if Config.AutoTrade and not reuse then
    session.gateListeners = {}
    local function updateGate()
        if tradeEnv.EggHubTrade ~= session then return end
        local step = plr:GetAttribute("TutorialStep")
        if step ~= nil then session.lastStep = step end
        if not tutorialClear() then
            session.ticket = nil
            if session.connection then session.connection:Disconnect() end
            if session.pointsListener then session.pointsListener:Disconnect() end
            session.connection, session.pointsListener, session.hasPendingTrade = nil, nil, nil
            session.inTrade, session.walking, session.pauseUntil = false, false, nil
            return
        end
        if session.ticket then return end
        local ticket = {}
        session.ticket = ticket
        -- Allow late replication on accounts joining without an active step.
        task.delay(session.lastStep == "Train" and 0 or 5, function()
            startTrade(ticket)
        end)
    end
    for _, key in ipairs({"ClientLoaded", "TutorialStep", "LocalTutorialRunning"}) do
        table.insert(session.gateListeners, __run.connect(plr:GetAttributeChangedSignal(key), updateGate))
    end
    updateGate()
end

local function tradeBusy()
    local live = tradeEnv.EggHubTrade
    return live and (live.walking or live.inTrade or (live.pauseUntil or 0) > os.clock()
        or (live.hasPendingTrade and live.hasPendingTrade()))
end
local function waitForTrade()
    while tradeBusy() do task.wait(0.25) end
end

local startupToken = {}
tradeEnv.EggHubStartup = startupToken
local startupDeadline = os.clock() + 60
local function startupReady()
    if plr:GetAttribute("ClientLoaded") ~= true then stage("Waiting for ClientLoaded") return false end
    local eggGame = game:GetService("ReplicatedStorage"):FindFirstChild("EggGame")
    if not eggGame or not eggGame:FindFirstChild("Remotes") then stage("Waiting for game remotes") return false end
    local plots = workspace:FindFirstChild("Plots")
    stage("Waiting for owned plot")
    if not plots then return false end
    for _, plot in ipairs(plots:GetChildren()) do
        if tostring(plot:GetAttribute("OwnerUserId")) == tostring(plr.UserId) then
            return true
        end
    end
    return false
end
while not startupReady() do
    if not plr.Parent or tradeEnv.EggHubStartup ~= startupToken then return end
    if os.clock() >= startupDeadline then
        warn("[Startup] Still waiting for client, remotes or plot")
        startupDeadline = math.huge
    end
    task.wait(0.5)
end
if tradeEnv.EggHubStartup ~= startupToken then return end

stage("Applying settings")
-- Send settings only once for this client, including on a non-tutorial join.
local settingsRemote = game:GetService("ReplicatedStorage").EggGame.Remotes:WaitForChild("Settings", 10)
local startupSettings = {
    {"LowGraphics", true},
    {"Music", false},
    {"Sounds", false},
    {"HideOthersPets", true},
    {"SmallPets", true},
}
if not settingsRemote then
    warn("Settings unavailable, skipping startup settings.")
elseif not plr:GetAttribute("LocalStartupSettingsSent") then
    plr:SetAttribute("LocalStartupSettingsSent", true)
    for _, setting in ipairs(startupSettings) do
        settingsRemote:FireServer(setting[1], setting[2])
        task.wait(0.2)
    end
    print("Startup settings sent once.")
end

local function getStep() return plr:GetAttribute("TutorialStep") end
local function ownedLogPosition()
    local plots = workspace:FindFirstChild("Plots")
    if not plots then return end
    for _, plot in ipairs(plots:GetChildren()) do
        if tostring(plot:GetAttribute("OwnerUserId")) == tostring(plr.UserId) then
            local base = plot:FindFirstChild("Base")
            local training = base and base:FindFirstChild("Training")
            local log = training and training:FindFirstChild("TrainingLog")
            if log and log:IsA("BasePart") then return log.Position end
            if log and log:IsA("Model") then return log:GetBoundingBox().Position end
        end
    end
end

-- Recheck activity after each wait so a trade or tutorial takes priority.
local idleToken = {}
tradeEnv.EggHubIdle = idleToken
local function canChopIdle()
    return tradeEnv.EggHubIdle == idleToken and plr.Parent and getStep() == nil and not leavingServer()
        and not plr:GetAttribute("LocalTutorialRunning") and not tradeBusy()
end

-- Only the idle worker uses the Drip list. Rebuild it at :00:10, :05:10, etc.
local dripTargets = {}
local scannedSlot, scannedZones
local pendingTrees = {}
local retryAfter = setmetatable({}, {__mode = "k"})
if tradeEnv.EggHubDripAdded then
    tradeEnv.EggHubDripAdded:Disconnect()
    tradeEnv.EggHubDripAdded = nil
end
local function containsDrip(value)
    return type(value) == "string" and value:lower():find("drip", 1, true) ~= nil
end

local function dripMarker(obj)
    if (obj:IsA("ParticleEmitter") or obj:IsA("Beam") or obj:IsA("Trail")) and not obj.Enabled then
        return false
    end
    if containsDrip(obj.Name) then return true end
    for _, tag in ipairs(obj:GetTags()) do
        if containsDrip(tag) then return true end
    end
    for key, value in pairs(obj:GetAttributes()) do
        if containsDrip(value) or (containsDrip(key) and value ~= false and value ~= 0
            and value ~= "" and tostring(value):lower() ~= "false") then return true end
    end
    if obj:IsA("StringValue") then return containsDrip(obj.Value) end
    return (obj:IsA("TextLabel") or obj:IsA("TextButton")) and containsDrip(obj.Text)
end

local function findDrip(tree)
    if dripMarker(tree) then return tree end
    for _, obj in ipairs(tree:GetDescendants()) do
        if dripMarker(obj) then return obj end
    end
end

local function dripEntry(tree, zone, n)
    if tree:GetAttribute("State") ~= "Standing" or tree:GetAttribute("Health") == 0 then return end
    local source = findDrip(tree)
    if source then
        return {tree = tree, source = source, zone = zone, rank = n}
    end
end

local function scanDripTrees(zones)
    local found = {}
    for n = 1, 9 do
        local zone = zones:FindFirstChild("Zone" .. n)
        local trees = zone and zone:FindFirstChild("Trees")
        if trees then
            for _, tree in ipairs(trees:GetChildren()) do
                local entry = dripEntry(tree, zone, n)
                if entry then table.insert(found, entry) end
            end
        end
    end
    return found
end

-- Catch newly loaded Drip effects between scheduled scans without polling every tree.
local function watchDripAdditions(zones)
    if scannedZones == zones then return end
    if tradeEnv.EggHubDripAdded then tradeEnv.EggHubDripAdded:Disconnect() end
    tradeEnv.EggHubDripAdded = __run.connect(zones.DescendantAdded, function(obj)
        if tradeEnv.EggHubIdle ~= idleToken then return end
        local tree = obj
        while tree and tree ~= zones do
            local folder = tree.Parent
            if folder and folder.Name == "Trees" and folder.Parent and folder.Parent.Parent == zones then
                local n = tonumber(folder.Parent.Name:match("^Zone([1-9])$"))
                if n and tree:GetAttribute("State") == "Standing" and tree:GetAttribute("Health") ~= 0
                    and (dripMarker(obj) or (obj == tree and findDrip(tree))) then
                    pendingTrees[tree] = n
                end
                return
            end
            tree = folder
        end
    end)
    scannedZones = zones
end

local function refreshDripTargets()
    if tradeEnv.EggHubIdle ~= idleToken or not plr.Parent or leavingServer() then return end
    local lobby = workspace:FindFirstChild("Lobby")
    local zones = lobby and lobby:FindFirstChild("TreeZones")
    local now = os.time()
    local delay = 300 - ((now - 10) % 300)
    scannedSlot = nil
    if now % 300 >= 10 then
        if zones then
            watchDripAdditions(zones)
            local ok, result = pcall(scanDripTrees, zones)
            if ok then
                dripTargets = result
                pendingTrees = {}
                scannedSlot = math.floor(now / 300)
                print("[Drip] Zones 1-9, standing matches", #result)
            else
                warn("[Drip] Scan failed", result)
                delay = math.min(delay, 10)
            end
        else
            delay = math.min(delay, 5)
        end
    end
    task.delay(delay, refreshDripTargets)
end

local function scanReady()
    local now = os.time()
    return now % 300 >= 10 and scannedSlot == math.floor(now / 300)
end

local function preferredDrip(zones, root)
    local hadTargets = #dripTargets > 0
    for tree, rank in pairs(pendingTrees) do
        local zone = zones:FindFirstChild("Zone" .. rank)
        if zone and tree.Parent and tree.Parent.Parent == zone then
            local added = dripEntry(tree, zone, rank)
            if added then
                for i = #dripTargets, 1, -1 do
                    if dripTargets[i].tree == tree then table.remove(dripTargets, i) end
                end
                table.insert(dripTargets, added)
            end
        end
        pendingTrees[tree] = nil
    end
    local best, bestPart, distance = nil, nil, math.huge
    for i = #dripTargets, 1, -1 do
        local item = dripTargets[i]
        local tree, source = item.tree, item.source
        if item.zone.Parent ~= zones or not tree:IsDescendantOf(item.zone)
            or tree:GetAttribute("State") ~= "Standing" or tree:GetAttribute("Health") == 0
            or (source ~= tree and not source:IsDescendantOf(tree)) or not dripMarker(source) then
            table.remove(dripTargets, i)
        elseif os.clock() >= (retryAfter[tree] or 0) then
            local part = tree:IsA("BasePart") and tree or (tree:IsA("Model") and tree.PrimaryPart)
                or tree:FindFirstChildWhichIsA("BasePart", true)
            if part then
                local d = (root.Position - part.Position).Magnitude
                if not best or item.rank < best.rank or (item.rank == best.rank and d < distance) then
                    best, bestPart, distance = item, part, d
                end
            end
        end
    end
    if best then return best.tree, bestPart, best end
    -- Confirm the last marked tree is gone before switching to ordinary trees.
    if hadTargets and #dripTargets == 0 then dripTargets = scanDripTrees(zones) end
end

local function pickIdleTree(root)
    local lobby = workspace:FindFirstChild("Lobby")
    local zones = lobby and lobby:FindFirstChild("TreeZones")
    if not zones or not scanReady() then return end
    if scannedZones ~= zones then
        dripTargets = scanDripTrees(zones)
        watchDripAdditions(zones)
    end
    local priority, targetPart, entry = preferredDrip(zones, root)
    if priority then return priority, targetPart, entry end
    -- Cooling down or waiting for a part still counts as pending Drip work.
    if #dripTargets > 0 or next(pendingTrees) then return end
    local choices = {1, 2, 3}
    while #choices > 0 do
        local n = table.remove(choices, math.random(#choices))
        local zone = zones:FindFirstChild("Zone" .. n)
        local trees = zone and zone:FindFirstChild("Trees")
        if trees then
            local available = {}
            for _, tree in ipairs(trees:GetChildren()) do
                if tree:GetAttribute("State") == "Standing" then
                    local part = tree:IsA("BasePart") and tree
                        or (tree:IsA("Model") and tree.PrimaryPart)
                        or tree:FindFirstChildWhichIsA("BasePart", true)
                    if part then table.insert(available, {tree, part}) end
                end
            end
            if #available > 0 then
                local pick = available[math.random(#available)]
                return pick[1], pick[2]
            end
        end
    end
end

if Config.IdleChop and plr.Name:lower() ~= Config.MainUsername:lower() then
    task.spawn(function()
        task.wait(5)
        refreshDripTargets()
        local function chopOne()
            local char = plr.Character
            local root = char and char:FindFirstChild("HumanoidRootPart")
            local backpack = plr:FindFirstChild("Backpack")
            local axe = char and (char:FindFirstChild("Axe") or (backpack and backpack:FindFirstChild("Axe")))
            if not root or root.Anchored or not axe or not axe:IsA("Tool") then return end
            local tree, part, entry = pickIdleTree(root)
            if not tree then return end
            if entry then print("[Drip] Prioritizing", entry.zone.Name, tree.Name) end
            local function ready()
                if not scanReady() then return false end
                if not entry and (#dripTargets > 0 or next(pendingTrees)) then return false end
                if entry and (tree:GetAttribute("Health") == 0 or
                    (entry.source ~= tree and not entry.source:IsDescendantOf(tree))
                    or not dripMarker(entry.source)) then return false end
                return canChopIdle() and plr.Character == char and root.Parent == char
                    and not root.Anchored and tree:IsDescendantOf(workspace) and part.Parent
                    and tree:GetAttribute("State") == "Standing"
            end
            if not ready() then return end
            if not walkToTree(tree, part, root, ready) then
                if entry and ready() then retryAfter[tree] = os.clock() + 15 end
                return
            end
            task.wait(0.5)
            if not ready() then return end
            if axe.Parent == backpack then
                axe.Parent = char
                task.wait(0.5)
            end
            for hit = 1, 15 do
                if not ready() or axe.Parent ~= char then break end
                axe:Activate()
                task.wait(1.2)
            end
        end
        while tradeEnv.EggHubIdle == idleToken and plr.Parent do
            if canChopIdle() then
                local ok, err = pcall(chopOne)
                if not ok then warn("[Idle] Chop interrupted", err) end
            end
            task.wait(2)
        end
    end)
end
if tradeEnv.EggHubStepListener then tradeEnv.EggHubStepListener:Disconnect() end
plr:SetAttribute("LocalTutorialRunning", nil)
if __run.onReady then __run.onReady() end
if not Config.AutoTutorial then return end

local function ownsTutorial()
    return tradeEnv.EggHubStartup == startupToken and plr.Parent ~= nil
end

-- Reacquire character, plot and prompts on every attempt.
local function runStep(step, attempt, progress)
local char = plr.Character
local hrp = char and char:FindFirstChild("HumanoidRootPart")
if not hrp then return end
local function stillCurrent()
    return ownsTutorial() and getStep() == step and plr.Character == char and hrp.Parent == char
        and not tradeBusy()
end
if not stillCurrent() then return end
local Remotes = game:GetService("ReplicatedStorage").EggGame.Remotes
local VIM = game:GetService("VirtualInputManager")
local camera = workspace.CurrentCamera

local function wait(sec) task.wait(sec) end


-- Helper: Auto-detect your plot
local function getMyPlot()
    for _, p in ipairs(workspace.Plots:GetChildren()) do
        if tostring(p:GetAttribute("OwnerUserId")) == tostring(plr.UserId) then
            return p
        end
    end
    return nil
end

local function approach(pos, radius)
    local step = getStep()
    waitForTrade()
    return walkTo(pos, radius or 6, function()
        return ownsTutorial() and plr.Character == char and getStep() == step and not tradeBusy()
    end)
end

-- Only the assigned tutorial tree and the owned incubator use this shortcut.
local function teleportOnce(model, center, offset)
    if progress.approached or not stillCurrent() or hrp.Anchored then return end
    local delta = hrp.Position - center
    local flat = Vector3.new(delta.X, 0, delta.Z)
    if flat.Magnitude <= offset + 1 and math.abs(delta.Y) <= 6 then
        progress.approached = true
        return
    end
    local front = flat.Magnitude > 0.1 and flat.Unit or Vector3.new(1, 0, 0)
    local side = Vector3.new(-front.Z, 0, front.X)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = {model, char}
    params.RespectCanCollide = true
    for _, dir in ipairs({front, side, -side, -front}) do
        local spot = center + dir * offset
        local floor = workspace:Raycast(spot + Vector3.new(0, 5, 0), Vector3.new(0, -100, 0), params)
        if floor and floor.Normal.Y > 0.5 then
            local hum = char:FindFirstChildOfClass("Humanoid")
            local height = math.max(3, hrp.Size.Y / 2 + (hum and hum.HipHeight or 0))
            local pos = floor.Position + Vector3.new(0, height, 0)
            progress.approached = true
            hrp.CFrame = CFrame.lookAt(pos, pos - dir)
            wait(0.5)
            return
        end
    end
end

local function retrySlotTwo(item)
    if attempt < 2 or not stillCurrent() or os.clock() < progress.equipAt then return end
    local tool = char:FindFirstChildOfClass("Tool")
    if tool and tool.Name:lower():find(item, 1, true) then return end
    if game:GetService("UserInputService"):GetFocusedTextBox() then return end
    progress.equipAt = os.clock() + Config.TutorialEquipDelay
    print("[Tutorial] Trying slot 2 for", step)
    VIM:SendKeyEvent(true, Enum.KeyCode.Two, false, game)
    __run.release = function() VIM:SendKeyEvent(false, Enum.KeyCode.Two, false, game) end
    wait(0.15)
    VIM:SendKeyEvent(false, Enum.KeyCode.Two, false, game)
    __run.release = nil
    wait(0.75)
end

-- Helper: Press E Virtually
local function pressE(holdDuration)
    waitForTrade()
    -- Emulator input and proximity prompts need time to register after moving.
    wait(2)
    if not stillCurrent() then return false end
    local emulatorHold = math.max((holdDuration or 0) + 1.5, 5)
    VIM:SendKeyEvent(true, Enum.KeyCode.E, false, game)
    __run.release = function() VIM:SendKeyEvent(false, Enum.KeyCode.E, false, game) end
    wait(emulatorHold)
    VIM:SendKeyEvent(false, Enum.KeyCode.E, false, game)
    __run.release = nil
    wait(2.5)
end

-- Trigger a specific proximity prompt directly. Hold extra long on emulators.
local function holdPrompt(prompt)
    waitForTrade()
    if not prompt or not prompt:IsA("ProximityPrompt") or not prompt.Enabled then
        return false
    end
    local source = prompt.Parent
    if not source then return false end
    local pos = source:IsA("Attachment") and source.WorldPosition
        or (source:IsA("BasePart") and source.Position)
        or (source:IsA("Model") and source:GetPivot().Position)
    if not pos or not approach(pos, math.min(6, prompt.MaxActivationDistance)) then return false end
    wait(2)
    if not stillCurrent() or not prompt.Parent or not prompt.Enabled
        or (hrp.Position - pos).Magnitude > prompt.MaxActivationDistance then return false end
    if attempt % 2 == 0 and prompt.KeyboardKeyCode == Enum.KeyCode.E then
        print("[Tutorial] Retrying with E")
        pressE(prompt.HoldDuration)
    else
        prompt:InputHoldBegin()
        __run.release = function() prompt:InputHoldEnd() end
        wait(math.max(prompt.HoldDuration + 2, 5))
        if prompt.Parent then prompt:InputHoldEnd() end
        __run.release = nil
        wait(2)
    end
    return true
end

-- Helper: Center Screen Click
local function centerClick(targetPos, approachOffset)
    local offset = approachOffset or Vector3.new(0, 0, 5)
    if not approach(targetPos + Vector3.new(offset.X, 0, offset.Z), 4) then return false end
    
    if not stillCurrent() then return false end
    camera.CFrame = CFrame.lookAt(camera.CFrame.Position, targetPos)
    
    -- Click center
    local viewport = camera.ViewportSize
    local cx, cy = viewport.X / 2, viewport.Y / 2
    
    VIM:SendMouseButtonEvent(cx, cy, 0, true, game, 1)
    __run.release = function() VIM:SendMouseButtonEvent(cx, cy, 0, false, game, 1) end
    wait(0.2)
    VIM:SendMouseButtonEvent(cx, cy, 0, false, game, 1)
    __run.release = nil
    wait(2)
end


local myPlot = getMyPlot()
if not myPlot then print("❌ Plot not found") return end
print("✅ Plot:", myPlot.Name)

local knownSteps = {
    Chop = true, Apple = true, CollectApple = true, Home = true, Feed = true,
    Take = true, TakeEgg = true, PlaceEgg = true, Hatch = true,
    PlacePet = true, Upgrade = true, Train = true,
}

local function waitForStepChange(previous, timeout)
    local deadline = os.clock() + timeout
    repeat
        local current = getStep()
        if current ~= previous then return current, true end
        task.wait(0.25)
    until os.clock() >= deadline
    return getStep(), false
end

-- The guide target is specific to this player's tutorial. A spawned apple can
-- already be waiting even while TutorialStep still reports "Chop".
local function getMarkedApple()
    local mark = workspace:FindFirstChild("GuideMark", true)
    local target = mark and mark.Adornee
    if target and target:IsDescendantOf(workspace.GroundFruits)
        and target.Name:lower():find("apple") then
        return target
    end
    return nil
end

local function collectMarkedApple()
    local apple = getMarkedApple()
    if not apple then return false end
    local pos = apple:IsA("BasePart") and apple.Position or apple:GetBoundingBox().Position
    print("Marked tutorial apple:", apple:GetFullName())
    if (hrp.Position - pos).Magnitude > 8 then
        if not approach(pos) then return false end
        wait(1.5)
    end

    local stepBefore = getStep()
    local prompt = apple:FindFirstChildWhichIsA("ProximityPrompt", true)
    if not stillCurrent() then return false end
    print("  Collecting apple...", attempt)
    if not prompt then
        if attempt % 2 ~= 0 or (hrp.Position - pos).Magnitude > 6 then return false end
        pressE()
    elseif not holdPrompt(prompt) then
        return false
    end
    if getStep() ~= stepBefore or not apple:IsDescendantOf(workspace) then
        print("✅ Apple pickup confirmed")
        local nextPosition = Vector3.new(85.427315, 3.096320, -7.482294)
        if not approach(nextPosition, 5) then
            warn("Could not walk to the step 3 position.")
            return false
        end
        print("✅ Arrived at step 3 position")
        return true
    end
    return false
end

local function goToTrainingLog()
    waitForTrade()
    local pos = ownedLogPosition()
    if not pos then
        warn("TrainingLog not found on the player's plot.")
        return false
    end
    if not approach(pos, 6) then
        warn("Could not walk to TrainingLog.")
        return false
    end
    print("✅ Arrived at TrainingLog")
    return true
end

if not knownSteps[step] then
    warn("[Tutorial] Waiting for a recognized step", step)
    return
end

-- ==========================================
-- 1. CHOP
-- ==========================================
if step == "Chop" then
    print("\n=== STEP: Chop / Collect Marked Apple ===")
    if getMarkedApple() then
        collectMarkedApple()
    else
        local lobby = workspace:FindFirstChild("Lobby")
        local zones = lobby and lobby:FindFirstChild("TreeZones")
        local zone = zones and zones:FindFirstChild("Zone1")
        local trees = zone and zone:FindFirstChild("Trees")
        local tutorialTree = plr:GetAttribute("TutorialTree")
        local tree, closest = nil, math.huge
        for _, candidate in ipairs(trees and trees:GetChildren() or {}) do
            local part = (candidate:IsA("BasePart") and candidate) or candidate.PrimaryPart or candidate:FindFirstChildWhichIsA("BasePart")
            if candidate:GetAttribute("State") == "Standing" and part then
                local distance = typeof(tutorialTree) == "Vector3"
                    and (part.Position - tutorialTree).Magnitude or 0
                if distance < closest then tree, closest = candidate, distance end
            end
        end
        if tree then
            local tPart = (tree:IsA("BasePart") and tree) or tree.PrimaryPart or tree:FindFirstChildWhichIsA("BasePart")
            local function canApproachTree()
                return stillCurrent() and getStep() == "Chop"
                    and tree:IsDescendantOf(workspace) and tPart.Parent
            end
            if typeof(tutorialTree) == "Vector3" and canApproachTree() then
                local trunk = tree:FindFirstChild("Trunk", true)
                local center = trunk and trunk:IsA("BasePart") and trunk.Position or tPart.Position
                teleportOnce(tree, center, math.min(Config.TreeOffset, Config.ChopRange))
            end
            if getMarkedApple() and stillCurrent() then return collectMarkedApple() end
            if walkToTree(tree, tPart, hrp, canApproachTree) then
                local axe = plr.Backpack:FindFirstChild("Axe")
                if axe then axe.Parent = char; wait(0.5) end
                local hits = 0
                local stopAt = os.clock() + Config.TutorialRetrySeconds
                while tree:GetAttribute("State") == "Standing" and stillCurrent() and hits < 15 and os.clock() < stopAt do
                    if getMarkedApple() then
                        return collectMarkedApple()
                    end
                    hits += 1
                    print("  Swinging Axe... (" .. hits .. ")")
                    if char:FindFirstChild("Axe") then char.Axe:Activate() end
                    wait(1.2)
                end
                if stillCurrent() and getMarkedApple() then collectMarkedApple() end
            end
        else
            warn("No standing tutorial tree or marked apple found.")
        end
    end
    wait(1)

-- ==========================================
-- 2. APPLE
-- ==========================================
elseif step == "Apple" or step == "CollectApple" then
    print("\n=== STEP: Collect Apple ===")
    if not collectMarkedApple() then warn("Marked tutorial apple not found.") end
    wait(1)

-- ==========================================
-- 3. HOME: enter the base on this player's plot
-- ==========================================
elseif step == "Home" then
    print("\n=== STEP: Go Home ===")
    local base = myPlot:FindFirstChild("Base")
    if base then
        local basePosition = base:IsA("BasePart") and base.Position or base:GetPivot().Position
        if approach(basePosition) then
            print("  Arrived at owned base:", base:GetFullName())
        end
    else
        warn("Base not found on owned plot " .. myPlot.Name)
    end

-- ==========================================
-- 4. FEED
-- ==========================================
elseif step == "Feed" then
    print("\n=== STEP: Feed Incubator ===")
    
    local incubator = myPlot:FindFirstChild("Incubator1", true)
    if incubator then
        local primary = (incubator:IsA("BasePart") and incubator) or incubator.PrimaryPart or incubator:FindFirstChildWhichIsA("BasePart")
        if primary then teleportOnce(incubator, primary.Position, 4) end
        retrySlotTwo("apple")
        if not stillCurrent() then return end
        local feedPrompt
        for _, item in ipairs(incubator:GetDescendants()) do
            if item:IsA("ProximityPrompt") and item.Enabled
                and item.ActionText:lower():find("feed") then
                feedPrompt = item
                break
            end
        end
        print("  Feeding incubator...")
        if not holdPrompt(feedPrompt) and primary and getStep() == step and approach(primary.Position, 5) then pressE() end
    end
    wait(1)

-- ==========================================
-- 4. TAKE
-- ==========================================
elseif step == "Take" or step == "TakeEgg" then
    print("\n=== STEP: Take Egg ===")
    
    local incubator = myPlot:FindFirstChild("Incubator1", true)
    if incubator then
        local primary = (incubator:IsA("BasePart") and incubator) or incubator.PrimaryPart or incubator:FindFirstChildWhichIsA("BasePart")
        local eggPrompt = incubator:FindFirstChild("EggPrompt", true)
        print("  Taking egg...")
        if not holdPrompt(eggPrompt) and primary and getStep() == step and approach(primary.Position, 5) then pressE() end
    end
    wait(1)

-- ==========================================
-- 5. PLACE EGG
-- ==========================================
elseif step == "PlaceEgg" then
    print("\n=== STEP: Place Egg ===")
    
    local plate = myPlot:FindFirstChild("Plate")
    if plate then
        local plateCFrame = plate.CFrame
        local plateSize = plate.Size
        
        -- Put egg in hotbar
        Remotes.Inventory:FireServer("layout", {
            Slots = {"tool|Axe", "egg|Orchard|Normal|0", "", "", ""},
            Sort = {}
        })
        wait(0.5)
        
        retrySlotTwo("egg")
        if not stillCurrent() then return end
        -- Use the actual Plate surface. A raycast that excludes myPlot can
        -- hit the ground below the plate and place outside the egg row.
        for col = 1, 4 do
            if getStep() ~= "PlaceEgg" then break end
            local localX = (col - 0.5) * (plateSize.X / 4) - (plateSize.X / 2)
            local localZ = (2 - 0.5) * (plateSize.Z / 3) - (plateSize.Z / 2)
            local target = (plateCFrame * CFrame.new(localX, plateSize.Y/2 + 0.1, localZ)).Position
            print("  Trying egg cell R2-C" .. col)
            centerClick(target, plateCFrame:VectorToWorldSpace(Vector3.new(0, 4, 5)))
            local nextStep, advanced = waitForStepChange("PlaceEgg", 3)
            if advanced then
                print("✅ Egg placement confirmed:", tostring(nextStep))
                break
            end
        end
    end
    wait(1)

-- ==========================================
-- 6. HATCH / PLACE PET
-- ==========================================
elseif step == "Hatch" then
    print("\n=== STEP: Hatch Egg ===")
    local eggs = myPlot:FindFirstChild("Eggs")
    local readyEgg, hatchPrompt
    if eggs then
        for _, egg in ipairs(eggs:GetChildren()) do
            local owner = egg:GetAttribute("OwnerUserId")
            local prompt = egg:FindFirstChild("HatchPrompt", true)
            if tostring(owner) == tostring(plr.UserId)
                and egg:GetAttribute("Ready") == true
                and prompt and prompt.Enabled then
                readyEgg, hatchPrompt = egg, prompt
                break
            end
        end
    end
    if readyEgg then
        print("  Ready egg:", readyEgg:GetFullName())
        holdPrompt(hatchPrompt)
    else
        warn("No ready, enabled HatchPrompt found on an egg owned by this player.")
    end

elseif step == "PlacePet" then
    print("\n=== STEP: Place Pet ===")
    
    local plate = myPlot:FindFirstChild("Plate")
    if plate then
        local plateCFrame = plate.CFrame
        local plateSize = plate.Size
        
        -- R3-C1
        local localX = (1 - 0.5) * (plateSize.X / 4) - (plateSize.X / 2)
        local localZ = (3 - 0.5) * (plateSize.Z / 3) - (plateSize.Z / 2)
        local groundPos = (plateCFrame * CFrame.new(localX, plateSize.Y/2 + 0.1, localZ)).Position
        
        -- Equip pet
        print("  Firing EquipBestPets...")
        Remotes.EquipBestPets:FireServer()
        wait(1)
        
        print("  Clicking center screen to place pet...")
        centerClick(groundPos)
    end
    wait(1)

-- ==========================================
-- 7. UPGRADE & FINISH
-- ==========================================
elseif step == "Upgrade" then
    print("\n=== STEP: Upgrade ===")
    
    print("  Firing TrainUpgrade...")
    Remotes.TrainUpgrade:FireServer()
    wait(2)

elseif step == "Train" then
    print("\n=== STEP: Training Log ===")
    goToTrainingLog()
end

end

-- Only one attempt may run at a time. Wake on late tutorial steps and respawns.
local running = false
local function resumeTutorial()
    if running or not ownsTutorial() or getStep() == nil then return end
    running = true
    plr:SetAttribute("LocalTutorialRunning", true)
    local last, attempt, progress = nil, 0, nil
    while ownsTutorial() and getStep() ~= nil do
        local step = getStep()
        if step ~= last then
            progress = {approached = false, equipAt = os.clock() + Config.TutorialEquipDelay}
        end
        attempt = step == last and attempt + 1 or 1
        last = step
        local due = os.clock() + Config.TutorialRetrySeconds
        print("[Tutorial]", step, "attempt", attempt)
        local ok, err = pcall(runStep, step, attempt, progress)
        if not ok then warn("[Tutorial] Attempt failed", step, err) end
        -- Allow time for server confirmation even after a long action.
        due = math.max(due, os.clock() + 1)
        while ownsTutorial() and getStep() == step and os.clock() < due do
            task.wait(0.25)
        end
    end
    running = false
    if ownsTutorial() then
        plr:SetAttribute("LocalTutorialRunning", nil)
        if last == "Train" then print("=== TUTORIAL COMPLETE ===") end
    end
end
local observed = getStep()
tradeEnv.EggHubStepListener = __run.connect(plr:GetAttributeChangedSignal("TutorialStep"), function()
    print("[GAME STEP] Changed:", tostring(observed), "->", tostring(getStep()))
    observed = getStep()
    resumeTutorial()
end)
resumeTutorial()
end

-- Previous panels call this entry point with a newly allocated run.
-- New panels pass true after cleanup so this version creates its own run.
local function mount(handoff)
local url = "https://raw.githubusercontent.com/kenzylower/script_2026/refs/heads/main/kad_old.lua"
local player=waitForPlayer()
local pg = player:WaitForChild("PlayerGui")
local env = type(getgenv) == "function" and getgenv() or _G
-- A manual execution already has the requested source. Never call the old
-- panel's downloader here, since it could point to a different repository.
local previous = env.KadResetPanel
if not handoff and previous and previous.gui.Parent then
    local trade=env.EggHubTrade
    if trade and (trade.inTrade or (trade.hasPendingTrade and trade.hasPendingTrade())) then
        warn("[Kad] Finish trade before restarting")
        return
    end
end
if previous and previous.gui.Parent then previous.gui:Destroy() end
env.KadResetPanel=nil
for _,child in ipairs(pg:GetChildren()) do
    if child.Name=="KadResetPanel" and child:IsA("ScreenGui") then child:Destroy() end
end

local rgb = Color3.fromRGB
local function make(kind, parent, props)
    local obj = Instance.new(kind)
    for k,v in pairs(props) do obj[k] = v end
    obj.Parent = parent
    return obj
end
local gui = make("ScreenGui", pg, {
    Name="KadResetPanel", ResetOnSpawn=false, DisplayOrder=2147483647,
    ScreenInsets=Enum.ScreenInsets.CoreUISafeInsets
})
gui:SetAttribute("KadVersion",22)
gui:SetAttribute("KadStage","Preparing panel")
local panel = make("Frame", gui, {
    Position=UDim2.fromOffset(2,2), BackgroundColor3=rgb(12,20,34), BorderSizePixel=0
})
local mint = rgb(39,231,203)
local function round(obj)
    make("UICorner",obj,{CornerRadius=UDim.new(0,5)})
end
round(panel)
local outline=make("UIStroke",panel,{Thickness=1.5,Color=mint})
local function label(text,x,y,w,h,color,button)
    return make(button and "TextButton" or "TextLabel",panel,{
        Name=text, Text=text, Position=UDim2.fromScale(x,y), Size=UDim2.fromScale(w,h),
        TextColor3=color, BackgroundTransparency=button and 0 or 1,
        BackgroundColor3=mint, BorderSizePixel=0, TextScaled=true,
        Font=Enum.Font.GothamBold
    })
end
local reset = label("RESET",.016,.06,.47,.88,rgb(6,31,37),true)
round(reset)
make("UIPadding",reset,{PaddingLeft=UDim.new(.06,0),PaddingRight=UDim.new(.06,0)})
local ptsTitle=label("PTS",.505,.09,.18,.34,rgb(199,219,238))
ptsTitle.Visible=Config.ShowPoints
local points = label("Points",.691,.035,.295,.44,mint)
local chocTitle=label("CHOCO",.5,.55,.2,.33,rgb(241,171,116))
chocTitle.Visible=Config.ShowPoints
local choco = label("Chocolate",.701,.52,.275,.42,rgb(255,222,190))
local errorText = label("Status",0,1.08,1,.65,rgb(255,192,173))
errorText.BackgroundTransparency=0
errorText.BackgroundColor3=rgb(57,23,34)
errorText.TextWrapped=true
errorText.Visible=false
round(errorText)
local testButton=label("TEST",0,1.09,.48,.68,rgb(255,255,255),true)
testButton.BackgroundColor3=rgb(34,89,163)
testButton.Visible=player.Name:lower()~=Config.MainUsername:lower()
round(testButton)
local result=label("Diagnostics",0,1.84,1,2.05,mint,true)
result.BackgroundColor3=rgb(11,25,44)
result.TextWrapped=true
result.Visible=false
round(result)
make("UITextSizeConstraint",result,{MaxTextSize=15})
local function layout()
    local s=gui.AbsoluteSize
    local compact=s.X<=400 or s.Y<=260
    panel.Size=UDim2.fromOffset(math.max(1,math.min(s.X-4,compact and 132 or 238)),
        math.max(1,math.min(s.Y-4,compact and 38 or 64)))
end
local lastStep
local white=false
local function update()
    points.Visible=Config.ShowPoints
    choco.Visible=Config.ShowPoints
    local step=player:GetAttribute("TutorialStep")
    lastStep=step or lastStep
    local done=player:GetAttribute("ClientLoaded")==true and step==nil
        and (lastStep==nil or lastStep=="Train")
    if white then
        points.TextColor3=done and rgb(12,33,53) or rgb(184,19,38)
    else
        points.TextColor3=done and rgb(255,225,76) or rgb(255,55,55)
    end
    points.Text=tostring(player:GetAttribute("TimePoints") or "...")
    choco.Text=tostring(player:GetAttribute("Chocolate") or "...")
end
local listeners={}
for _,key in ipairs({"TimePoints","Chocolate","ClientLoaded","TutorialStep"}) do
    table.insert(listeners,player:GetAttributeChangedSignal(key):Connect(update))
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
layout()
update()

local function newRun()
    local run={connections={},threads={},flags={},tasks=setmetatable({},{__index=task})}
    for _,key in ipairs({"LocalSnowWatcherActive","LocalFirstThreeZonesActive"}) do
        if not workspace:GetAttribute(key) then table.insert(run.flags,key) end
    end
    local function wrap(fn)
        return function(...)
            if run.closed then return end
            local co=coroutine.running()
            run.threads[co]=true
            local ok,msg=pcall(fn,...)
            run.threads[co]=nil
            if not ok and not run.closed then warn("[Kad] "..tostring(msg)) end
        end
    end
    function run.connect(signal,fn)
        assert(not run.closed,"Run ended")
        local c=signal:Connect(wrap(fn))
        run.connections[c]=true
        return c
    end
    function run.tasks.spawn(fn,...)
        if not run.closed then return task.spawn(wrap(fn),...) end
    end
    function run.tasks.defer(fn,...)
        if run.closed then return end
        local co=task.defer(wrap(fn),...)
        run.threads[co]=true
        return co
    end
    function run.tasks.delay(seconds,fn,...)
        if run.closed then return end
        local co=task.delay(seconds,wrap(fn),...)
        run.threads[co]=true
        return co
    end
    function run.stop()
        run.closed=true
        for c in pairs(run.connections) do c:Disconnect() end
        for co in pairs(run.threads) do pcall(task.cancel,co) end
        if run.release then pcall(run.release) end
        if run.restoreSpeed then pcall(run.restoreSpeed) end
        for _,key in ipairs(run.flags) do workspace:SetAttribute(key,nil) end
    end
    return run
end

local function disconnect(c)
    if c then pcall(function() c:Disconnect() end) end
end
local function clearOld()
    local old=env.KadManagedRun
    if old then old.stop() end
    env.KadManagedRun=nil
    env.EggHubStartup=nil
    env.EggHubIdle=nil
    local trade=env.EggHubTrade
    if trade then
        trade.stopped=true
        trade.ticket=nil
        disconnect(trade.connection)
        disconnect(trade.pointsListener)
        for _,c in pairs(trade.gateListeners or {}) do disconnect(c) end
        env.EggHubTrade=nil
    end
    local alerts=env.EggHubWorldFruitAlerts
    if alerts then
        for _,c in pairs(alerts.connections or {}) do disconnect(c) end
        env.EggHubWorldFruitAlerts=nil
    end
    for _,key in ipairs({"EggHubHarvest","EggHubDripAdded","EggHubStepListener"}) do
        disconnect(env[key])
        env[key]=nil
    end
    for _,key in ipairs({"WorldNoticeConnections","EggHubBannerWatch"}) do
        for _,c in pairs(env[key] or {}) do disconnect(c) end
        env[key]=nil
    end
    for _,name in ipairs({"LaunchPointsDisplay","LauncherReadinessMarkerV1"}) do
        local obj=pg:FindFirstChild(name)
        if obj then obj:Destroy() end
    end
    player:SetAttribute("LocalTutorialRunning",nil)
end
local busy=false
local serial=0
local function paintPanel(background,accent,fruit)
    white=fruit==true
    ptsTitle.TextColor3=white and rgb(34,57,76) or rgb(199,219,238)
    chocTitle.TextColor3=white and rgb(130,61,18) or rgb(241,171,116)
    choco.TextColor3=white and rgb(97,45,12) or rgb(255,222,190)
    update()
    panel.BackgroundColor3=background
    outline.Color=accent
    reset.BackgroundColor3=accent
end
-- Keep the marker across RESET on the same player, never across servers or forest cycles.
-- This clock runs outside the hub so a stalled request or failed disconnect cannot hold the color.
local function fruitActive()
    local marker=player:GetAttribute("KadFruitCycle")
    if not marker then return false end
    if game.JobId~="" and marker==game.JobId.."|"..math.floor(os.time()/300) then return true end
    player:SetAttribute("KadFruitCycle",nil)
    return false
end
local function refreshFruit(force)
    if not gui.Parent then return end
    local active=fruitActive()
    if errorText.Visible or reset.Text=="GET..." then return end
    if active and not white then
        paintPanel(rgb(255,255,255),rgb(255,255,255),true)
    elseif not active and (white or force==true) then
        paintPanel(rgb(12,20,34),mint)
    end
end
table.insert(listeners,player:GetAttributeChangedSignal("KadFruitCycle"):Connect(refreshFruit))
task.spawn(function()
    while gui.Parent do
        refreshFruit()
        task.wait(1)
    end
end)
local function failed(message,err)
    gui:SetAttribute("KadStage",message)
    reset.Text="RETRY"
    paintPanel(rgb(94,15,31),rgb(255,113,113))
    errorText.Text=message
    testButton.Visible=false
    errorText.Visible=true
    warn("[Kad reset] "..tostring(err))
end
local nextTest=0
local testId=0
local function dismissTest()
    testId=testId+1
    result.Visible=false
    testButton.Text="TEST"
end
result.Activated:Connect(dismissTest)
testButton.Activated:Connect(function()
    if result.Visible then dismissTest() return end
    if busy or errorText.Visible or not testButton.Visible then return end
    testId=testId+1
    local id=testId
    local session=env.EggHubWorldFruitAlerts
    local function active() return id==testId and gui.Parent and result.Visible end
    testButton.Text="CLOSE"
    result.Visible=true
    local ok,healthy,detail=pcall(function() return session.check() end)
    if not ok then healthy,detail=false,"Listener unavailable" end
    local network="Orbit pending"
    local webhook="Discord pending"
    local connected,delivered=false,false
    local http=game:GetService("HttpService")
    local function draw()
        if not active() then return end
        result.TextColor3=healthy and connected and delivered and mint or rgb(255,195,110)
        result.Text=table.concat({detail,webhook,network,session and session.lastSpawn or "No spawn seen",
            session and session.lastDelivery or "No POST yet"},"\n")
    end
    draw()
    task.spawn(function()
        while active() do task.wait(1) draw() end
    end)
    if os.clock()<nextTest then
        network="Wait "..math.ceil(nextTest-os.clock()).."s to retest"
        webhook="No new messages"
        draw()
        return
    end
    nextTest=os.clock()+15
    local testKey=http:GenerateGUID(false):lower()
    local short=testKey:sub(1,8)
    local send=request or http_request or (syn and syn.request)
    local function post(url,payload)
        if type(send)~="function" then return nil,"HTTP unavailable" end
        local ok,res=pcall(function()
            return send({Url=url,Method="POST",Headers={["Content-Type"]="application/json"},Body=http:JSONEncode(payload)})
        end)
        if not ok or type(res)~="table" then return nil,"network error" end
        local code=tonumber(res.StatusCode)
        if not code or code<200 or code>=300 then return nil,"HTTP "..tostring(code) end
        return res
    end
    task.delay(12,function()
        if not active() then return end
        if network=="Orbit pending" then network="Orbit timeout" end
        if webhook=="Discord pending" then webhook="Discord timeout" end
        draw()
    end)
    task.spawn(function()
        local url=Config.WorldAlerts.Webhook
        if type(url)~="string" or url=="" then webhook="Discord not configured" draw() return end
        local res,err=post(url,{content="**[TEST] Orbit delivery check** • "..short
            .."\nSent by @"..player.Name.." • "..detail
            .."\nServer ID: "..game.JobId.."\n<t:"..os.time()..":F>\nNo live fruit or hop.\n────────────────────────",
            allowed_mentions={parse={}}})
        delivered=res~=nil
        webhook=delivered and "Discord OK" or "Discord "..err
        draw()
    end)
    task.spawn(function()
        local res,err=post("https://mutation-tracker.onrender.com/report",
            {test=true,source="PanelTest",id=testKey,username=player.Name,serverId=game.JobId,placeId=game.PlaceId})
        if res then
            local valid,receipt=pcall(function() return http:JSONDecode(res.Body) end)
            connected=valid and type(receipt)=="table" and receipt.test==true and receipt.id==testKey
                and receipt.username==player.Name
            network=connected and "Orbit OK | "..short or "Orbit receipt invalid"
        else
            network="Orbit "..err
        end
        draw()
    end)
end)
local function reload(initial)
    dismissTest()
    if busy then return end
    busy=true
    serial=serial+1
    local id=serial
    reset.Text="GET..."
    paintPanel(rgb(15,55,132),rgb(102,195,255))
    errorText.Visible=false
    task.delay(25,function()
        if id==serial and busy then
            serial=serial+1
            busy=false
            failed("Download timed out","Timeout")
        end
    end)
    local phase="Download failed"
    local ok,err=pcall(function()
        local replacement
        if not initial then
            local src=game:HttpGet(url.."?refresh="..tostring(DateTime.now().UnixTimestampMillis))
            phase="Invalid GitHub script"
            assert(src:find("-- KadReset API v1",1,true), phase)
            local factory,reason=loadstring(src,"=kad_old.lua")
            assert(factory,reason)
            assert(src:find("-- KadReset panel v2",1,true),phase)
            replacement=factory("KadResetV1")
            assert(type(replacement)=="function",phase)
        end
        if serial~=id or not gui.Parent then return end
        local trade=env.EggHubTrade
        phase="Finish trade first"
        assert(not (trade and (trade.inTrade or (trade.hasPendingTrade and trade.hasPendingTrade()))),phase)
        phase="Cleanup failed"
        if not (initial and handoff) then clearOld() end
        phase="Startup failed"
        if replacement then
            replacement(true)
            return
        end
        local run=type(handoff)=="table" and handoff or newRun()
        handoff=nil
        env.KadManagedRun=run
        run.startupStage=function(text)
            if gui.Parent and env.KadManagedRun==run and gui:GetAttribute("KadStage")~=text then
                gui:SetAttribute("KadStage",text)
                print("[Kad startup]",text)
            end
        end
        reset.Text="WAIT"
        refreshFruit()
        run.onReady=function()
            if not gui.Parent or id~=serial or env.KadManagedRun~=run then return end
            run.startupStage("Ready")
            reset.Text="RESET"
            if fruitActive() then
                refreshFruit()
            else
                paintPanel(rgb(3,88,49),rgb(72,255,134))
            end
            task.delay(5,function()
                if gui.Parent and id==serial and env.KadManagedRun==run and not errorText.Visible then
                    refreshFruit(true)
                end
            end)
        end
        run.tasks.spawn(function()
            local started,reason=pcall(startHub,run)
            if not started and env.KadManagedRun==run then
                failed("Startup failed",reason)
                clearOld()
            end
        end)
    end)
    if serial~=id then return end
    busy=false
    if not ok then failed(phase,err) end
end
env.KadResetPanel={gui=gui,reload=reload}
reset.Activated:Connect(function() reload(false) end)
gui.Destroying:Connect(function()
    serial=serial+1
    for _,c in ipairs(listeners) do disconnect(c) end
    if env.KadResetPanel and env.KadResetPanel.gui==gui then env.KadResetPanel=nil end
end)
reload(true)
end

-- KadReset panel v2
if ... == "KadResetV1" then return mount end
mount(nil)

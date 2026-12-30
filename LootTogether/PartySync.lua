local _, LT = ...
local PartySync = {}
LT.PartySync = PartySync

local SEND_INTERVAL = 0.25
local PUBLISH_COOLDOWN = 1.0
local REQUEST_COOLDOWN = 5.0
local ROSTER_DEBOUNCE = 0.5
local ASSEMBLY_TIMEOUT = 15.0
local STALE_TIMEOUT = 120.0

local sessionCounter = 0

local wishlist = nil
local storage = nil
local compat = nil
local transport = nil
local peersChangedListener = nil

local prefixStatus = "unregistered"
local sessionNonce = "s0"
local peersByKey = {}
local outboundQueue = {}
local drainScheduled = false
local publishRetryPending = false
local rosterDebouncePending = false
local inParty = false
local lastPublishTime = nil
local lastRequestTime = nil
local lastPublishedRevision = nil
local lastPublishedChannel = nil

local function getProtocol()
    return LT.Protocol
end

local function nowTime()
    if transport and type(transport.GetTime) == "function" then
        local t = transport.GetTime()
        if type(t) == "number" then
            return t
        end
    end
    return nil
end

local function notifyPeersChanged()
    if type(peersChangedListener) == "function" then
        peersChangedListener()
    end
end

local function makeDefaultTransport(c)
    return {
        RegisterPrefix = function(prefix)
            return c.RegisterAddonPrefix(prefix)
        end,
        Send = function(prefix, payload, channel)
            return c.SendAddonMessage(prefix, payload, channel)
        end,
        GetChannel = function()
            return c.GetPartyChannel()
        end,
        GetRoster = function()
            return c.GetPartyRoster()
        end,
        GetTime = function()
            return c.GetTime()
        end,
        InCombat = function()
            return c.InCombat()
        end,
        After = function(delay, fn)
            return c.After(delay, fn)
        end,
    }
end

local function removeQueuedByKind(kind)
    local kept = {}
    for i = 1, #outboundQueue do
        if outboundQueue[i].kind ~= kind then
            kept[#kept + 1] = outboundQueue[i]
        end
    end
    outboundQueue = kept
end

local function flushQueue()
    if not transport then
        return
    end
    local channel = transport.GetChannel()
    if not channel then
        outboundQueue = {}
        return
    end
    if transport.InCombat() then
        return
    end

    local proto = getProtocol()
    if not proto then
        return
    end

    while #outboundQueue > 0 do
        local entry = table.remove(outboundQueue, 1)
        -- Never transmit wishlist snapshots if sharing was disabled after queueing
        if entry.kind == "snapshot" and not (storage and storage.GetSharingEnabled()) then
            -- Skip stale snapshot entry
        else
            transport.Send(proto.PREFIX, entry.payload, channel)
            if #outboundQueue > 0 then
                if not drainScheduled then
                    drainScheduled = true
                    transport.After(SEND_INTERVAL, function()
                        drainScheduled = false
                        flushQueue()
                    end)
                end
                return
            end
        end
    end
end

local function enqueue(payload, kind)
    if type(payload) ~= "string" or payload == "" then
        return
    end
    outboundQueue[#outboundQueue + 1] = {
        payload = payload,
        kind = kind,
    }
end

local function getSelfRosterEntry(roster)
    if type(roster) == "table" then
        for i = 1, #roster do
            if roster[i] and roster[i].isSelf then
                return roster[i]
            end
        end
    end
    return nil
end

local function findRosterEntryForSender(roster, sender)
    if type(roster) ~= "table" or type(sender) ~= "string" or sender == "" then
        return nil
    end
    local selfEntry = getSelfRosterEntry(roster)
    local selfRealm = selfEntry and selfEntry.realm or nil
    local normSender = sender
    if compat and type(compat.NormalizePlayerName) == "function" then
        normSender = compat.NormalizePlayerName(sender, selfRealm) or sender
    end

    for i = 1, #roster do
        local r = roster[i]
        if type(r) == "table" then
            if r.fullName == normSender or r.fullName == sender then
                return r
            end
            if not sender:find("-", 1, true) and r.name == sender and (not r.realm or r.realm == "" or r.realm == selfRealm) then
                return r
            end
        end
    end
    return nil
end

local function ensurePeerRecord(entry)
    local key = entry.fullName or entry.name
    local peer = peersByKey[key]
    if not peer then
        peer = {
            name = entry.name or key,
            fullName = key,
            classFile = entry.classFile,
            status = "no_addon",
            revision = nil,
            session = nil,
            lastSeen = nil,
            items = {},
            assembly = nil,
        }
        peersByKey[key] = peer
    else
        if type(entry.name) == "string" and entry.name ~= "" then
            peer.name = entry.name
        end
        if type(entry.classFile) == "string" and entry.classFile ~= "" then
            peer.classFile = entry.classFile
        end
    end
    return peer
end

local function isStaleRevision(peer, pktSession, pktRevision)
    if peer.status == "synced" and peer.session == pktSession and peer.revision ~= nil and pktRevision < peer.revision then
        return true
    end
    return false
end

local function isAssemblyExpired(assembly, now)
    if not assembly then
        return true
    end
    if type(now) == "number" and type(assembly.startedAt) == "number" then
        return (now - assembly.startedAt) > ASSEMBLY_TIMEOUT
    end
    return false
end

function PartySync.Init(wishlistMod, storageMod, compatMod, customTransport, onPeersChanged)
    wishlist = wishlistMod or LT.Wishlist
    storage = storageMod or LT.Storage
    compat = compatMod or LT.Compat
    transport = customTransport or makeDefaultTransport(compat)
    peersChangedListener = onPeersChanged

    prefixStatus = "unregistered"
    peersByKey = {}
    outboundQueue = {}
    drainScheduled = false
    publishRetryPending = false
    rosterDebouncePending = false
    inParty = false
    lastPublishTime = nil
    lastRequestTime = nil
    lastPublishedRevision = nil
    lastPublishedChannel = nil

    sessionCounter = sessionCounter + 1
    local t = nowTime()
    sessionNonce = "s" .. tostring(sessionCounter) .. "_" .. tostring(t and math.floor(t) or 0)
end

function PartySync.Register()
    local proto = getProtocol()
    if not transport or not proto then
        prefixStatus = "unconfirmed"
        return false, prefixStatus
    end
    local ok, status = transport.RegisterPrefix(proto.PREFIX)
    prefixStatus = status or (ok and "registered" or "unconfirmed")
    return ok == true, prefixStatus
end

function PartySync.GetStatus()
    return {
        prefixStatus = prefixStatus,
        sharingEnabled = (storage ~= nil and storage.GetSharingEnabled()) == true,
        channel = transport and transport.GetChannel() or nil,
        inCombat = transport and transport.InCombat() == true,
        queueDepth = #outboundQueue,
        liveVerified = false,
    }
end

function PartySync.SetSharingEnabled(enabled)
    local isEnabled = (enabled == true)
    if storage then
        storage.SetSharingEnabled(isEnabled)
    end

    if not isEnabled then
        -- Clear all pending outbound packets immediately
        outboundQueue = {}
        publishRetryPending = false
        local channel = transport and transport.GetChannel() or nil
        local proto = getProtocol()
        if channel and proto then
            local msg = proto.EncodeOptOut(sessionNonce)
            if msg then
                enqueue(msg, "opt_out")
                flushQueue()
            end
        end
    else
        local channel = transport and transport.GetChannel() or nil
        if channel then
            PartySync.PublishSnapshot(true)
        end
    end
end

function PartySync.PublishSnapshot(force)
    local proto = getProtocol()
    if not wishlist or not storage or not transport or not proto then
        return false, "not_initialized"
    end
    if not storage.GetSharingEnabled() then
        return false, "sharing_disabled"
    end
    local channel = transport.GetChannel()
    if not channel then
        return false, "no_channel"
    end

    local now = nowTime()
    if not force and lastPublishTime and now and (now - lastPublishTime) < PUBLISH_COOLDOWN then
        if not publishRetryPending then
            publishRetryPending = true
            local delay = PUBLISH_COOLDOWN - (now - lastPublishTime)
            transport.After(delay, function()
                if not publishRetryPending then
                    return
                end
                publishRetryPending = false
                PartySync.PublishSnapshot(true)
            end)
        end
        return true, "coalesced"
    end

    publishRetryPending = false
    local snap = wishlist.GetSnapshot()
    local packets, err = proto.EncodeSnapshot(sessionNonce, snap)
    if not packets then
        return false, err
    end

    -- Coalesce: replace any queued unsent snapshot or opt_out with the latest snapshot
    removeQueuedByKind("snapshot")
    removeQueuedByKind("opt_out")
    for i = 1, #packets do
        enqueue(packets[i], "snapshot")
    end

    lastPublishTime = now
    lastPublishedRevision = snap.revision
    lastPublishedChannel = channel

    flushQueue()
    return true, nil
end

function PartySync.RequestSync()
    local proto = getProtocol()
    if not transport or not proto then
        return false, "not_initialized"
    end
    local channel = transport.GetChannel()
    if not channel then
        return false, "no_channel"
    end

    local now = nowTime()
    if lastRequestTime and now and (now - lastRequestTime) < REQUEST_COOLDOWN then
        return false, "throttled"
    end

    local msg = proto.EncodeRequest()
    if not msg then
        return false, "encode_failed"
    end

    lastRequestTime = now
    removeQueuedByKind("request")
    enqueue(msg, "request")
    flushQueue()
    return true, nil
end

function PartySync.OnAddonMessage(prefix, message, distribution, sender)
    local proto = getProtocol()
    if not compat or not transport or not proto then
        return
    end

    -- Secret-value guard on ALL incoming arguments before any comparison or indexing
    if not compat.IsReadable(prefix)
        or not compat.IsReadable(message)
        or not compat.IsReadable(distribution)
        or not compat.IsReadable(sender) then
        return
    end

    if prefix ~= proto.PREFIX then
        return
    end

    if distribution ~= "PARTY" and distribution ~= "INSTANCE_CHAT" then
        return
    end

    local activeChannel = transport.GetChannel()
    if not activeChannel then
        return
    end

    local roster = transport.GetRoster()
    local rosterEntry = findRosterEntryForSender(roster, sender)
    if not rosterEntry then
        -- Reject off-roster sender
        return
    end
    if rosterEntry.isSelf then
        -- Ignore self echo
        return
    end

    local pkt = proto.Decode(message)
    if not pkt then
        return
    end

    local peer = ensurePeerRecord(rosterEntry)
    local now = nowTime()

    if pkt.type == "HELLO" then
        local changed = false
        peer.lastSeen = now
        if peer.status == "no_addon" then
            peer.status = "unknown"
            changed = true
        end
        if changed then
            notifyPeersChanged()
        end
        if storage and storage.GetSharingEnabled() then
            PartySync.PublishSnapshot(false)
        end
        return
    end

    if pkt.type == "REQUEST" then
        local changed = false
        peer.lastSeen = now
        if peer.status == "no_addon" then
            peer.status = "unknown"
            changed = true
        end
        if changed then
            notifyPeersChanged()
        end
        if storage and storage.GetSharingEnabled() then
            PartySync.PublishSnapshot(false)
        end
        return
    end

    if pkt.type == "OPT_OUT" then
        peer.status = "opted_out"
        peer.items = {}
        peer.assembly = nil
        peer.session = pkt.session
        peer.revision = nil
        peer.lastSeen = now
        notifyPeersChanged()
        return
    end

    if pkt.type == "SNAP_BEGIN" then
        if isStaleRevision(peer, pkt.session, pkt.revision) then
            return
        end
        if peer.assembly and not isAssemblyExpired(peer.assembly, now)
            and peer.assembly.session == pkt.session
            and pkt.revision < peer.assembly.revision then
            return
        end
        peer.assembly = {
            session = pkt.session,
            revision = pkt.revision,
            totalChunks = pkt.totalChunks,
            itemCount = pkt.itemCount,
            chunks = {},
            receivedChunks = 0,
            startedAt = now,
        }
        peer.lastSeen = now
        return
    end

    if pkt.type == "SNAP_CHUNK" then
        local asm = peer.assembly
        if not asm then
            return
        end
        if isAssemblyExpired(asm, now) then
            peer.assembly = nil
            return
        end
        if pkt.session ~= asm.session or pkt.revision ~= asm.revision or pkt.totalChunks ~= asm.totalChunks then
            return
        end
        if pkt.chunkIndex < 1 or pkt.chunkIndex > asm.totalChunks then
            return
        end
        -- Idempotent duplicate chunk handling & out-of-order storage
        if not asm.chunks[pkt.chunkIndex] then
            asm.chunks[pkt.chunkIndex] = pkt.items
            asm.receivedChunks = asm.receivedChunks + 1
        end
        peer.lastSeen = now
        return
    end

    if pkt.type == "SNAP_END" then
        local asm = peer.assembly
        if not asm then
            return
        end
        if isAssemblyExpired(asm, now) then
            peer.assembly = nil
            return
        end
        if pkt.session ~= asm.session
            or pkt.revision ~= asm.revision
            or pkt.totalChunks ~= asm.totalChunks
            or pkt.itemCount ~= asm.itemCount then
            return
        end
        if asm.receivedChunks ~= asm.totalChunks then
            return
        end
        if isStaleRevision(peer, pkt.session, pkt.revision) then
            peer.assembly = nil
            return
        end

        local newItems = {}
        local totalCount = 0
        for cIdx = 1, asm.totalChunks do
            local chunkItems = asm.chunks[cIdx]
            if type(chunkItems) ~= "table" then
                return
            end
            for i = 1, #chunkItems do
                local it = chunkItems[i]
                totalCount = totalCount + 1
                if totalCount > proto.MAX_ITEMS then
                    peer.assembly = nil
                    return
                end
                local srcSet = {}
                if type(it.sources) == "table" then
                    for j = 1, #it.sources do
                        srcSet[it.sources[j]] = true
                    end
                end
                newItems[it.itemID] = {
                    itemID = it.itemID,
                    state = it.state,
                    evidence = it.evidence,
                    sources = srcSet,
                }
            end
        end

        if totalCount ~= pkt.itemCount then
            peer.assembly = nil
            return
        end

        -- Atomic snapshot replacement (never mutates local Wishlist or Storage)
        peer.items = newItems
        peer.session = pkt.session
        peer.revision = pkt.revision
        peer.status = "synced"
        peer.lastSeen = now
        peer.assembly = nil
        notifyPeersChanged()
        return
    end
end

function PartySync.OnRosterUpdate()
    if not transport then
        return
    end

    local channel = transport.GetChannel()
    if not channel then
        local hadState = inParty or next(peersByKey) ~= nil or #outboundQueue > 0
        peersByKey = {}
        outboundQueue = {}
        inParty = false
        publishRetryPending = false
        rosterDebouncePending = false
        lastPublishedChannel = nil
        if hadState then
            notifyPeersChanged()
        end
        return
    end

    local wasInParty = inParty
    inParty = true

    local roster = transport.GetRoster()
    local activeKeys = {}
    local addedAny = false
    local removedAny = false

    if type(roster) == "table" then
        for i = 1, #roster do
            local entry = roster[i]
            if type(entry) == "table" and not entry.isSelf then
                local key = entry.fullName or entry.name
                if type(key) == "string" and key ~= "" then
                    activeKeys[key] = true
                    if not peersByKey[key] then
                        addedAny = true
                    end
                    ensurePeerRecord(entry)
                end
            end
        end
    end

    for key in pairs(peersByKey) do
        if not activeKeys[key] then
            peersByKey[key] = nil
            removedAny = true
        end
    end

    if (not wasInParty or addedAny) and not rosterDebouncePending then
        rosterDebouncePending = true
        transport.After(ROSTER_DEBOUNCE, function()
            rosterDebouncePending = false
            local ch = transport and transport.GetChannel() or nil
            local proto = getProtocol()
            if not ch or not proto then
                return
            end
            local helloMsg = proto.EncodeHello(sessionNonce)
            if helloMsg then
                removeQueuedByKind("hello")
                enqueue(helloMsg, "hello")
                flushQueue()
            end
            PartySync.RequestSync()
            if storage and storage.GetSharingEnabled() then
                PartySync.PublishSnapshot(false)
            end
        end)
    end

    if not wasInParty or addedAny or removedAny then
        notifyPeersChanged()
    end
end

function PartySync.OnCombatEnded()
    flushQueue()
end

function PartySync.GetPeers()
    local out = {}
    local now = nowTime()
    for _, peer in pairs(peersByKey) do
        local effectiveStatus = peer.status
        if effectiveStatus == "synced" and type(now) == "number" and type(peer.lastSeen) == "number" then
            if (now - peer.lastSeen) > STALE_TIMEOUT then
                effectiveStatus = "stale"
            end
        end
        out[#out + 1] = {
            name = peer.name,
            fullName = peer.fullName,
            classFile = peer.classFile,
            status = effectiveStatus,
            revision = peer.revision,
            lastSeen = peer.lastSeen,
            items = peer.items,
        }
    end
    table.sort(out, function(a, b)
        if a.name ~= b.name then
            return a.name < b.name
        end
        return a.fullName < b.fullName
    end)
    return out
end

function PartySync.GetGroupItemSummary(filterSourceKey)
    local byItem = {}
    local function getOrCreate(itemID)
        local entry = byItem[itemID]
        if not entry then
            entry = {
                itemID = itemID,
                pending = {},
                obtained = {},
            }
            byItem[itemID] = entry
        end
        return entry
    end

    -- Local player
    local selfName = "You"
    if transport and type(transport.GetRoster) == "function" then
        local selfEntry = getSelfRosterEntry(transport.GetRoster())
        if selfEntry and type(selfEntry.name) == "string" and selfEntry.name ~= "" then
            selfName = selfEntry.name
        end
    elseif compat and type(compat.GetPlayerIdentity) == "function" then
        local id = compat.GetPlayerIdentity()
        if id and type(id.name) == "string" and id.name ~= "" then
            selfName = id.name
        end
    end

    if wishlist and type(wishlist.List) == "function" then
        local localGoals = wishlist.List(filterSourceKey)
        for i = 1, #localGoals do
            local g = localGoals[i]
            local entry = getOrCreate(g.itemID)
            if g.state == "obtained" then
                entry.obtained[#entry.obtained + 1] = selfName
            else
                entry.pending[#entry.pending + 1] = selfName
            end
        end
    end

    -- Synced peers
    local peers = PartySync.GetPeers()
    local hasFilter = (type(filterSourceKey) == "string" and filterSourceKey ~= "")
    for i = 1, #peers do
        local peer = peers[i]
        if peer.status == "synced" and type(peer.items) == "table" then
            for itemID, item in pairs(peer.items) do
                if not hasFilter or (type(item.sources) == "table" and item.sources[filterSourceKey] == true) then
                    local entry = getOrCreate(itemID)
                    if item.state == "obtained" then
                        entry.obtained[#entry.obtained + 1] = peer.name
                    else
                        entry.pending[#entry.pending + 1] = peer.name
                    end
                end
            end
        end
    end

    local out = {}
    for _, entry in pairs(byItem) do
        table.sort(entry.pending)
        table.sort(entry.obtained)
        out[#out + 1] = entry
    end
    table.sort(out, function(a, b)
        return a.itemID < b.itemID
    end)
    return out
end

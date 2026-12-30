local _, LT = ...
local Protocol = {}
LT.Protocol = Protocol

Protocol.VERSION = 1
Protocol.PREFIX = "LootTogether1"
Protocol.MAX_PAYLOAD = 240
Protocol.MAX_CHUNKS = 32
Protocol.MAX_ITEMS = 200
Protocol.MAX_WIRE_BYTES = 255
Protocol.MAX_SESSION_LEN = 32
Protocol.MAX_SOURCES_PER_ITEM = 16

local TYPE_BY_CODE = {
    H = "HELLO",
    R = "REQUEST",
    B = "SNAP_BEGIN",
    C = "SNAP_CHUNK",
    E = "SNAP_END",
    X = "OPT_OUT",
}

local STATE_TO_CODE = {
    pending = "p",
    obtained = "o",
}

local CODE_TO_STATE = {
    p = "pending",
    o = "obtained",
}

local EVIDENCE_TO_CODE = {
    none = "n",
    manual = "m",
    inventory = "i",
}

local CODE_TO_EVIDENCE = {
    n = "none",
    m = "manual",
    i = "inventory",
}

local ESCAPE_MAP = {
    ["%"] = "%25",
    ["|"] = "%7C",
    [";"] = "%3B",
    [","] = "%2C",
}

local function isReadable(value)
    if LT.Compat and type(LT.Compat.IsReadable) == "function" then
        return LT.Compat.IsReadable(value)
    end
    if type(issecretvalue) == "function" then
        local ok, secret = pcall(issecretvalue, value)
        if not ok or secret then
            return false
        end
    end
    return true
end

local function parseStrictNonNegInt(str)
    if type(str) ~= "string" or not str:match("^%d+$") then
        return nil
    end
    local n = tonumber(str)
    if type(n) ~= "number" or n < 0 or n > 2147483647 or n % 1 ~= 0 then
        return nil
    end
    return n
end

local function parseStrictPosInt(str)
    local n = parseStrictNonNegInt(str)
    if not n or n <= 0 then
        return nil
    end
    return n
end

local function validNonNegInt(v)
    return type(v) == "number" and v >= 0 and v <= 2147483647 and v % 1 == 0
end

local function validPosInt(v)
    return validNonNegInt(v) and v > 0
end

local function splitExact(str, sep)
    local parts = {}
    local start = 1
    while true do
        local idx = str:find(sep, start, true)
        if not idx then
            parts[#parts + 1] = str:sub(start)
            break
        end
        parts[#parts + 1] = str:sub(start, idx - 1)
        start = idx + #sep
    end
    return parts
end

function Protocol.Escape(str)
    if type(str) ~= "string" then
        return ""
    end
    return (str:gsub("[%%|;,]", function(ch)
        return ESCAPE_MAP[ch] or ch
    end))
end

function Protocol.Unescape(str)
    if type(str) ~= "string" then
        return nil, "not_string"
    end
    -- Reject any '%' not followed by exactly two hex digits
    local stripped = str:gsub("%%[0-9A-Fa-f][0-9A-Fa-f]", "")
    if stripped:find("%", 1, true) then
        return nil, "invalid_escape"
    end
    local out = str:gsub("%%([0-9A-Fa-f][0-9A-Fa-f])", function(hex)
        return string.char(tonumber(hex, 16))
    end)
    return out, nil
end

local function validateSessionNonce(sessionNonce)
    if not isReadable(sessionNonce) then
        return nil, "secret_session"
    end
    if type(sessionNonce) == "number" then
        sessionNonce = tostring(sessionNonce)
    end
    if type(sessionNonce) ~= "string" or sessionNonce == "" then
        return nil, "invalid_session"
    end
    if sessionNonce:find("[%z\r\n]") then
        return nil, "invalid_session_chars"
    end
    local esc = Protocol.Escape(sessionNonce)
    if #esc == 0 or #esc > Protocol.MAX_SESSION_LEN then
        return nil, "session_too_long"
    end
    return esc, nil
end

local function decodeSessionNonce(raw)
    if type(raw) ~= "string" or raw == "" or #raw > Protocol.MAX_SESSION_LEN then
        return nil, "invalid_session"
    end
    local unesc, err = Protocol.Unescape(raw)
    if not unesc or unesc == "" or unesc:find("[%z\r\n]") then
        return nil, err or "invalid_session"
    end
    return unesc, nil
end

function Protocol.EncodeHello(sessionNonce)
    local escSession, err = validateSessionNonce(sessionNonce)
    if not escSession then
        return nil, err
    end
    local msg = Protocol.VERSION .. "|H|" .. escSession
    if #msg > Protocol.MAX_PAYLOAD then
        return nil, "payload_too_large"
    end
    return msg, nil
end

function Protocol.EncodeRequest()
    return Protocol.VERSION .. "|R", nil
end

function Protocol.EncodeOptOut(sessionNonce)
    local escSession, err = validateSessionNonce(sessionNonce)
    if not escSession then
        return nil, err
    end
    local msg = Protocol.VERSION .. "|X|" .. escSession
    if #msg > Protocol.MAX_PAYLOAD then
        return nil, "payload_too_large"
    end
    return msg, nil
end

local function encodeItemRecord(item)
    if type(item) ~= "table" then
        return nil, "invalid_item"
    end
    if not validPosInt(item.itemID) then
        return nil, "invalid_item_id"
    end
    local stateCode = STATE_TO_CODE[item.state]
    if not stateCode then
        return nil, "invalid_state"
    end
    local evidenceCode = EVIDENCE_TO_CODE[item.evidence]
    if not evidenceCode then
        return nil, "invalid_evidence"
    end

    local rawSources = {}
    if type(item.sources) == "table" then
        if #item.sources > 0 then
            for i = 1, #item.sources do
                local s = item.sources[i]
                if type(s) == "string" and s ~= "" then
                    rawSources[#rawSources + 1] = s
                end
            end
        else
            for k, v in pairs(item.sources) do
                if type(k) == "string" and k ~= "" and v == true then
                    rawSources[#rawSources + 1] = k
                end
            end
            table.sort(rawSources)
        end
    end
    if #rawSources == 0 then
        rawSources[1] = "manual"
    end

    local escSources = {}
    local limit = math.min(#rawSources, Protocol.MAX_SOURCES_PER_ITEM)
    for i = 1, limit do
        local s = rawSources[i]
        if s:find("[%z\r\n]") then
            return nil, "invalid_source_chars"
        end
        escSources[#escSources + 1] = Protocol.Escape(s)
    end

    return tostring(item.itemID) .. "," .. stateCode .. "," .. evidenceCode .. "," .. table.concat(escSources, ","), nil
end

function Protocol.EncodeSnapshot(sessionNonce, snapshot)
    local escSession, err = validateSessionNonce(sessionNonce)
    if not escSession then
        return nil, err
    end
    if type(snapshot) ~= "table" then
        return nil, "invalid_snapshot"
    end
    local rev = snapshot.revision
    if not validNonNegInt(rev) then
        return nil, "invalid_revision"
    end
    local items = snapshot.items
    if type(items) ~= "table" then
        return nil, "invalid_items"
    end
    local itemCount = #items
    if itemCount > Protocol.MAX_ITEMS then
        return nil, "too_many_items"
    end

    local revStr = tostring(rev)

    if itemCount == 0 then
        local beginMsg = Protocol.VERSION .. "|B|" .. escSession .. "|" .. revStr .. "|0|0"
        local endMsg = Protocol.VERSION .. "|E|" .. escSession .. "|" .. revStr .. "|0|0"
        if #beginMsg > Protocol.MAX_PAYLOAD or #endMsg > Protocol.MAX_PAYLOAD then
            return nil, "payload_too_large"
        end
        return { beginMsg, endMsg }, nil
    end

    -- Reserve worst-case chunk header bytes (2-digit chunkIndex and totalChunks up to MAX_CHUNKS)
    local worstChunkHeader = Protocol.VERSION .. "|C|" .. escSession .. "|" .. revStr .. "|32|32|"
    local maxBodyLen = Protocol.MAX_PAYLOAD - #worstChunkHeader
    if maxBodyLen <= 0 then
        return nil, "header_too_large"
    end

    local chunks = {}
    local currentParts = {}
    local currentLen = 0

    for i = 1, itemCount do
        local rec, recErr = encodeItemRecord(items[i])
        if not rec then
            return nil, recErr
        end
        if #rec > maxBodyLen then
            return nil, "record_too_large"
        end

        local needed = (currentLen == 0) and #rec or (#rec + 1)
        if currentLen > 0 and (currentLen + needed) > maxBodyLen then
            chunks[#chunks + 1] = table.concat(currentParts, ";")
            currentParts = { rec }
            currentLen = #rec
        else
            currentParts[#currentParts + 1] = rec
            currentLen = currentLen + needed
        end
    end
    if #currentParts > 0 then
        chunks[#chunks + 1] = table.concat(currentParts, ";")
    end

    local totalChunks = #chunks
    if totalChunks > Protocol.MAX_CHUNKS then
        return nil, "too_many_chunks"
    end

    local totalStr = tostring(totalChunks)
    local countStr = tostring(itemCount)
    local out = {}

    local beginMsg = Protocol.VERSION .. "|B|" .. escSession .. "|" .. revStr .. "|" .. totalStr .. "|" .. countStr
    if #beginMsg > Protocol.MAX_PAYLOAD then
        return nil, "payload_too_large"
    end
    out[#out + 1] = beginMsg

    for i = 1, totalChunks do
        local chunkMsg = Protocol.VERSION .. "|C|" .. escSession .. "|" .. revStr .. "|" .. tostring(i) .. "|" .. totalStr .. "|" .. chunks[i]
        if #chunkMsg > Protocol.MAX_PAYLOAD then
            return nil, "payload_too_large"
        end
        out[#out + 1] = chunkMsg
    end

    local endMsg = Protocol.VERSION .. "|E|" .. escSession .. "|" .. revStr .. "|" .. totalStr .. "|" .. countStr
    if #endMsg > Protocol.MAX_PAYLOAD then
        return nil, "payload_too_large"
    end
    out[#out + 1] = endMsg

    return out, nil
end

local function decodeRecords(rawRecords)
    if type(rawRecords) ~= "string" or rawRecords == "" then
        return nil, "empty_chunk_records"
    end
    local recStrings = splitExact(rawRecords, ";")
    if #recStrings > Protocol.MAX_ITEMS then
        return nil, "too_many_items"
    end

    local items = {}
    for i = 1, #recStrings do
        local recStr = recStrings[i]
        if recStr == "" then
            return nil, "empty_record"
        end
        local cols = splitExact(recStr, ",")
        if #cols < 4 then
            return nil, "malformed_record"
        end
        local itemID = parseStrictPosInt(cols[1])
        if not itemID then
            return nil, "invalid_item_id"
        end
        local state = CODE_TO_STATE[cols[2]]
        if not state then
            return nil, "invalid_state"
        end
        local evidence = CODE_TO_EVIDENCE[cols[3]]
        if not evidence then
            return nil, "invalid_evidence"
        end
        local sources = {}
        local srcCount = #cols - 3
        if srcCount > Protocol.MAX_SOURCES_PER_ITEM then
            return nil, "too_many_sources"
        end
        for j = 4, #cols do
            if cols[j] == "" then
                return nil, "empty_source"
            end
            local src, unescErr = Protocol.Unescape(cols[j])
            if not src or src == "" then
                return nil, unescErr or "invalid_source"
            end
            sources[#sources + 1] = src
        end

        items[#items + 1] = {
            itemID = itemID,
            state = state,
            evidence = evidence,
            sources = sources,
        }
    end

    return items, nil
end

function Protocol.Decode(rawMessage)
    if not isReadable(rawMessage) then
        return nil, "secret_value"
    end
    if type(rawMessage) ~= "string" then
        return nil, "not_string"
    end
    if #rawMessage == 0 then
        return nil, "empty_message"
    end
    if #rawMessage > Protocol.MAX_WIRE_BYTES then
        return nil, "message_too_long"
    end
    if rawMessage:find("[%z\r\n]") then
        return nil, "invalid_control_chars"
    end

    local fields = splitExact(rawMessage, "|")
    if #fields < 2 then
        return nil, "malformed_header"
    end

    local ver = parseStrictPosInt(fields[1])
    if ver ~= Protocol.VERSION then
        return nil, "version_mismatch"
    end

    local code = fields[2]
    local msgType = TYPE_BY_CODE[code]
    if not msgType then
        return nil, "unknown_message_type"
    end

    if msgType == "REQUEST" then
        if #fields ~= 2 then
            return nil, "malformed_request"
        end
        return {
            version = ver,
            type = "REQUEST",
            code = code,
        }, nil
    end

    if msgType == "HELLO" or msgType == "OPT_OUT" then
        if #fields ~= 3 then
            return nil, "malformed_control_message"
        end
        local session, err = decodeSessionNonce(fields[3])
        if not session then
            return nil, err
        end
        return {
            version = ver,
            type = msgType,
            code = code,
            session = session,
        }, nil
    end

    if msgType == "SNAP_BEGIN" or msgType == "SNAP_END" then
        if #fields ~= 6 then
            return nil, "malformed_snap_boundary"
        end
        local session, sErr = decodeSessionNonce(fields[3])
        if not session then
            return nil, sErr
        end
        local revision = parseStrictNonNegInt(fields[4])
        if not revision then
            return nil, "invalid_revision"
        end
        local totalChunks = parseStrictNonNegInt(fields[5])
        if not totalChunks or totalChunks > Protocol.MAX_CHUNKS then
            return nil, "invalid_chunk_count"
        end
        local itemCount = parseStrictNonNegInt(fields[6])
        if not itemCount or itemCount > Protocol.MAX_ITEMS then
            return nil, "invalid_item_count"
        end
        if itemCount == 0 and totalChunks ~= 0 then
            return nil, "chunk_count_mismatch"
        end
        if itemCount > 0 and totalChunks == 0 then
            return nil, "chunk_count_mismatch"
        end
        return {
            version = ver,
            type = msgType,
            code = code,
            session = session,
            revision = revision,
            totalChunks = totalChunks,
            itemCount = itemCount,
        }, nil
    end

    if msgType == "SNAP_CHUNK" then
        if #fields ~= 7 then
            return nil, "malformed_snap_chunk"
        end
        local session, sErr = decodeSessionNonce(fields[3])
        if not session then
            return nil, sErr
        end
        local revision = parseStrictNonNegInt(fields[4])
        if not revision then
            return nil, "invalid_revision"
        end
        local chunkIndex = parseStrictPosInt(fields[5])
        local totalChunks = parseStrictPosInt(fields[6])
        if not chunkIndex or not totalChunks or totalChunks > Protocol.MAX_CHUNKS or chunkIndex > totalChunks then
            return nil, "invalid_chunk_index"
        end
        local items, recErr = decodeRecords(fields[7])
        if not items then
            return nil, recErr
        end
        return {
            version = ver,
            type = "SNAP_CHUNK",
            code = code,
            session = session,
            revision = revision,
            chunkIndex = chunkIndex,
            totalChunks = totalChunks,
            items = items,
        }, nil
    end

    return nil, "unhandled_type"
end

_addon.name = 'AdjustROE'
_addon.author = 'DaneBlood'
_addon.version = '26.05.20'
_addon.commands = {'adjustroe', 'aroe'}

local packets = require('packets')

local ADD_PACKET = 0x10C
local REMOVE_PACKET = 0x10D
local ACTIVE_ROE_PACKET = 0x111
local MAX_ACTIVE_ROES = 30
local PENDING_TIMEOUT = 2

local CHAT_ERROR = 123
local CHAT_INFO = 207
local CHAT_REMOVE = 167

-- Safety range preserved from the ROE addon behavior.
local blocked_ids = {
    [4008] = true, [4009] = true, [4010] = true, [4011] = true,
    [4012] = true, [4013] = true, [4014] = true, [4015] = true,
    [4016] = true, [4017] = true, [4018] = true, [4019] = true,
    [4020] = true, [4021] = true,
}

local add_cmds = {
    add = true,
    set = true,
}

local remove_cmds = {
    remove = true,
    delete = true,
    del = true,
    unset = true,
}

local unity_nms = {
    ['hugemaw harold'] = 817,
    ['bounding belinda'] = 818,
    ['prickly pitriv'] = 819,
    ['ironhorn baldurno'] = 820,
    ['sleepy mabel'] = 821,
    ['valkurm imperator'] = 822,
    ['serpopard ninlil'] = 823,
    ['abyssdiver'] = 824,
    ['intuila'] = 825,
    ['emperor arthro'] = 826,
    ['orcfultrap'] = 827,
    ['lumber jill'] = 828,
    ['joyous green'] = 829,
    ['strix'] = 830,
    ['warblade beak'] = 831,
    ['arke'] = 832,
    ['largantua'] = 833,
    ['beist'] = 834,
    ['jester malatrix'] = 835,
    ['cactrot veloz'] = 836,
    ['woodland mender'] = 837,

    ['sybaritic samantha'] = 854,
    ['keeper of heiligtum'] = 855,
    ['douma weapon'] = 856,
    ['king uropygid'] = 857,
    ['vedrfolnir'] = 858,
    ['immanibugard'] = 859,
    ['tiyanak'] = 860,
    ['muut'] = 861,
    ['camahueto'] = 862,
    ['voso'] = 863,
    ['mephitas'] = 864,
    ['coca'] = 865,
    ['ayapec'] = 866,
    ['specter worm'] = 867,
    ['azrael'] = 868,
    ['borealis shadow'] = 869,

    ['garbage gel'] = 891,
    ['bakunawa'] = 892,
    ['azure-toothed clawberry'] = 893,
    ['vermillion fishfly'] = 894,
    ['volatile cluster'] = 895,
    ["kubool ja's mhuufya"] = 896,
    ['grand grenade'] = 897,
    ['centurio xx-i'] = 898,
    ['vidmapire'] = 899,

    ['sovereign behemoth'] = 914,
    ['hidhaegg'] = 915,
    ['tolba'] = 916,
    ['carousing celine'] = 918,
    ['glazemane'] = 919,
    ['bambrox'] = 920,
    ["thu'ban"] = 921,
    ['sarama'] = 922,
    ['shedu'] = 923,
    ['tumult curator'] = 924,
}

local active_roes = {}
local active_roe_count = 0
local pending = false
local pending_roe_id = nil
local pending_action = nil

local function chat(color, message)
    windower.add_to_chat(color, '[AdjustROE] '..message)
end

local function normalize(...)
    local key = table.concat({...}, ' ')
    key = key:lower():gsub('^%s+', ''):gsub('%s+$', ''):gsub('%s+', ' ')
    return key
end

local function resolve_roe_id(...)
    local key = normalize(...)
    if key == '' then
        return nil, key
    end

    return tonumber(key) or unity_nms[key], key
end

local function clear_pending()
    pending = false
    pending_roe_id = nil
    pending_action = nil
end

local function set_pending(action, roe_id)
    pending = true
    pending_action = action
    pending_roe_id = roe_id

    coroutine.schedule(function()
        if pending and pending_roe_id == roe_id and pending_action == action then
            chat(CHAT_ERROR, 'ROE state confirmation timed out; unlocking commands.')
            clear_pending()
        end
    end, PENDING_TIMEOUT)
end

local function parse_active_roes(data)
    local new_active = {}
    local count = 0

    for i = 1, MAX_ACTIVE_ROES do
        local offset = 5 + ((i - 1) * 4)
        local roe_id = data:unpack('b12', offset)

        if roe_id > 0 then
            new_active[roe_id] = true
            count = count + 1
        end
    end

    active_roes = new_active
    active_roe_count = count
end

local function refresh_from_last_packet()
    local last_active_packet = windower.packets.last_incoming(ACTIVE_ROE_PACKET)
    if last_active_packet then
        parse_active_roes(last_active_packet)
    end
end

local function validate_common(roe_id)
    if not roe_id then
        chat(CHAT_ERROR, 'Invalid Unity NM name or ROE number.')
        return false
    end

    if blocked_ids[roe_id] then
        chat(CHAT_ERROR, 'Blocked ROE quest ID: '..roe_id)
        return false
    end

    if pending then
        chat(CHAT_ERROR, 'Waiting for ROE update confirmation before sending another packet.')
        return false
    end

    return true
end

local function inject_roe_packet(packet_id, roe_id)
    packets.inject(packets.new('outgoing', packet_id, {
        ['RoE Quest'] = roe_id,
    }))
end

local function add_roe(roe_id)
    if not validate_common(roe_id) then
        return false
    end

    if active_roes[roe_id] then
        chat(CHAT_INFO, 'ROE quest is already active: '..roe_id)
        return false
    end

    if active_roe_count >= MAX_ACTIVE_ROES then
        chat(CHAT_ERROR, 'ROE list is full ('..active_roe_count..'/'..MAX_ACTIVE_ROES..').')
        return false
    end

    inject_roe_packet(ADD_PACKET, roe_id)
    set_pending('add', roe_id)
    chat(CHAT_INFO, 'Add requested for ROE quest: '..roe_id)
    return true
end

local function remove_roe(roe_id)
    if not validate_common(roe_id) then
        return false
    end

    if not active_roes[roe_id] then
        chat(CHAT_INFO, 'ROE quest is not currently active: '..roe_id)
        return false
    end

    inject_roe_packet(REMOVE_PACKET, roe_id)
    set_pending('remove', roe_id)
    chat(CHAT_REMOVE, 'Remove requested for ROE quest: '..roe_id)
    return true
end

local function show_help()
    chat(CHAT_INFO, 'Commands:')
    chat(CHAT_INFO, 'aroe add <roe_id|unity_nm_name>')
    chat(CHAT_INFO, 'aroe remove <roe_id|unity_nm_name>')
    chat(CHAT_INFO, 'aroe count')
    chat(CHAT_INFO, 'Example: aroe add Sovereign Behemoth')
    chat(CHAT_INFO, 'Example: aroe remove Tumult Curator')
end

windower.register_event('incoming chunk', function(id, data)
    if id ~= ACTIVE_ROE_PACKET then
        return
    end

    local was_pending = pending
    local action = pending_action
    local roe_id = pending_roe_id

    parse_active_roes(data)

    if was_pending then
        if action == 'add' and active_roes[roe_id] then
            chat(CHAT_INFO, 'Confirmed active ROE quest: '..roe_id)
            clear_pending()
        elseif action == 'remove' and not active_roes[roe_id] then
            chat(CHAT_REMOVE, 'Confirmed removed ROE quest: '..roe_id)
            clear_pending()
        else
            -- A 0x111 update arrived, but it did not reflect the requested state yet.
            -- Keep pending until the timeout or a later confirming 0x111 arrives.
        end
    end
end)

windower.register_event('load', function()
    refresh_from_last_packet()
end)

windower.register_event('addon command', function(cmd, ...)
    cmd = cmd and cmd:lower() or 'help'

    if add_cmds[cmd] then
        local roe_id, key = resolve_roe_id(...)
        if not roe_id then
            chat(CHAT_ERROR, 'Unknown Unity NM or ROE ID: '..key)
            return
        end
        add_roe(roe_id)

    elseif remove_cmds[cmd] then
        local roe_id, key = resolve_roe_id(...)
        if not roe_id then
            chat(CHAT_ERROR, 'Unknown Unity NM or ROE ID: '..key)
            return
        end
        remove_roe(roe_id)

    elseif cmd == 'count' or cmd == 'status' then
        chat(CHAT_INFO, 'Active ROE slots: '..active_roe_count..'/'..MAX_ACTIVE_ROES)
        if pending then
            chat(CHAT_INFO, 'Pending '..pending_action..' confirmation for ROE quest: '..pending_roe_id)
        end

    elseif cmd == 'help' then
        show_help()

    else
        show_help()
    end
end)

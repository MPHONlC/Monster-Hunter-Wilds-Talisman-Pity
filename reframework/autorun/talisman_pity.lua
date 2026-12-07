local CONF = "talisman_pity.json"
local DATA = json.load_file(CONF) or {}
if type(DATA.sett) ~= "table" then DATA.sett = {} end
if type(DATA.history) ~= "table" then DATA.history = {} end
if type(DATA.pool) ~= "table" then DATA.pool = {} end
local S = DATA.sett

local function default(key, value)
    if S[key] == nil then S[key] = value end
end
default("enabled", true)
default("threshold", 2)
default("window_hours", 24)
default("arm_seconds", 600)
default("watch_always", false)
default("min_skills", 2)
default("own_limit", 2)
default("meld_counts", true)

local TALISMAN_CATEGORY = 2
local SKILL_COUNT = 3
local HISTORY_LIMIT = 1000
local HISTORY_MAX_AGE = 14 * 24 * 3600
local HISTORY_VERSION = 2
local POLL_ARMED = 0.5
local POLL_IDLE = 5
local MASS_NEW = 5
local GENERATE_TRIES = 200
local RULES_RETRY = 10
local MELD_TAIL = 15
local CHOSEN_TAIL = 3
local SCREEN_CHECK = 0.5
local SCREEN_RESOLVE = 2
local SCREEN_MELD = "app.GUI090700"
local SCREEN_MELD_RESULT = "app.GUI090002"
local SCREEN_CHOSEN = "app.GUI090701"

math.randomseed(os.time())

local config_dirty = false
local config_save_at = 0
local function markDirty()
    config_dirty = true
    config_save_at = os.clock() + 0.6
end

if DATA.history_version ~= HISTORY_VERSION then
    DATA.history = {}
    DATA.history_version = HISTORY_VERSION
    markDirty()
end

local skill_methods = nil
local function skillName(id)
    if skill_methods == nil then
        skill_methods = false
        local mu = sdk.find_type_definition("app.MessageUtil")
        local gm = sdk.find_type_definition("via.gui.message")
        if mu and gm then
            skill_methods = {
                name = mu:get_method("getHunterSkillName(app.HunterDef.Skill)"),
                get  = gm:get_method("get(System.Guid, via.Language)"),
            }
        end
    end
    if skill_methods and skill_methods.name and skill_methods.get then
        local ok, res = pcall(function()
            local guid = skill_methods.name:call(nil, id)
            if not guid then return nil end
            local text = skill_methods.get:call(nil, guid, 1)
            return text and tostring(text) or nil
        end)
        if ok and res and res ~= "" then return res end
    end
    return "Skill " .. tostring(id)
end

local function slotText(value)
    local d1 = math.floor(value / 1000) % 10
    local d2 = math.floor(value / 100) % 10
    local d3 = math.floor(value / 10) % 10
    local flag = value % 10
    if flag == 1 then return string.format("Weapon %d + Armor %d-%d", d1, d2, d3) end
    if flag == 3 then return string.format("Weapon %d", d1) end
    return string.format("Armor %d-%d-%d", d1, d2, d3)
end

local function describe(t)
    local parts = {}
    for _, raw in ipairs(t.skills) do
        parts[#parts + 1] = string.format("%s Lv%d", skillName(raw % 1000), math.floor(raw / 1000))
    end
    return string.format("%s | %s", table.concat(parts, ", "), slotText(t.slots))
end

local function makeTalisman(raws, slots)
    local skills = {}
    for _, raw in ipairs(raws) do
        if raw and raw ~= 0 then skills[#skills + 1] = raw end
    end
    table.sort(skills, function(a, b) return a > b end)
    return { skills = skills, slots = slots or 0 }
end

local function signature(t)
    return table.concat(t.skills, ",") .. "|" .. tostring(t.slots)
end

local function readWork(work)
    if not work then return nil end
    if work:get_Category() ~= TALISMAN_CATEGORY then return nil end
    local list = work.BowgunCustomizeId
    if not list then return nil end
    local raws = { list:get_Item(0), list:get_Item(1), list:get_Item(2) }
    local t = makeTalisman(raws, list:get_Item(3))
    t.list = list
    t.raws = raws
    t.kind = work.FreeVal0
    t.rawkey = string.format("%d:%d:%d:%d", raws[1] or 0, raws[2] or 0, raws[3] or 0, t.slots)
    return t
end

local function setValue(list, index, value)
    local ok = pcall(function() list:set_Item(index, value) end)
    if not ok then
        ok = pcall(function() list[index] = value end)
    end
    return ok
end

local function getBox()
    local sd = sdk.get_managed_singleton("app.SaveDataManager")
    if not sd then return nil end
    local ok, box = pcall(function()
        local ud = sd:getCurrentUserSaveData()
        return ud and ud._Equip and ud._Equip._EquipBox or nil
    end)
    if ok then return box end
    return nil
end

local function scanBox(box)
    local result = {}
    local count = box:get_Count()
    for i = 0, count - 1 do
        local t = readWork(box:get_Item(i))
        if t then result[i] = t end
    end
    return result
end

local function windowStart()
    local hours = tonumber(S.window_hours) or 24
    if hours <= 0 then
        local d = os.date("*t")
        d.hour, d.min, d.sec = 0, 0, 0
        return os.time(d)
    end
    return os.time() - hours * 3600
end

local function recordHistory(t, swapped)
    DATA.history[#DATA.history + 1] = {
        sig = signature(t), t = os.time(), swapped = swapped or false,
        skills = t.skills, slots = t.slots,
    }
    local cutoff = os.time() - HISTORY_MAX_AGE
    local kept = {}
    for _, h in ipairs(DATA.history) do
        if h.t >= cutoff then kept[#kept + 1] = h end
    end
    while #kept > HISTORY_LIMIT do table.remove(kept, 1) end
    DATA.history = kept
    markDirty()
end

local function staticValues(type_name)
    local def = sdk.find_type_definition(type_name)
    if not def then return nil end
    local by_name = {}
    for _, f in ipairs(def:get_fields()) do
        if f:is_static() then
            local ok, v = pcall(function() return f:get_data(nil) end)
            if ok and type(v) == "number" then by_name[f:get_name()] = v end
        end
    end
    return by_name
end

local enum_maps = {}
local function fixedToEnum(enum_name, value)
    local map = enum_maps[enum_name]
    if map == nil then
        map = false
        local plain, fixed = staticValues(enum_name), staticValues(enum_name .. "_Fixed")
        if plain and fixed then
            map = {}
            for name, v in pairs(fixed) do
                if plain[name] ~= nil then map[v] = plain[name] end
            end
        end
        enum_maps[enum_name] = map
    end
    if map then return map[value] end
    return value
end

local function eachValue(arr, fn)
    if arr == nil then return end
    local ok, elems = pcall(function() return arr:get_elements() end)
    if ok and type(elems) == "table" then
        for _, e in ipairs(elems) do fn(e) end
        return
    end
    local okc, count = pcall(function() return arr:get_Count() end)
    if not okc or type(count) ~= "number" then return end
    for i = 0, count - 1 do
        local oki, e = pcall(function() return arr:get_Item(i) end)
        if oki and e then fn(e) end
    end
end

local function addPoint(map, key, point)
    local set = map[key]
    if not set then
        set = {}
        map[key] = set
    end
    set[point] = true
end

local function addListed(map, point, value)
    local list = map[point]
    if not list then
        list = { seen = {} }
        map[point] = list
    end
    if not list.seen[value] then
        list.seen[value] = true
        list[#list + 1] = value
    end
end

local function slotValue(types, levels)
    if levels[1] == 0 then return 0 end
    local value = levels[1] * 1000 + levels[2] * 100 + levels[3] * 10
    if types[1] == 0 then
        if levels[2] == 0 and levels[3] == 0 then return value + 3 end
        return value + 1
    end
    return value
end

local function buildRules()
    local mgr = sdk.get_managed_singleton("app.VariousDataManager")
    local st = mgr and mgr._Setting
    if not st or not st._RandomAmuletPtTable or not st._RandomAmuletLotSkillTable or not st._RandomAmuletAccSlot then
        return nil, "the game's talisman tables are not loaded yet"
    end
    local r = { combos = {}, skillPoints = { [0] = { [0] = true } }, byPoint = {}, slotPoints = {}, slotsByPoint = {} }
    addListed(r.byPoint, 0, 0)
    eachValue(st._RandomAmuletPtTable._Values, function(d)
        local kind = fixedToEnum("app.ArmorDef.AmuletType", d._AmuletType._Value)
        if kind ~= nil then
            r.combos[kind] = r.combos[kind] or {}
            table.insert(r.combos[kind], { d._SkillPt_01, d._SkillPt_02, d._SkillPt_03, d._SlotPt })
        end
    end)
    eachValue(st._RandomAmuletLotSkillTable._Values, function(d)
        local id = fixedToEnum("app.HunterDef.Skill", d._SkillType)
        if id ~= nil and id > 0 then
            local raw = d._SkillLv * 1000 + id
            addPoint(r.skillPoints, raw, d._SkillPt)
            addListed(r.byPoint, d._SkillPt, raw)
        end
    end)
    eachValue(st._RandomAmuletAccSlot._Values, function(d)
        local types = {
            fixedToEnum("app.EquipDef.ACCESSORY_TYPE", d._SlotType01),
            fixedToEnum("app.EquipDef.ACCESSORY_TYPE", d._SlotType02),
            fixedToEnum("app.EquipDef.ACCESSORY_TYPE", d._SlotType03),
        }
        local levels = {
            fixedToEnum("app.EquipDef.SlotLevel", d._SlotLevel01) or 0,
            fixedToEnum("app.EquipDef.SlotLevel", d._SlotLevel02) or 0,
            fixedToEnum("app.EquipDef.SlotLevel", d._SlotLevel03) or 0,
        }
        local value = slotValue(types, levels)
        addPoint(r.slotPoints, value, d._SlotPt)
        addListed(r.slotsByPoint, d._SlotPt, value)
    end)
    if next(r.combos) == nil or next(r.slotPoints) == nil then
        return nil, "the game's talisman tables came back empty"
    end
    return r
end

local Rules, RulesError, rules_retry_at = nil, nil, 0
local function ensureRules()
    if Rules then return Rules end
    local now = os.clock()
    if now < rules_retry_at then return nil end
    rules_retry_at = now + RULES_RETRY
    local ok, rules, reason = pcall(buildRules)
    if ok and rules then
        Rules, RulesError = rules, nil
    else
        local msg = ok and reason or tostring(rules)
        if msg ~= RulesError then log.error("[TalismanPity] talisman tables could not be read: " .. tostring(msg)) end
        RulesError = msg
    end
    return Rules
end

local NO_POINTS = {}
local function isValid(kind, raws, slot)
    local combos = Rules.combos[kind]
    if not combos then return false end
    local used = {}
    for k = 1, SKILL_COUNT do
        local raw = raws[k] or 0
        if raw ~= 0 then
            if used[raw % 1000] or not Rules.skillPoints[raw] then return false end
            used[raw % 1000] = true
        end
    end
    local p1 = Rules.skillPoints[raws[1] or 0] or NO_POINTS
    local p2 = Rules.skillPoints[raws[2] or 0] or NO_POINTS
    local p3 = Rules.skillPoints[raws[3] or 0] or NO_POINTS
    local ps = Rules.slotPoints[slot] or NO_POINTS
    for _, c in ipairs(combos) do
        if p1[c[1]] and p2[c[2]] and p3[c[3]] and ps[c[4]] then return true end
    end
    return false
end

local function seenCounts()
    local since = windowStart()
    local seen = {}
    for _, h in ipairs(DATA.history) do
        if h.t >= since and h.sig then seen[h.sig] = (seen[h.sig] or 0) + 1 end
    end
    return seen
end

local function candidateFrom(raws, slots)
    local t = makeTalisman(raws, slots)
    t.raws = { raws[1] or 0, raws[2] or 0, raws[3] or 0 }
    return t
end

local function poolPick(kind, owned, seen, min_count)
    local unseen, rest = {}, {}
    for _, c in ipairs(DATA.pool) do
        if type(c) == "table" and type(c.raw) == "table" then
            local t = candidateFrom(c.raw, tonumber(c.slots) or 0)
            local sig = signature(t)
            if #t.skills >= min_count and not owned[sig] and isValid(kind, t.raws, t.slots) then
                if (seen[sig] or 0) == 0 then unseen[#unseen + 1] = t else rest[#rest + 1] = t end
            end
        end
    end
    if #unseen > 0 then return unseen[math.random(#unseen)], "from your list" end
    if #rest > 0 then return rest[math.random(#rest)], "from your list" end
    return nil, nil
end

local function generate(kind, owned, seen, min_count)
    local combos = Rules.combos[kind]
    if not combos or #combos == 0 then return nil, nil end
    local fallback = nil
    for _ = 1, GENERATE_TRIES do
        local c = combos[math.random(#combos)]
        local raws, used, ok = {}, {}, true
        for k = 1, SKILL_COUNT do
            local list = Rules.byPoint[c[k]]
            local pick = nil
            if list and #list > 0 then
                for _ = 1, 8 do
                    local raw = list[math.random(#list)]
                    if raw == 0 or not used[raw % 1000] then
                        pick = raw
                        break
                    end
                end
            end
            if pick == nil then
                ok = false
                break
            end
            if pick ~= 0 then used[pick % 1000] = true end
            raws[k] = pick
        end
        local slots = ok and Rules.slotsByPoint[c[4]]
        if slots and #slots > 0 then
            local t = candidateFrom(raws, slots[math.random(#slots)])
            local sig = signature(t)
            if #t.skills >= min_count and not owned[sig] and isValid(kind, t.raws, t.slots) then
                if (seen[sig] or 0) == 0 then return t, "new roll you do not own" end
                fallback = fallback or t
            end
        end
    end
    if fallback then return fallback, "roll you do not own" end
    return nil, nil
end

local swap_log = {}
local function logSwap(msg)
    table.insert(swap_log, 1, os.date("%H:%M:%S") .. "  " .. msg)
    while #swap_log > 30 do table.remove(swap_log) end
    log.info("[TalismanPity] " .. msg)
end

local function writeRaws(list, raws, slots)
    local ok = true
    for i = 0, SKILL_COUNT - 1 do
        ok = setValue(list, i, raws[i + 1] or 0) and ok
    end
    return setValue(list, 3, slots) and ok
end

local function swapReason(t, sig, owned, seen)
    local times = seen[sig] or 0
    if times >= math.max(1, tonumber(S.threshold) or 2) then
        return string.format("seen %dx in window", times)
    end
    local limit = tonumber(S.own_limit) or 0
    local had = (owned[sig] or 1) - 1
    if limit > 0 and had >= limit then
        return string.format("you already own %d", had)
    end
    return nil
end

local function handleNew(idx, t, owned, seen)
    local sig = signature(t)
    local why = S.enabled and swapReason(t, sig, owned, seen)
    if why and ensureRules() and Rules.combos[t.kind] then
        local min_count = #t.skills
        local replacement, how = poolPick(t.kind, owned, seen, min_count)
        if not replacement then replacement, how = generate(t.kind, owned, seen, min_count) end
        if replacement then
            local original = { t.raws[1] or 0, t.raws[2] or 0, t.raws[3] or 0 }
            local original_slots = t.slots
            local wrote = writeRaws(t.list, replacement.raws, replacement.slots)
            local check = {}
            for i = 0, SKILL_COUNT - 1 do check[#check + 1] = t.list:get_Item(i) end
            local now_slots = t.list:get_Item(3)
            local stuck = wrote and now_slots == replacement.slots
            for k = 1, SKILL_COUNT do
                if check[k] ~= (replacement.raws[k] or 0) then stuck = false end
            end
            if stuck then
                local now = makeTalisman(check, now_slots)
                logSwap(string.format("#%d %s: %s  ->  %s (%s)", idx, why, describe(t), describe(now), how))
                now.list = t.list
                now.raws = check
                now.kind = t.kind
                now.rawkey = string.format("%d:%d:%d:%d", check[1] or 0, check[2] or 0, check[3] or 0, now_slots)
                recordHistory(now, true)
                local new_sig = signature(now)
                owned[sig] = (owned[sig] or 1) - 1
                owned[new_sig] = (owned[new_sig] or 0) + 1
                seen[new_sig] = (seen[new_sig] or 0) + 1
                return now
            end
            writeRaws(t.list, original, original_slots)
            logSwap(string.format("#%d swap FAILED, the reward was put back (%s)", idx, describe(t)))
        else
            logSwap(string.format("#%d %s, but no valid talisman of the same rarity that you do not own was found (%s)", idx, why, describe(t)))
        end
    elseif why and not Rules then
        logSwap(string.format("#%d %s, but the talisman rules could not be read, so it was kept (%s)", idx, why, describe(t)))
    end

    recordHistory(t, false)
    seen[sig] = (seen[sig] or 0) + 1
    return t
end

local baseline = nil
local armed_until = 0
local armed = false
local next_poll = 0
local last_box_id = nil
local last_scan_count = 0
local meld_armed = false
local melding = false
local choosing = false
local chosen_until = 0
local screens = {}
local screens_next = 0
local screens_seen = false
local screen_check_at = 0
local screen_error = nil

local function resolveScreens(now)
    if now < screens_next then return end
    screens_next = now + SCREEN_RESOLVE
    local gm = sdk.get_managed_singleton("app.GUIManager")
    local all = gm and gm:get_field("_AllGUI")
    if not all then return end
    local found = {}
    for i = 0, all:get_size() - 1 do
        local gui = all:get_element(i)
        local def = gui and gui:get_type_definition()
        local name = def and def:get_full_name()
        if name == SCREEN_MELD or name == SCREEN_MELD_RESULT or name == SCREEN_CHOSEN then
            found[name] = gui
            screens_seen = true
        end
    end
    screens = found
end

local function visible(name)
    local gui = screens[name]
    return gui ~= nil and gui:call("get_IsVisible") == true
end

local function updateScreens(now)
    resolveScreens(now)
    if visible(SCREEN_CHOSEN) then chosen_until = now + CHOSEN_TAIL end
    choosing = now < chosen_until
    melding = S.meld_counts and not choosing and (visible(SCREEN_MELD) or visible(SCREEN_MELD_RESULT))
end

local function isFixed(t)
    return Rules ~= nil and Rules.combos[t.kind] == nil
end

local function boxId(box)
    local ok, addr = pcall(function() return box:get_address() end)
    if ok and addr then return addr end
    return tostring(box)
end

local function keyCounts(talismans)
    local counts, total = {}, 0
    for _, t in pairs(talismans) do
        counts[t.rawkey] = (counts[t.rawkey] or 0) + 1
        total = total + 1
    end
    return counts, total
end

local function poll(box)
    local current = scanBox(box)
    if baseline == nil then
        baseline = current
        return
    end
    last_scan_count = 0
    ensureRules()
    local cur_keys, cur_total = keyCounts(current)
    local base_keys, base_total = keyCounts(baseline)
    local room = cur_total - base_total
    local fresh = {}
    for idx, t in pairs(current) do
        if baseline[idx] == nil and #t.skills >= (tonumber(S.min_skills) or 2) and not isFixed(t) then
            fresh[#fresh + 1] = idx
        end
    end
    table.sort(fresh)
    local new_idx = {}
    for _, idx in ipairs(fresh) do
        local key = current[idx].rawkey
        if #new_idx < room and (cur_keys[key] or 0) > (base_keys[key] or 0) then
            new_idx[#new_idx + 1] = idx
            cur_keys[key] = cur_keys[key] - 1
        end
    end
    if choosing then
        if #new_idx > 0 then logSwap(string.format("%d talismans you picked at the Melding Pot were left alone", #new_idx)) end
        baseline = current
        return
    end
    if #new_idx > MASS_NEW and not meld_armed then
        logSwap(string.format("%d talismans arrived at once, so nothing was swapped or counted (a box reload or a big move)", #new_idx))
        baseline = current
        return
    end
    local owned, seen = {}, seenCounts()
    for _, t in pairs(current) do
        local sig = signature(t)
        owned[sig] = (owned[sig] or 0) + 1
    end
    for _, idx in ipairs(new_idx) do
        current[idx] = handleNew(idx, current[idx], owned, seen)
        last_scan_count = last_scan_count + 1
    end
    baseline = current
end

local function arm()
    if not S.enabled then return end
    armed = true
    armed_until = math.max(armed_until, os.clock() + (tonumber(S.arm_seconds) or 600))
    next_poll = 0
end

local function armMelding(now)
    if not armed then next_poll = 0 end
    armed = true
    meld_armed = true
    armed_until = math.max(armed_until, now + MELD_TAIL)
end

local function hookClear(type_name, method_name)
    local def = sdk.find_type_definition(type_name)
    local method = def and def:get_method(method_name)
    if not method then return false end
    sdk.hook(method, function(args) end, function(retval)
        arm()
        return retval
    end)
    return true
end

local hooked_music = hookClear("app.MissionMusicManager.QuestMusicManager", "onQuestClear")
local hooked_state = hookClear("app.cQuestClear", "enter()")
local hooked = hooked_music or hooked_state

re.on_frame(function()
    local now = os.clock()
    if config_dirty and now >= config_save_at then
        config_dirty = false
        json.dump_file(CONF, DATA)
    end
    if not S.enabled then return end

    local box = getBox()
    if not box then
        baseline = nil
        return
    end
    local id = boxId(box)
    if id ~= last_box_id then
        last_box_id = id
        baseline = nil
        armed = false
        meld_armed = false
    end

    if now >= screen_check_at then
        screen_check_at = now + SCREEN_CHECK
        local ok, err = pcall(updateScreens, now)
        if not ok then
            melding, choosing = false, false
            if screen_error == nil then log.error("[TalismanPity] Melding Pot screens could not be read: " .. tostring(err)) end
            screen_error = tostring(err)
        end
        if melding then armMelding(now) end
        if choosing and not (S.watch_always or armed) then
            local scanned, res = pcall(scanBox, box)
            if scanned then baseline = res end
        end
    end

    local watching = S.watch_always or armed
    if watching then
        if now >= next_poll then
            next_poll = now + POLL_ARMED
            local ok, err = pcall(poll, box)
            if not ok then log.error("[TalismanPity] poll failed: " .. tostring(err)) end
        end
        if armed and now > armed_until then
            armed = false
            meld_armed = false
        end
    elseif now >= next_poll then
        next_poll = now + POLL_IDLE
        local ok, res = pcall(scanBox, box)
        if ok then baseline = res end
    end
end)

re.on_draw_ui(function()
    if not imgui.tree_node("Talisman Pity") then return end
    local changed

    changed, S.enabled = imgui.checkbox("Enable", S.enabled)
    if changed then markDirty() end

    changed, S.threshold = imgui.slider_int("Swap after this many repeats", S.threshold, 1, 10)
    if changed then markDirty() end

    changed, S.window_hours = imgui.slider_int("Window in hours (0 = today)", S.window_hours, 0, 168)
    if changed then markDirty() end

    changed, S.arm_seconds = imgui.slider_int("Watch seconds after quest clear", S.arm_seconds, 30, 1800)
    if changed then markDirty() end

    changed, S.own_limit = imgui.slider_int("Also swap when you already own this many identical (0 = off)", S.own_limit, 0, 10)
    if changed then markDirty() end

    changed, S.min_skills = imgui.slider_int("Minimum skills to count", S.min_skills, 1, 3)
    if changed then markDirty() end

    changed, S.meld_counts = imgui.checkbox("Count melded talismans (random melding at the Melding Pot)", S.meld_counts)
    if changed then markDirty() end

    changed, S.watch_always = imgui.checkbox("Watch all the time (not only after quests and melding)", S.watch_always)
    if changed then markDirty() end

    imgui.text("The replacement is a valid talisman of the same rarity that you do not own. Talismans you already had are never changed.")
    imgui.text("Crafted talismans and ones you pick yourself at the Melding Pot are never touched.")
    ensureRules()
    if Rules then
        imgui.text("Talisman rules: read from the game")
    else
        imgui.text("Talisman rules: could not be read (" .. tostring(RulesError or "not tried yet") .. "), nothing is swapped")
    end
    if hooked_music and hooked_state then
        imgui.text("Quest clear hooks: both active (quests and field surveys)")
    elseif hooked then
        imgui.text("Quest clear hooks: 1 of 2 active, quest rewards are still watched")
    else
        imgui.text("Quest clear hooks: NOT found, enable 'Watch all the time'")
    end
    if screen_error then
        imgui.text("Melding Pot: screens NOT readable, melded talismans are not counted")
    elseif choosing then
        imgui.text("Melding Pot: picking a chosen talisman, left alone")
    elseif melding then
        imgui.text("Melding Pot: random melding open, results are watched")
    elseif screens_seen then
        imgui.text("Melding Pot: closed")
    else
        imgui.text("Melding Pot: not opened yet this session")
    end
    imgui.text(meld_armed and "Status: watching melding results" or armed and "Status: watching for quest rewards" or S.watch_always and "Status: watching all the time" or "Status: idle")

    local window_total = 0
    local since = windowStart()
    for _, h in ipairs(DATA.history) do
        if h.t >= since then window_total = window_total + 1 end
    end
    imgui.text(string.format("Received in window: %d   Logged total: %d   Custom pool: %d",
        window_total, #DATA.history, #DATA.pool))

    if imgui.button("Clear history") then
        DATA.history = {}
        markDirty()
    end

    if imgui.tree_node("Recent swaps (this session)") then
        if #swap_log == 0 then imgui.text("None yet") end
        for _, line in ipairs(swap_log) do imgui.text(line) end
        imgui.tree_pop()
    end

    imgui.tree_pop()
end)

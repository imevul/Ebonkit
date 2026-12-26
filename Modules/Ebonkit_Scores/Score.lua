-- Ebonkit: gear score, player score and the Torment they point to.
--
-- Everything is counted in budget points: 1 point = 1 point of a primary attribute, at the rates
-- the server gives its own stat echoes (2 spell power, 3 attack power, 8 armor; a rating point is
-- worth 1.6). Resonance scores echoes in the same currency, so gear and build add up:
--     player score = gear score + build score
-- The Torment is an estimate from the two parts. See Torment() for what it assumes.

local ADDON, ns = "Ebonkit", Ebonkit

local M = {}
table.insert(ns.modules, M)
ns.Score = M

local floor, max, min, sqrt = math.floor, math.max, math.min, math.sqrt
local pairs, ipairs, tonumber, type = pairs, ipairs, tonumber, type

local LABEL = "Gear score"

-- ── What a point of each item stat is worth ──────────────────────────────────
-- GetItemStats key -> { stat, points per point }. The keys are the names of the client's global
-- strings, not their text, so the server's renamed tooltips (Versatility, Mastery) do not matter.
local STATS = {
    ITEM_MOD_STRENGTH_SHORT  = { "str", 1 },
    ITEM_MOD_AGILITY_SHORT   = { "agi", 1 },
    ITEM_MOD_STAMINA_SHORT   = { "sta", 1 },
    ITEM_MOD_INTELLECT_SHORT = { "int", 1 },
    ITEM_MOD_SPIRIT_SHORT    = { "spi", 1 },
    ITEM_MOD_ATTACK_POWER_SHORT        = { "ap", 1 / 3 },
    ITEM_MOD_RANGED_ATTACK_POWER_SHORT = { "rap", 1 / 3 },
    ITEM_MOD_SPELL_POWER_SHORT         = { "sp", 1 / 2 },
    ITEM_MOD_SPELL_DAMAGE_DONE_SHORT   = { "sp", 1 / 2 },
    ITEM_MOD_SPELL_HEALING_DONE_SHORT  = { "sp", 1 / 4 },
    ITEM_MOD_SPELL_PENETRATION_SHORT   = { "sp", 1 / 2 },
    ITEM_MOD_CRIT_RATING_SHORT         = { "crit", 1.6 },
    ITEM_MOD_CRIT_MELEE_RATING_SHORT   = { "crit", 1.6 },
    ITEM_MOD_CRIT_RANGED_RATING_SHORT  = { "crit", 1.6 },
    ITEM_MOD_CRIT_SPELL_RATING_SHORT   = { "crit", 1.6 },
    ITEM_MOD_HASTE_RATING_SHORT        = { "haste", 1.6 },
    ITEM_MOD_HASTE_MELEE_RATING_SHORT  = { "haste", 1.6 },
    ITEM_MOD_HASTE_RANGED_RATING_SHORT = { "haste", 1.6 },
    ITEM_MOD_HASTE_SPELL_RATING_SHORT  = { "haste", 1.6 },
    ITEM_MOD_HIT_RATING_SHORT          = { "hit", 1.6 },
    ITEM_MOD_HIT_MELEE_RATING_SHORT    = { "hit", 1.6 },
    ITEM_MOD_HIT_RANGED_RATING_SHORT   = { "hit", 1.6 },
    ITEM_MOD_HIT_SPELL_RATING_SHORT    = { "hit", 1.6 },
    ITEM_MOD_EXPERTISE_RATING_SHORT         = { "exp", 1.6 },
    ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT = { "arp", 1.6 },
    ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = { "vers", 1 },   -- Versatility on this server
    ITEM_MOD_RESILIENCE_RATING_SHORT    = { "mast", 1 },   -- Mastery on this server
    ITEM_MOD_DODGE_RATING_SHORT = { "avoid", 1.6 },
    ITEM_MOD_PARRY_RATING_SHORT = { "avoid", 1.6 },
    ITEM_MOD_BLOCK_RATING_SHORT = { "avoid", 1.6 },
    ITEM_MOD_BLOCK_VALUE_SHORT  = { "bv", 1 / 3 },
    ITEM_MOD_MANA_REGENERATION_SHORT = { "mana", 2 },
    ITEM_MOD_POWER_REGEN0_SHORT      = { "mana", 2 },
    ITEM_MOD_MANA_SHORT   = { "mana", 0.05 },
    ITEM_MOD_HEALTH_SHORT = { "hp", 0.1 },
}

local ARMOR_KEY, DPS_KEY = "RESISTANCE0_NAME", "ITEM_MOD_DAMAGE_PER_SECOND_SHORT"

-- A point of weapon damage per second does what 14 attack power does. Half of that is counted:
-- only white hits get all of it.
local DPS_POINTS = 14 / 3 / 2
-- Armor is worth its full rate to those who stand in front, a quarter to everybody else.
local ARMOR_POINTS, ARMOR_SHARE = 1 / 8, 0.25
-- A gem by its quality (uncommon, rare, epic), as the primary attribute it would give.
local GEM_POINTS, GEM_DEFAULT = { [2] = 12, [3] = 16, [4] = 20 }, 10
-- An affix: two Common stat echoes per rank. This is an estimate, the effects are server scripts.
local AFFIX_ECHOES_PER_RANK = 2

local CLASS_BIT = {
    WARRIOR = 1, PALADIN = 2, HUNTER = 4, ROGUE = 8, PRIEST = 16, DEATHKNIGHT = 32, SHAMAN = 64,
    MAGE = 128, WARLOCK = 256, DRUID = 1024,
}

-- How much of a stat each kind of character gets out of it, used when Resonance is not there
-- to tell (the same shares as Resonance's own).
local USE_PHYSICAL = { sp = 0.15, int = 0.15, spi = 0, mana = 0.3, bv = 0.15, avoid = 0.5 }
local USE_HYBRID   = { sp = 0.4, int = 0.4, spi = 0.1, mana = 0.6, bv = 0.15, avoid = 0.5 }
local USE_CASTER   = { ap = 0, str = 0, agi = 0.05, arp = 0, exp = 0, bv = 0, avoid = 0.5 }

local function Unit(level) return 10 + 0.2 * level end

-- ── The character the scores are for ─────────────────────────────────────────
local context, contextAt = nil, 0

local function Context()
    local now = GetTime()
    if context and now - contextAt < 1 then return context end
    local _, class = UnitClass("player")
    local level = UnitLevel("player") or 1
    local c = { class = class, level = level, unit = Unit(level), classBit = CLASS_BIT[class] }

    local profile
    if Resonance and Resonance.Context then
        local ok, result = pcall(Resonance.Context)
        if ok and type(result) == "table" and type(result.use) == "table" then profile = result end
    end
    if profile then
        c.use, c.role, c.resonance = profile.use, profile.roleKey, true
    else
        local sp = GetSpellBonusHealing and GetSpellBonusHealing() or 0
        for school = 2, 7 do sp = max(sp, GetSpellBonusDamage(school) or 0) end
        local base, pos, neg = UnitAttackPower("player")
        local ap = (base or 0) + (pos or 0) + (neg or 0)
        local hybrid = class == "PALADIN" or class == "SHAMAN" or class == "DRUID"
        local caster = class == "MAGE" or class == "WARLOCK" or class == "PRIEST" or (hybrid and sp / 2 > ap / 3)
        if caster then
            c.use, c.role = USE_CASTER, "caster"
        else
            c.use, c.role = hybrid and USE_HYBRID or USE_PHYSICAL, class == "HUNTER" and "ranged" or "melee"
        end
    end
    c.tank = c.role == "tank" or c.role == "bruiser"
    context, contextAt = c, now
    return c
end

-- ── One item ─────────────────────────────────────────────────────────────────
local RANGED = { INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true, INVTYPE_THROWN = true }

-- Share of a weapon's damage the character uses: none for casters, the ranged weapon alone for
-- hunters, the hand weapons for the others (the off hand hits for half).
local function WeaponShare(equipLoc, slot, c)
    if c.role == "caster" or c.role == "healer" then return 0 end
    local ranged = RANGED[equipLoc]
    if c.role == "ranged" then return ranged and 1 or 0 end
    if ranged then return 0 end
    if slot == 17 or equipLoc == "INVTYPE_WEAPONOFFHAND" then return 0.5 end
    return 1
end

-- The affix an item carries: its points for this character, its family and its rank.
local function Affix(link, equipLoc, c)
    local db = ProjectEbonhold and ProjectEbonhold.AffixDatabase
    if not (db and db.GetByEnchant) then return 0 end
    -- the affix is the item's random property, the 7th number of its link
    local property = tonumber(link:match("item:%-?%d+:%-?%d+:%-?%d+:%-?%d+:%-?%d+:%-?%d+:(%-?%d+)"))
    if not property or property <= 0 then return 0 end
    local family, _, familyId, rank = db.GetByEnchant(property)
    if type(family) ~= "table" then return 0 end
    rank = tonumber(rank) or 1
    local mask = tonumber(family.classMask) or 0
    if mask ~= 0 and c.classBit and bit.band(mask, c.classBit) == 0 then
        return 0, familyId, rank, family.name
    end
    local points = rank * AFFIX_ECHOES_PER_RANK * c.unit
    if equipLoc == "INVTYPE_2HWEAPON" then points = points * 2 end   -- a two-hander doubles its affix
    return points, familyId, rank, family.name
end

local scratch = {}

-- Points of one item for this character.
-- slot: the inventory slot it is worn in, when it is worn.
-- Returns base (stats, armor, weapon damage, gems), affix points, affix family id; nil when the
-- client does not have the item's data yet.
function M.ItemScore(link, slot, c)
    if type(link) ~= "string" or not GetItemStats then return nil end
    c = c or Context()
    for key in pairs(scratch) do scratch[key] = nil end
    local stats = GetItemStats(link, scratch)
    if type(stats) ~= "table" then return nil end
    local _, _, _, _, _, _, _, _, equipLoc = GetItemInfo(link)

    local use = c.use
    local points = 0
    for key, value in pairs(stats) do
        local stat = STATS[key]
        if stat and type(value) == "number" and value > 0 then
            local share = use[stat[1]]
            if stat[1] == "rap" then share = c.role == "ranged" and 1 or 0 end
            points = points + value * stat[2] * (share or 1)
        end
    end
    local armor = tonumber(stats[ARMOR_KEY])
    if armor and armor > 0 then
        points = points + armor * ARMOR_POINTS * (c.tank and 1 or ARMOR_SHARE)
    end
    local dps = tonumber(stats[DPS_KEY])
    if dps and dps > 0 then
        points = points + dps * DPS_POINTS * WeaponShare(equipLoc, slot, c)
    end
    if GetItemGem then
        for i = 1, 3 do
            local _, gem = GetItemGem(link, i)
            if gem then
                local _, _, quality = GetItemInfo(gem)
                points = points + (GEM_POINTS[quality or 0] or GEM_DEFAULT)
            end
        end
    end

    local affix, familyId, rank, affixName = Affix(link, equipLoc, c)
    return points, affix, familyId, rank, affixName
end

-- ── The gear worn ────────────────────────────────────────────────────────────
local SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }   -- all but shirt and tabard

-- Returns the gear score, the average item level (counted the way the server's raid finder does)
-- and the number of worn items the client could not read yet.
function M.Gear()
    local c = Context()
    local total, levels, count, unread = 0, 0, #SLOTS - 1, 0
    local affixes = {}   -- the same affix on several items counts once: the strongest copy
    for _, slot in ipairs(SLOTS) do
        local link = GetInventoryItemLink("player", slot)
        if link then
            local base, affix, familyId = M.ItemScore(link, slot, c)
            if base then
                total = total + base
                if familyId then
                    affixes[familyId] = max(affixes[familyId] or 0, affix or 0)
                end
            else
                unread = unread + 1
            end
            local _, _, _, itemLevel = GetItemInfo(link)
            levels = levels + (itemLevel or 0)
            if slot == 17 then count = count + 1 end   -- the off hand counts only when worn
        end
    end
    for _, points in pairs(affixes) do total = total + points end
    return floor(total + 0.5), floor(levels / count), unread
end

-- ── The build ────────────────────────────────────────────────────────────────
-- Share of the server's rarity budget an echo is expected to be worth, in Resonance points
-- (100 = one Common stat echo). Only used when Resonance is not loaded.
local function RarityPoints(quality, level)
    quality = tonumber(quality) or 0
    if quality <= 0 then return 100 end
    if quality == 1 then return 150 end
    local rare = 100 * (30 + 1.5 * level) / Unit(level)
    if quality == 2 then return rare end
    if quality == 3 then return rare * 1.8 end
    return rare * 2.7
end

-- Returns the build score, the copies of echoes held, and where the score comes from:
-- "resonance" (every echo scored for this character), "rarity" (Resonance is not loaded: each
-- echo counted at the budget of its rarity) or nil (no echo data at all).
function M.Build()
    local c = Context()
    if Resonance and Resonance.BuildTotal then
        local ok, total, copies, unknown = pcall(Resonance.BuildTotal)
        if ok and type(total) == "number" then
            -- an echo newer than Resonance's data counts as an Uncommon one
            total = total + (tonumber(unknown) or 0) * 150
            return floor(total * c.unit / 100 + 0.5), tonumber(copies) or 0, "resonance"
        end
    end
    local service = ProjectEbonhold and ProjectEbonhold.PerkService
    if not service then return 0, 0, nil end
    local database = ProjectEbonhold.PerkDatabase
    local total, copies = 0, 0
    local function Add(echo)
        if type(echo) ~= "table" then return end
        local quality = echo.quality
        if quality == nil and database and echo.spellId and database[echo.spellId] then
            quality = database[echo.spellId].quality
        end
        local stack = tonumber(echo.stack) or 1
        total = total + RarityPoints(quality, c.level) * stack
        copies = copies + stack
    end
    local granted = service.GetGrantedPerks and service.GetGrantedPerks()
    if type(granted) == "table" then
        for _, list in pairs(granted) do
            if type(list) == "table" then
                for _, echo in ipairs(list) do Add(echo) end
            end
        end
    end
    local locked = service.GetLockedPerks and service.GetLockedPerks()
    if type(locked) == "table" then
        for _, echo in ipairs(locked) do Add(echo) end
    end
    return floor(total * c.unit / 100 + 0.5), copies, "rarity"
end

-- ── The Torment ──────────────────────────────────────────────────────────────
-- An estimate. What it assumes, none of which the server confirms:
--   * A Torment is as hard as the square root of (monster health x monster damage), read from the
--     server's own dungeon figures: Torment I 1.8 times Normal, X about 40, XXX about 650.
--   * Gear is measured against the gear a level 80 character needs to start raiding (item level
--     213), whatever the character's level: Torments are level 80 content. It counts with its
--     6th power, so a tenth more gear is worth about one more Torment at the low end.
--   * A character with exactly that gear and a typical build stands at the door of Torment I:
--     killing one raid boss is what opens it.
--   * The build is measured against a typical one: as many picks as the character has levels, each
--     the best of three echoes its class can be offered (Resonance works that out per class and
--     specialization, which keeps classes comparable). It counts with its 3rd power.
-- Both yardsticks were set on one character seen in game on 2026-12-24 (see GEAR_REFERENCE and
-- PICK_SHARE). The skill tree, class trees and Prestige are in neither. The options have a
-- correction for that: a number of Torment levels added to the result.
local GEAR_POWER, BUILD_POWER = 6, 3
local MAX_TORMENT = 30
-- Share of the best-of-three yardstick a real build reaches: copies of one echo are worth less
-- each time, and the rarer echoes come up less often than the common ones. The one build measured
-- in game (69 picks, chosen with Resonance's scores) reached 0.47.
local PICK_SHARE = 0.5

-- Dungeon monsters: health and melee damage, times Normal, as the server's interface had them
-- on 2026-12-24 (ProjectEbonhold.TormentTierData). Used when that table cannot be read.
local DIFFICULTY = {
    { 1.82, 1.75 }, { 3.32, 3.05 }, { 6.05, 5.32 }, { 11.0, 9.29 }, { 14.3, 11.2 },
    { 18.4, 13.5 }, { 23.8, 16.3 }, { 30.8, 19.6 }, { 39.8, 23.7 }, { 57.1, 28.6 },
    { 63.9, 33.7 }, { 71.4, 39.8 }, { 79.8, 46.9 }, { 89.2, 55.4 }, { 99.8, 65.3 },
    { 112, 77.1 }, { 125, 91.0 }, { 139, 107 }, { 156, 127 }, { 174, 149 },
    { 195, 176 }, { 218, 208 }, { 244, 246 }, { 272, 290 }, { 304, 342 },
    { 340, 404 }, { 380, 476 }, { 425, 562 }, { 476, 663 }, { 532, 782 },
}

local function Difficulty(torment)
    local hp, damage
    local tiers = ProjectEbonhold and ProjectEbonhold.TormentTierData
    local tier = type(tiers) == "table" and tiers[torment + 1]   -- tier 1 is Normal
    local scaling = type(tier) == "table" and tier.scaling
    if type(scaling) == "table" then
        hp, damage = tonumber(scaling.dungeon_add_hp_mul), tonumber(scaling.dungeon_add_melee_mul)
    end
    if not (hp and damage and hp > 1 and damage > 1) then
        hp, damage = DIFFICULTY[torment][1], DIFFICULTY[torment][2]
    end
    return sqrt(hp * damage)
end

-- Gear score of item level 213 in every slot (what the server asks before raiding), with the
-- affixes and gems such gear carries, before weapon damage and armor. Scaled from one character
-- measured in game: a cloth caster at item level 204 scored 4,549, so 213 is taken as
-- 4,549 x 213 / 204 = 4,750 (50 of it armor). The other classes are not measured.
local GEAR_REFERENCE = 4700
-- What weapon damage and armor add to that, as this module counts them.
local WEAPON_REFERENCE = 400
local ARMOR_REFERENCE = {
    WARRIOR = 310, PALADIN = 310, DEATHKNIGHT = 310, HUNTER = 175, SHAMAN = 175,
    ROGUE = 90, DRUID = 90, MAGE = 50, WARLOCK = 50, PRIEST = 50,
}

local function GearReference(c)
    local weapon = (c.role == "caster" or c.role == "healer") and 0 or WEAPON_REFERENCE
    local armor = (ARMOR_REFERENCE[c.class] or 50) * (c.tank and 4 or 1)
    return GEAR_REFERENCE + weapon + armor
end

local function BuildReference(c, source)
    local picks = max(0, min(80, c.level) - 1)
    if source == "resonance" and Resonance and Resonance.ExpectedPick then
        local ok, pick = pcall(Resonance.ExpectedPick)
        if ok and type(pick) == "number" and pick > 0 then
            return picks * pick * PICK_SHARE * c.unit / 100
        end
    end
    -- without Resonance an average pick sits between an Uncommon and a Rare echo
    return picks * (60 + 0.65 * RarityPoints(2, c.level)) * c.unit / 100
end

-- Returns the Torment the scores point to (0 = Normal), how far the character is toward the next
-- one (0 to 1, nil at the top), and the two shares it comes from: gear and build, each against
-- its reference (1 = raid-entry gear, a typical build; both at 1 is the start of Torment I).
function M.Torment(gear, build, source, c)
    c = c or Context()
    local gearShare = max(gear, 0) / GearReference(c)
    local buildShare = 1
    if source then
        -- the constant keeps the first levels, where both numbers are tiny, from swinging
        buildShare = (max(build, 0) + 100) / (BuildReference(c, source) + 100)
    end
    local strength = Difficulty(1) * gearShare ^ GEAR_POWER * buildShare ^ BUILD_POWER

    local raw, hardest, below, above = 0, 1, 1, nil
    for torment = 1, MAX_TORMENT do
        hardest = max(hardest, Difficulty(torment))   -- never easier than the one below
        if strength >= hardest then
            raw, below = torment, hardest
        else
            above = hardest
            break
        end
    end
    local offset = ns.db and ns.db.score and tonumber(ns.db.score.offset) or 0
    local torment = max(0, min(MAX_TORMENT, raw + offset))
    local progress
    if above and torment < MAX_TORMENT and raw + offset >= 0 then
        if above > below and strength > below then
            progress = min(1, math.log(strength / below) / math.log(above / below))
        else
            progress = 0
        end
    end
    return torment, progress, gearShare, buildShare
end

-- ── Everything together ──────────────────────────────────────────────────────
local summary, summaryAt = nil, 0

function M.Invalidate()
    summary, context = nil, nil
end

-- { gear, itemLevel, unread, build, copies, source, player, torment, progress, gearShare, buildShare, level }
function M.Summary()
    local now = GetTime()
    if summary and now - summaryAt < 2 then return summary end
    local c = Context()
    local s = { level = c.level }
    s.gear, s.itemLevel, s.unread = M.Gear()
    s.build, s.copies, s.source = M.Build()
    s.player = s.gear + s.build
    s.torment, s.progress, s.gearShare, s.buildShare = M.Torment(s.gear, s.build, s.source, c)
    summary, summaryAt = s, now
    return s
end

local function SourceNote(s)
    if s.source == "resonance" then return nil end
    if s.source == "rarity" then
        return "Resonance is not loaded: each echo is counted at the budget of its rarity."
    end
    return "No echo data: the build is not counted."
end

-- The Torment the character is on (0 = Normal), nil when the server's interface does not say.
local function CurrentTorment()
    local service = ProjectEbonhold and ProjectEbonhold.HardmodeService
    local tier = service and service.GetCurrentDifficulty and service.GetCurrentDifficulty()
    tier = tonumber(tier)
    if tier and tier >= 1 then return tier - 1 end
end

local function Share(share)
    return floor(share * 100 + 0.5) .. "%"
end

local function AddSummaryLines(tooltip, s)
    tooltip:AddDoubleLine("Gear score", ns.Number(s.gear), 1, 0.82, 0, 1, 1, 1)
    tooltip:AddDoubleLine("Average item level", tostring(s.itemLevel), 0.7, 0.7, 0.7, 0.7, 0.7, 0.7)
    tooltip:AddDoubleLine("Against raid-entry gear (item level 213)", Share(s.gearShare), 0.7, 0.7, 0.7, 0.7, 0.7, 0.7)
    tooltip:AddDoubleLine("Build score", ns.Number(s.build), 1, 0.82, 0, 1, 1, 1)
    tooltip:AddDoubleLine("Echoes held", tostring(s.copies), 0.7, 0.7, 0.7, 0.7, 0.7, 0.7)
    if s.source then
        tooltip:AddDoubleLine("Against a typical build of your level", Share(s.buildShare), 0.7, 0.7, 0.7, 0.7, 0.7, 0.7)
    end
    tooltip:AddDoubleLine("Player score", ns.Number(s.player), 1, 0.82, 0, 0.4, 1, 0.4)
    tooltip:AddLine(" ")
    tooltip:AddDoubleLine("Looks ready for", ns.TormentName(s.torment), 1, 0.82, 0, 1, 0.5, 0.25)
    if s.progress then
        tooltip:AddDoubleLine("Way to " .. ns.TormentName(s.torment + 1), Share(s.progress), 0.7, 0.7, 0.7, 0.7, 0.7, 0.7)
    end
    local current = CurrentTorment()
    if current then
        tooltip:AddDoubleLine("You are on", ns.TormentName(current), 0.7, 0.7, 0.7, 0.7, 0.7, 0.7)
    end
    local note = SourceNote(s)
    if note then tooltip:AddLine(note, 1, 0.5, 0.25, true) end
    if (s.unread or 0) > 0 then
        tooltip:AddLine(s.unread .. " worn item(s) not read yet: look again in a moment.", 1, 0.5, 0.25, true)
    end
    tooltip:AddLine("The Torment is an estimate from gear and echoes only. The skill tree is not counted: correct it in the options if it reads low or high.", 0.6, 0.6, 0.6, true)
end

function ns.ScoreReport()
    M.Invalidate()
    local s = M.Summary()
    ns.Print(("Gear %s (item level %d)  |  Build %s (%d echoes)  |  Player score |cff66ff66%s|r"):format(
        ns.Number(s.gear), s.itemLevel, ns.Number(s.build), s.copies, ns.Number(s.player)))
    local text = ("Gear at %s of raid-entry gear"):format(Share(s.gearShare))
    if s.source then text = text .. (", build at %s of a typical one"):format(Share(s.buildShare)) end
    text = text .. ": looks ready for |cffff8040" .. ns.TormentName(s.torment) .. "|r"
    if s.progress then text = text .. (" (%s of the way to %s)"):format(Share(s.progress), ns.TormentName(s.torment + 1)) end
    local current = CurrentTorment()
    if current then text = text .. ". You are on " .. ns.TormentName(current) end
    ns.Print(text .. ".")
    local note = SourceNote(s)
    if note then ns.Print(note) end
end

-- ── Character sheet ──────────────────────────────────────────────────────────
local sheet

local function UpdateSheet()
    if not sheet then return end
    if not ns.db.score.sheet then
        sheet:Hide()
        return
    end
    sheet:Show()
    if not sheet:IsVisible() then return end
    local s = M.Summary()
    -- the item level plate is narrow (167 wide) and its list cuts off what sticks out: the line
    -- is worded as long as fits, the gear score going first (it is in the tooltip)
    local room = sheet.room or 163
    local gear = "Gear |cffffffff" .. ns.Number(s.gear) .. "|r"
    local player = "|cff66ff66" .. ns.Number(s.player) .. "|r"
    local name = ns.TormentName(s.torment)
    local torment = "|cffff8040" .. name .. "|r"
    local short = "|cffff8040" .. name:gsub("^Torment ", "T ") .. "|r"
    local wordings = {
        gear .. "   Player " .. player .. "   " .. torment,
        "Player " .. player .. "   " .. torment,
        "Player " .. player .. "  " .. short,
        player .. "  " .. short,
    }
    for i, wording in ipairs(wordings) do
        sheet.text:SetText(wording)
        if sheet.text:GetStringWidth() <= room or i == #wordings then break end
    end
    sheet:SetWidth(max(60, min(room, sheet.text:GetStringWidth()) + 4))
end

local function CreateSheet()
    if sheet or not PaperDollFrame then return end
    sheet = CreateFrame("Frame", "EbonkitScoreSheet", PaperDollFrame)
    sheet:SetHeight(14)
    local anchor = CharacterModelFrame or PaperDollFrame
    sheet.room = 200
    if CharacterItemLevelFrame then
        -- this client's sheet has an item level plate in its list of stats: the line sits on top of it
        sheet:SetPoint("BOTTOM", CharacterItemLevelFrame, "TOP", 0, 1)
        local width = CharacterItemLevelFrame:GetWidth() or 0
        sheet.room = (width > 60 and width or 167) - 4
    elseif anchor == PaperDollFrame then
        sheet:SetPoint("TOP", anchor, "TOP", 0, -62)
    else
        sheet:SetPoint("TOP", anchor, "TOP", 0, -28)   -- below the model's rotate buttons
    end
    sheet:SetFrameLevel((anchor:GetFrameLevel() or 1) + 5)
    sheet:EnableMouse(true)
    sheet.text = sheet:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sheet.text:SetPoint("CENTER")
    sheet.text:SetTextColor(1, 0.82, 0)
    sheet:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Ebonkit scores", 1, 1, 1)
        AddSummaryLines(GameTooltip, M.Summary())
        GameTooltip:Show()
    end)
    sheet:SetScript("OnLeave", function() GameTooltip:Hide() end)
    PaperDollFrame:HookScript("OnShow", UpdateSheet)
end

-- ── Item tooltips ────────────────────────────────────────────────────────────
-- equip location -> the slots an item of that kind goes in
local COMPARE = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 },
    INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 },
    INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 },
    INVTYPE_WEAPON = { 16, 17 }, INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 },
    INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 },
    INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 },
}

local function WornScore(slot, c)
    local link = GetInventoryItemLink("player", slot)
    if not link then return 0, nil end
    local base, affix = M.ItemScore(link, slot, c)
    if not base then return nil, link end
    return base + (affix or 0), link
end

-- Points the item would add over what is worn in its place; nil when that cannot be told.
local function Gain(link, equipLoc, score, c)
    local slots = COMPARE[equipLoc]
    local mainLink = GetInventoryItemLink("player", 16)
    local mainLoc = mainLink and select(9, GetItemInfo(mainLink))
    if equipLoc == "INVTYPE_2HWEAPON" then
        -- a two-hander takes the place of both hands
        local main = WornScore(16, c)
        local off = WornScore(17, c)
        if not (main and off) then return nil end
        if mainLink == link then return nil end
        return score - main - off
    end
    if slots[1] == 17 and #slots == 1 and mainLoc == "INVTYPE_2HWEAPON" then return nil end
    if equipLoc == "INVTYPE_WEAPON" and not (c.class == "ROGUE" or c.class == "WARRIOR" or c.class == "DEATHKNIGHT"
        or c.class == "SHAMAN" or c.class == "HUNTER") then
        slots = COMPARE.INVTYPE_WEAPONMAINHAND   -- cannot dual wield: only the main hand
    end
    -- the best of the slots it can go in
    local best
    for _, slot in ipairs(slots) do
        local worn, wornLink = WornScore(slot, c)
        if not worn then return nil end
        if wornLink == link then return nil end   -- this is the item worn
        if not (slot == 17 and mainLoc == "INVTYPE_2HWEAPON") then
            local mine = score
            if slot == 17 and equipLoc == "INVTYPE_WEAPON" then
                -- in the off hand its damage counts for half, like the weapon it would replace
                local base, affix = M.ItemScore(link, 17, c)
                if base then mine = base + (affix or 0) end
            end
            if not best or mine - worn > best then best = mine - worn end
        end
    end
    return best
end

local function HasLine(tooltip)
    local name = tooltip:GetName()
    if not name then return true end
    for i = 2, tooltip:NumLines() do
        local left = _G[name .. "TextLeft" .. i]
        if left and left:GetText() == LABEL then return true end
    end
    return false
end

local function OnTooltipItem(tooltip, compare)
    if not (ns.db and ns.db.score.tooltip) then return end
    local _, link = tooltip:GetItem()
    if type(link) ~= "string" then return end
    local _, _, _, _, _, _, _, _, equipLoc = GetItemInfo(link)
    if not equipLoc or not COMPARE[equipLoc] then return end
    if HasLine(tooltip) then return end
    local c = Context()
    local base, affix = M.ItemScore(link, nil, c)
    if not base then return end
    local score = base + (affix or 0)
    local right = ns.Number(floor(score + 0.5))
    if compare then
        local gain = Gain(link, equipLoc, score, c)
        if gain then
            gain = floor(gain + 0.5)
            if gain > 0 then
                right = right .. "  |cff40ff40+" .. ns.Number(gain) .. "|r"
            elseif gain < 0 then
                right = right .. "  |cffff4040" .. ns.Number(gain) .. "|r"
            end
        end
    end
    tooltip:AddDoubleLine(LABEL, right, 1, 0.82, 0, 1, 1, 1)
end

local function HookTooltip(tooltip, compare)
    if not (tooltip and tooltip.HookScript) then return end
    tooltip:HookScript("OnTooltipSetItem", function(self)
        local ok, err = pcall(OnTooltipItem, self, compare)
        if not ok and not M.tooltipError then
            M.tooltipError = true
            ns.Print("gear score on tooltips failed once: " .. tostring(err))
        end
    end)
end

-- ── Wiring ───────────────────────────────────────────────────────────────────
local pending = false

local function Changed()
    M.Invalidate()
    if pending then return end
    pending = true
    ns.After(0.3, function()
        pending = false
        UpdateSheet()
    end)
end

function M.Init()
    CreateSheet()
    HookTooltip(GameTooltip, true)
    HookTooltip(ItemRefTooltip, true)
    HookTooltip(ShoppingTooltip1, false)   -- these show what is worn: the bare score
    HookTooltip(ShoppingTooltip2, false)

    local watcher = CreateFrame("Frame")
    for _, event in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "PLAYER_LEVEL_UP", "PLAYER_TALENT_UPDATE",
        "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_ENTERING_WORLD" }) do
        watcher:RegisterEvent(event)
    end
    watcher:RegisterEvent("UNIT_INVENTORY_CHANGED")
    watcher:SetScript("OnEvent", function(self, event, unit)
        if event == "UNIT_INVENTORY_CHANGED" and unit ~= "player" then return end
        Changed()
    end)

    -- the echoes held changed
    local runUI = ProjectEbonhold and ProjectEbonhold.PlayerRunUI
    if type(runUI) == "table" and type(runUI.UpdateGrantedPerks) == "function" then
        hooksecurefunc(runUI, "UpdateGrantedPerks", Changed)
    end
end

function M.Apply()
    M.Invalidate()
    UpdateSheet()
end

ns.Command("score", function() ns.ScoreReport() end)
ns.Help("score - gear, build and player score")

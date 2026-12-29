-- Which release notes to show after an update. Plain Lua only.
--
-- Releases come from Data/Changelog.lua (generated from CHANGELOG.md), newest
-- first: { { version = 'v0.4.0', sections = { { title, items = { text } } } } }.
-- Item text is the changelog's Markdown: **bold**, `code` and [links](url).
local _, ns = ...
ns = ns or {}

local Changelog = {}
ns.Changelog = Changelog

-- "v0.4.0" or "0.4.0" -> { 0, 4, 0 }; nil for anything else ("dev", test
-- builds, alpha and beta tags), so only real releases count.
function Changelog.Parse(version)
    if type(version) ~= 'string' then return nil end
    local major, minor, patch = version:match('^v?(%d+)%.(%d+)%.(%d+)$')
    if not major then return nil end
    return { tonumber(major), tonumber(minor), tonumber(patch) }
end

-- -1, 0 or 1, like a < b, a == b, a > b. Both must be parsed versions.
function Changelog.Compare(a, b)
    for i = 1, 3 do
        if a[i] ~= b[i] then return a[i] < b[i] and -1 or 1 end
    end
    return 0
end

-- The releases someone updating from `seen` to `current` hasn't read, newest
-- first. `seen` nil means they had a version from before Wanderlist kept
-- track: they get the current release's notes only.
function Changelog.Since(releases, seen, current)
    local now = Changelog.Parse(current)
    if not now then return {} end
    local from = Changelog.Parse(seen)
    local result = {}
    for _, release in ipairs(releases or {}) do
        local version = Changelog.Parse(release.version)
        if version and Changelog.Compare(version, now) <= 0 then
            local unread
            if from then
                unread = Changelog.Compare(version, from) > 0
            else
                unread = Changelog.Compare(version, now) == 0
            end
            if unread then result[#result + 1] = release end
        end
    end
    return result
end

-- What to do at login: 'record' (remember `current`, show nothing), 'show'
-- (the notes in Since(...)) or nil (nothing to do). firstInstall: Wanderlist
-- had no saved tasks before this login, so there's nothing to catch up on.
function Changelog.OnLogin(seen, current, firstInstall)
    local now = Changelog.Parse(current)
    if not now then return nil end
    local from = Changelog.Parse(seen)
    if from then
        local order = Changelog.Compare(from, now)
        if order == 0 then return nil end
        return order < 0 and 'show' or 'record'
    end
    return firstInstall and 'record' or 'show'
end

-- Changelog Markdown as plain text: links keep their text, `code` loses its
-- backticks, and **bold** goes through bold(text) (nil keeps it plain).
function Changelog.Inline(text, bold)
    text = text:gsub('%[([^%]]+)%]%([^%)]+%)', '%1')
    text = text:gsub('`([^`]+)`', '%1')
    return (text:gsub('%*%*(.-)%*%*', function(inner) return bold and bold(inner) or inner end))
end

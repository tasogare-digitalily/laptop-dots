--!nonstrict
-- Old School RuneScape account. Levels come from Jagex's hiscores; the name to look up, the slayer task
-- and kill counts come from the files RuneLite keeps, which are only ever read.
-- Publishes state "osrs": { name, skills, bosses, slayer, at = unix time of the last good fetch,
-- loading = bool, error = string? }. The panel sets "osrs-refresh" to ask for a fetch.
local FILE = noctalia.expandPath("~/.runelite/profiles2") .. "/$rsprofile--1.properties"
local URL = "https://secure.runescape.com/m=hiscore_oldschool/index_lite.json?player="
-- The file is too big to go through here within the time a script gets, so grep picks out what's needed.
local WANTED = "^(rsprofile\\.rsprofile\\.[^.]+\\.(displayName|type)|(slayer|killcount)\\.rsprofile\\.[^=]+)=|^timetracking\\.rsprofile\\..*:[0-9]+$"
local EVERY, RETRY, LOGOUT = 1800, 300, 90 -- seconds; the hiscores catch up shortly after logging out

-- Kept across restarts. Has RuneLite's ids for accounts, not their names.
local CACHE = (noctalia.pluginDataDir() or "") .. "/osrs.json"
local cache = noctalia.json.decode(noctalia.readFile(CACHE) or "")
if type(cache) ~= "table" then cache = {} end
cache.played = type(cache.played) == "table" and cache.played or {} -- id = when it was last seen logged in
cache.scores = type(cache.scores) == "table" and cache.scores or {} -- id = { at, skills, activities }

local accounts = {}
local current, online, readMtime = nil, nil, nil
local loading, reading, err, nextFetch = false, false, nil, 0

local function save()
  local text = noctalia.json.encode(cache)
  if text then noctalia.writeFile(CACHE, text) end
end

-- undoes the escaping of a Java properties file
local function plain(s)
  s = s:gsub("\\u(%x%x%x%x)", function(hex) return utf8.char(tonumber(hex, 16)) end)
  return (s:gsub("\\(.)", "%1"))
end

-- names are compared without case, and the game puts non-breaking spaces in them
local function same(name) return (name:gsub("\u{A0}", " "):lower()) end

local function publish()
  local account = current and accounts[current]
  local scores = current and cache.scores[current]
  local bosses = {}
  -- bosses follow the minigames, in alphabetical order. RuneLite's count is newer, and has those too few to be ranked.
  local boss = false
  for _, a in ipairs(scores and scores.activities or {}) do
    boss = boss or a.name == "Abyssal Sire"
    local kills = boss and math.max(a.score, account and account.kills[a.name:lower()] or 0) or 0
    if kills > 0 then table.insert(bosses, { name = a.name, kills = kills }) end
  end
  table.sort(bosses, function(a, b) return a.kills > b.kills end)
  noctalia.state.set("osrs", {
    name = account and account.name,
    slayer = account and account.slayer,
    skills = scores and scores.skills or {},
    bosses = bosses,
    at = scores and scores.at or 0,
    loading = loading,
    error = err,
  })
end

local function fetch()
  local id = current
  local account = id and accounts[id]
  if loading or not account then return end
  nextFetch = os.time() + RETRY
  local name = account.name:gsub("\u{A0}", " "):gsub("[^%w%-_]", function(c) return string.format("%%%02X", c:byte()) end)
  loading = noctalia.http({ url = URL .. name, headers = { "User-Agent: desktop-bar-widget/1.0" }, follow_redirects = false }, function(r)
    loading = false
    local data = r.ok and r.status == 200 and noctalia.json.decode(r.body)
    if type(data) == "table" and type(data.skills) == "table" and #data.skills > 0 then
      err, nextFetch = nil, os.time() + EVERY
      cache.scores[id] = { at = os.time(), skills = data.skills, activities = data.activities or {} }
      save()
    else
      err = r.ok and r.status == 404 and "Not on the hiscores" or "Couldn't reach the hiscores"
      noctalia.log("osrs: " .. err .. " (status " .. tostring(r.status) .. ")")
    end
    if current ~= id then err, nextFetch = nil, 0 end -- switched account meanwhile
    publish()
  end)
  if not loading then err = "Couldn't reach the hiscores" end
  publish()
end

-- The account played last: seen logged in here, or by the farm patches RuneLite saw, which sync between computers.
-- Leagues and the like are saved apart under the same name, so they count towards the main game's account.
local function choose()
  local last, best = {}, nil
  for id, a in pairs(accounts) do
    if a.name then
      local name = same(a.name)
      last[name] = math.max(last[name] or 0, a.seen, cache.played[id] or 0)
    end
  end
  local pick = nil
  for id, a in pairs(accounts) do
    if a.name and a.type == "STANDARD" then
      local at = last[same(a.name)]
      if not best or at > best or (at == best and id == current) then best, pick = at, id end
    end
  end
  if pick ~= current then
    current, err = pick, nil
    local scores = pick and cache.scores[pick]
    nextFetch = scores and scores.at + EVERY or 0
  end
end

local function parse(text)
  accounts = {}
  for row in text:gmatch("[^\r\n]+") do
    local group, id, key, value = row:match("^(%w+)%.rsprofile%.([^.]+)%.([^=]+)=(.*)$")
    if not group then continue end
    local a = accounts[id]
    if not a then
      a = { seen = 0, kills = {}, slayer = {} }
      accounts[id] = a
    end
    if group == "rsprofile" and key == "displayName" then a.name = value ~= "" and plain(value) or nil
    elseif group == "rsprofile" and key == "type" then a.type = value
    elseif group == "killcount" then a.kills[plain(key):lower()] = tonumber(value)
    elseif group == "slayer" then a.slayer[key] = tonumber(value) or plain(value)
    elseif group == "timetracking" then
      local at = value:match(":(%d+)$")
      if at then a.seen = math.max(a.seen, tonumber(at)) end
    end
  end
end

-- RuneLite puts the name of whoever is logged in in its window title
local function watchWindow()
  noctalia.runAsync({ "hyprctl", "clients", "-j" }, function(r)
    local clients = r.exitCode == 0 and noctalia.json.decode(r.stdout)
    if type(clients) ~= "table" then return end
    local name = nil
    for _, c in ipairs(clients) do
      if c.class == "net-runelite-launcher-Launcher" or c.class == "net-runelite-client-RuneLite" then
        name = name or (c.title or ""):match("^RuneLite %- (.+)$")
      end
    end
    if online and not name then nextFetch = math.min(nextFetch, os.time() + LOGOUT) end
    local changed = name ~= online
    online = name
    if name then
      for id, a in pairs(accounts) do
        if a.name and a.type == "STANDARD" and same(a.name) == same(name) then cache.played[id] = os.time() end
      end
    end
    if changed then
      save()
      choose()
      publish()
    end
  end, 5000)
end

function update()
  noctalia.setUpdateInterval(15000)
  watchWindow()
  local info = noctalia.fileInfo(FILE)
  if not info then
    if readMtime ~= false then
      accounts, current, readMtime, err = {}, nil, false, "No RuneLite account found"
      publish()
    end
  elseif info.mtime ~= readMtime and not reading then
    reading = noctalia.runAsync({ "grep", "-aE", WANTED, FILE }, function(r)
      reading = false
      if r.exitCode ~= 0 then return end -- nothing there, or caught while it was being written
      parse(r.stdout)
      readMtime = info.mtime
      choose()
      if not current then err = "No RuneLite account found" end
      publish()
      if current and os.time() >= nextFetch then fetch() end
    end, 5000)
  end
  if current and os.time() >= nextFetch then fetch() end
end

noctalia.state.watch("osrs-refresh", fetch)

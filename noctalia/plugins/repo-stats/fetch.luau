--!nonstrict
-- Publishes state "stats": { repos = { ... }, at = unix time of the last good fetch,
-- loading = bool, error = string? }. The panel sets "refresh" to ask for a fetch.
local FIELDS = [[
  nameWithOwner name url
  issues(states: OPEN) { totalCount }
  pullRequests(states: OPEN) { totalCount }
  latestRelease { tagName publishedAt url }
  prod: refs(refPrefix: "refs/tags/", query: "prod-", first: 5, orderBy: { field: TAG_COMMIT_DATE, direction: DESC }) {
    nodes { name target { ... on Tag { message tagger { date } } } compare(headRef: "main") { aheadBy } }
  }
  main: ref(qualifiedName: "refs/heads/main") {
    target { ...tip ... on Commit { history { totalCount } parents(first: 1) { nodes { history { totalCount } } } } }
    compare(headRef: "develop") { aheadBy }
  }
  develop: ref(qualifiedName: "refs/heads/develop") { target { ...tip } }
]]
local TIP = "fragment tip on Commit { committedDate message url statusCheckRollup { state } }"

local stats = { repos = {}, at = 0, loading = false, error = nil }

local function publish() noctalia.state.set("stats", stats) end

local function buildQuery()
  local parts = {}
  for i, repo in ipairs(noctalia.getConfig("repos") or {}) do
    local owner, name = string.match(repo, "^%s*([%w%-_.]+)/([%w%-_.]+)%s*$")
    if owner then
      table.insert(parts, string.format('r%d: repository(owner: "%s", name: "%s") { %s }', i, owner, name, FIELDS))
      table.insert(parts, string.format('d%d: search(type: ISSUE, query: "repo:%s/%s is:pr is:open draft:true") { issueCount }', i, owner, name))
    end
  end
  return #parts > 0 and "query { " .. table.concat(parts, "\n") .. " } " .. TIP or nil
end

-- "2026-12-25T14:41:07Z" to unix time. Tag dates come with an offset instead: "...T08:41:07-06:00".
local function unix(iso)
  local y, mo, d, h, mi, s, zone = string.match(iso or "", "(%d+)-(%d+)-(%d+)T(%d+):(%d+):(%d+)(.*)")
  if not y then return nil end
  local at = os.time({ year = tonumber(y), month = tonumber(mo), day = tonumber(d), hour = tonumber(h), min = tonumber(mi), sec = tonumber(s) })
  local sign, zh, zm = string.match(zone, "([+-])(%d+):(%d+)")
  if not sign then return at end
  local offset = tonumber(zh) * 3600 + tonumber(zm) * 60
  return sign == "+" and at - offset or at + offset
end

local function tip(ref)
  local c = type(ref) == "table" and ref.target
  if type(c) ~= "table" then return nil end
  return {
    at = unix(c.committedDate),
    title = string.match(c.message or "", "^[^\r\n]*"),
    url = c.url,
    checks = type(c.statusCheckRollup) == "table" and c.statusCheckRollup.state or nil,
  }
end

-- Production releases are prod-1.2.3 tags, whose message has a line "Codename: Agate": a mineral
-- for autotrice-web, a flower for autotrice.
local function prod(r)
  for _, tag in ipairs(type(r.prod) == "table" and r.prod.nodes or {}) do
    local version = string.match(tag.name, "^prod%-(.+)$")
    if version then
      local t = type(tag.target) == "table" and tag.target or {}
      return {
        version = version,
        codename = string.match("\n" .. (t.message or ""), "\nCodename:%s*([^\r\n]+)"),
        at = unix(type(t.tagger) == "table" and t.tagger.date or nil),
        url = r.url .. "/releases/tag/" .. tag.name,
        waiting = type(tag.compare) == "table" and tag.compare.aheadBy or nil, -- commits on main since
      }
    end
  end
  return nil
end

-- how many commits the last merge brought into a branch
local function merged(ref)
  local c = type(ref) == "table" and ref.target
  local before = type(c) == "table" and type(c.parents) == "table" and c.parents.nodes[1]
  return before and c.history.totalCount - before.history.totalCount or nil
end

local function card(r, drafts)
  local release = type(r.latestRelease) == "table" and r.latestRelease or nil
  local compare = type(r.main) == "table" and r.main.compare
  return {
    name = r.name,
    url = r.url,
    issues = r.issues.totalCount,
    prs = r.pullRequests.totalCount,
    drafts = type(drafts) == "table" and drafts.issueCount or 0,
    -- monorepo tags look like @scope/package@1.2.3
    -- the newest production release; for a repo without any, whatever GitHub calls latest
    release = prod(r) or release and { version = string.match(release.tagName, "^@.+@(.+)$") or release.tagName, at = unix(release.publishedAt), url = release.url },
    main = tip(r.main),
    merged = merged(r.main),
    develop = tip(r.develop),
    ahead = type(compare) == "table" and compare.aheadBy or 0,
  }
end

local function done(result)
  stats.loading = false
  -- gh exits 1 when only one repo failed, but still prints the others
  local reply = noctalia.json.decode(result.stdout or "")
  local data = type(reply) == "table" and reply.data
  local repos, missing = {}, {}
  for i, repo in ipairs(noctalia.getConfig("repos") or {}) do
    local r = type(data) == "table" and data["r" .. i]
    if type(r) == "table" then table.insert(repos, card(r, data["d" .. i])) else table.insert(missing, repo) end
  end
  if #repos > 0 then
    stats.repos, stats.at = repos, os.time()
    stats.error = #missing > 0 and "Couldn't load " .. table.concat(missing, ", ") or nil
  else
    local err = noctalia.string.trim(result.stderr or "")
    noctalia.log("repo-stats: " .. (err ~= "" and err or "no answer from gh"))
    stats.error = string.find(err, "auth login", 1, true) and "Sign in with: gh auth login" or "Couldn't reach GitHub"
  end
  publish()
end

local function fetch()
  if stats.loading then return end
  local query = buildQuery()
  if not query then
    stats.repos, stats.error = {}, "No repositories set"
  elseif not noctalia.commandExists("gh") then
    stats.error = "gh isn't installed"
  else
    stats.loading = noctalia.runAsync({ "gh", "api", "graphql", "-f", "query=" .. query }, done, 20000)
    stats.error = not stats.loading and "Couldn't start gh" or stats.error
  end
  publish()
end

function update()
  noctalia.setUpdateInterval((noctalia.getConfig("refresh_minutes") or 5) * 60000)
  fetch()
end

function onConfigChanged() update() end

noctalia.state.watch("refresh", fetch)

--!nonstrict
-- To do list button. Turns red with a number when tasks are overdue.
local px = require("./pixels.luau")
local FILE = noctalia.expandPath("~/Documents/Todo/todo.json")

local function render(open, overdue)
  px.button("todo", overdue > 0 and "error" or "on_surface", overdue > 0 and tostring(overdue) or nil)
  barWidget.setTooltip(overdue > 0 and overdue .. " overdue" or open .. " to do")
end

function update()
  noctalia.setUpdateInterval(15000)
  noctalia.readFileAsync(FILE, function(text)
    local data = text and noctalia.json.decode(text)
    if type(data) ~= "table" then return end
    local open, overdue, now = 0, 0, os.time()
    for _, task in ipairs(data.tasks or data) do
      if task.done ~= true then
        open += 1
        local due = tonumber(task.due)
        -- one due "all day" has until the end of it
        if due and due > 0 and now >= due + (task.allDay == true and 86400 or 0) then overdue += 1 end
      end
    end
    render(open, overdue)
  end)
end

render(0, 0)

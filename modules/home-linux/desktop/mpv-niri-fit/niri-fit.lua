-- Resize mpv's niri column to match the current file's aspect ratio.
--
-- niri ignores client-initiated resizes of tiled windows, so mpv's own
-- autofit only applies to the first file. On every change of the displayed
-- size, look up our window by PID and set its width to tile height * aspect,
-- capped at the output width.

local utils = require("mp.utils")
local msg = require("mp.msg")

if not os.getenv("NIRI_SOCKET") then
    return
end

local pid = utils.getpid()
local last_width = nil

local function niri(args)
    local cmd = { "niri", "msg" }
    for _, a in ipairs(args) do
        cmd[#cmd + 1] = a
    end
    local res = mp.command_native({
        name = "subprocess",
        args = cmd,
        capture_stdout = true,
        playback_only = false,
    })
    if res.status ~= 0 then
        msg.debug("niri msg failed: " .. table.concat(args, " "))
        return nil
    end
    return res.stdout
end

local function find_window()
    local out = niri({ "--json", "windows" })
    if not out then
        return nil
    end
    for _, w in ipairs(utils.parse_json(out) or {}) do
        if w.pid == pid then
            return w
        end
    end
end

local function output_width(window)
    local out = niri({ "--json", "workspaces" })
    if not out then
        return nil
    end
    local output_name
    for _, ws in ipairs(utils.parse_json(out) or {}) do
        if ws.id == window.workspace_id then
            output_name = ws.output
        end
    end
    out = niri({ "--json", "outputs" })
    if not out or not output_name then
        return nil
    end
    local o = (utils.parse_json(out) or {})[output_name]
    return o and o.logical and o.logical.width
end

local function fit(_, params, attempt)
    if not params or not params.dw or not params.dh or params.dh == 0 then
        return
    end
    local w, h = params.dw, params.dh
    if params.rotate == 90 or params.rotate == 270 then
        w, h = h, w
    end

    -- The first file can load before niri has mapped the window
    local window = find_window()
    if not window then
        attempt = attempt or 1
        if attempt < 10 then
            mp.add_timeout(0.1, function() fit(nil, params, attempt + 1) end)
        end
        return
    end
    if window.is_floating then
        return
    end
    -- Requires keepaspect-window=no, so this is the height niri assigned
    -- (screen minus gaps and bars), not one mpv derived from the width
    local tile_height = window.layout.window_size[2]
    local width = math.floor(tile_height * w / h + 0.5)
    local max_width = output_width(window)
    if max_width then
        width = math.min(width, max_width)
    end
    if width == last_width then
        return
    end
    last_width = width
    msg.verbose(string.format("tile height %d, aspect %d:%d -> width %d", tile_height, w, h, width))
    niri({ "action", "set-window-width", "--id", tostring(window.id), tostring(width) })
end

mp.observe_property("video-out-params", "native", fit)

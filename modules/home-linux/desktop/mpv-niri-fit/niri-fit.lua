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

local function output_of(window)
    local out = niri({ "--json", "workspaces" })
    if not out then
        return nil
    end
    local name
    for _, ws in ipairs(utils.parse_json(out) or {}) do
        if ws.id == window.workspace_id then
            name = ws.output
        end
    end
    out = niri({ "--json", "outputs" })
    local o = out and name and (utils.parse_json(out) or {})[name]
    if not o or not o.logical then
        return nil
    end
    return { name = name, width = o.logical.width }
end

-- Widest window niri allows on each output (output width minus gaps, struts,
-- borders and layer-shell exclusive zones). niri doesn't expose that area, so
-- it is measured once by sizing the column to 100% and reading the result.
local max_width = {}

local function set_width(window, width)
    if width == last_width then
        return
    end
    last_width = width
    niri({ "action", "set-window-width", "--id", tostring(window.id), tostring(width) })
end

local function measure_max(window, output, width, attempt, prev)
    local current = find_window()
    if not current then
        return
    end
    local size = current.layout.window_size[1]
    -- Wait until niri has applied the 100% width (two equal reads)
    if size ~= prev and attempt < 10 then
        mp.add_timeout(0.05, function() measure_max(window, output, width, attempt + 1, size) end)
        return
    end
    max_width[output.name] = size
    msg.verbose(string.format("max width on %s: %d", output.name, size))
    last_width = nil
    if width < size then
        set_width(window, width)
    end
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
    msg.verbose(string.format("tile height %d, aspect %d:%d -> width %d", tile_height, w, h, width))

    local output = output_of(window)
    if not output then
        return set_width(window, width)
    end
    local max = max_width[output.name]
    if max then
        return set_width(window, math.min(width, max))
    end
    -- Only media close to the output width can hit the limit; measure then
    if width < output.width * 0.8 then
        return set_width(window, width)
    end
    last_width = nil
    niri({ "action", "set-window-width", "--id", tostring(window.id), "100%" })
    measure_max(window, output, width, 1, nil)
end

mp.observe_property("video-out-params", "native", fit)

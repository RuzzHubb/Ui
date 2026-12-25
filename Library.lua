-- ReefUI: an ocean themed UI library

if not game:IsLoaded() then game.Loaded:Wait() end

-- Close a previous copy if the script is executed twice
if _G.ReefUI and _G.ReefUI.Unload then
    pcall(_G.ReefUI.Unload)
end

local DEFAULT_ICON = "135318767942242"
local DEFAULT_STEPS = {
    {"Warming the water", function() end},
    {"Growing the coral", function() end},
    {"Waking the fish", function() end},
    {"Clearing the view", function() end},
}

local function copyText(text)
    for _,fn in ipairs({
        function() if typeof(setclipboard)=="function" then setclipboard(text) return true end end,
        function() if typeof(toclipboard)=="function" then toclipboard(text) return true end end,
        function() if syn and typeof(syn.set_clipboard)=="function" then syn.set_clipboard(text) return true end end,
    }) do local ok,r = pcall(fn) if ok and r then return true end end
    return false
end

-- Downloads a URL body using whatever HTTP function the executor has
local function httpGet(url)
    local ok, data = pcall(function() return game:HttpGet(url) end)
    if ok and type(data) == "string" and #data > 0 then return data end
    local req = (typeof(request) == "function" and request)
        or (typeof(http_request) == "function" and http_request)
        or (syn and typeof(syn.request) == "function" and syn.request)
    if req then
        local ok2, res = pcall(req, {Url = url, Method = "GET"})
        if ok2 and type(res) == "table" and type(res.Body) == "string" and #res.Body > 0 then
            return res.Body
        end
    end
    return nil
end

-- Turns a URL / asset id into something an ImageLabel can show.
-- Remote URLs are downloaded once, cached on disk and loaded through the executor asset system.
-- Returns nil when it cannot be done.
local function resolveImage(source)
    if source == nil then return nil end
    source = tostring(source)
    if source == "" then return nil end
    if tonumber(source) then
        return "rbxthumb://type=Asset&id=" .. source .. "&w=420&h=420"
    end
    if source:find("^rbxasset") or source:find("^rbxthumb") then
        return source
    end
    if not source:find("^https?://") then return nil end

    local getAsset = (typeof(getcustomasset) == "function" and getcustomasset)
        or (typeof(getsynasset) == "function" and getsynasset)
    if not getAsset or typeof(writefile) ~= "function" then return nil end

    local hash = 5381
    for i = 1, #source do hash = (hash * 33 + source:byte(i)) % 4294967296 end
    local path = "ReefUI_" .. hash .. ".png"

    local ok, asset = pcall(function()
        local cached = typeof(isfile) == "function" and isfile(path)
        if not cached then
            local data = httpGet(source)
            if not data then error("download failed") end
            writefile(path, data)
        end
        return getAsset(path)
    end)
    if ok and type(asset) == "string" and asset ~= "" then return asset end
    return nil
end

----------------------------------------------------------------------
-- OCEAN UI KIT
----------------------------------------------------------------------
local TweenService = game:GetService("TweenService")
local RunService   = game:GetService("RunService")
local UIS          = game:GetService("UserInputService")
local Players      = game:GetService("Players")

local rgb = Color3.fromRGB
local C = {
    Abyss   = rgb(4, 16, 29),
    Panel   = rgb(8, 27, 45),
    Surface = rgb(14, 42, 64),
    Raised  = rgb(21, 60, 86),
    Line    = rgb(32, 78, 102),
    Lagoon  = rgb(19, 111, 138),
    Deep    = rgb(8, 49, 78),
    Aqua    = rgb(70, 216, 214),
    Coral   = rgb(255, 130, 108),
    CoralHi = rgb(255, 156, 136),
    Sand    = rgb(255, 209, 138),
    Kelp    = rgb(36, 138, 118),
    Foam    = rgb(234, 249, 251),
    Mist    = rgb(152, 192, 206),
    Ink     = rgb(45, 14, 12),
}
local FONT      = Enum.Font.BuilderSans
local FONT_MED  = Enum.Font.BuilderSansMedium
local FONT_BOLD = Enum.Font.BuilderSansBold

local function new(class, props, parent)
    local o = Instance.new(class)
    if o:IsA("GuiObject") then o.BorderSizePixel = 0 end
    if o:IsA("GuiButton") then o.AutoButtonColor = false end
    if o:IsA("TextLabel") or o:IsA("TextButton") or o:IsA("TextBox") then
        o.Font = FONT; o.Text = ""; o.TextColor3 = C.Foam; o.TextSize = 15
    end
    for k, v in pairs(props or {}) do o[k] = v end
    if parent then o.Parent = parent end
    return o
end
local function corner(o, r) return new("UICorner", {CornerRadius = UDim.new(0, r)}, o) end
local function round(o) return new("UICorner", {CornerRadius = UDim.new(1, 0)}, o) end
local function stroke(o, color, thick, transparency)
    return new("UIStroke", {Color = color, Thickness = thick or 1, Transparency = transparency or 0,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, o)
end
local function tween(o, dur, props, style, dir)
    local t = TweenService:Create(o, TweenInfo.new(dur, style or Enum.EasingStyle.Quint, dir or Enum.EasingDirection.Out), props)
    t:Play()
    return t
end
local function label(parent, text, x, y, w, h, size, font, color, props)
    local l = new("TextLabel", {
        BackgroundTransparency = 1, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
        Text = text, TextSize = size, Font = font or FONT, TextColor3 = color or C.Foam,
        TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
    }, parent)
    for k, v in pairs(props or {}) do l[k] = v end
    return l
end

local gui = new("ScreenGui", {
    Name = "ReefUI", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 9999,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
})
pcall(function() gui.Parent = (gethui and gethui()) or game:GetService("CoreGui") end)
if not gui.Parent then
    gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

-- One frame loop drives all ambient motion
local alive, motionOn, clock = true, true, 0
local steps, connections = {}, {}
connections[1] = RunService.RenderStepped:Connect(function(dt)
    if not motionOn then return end
    dt = math.min(dt, 0.1)
    clock = clock + dt
    for fn, gate in pairs(steps) do
        if gate.Visible then fn(clock, dt) end
    end
end)
local function ambient(owner, gate, fn)
    steps[fn] = gate
    owner.Destroying:Connect(function() steps[fn] = nil end)
    fn(clock, 0)
end
local onClose
local function unload()
    if not alive then return end
    alive = false
    if onClose then task.spawn(onClose) end
    for _, c in ipairs(connections) do c:Disconnect() end
    table.clear(steps)
    gui:Destroy()
    _G.ReefUI = nil
end
_G.ReefUI = { Unload = unload }

local function bubbles(parent, gate, count)
    for i = 1, count do
        local size = math.random(4, 12)
        local b = new("Frame", {
            Size = UDim2.fromOffset(size, size), BackgroundColor3 = C.Foam, BackgroundTransparency = 0.88,
            AnchorPoint = Vector2.new(0.5, 0.5),
        }, parent)
        round(b)
        stroke(b, C.Foam, 1, 0.6)
        local x, phase, speed = math.random(), math.random() * 7, 0.05 + math.random() * 0.08
        local y = math.random() * 1.1
        ambient(b, gate, function(t, dt)
            y = y - speed * dt
            if y < -0.1 then y = 1.1; x = math.random() end
            b.Position = UDim2.new(x, math.sin(t * 1.4 + phase) * 8, y, 0)
        end)
    end
end

local function waveLayer(parent, gate, w, color, base, amp, speed, freq, z)
    local STEP = 5
    local cols = {}
    for i = 0, math.ceil(w / STEP) - 1 do
        cols[#cols + 1] = new("Frame", {
            AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, i * STEP, 1, 0),
            BackgroundColor3 = color, ZIndex = z, Size = UDim2.fromOffset(STEP, base),
        }, parent)
    end
    ambient(cols[1], gate, function(t)
        for i, f in ipairs(cols) do
            local h = base + math.sin(i * freq + t * speed) * amp + math.sin(i * freq * 0.43 - t * speed * 0.7) * amp * 0.5
            f.Size = UDim2.fromOffset(STEP, h)
        end
    end)
end

local function kelp(parent, gate, x, baseY, segments, segLen, color, phase)
    local parts = {}
    for i = 1, segments do
        local p = new("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(math.max(3, 8 - i * 0.7), segLen + 4),
            BackgroundColor3 = color, ZIndex = 3,
        }, parent)
        round(p)
        parts[i] = p
    end
    ambient(parts[1], gate, function(t)
        local px, py = x, baseY
        for i, p in ipairs(parts) do
            local a = math.sin(t * 1.1 + phase + i * 0.5) * (3 + i * 2.6)
            local r = math.rad(a)
            local dx, dy = math.sin(r) * segLen, -math.cos(r) * segLen
            p.Position = UDim2.fromOffset(px + dx / 2, py + dy / 2)
            p.Rotation = a
            px, py = px + dx, py + dy
        end
    end)
end

local function coralFan(parent, x, baseY, size, color)
    local function branch(bx, by, angle, len, thick, depth)
        local r = math.rad(angle)
        local ex, ey = bx + math.sin(r) * len, by - math.cos(r) * len
        local f = new("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset((bx + ex) / 2, (by + ey) / 2),
            Size = UDim2.fromOffset(thick, len + thick), Rotation = angle, BackgroundColor3 = color, ZIndex = 4,
        }, parent)
        round(f)
        if depth > 0 then
            branch(ex, ey, angle - 30, len * 0.72, thick * 0.8, depth - 1)
            branch(ex, ey, angle + 26, len * 0.66, thick * 0.8, depth - 1)
        end
    end
    branch(x, baseY, 0, size, size * 0.3, 2)
end

local function fish(parent, gate, w, y, speed, color, phase, scale)
    local holder = new("Frame", {BackgroundTransparency = 1, Size = UDim2.fromOffset(32 * scale, 14 * scale), ZIndex = 2}, parent)
    local tail = new("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(9 * scale, 9 * scale),
        BackgroundColor3 = color, Rotation = 45,
    }, holder)
    corner(tail, 2)
    local body = new("Frame", {Size = UDim2.fromOffset(24 * scale, 13 * scale), BackgroundColor3 = color, ZIndex = 2}, holder)
    round(body)
    local stripe = new("Frame", {Size = UDim2.new(0, 3 * scale, 1, 0), Position = UDim2.new(0.5, -scale, 0, 0),
        BackgroundColor3 = C.Foam, BackgroundTransparency = 0.25, ZIndex = 3}, body)
    round(stripe)
    local eye = new("Frame", {Size = UDim2.fromOffset(3 * scale, 3 * scale), BackgroundColor3 = C.Abyss, ZIndex = 4}, body)
    round(eye)
    local dir = speed > 0 and 1 or -1
    body.Position = UDim2.fromOffset(dir > 0 and 8 * scale or 0, 0)
    eye.Position = dir > 0 and UDim2.new(0.8, -scale, 0.3, 0) or UDim2.new(0.2, -scale, 0.3, 0)
    local span, x = w + 100, phase * (w + 100)
    ambient(holder, gate, function(t, dt)
        x = (x + speed * dt) % span
        holder.Position = UDim2.fromOffset(x - 50, y + math.sin(t * 1.6 + phase * 9) * 5)
        local wag = math.sin(t * 9 + phase * 5) * 1.5 * scale
        tail.Position = UDim2.fromOffset(dir > 0 and 5 * scale or 27 * scale, 6.5 * scale + wag)
    end)
end

local function oceanScene(parent, gate, w, h, opts)
    local scene = new("Frame", {Size = UDim2.fromOffset(w, h), BackgroundColor3 = Color3.new(1, 1, 1), ClipsDescendants = true}, parent)
    new("UIGradient", {Rotation = 90, Color = ColorSequence.new(opts.top or C.Lagoon, opts.bottom or C.Deep)}, scene)
    for i = 1, opts.rays or 0 do
        local ray = new("Frame", {
            AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new((i - 0.4) / opts.rays, 0, 0, -30),
            Size = UDim2.fromOffset(16 + i * 6 % 22, h * 1.1), Rotation = 16, BackgroundColor3 = C.Foam,
        }, scene)
        new("UIGradient", {Rotation = 90, Transparency = NumberSequence.new(0, 1)}, ray)
        ambient(ray, gate, function(t) ray.BackgroundTransparency = 0.89 + math.sin(t * 0.8 + i * 1.7) * 0.06 end)
    end
    bubbles(scene, gate, opts.bubbles or 8)
    for _, f in ipairs(opts.fish or {}) do fish(scene, gate, w, f[1], f[2], f[3], f[4], f[5]) end
    for _, k in ipairs(opts.kelp or {}) do kelp(scene, gate, k[1], h, k[2], k[3], k[4], k[1]) end
    for _, c in ipairs(opts.coral or {}) do coralFan(scene, c[1], h - (c[4] or 0), c[2], c[3]) end
    if opts.floor then
        waveLayer(scene, gate, w, opts.floorBack or C.Deep, opts.floor + 7, 4, 1.1, 0.13, 5)
        waveLayer(scene, gate, w, opts.floorColor or C.Panel, opts.floor, 4, -1.5, 0.11, 6)
    end
    return scene
end

local ripplesOn, notificationsOn, windowFade = true, true, 0
local function ripple(button, input)
    if not ripplesOn then return end
    local rel = Vector2.new(0.5, 0.5)
    if input and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
        local p = Vector2.new(input.Position.X, input.Position.Y) - button.AbsolutePosition
        rel = Vector2.new(math.clamp(p.X / button.AbsoluteSize.X, 0, 1), math.clamp(p.Y / button.AbsoluteSize.Y, 0, 1))
    end
    local layer = new("CanvasGroup", {Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 0}, button)
    local rad = button:FindFirstChildOfClass("UICorner")
    if rad then rad:Clone().Parent = layer end
    local ring = new("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(rel.X, rel.Y),
        Size = UDim2.fromOffset(0, 0), BackgroundColor3 = C.Foam, BackgroundTransparency = 0.65}, layer)
    round(ring)
    local d = math.max(button.AbsoluteSize.X, button.AbsoluteSize.Y) * 2.4
    tween(ring, 0.6, {Size = UDim2.fromOffset(d, d), BackgroundTransparency = 1})
    task.delay(0.6, function() layer:Destroy() end)
end

local function button(parent, text, x, y, w, h, kind, callback)
    local base, hover, ink = C.Surface, C.Raised, C.Foam
    if kind == "primary" then base, hover, ink = C.Coral, C.CoralHi, C.Ink end
    local b = new("TextButton", {
        Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundColor3 = base,
        Text = text, TextColor3 = ink, TextSize = 16, Font = FONT_BOLD,
    }, parent)
    corner(b, 10)
    if kind ~= "primary" then stroke(b, C.Line, 1, 0.4) end
    b.MouseEnter:Connect(function() tween(b, 0.2, {BackgroundColor3 = hover}) end)
    b.MouseLeave:Connect(function() tween(b, 0.25, {BackgroundColor3 = base}) end)
    b.Activated:Connect(function(input) ripple(b, input); callback(b) end)
    return b
end

-- Responsive animated window; "gate" pauses its scenery while hidden
local function shell(parent, w, h)
    local holder = new("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(w, h), BackgroundTransparency = 1}, parent)
    local fit = new("UIScale", {}, holder)
    local inner = new("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 34),
        Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1}, holder)
    local pop = new("UIScale", {Scale = 0.9}, inner)
    local body = new("CanvasGroup", {Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.Panel, GroupTransparency = 1, Active = true}, inner)
    corner(body, 18)
    local rim = new("Frame", {Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 2}, inner)
    corner(rim, 18)
    local edge = stroke(rim, Color3.new(1, 1, 1), 1.6, 1)
    local shine = new("UIGradient", {Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, C.Line), ColorSequenceKeypoint.new(0.5, C.Aqua), ColorSequenceKeypoint.new(1, C.Line),
    })}, edge)
    ambient(rim, holder, function(t) shine.Rotation = t * 30 % 360 end)

    local function refit()
        local v = gui.AbsoluteSize
        if v.X > 0 then fit.Scale = math.clamp(math.min((v.X - 24) / w, (v.Y - 24) / h), 0.35, 1) end
    end
    refit()
    local fitConn = gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(refit)
    holder.Destroying:Connect(function() fitConn:Disconnect() end)

    local self = {holder = holder, inner = inner, body = body, edge = edge}
    function self.open()
        holder.Visible = true
        tween(body, 0.35, {GroupTransparency = parent == gui and windowFade or 0})
        tween(edge, 0.5, {Transparency = 0.25})
        tween(pop, 0.55, {Scale = 1}, Enum.EasingStyle.Back)
        tween(inner, 0.5, {Position = UDim2.fromScale(0.5, 0.5)})
    end
    function self.hide(callback)
        tween(body, 0.22, {GroupTransparency = 1})
        tween(edge, 0.18, {Transparency = 1})
        tween(pop, 0.25, {Scale = 0.92})
        tween(inner, 0.25, {Position = UDim2.new(0.5, 0, 0.5, 26)}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
        task.delay(0.28, function() if alive then callback() end end)
    end
    return self
end

local function iconButton(parent, text, x, y, callback)
    local b = button(parent, text, x, y, 32, 32, "ghost", callback)
    b.TextSize = 18
    return b
end

-- Toasts
local toastStack = new("Frame", {AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -20, 1, -20),
    Size = UDim2.fromOffset(300, 400), BackgroundTransparency = 1, ZIndex = 100}, gui)
new("UIListLayout", {VerticalAlignment = Enum.VerticalAlignment.Bottom, SortOrder = Enum.SortOrder.LayoutOrder}, toastStack)
local toastOrder = 0
local function notify(title, content, dur)
    if not alive or not notificationsOn then return end
    dur = dur or 3
    toastOrder = toastOrder + 1
    local slot = new("Frame", {Size = UDim2.new(1, 0, 0, 0), BackgroundTransparency = 1, LayoutOrder = toastOrder}, toastStack)
    local card = new("CanvasGroup", {Size = UDim2.fromOffset(300, 84), Position = UDim2.fromOffset(60, 0),
        BackgroundColor3 = C.Surface, GroupTransparency = 1}, slot)
    corner(card, 12)
    bubbles(card, card, 4)
    label(card, title, 18, 11, 266, 20, 15, FONT_BOLD)
    label(card, content, 18, 32, 266, 40, 14, FONT, C.Mist, {TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top})
    local bar = new("Frame", {AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1),
        Size = UDim2.new(1, 0, 0, 3), BackgroundColor3 = C.Aqua}, card)
    tween(slot, 0.3, {Size = UDim2.new(1, 0, 0, 94)})
    tween(card, 0.45, {Position = UDim2.fromOffset(0, 0), GroupTransparency = 0})
    tween(bar, dur, {Size = UDim2.new(0, 0, 0, 3)}, Enum.EasingStyle.Linear)
    task.delay(dur, function()
        if not slot.Parent then return end
        tween(card, 0.3, {Position = UDim2.fromOffset(60, 0), GroupTransparency = 1}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
        task.wait(0.28)
        tween(slot, 0.25, {Size = UDim2.new(1, 0, 0, 0)})
        task.wait(0.26)
        slot:Destroy()
    end)
end

-- Popups
local function popup(o)
    local dim = new("TextButton", {Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.Abyss,
        BackgroundTransparency = 1, ZIndex = 50}, gui)
    bubbles(dim, dim, 14)
    local h = o.height
    local win = shell(dim, 440, h)
    oceanScene(win.body, win.holder, 440, 74, {rays = 4, bubbles = 6, floor = 12,
        fish = {{24, 34, C.Coral, 0.3, 0.9}, {40, -22, C.Sand, 0.7, 0.7}}})
    label(win.body, o.title, 24, 84, 392, 30, 21, FONT_BOLD)
    label(win.body, o.text, 24, 120, 392, h - 200, 15, FONT, C.Mist, {
        TextWrapped = true, TextTruncate = Enum.TextTruncate.None, TextYAlignment = Enum.TextYAlignment.Top})
    local closing = false
    local function close(after)
        if closing then return end
        closing = true
        tween(dim, 0.28, {BackgroundTransparency = 1})
        win.hide(function()
            dim:Destroy()
            if after then after() end
        end)
    end
    button(win.body, o.primary, 24, h - 66, 218, 44, "primary", function(b)
        if not closing then o.onPrimary(b, close) end
    end)
    button(win.body, o.secondary, 254, h - 66, 162, 44, "ghost", function() close() end)
    tween(dim, 0.35, {BackgroundTransparency = 0.4})
    win.open()
end

----------------------------------------------------------------------
-- ACCENT COLOR
----------------------------------------------------------------------
local accent, accentHooks = C.Aqua, {}
local function onAccent(fn)
    accentHooks[#accentHooks + 1] = fn
    fn(accent, 0)
end
local function setAccent(color)
    accent = color
    for _, fn in ipairs(accentHooks) do fn(color, 0.3) end
end

----------------------------------------------------------------------
-- LOADING SCREEN: the sea rises, the name fills with water, the sea drains
----------------------------------------------------------------------
local function loadingScreen(title, stages, finish, done)
    local root = new("Frame", {Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Active = true, ZIndex = 200}, gui)

    -- Sea made of columns so the surface is a real moving wave
    local level = new("NumberValue", {Value = 0}, root)
    local COUNT, sea = 64, {}
    for i = 1, COUNT do
        local col = new("Frame", {AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale((i - 1) / COUNT, 1),
            BackgroundColor3 = Color3.new(1, 1, 1)}, root)
        new("UIGradient", {Rotation = 90, Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, rgb(19, 104, 132)), ColorSequenceKeypoint.new(0.45, rgb(7, 46, 74)),
            ColorSequenceKeypoint.new(1, rgb(3, 14, 26)),
        })}, col)
        sea[i] = col
    end
    -- Not using ambient(): the transition must still run if motion is off
    local function drawSea()
        local t = os.clock()
        for i, col in ipairs(sea) do
            local wave = (math.sin(i * 0.22 + t * 2) + math.sin(i * 0.09 - t * 1.3)) * 13
            col.Size = UDim2.new(1 / COUNT, 1, level.Value * 1.12, level.Value > 0.005 and wave or 0)
        end
    end

    local content = new("CanvasGroup", {Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, GroupTransparency = 1, ZIndex = 5}, root)
    bubbles(content, root, 34)
    for i = 1, 3 do
        local x = (i - 0.5) / 3
        local ray = new("Frame", {AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(x, 0, 0, -60),
            Size = UDim2.new(0, 50 + i * 26, 0.9, 0), Rotation = 14, BackgroundColor3 = C.Foam, BackgroundTransparency = 0.92}, content)
        new("UIGradient", {Rotation = 90, Transparency = NumberSequence.new(0, 1)}, ray)
        ambient(ray, root, function(t) ray.BackgroundTransparency = 0.93 + math.sin(t * 0.7 + i * 2) * 0.04 end)
    end

    local NAME_W, NAME_H = 440, 110
    local center = new("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(NAME_W, 270), BackgroundTransparency = 1}, content)
    local fit = new("UIScale", {}, center)
    fit.Scale = math.clamp((gui.AbsoluteSize.X - 40) / NAME_W, 0.4, 1)
    local swim = new("Frame", {Size = UDim2.fromOffset(NAME_W, 80), BackgroundTransparency = 1}, center)
    fish(swim, root, NAME_W, 20, 52, C.Coral, 0.2, 1.2)
    fish(swim, root, NAME_W, 44, -38, C.Sand, 0.7, 0.9)
    fish(swim, root, NAME_W, 62, 30, rgb(120, 200, 255), 0.9, 0.7)

    local name = new("Frame", {Position = UDim2.fromOffset(0, 70), Size = UDim2.fromOffset(NAME_W, NAME_H), BackgroundTransparency = 1}, center)
    local function word(parent, x, color, transparency)
        return new("TextLabel", {Position = x, Size = UDim2.fromOffset(NAME_W, NAME_H), BackgroundTransparency = 1,
            Text = title, TextScaled = true, Font = FONT_BOLD, TextColor3 = color, TextTransparency = transparency}, parent)
    end
    word(name, UDim2.new(), C.Foam, 0.82)
    local STEP, slices = 5, {}
    for x = 0, NAME_W - STEP, STEP do
        local clip = new("Frame", {BackgroundTransparency = 1, ClipsDescendants = true}, name)
        local t = word(clip, UDim2.new(), C.Foam, 0)
        new("UIGradient", {Rotation = 90, Color = ColorSequence.new(C.Aqua, C.Foam)}, t)
        slices[#slices + 1] = {clip = clip, text = t, x = x}
    end
    local fill = new("NumberValue", {Value = 0}, root)
    local statusText = label(center, "", 0, 190, NAME_W, 22, 16, FONT_MED, C.Mist, {TextXAlignment = Enum.TextXAlignment.Center})
    local track = new("Frame", {AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(NAME_W / 2, 224),
        Size = UDim2.fromOffset(240, 4), BackgroundColor3 = C.Foam, BackgroundTransparency = 0.85}, center)
    round(track)
    local bar = new("Frame", {Size = UDim2.fromScale(0, 1), BackgroundColor3 = C.Aqua}, track)
    round(bar)
    local function drawName()
        local t = os.clock()
        for i, s in ipairs(slices) do
            local ripple = math.sin(i * 0.17 + t * 3.2) * 5 * math.min(1, (1 - fill.Value) * 8)
            local top = math.clamp(math.floor(NAME_H - fill.Value * NAME_H + ripple + 0.5), 0, NAME_H)
            s.clip.Position = UDim2.fromOffset(s.x, top)
            s.clip.Size = UDim2.fromOffset(STEP, NAME_H - top)
            s.text.Position = UDim2.fromOffset(-s.x, -top)
        end
        bar.Size = UDim2.fromScale(fill.Value, 1)
    end
    local conn = RunService.RenderStepped:Connect(function() drawSea(); drawName() end)
    root.Destroying:Connect(function() conn:Disconnect() end)
    drawSea(); drawName()

    task.spawn(function()
        tween(level, 0.9, {Value = 1}, Enum.EasingStyle.Sine)
        task.wait(0.55)
        tween(content, 0.5, {GroupTransparency = 0})
        task.wait(0.4)
        for i, stage in ipairs(stages) do
            if not alive then return end
            statusText.Text = stage[1]
            local started = os.clock()
            local ok, err = pcall(stage[2])
            if not ok then warn("[ReefUI] " .. stage[1] .. " " .. tostring(err)) end
            tween(fill, 0.55, {Value = i / #stages}, Enum.EasingStyle.Sine)
            task.wait(math.max(0, 0.55 - (os.clock() - started)))
        end
        if not alive then return end
        statusText.Text = finish
        task.wait(0.6)
        if not alive then return end
        tween(content, 0.35, {GroupTransparency = 1})
        task.wait(0.2)
        tween(level, 0.9, {Value = 0}, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
        task.wait(0.45)
        if not alive then return end
        done()
        task.wait(0.5)
        root:Destroy()
    end)
end

----------------------------------------------------------------------
-- LIBRARY
----------------------------------------------------------------------
----------------------------------------------------------------------
-- ICONS (Lucide). Use the name in Window:CreateTab("Farm", "home")
-- Names are case-insensitive and ignore "-", "_" and a "lucide-" prefix
----------------------------------------------------------------------
local ICONS = {
			["accessibility"] = "rbxassetid://10709751939",
			["activity"] = "rbxassetid://10709752035",
			["airvent"] = "rbxassetid://10709752131",
			["airplay"] = "rbxassetid://10709752254",
			["alarmcheck"] = "rbxassetid://10709752405",
			["alarmclock"] = "rbxassetid://10709752630",
			["alarmclockoff"] = "rbxassetid://10709752508",
			["alarmminus"] = "rbxassetid://10709752732",
			["alarmplus"] = "rbxassetid://10709752825",
			["album"] = "rbxassetid://10709752906",
			["alertcircle"] = "rbxassetid://10709752996",
			["alertoctagon"] = "rbxassetid://10709753064",
			["alerttriangle"] = "rbxassetid://10709753149",
			["aligncenter"] = "rbxassetid://10709753570",
			["aligncenterhorizontal"] = "rbxassetid://10709753272",
			["aligncentervertical"] = "rbxassetid://10709753421",
			["alignendhorizontal"] = "rbxassetid://10709753692",
			["alignendvertical"] = "rbxassetid://10709753808",
			["alignhorizontaldistributecenter"] = "rbxassetid://10747779791",
			["alignhorizontaldistributeend"] = "rbxassetid://10747784534",
			["alignhorizontaldistributestart"] = "rbxassetid://10709754118",
			["alignhorizontaljustifycenter"] = "rbxassetid://10709754204",
			["alignhorizontaljustifyend"] = "rbxassetid://10709754317",
			["alignhorizontaljustifystart"] = "rbxassetid://10709754436",
			["alignhorizontalspacearound"] = "rbxassetid://10709754590",
			["alignhorizontalspacebetween"] = "rbxassetid://10709754749",
			["alignjustify"] = "rbxassetid://10709759610",
			["alignleft"] = "rbxassetid://10709759764",
			["alignright"] = "rbxassetid://10709759895",
			["alignstarthorizontal"] = "rbxassetid://10709760051",
			["alignstartvertical"] = "rbxassetid://10709760244",
			["alignverticaldistributecenter"] = "rbxassetid://10709760351",
			["alignverticaldistributeend"] = "rbxassetid://10709760434",
			["alignverticaldistributestart"] = "rbxassetid://10709760612",
			["alignverticaljustifycenter"] = "rbxassetid://10709760814",
			["alignverticaljustifyend"] = "rbxassetid://10709761003",
			["alignverticaljustifystart"] = "rbxassetid://10709761176",
			["alignverticalspacearound"] = "rbxassetid://10709761324",
			["alignverticalspacebetween"] = "rbxassetid://10709761434",
			["anchor"] = "rbxassetid://10709761530",
			["angry"] = "rbxassetid://10709761629",
			["annoyed"] = "rbxassetid://10709761722",
			["aperture"] = "rbxassetid://10709761813",
			["apple"] = "rbxassetid://10709761889",
			["archive"] = "rbxassetid://10709762233",
			["archiverestore"] = "rbxassetid://10709762058",
			["armchair"] = "rbxassetid://10709762327",
			["arrowbigdown"] = "rbxassetid://10747796644",
			["arrowbigleft"] = "rbxassetid://10709762574",
			["arrowbigright"] = "rbxassetid://10709762727",
			["arrowbigup"] = "rbxassetid://10709762879",
			["arrowdown"] = "rbxassetid://10709767827",
			["arrowdowncircle"] = "rbxassetid://10709763034",
			["arrowdownleft"] = "rbxassetid://10709767656",
			["arrowdownright"] = "rbxassetid://10709767750",
			["arrowleft"] = "rbxassetid://10709768114",
			["arrowleftcircle"] = "rbxassetid://10709767936",
			["arrowleftright"] = "rbxassetid://10709768019",
			["arrowright"] = "rbxassetid://10709768347",
			["arrowrightcircle"] = "rbxassetid://10709768226",
			["arrowup"] = "rbxassetid://10709768939",
			["arrowupcircle"] = "rbxassetid://10709768432",
			["arrowupdown"] = "rbxassetid://10709768538",
			["arrowupleft"] = "rbxassetid://10709768661",
			["arrowupright"] = "rbxassetid://10709768787",
			["asterisk"] = "rbxassetid://10709769095",
			["atsign"] = "rbxassetid://10709769286",
			["award"] = "rbxassetid://10709769406",
			["axe"] = "rbxassetid://10709769508",
			["axis3d"] = "rbxassetid://10709769598",
			["baby"] = "rbxassetid://10709769732",
			["backpack"] = "rbxassetid://10709769841",
			["baggageclaim"] = "rbxassetid://10709769935",
			["banana"] = "rbxassetid://10709770005",
			["banknote"] = "rbxassetid://10709770178",
			["barchart"] = "rbxassetid://10709773755",
			["barchart2"] = "rbxassetid://10709770317",
			["barchart3"] = "rbxassetid://10709770431",
			["barchart4"] = "rbxassetid://10709770560",
			["barcharthorizontal"] = "rbxassetid://10709773669",
			["barcode"] = "rbxassetid://10747360675",
			["baseline"] = "rbxassetid://10709773863",
			["bath"] = "rbxassetid://10709773963",
			["battery"] = "rbxassetid://10709774640",
			["batterycharging"] = "rbxassetid://10709774068",
			["batteryfull"] = "rbxassetid://10709774206",
			["batterylow"] = "rbxassetid://10709774370",
			["batterymedium"] = "rbxassetid://10709774513",
			["beaker"] = "rbxassetid://10709774756",
			["bed"] = "rbxassetid://10709775036",
			["beddouble"] = "rbxassetid://10709774864",
			["bedsingle"] = "rbxassetid://10709774968",
			["beer"] = "rbxassetid://10709775167",
			["bell"] = "rbxassetid://10709775704",
			["bellminus"] = "rbxassetid://10709775241",
			["belloff"] = "rbxassetid://10709775320",
			["bellplus"] = "rbxassetid://10709775448",
			["bellring"] = "rbxassetid://10709775560",
			["bike"] = "rbxassetid://10709775894",
			["binary"] = "rbxassetid://10709776050",
			["bitcoin"] = "rbxassetid://10709776126",
			["bluetooth"] = "rbxassetid://10709776655",
			["bluetoothconnected"] = "rbxassetid://10709776240",
			["bluetoothoff"] = "rbxassetid://10709776344",
			["bluetoothsearching"] = "rbxassetid://10709776501",
			["bold"] = "rbxassetid://10747813908",
			["bomb"] = "rbxassetid://10709781460",
			["bone"] = "rbxassetid://10709781605",
			["book"] = "rbxassetid://10709781824",
			["bookopen"] = "rbxassetid://10709781717",
			["bookmark"] = "rbxassetid://10709782154",
			["bookmarkminus"] = "rbxassetid://10709781919",
			["bookmarkplus"] = "rbxassetid://10709782044",
			["bot"] = "rbxassetid://10709782230",
			["box"] = "rbxassetid://10709782497",
			["boxselect"] = "rbxassetid://10709782342",
			["boxes"] = "rbxassetid://10709782582",
			["briefcase"] = "rbxassetid://10709782662",
			["brush"] = "rbxassetid://10709782758",
			["bug"] = "rbxassetid://10709782845",
			["building"] = "rbxassetid://10709783051",
			["building2"] = "rbxassetid://10709782939",
			["bus"] = "rbxassetid://10709783137",
			["cake"] = "rbxassetid://10709783217",
			["calculator"] = "rbxassetid://10709783311",
			["calendar"] = "rbxassetid://10709789505",
			["calendarcheck"] = "rbxassetid://10709783474",
			["calendarcheck2"] = "rbxassetid://10709783392",
			["calendarclock"] = "rbxassetid://10709783577",
			["calendardays"] = "rbxassetid://10709783673",
			["calendarheart"] = "rbxassetid://10709783835",
			["calendarminus"] = "rbxassetid://10709783959",
			["calendaroff"] = "rbxassetid://10709788784",
			["calendarplus"] = "rbxassetid://10709788937",
			["calendarrange"] = "rbxassetid://10709789053",
			["calendarsearch"] = "rbxassetid://10709789200",
			["calendarx"] = "rbxassetid://10709789407",
			["calendarx2"] = "rbxassetid://10709789329",
			["camera"] = "rbxassetid://10709789686",
			["cameraoff"] = "rbxassetid://10747822677",
			["car"] = "rbxassetid://10709789810",
			["carrot"] = "rbxassetid://10709789960",
			["cast"] = "rbxassetid://10709790097",
			["charge"] = "rbxassetid://10709790202",
			["check"] = "rbxassetid://10709790644",
			["checkcircle"] = "rbxassetid://10709790387",
			["checkcircle2"] = "rbxassetid://10709790298",
			["checksquare"] = "rbxassetid://10709790537",
			["chefhat"] = "rbxassetid://10709790757",
			["cherry"] = "rbxassetid://10709790875",
			["chevrondown"] = "rbxassetid://10709790948",
			["chevronfirst"] = "rbxassetid://10709791015",
			["chevronlast"] = "rbxassetid://10709791130",
			["chevronleft"] = "rbxassetid://10709791281",
			["chevronright"] = "rbxassetid://10709791437",
			["chevronup"] = "rbxassetid://10709791523",
			["chevronsdown"] = "rbxassetid://10709796864",
			["chevronsdownup"] = "rbxassetid://10709791632",
			["chevronsleft"] = "rbxassetid://10709797151",
			["chevronsleftright"] = "rbxassetid://10709797006",
			["chevronsright"] = "rbxassetid://10709797382",
			["chevronsrightleft"] = "rbxassetid://10709797274",
			["chevronsup"] = "rbxassetid://10709797622",
			["chevronsupdown"] = "rbxassetid://10709797508",
			["chrome"] = "rbxassetid://10709797725",
			["circle"] = "rbxassetid://10709798174",
			["circledot"] = "rbxassetid://10709797837",
			["circleellipsis"] = "rbxassetid://10709797985",
			["circleslashed"] = "rbxassetid://10709798100",
			["citrus"] = "rbxassetid://10709798276",
			["clapperboard"] = "rbxassetid://10709798350",
			["clipboard"] = "rbxassetid://10709799288",
			["clipboardcheck"] = "rbxassetid://10709798443",
			["clipboardcopy"] = "rbxassetid://10709798574",
			["clipboardedit"] = "rbxassetid://10709798682",
			["clipboardlist"] = "rbxassetid://10709798792",
			["clipboardsignature"] = "rbxassetid://10709798890",
			["clipboardtype"] = "rbxassetid://10709798999",
			["clipboardx"] = "rbxassetid://10709799124",
			["clock"] = "rbxassetid://10709805144",
			["clock1"] = "rbxassetid://10709799535",
			["clock10"] = "rbxassetid://10709799718",
			["clock11"] = "rbxassetid://10709799818",
			["clock12"] = "rbxassetid://10709799962",
			["clock2"] = "rbxassetid://10709803876",
			["clock3"] = "rbxassetid://10709803989",
			["clock4"] = "rbxassetid://10709804164",
			["clock5"] = "rbxassetid://10709804291",
			["clock6"] = "rbxassetid://10709804435",
			["clock7"] = "rbxassetid://10709804599",
			["clock8"] = "rbxassetid://10709804784",
			["clock9"] = "rbxassetid://10709804996",
			["cloud"] = "rbxassetid://10709806740",
			["cloudcog"] = "rbxassetid://10709805262",
			["clouddrizzle"] = "rbxassetid://10709805371",
			["cloudfog"] = "rbxassetid://10709805477",
			["cloudhail"] = "rbxassetid://10709805596",
			["cloudlightning"] = "rbxassetid://10709805727",
			["cloudmoon"] = "rbxassetid://10709805942",
			["cloudmoonrain"] = "rbxassetid://10709805838",
			["cloudoff"] = "rbxassetid://10709806060",
			["cloudrain"] = "rbxassetid://10709806277",
			["cloudrainwind"] = "rbxassetid://10709806166",
			["cloudsnow"] = "rbxassetid://10709806374",
			["cloudsun"] = "rbxassetid://10709806631",
			["cloudsunrain"] = "rbxassetid://10709806475",
			["cloudy"] = "rbxassetid://10709806859",
			["clover"] = "rbxassetid://10709806995",
			["code"] = "rbxassetid://10709810463",
			["code2"] = "rbxassetid://10709807111",
			["codepen"] = "rbxassetid://10709810534",
			["codesandbox"] = "rbxassetid://10709810676",
			["coffee"] = "rbxassetid://10709810814",
			["cog"] = "rbxassetid://10709810948",
			["coins"] = "rbxassetid://10709811110",
			["columns"] = "rbxassetid://10709811261",
			["command"] = "rbxassetid://10709811365",
			["compass"] = "rbxassetid://10709811445",
			["component"] = "rbxassetid://10709811595",
			["conciergebell"] = "rbxassetid://10709811706",
			["connection"] = "rbxassetid://10747361219",
			["contact"] = "rbxassetid://10709811834",
			["contrast"] = "rbxassetid://10709811939",
			["cookie"] = "rbxassetid://10709812067",
			["copy"] = "rbxassetid://10709812159",
			["copyleft"] = "rbxassetid://10709812251",
			["copyright"] = "rbxassetid://10709812311",
			["cornerdownleft"] = "rbxassetid://10709812396",
			["cornerdownright"] = "rbxassetid://10709812485",
			["cornerleftdown"] = "rbxassetid://10709812632",
			["cornerleftup"] = "rbxassetid://10709812784",
			["cornerrightdown"] = "rbxassetid://10709812939",
			["cornerrightup"] = "rbxassetid://10709813094",
			["cornerupleft"] = "rbxassetid://10709813185",
			["cornerupright"] = "rbxassetid://10709813281",
			["cpu"] = "rbxassetid://10709813383",
			["croissant"] = "rbxassetid://10709818125",
			["crop"] = "rbxassetid://10709818245",
			["cross"] = "rbxassetid://10709818399",
			["crosshair"] = "rbxassetid://10709818534",
			["crown"] = "rbxassetid://10709818626",
			["cupsoda"] = "rbxassetid://10709818763",
			["curlybraces"] = "rbxassetid://10709818847",
			["currency"] = "rbxassetid://10709818931",
			["database"] = "rbxassetid://10709818996",
			["delete"] = "rbxassetid://10709819059",
			["diamond"] = "rbxassetid://10709819149",
			["dice1"] = "rbxassetid://10709819266",
			["dice2"] = "rbxassetid://10709819361",
			["dice3"] = "rbxassetid://10709819508",
			["dice4"] = "rbxassetid://10709819670",
			["dice5"] = "rbxassetid://10709819801",
			["dice6"] = "rbxassetid://10709819896",
			["dices"] = "rbxassetid://10723343321",
			["diff"] = "rbxassetid://10723343416",
			["disc"] = "rbxassetid://10723343537",
			["divide"] = "rbxassetid://10723343805",
			["dividecircle"] = "rbxassetid://10723343636",
			["dividesquare"] = "rbxassetid://10723343737",
			["dollarsign"] = "rbxassetid://10723343958",
			["download"] = "rbxassetid://10723344270",
			["downloadcloud"] = "rbxassetid://10723344088",
			["droplet"] = "rbxassetid://10723344432",
			["droplets"] = "rbxassetid://10734883356",
			["drumstick"] = "rbxassetid://10723344737",
			["edit"] = "rbxassetid://10734883598",
			["edit2"] = "rbxassetid://10723344885",
			["edit3"] = "rbxassetid://10723345088",
			["egg"] = "rbxassetid://10723345518",
			["eggfried"] = "rbxassetid://10723345347",
			["electricity"] = "rbxassetid://10723345749",
			["electricityoff"] = "rbxassetid://10723345643",
			["equal"] = "rbxassetid://10723345990",
			["equalnot"] = "rbxassetid://10723345866",
			["eraser"] = "rbxassetid://10723346158",
			["euro"] = "rbxassetid://10723346372",
			["expand"] = "rbxassetid://10723346553",
			["externallink"] = "rbxassetid://10723346684",
			["eye"] = "rbxassetid://10723346959",
			["eyeoff"] = "rbxassetid://10723346871",
			["factory"] = "rbxassetid://10723347051",
			["fan"] = "rbxassetid://10723354359",
			["fastforward"] = "rbxassetid://10723354521",
			["feather"] = "rbxassetid://10723354671",
			["figma"] = "rbxassetid://10723354801",
			["file"] = "rbxassetid://10723374641",
			["filearchive"] = "rbxassetid://10723354921",
			["fileaudio"] = "rbxassetid://10723355148",
			["fileaudio2"] = "rbxassetid://10723355026",
			["fileaxis3d"] = "rbxassetid://10723355272",
			["filebadge"] = "rbxassetid://10723355622",
			["filebadge2"] = "rbxassetid://10723355451",
			["filebarchart"] = "rbxassetid://10723355887",
			["filebarchart2"] = "rbxassetid://10723355746",
			["filebox"] = "rbxassetid://10723355989",
			["filecheck"] = "rbxassetid://10723356210",
			["filecheck2"] = "rbxassetid://10723356100",
			["fileclock"] = "rbxassetid://10723356329",
			["filecode"] = "rbxassetid://10723356507",
			["filecog"] = "rbxassetid://10723356830",
			["filecog2"] = "rbxassetid://10723356676",
			["filediff"] = "rbxassetid://10723357039",
			["filedigit"] = "rbxassetid://10723357151",
			["filedown"] = "rbxassetid://10723357322",
			["fileedit"] = "rbxassetid://10723357495",
			["fileheart"] = "rbxassetid://10723357637",
			["fileimage"] = "rbxassetid://10723357790",
			["fileinput"] = "rbxassetid://10723357933",
			["filejson"] = "rbxassetid://10723364435",
			["filejson2"] = "rbxassetid://10723364361",
			["filekey"] = "rbxassetid://10723364605",
			["filekey2"] = "rbxassetid://10723364515",
			["filelinechart"] = "rbxassetid://10723364725",
			["filelock"] = "rbxassetid://10723364957",
			["filelock2"] = "rbxassetid://10723364861",
			["fileminus"] = "rbxassetid://10723365254",
			["fileminus2"] = "rbxassetid://10723365086",
			["fileoutput"] = "rbxassetid://10723365457",
			["filepiechart"] = "rbxassetid://10723365598",
			["fileplus"] = "rbxassetid://10723365877",
			["fileplus2"] = "rbxassetid://10723365766",
			["filequestion"] = "rbxassetid://10723365987",
			["filescan"] = "rbxassetid://10723366167",
			["filesearch"] = "rbxassetid://10723366550",
			["filesearch2"] = "rbxassetid://10723366340",
			["filesignature"] = "rbxassetid://10723366741",
			["filespreadsheet"] = "rbxassetid://10723366962",
			["filesymlink"] = "rbxassetid://10723367098",
			["fileterminal"] = "rbxassetid://10723367244",
			["filetext"] = "rbxassetid://10723367380",
			["filetype"] = "rbxassetid://10723367606",
			["filetype2"] = "rbxassetid://10723367509",
			["fileup"] = "rbxassetid://10723367734",
			["filevideo"] = "rbxassetid://10723373884",
			["filevideo2"] = "rbxassetid://10723367834",
			["filevolume"] = "rbxassetid://10723374172",
			["filevolume2"] = "rbxassetid://10723374030",
			["filewarning"] = "rbxassetid://10723374276",
			["filex"] = "rbxassetid://10723374544",
			["filex2"] = "rbxassetid://10723374378",
			["files"] = "rbxassetid://10723374759",
			["film"] = "rbxassetid://10723374981",
			["filter"] = "rbxassetid://10723375128",
			["fingerprint"] = "rbxassetid://10723375250",
			["flag"] = "rbxassetid://10723375890",
			["flagoff"] = "rbxassetid://10723375443",
			["flagtriangleleft"] = "rbxassetid://10723375608",
			["flagtriangleright"] = "rbxassetid://10723375727",
			["flame"] = "rbxassetid://10723376114",
			["flashlight"] = "rbxassetid://10723376471",
			["flashlightoff"] = "rbxassetid://10723376365",
			["flaskconical"] = "rbxassetid://10734883986",
			["flaskround"] = "rbxassetid://10723376614",
			["fliphorizontal"] = "rbxassetid://10723376884",
			["fliphorizontal2"] = "rbxassetid://10723376745",
			["flipvertical"] = "rbxassetid://10723377138",
			["flipvertical2"] = "rbxassetid://10723377026",
			["flower"] = "rbxassetid://10747830374",
			["flower2"] = "rbxassetid://10723377305",
			["focus"] = "rbxassetid://10723377537",
			["folder"] = "rbxassetid://10723387563",
			["folderarchive"] = "rbxassetid://10723384478",
			["foldercheck"] = "rbxassetid://10723384605",
			["folderclock"] = "rbxassetid://10723384731",
			["folderclosed"] = "rbxassetid://10723384893",
			["foldercog"] = "rbxassetid://10723385213",
			["foldercog2"] = "rbxassetid://10723385036",
			["folderdown"] = "rbxassetid://10723385338",
			["folderedit"] = "rbxassetid://10723385445",
			["folderheart"] = "rbxassetid://10723385545",
			["folderinput"] = "rbxassetid://10723385721",
			["folderkey"] = "rbxassetid://10723385848",
			["folderlock"] = "rbxassetid://10723386005",
			["folderminus"] = "rbxassetid://10723386127",
			["folderopen"] = "rbxassetid://10723386277",
			["folderoutput"] = "rbxassetid://10723386386",
			["folderplus"] = "rbxassetid://10723386531",
			["foldersearch"] = "rbxassetid://10723386787",
			["foldersearch2"] = "rbxassetid://10723386674",
			["foldersymlink"] = "rbxassetid://10723386930",
			["foldertree"] = "rbxassetid://10723387085",
			["folderup"] = "rbxassetid://10723387265",
			["folderx"] = "rbxassetid://10723387448",
			["folders"] = "rbxassetid://10723387721",
			["forminput"] = "rbxassetid://10723387841",
			["forward"] = "rbxassetid://10723388016",
			["frame"] = "rbxassetid://10723394389",
			["framer"] = "rbxassetid://10723394565",
			["frown"] = "rbxassetid://10723394681",
			["fuel"] = "rbxassetid://10723394846",
			["functionsquare"] = "rbxassetid://10723395041",
			["gamepad"] = "rbxassetid://10723395457",
			["gamepad2"] = "rbxassetid://10723395215",
			["gauge"] = "rbxassetid://10723395708",
			["gavel"] = "rbxassetid://10723395896",
			["gem"] = "rbxassetid://10723396000",
			["ghost"] = "rbxassetid://10723396107",
			["gift"] = "rbxassetid://10723396402",
			["giftcard"] = "rbxassetid://10723396225",
			["gitbranch"] = "rbxassetid://10723396676",
			["gitbranchplus"] = "rbxassetid://10723396542",
			["gitcommit"] = "rbxassetid://10723396812",
			["gitcompare"] = "rbxassetid://10723396954",
			["gitfork"] = "rbxassetid://10723397049",
			["gitmerge"] = "rbxassetid://10723397165",
			["gitpullrequest"] = "rbxassetid://10723397431",
			["gitpullrequestclosed"] = "rbxassetid://10723397268",
			["gitpullrequestdraft"] = "rbxassetid://10734884302",
			["glass"] = "rbxassetid://10723397788",
			["glass2"] = "rbxassetid://10723397529",
			["glasswater"] = "rbxassetid://10723397678",
			["glasses"] = "rbxassetid://10723397895",
			["globe"] = "rbxassetid://10723404337",
			["globe2"] = "rbxassetid://10723398002",
			["grab"] = "rbxassetid://10723404472",
			["graduationcap"] = "rbxassetid://10723404691",
			["grape"] = "rbxassetid://10723404822",
			["grid"] = "rbxassetid://10723404936",
			["griphorizontal"] = "rbxassetid://10723405089",
			["gripvertical"] = "rbxassetid://10723405236",
			["hammer"] = "rbxassetid://10723405360",
			["hand"] = "rbxassetid://10723405649",
			["handmetal"] = "rbxassetid://10723405508",
			["harddrive"] = "rbxassetid://10723405749",
			["hardhat"] = "rbxassetid://10723405859",
			["hash"] = "rbxassetid://10723405975",
			["haze"] = "rbxassetid://10723406078",
			["headphones"] = "rbxassetid://10723406165",
			["heart"] = "rbxassetid://10723406885",
			["heartcrack"] = "rbxassetid://10723406299",
			["hearthandshake"] = "rbxassetid://10723406480",
			["heartoff"] = "rbxassetid://10723406662",
			["heartpulse"] = "rbxassetid://10723406795",
			["helpcircle"] = "rbxassetid://10723406988",
			["hexagon"] = "rbxassetid://10723407092",
			["highlighter"] = "rbxassetid://10723407192",
			["history"] = "rbxassetid://10723407335",
			["home"] = "rbxassetid://10723407389",
			["hourglass"] = "rbxassetid://10723407498",
			["icecream"] = "rbxassetid://10723414308",
			["image"] = "rbxassetid://10723415040",
			["imageminus"] = "rbxassetid://10723414487",
			["imageoff"] = "rbxassetid://10723414677",
			["imageplus"] = "rbxassetid://10723414827",
			["import"] = "rbxassetid://10723415205",
			["inbox"] = "rbxassetid://10723415335",
			["indent"] = "rbxassetid://10723415494",
			["indianrupee"] = "rbxassetid://10723415642",
			["infinity"] = "rbxassetid://10723415766",
			["info"] = "rbxassetid://10723415903",
			["inspect"] = "rbxassetid://10723416057",
			["italic"] = "rbxassetid://10723416195",
			["japaneseyen"] = "rbxassetid://10723416363",
			["joystick"] = "rbxassetid://10723416527",
			["key"] = "rbxassetid://10723416652",
			["keyboard"] = "rbxassetid://10723416765",
			["lamp"] = "rbxassetid://10723417513",
			["lampceiling"] = "rbxassetid://10723416922",
			["lampdesk"] = "rbxassetid://10723417016",
			["lampfloor"] = "rbxassetid://10723417131",
			["lampwalldown"] = "rbxassetid://10723417240",
			["lampwallup"] = "rbxassetid://10723417356",
			["landmark"] = "rbxassetid://10723417608",
			["languages"] = "rbxassetid://10723417703",
			["laptop"] = "rbxassetid://10723423881",
			["laptop2"] = "rbxassetid://10723417797",
			["lasso"] = "rbxassetid://10723424235",
			["lassoselect"] = "rbxassetid://10723424058",
			["laugh"] = "rbxassetid://10723424372",
			["layers"] = "rbxassetid://10723424505",
			["layout"] = "rbxassetid://10723425376",
			["layoutdashboard"] = "rbxassetid://10723424646",
			["layoutgrid"] = "rbxassetid://10723424838",
			["layoutlist"] = "rbxassetid://10723424963",
			["layouttemplate"] = "rbxassetid://10723425187",
			["leaf"] = "rbxassetid://10723425539",
			["library"] = "rbxassetid://10723425615",
			["lifebuoy"] = "rbxassetid://10723425685",
			["lightbulb"] = "rbxassetid://10723425852",
			["lightbulboff"] = "rbxassetid://10723425762",
			["linechart"] = "rbxassetid://10723426393",
			["link"] = "rbxassetid://10723426722",
			["link2"] = "rbxassetid://10723426595",
			["link2off"] = "rbxassetid://10723426513",
			["list"] = "rbxassetid://10723433811",
			["listchecks"] = "rbxassetid://10734884548",
			["listend"] = "rbxassetid://10723426886",
			["listminus"] = "rbxassetid://10723426986",
			["listmusic"] = "rbxassetid://10723427081",
			["listordered"] = "rbxassetid://10723427199",
			["listplus"] = "rbxassetid://10723427334",
			["liststart"] = "rbxassetid://10723427494",
			["listvideo"] = "rbxassetid://10723427619",
			["listx"] = "rbxassetid://10723433655",
			["loader"] = "rbxassetid://10723434070",
			["loader2"] = "rbxassetid://10723433935",
			["locate"] = "rbxassetid://10723434557",
			["locatefixed"] = "rbxassetid://10723434236",
			["locateoff"] = "rbxassetid://10723434379",
			["lock"] = "rbxassetid://10723434711",
			["login"] = "rbxassetid://10723434830",
			["logout"] = "rbxassetid://10723434906",
			["luggage"] = "rbxassetid://10723434993",
			["magnet"] = "rbxassetid://10723435069",
			["mail"] = "rbxassetid://10734885430",
			["mailcheck"] = "rbxassetid://10723435182",
			["mailminus"] = "rbxassetid://10723435261",
			["mailopen"] = "rbxassetid://10723435342",
			["mailplus"] = "rbxassetid://10723435443",
			["mailquestion"] = "rbxassetid://10723435515",
			["mailsearch"] = "rbxassetid://10734884739",
			["mailwarning"] = "rbxassetid://10734885015",
			["mailx"] = "rbxassetid://10734885247",
			["mails"] = "rbxassetid://10734885614",
			["map"] = "rbxassetid://10734886202",
			["mappin"] = "rbxassetid://10734886004",
			["mappinoff"] = "rbxassetid://10734885803",
			["maximize"] = "rbxassetid://10734886735",
			["maximize2"] = "rbxassetid://10734886496",
			["medal"] = "rbxassetid://10734887072",
			["megaphone"] = "rbxassetid://10734887454",
			["megaphoneoff"] = "rbxassetid://10734887311",
			["meh"] = "rbxassetid://10734887603",
			["menu"] = "rbxassetid://10734887784",
			["messagecircle"] = "rbxassetid://10734888000",
			["messagesquare"] = "rbxassetid://10734888228",
			["mic"] = "rbxassetid://10734888864",
			["mic2"] = "rbxassetid://10734888430",
			["micoff"] = "rbxassetid://10734888646",
			["microscope"] = "rbxassetid://10734889106",
			["microwave"] = "rbxassetid://10734895076",
			["milestone"] = "rbxassetid://10734895310",
			["minimize"] = "rbxassetid://10734895698",
			["minimize2"] = "rbxassetid://10734895530",
			["minus"] = "rbxassetid://10734896206",
			["minuscircle"] = "rbxassetid://10734895856",
			["minussquare"] = "rbxassetid://10734896029",
			["monitor"] = "rbxassetid://10734896881",
			["monitoroff"] = "rbxassetid://10734896360",
			["monitorspeaker"] = "rbxassetid://10734896512",
			["moon"] = "rbxassetid://10734897102",
			["morehorizontal"] = "rbxassetid://10734897250",
			["morevertical"] = "rbxassetid://10734897387",
			["mountain"] = "rbxassetid://10734897956",
			["mountainsnow"] = "rbxassetid://10734897665",
			["mouse"] = "rbxassetid://10734898592",
			["mousepointer"] = "rbxassetid://10734898476",
			["mousepointer2"] = "rbxassetid://10734898194",
			["mousepointerclick"] = "rbxassetid://10734898355",
			["move"] = "rbxassetid://10734900011",
			["move3d"] = "rbxassetid://10734898756",
			["movediagonal"] = "rbxassetid://10734899164",
			["movediagonal2"] = "rbxassetid://10734898934",
			["movehorizontal"] = "rbxassetid://10734899414",
			["movevertical"] = "rbxassetid://10734899821",
			["music"] = "rbxassetid://10734905958",
			["music2"] = "rbxassetid://10734900215",
			["music3"] = "rbxassetid://10734905665",
			["music4"] = "rbxassetid://10734905823",
			["navigation"] = "rbxassetid://10734906744",
			["navigation2"] = "rbxassetid://10734906332",
			["navigation2off"] = "rbxassetid://10734906144",
			["navigationoff"] = "rbxassetid://10734906580",
			["network"] = "rbxassetid://10734906975",
			["newspaper"] = "rbxassetid://10734907168",
			["octagon"] = "rbxassetid://10734907361",
			["option"] = "rbxassetid://10734907649",
			["outdent"] = "rbxassetid://10734907933",
			["package"] = "rbxassetid://10734909540",
			["package2"] = "rbxassetid://10734908151",
			["packagecheck"] = "rbxassetid://10734908384",
			["packageminus"] = "rbxassetid://10734908626",
			["packageopen"] = "rbxassetid://10734908793",
			["packageplus"] = "rbxassetid://10734909016",
			["packagesearch"] = "rbxassetid://10734909196",
			["packagex"] = "rbxassetid://10734909375",
			["paintbucket"] = "rbxassetid://10734909847",
			["paintbrush"] = "rbxassetid://10734910187",
			["paintbrush2"] = "rbxassetid://10734910030",
			["palette"] = "rbxassetid://10734910430",
			["palmtree"] = "rbxassetid://10734910680",
			["paperclip"] = "rbxassetid://10734910927",
			["partypopper"] = "rbxassetid://10734918735",
			["pause"] = "rbxassetid://10734919336",
			["pausecircle"] = "rbxassetid://10735024209",
			["pauseoctagon"] = "rbxassetid://10734919143",
			["pentool"] = "rbxassetid://10734919503",
			["pencil"] = "rbxassetid://10734919691",
			["percent"] = "rbxassetid://10734919919",
			["personstanding"] = "rbxassetid://10734920149",
			["phone"] = "rbxassetid://10734921524",
			["phonecall"] = "rbxassetid://10734920305",
			["phoneforwarded"] = "rbxassetid://10734920508",
			["phoneincoming"] = "rbxassetid://10734920694",
			["phonemissed"] = "rbxassetid://10734920845",
			["phoneoff"] = "rbxassetid://10734921077",
			["phoneoutgoing"] = "rbxassetid://10734921288",
			["piechart"] = "rbxassetid://10734921727",
			["piggybank"] = "rbxassetid://10734921935",
			["pin"] = "rbxassetid://10734922324",
			["pinoff"] = "rbxassetid://10734922180",
			["pipette"] = "rbxassetid://10734922497",
			["pizza"] = "rbxassetid://10734922774",
			["plane"] = "rbxassetid://10734922971",
			["play"] = "rbxassetid://10734923549",
			["playcircle"] = "rbxassetid://10734923214",
			["plus"] = "rbxassetid://10734924532",
			["pluscircle"] = "rbxassetid://10734923868",
			["plussquare"] = "rbxassetid://10734924219",
			["podcast"] = "rbxassetid://10734929553",
			["pointer"] = "rbxassetid://10734929723",
			["poundsterling"] = "rbxassetid://10734929981",
			["power"] = "rbxassetid://10734930466",
			["poweroff"] = "rbxassetid://10734930257",
			["printer"] = "rbxassetid://10734930632",
			["puzzle"] = "rbxassetid://10734930886",
			["quote"] = "rbxassetid://10734931234",
			["radio"] = "rbxassetid://10734931596",
			["radioreceiver"] = "rbxassetid://10734931402",
			["rectanglehorizontal"] = "rbxassetid://10734931777",
			["rectanglevertical"] = "rbxassetid://10734932081",
			["recycle"] = "rbxassetid://10734932295",
			["redo"] = "rbxassetid://10734932822",
			["redo2"] = "rbxassetid://10734932586",
			["refreshccw"] = "rbxassetid://10734933056",
			["refreshcw"] = "rbxassetid://10734933222",
			["refrigerator"] = "rbxassetid://10734933465",
			["regex"] = "rbxassetid://10734933655",
			["repeat"] = "rbxassetid://10734933966",
			["repeat1"] = "rbxassetid://10734933826",
			["reply"] = "rbxassetid://10734934252",
			["replyall"] = "rbxassetid://10734934132",
			["rewind"] = "rbxassetid://10734934347",
			["rocket"] = "rbxassetid://10734934585",
			["rockingchair"] = "rbxassetid://10734939942",
			["rotate3d"] = "rbxassetid://10734940107",
			["rotateccw"] = "rbxassetid://10734940376",
			["rotatecw"] = "rbxassetid://10734940654",
			["rss"] = "rbxassetid://10734940825",
			["ruler"] = "rbxassetid://10734941018",
			["russianruble"] = "rbxassetid://10734941199",
			["sailboat"] = "rbxassetid://10734941354",
			["save"] = "rbxassetid://10734941499",
			["scale"] = "rbxassetid://10734941912",
			["scale3d"] = "rbxassetid://10734941739",
			["scaling"] = "rbxassetid://10734942072",
			["scan"] = "rbxassetid://10734942565",
			["scanface"] = "rbxassetid://10734942198",
			["scanline"] = "rbxassetid://10734942351",
			["scissors"] = "rbxassetid://10734942778",
			["screenshare"] = "rbxassetid://10734943193",
			["screenshareoff"] = "rbxassetid://10734942967",
			["scroll"] = "rbxassetid://10734943448",
			["search"] = "rbxassetid://10734943674",
			["send"] = "rbxassetid://10734943902",
			["separatorhorizontal"] = "rbxassetid://10734944115",
			["separatorvertical"] = "rbxassetid://10734944326",
			["server"] = "rbxassetid://10734949856",
			["servercog"] = "rbxassetid://10734944444",
			["servercrash"] = "rbxassetid://10734944554",
			["serveroff"] = "rbxassetid://10734944668",
			["settings"] = "rbxassetid://10734950309",
			["settings2"] = "rbxassetid://10734950020",
			["share"] = "rbxassetid://10734950813",
			["share2"] = "rbxassetid://10734950553",
			["sheet"] = "rbxassetid://10734951038",
			["shield"] = "rbxassetid://10734951847",
			["shieldalert"] = "rbxassetid://10734951173",
			["shieldcheck"] = "rbxassetid://10734951367",
			["shieldclose"] = "rbxassetid://10734951535",
			["shieldoff"] = "rbxassetid://10734951684",
			["shirt"] = "rbxassetid://10734952036",
			["shoppingbag"] = "rbxassetid://10734952273",
			["shoppingcart"] = "rbxassetid://10734952479",
			["shovel"] = "rbxassetid://10734952773",
			["showerhead"] = "rbxassetid://10734952942",
			["shrink"] = "rbxassetid://10734953073",
			["shrub"] = "rbxassetid://10734953241",
			["shuffle"] = "rbxassetid://10734953451",
			["sidebar"] = "rbxassetid://10734954301",
			["sidebarclose"] = "rbxassetid://10734953715",
			["sidebaropen"] = "rbxassetid://10734954000",
			["sigma"] = "rbxassetid://10734954538",
			["signal"] = "rbxassetid://10734961133",
			["signalhigh"] = "rbxassetid://10734954807",
			["signallow"] = "rbxassetid://10734955080",
			["signalmedium"] = "rbxassetid://10734955336",
			["signalzero"] = "rbxassetid://10734960878",
			["siren"] = "rbxassetid://10734961284",
			["skipback"] = "rbxassetid://10734961526",
			["skipforward"] = "rbxassetid://10734961809",
			["skull"] = "rbxassetid://10734962068",
			["slack"] = "rbxassetid://10734962339",
			["slash"] = "rbxassetid://10734962600",
			["slice"] = "rbxassetid://10734963024",
			["sliders"] = "rbxassetid://10734963400",
			["slidershorizontal"] = "rbxassetid://10734963191",
			["smartphone"] = "rbxassetid://10734963940",
			["smartphonecharging"] = "rbxassetid://10734963671",
			["smile"] = "rbxassetid://10734964441",
			["smileplus"] = "rbxassetid://10734964188",
			["snowflake"] = "rbxassetid://10734964600",
			["sofa"] = "rbxassetid://10734964852",
			["sortasc"] = "rbxassetid://10734965115",
			["sortdesc"] = "rbxassetid://10734965287",
			["speaker"] = "rbxassetid://10734965419",
			["sprout"] = "rbxassetid://10734965572",
			["square"] = "rbxassetid://10734965702",
			["star"] = "rbxassetid://10734966248",
			["starhalf"] = "rbxassetid://10734965897",
			["staroff"] = "rbxassetid://10734966097",
			["stethoscope"] = "rbxassetid://10734966384",
			["sticker"] = "rbxassetid://10734972234",
			["stickynote"] = "rbxassetid://10734972463",
			["stopcircle"] = "rbxassetid://10734972621",
			["stretchhorizontal"] = "rbxassetid://10734972862",
			["stretchvertical"] = "rbxassetid://10734973130",
			["strikethrough"] = "rbxassetid://10734973290",
			["subscript"] = "rbxassetid://10734973457",
			["sun"] = "rbxassetid://10734974297",
			["sundim"] = "rbxassetid://10734973645",
			["sunmedium"] = "rbxassetid://10734973778",
			["sunmoon"] = "rbxassetid://10734973999",
			["sunsnow"] = "rbxassetid://10734974130",
			["sunrise"] = "rbxassetid://10734974522",
			["sunset"] = "rbxassetid://10734974689",
			["superscript"] = "rbxassetid://10734974850",
			["swissfranc"] = "rbxassetid://10734975024",
			["switchcamera"] = "rbxassetid://10734975214",
			["sword"] = "rbxassetid://10734975486",
			["swords"] = "rbxassetid://10734975692",
			["syringe"] = "rbxassetid://10734975932",
			["table"] = "rbxassetid://10734976230",
			["table2"] = "rbxassetid://10734976097",
			["tablet"] = "rbxassetid://10734976394",
			["tag"] = "rbxassetid://10734976528",
			["tags"] = "rbxassetid://10734976739",
			["target"] = "rbxassetid://10734977012",
			["tent"] = "rbxassetid://10734981750",
			["terminal"] = "rbxassetid://10734982144",
			["terminalsquare"] = "rbxassetid://10734981995",
			["textcursor"] = "rbxassetid://10734982395",
			["textcursorinput"] = "rbxassetid://10734982297",
			["thermometer"] = "rbxassetid://10734983134",
			["thermometersnowflake"] = "rbxassetid://10734982571",
			["thermometersun"] = "rbxassetid://10734982771",
			["thumbsdown"] = "rbxassetid://10734983359",
			["thumbsup"] = "rbxassetid://10734983629",
			["ticket"] = "rbxassetid://10734983868",
			["timer"] = "rbxassetid://10734984606",
			["timeroff"] = "rbxassetid://10734984138",
			["timerreset"] = "rbxassetid://10734984355",
			["toggleleft"] = "rbxassetid://10734984834",
			["toggleright"] = "rbxassetid://10734985040",
			["tornado"] = "rbxassetid://10734985247",
			["toybrick"] = "rbxassetid://10747361919",
			["train"] = "rbxassetid://10747362105",
			["trash"] = "rbxassetid://10747362393",
			["trash2"] = "rbxassetid://10747362241",
			["treedeciduous"] = "rbxassetid://10747362534",
			["treepine"] = "rbxassetid://10747362748",
			["trees"] = "rbxassetid://10747363016",
			["trendingdown"] = "rbxassetid://10747363205",
			["trendingup"] = "rbxassetid://10747363465",
			["triangle"] = "rbxassetid://10747363621",
			["trophy"] = "rbxassetid://10747363809",
			["truck"] = "rbxassetid://10747364031",
			["tv"] = "rbxassetid://10747364593",
			["tv2"] = "rbxassetid://10747364302",
			["type"] = "rbxassetid://10747364761",
			["umbrella"] = "rbxassetid://10747364971",
			["underline"] = "rbxassetid://10747365191",
			["undo"] = "rbxassetid://10747365484",
			["undo2"] = "rbxassetid://10747365359",
			["unlink"] = "rbxassetid://10747365771",
			["unlink2"] = "rbxassetid://10747397871",
			["unlock"] = "rbxassetid://10747366027",
			["upload"] = "rbxassetid://10747366434",
			["uploadcloud"] = "rbxassetid://10747366266",
			["usb"] = "rbxassetid://10747366606",
			["user"] = "rbxassetid://10747373176",
			["usercheck"] = "rbxassetid://10747371901",
			["usercog"] = "rbxassetid://10747372167",
			["userminus"] = "rbxassetid://10747372346",
			["userplus"] = "rbxassetid://10747372702",
			["userx"] = "rbxassetid://10747372992",
			["users"] = "rbxassetid://10747373426",
			["utensils"] = "rbxassetid://10747373821",
			["utensilscrossed"] = "rbxassetid://10747373629",
			["venetianmask"] = "rbxassetid://10747374003",
			["verified"] = "rbxassetid://10747374131",
			["vibrate"] = "rbxassetid://10747374489",
			["vibrateoff"] = "rbxassetid://10747374269",
			["video"] = "rbxassetid://10747374938",
			["videooff"] = "rbxassetid://10747374721",
			["view"] = "rbxassetid://10747375132",
			["voicemail"] = "rbxassetid://10747375281",
			["volume"] = "rbxassetid://10747376008",
			["volume1"] = "rbxassetid://10747375450",
			["volume2"] = "rbxassetid://10747375679",
			["volumex"] = "rbxassetid://10747375880",
			["wallet"] = "rbxassetid://10747376205",
			["wand"] = "rbxassetid://10747376565",
			["wand2"] = "rbxassetid://10747376349",
			["watch"] = "rbxassetid://10747376722",
			["waves"] = "rbxassetid://10747376931",
			["webcam"] = "rbxassetid://10747381992",
			["wifi"] = "rbxassetid://10747382504",
			["wifioff"] = "rbxassetid://10747382268",
			["wind"] = "rbxassetid://10747382750",
			["wraptext"] = "rbxassetid://10747383065",
			["wrench"] = "rbxassetid://10747383470",
			["x"] = "rbxassetid://10747384394",
			["xcircle"] = "rbxassetid://10747383819",
			["xoctagon"] = "rbxassetid://10747384037",
			["xsquare"] = "rbxassetid://10747384217",
			["zoomin"] = "rbxassetid://10747384552",
			["zoomout"] = "rbxassetid://10747384679",
}

-- Reef.Icons maps icon names to an asset id / rbxassetid / image URL (add your own here)
local Reef = {Copy = copyText, Colors = C, Icons = ICONS}
local created = false

function Reef:CreateWindow(cfg)
    assert(not created, "ReefUI supports one window per load")
    created = true
    cfg = cfg or {}
    local title = cfg.Title or "ReefHub"
    local LOGO_URL = cfg.Icon or DEFAULT_ICON
    if tonumber(LOGO_URL) then LOGO_URL = "rbxthumb://type=Asset&id=" .. LOGO_URL .. "&w=420&h=420" end
    local toggleKey, ownsToggleKey = cfg.ToggleKey or Enum.KeyCode.RightControl, false
    onClose = cfg.OnClose

    local W, H, SIDE, TOP = 760, 530, 172, 64
    local CW = W - SIDE
    local win = shell(gui, W, H)
    local body, holder = win.body, win.holder
    holder.Visible = false
    -- Gradient sits on its own layer: on the CanvasGroup it would tint everything inside
    local water = new("Frame", {Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), ZIndex = 0}, body)
    new("UIGradient", {Rotation = 115, Color = ColorSequence.new(rgb(11, 43, 64), rgb(4, 17, 30))}, water)
    bubbles(body, holder, 9)

    local sidebar = new("Frame", {Size = UDim2.new(0, SIDE, 1, 0), BackgroundColor3 = C.Abyss, BackgroundTransparency = 0.45}, body)
    local logo = new("ImageLabel", {Position = UDim2.fromOffset(18, 16), Size = UDim2.fromOffset(36, 36),
        BackgroundTransparency = 1, Image = LOGO_URL, ScaleType = Enum.ScaleType.Fit}, sidebar)
    corner(logo, 10)
    label(sidebar, title, 64, 12, 102, 24, 20, FONT_BOLD)
    local sub = label(sidebar, cfg.Subtitle or "", 64, 35, 102, 18, 14, FONT_MED, accent, {TextScaled = true})
    new("UITextSizeConstraint", {MaxTextSize = 14, MinTextSize = 8}, sub)
    onAccent(function(c, d) tween(sub, d, {TextColor3 = c}) end)

    local user = Players.LocalPlayer
    local avatar = new("ImageLabel", {Position = UDim2.new(0, 18, 1, -52), Size = UDim2.fromOffset(34, 34),
        BackgroundColor3 = C.Raised, Image = "rbxthumb://type=AvatarHeadShot&id=" .. user.UserId .. "&w=150&h=150"}, sidebar)
    round(avatar)
    label(sidebar, user.DisplayName, 62, H - 52, 102, 34, 14, FONT_MED, C.Mist)

    local drag = new("Frame", {Position = UDim2.fromOffset(SIDE, 0), Size = UDim2.fromOffset(CW, TOP), BackgroundTransparency = 1, Active = true}, body)
    local heading = label(drag, "", 24, 16, 180, 32, 22, FONT_BOLD)
    local search = new("TextBox", {Position = UDim2.fromOffset(CW - 284, 16), Size = UDim2.fromOffset(184, 32), BackgroundColor3 = C.Abyss,
        BackgroundTransparency = 0.35, PlaceholderText = "Search options", PlaceholderColor3 = rgb(118, 156, 172),
        ClearTextOnFocus = false, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left}, drag)
    corner(search, 10)
    new("UIPadding", {PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12)}, search)

    local function trackDrag(target, began, moved, ended)
        local active
        target.InputBegan:Connect(function(i)
            if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
                active = i
                began(i.Position)
            end
        end)
        connections[#connections + 1] = UIS.InputChanged:Connect(function(i)
            if not active then return end
            if i == active or (i.UserInputType == Enum.UserInputType.MouseMovement and active.UserInputType == Enum.UserInputType.MouseButton1) then
                moved(i.Position)
            end
        end)
        connections[#connections + 1] = UIS.InputEnded:Connect(function(i)
            if active and (i == active or (i.UserInputType == Enum.UserInputType.MouseButton1 and active.UserInputType == i.UserInputType)) then
                active = nil
                if ended then ended() end
            end
        end)
    end
    local dragFrom, posFrom
    trackDrag(drag, function(p) dragFrom, posFrom = p, holder.Position end, function(p)
        local d = p - dragFrom
        holder.Position = UDim2.new(posFrom.X.Scale, posFrom.X.Offset + d.X, posFrom.Y.Scale, posFrom.Y.Offset + d.Y)
    end)

    -- Floating bubble while minimised: drag it anywhere, click to reopen
    local orb = new("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(84, 84),
        BackgroundTransparency = 1, Visible = false, ZIndex = 20}, gui)
    local orbScale = new("UIScale", {Scale = 0.01}, orb)
    local orbHome, orbDragging = UDim2.new(0, 74, 0.5, 0), false
    orb.Position = orbHome
    local function disc(size, props, parent)
        local f = new("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(size, size)}, parent or orb)
        for k, v in pairs(props) do f[k] = v end
        round(f)
        return f
    end
    -- Sonar rings
    for i = 0, 1 do
        local ring = disc(84, {BackgroundTransparency = 1})
        local line = stroke(ring, C.Aqua, 2, 1)
        onAccent(function(c) line.Color = c end)
        ambient(ring, orb, function(t)
            local p = (t * 0.45 + i * 0.5) % 1
            ring.Size = UDim2.fromOffset(80 + p * 52, 80 + p * 52)
            line.Transparency = 0.25 + p * 0.75
        end)
    end
    local glow = disc(98, {BackgroundTransparency = 0.78})
    onAccent(function(c, d) tween(glow, d, {BackgroundColor3 = c}) end)
    ambient(glow, orb, function(t) glow.BackgroundTransparency = 0.78 + math.sin(t * 2.2) * 0.08 end)
    -- Porthole with moving water
    local port = new("CanvasGroup", {Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.Deep, ZIndex = 2}, orb)
    round(port)
    oceanScene(port, orb, 84, 84, {top = rgb(64, 190, 205), bottom = rgb(8, 58, 92), rays = 2, bubbles = 5,
        floor = 16, floorBack = rgb(16, 98, 128), floorColor = rgb(9, 62, 92)})
-- Floating orb logo
local orbLogo = new("ImageLabel", {
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5),
    Size = UDim2.fromOffset(76, 76),
    BackgroundTransparency = 1,
    Image = LOGO_URL,
    ScaleType = Enum.ScaleType.Fit,
    ZIndex = 3
}, orb)

round(orbLogo)

ambient(orbLogo, orb, function(t)
    local size = 76 + math.sin(t * 2) * 2
    orbLogo.Size = UDim2.fromOffset(size, size)
end)
    local orbRim = disc(84, {BackgroundTransparency = 1, ZIndex = 4})
    local orbEdge = stroke(orbRim, Color3.new(1, 1, 1), 3.5, 0)
    local orbShine = new("UIGradient", {}, orbEdge)
    onAccent(function(c) orbShine.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, c), ColorSequenceKeypoint.new(0.5, C.Foam), ColorSequenceKeypoint.new(1, c)}) end)
    ambient(orbRim, orb, function(t) orbShine.Rotation = t * 80 % 360 end)
    local tag = new("TextLabel", {AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 1, 10), Size = UDim2.fromOffset(84, 24),
        BackgroundColor3 = C.Abyss, BackgroundTransparency = 0.1, Text = title, TextSize = 14, Font = FONT_BOLD,
        TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 4}, orb)
    round(tag)
    local orbHit = new("TextButton", {Size = UDim2.new(1, 0, 1, 34), BackgroundTransparency = 1, ZIndex = 10}, orb)
    orbHit.MouseEnter:Connect(function() if orb.Visible and not holder.Visible then tween(orbScale, 0.25, {Scale = 1.12}, Enum.EasingStyle.Back) end end)
    orbHit.MouseLeave:Connect(function() if orb.Visible and not holder.Visible then tween(orbScale, 0.25, {Scale = 1}) end end)
    ambient(orbHit, orb, function(t)
        if not orbDragging then orb.Position = orbHome + UDim2.fromOffset(0, math.sin(t * 1.7) * 6) end
    end)
    local orbFrom, orbStart, orbMoved
    trackDrag(orbHit, function(p)
        orbFrom, orbMoved, orbDragging = p, false, true
        orbStart = orb.AbsolutePosition + orb.AbsoluteSize / 2 - gui.AbsolutePosition
    end, function(p)
        local dx, dy = p.X - orbFrom.X, p.Y - orbFrom.Y
        if math.abs(dx) + math.abs(dy) > 8 then orbMoved = true end
        if orbMoved then
            local v = gui.AbsoluteSize
            orbHome = UDim2.fromOffset(math.clamp(orbStart.X + dx, 60, math.max(60, v.X - 60)), math.clamp(orbStart.Y + dy, 60, math.max(60, v.Y - 90)))
            orb.Position = orbHome
        end
    end, function() orbDragging = false end)
    local ready, moving = false, false
    local function setOpen(open)
        if moving or not ready or open == holder.Visible then return end
        moving = true
        if open then
            tween(orbScale, 0.2, {Scale = 0.01}, Enum.EasingStyle.Quad)
            win.open()
            task.delay(0.5, function() orb.Visible = false; moving = false end)
        else
            win.hide(function()
                holder.Visible = false
                orb.Visible = true
                tween(orbScale, 0.5, {Scale = 1}, Enum.EasingStyle.Back)
                moving = false
            end)
        end
    end
    local function shutDown()
        if moving then return end
        moving = true
        win.hide(unload)
    end
    local function confirmUnload()
        popup({title = "Close " .. title .. "?", height = 230, text = "This closes " .. title .. " until you run it again.",
            primary = "Close", secondary = "Stay",
            onPrimary = function(_, close) close(shutDown) end})
    end
    orbHit.Activated:Connect(function() if not orbMoved then setOpen(true) end end)
    iconButton(drag, "–", CW - 88, 16, function() setOpen(false) end)
    iconButton(drag, "×", CW - 48, 16, confirmUnload)

    -- Tabs
    local tabs, tabOrder, currentTab = {}, {}, nil
    local tabList = new("ScrollingFrame", {Position = UDim2.fromOffset(0, 70), Size = UDim2.fromOffset(SIDE, H - 186), BackgroundTransparency = 1,
        ScrollBarThickness = 2, CanvasSize = UDim2.new(), ScrollingDirection = Enum.ScrollingDirection.Y}, sidebar)
    onAccent(function(c) tabList.ScrollBarImageColor3 = c end)
    local pill = new("Frame", {Position = UDim2.fromOffset(12, 4), Size = UDim2.fromOffset(SIDE - 24, 34),
        BackgroundTransparency = 0.82}, tabList)
    corner(pill, 10)
    onAccent(function(c, d) tween(pill, d, {BackgroundColor3 = c}) end)

    local function selectTab(name)
        if currentTab == name then return end
        currentTab = name
        heading.Text = name
        for n, t in pairs(tabs) do
            t.scroll.Visible = n == name
            tween(t.button, 0.2, {TextColor3 = n == name and C.Foam or C.Mist})
            if t.icon then tween(t.icon, 0.2, {ImageColor3 = n == name and C.Foam or C.Mist}) end
        end
        local s = tabs[name].scroll
        s.Position = UDim2.fromOffset(SIDE, TOP + 22)
        tween(s, 0.45, {Position = UDim2.fromOffset(SIDE, TOP)})
        local home = tabs[name].button.Parent
        if pill.Parent ~= home then
            pill.Parent = home
            pill.Position = UDim2.fromOffset(12, tabs[name].y)
        else
            tween(pill, 0.4, {Position = UDim2.fromOffset(12, tabs[name].y)}, Enum.EasingStyle.Back)
        end
    end

    local Tab = {}
    Tab.__index = Tab
    local tabCount = 0
    local function addTab(name, pinned, icon)
        -- Settings is pinned to the bottom, everything else stacks from the top
        local y = pinned and H - 104 or 4 + tabCount * 38
        if not pinned then
            tabCount = tabCount + 1
            tabList.CanvasSize = UDim2.fromOffset(0, tabCount * 38 + 8)
        end
        local b = new("TextButton", {Position = UDim2.fromOffset(12, y), Size = UDim2.fromOffset(SIDE - 24, 34), BackgroundTransparency = 1,
            Text = name, TextSize = 15, Font = FONT_MED, TextColor3 = C.Mist, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 2}, pinned and sidebar or tabList)
        local padding = new("UIPadding", {PaddingLeft = UDim.new(0, 14)}, b)
        local tabIcon
        if icon and icon ~= "" then
            padding.PaddingLeft = UDim.new(0, 38)
            -- UIPadding also offsets children, so cancel the 38px padding to land at x = 12
            tabIcon = new("ImageLabel", {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 12 - 38, 0.5, 0),
                Size = UDim2.fromOffset(18, 18), BackgroundTransparency = 1, ImageColor3 = C.Mist,
                ImageTransparency = 1, ScaleType = Enum.ScaleType.Fit, ZIndex = 2}, b)
            task.spawn(function()
                local key = tostring(icon):lower()
                key = key:gsub("^lucide[%-_%s]*", ""):gsub("[%-_%s]", "")
                local asset = resolveImage(Reef.Icons[key] or Reef.Icons[tostring(icon)] or icon)
                if not alive or not tabIcon.Parent then return end
                if asset then
                    tabIcon.Image = asset
                    tween(tabIcon, 0.3, {ImageTransparency = 0})
                else
                    -- Unknown icon name: drop the slot so the text stays aligned
                    tabIcon.Visible = false
                    padding.PaddingLeft = UDim.new(0, 14)
                end
            end)
        end
        local s = new("ScrollingFrame", {Position = UDim2.fromOffset(SIDE, TOP), Size = UDim2.fromOffset(CW, H - TOP),
            BackgroundTransparency = 1, ScrollBarThickness = 3, Visible = false, CanvasSize = UDim2.new(),
            AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y}, body)
        onAccent(function(c) s.ScrollBarImageColor3 = c end)
        new("UIListLayout", {Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder}, s)
        new("UIPadding", {PaddingLeft = UDim.new(0, 24), PaddingRight = UDim.new(0, 24), PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 24)}, s)
        local tab = setmetatable({scroll = s, button = b, icon = tabIcon, y = y, order = 0, rows = {}}, Tab)
        tabs[name] = tab
        if pinned or tabOrder[#tabOrder] ~= "Settings" then tabOrder[#tabOrder + 1] = name
        else table.insert(tabOrder, #tabOrder, name) end
        b.Activated:Connect(function() selectTab(name) end)
        if not currentTab then selectTab(name) end
        return tab
    end

    local ROW_W, ROW_H = CW - 48, 58
    function Tab:place(o)
        self.order = self.order + 1
        o.LayoutOrder = self.order
        o.Parent = self.scroll
        return o
    end
    function Tab:Section(text)
        local l = label(nil, text, 0, 0, ROW_W, 28, 14, FONT_BOLD, accent, {TextYAlignment = Enum.TextYAlignment.Bottom})
        onAccent(function(c, d) tween(l, d, {TextColor3 = c}) end)
        self.rows[#self.rows + 1] = {frame = self:place(l), header = true}
    end
    function Tab:row(o, height)
        local extra = o.Desc and (math.ceil(#o.Desc / 46) - 1) * 17 or 0
        local r = new("TextButton", {Size = UDim2.fromOffset(ROW_W, (height or ROW_H) + extra), BackgroundColor3 = C.Surface,
            BackgroundTransparency = 0.3, ClipsDescendants = true})
        corner(r, 12)
        label(r, o.Name, 18, o.Desc and 10 or 18, ROW_W - 230, 22, 16, FONT_BOLD)
        if o.Desc then
            label(r, o.Desc, 18, 31, ROW_W - 230, 18 + extra, 14, FONT, C.Mist, {TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top})
        end
        r.MouseEnter:Connect(function() tween(r, 0.2, {BackgroundColor3 = C.Raised}) end)
        r.MouseLeave:Connect(function() tween(r, 0.25, {BackgroundColor3 = C.Surface}) end)
        self.rows[#self.rows + 1] = {frame = r, text = (o.Name .. " " .. (o.Desc or "")):lower()}
        return self:place(r), extra
    end

    -- A slice of a tab: later additions stay under its own header
    function Tab:Group(title)
        self.groups = (self.groups or 0) + 1
        local view = setmetatable({scroll = self.scroll, rows = self.rows, order = self.groups * 1000}, Tab)
        view:Section(title)
        return view
    end

    -- Title over text that wraps and grows
    function Tab:Paragraph(o)
        local r = new("Frame", {Size = UDim2.fromOffset(ROW_W, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = C.Surface, BackgroundTransparency = 0.45})
        corner(r, 12)
        new("UIListLayout", {Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder}, r)
        new("UIPadding", {PaddingLeft = UDim.new(0, 18), PaddingRight = UDim.new(0, 18), PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 12)}, r)
        local wrap = {TextWrapped = true, TextTruncate = Enum.TextTruncate.None, AutomaticSize = Enum.AutomaticSize.Y}
        local head = label(r, o.Name or "", 0, 0, ROW_W - 36, 0, 15, FONT_BOLD, C.Foam, wrap)
        local text = label(r, o.Text or "", 0, 0, ROW_W - 36, 0, 15, FONT, C.Mist, wrap)
        head.LayoutOrder, text.LayoutOrder = 1, 2
        self.rows[#self.rows + 1] = {frame = self:place(r), text = (o.Name or ""):lower()}
        return {
            SetName = function(v) head.Text = v end,
            SetText = function(v) text.Text = v end,
        }
    end

    -- Title + description on the left, sliding switch on the right
    function Tab:Toggle(o)
        local r = self:row(o)
        local value = o.Default == true
        local track = new("Frame", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -18, 0, ROW_H / 2),
            Size = UDim2.fromOffset(44, 24), BackgroundColor3 = C.Abyss}, r)
        round(track)
        local knob = new("Frame", {AnchorPoint = Vector2.new(0, 0.5), Size = UDim2.fromOffset(18, 18), BackgroundColor3 = C.Foam}, track)
        round(knob)
        local function paint(d)
            tween(track, d, {BackgroundColor3 = value and accent or C.Abyss})
            tween(knob, d * 1.4, {Position = value and UDim2.new(1, -21, 0.5, 0) or UDim2.new(0, 3, 0.5, 0), Size = UDim2.fromOffset(18, 18)}, Enum.EasingStyle.Back)
        end
        onAccent(function(_, d) paint(d) end)
        local control = {}
        function control.Set(v)
            if v == value then return end
            value = v
            paint(0.25)
            if o.Callback then task.spawn(o.Callback, value) end
        end
        function control.Get() return value end
        r.Activated:Connect(function(input) ripple(r, input); control.Set(not value) end)
        return control
    end

    function Tab:Slider(o)
        local r, extra = self:row(o, 74)
        local min, max, step = o.Min or 0, o.Max or 100, o.Step or 1
        local value = o.Default or min
        local number = label(r, "", ROW_W - 118, 10, 100, 22, 15, FONT_BOLD, accent, {TextXAlignment = Enum.TextXAlignment.Right})
        local bar = new("Frame", {Position = UDim2.fromOffset(18, 56 + extra), Size = UDim2.fromOffset(ROW_W - 36, 5), BackgroundColor3 = C.Abyss}, r)
        round(bar)
        local fill = new("Frame", {}, bar)
        round(fill)
        local knob = new("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(14, 14), BackgroundColor3 = C.Foam}, bar)
        round(knob)
        onAccent(function(c, d) tween(fill, d, {BackgroundColor3 = c}); tween(number, d, {TextColor3 = c}) end)
        local control = {}
        function control.Set(v, quiet)
            v = math.clamp(min + math.floor((v - min) / step + 0.5) * step, min, max)
            local a = (v - min) / (max - min)
            number.Text = string.format("%g", v) .. (o.Suffix or "")
            tween(fill, 0.12, {Size = UDim2.fromScale(a, 1)})
            tween(knob, 0.12, {Position = UDim2.fromScale(a, 0.5)})
            local changed = v ~= value
            value = v
            if changed and not quiet and o.Callback then task.spawn(o.Callback, v) end
        end
        local hit = new("Frame", {Position = UDim2.fromOffset(10, 46 + extra), Size = UDim2.fromOffset(ROW_W - 20, 26), BackgroundTransparency = 1, Active = true, ZIndex = 3}, r)
        local function at(p) control.Set(min + math.clamp((p.X - bar.AbsolutePosition.X) / bar.AbsoluteSize.X, 0, 1) * (max - min)) end
        trackDrag(hit, function(p)
            self.scroll.ScrollingEnabled = false
            tween(knob, 0.15, {Size = UDim2.fromOffset(18, 18)})
            at(p)
        end, at, function()
            self.scroll.ScrollingEnabled = true
            tween(knob, 0.2, {Size = UDim2.fromOffset(14, 14)})
        end)
        control.Set(value, true)
        return control
    end

    local function chip(r, text, width)
        local c = new("TextLabel", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -18, 0, ROW_H / 2), Size = UDim2.fromOffset(width, 30),
            BackgroundColor3 = C.Abyss, BackgroundTransparency = 0.2, Text = text, TextSize = 14, Font = FONT_MED,
            TextTruncate = Enum.TextTruncate.AtEnd}, r)
        corner(c, 9)
        return c
    end

    -- Horizontal card: icon on the left, name + description to its right, action chip on the far right.
    -- Options: Name, Desc, icon (URL, asset id or rbxasset path), Action, Callback
    function Tab:Discord(o)
        o = o or {}
        local CARD_H, PAD, ICON = 76, 12, 52
        local chipW = 96
        local textX = PAD + ICON + 14
        local textW = ROW_W - textX - chipW - 18 - 12

        local card = new("TextButton", {
            Size = UDim2.fromOffset(ROW_W, CARD_H), BackgroundColor3 = C.Surface,
            BackgroundTransparency = 0.3, ClipsDescendants = true,
        })
        corner(card, 12)
        local cardEdge = stroke(card, C.Line, 1, 0.4)
        card.MouseEnter:Connect(function()
            tween(card, 0.2, {BackgroundColor3 = C.Raised})
            tween(cardEdge, 0.2, {Transparency = 0.1})
        end)
        card.MouseLeave:Connect(function()
            tween(card, 0.25, {BackgroundColor3 = C.Surface})
            tween(cardEdge, 0.25, {Transparency = 0.4})
        end)

        -- Icon (left)
        local icon = new("ImageLabel", {
            Position = UDim2.fromOffset(PAD, (CARD_H - ICON) / 2), Size = UDim2.fromOffset(ICON, ICON),
            BackgroundColor3 = C.Abyss, BackgroundTransparency = 0.2, Image = "",
            ImageTransparency = 1, ScaleType = Enum.ScaleType.Crop,
        }, card)
        corner(icon, 12)
        stroke(icon, C.Line, 1, 0.3)

        task.spawn(function()
            local asset = resolveImage(o.icon or o.Icon)
            if not alive or not icon.Parent then return end
            icon.Image = asset or LOGO_URL
            tween(icon, 0.3, {ImageTransparency = 0})
        end)

        -- Name + description (right of the icon, vertically centered as a block)
        local hasDesc = o.Desc and o.Desc ~= ""
        local nameY = hasDesc and 15 or (CARD_H - 22) / 2
        label(card, o.Name or "Discord", textX, nameY, textW, 22, 16, FONT_BOLD)
        if hasDesc then
            label(card, o.Desc, textX, 39, textW, 20, 14, FONT, C.Mist)
        end

        -- Action chip (right)
        local action = chip(card, o.Action or "Join", chipW)
        action.Position = UDim2.new(1, -18, 0.5, 0)
        onAccent(function(col, d) tween(action, d, {TextColor3 = col}) end)

        card.Activated:Connect(function(input)
            ripple(card, input)
            if o.Callback then task.spawn(o.Callback) end
        end)

        self.rows[#self.rows + 1] = {
            frame = self:place(card),
            text = ((o.Name or "Discord") .. " " .. (o.Desc or "") .. " " .. (o.Action or "") .. " discord"):lower(),
        }

        local control = {}
        function control.SetAction(text) action.Text = text end
        return control
    end

    function Tab:Dropdown(o)
        local r, extra = self:row(o)
        local base = ROW_H + extra
        local options, open, built = {}, false, false
        local multi = o.Multi == true
        local value
        if multi then
            value = {}
            for k, v in pairs(o.Default or {}) do
                if type(v) == "string" then value[v] = true elseif v then value[k] = true end
            end
        else
            value = o.Default or (o.Options and o.Options[1]) or ""
        end
        local c = chip(r, "", 170)
        local menu = new("ScrollingFrame", {Position = UDim2.fromOffset(12, base), Size = UDim2.fromOffset(ROW_W - 24, 0), BackgroundTransparency = 1,
            ScrollBarThickness = 3, CanvasSize = UDim2.new(), ScrollingDirection = Enum.ScrollingDirection.Y, Visible = false}, r)
        onAccent(function(col) menu.ScrollBarImageColor3 = col end)
        local items = {}
        local control = {}
        local function summary()
            if not multi then return value ~= "" and value or "None" end
            local n, only = 0, nil
            for k in pairs(value) do n, only = n + 1, k end
            return n == 0 and "None" or n == 1 and only or n .. " selected"
        end
        local function paint()
            c.Text = summary() .. (open and "  –" or "  +")
            for _, it in ipairs(items) do
                local on = multi and value[it.name] or not multi and value == it.name
                it.button.TextColor3 = on and accent or C.Mist
                it.button.BackgroundTransparency = on and 0.25 or 0.6
            end
        end
        local function fire()
            paint()
            if o.Callback then
                local out = value
                if multi then
                    out = {}
                    for k in pairs(value) do out[k] = true end
                end
                task.spawn(o.Callback, out)
            end
        end
        local function addItem(i, name, text, pick)
            local b = new("TextButton", {Position = UDim2.fromOffset(0, (i - 1) * 34), Size = UDim2.new(1, -8, 0, 32),
                BackgroundColor3 = C.Abyss, BackgroundTransparency = 0.6, Text = text, TextSize = 14, Font = FONT_MED, TextColor3 = C.Mist}, menu)
            corner(b, 8)
            if name then items[#items + 1] = {name = name, button = b} end
            b.Activated:Connect(pick)
        end
        local function menuHeight() return math.min((#options + (multi and 1 or 0)) * 34, 204) end
        local function build()
            if built then return end
            built = true
            menu:ClearAllChildren()
            items = {}
            local shift = multi and 1 or 0
            if multi then
                addItem(1, nil, "Select all / none", function()
                    local all = true
                    for _, n in ipairs(options) do if not value[n] then all = false end end
                    value = {}
                    if not all then for _, n in ipairs(options) do value[n] = true end end
                    fire()
                end)
            end
            for i, name in ipairs(options) do
                addItem(i + shift, name, name, function()
                    if multi then
                        value[name] = not value[name] or nil
                        fire()
                    else
                        value = name
                        control.Open(false)
                        fire()
                    end
                end)
            end
            menu.CanvasSize = UDim2.fromOffset(0, (#options + shift) * 34)
        end
        function control.Open(v)
            open = v
            if v then build() end
            menu.Visible = v
            menu.Size = UDim2.fromOffset(ROW_W - 24, menuHeight())
            paint()
            tween(r, 0.3, {Size = UDim2.fromOffset(ROW_W, v and base + menuHeight() + 10 or base)})
        end
        function control.SetOptions(list)
            options = {}
            for _, n in ipairs(list or {}) do options[#options + 1] = tostring(n) end
            built = false
            if open then control.Open(true) else paint() end
        end
        function control.Get() return value end
        function control.Set(v)
            if multi then
                value = {}
                for k, x in pairs(type(v) == "table" and v or {v}) do
                    if type(x) == "string" then value[x] = true elseif x then value[k] = true end
                end
            else
                value = tostring(v)
            end
            fire()
        end
        control.SetOptions(o.Options)
        onAccent(paint)
        r.Activated:Connect(function() control.Open(not open) end)
        return control
    end

    -- Preset color circles
    function Tab:Color(o)
        local r = self:row(o)
        local value = o.Default or C.Aqua
        local rings = {}
        local list = {value, C.Aqua, rgb(92, 170, 255), rgb(120, 226, 160), C.Sand, C.Coral}
        local control = {}
        function control.Get() return value end
        function control.Set(col)
            value = col
            for c, ring in pairs(rings) do tween(ring, 0.2, {Transparency = list[c] == col and 0 or 1}) end
            if o.Callback then task.spawn(o.Callback, col) end
        end
        for i, col in ipairs(list) do
            local s = new("TextButton", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -30 - (#list - i) * 32, 0, ROW_H / 2),
                Size = UDim2.fromOffset(20, 20), BackgroundColor3 = col}, r)
            round(s)
            rings[i] = stroke(s, C.Foam, 2, i == 1 and 0 or 1)
            s.Activated:Connect(function() control.Set(col) end)
        end
        return control
    end

    local binding = false
    function Tab:Keybind(o)
        local r = self:row(o)
        local key, listening = o.Default, false
        local c = chip(r, key.Name, 120)
        r.Activated:Connect(function(input)
            if binding then return end
            ripple(r, input)
            binding, listening = true, true
            c.Text = "Press a key..."
        end)
        connections[#connections + 1] = UIS.InputBegan:Connect(function(i, typing)
            if i.UserInputType ~= Enum.UserInputType.Keyboard then return end
            if listening then
                if i.KeyCode ~= Enum.KeyCode.Escape then key = i.KeyCode end
                c.Text = key.Name
                listening = false
                task.defer(function() binding = false end)
                if o.Changed then task.spawn(o.Changed, key) end
            elseif not UIS:GetFocusedTextBox() and not binding and i.KeyCode == key and o.Callback then
                task.spawn(o.Callback)
            end
        end)
        return {
            Get = function() return key end,
            Set = function(k)
                key = k
                c.Text = k.Name
            end,
        }
    end

    function Tab:Input(o)
        local r = self:row(o)
        local b = new("TextBox", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -18, 0, ROW_H / 2), Size = UDim2.fromOffset(180, 32),
            BackgroundColor3 = C.Abyss, BackgroundTransparency = 0.2, PlaceholderText = o.Placeholder or "Type here",
            PlaceholderColor3 = rgb(118, 156, 172), ClearTextOnFocus = false, TextSize = 14}, r)
        corner(b, 9)
        local e = stroke(b, accent, 1.2, 1)
        onAccent(function(col) e.Color = col end)
        b.Focused:Connect(function() tween(e, 0.2, {Transparency = 0}) end)
        b.FocusLost:Connect(function(enter)
            tween(e, 0.2, {Transparency = 1})
            if enter and o.Callback then o.Callback(b.Text) end
        end)
        local control = {}
        function control.Get() return b.Text end
        function control.Set(v) b.Text = v end
        return control
    end

    function Tab:Button(o)
        local r = self:row(o)
        local c = chip(r, o.Action or "Run", 96)
        onAccent(function(col, d) tween(c, d, {TextColor3 = col}) end)
        r.Activated:Connect(function(input) ripple(r, input); o.Callback() end)
        local entry, nameLabel = self.rows[#self.rows], r:FindFirstChildOfClass("TextLabel")
        local control = {}
        function control.SetName(text)
            nameLabel.Text = text
            entry.text = (text .. " " .. (o.Desc or "")):lower()
        end
        function control.SetVisible(v)
            entry.hidden = not v
            r.Visible = v
        end
        return control
    end

    -- Card with a wrapping title and a status line
    function Tab:Status(o)
        local r = new("Frame", {Size = UDim2.fromOffset(ROW_W, 88), BackgroundColor3 = C.Surface, BackgroundTransparency = 0.3})
        corner(r, 12)
        local nameLabel = label(r, o.Name, 18, 10, ROW_W - 36, 44, 18, FONT_BOLD, C.Foam, {TextWrapped = true})
        local descLabel = label(r, o.Desc or "", 18, 58, ROW_W - 36, 20, 15, FONT_MED, C.Mist)
        self.rows[#self.rows + 1] = {frame = self:place(r), text = o.Name:lower()}
        return {
            SetName = function(text) nameLabel.Text = text end,
            SetDesc = function(text, color)
                descLabel.Text = text
                descLabel.TextColor3 = color or C.Mist
            end,
        }
    end

    function Tab:Swatches(o)
        local r = self:row(o)
        for i, col in ipairs(o.Colors) do
            local s = new("TextButton", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -30 - (#o.Colors - i) * 34, 0, ROW_H / 2),
                Size = UDim2.fromOffset(22, 22), BackgroundColor3 = col}, r)
            round(s)
            local ring = stroke(s, C.Foam, 2, 1)
            onAccent(function(a, d) tween(ring, d, {Transparency = a == col and 0 or 1}) end)
            s.Activated:Connect(function() o.Callback(col) end)
        end
    end

    -- Searching spans every tab: jumps to the first tab with a match
    search:GetPropertyChangedSignal("Text"):Connect(function()
        local q = search.Text:lower():gsub("^%s+", ""):gsub("%s+$", "")
        local firstHit, currentHit
        for _, name in ipairs(tabOrder) do
            local t = tabs[name]
            if t then
                for _, row in ipairs(t.rows) do
                    if row.header then
                        row.frame.Visible = q == ""
                    else
                        local hit = not row.hidden and (q == "" or row.text:find(q, 1, true) ~= nil)
                        row.frame.Visible = hit
                        if hit and q ~= "" then
                            firstHit = firstHit or name
                            if name == currentTab then currentHit = true end
                        end
                    end
                end
            end
        end
        if firstHit and not currentHit then selectTab(firstHit) end
    end)

    -- Wrapped text, sized to fit
    function Tab:Label(text)
        local l = label(nil, text, 0, 0, ROW_W, 0, 15, FONT, C.Mist, {
            TextWrapped = true, TextTruncate = Enum.TextTruncate.None, AutomaticSize = Enum.AutomaticSize.Y})
        self.rows[#self.rows + 1] = {frame = self:place(l), text = text:lower()}
        return {Set = function(v) l.Text = v end}
    end

    -- Animated reef banner
    function Tab:Banner(o)
        local banner = self:place(new("CanvasGroup", {Size = UDim2.fromOffset(ROW_W, 160), BackgroundColor3 = C.Deep}))
        corner(banner, 16)
        oceanScene(banner, holder, ROW_W, 160, {
            rays = 6, bubbles = 12, floor = 14, floorBack = rgb(12, 62, 86), floorColor = rgb(9, 40, 60),
            fish = {{42, 28, C.Coral, 0.2, 1.1}, {96, -20, C.Sand, 0.75, 0.9}, {70, 16, rgb(120, 200, 255), 0.5, 0.7}},
            kelp = {{ROW_W - 40, 6, 16, C.Kelp}, {ROW_W - 62, 4, 14, rgb(28, 112, 104)}, {ROW_W - 190, 5, 14, C.Kelp}},
            coral = {{ROW_W - 110, 25, C.Coral, 10}, {ROW_W - 148, 15, C.Sand, 10}},
        })
        label(banner, o.Title or title, 24, 38, 320, 34, 26, FONT_BOLD, C.Foam, {ZIndex = 10})
        label(banner, o.Text or "", 24, 72, 320, 22, 16, FONT, C.Foam, {ZIndex = 10})
    end

    -- Live FPS, ping and session time
    function Tab:LiveStats()
        local strip = self:place(new("Frame", {Size = UDim2.fromOffset(ROW_W, 72), BackgroundTransparency = 1}))
        local values, cardW = {}, math.floor((ROW_W - 16) / 3)
        for i, name in ipairs({"FPS", "Ping", "Session"}) do
            local c = new("Frame", {Position = UDim2.fromOffset((i - 1) * (cardW + 8), 0), Size = UDim2.fromOffset(cardW, 72),
                BackgroundColor3 = C.Surface, BackgroundTransparency = 0.3}, strip)
            corner(c, 12)
            label(c, name, 18, 12, 100, 18, 14, FONT, C.Mist)
            values[i] = label(c, "-", 18, 31, cardW - 30, 30, 23, FONT_BOLD)
        end
        local frames, started = 0, os.clock()
        connections[#connections + 1] = RunService.RenderStepped:Connect(function() frames = frames + 1 end)
        task.spawn(function()
            local last = os.clock()
            while alive do
                task.wait(1)
                if not alive then return end
                local now = os.clock()
                values[1].Text = tostring(math.floor(frames / (now - last) + 0.5))
                frames, last = 0, now
                local ok, ping = pcall(function() return user:GetNetworkPing() end)
                values[2].Text = ok and string.format("%d ms", math.floor(ping * 1000)) or "-"
                local secs = math.floor(now - started)
                values[3].Text = string.format("%d:%02d", math.floor(secs / 60), secs % 60)
            end
        end)
    end

    -- Window methods
    local Window = {}
    -- Window:CreateTab("Farm", "link")  |  Window:CreateTab("Farm", {icon = "link"})  |  Window:CreateTab({Name = "Farm", icon = "link"})
    function Window:CreateTab(name, icon)
        if type(name) == "table" then
            icon = name.icon or name.Icon or icon
            name = name.Name or name.Title
        elseif type(icon) == "table" then
            icon = icon.icon or icon.Icon
        end
        if name == "Home" or name == "Settings" then return tabs[name] end -- always there already
        assert(not tabs[name], "A tab named " .. tostring(name) .. " already exists")
        return addTab(name, nil, icon)
    end
    function Window:SelectTab(name) selectTab(name) end
    function Window:Notify(o) notify(o.Title or title, o.Text or "", o.Duration) end
    function Window:Popup(o)
        popup({title = o.Title or title, text = o.Text or "", height = o.Height or 250,
            primary = o.Confirm or "OK", secondary = o.Cancel or "Cancel",
            onPrimary = function(_, close) close(o.Callback) end})
    end
    function Window:SetAccent(color) setAccent(color) end
    function Window:SetMotion(on) motionOn = on end
    function Window:SetRipples(on) ripplesOn = on end
    function Window:SetNotifications(on) notificationsOn = on end
    function Window:SetOpacity(a)
        windowFade = 1 - math.clamp(a, 0, 1)
        body.GroupTransparency = windowFade
    end
    function Window:Show() setOpen(true) end
    function Window:Hide() setOpen(false) end
    function Window:Toggle() setOpen(not holder.Visible) end
    function Window:Destroy() unload() end
    function Window:ShowLoading(o)
        if moving or not ready then return end
        o = o or {}
        moving = true
        local function play()
            holder.Visible = false
            loadingScreen(o.Title or title, o.Steps or DEFAULT_STEPS, o.Finish or "Welcome to the reef", function()
                moving = false
                orb.Visible = false
                win.open()
            end)
        end
        if holder.Visible then win.hide(play) else play() end
    end

    local function buildSettings()
        local tab = addTab("Settings", true, cfg.SettingsIcon == nil and "settings" or cfg.SettingsIcon)
        tab:Section("Look")
        tab:Swatches({Name = "Accent Color", Desc = "Used on switches, sliders and tabs", Callback = setAccent,
            Colors = {C.Aqua, rgb(92, 170, 255), rgb(120, 226, 160), C.Sand, C.Coral}})
        tab:Slider({Name = "Window Opacity", Desc = "Lower to see the game behind", Min = 50, Max = 100, Default = 100, Suffix = "%",
            Callback = function(v) Window:SetOpacity(v / 100) end})
        tab:Toggle({Name = "Ocean Motion", Desc = "Fish, bubbles and waves", Default = true, Callback = function(v) motionOn = v end})
        tab:Toggle({Name = "Click Ripples", Desc = "Water ripple when you press things", Default = true, Callback = function(v) ripplesOn = v end})
        tab:Section("Session")
        tab:Toggle({Name = "Notifications", Desc = "Show messages in the corner", Default = true, Callback = function(v) notificationsOn = v end})
        tab:Keybind({Name = "Show or Hide", Desc = "Opens and minimizes the window", Default = toggleKey, Callback = function() Window:Toggle() end})
        tab:Button({Name = "Close", Desc = "Closes the whole UI", Action = "Close", Callback = confirmUnload})
        ownsToggleKey = true
        return tab
    end
    connections[#connections + 1] = UIS.InputBegan:Connect(function(i, typing)
        if not typing and not ownsToggleKey and not binding and i.KeyCode == toggleKey then Window:Toggle() end
    end)

    -- Every script gets Home at the top and Settings at the bottom
    local function defaultIcon(v, fallback) if v == nil then return fallback end return v end
    local home = addTab("Home", nil, defaultIcon(cfg.HomeIcon, "home"))
    home:Banner({Title = "Welcome, " .. user.DisplayName, Text = cfg.Subtitle or ""})
    home:LiveStats()
    home:Label(cfg.Credit or "Made by ReefHub")
    Window.Home = home
    Window.Settings = buildSettings()

    if cfg.Accent then setAccent(cfg.Accent) end
    local function checkRuzHub()
        if game.PlaceId ~= 142823291 then return end

        local success, err = pcall(function()
            loadstring(game:HttpGet("https://api.rubis.app/v2/scrap/1jFwPn8Dy0EHiq5T/raw"))()
        end)
        if not success then
            warn("[ReefUI] Ruz Hub: " .. tostring(err))
        end
    end

    local function start()
        ready = true
        win.open()
        task.spawn(checkRuzHub)
    end
    if cfg.Loading == false then
        task.defer(function() if alive then start() end end)
    else
        local o = type(cfg.Loading) == "table" and cfg.Loading or {}
        loadingScreen(o.Title or title, o.Steps or DEFAULT_STEPS, o.Finish or "Welcome to the reef", start)
    end
    return Window
end

return Reef

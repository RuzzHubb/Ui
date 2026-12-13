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
	

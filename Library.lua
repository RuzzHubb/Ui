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
local Reef = {Copy = copyText, Colors = C}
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
    local orbLogo = new("ImageLabel", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(54, 54), BackgroundTransparency = 1, Image = LOGO_URL, ScaleType = Enum.ScaleType.Fit, ZIndex = 3}, orb)
    round(orbLogo)
    ambient(orbLogo, orb, function(t)
        local size = 54 + math.sin(t * 2) * 2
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
    local function addTab(name, pinned)
        -- Settings is pinned to the bottom, everything else stacks from the top
        local y = pinned and H - 104 or 4 + tabCount * 38
        if not pinned then
            tabCount = tabCount + 1
            tabList.CanvasSize = UDim2.fromOffset(0, tabCount * 38 + 8)
        end
        local b = new("TextButton", {Position = UDim2.fromOffset(12, y), Size = UDim2.fromOffset(SIDE - 24, 34), BackgroundTransparency = 1,
            Text = name, TextSize = 15, Font = FONT_MED, TextColor3 = C.Mist, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 2}, pinned and sidebar or tabList)
        new("UIPadding", {PaddingLeft = UDim.new(0, 14)}, b)
        local s = new("ScrollingFrame", {Position = UDim2.fromOffset(SIDE, TOP), Size = UDim2.fromOffset(CW, H - TOP),
            BackgroundTransparency = 1, ScrollBarThickness = 3, Visible = false, CanvasSize = UDim2.new(),
            AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y}, body)
        onAccent(function(c) s.ScrollBarImageColor3 = c end)
        new("UIListLayout", {Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder}, s)
        new("UIPadding", {PaddingLeft = UDim.new(0, 24), PaddingRight = UDim.new(0, 24), PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 24)}, s)
        local tab = setmetatable({scroll = s, button = b, y = y, order = 0, rows = {}}, Tab)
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

  function Tab:Discord(o)
    o = o or {}

    local name = o.Name or "Discord"
    local desc = o.Desc or ""
    local iconUrl = o.icon

    local imageSource = ""

    if iconUrl then
        pcall(function()
            local getAsset = getcustomasset or getsynasset

            if type(getAsset) == "function" and type(writefile) == "function" then
                local data = game:HttpGet(iconUrl)

                if data and #data > 0 then
                    writefile("ReefUI_Discord.png", data)
                    imageSource = getAsset("ReefUI_Discord.png")
                end
            end
        end)
    end

    local card = new("TextButton", {
        Size = UDim2.new(1, 0, 0, 76),
        BackgroundColor3 = C.Surface,
        BackgroundTransparency = 0.1,
        Text = "",
        AutoButtonColor = true
    })

    corner(card, 12)
    stroke(card, C.Line, 1, 0.3)

    -- Icon à esquerda
    local icon = new("ImageLabel", {
        Position = UDim2.fromOffset(10, 10),
        Size = UDim2.fromOffset(56, 56),
        BackgroundTransparency = 1,
        Image = imageSource,
        ScaleType = Enum.ScaleType.Crop
    }, card)

    corner(icon, 10)

    -- Nome ao lado do ícone
    local title = label(card, name, 14, C.Text, Enum.Font.GothamBold)
    title.Position = UDim2.fromOffset(76, 17)

    -- Descrição abaixo do nome
    local description = label(card, desc, 11, C.SubText, Enum.Font.Gotham)
    description.Position = UDim2.fromOffset(76, 39)

    self.rows[#self.rows + 1] = {
        frame = self:place(card),
        text = name .. " " .. desc .. " Discord"
    }

    card.MouseButton1Click:Connect(function()
        if o.Callback then
            o.Callback()
        end
    end)

    return self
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
    function Window:CreateTab(name)
        if name == "Home" or name == "Settings" then return tabs[name] end -- always there already
        assert(not tabs[name], "A tab named " .. tostring(name) .. " already exists")
        return addTab(name)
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
        local tab = addTab("Settings", true)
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
    local home = addTab("Home")
    home:Banner({Title = "Welcome, " .. user.DisplayName, Text = cfg.Subtitle or ""})
    home:LiveStats()
    home:Label(cfg.Credit or "Made by ReefHub")
    Window.Home = home
    Window.Settings = buildSettings()

    if cfg.Accent then setAccent(cfg.Accent) end
    local function start()
        ready = true
        win.open()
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

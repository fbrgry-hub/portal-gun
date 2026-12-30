local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local InsertService = game:GetService("InsertService")
local SoundService = game:GetService("SoundService")
local ContextActionService = game:GetService("ContextActionService")
local Debris = game:GetService("Debris")
local lp = Players.LocalPlayer

-- Running the script again gives you ANOTHER Portal Gun (own portals, own windows); the old one keeps working.
-- _G.PortalGunCleanup() removes every copy.
_G.PortalGunCount = (_G.PortalGunCount or 0) + 1
local INST = _G.PortalGunCount

local conns = {}
local function track(c) conns[#conns + 1] = c return c end
local function C() return workspace.CurrentCamera end

local PW, PH = 4.6, 7.6
local COLORS = {
	blue   = { main = BrickColor.new("Bright blue").Color, edge = Color3.fromRGB(65, 222, 253), shoot = "rbxassetid://182981554", brick = "Bright blue" },
	yellow = { main = BrickColor.new("Neon orange").Color, edge = Color3.fromRGB(255, 225, 58), shoot = "rbxassetid://142774034", brick = "Neon orange" },
}
local SND_IDLE, SND_OPEN, SND_FIZZLE = "rbxassetid://148894502", "rbxassetid://171399373", "rbxassetid://182981587"
local SND_TELEPORT = { "rbxassetid://232806289", "rbxassetid://2769872789" }
local SND_EXECUTE = "rbxassetid://2765274358"
local SND_GRAVITY, SND_CLICK = "rbxassetid://7449423195", "rbxassetid://5991592592"
local ROT = CFrame.Angles(0, math.pi, 0)

local TP_DELAY = 0       -- seconds you must be fully inside a portal before it teleports you
local FLOOR_BOOST = 14   -- extra upward speed when you come out of a floor portal
local TP_FORWARD = 1.5   -- studs you come out further forward
local MOMENTUM_GAIN = 0.3
local MOMENTUM_MAX = 4
local MOMENTUM_WINDOW = 3
local MIN_OUT_VERT = 16
local MIN_OUT_WALL = 12
local SIM_RADIUS = 2000
local MAX_SPEED = 160
local PROJ_SPEED = 380
local ANTI_FALL = true
local FALL_SAFE = 38

local fxFolder = Instance.new("Folder")
fxFolder.Name = "PortalGunFX"
fxFolder.Parent = workspace

local portals = { blue = nil, yellow = nil }
local equipped = false
local holding = false
local tool, gun
local GUN_COUNT = 1  -- guns given per run
local tools = {}
local releaseGrab, startGrab
local lastShot, lastTP = 0, 0
local lastKey = "blue"
local boost = 1
local exitP = nil
local hud
local cycleView = function() return "High" end  -- set by the portal window code
local viewName = "High"
local tpEnabled = true  -- T key / TP button turns portal teleporting on and off
local holeParts = setmetatable({}, { __mode = "k" })  -- wall parts that are temporarily non-colliding

local function playSound(id, speed, vol)
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = vol or 0.6
	s.PlaybackSpeed = speed or 1
	s.Parent = SoundService
	s:Play()
	Debris:AddItem(s, 6)
end

local function playEnter()
	playSound(SND_TELEPORT[math.random(1, #SND_TELEPORT)], 1, 0.5)
end

warn("'Speedy thing goes in, speedy thing comes out.'")
warn("Controls: LMB: Blue Portal | RMB: Orange Portal | R: Reset Portals | F: Flashlight | E: Grab Unanchored Parts | T: Teleport On/Off")
do
	local ex = Instance.new("Sound")
	ex.Name = "GLaDOS was here"
	ex.SoundId = SND_EXECUTE
	ex.Parent = workspace
	ex:Play()
	Debris:AddItem(ex, 30)
end

local function otherOf(key) return key == "blue" and portals.yellow or portals.blue end

local function darkOf(col) return col:Lerp(Color3.new(0, 0, 0), 0.9) end

-- ===== Particle library: Dua's VFX logger emitters (Flash, Flash2, BlueFlame2) =====
-- Each emitter is built from the logged properties and re-coloured per portal (blue / yellow).
local K = NumberSequenceKeypoint.new
local PAL = {
	blue   = { flash = Color3.new(0, 0.137255, 0.968628), flame = Color3.new(0, 0.666667, 1) },
	yellow = { flash = Color3.new(1, 0.78, 0),            flame = Color3.new(1, 0.6, 0.05) },
}
local SQUASH = NumberSequence.new({ K(0, 0, 0), K(1, 0, 0) })
local FADE = NumberSequence.new({ K(0, 0, 0), K(0.528013, 0, 0), K(0.71723, 0.89375, 0), K(1, 1, 0) })
local EMIT = {
	Flash = { tint = "flash", props = {
		{ "Texture", "rbxassetid://12993580758" },
		{ "Rate", 50.2429 },
		{ "Lifetime", NumberRange.new(0.0155463, 0.0310925) },
		{ "Speed", NumberRange.new(0.0020965, 0.0020965) },
		{ "Size", NumberSequence.new({ K(0, 0, 0), K(0.1, 0.627648, 0), K(0.2, 1.22055, 0), K(0.3, 1.77464, 0), K(0.4, 2.28493, 0), K(0.5, 2.74513, 0), K(0.6, 3.1472, 0), K(0.7, 3.48056, 0), K(0.8, 3.73109, 0), K(0.9, 3.88064, 0), K(1, 3.91909, 0) }) },
		{ "Transparency", FADE },
		{ "Rotation", NumberRange.new(-360, 360) },
		{ "RotSpeed", NumberRange.new(0, 0) },
		{ "SpreadAngle", Vector2.new(-360, 360) },
		{ "Acceleration", Vector3.new(0, 0, 0) },
		{ "Drag", 0 },
		{ "EmissionDirection", Enum.NormalId.Top },
		{ "LightEmission", -15 },
		{ "LightInfluence", 0 },
		{ "LockedToPart", true },
		{ "ZOffset", 1.5 },
		{ "Orientation", Enum.ParticleOrientation.VelocityParallel },
		{ "VelocityInheritance", 0 },
		{ "TimeScale", 1 },
		{ "Squash", SQUASH },
		{ "Shape", Enum.ParticleEmitterShape.Box },
		{ "ShapeInOut", Enum.ParticleEmitterShapeInOut.Outward },
		{ "ShapeStyle", Enum.ParticleEmitterShapeStyle.Volume },
		{ "ShapePartial", 1 },
		{ "FlipbookLayout", Enum.ParticleFlipbookLayout.None },
		{ "FlipbookMode", Enum.ParticleFlipbookMode.Loop },
		{ "FlipbookFramerate", NumberRange.new(6.43241, 6.43241) },
		{ "FlipbookStartRandom", false },
		{ "Brightness", 25 },
	} },
	Flash2 = { tint = "flash", props = {
		{ "Texture", "rbxassetid://13853120945" },
		{ "Rate", 14.8988 },
		{ "Lifetime", NumberRange.new(0.0357549, 0.0357549) },
		{ "Speed", NumberRange.new(0.00454326, 0.00454326) },
		{ "Size", NumberSequence.new({ K(0, 4.52715, 0), K(0.1, 4.50448, 0), K(0.2, 4.42118, 0), K(0.3, 4.2348, 0), K(0.4, 3.82065, 0), K(0.5, 2.19964, 0), K(0.6, 0.689516, 0), K(0.7, 0.287386, 0), K(0.8, 0.104488, 0), K(0.9, 0.0223917, 0), K(1, 0, 0) }) },
		{ "Transparency", FADE },
		{ "Rotation", NumberRange.new(-360, 360) },
		{ "RotSpeed", NumberRange.new(0, 0) },
		{ "SpreadAngle", Vector2.new(-360, 360) },
		{ "Acceleration", Vector3.new(0, 0, 0) },
		{ "Drag", 0 },
		{ "EmissionDirection", Enum.NormalId.Top },
		{ "LightEmission", -5 },
		{ "LightInfluence", 0 },
		{ "LockedToPart", true },
		{ "ZOffset", 1.5 },
		{ "Orientation", Enum.ParticleOrientation.FacingCamera },
		{ "VelocityInheritance", 0 },
		{ "TimeScale", 1 },
		{ "Squash", SQUASH },
		{ "Shape", Enum.ParticleEmitterShape.Box },
		{ "ShapeInOut", Enum.ParticleEmitterShapeInOut.Outward },
		{ "ShapeStyle", Enum.ParticleEmitterShapeStyle.Volume },
		{ "ShapePartial", 1 },
		{ "FlipbookLayout", Enum.ParticleFlipbookLayout.None },
		{ "FlipbookMode", Enum.ParticleFlipbookMode.Loop },
		{ "FlipbookFramerate", NumberRange.new(4.33508, 4.33508) },
		{ "FlipbookStartRandom", false },
		{ "Brightness", 45 },
	} },
	BlueFlame2 = { tint = "flame", fast = true, props = {
		{ "Texture", "rbxassetid://15269497616" },
		{ "Rate", 100 },
		{ "Lifetime", NumberRange.new(0.3, 0.7) },
		{ "Speed", NumberRange.new(80, 350) },
		{ "Size", NumberSequence.new({ K(0, 0, 0), K(0.131902, 4.27481, 2.1), K(0.331288, 8.54962, 2.45823), K(0.720859, 11.1145, 2.28327), K(1, 11.9695, 2.08397) }) },
		{ "Transparency", NumberSequence.new({ K(0, 0, 0), K(1, 0, 0) }) },
		{ "Rotation", NumberRange.new(-360, 360) },
		{ "RotSpeed", NumberRange.new(0, 0) },
		{ "SpreadAngle", Vector2.new(360, 360) },
		{ "Acceleration", Vector3.new(0, 0, 0) },
		{ "Drag", 15 },
		{ "EmissionDirection", Enum.NormalId.Front },
		{ "LightEmission", 0 },
		{ "LightInfluence", 0 },
		{ "LockedToPart", true },
		{ "ZOffset", 0 },
		{ "Orientation", Enum.ParticleOrientation.FacingCamera },
		{ "VelocityInheritance", 0 },
		{ "TimeScale", 0.8 },
		{ "Squash", SQUASH },
		{ "Shape", Enum.ParticleEmitterShape.Box },
		{ "ShapeInOut", Enum.ParticleEmitterShapeInOut.Outward },
		{ "ShapeStyle", Enum.ParticleEmitterShapeStyle.Volume },
		{ "ShapePartial", 1 },
		{ "FlipbookLayout", Enum.ParticleFlipbookLayout.Grid4x4 },
		{ "FlipbookMode", Enum.ParticleFlipbookMode.OneShot },
		{ "FlipbookFramerate", NumberRange.new(1, 1) },
		{ "FlipbookStartRandom", true },
		{ "Brightness", 10 },
	} },
}

local function scaleSeq(seq, k)
	local pts = {}
	for i, kp in ipairs(seq.Keypoints) do
		pts[i] = K(kp.Time, kp.Value * k, kp.Envelope * k)
	end
	return NumberSequence.new(pts)
end

-- key = "blue" | "yellow"; scale shrinks the sprites (and the burst speed for the flame)
local function makeEmitter(kind, key, parent, scale)
	local d = EMIT[kind]
	local e = Instance.new("ParticleEmitter")
	e.Name = kind .. "_" .. key
	for _, kv in ipairs(d.props) do
		pcall(function() e[kv[1]] = kv[2] end)
	end
	pcall(function() e.Color = ColorSequence.new((PAL[key] or PAL.blue)[d.tint]) end)
	if scale and scale ~= 1 then
		pcall(function() e.Size = scaleSeq(e.Size, scale) end)
		if d.fast then
			pcall(function() e.Speed = NumberRange.new(e.Speed.Min * scale, e.Speed.Max * scale) end)
		end
	end
	e.Enabled = false
	e.Parent = parent
	return e
end

local function pulse(e, secs)
	e.Enabled = true
	task.delay(secs, function()
		if e.Parent then e.Enabled = false end
	end)
end

-- big flash when a portal opens
local function portalBurst(P)
	if not (P and P.part and P.part.Parent) then return end
	local att = Instance.new("Attachment")
	att.Name = "PortalFX"
	att.CFrame = CFrame.new(0, 0, -0.8)
	att.Parent = P.part
	pulse(makeEmitter("Flash", P.key, att, 1), 0.7)
	pulse(makeEmitter("Flash2", P.key, att, 1), 0.5)
	makeEmitter("BlueFlame2", P.key, att, 0.4):Emit(12)
	Debris:AddItem(att, 3)
end

-- quick flash when something goes through a portal
local function portalPulse(P)
	if not (P and P.part and P.part.Parent) then return end
	local att = Instance.new("Attachment")
	att.Name = "PortalPulse"
	att.CFrame = CFrame.new(0, 0, -0.8)
	att.Parent = P.part
	pulse(makeEmitter("Flash2", P.key, att, 0.9), 0.18)
	pulse(makeEmitter("Flash", P.key, att, 0.8), 0.25)
	Debris:AddItem(att, 1.5)
end

-- flash at the front of the gun (shooting / grabbing)
local function muzzleBurst(key)
	if not (gun and gun.muzzle and gun.muzzle.Parent) then return end
	local list = {
		makeEmitter("Flash2", key, gun.muzzle, 0.45),
		makeEmitter("Flash", key, gun.muzzle, 0.4),
		makeEmitter("BlueFlame2", key, gun.muzzle, 0.1),
	}
	pulse(list[1], 0.12)
	pulse(list[2], 0.15)
	list[3]:Emit(6)
	for _, e in ipairs(list) do Debris:AddItem(e, 1.5) end
end

local charCache = setmetatable({}, { __mode = "k" })
local function isCharacterPart(inst)
	local cached = charCache[inst]
	if cached ~= nil then return cached end
	local result = false
	local m = inst:FindFirstAncestorOfClass("Model")
	while m do
		if m:FindFirstChildOfClass("Humanoid") then result = true break end
		m = m:FindFirstAncestorOfClass("Model")
	end
	charCache[inst] = result
	return result
end

local function relink()
	local both = portals.blue and portals.yellow
	for key, P in pairs(portals) do
		P.inner.BrickColor = BrickColor.new(both and "Really black" or COLORS[key].brick)
	end
	if hud then hud() end
end

local function resetGunColors()
	if gun and gun.cyl1 and gun.cyl1.Parent then
		gun.cyl1.Material = Enum.Material.SmoothPlastic
		gun.cyl1.Color = Color3.fromRGB(50, 50, 50)
		gun.cyl2.BrickColor = BrickColor.new("Really black")
	end
end

local function removePortal(key)
	local P = portals[key]
	if not P then return end
	portals[key] = nil
	if exitP == P then exitP = nil end
	P.part:Destroy()
end

local function clearPortals()
	removePortal("blue")
	removePortal("yellow")
	resetGunColors()
	relink()
end

local function ripple(P)
	if not (P and P.part and P.part.Parent) then return end
	portalPulse(P)
	local up = TweenService:Create(P.part, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = P.size * 1.15 })
	up:Play()
	up.Completed:Connect(function()
		if P.part.Parent then
			TweenService:Create(P.part, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = P.size }):Play()
		end
	end)
end

local function newPortal(key, hit, lookHint)
	local n = hit.Normal
	local pos = hit.Position + n * 0.05
	local up = Vector3.yAxis
	if math.abs(n.Y) > 0.9 then
		local look = lookHint or C().CFrame.LookVector
		local flat = Vector3.new(look.X, 0, look.Z)
		up = flat.Magnitude > 0.05 and flat.Unit or Vector3.xAxis
	end
	local cf = CFrame.lookAt(pos, pos + n, up)
	local col = COLORS[key]
	local info2 = TweenInfo.new(0.333, Enum.EasingStyle.Circular, Enum.EasingDirection.Out)

	removePortal(key)

	local part = Instance.new("Part")
	part.Name = (key == "blue") and "Blue1" or "Orange2"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Size = Vector3.new(.7, .7, .7)
	part.CFrame = cf
	part.BrickColor = BrickColor.new(col.brick)
	part.Material = Enum.Material.Neon
	local sp = Instance.new("SpecialMesh", part)
	sp.MeshType = Enum.MeshType.Sphere
	sp.Scale = Vector3.new(1, 1.33, 0.05)
	sp.Offset = Vector3.new(0, 0, -0.02)

	local idle = Instance.new("Sound", part)
	idle.SoundId = SND_IDLE
	idle.Looped = true
	idle.Volume = 0.2
	local fizzle = Instance.new("Sound", part)
	fizzle.SoundId = SND_FIZZLE
	fizzle.Volume = 0.35
	fizzle.PlayOnRemove = true
	local open = Instance.new("Sound", part)
	open.SoundId = SND_OPEN
	open.RollOffMinDistance = 30
	open.Volume = 0.6

	local inner = Instance.new("Part", part)
	inner.Name = "Inner"
	inner.Size = Vector3.new(.5, .5, .5)
	inner.Anchored = true
	inner.CanCollide = false
	inner.CanQuery = false
	inner.CanTouch = false
	inner.CastShadow = false
	inner.BrickColor = BrickColor.new(col.brick)
	inner.Material = Enum.Material.Neon
	inner.CFrame = cf
	local im = Instance.new("SpecialMesh", inner)
	im.MeshType = Enum.MeshType.Sphere
	im.Scale = Vector3.new(1.1, 6, .05)
	im.Offset = Vector3.new(0, 0, -0.02)

	local hl = Instance.new("Highlight", part)
	hl.FillTransparency = 1
	hl.OutlineColor = col.edge

	part.Parent = fxFolder
	open:Play()
	idle:Play()

	local P = { key = key, part = part, inner = inner, size = Vector3.new(5, 6, 1), wall = hit.Instance }
	portals[key] = P
	TweenService:Create(inner, info2, { Size = Vector3.new(4.18, 1.267, 2.5) }):Play()  -- fills the whole oval (4.6 x 7.6)
	TweenService:Create(part, info2, { Size = P.size }):Play()
	relink()
	portalBurst(P)
end

local function castRay(origin, dir, filter)
	for _, pl in ipairs(Players:GetPlayers()) do
		if pl.Character then filter[#filter + 1] = pl.Character end
	end
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.IgnoreWater = true
	rp.FilterDescendantsInstances = filter
	for _ = 1, 20 do
		local hit = workspace:Raycast(origin, dir, rp)
		if not hit then return nil end
		local inst = hit.Instance
		local isTerrain = inst:IsA("Terrain")
		local root = (not isTerrain) and inst.AssemblyRootPart or nil
		local moving = (not isTerrain) and not inst.Anchored and not (root and root.Anchored)
		if moving or (not inst.CanCollide and not isTerrain and not holeParts[inst]) then
			filter[#filter + 1] = inst
			rp.FilterDescendantsInstances = filter
		else
			return hit
		end
	end
	return nil
end

local function overlapsPortal(o, hit)
	local ocf = o.part.CFrame
	local n = hit.Normal
	local pos = hit.Position
	if math.abs(n.Y) < 0.9 and ocf.LookVector:Dot(n) > 0.9 and math.abs(ocf.LookVector:Dot(pos - ocf.Position)) < 0.6 then
		local lc = ocf:PointToObjectSpace(pos)
		local nx, ny = lc.X / (PW + 0.4), lc.Y / (PH + 0.4)
		return nx * nx + ny * ny < 1
	end
	return (o.part.Position - pos).Magnitude < ((math.abs(n.Y) >= 0.9) and 6 or 5.5)
end

-- ===== PORTAL-AWARE RAYS =====
-- Shots and the grab beam keep going through a linked portal and come out of the other one.
-- where a ray would cross the plane of portal P inside its oval (before travelling maxT)
local function planeCross(P, o, d, maxT)
	local pcf = P.part.CFrame
	local n = pcf.LookVector
	local dn = d:Dot(n)
	if dn > -0.02 then return nil end
	local t = n:Dot(pcf.Position - o) / dn
	if t <= 0 or t > maxT + 0.3 then return nil end
	local p = o + d * t
	local lc = pcf:PointToObjectSpace(p)
	local nx, ny = lc.X / (PW / 2), lc.Y / (PH / 2)
	if nx * nx + ny * ny < 1 then return t, p end
	return nil
end

-- cast(o, v) -> hit table (needs .Position) or nil. Returns:
-- hit, points, jumps (jumps[i] = { P, Q } when points i -> i+1 is a portal jump), final direction, transform
-- (transform maps the real world to where the ray ended up, so cam.CFrame -> the view from the far side)
local function followPath(origin, dir, maxLen, cast)
	local pts, jumps = { origin }, {}
	local acc = CFrame.new()
	local o, d, left = origin, dir.Unit, maxLen
	local b, y = portals.blue, portals.yellow
	for _ = 1, 16 do
		local hit = cast(o, d * left)
		local maxT = hit and (hit.Position - o).Magnitude or left
		local bestP, bestT, bestPos
		if b and y then
			for _, P in ipairs({ b, y }) do
				local t, p = planeCross(P, o, d, maxT)
				if t and (not bestT or t < bestT) then bestP, bestT, bestPos = P, t, p end
			end
		end
		if not bestP then
			if hit then
				pts[#pts + 1] = hit.Position
				return hit, pts, jumps, d, acc
			end
			pts[#pts + 1] = o + d * left
			return nil, pts, jumps, d, acc
		end
		local Q = (bestP == b) and y or b
		local M = Q.part.CFrame * ROT * bestP.part.CFrame:Inverse()
		pts[#pts + 1] = bestPos
		left = maxLen  -- every piece after a portal gets the full range, so long chains and loops still work
		d = M:VectorToWorldSpace(d).Unit
		o = (M * bestPos) + Q.part.CFrame.LookVector * 0.15
		jumps[#pts] = { P = bestP, Q = Q }
		pts[#pts + 1] = o
		acc = M * acc
	end
	return nil, pts, jumps, d, acc
end

-- point `dist` studs along a path (jumps cost nothing). Also returns how many portals it went through.
local function pathPointAt(pts, jumps, dist)
	local left, hops = dist, 0
	for i = 1, #pts - 1 do
		if jumps[i] then
			hops += 1
		else
			local len = (pts[i + 1] - pts[i]).Magnitude
			if left <= len then
				return pts[i]:Lerp(pts[i + 1], len > 0 and left / len or 0), hops
			end
			left -= len
		end
	end
	return pts[#pts], hops
end

local projectiles = {}

local function fireProjectile(key, pts, jumps, hit, finalDir)
	local col = COLORS[key]
	local from = pts[1]
	local goal = hit.Position + hit.Normal * 0.06
	pts[#pts] = goal

	-- the flight is a chain of straight pieces; a portal jump sits between two of them
	local segs, total = {}, 0
	for i = 1, #pts - 1 do
		if jumps[i] then
			if segs[#segs] then segs[#segs].hop = jumps[i] end
		else
			local len = (pts[i + 1] - pts[i]).Magnitude
			if len > 0.001 then
				segs[#segs + 1] = { a = pts[i], b = pts[i + 1], len = len, start = total }
				total += len
			end
		end
	end
	if #segs == 0 then
		segs[1] = { a = from, b = goal, len = 0.001, start = 0 }
		total = 0.001
	end
	local dur = math.clamp(total / PROJ_SPEED, 0.04, 1.6)

	local part = Instance.new("Part")
	part.Name = "PortalShot_" .. key
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.new(0.4, 0.4, 0.4)
	part.Position = from
	part.Parent = fxFolder

	local emitters = {}
	local function emitter(cfg)
		local e = Instance.new("ParticleEmitter")
		for k, v in pairs(cfg) do pcall(function() e[k] = v end) end
		pcall(function() e.LockedToPart = false end)
		pcall(function() e.LightInfluence = 0 end)
		e.Parent = part
		emitters[#emitters + 1] = e
	end
	emitter({
		Texture = "http://www.roblox.com/asset/?id=5192965045",
		Rate = 120, Lifetime = NumberRange.new(0.2, 0.32), Speed = NumberRange.new(0, 0),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.8), NumberSequenceKeypoint.new(1, 0) }),
		Color = ColorSequence.new(col.edge, col.main), Transparency = NumberSequence.new(0, 1),
		LightEmission = 1, Brightness = 4, ZOffset = 1, Rotation = NumberRange.new(0, 360),
	})
	emitter({
		Rate = 70, Lifetime = NumberRange.new(0.25, 0.5), Speed = NumberRange.new(2, 9),
		SpreadAngle = Vector2.new(180, 180),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) }),
		Color = ColorSequence.new(Color3.new(1, 1, 1), col.edge), Transparency = NumberSequence.new(0, 1),
		LightEmission = 1,
	})
	local glow = makeEmitter("Flash2", key, part, 0.3)
	glow.Enabled = true
	emitters[#emitters + 1] = glow
	local light = Instance.new("PointLight")
	light.Color = col.main
	light.Range = 10
	light.Brightness = 3
	light.Parent = part

	playSound(col.shoot, 1, 0.5)
	projectiles[#projectiles + 1] = {
		part = part, segs = segs, total = total, idx = 1, dur = dur, t = 0,
		land = function()
			for _, e in ipairs(emitters) do pcall(function() e.Enabled = false end) end
			light:Destroy()
			Debris:AddItem(part, 0.8)
			local o = otherOf(key)
			if not (o and overlapsPortal(o, hit)) then newPortal(key, hit, finalDir) end
		end,
	}
end

track(RunService.Heartbeat:Connect(function(dt)
	for i = #projectiles, 1, -1 do
		local pr = projectiles[i]
		pr.t += dt
		local a = math.min(pr.t / pr.dur, 1)
		if pr.part.Parent then
			local s = a * pr.total
			local segs = pr.segs
			local k = pr.idx
			while k < #segs and s > segs[k].start + segs[k].len do
				if segs[k].hop then
					ripple(segs[k].hop.P)
					ripple(segs[k].hop.Q)
				end
				k += 1
			end
			pr.idx = k
			local sg = segs[k]
			pr.part.Position = sg.a:Lerp(sg.b, math.clamp((s - sg.start) / sg.len, 0, 1))
		end
		if a >= 1 then
			table.remove(projectiles, i)
			pr.land()
		end
	end
end))

local function shoot(key, screenPos)
	if not equipped or holding or os.clock() - lastShot < 0.25 then return end
	local char = lp.Character
	if not char then return end
	lastShot = os.clock()
	lastKey = key
	local cam = C()
	screenPos = screenPos or cam.ViewportSize / 2
	local ray = cam:ViewportPointToRay(screenPos.X, screenPos.Y)
	local filter = { char, fxFolder }
	-- the shot flies through any linked portal it crosses and lands on the far side
	local hit, pts, jumps, finalDir = followPath(ray.Origin, ray.Direction, 600, function(o, v)
		return castRay(o, v, filter)
	end)

	local bad = not hit
	if hit then
		local head = char:FindFirstChild("Head")
		if #pts <= 2 and head and (hit.Position - head.Position).Magnitude < 2 then bad = true end
		if isCharacterPart(hit.Instance) then bad = true end
		local o = otherOf(key)
		if o and overlapsPortal(o, hit) then bad = true end
	end
	if bad then return end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	local from
	if gun and gun.cyl1 and gun.cyl1.Parent then
		from = (gun.cyl1.CFrame * CFrame.new(0, 0, -2.7)).Position
	else
		from = (hrp and hrp.Position or cam.CFrame.Position) + cam.CFrame.LookVector * 1.5
	end
	pts[1] = from
	fireProjectile(key, pts, jumps, hit, finalDir)
	muzzleBurst(key)
	if gun and gun.cyl1 and gun.cyl1.Parent then
		gun.cyl1.BrickColor = BrickColor.new(COLORS[key].brick)
		gun.cyl1.Material = Enum.Material.Neon
		gun.cyl2.BrickColor = BrickColor.new(COLORS[key].brick)
	end
end

local r6 = {}
local function armPitch()
	return math.clamp(math.asin(math.clamp(C().CFrame.LookVector.Y, -1, 1)), -1.3, 1.3)
end
local function armR6()
	local char = lp.Character
	local torso = char and char:FindFirstChild("Torso")
	local rs = torso and torso:FindFirstChild("Right Shoulder")
	local ls = torso and torso:FindFirstChild("Left Shoulder")
	local nk = torso and torso:FindFirstChild("Neck")
	if not (rs and ls and nk) then return end
	if r6.rs ~= rs then r6 = { rs = rs, ls = ls, nk = nk, rs0 = rs.C0, ls0 = ls.C0, nk0 = nk.C0 } end
	if equipped then
		local p = armPitch()
		rs.C0 = rs.C0:Lerp(CFrame.new(1, .65, 0) * CFrame.Angles(p, 1.55, 0), 0.1)
		ls.C0 = ls.C0:Lerp(CFrame.new(-1, .65, 0) * CFrame.Angles(p, -1.55, 0), 0.1)
		nk.C0 = nk.C0:Lerp(CFrame.new(0, 1, 0) * CFrame.Angles(p + 1.55, 3.15, 0), 0.2)
	else
		rs.C0 = rs.C0:Lerp(r6.rs0, 0.1)
		ls.C0 = ls.C0:Lerp(r6.ls0, 0.1)
		nk.C0 = nk.C0:Lerp(r6.nk0, 0.2)
	end
end
local function armR15()
	if not equipped then return end
	local char = lp.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local ua = char and char:FindFirstChild("RightUpperArm")
	local rsh = ua and ua:FindFirstChild("RightShoulder")
	if not (hrp and rsh) then return end
	local rootCFrame = hrp.CFrame
	local rotationOffset = (rootCFrame - rootCFrame.Position):Inverse()
	rsh.Transform = rotationOffset * CFrame.new(Vector3.zero, C().CFrame.LookVector * 5000) * CFrame.Angles(math.pi / 2, 0, 0)
end
local function armUpdate(stepped)
	local hum = lp.Character and lp.Character:FindFirstChildOfClass("Humanoid")
	if not hum then return end
	if hum.RigType == Enum.HumanoidRigType.R15 then
		if stepped then armR15() end
	elseif not stepped then
		armR6()
	end
end
track(RunService.Stepped:Connect(function() pcall(armUpdate, true) end))
track(RunService.RenderStepped:Connect(function() pcall(armUpdate, false) end))

local fallRP = RaycastParams.new()
fallRP.FilterType = Enum.RaycastFilterType.Exclude

local function softLanding(hrp)
	if not ANTI_FALL then return end
	local v = hrp.AssemblyLinearVelocity
	if v.Y > -FALL_SAFE then return end
	fallRP.FilterDescendantsInstances = { lp.Character, fxFolder }
	if not workspace:Raycast(hrp.Position, Vector3.new(0, -14, 0), fallRP) then return end
	for _, P in pairs(portals) do
		local pcf = P.part.CFrame
		if pcf.LookVector.Y > 0.7 then
			local lc = pcf:PointToObjectSpace(hrp.Position)
			if math.abs(lc.X) < PW / 2 + 0.8 and math.abs(lc.Y) < PH / 2 + 0.8 and lc.Z < 0 then return end
		end
	end
	hrp.AssemblyLinearVelocity = Vector3.new(v.X, -FALL_SAFE, v.Z)
end

-- Coming out of a portal keeps your body turned the way the portal turns it (fall into a floor portal,
-- leave a wall portal lying sideways). Then you get back on your feet smoothly.
local TUMBLE = false  -- true = come out sideways like real Portal
local startTumble, stopTumble
do
	local token, tumbling = 0, false
	stopTumble = function()
		if not tumbling then return end
		tumbling = false
		token += 1
		local hum = lp.Character and lp.Character:FindFirstChildOfClass("Humanoid")
		if hum then pcall(function() hum.PlatformStand = false end) end
	end
	startTumble = function(hrp)
		token += 1
		local my = token
		local hum = hrp.Parent and hrp.Parent:FindFirstChildOfClass("Humanoid")
		if not hum then return end
		tumbling = true
		pcall(function() hum.PlatformStand = true end)
		task.spawn(function()
			local t0 = os.clock()
			local rp = RaycastParams.new()
			rp.FilterType = Enum.RaycastFilterType.Exclude
			rp.FilterDescendantsInstances = { hrp.Parent, fxFolder }
			while token == my and hrp.Parent do
				local dt = task.wait()
				local el = os.clock() - t0
				local ground = workspace:Raycast(hrp.Position, Vector3.new(0, -4.5, 0), rp)
				if el > 0.4 and (ground or el > 1.6) then
					-- stand back up: turn the body upright, keeping your position and facing
					local cf = hrp.CFrame
					local look = cf.LookVector
					local flat = Vector3.new(look.X, 0, look.Z)
					if flat.Magnitude < 0.2 then
						local cl = C().CFrame.LookVector
						flat = Vector3.new(cl.X, 0, cl.Z)
					end
					if flat.Magnitude < 0.05 then flat = Vector3.new(0, 0, -1) end
					local target = CFrame.lookAt(cf.Position, cf.Position + flat.Unit)
					hrp.CFrame = cf:Lerp(target, math.min(1, dt * 9))
					hrp.AssemblyAngularVelocity = Vector3.zero
					if hrp.CFrame.UpVector.Y > 0.985 or el > 3 then break end
				end
			end
			if token == my then
				tumbling = false
				pcall(function()
					hum.PlatformStand = false
					hum:ChangeState(Enum.HumanoidStateType.GettingUp)
				end)
			end
		end)
	end
end

local function teleport(P, Q, hrp, exact)
	local pcf, qcf = P.part.CFrame, Q.part.CFrame
	local lcf = pcf:ToObjectSpace(hrp.CFrame)
	local qn = qcf.LookVector
	local qVert = math.abs(qn.Y) > 0.7
	local push = qVert and 3.4 or 2.6
	if exact then push = math.max(lcf.Position.Z, 0.3) + TP_FORWARD end  -- come out exactly as deep as you went in
	local ly = lcf.Position.Y
	if not qVert and not exact then ly = math.clamp(ly, -2, 2) end
	local newCF = qcf * ROT * CFrame.new(lcf.Position.X, ly, push) * (lcf - lcf.Position)

	local look = newCF.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 0.2 then
		local ol = hrp.CFrame.LookVector
		flat = Vector3.new(ol.X, 0, ol.Z)
	end
	if flat.Magnitude < 0.05 then flat = Vector3.new(0, 0, -1) end
	local pos = newCF.Position

	if qn.Y > -0.7 then
		local rp = RaycastParams.new()
		rp.FilterType = Enum.RaycastFilterType.Exclude
		rp.FilterDescendantsInstances = { lp.Character, fxFolder }
		local g = workspace:Raycast(pos + Vector3.new(0, 2, 0), Vector3.new(0, -10, 0), rp)
		if g and pos.Y - 3 < g.Position.Y then pos = Vector3.new(pos.X, g.Position.Y + 3, pos.Z) end
	end

	if os.clock() - lastTP < MOMENTUM_WINDOW then
		boost = math.min(boost + MOMENTUM_GAIN, MOMENTUM_MAX)
	else
		boost = 1
	end

	local v = hrp.AssemblyLinearVelocity
	local nv = qcf:VectorToWorldSpace(ROT:VectorToWorldSpace(pcf:VectorToObjectSpace(v)))
	local out = nv:Dot(qn)
	local pVert = math.abs(pcf.LookVector.Y) > 0.7
	if qVert then
		local speed = math.clamp(math.max(out, MIN_OUT_VERT) * boost, 0, MAX_SPEED)
		local lateral = pVert and Vector3.new(v.X, 0, v.Z) or (nv - qn * out)
		nv = lateral + qn * speed
	else
		if out < MIN_OUT_WALL then nv = nv + qn * (MIN_OUT_WALL - out) end
		nv = nv * boost
	end
	if qn.Y > 0.7 then nv = nv + Vector3.new(0, FLOOR_BOOST, 0) end
	if nv.Magnitude > MAX_SPEED then nv = nv.Unit * MAX_SPEED end

	-- turn the camera with you, so you come out looking the right way
	local cam = C()
	local Mcam = qcf * ROT * pcf:Inverse()
	local camLook = Mcam:VectorToWorldSpace(cam.CFrame.LookVector)
	local camPos = Mcam * cam.CFrame.Position

	if TUMBLE and newCF.UpVector.Y < 0.85 then
		-- the portal turned you sideways / upside down: keep that, then get back up
		hrp.CFrame = CFrame.new(pos) * (newCF - newCF.Position)
		startTumble(hrp)
	else
		stopTumble()
		hrp.CFrame = CFrame.lookAt(pos, pos + flat.Unit)
	end
	hrp.AssemblyLinearVelocity = nv
	hrp.AssemblyAngularVelocity = Vector3.zero
	pcall(function()
		if math.abs(camLook.Y) > 0.98 then camLook = (camLook + flat.Unit * 0.25).Unit end
		cam.CFrame = CFrame.lookAt(camPos, camPos + camLook)
	end)

	playEnter(Q.key)
	ripple(P)
	ripple(Q)
end

local function claimNetwork()
	pcall(function() if sethiddenproperty then sethiddenproperty(lp, "SimulationRadius", SIM_RADIUS) end end)
	pcall(function() lp.MaximumSimulationRadius = SIM_RADIUS end)
	pcall(function() if setsimulationradius then setsimulationradius(SIM_RADIUS, SIM_RADIUS) end end)
end

local function ownsPart(root)
	if isnetworkowner then
		local ok, r = pcall(isnetworkowner, root)
		if ok then return r end
	end
	return true
end

-- ===== PASS-THROUGH TELEPORT =====
-- You no longer teleport the moment you touch a portal. Walk (or fall) into it and the wall
-- behind it stops blocking you; whatever part of your body is inside sticks out of the other
-- portal and moves with you. You teleport once your whole body is inside (or your camera goes in).
-- Loose parts and NPCs get the same treatment: the piece that is inside shows up on the other
-- side, and the whole thing swaps sides once its center is through.
local function setupPassThrough()
	local api = { ghosts = {}, version = 0, lastTP = setmetatable({}, { __mode = "k" }) }
	local ghostFolder = Instance.new("Folder")
	ghostFolder.Name = "PortalGunGhosts"
	ghostFolder.Parent = workspace
	api.folder = ghostFolder

	local function anchorClone(p)
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
	end

	-- whole-character copy: keeps the Humanoid, clothes, body colors, face,
	-- accessories and body shape. Returns the copy and a map real part -> copied part.
	local function cloneCharacter(model)
		local origs = model:GetDescendants()
		local saved = { [model] = model.Archivable }
		pcall(function()
			model.Archivable = true
			for _, d in ipairs(origs) do
				saved[d] = d.Archivable
				d.Archivable = true
			end
		end)
		local ok, cl = pcall(function() return model:Clone() end)
		for inst, a in pairs(saved) do pcall(function() inst.Archivable = a end) end
		if not ok or not cl then return nil end

		-- match each copied part to its real part by its path inside the model
		local function relPath(inst, root)
			local names = {}
			local cur = inst
			while cur and cur ~= root do
				table.insert(names, 1, cur.Name)
				cur = cur.Parent
			end
			return table.concat(names, "/")
		end
		local byPath = {}
		for _, d in ipairs(origs) do
			if d:IsA("BasePart") then
				local k = relPath(d, model)
				byPath[k] = byPath[k] or {}
				table.insert(byPath[k], d)
			end
		end
		local clones = cl:GetDescendants()
		local map, mapped = {}, {}
		for _, c in ipairs(clones) do
			if c:IsA("BasePart") then
				local list = byPath[relPath(c, cl)]
				if list and #list > 0 then
					map[table.remove(list, 1)] = c
					mapped[c] = true
				end
			end
		end
		for _, d in ipairs(clones) do
			pcall(function()
				if d:IsA("BaseScript") or d:IsA("ModuleScript") or d:IsA("Sound") or d:IsA("Constraint")
					or d:IsA("BodyMover") or d:IsA("ParticleEmitter") or d:IsA("Light")
					or d:IsA("BillboardGui") or d:IsA("ForceField") or d:IsA("Highlight") then
					d:Destroy()
				elseif d:IsA("JointInstance") then
					d.Enabled = false   -- every part is placed by hand instead
				elseif d:IsA("BasePart") then
					anchorClone(d)
					if not mapped[d] then d.Transparency = 1 end
				elseif d:IsA("Humanoid") then
					d.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
					d.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
					d.BreakJointsOnDeath = false
					d:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
				end
			end)
		end
		return cl, map
	end
	api.cloneCharacter = cloneCharacter

	local function extAlong(part, n)
		local cf, s = part.CFrame, part.Size
		return (math.abs(cf.RightVector:Dot(n)) * s.X
			+ math.abs(cf.UpVector:Dot(n)) * s.Y
			+ math.abs(cf.LookVector:Dot(n)) * s.Z) * 0.5
	end

	-- how deep a part is INSIDE a portal (positive = past the portal surface)
	local function depthRange(part, pcf)
		local n = pcf.LookVector
		local z = -n:Dot(part.Position - pcf.Position)
		local e = extAlong(part, n)
		return z - e, z + e
	end

	-- walls behind a portal stop colliding while you're lined up with it
	local wallState, holeOwners = {}, {}
	-- NPC bodies and small props are never opened: the portal just sits on them, so they keep colliding
	local function isSmallOrNpc(part)
		local m = part:FindFirstAncestorOfClass("Model")
		while m do
			if m:FindFirstChildOfClass("Humanoid") then return true end
			m = m:FindFirstAncestorOfClass("Model")
		end
		local sz = part.Size
		local a, b, c = sz.X, sz.Y, sz.Z
		local mn = math.min(a, b, c)
		local mid = a + b + c - mn - math.max(a, b, c)
		return mid < 4  -- a wall/floor has two big sides; anything smaller is a prop
	end
	-- lite = opened for an NPC / loose part, not for you: huge parts (baseplates) stay solid so you don't fall
	local function openHole(P, lite)
		do return end  -- walls and floors stay solid for everyone; only the thing going in loses collision
		if holeOwners[P] then return end
		holeOwners[P] = { lite = lite or false }
		local pcf = P.part.CFrame
		local fwd = pcf.LookVector
		local params = OverlapParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { C(), fxFolder, ghostFolder, lp.Character }
		params.MaxParts = 80
		local ok, box = pcall(function()
			return workspace:GetPartBoundsInBox(pcf * CFrame.new(0, 0, 4), Vector3.new(PW + 0.6, PH + 0.6, 8), params)
		end)
		if not ok then return end
		for _, part in ipairs(box) do
			-- only parts that sit behind the portal (floors reaching out in front stay solid)
			if part.CanCollide and part.Anchored and not part:IsA("Terrain") and not isSmallOrNpc(part)
				and not (lite and math.max(part.Size.X, part.Size.Y, part.Size.Z) > 60)
				and (part == P.wall or fwd:Dot(part.Position - pcf.Position) + extAlong(part, fwd) <= 1.2) then  -- the wall the portal sits on always opens, even if it is curved
				local st = wallState[part]
				if not st then
					st = { n = 0, orig = part.CanCollide }
					wallState[part] = st
				end
				st.n = st.n + 1
				part.CanCollide = false
				holeParts[part] = true
				table.insert(holeOwners[P], part)
			end
		end
	end

	local function closeHole(P)
		local list = holeOwners[P]
		if not list then return end
		holeOwners[P] = nil
		for _, part in ipairs(list) do
			local st = wallState[part]
			if st then
				st.n = st.n - 1
				if st.n <= 0 then
					pcall(function() part.CanCollide = st.orig end)
					wallState[part] = nil
					holeParts[part] = nil
				end
			end
		end
	end

	local function removeGhost(P)
		local g = api.ghosts[P]
		if g then
			pcall(function() g.model:Destroy() end)
			api.ghosts[P] = nil
			api.version = api.version + 1
		end
	end

	-- the part of you that is inside portal P shows up sticking out of portal Q
	local function setGhost(P, Q, char)
		local g = api.ghosts[P]
		if g and (g.char ~= char or not g.model.Parent) then removeGhost(P) g = nil end
		if not g then
			local m, map = cloneCharacter(char)
			if not m then return end
			m.Name = "PortalGhost"
			for _, cl in pairs(map) do cl.CastShadow = true end
			m.Parent = ghostFolder
			g = { model = m, map = map, char = char }
			api.ghosts[P] = g
			api.version = api.version + 1
		end
		local pcf = P.part.CFrame
		local M = Q.part.CFrame * ROT * pcf:Inverse()
		for orig, cl in pairs(g.map) do
			if orig.Parent then
				cl.CFrame = M * orig.CFrame
				local _, back = depthRange(orig, pcf)
				local t = (back > 0) and orig.Transparency or 1
				if cl.Transparency ~= t then cl.Transparency = t end
			elseif cl.Transparency ~= 1 then
				cl.Transparency = 1
			end
		end
	end

	-- body parts that count for "fully inside" (no hats or held tools)
	local bodyParts, bodyChar, bodyTime = {}, nil, 0
	local function getBody(char)
		if char ~= bodyChar or os.clock() - bodyTime > 1 then
			bodyChar, bodyTime, bodyParts = char, os.clock(), {}
			for _, d in ipairs(char:GetDescendants()) do
				if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart"
					and not d:FindFirstAncestorOfClass("Accessory") and not d:FindFirstAncestorOfClass("Tool") then
					bodyParts[#bodyParts + 1] = d
				end
			end
		end
		return bodyParts
	end

	local prevCamZ = {}
	local prevLc = {}
	local inSince = {}
	local front = {}     -- [portal] = true once you have been in FRONT of it (so walking behind the wall does nothing)
	local objFront = {}  -- [portal] = weak { [subject] = true } same thing for loose parts / NPCs
	local lastEvent, lastGround = 0, nil
	local lastExit = nil

	-- ----- loose parts and NPCs -----
	local oghosts = {}    -- [portal] = { [subject] = { model, map } }
	local holdUntil = {}  -- [portal] = time until its wall hole is kept open for something coming through
	api.oghosts = oghosts
	api.claimHole = function(P, secs)
		holdUntil[P] = math.max(holdUntil[P] or 0, os.clock() + (secs or 0.4))
	end

	local function dropObjGhost(P, subject)
		local list = oghosts[P]
		local g = list and list[subject]
		if g then
			pcall(function() g.model:Destroy() end)
			list[subject] = nil
			api.version = api.version + 1
		end
	end

	local function clearObjGhosts(P)
		local list = oghosts[P]
		if not list then return end
		for subject in pairs(list) do dropObjGhost(P, subject) end
		oghosts[P] = nil
	end

	-- you: only YOUR body loses collision while you go into a portal (nothing else in the map changes)
	local pnc = { on = false, parts = {}, ps = false, hold = 0 }
	local function playerNoclip(want, floorMode)
		local char = lp.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if want and char then
			pnc.on = true
			for _, d in ipairs(char:GetDescendants()) do
				if d:IsA("BasePart") and d.CanCollide then
					pnc.parts[d] = true
					d.CanCollide = false
				end
			end
			if floorMode and hum and not pnc.ps then
				pnc.ps = true
				pcall(function() hum.PlatformStand = true end)
			elseif not floorMode and pnc.ps and hum then
				pnc.ps = false
				pcall(function() hum.PlatformStand = false end)
			end
		elseif pnc.on then
			pnc.on = false
			for d in pairs(pnc.parts) do
				if d.Parent then pcall(function() d.CanCollide = true end) end
			end
			pnc.parts = {}
			if pnc.ps then
				pnc.ps = false
				if hum then
					pcall(function()
						hum.PlatformStand = false
						hum:ChangeState(Enum.HumanoidStateType.GettingUp)
					end)
				end
			end
		end
	end
	-- the Humanoid turns its own parts back on every frame, so keep them off while a pass is active
	track(RunService.Stepped:Connect(function()
		if pnc.on then
			local char = lp.Character
			if char then
				for d in pairs(pnc.parts) do
					if d.Parent and d.CanCollide then d.CanCollide = false end
				end
			end
		end
	end))

	-- NPCs / loose parts lose their collision while they are going into a portal, and get it back after
	local ncOff, ncCool = {}, setmetatable({}, { __mode = "k" })
	local function collideOn(key)
		local st = ncOff[key]
		if not st then return end
		ncOff[key] = nil
		for bp in pairs(st.parts) do
			if bp.Parent then pcall(function() bp.CanCollide = true end) end
		end
		if st.ps and st.hum and st.hum.Parent then
			pcall(function()
				st.hum.PlatformStand = false
				st.hum:ChangeState(Enum.HumanoidStateType.GettingUp)
			end)
		end
	end
	local function collideOff(key, group, P, now, floorMode)
		local st = ncOff[key]
		if st and st.P ~= P then return end
		if not st then
			if (ncCool[key] or 0) > now then return end
			st = { t = now, P = P, parts = {} }
			ncOff[key] = st
		end
		st.seen = now
		if floorMode and not st.ps and typeof(key) == "Instance" and key:IsA("Model") then
			local h = key:FindFirstChildOfClass("Humanoid")
			if h then
				st.hum, st.ps = h, true
				pcall(function() h.PlatformStand = true end)  -- no floor hold, so it can drop into a floor portal
			end
		end
		if now - st.t > 1.6 then  -- safety: never leave something without collision for long
			collideOn(key)
			ncCool[key] = now + 1.2
			return
		end
		for _, bp in ipairs(group) do
			if bp.Parent and bp.CanCollide then
				st.parts[bp] = true
				bp.CanCollide = false
			end
		end
	end

	local function clearAll()
		playerNoclip(false)
		for key in pairs(ncOff) do collideOn(key) end
		for P in pairs(api.ghosts) do removeGhost(P) end
		for P in pairs(oghosts) do clearObjGhosts(P) end
		for P in pairs(holeOwners) do closeHole(P) end
	end

	-- the Model with a Humanoid a part belongs to (NPCs and dummies), or nil
	local hmCache = setmetatable({}, { __mode = "k" })
	local function humanoidModel(part)
		local c = hmCache[part]
		if c ~= nil then return c or nil end
		local found = false
		local m = part:FindFirstAncestorOfClass("Model")
		while m do
			if m:FindFirstChildOfClass("Humanoid") then found = m break end
			m = m:FindFirstAncestorOfClass("Model")
		end
		hmCache[part] = found
		return found or nil
	end

	-- every part that moves together with a subject (NPC model, or a welded group of loose parts)
	local groupCache = setmetatable({}, { __mode = "k" })
	local function groupOf(subject, isModel, root)
		local now = os.clock()
		local gc = groupCache[subject]
		if gc and now - gc.t < 0.6 then return gc.list end
		local list = {}
		if isModel then
			for _, d in ipairs(subject:GetDescendants()) do
				if d:IsA("BasePart") and not d:FindFirstAncestorOfClass("Tool") then list[#list + 1] = d end
			end
		else
			local ok, conn = pcall(function() return root:GetConnectedParts(true) end)
			list = (ok and conn) or { root }
		end
		if #list > 70 then
			local cut = {}
			for i = 1, 70 do cut[i] = list[i] end
			list = cut
		end
		groupCache[subject] = { t = now, list = list }
		return list
	end

	-- a copy of the subject that is shown on the other side of the portal
	local function buildObjGhost(subject, isModel, list)
		if isModel then
			local m, map = cloneCharacter(subject)
			if not m then return nil end
			m.Name = "PortalGhostObj"
			for _, cl in pairs(map) do cl.CastShadow = true end
			return { model = m, map = map }
		end
		local holder = Instance.new("Model")
		holder.Name = "PortalGhostObj"
		local map = {}
		for _, bp in ipairs(list) do
			local ok, cl = pcall(function()
				local arch = bp.Archivable
				bp.Archivable = true
				local c = bp:Clone()
				bp.Archivable = arch
				return c
			end)
			if ok and cl then
				for _, ch in ipairs(cl:GetChildren()) do
					if not (ch:IsA("DataModelMesh") or ch:IsA("SurfaceAppearance") or ch:IsA("Decal") or ch:IsA("Texture")) then
						ch:Destroy()
					end
				end
				anchorClone(cl)
				cl.CastShadow = true
				cl.Parent = holder
				map[bp] = cl
			end
		end
		return { model = holder, map = map }
	end

	-- swap sides: the exact same transform on every part, velocity turned to match
	local function moveSubject(M, key, isModel, root, qn, P, Q)
		local Mrot = M - M.Position
		local roots = {}
		if isModel then
			for _, d in ipairs(key:GetDescendants()) do
				if d:IsA("BasePart") then
					local ar = d.AssemblyRootPart
					if ar and not ar.Anchored then roots[ar] = true end
				end
			end
		end
		roots[root.AssemblyRootPart or root] = true
		local vels = {}
		for r in pairs(roots) do vels[r] = r.AssemblyLinearVelocity end
		local rv = vels[root.AssemblyRootPart or root] or Vector3.zero
		local out = (Mrot * rv):Dot(qn)
		local kick = (out < 4) and qn * (4 - out) or Vector3.zero
		if isModel then
			key:PivotTo(M * key:GetPivot())
		else
			root.CFrame = M * root.CFrame
		end
		local t = os.clock()
		for r, v in pairs(vels) do
			if r.Parent then
				local nv = Mrot * v + kick
				if nv.Magnitude > MAX_SPEED then nv = nv.Unit * MAX_SPEED end
				r.AssemblyLinearVelocity = nv
				r.AssemblyAngularVelocity = Vector3.zero
				api.lastTP[r] = { t = t, P = P, Q = Q }
			end
		end
	end

	local lockT = setmetatable({}, { __mode = "k" })
	local objParams = OverlapParams.new()
	objParams.FilterType = Enum.RaycastFilterType.Exclude
	objParams.MaxParts = 200
	local lastFx = 0

	-- what is going into portal P (coming out of Q)
	local function stepObjects(P, Q, now)
		local pcf = P.part.CFrame
		local n = pcf.LookVector
		local M = Q.part.CFrame * ROT * pcf:Inverse()
		local ex = { fxFolder, ghostFolder }
		for _, pl in ipairs(Players:GetPlayers()) do
			if pl.Character then ex[#ex + 1] = pl.Character end
		end
		objParams.FilterDescendantsInstances = ex

		local ok, found = pcall(function()
			return workspace:GetPartBoundsInBox(pcf * CFrame.new(0, 0, 0.5), Vector3.new(PW + 2, PH + 2, 11), objParams)
		end)
		local subs, order = {}, {}
		if ok then
			for _, p in ipairs(found) do
				if not p:IsA("Terrain") and not p.Anchored then
					local root = p.AssemblyRootPart
					if root and not root.Anchored then
						local model = humanoidModel(p)
						local key = model or root
						if not subs[key] then
							subs[key] = { model = model, root = root }
							order[#order + 1] = key
						end
					end
				end
			end
		end

		local list = oghosts[P]
		if not list then
			list = {}
			oghosts[P] = list
		end
		local seen = {}
		for i = 1, math.min(#order, 8) do
			local key = order[i]
			local sub = subs[key]
			local model = sub.model
			local root = sub.root
			if model then root = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart or root end
			if root and root.Parent and not root.Anchored then
				local group = groupOf(key, model ~= nil, root)
				local lc = pcf:PointToObjectSpace(root.Position)
				local rx, ry = lc.X / (PW / 2 + 0.4), lc.Y / (PH / 2 + 0.4)
				local rootIn = rx * rx + ry * ry < 1
				local approaching = root.AssemblyLinearVelocity:Dot(n) < -0.3

				-- is any piece of it already behind the portal surface?
				local past = false
				for _, bp in ipairs(group) do
					if bp.Parent then
						local _, back = depthRange(bp, pcf)
						if back > 0.05 then
							local pl = pcf:PointToObjectSpace(bp.Position)
							if math.abs(pl.X) < PW / 2 + 1.2 and math.abs(pl.Y) < PH / 2 + 1.2 then
								past = true
								break
							end
						end
					end
				end
				local isFloor = n.Y > 0.7
				local near = rootIn and lc.Z > (isFloor and -4.5 or -2.2) and lc.Z < 5
				local ofr = objFront[P]
				if not ofr then
					ofr = setmetatable({}, { __mode = "k" })
					objFront[P] = ofr
				end
				local ox, oy = lc.X / (PW / 2 + 1.5), lc.Y / (PH / 2 + 1.5)
				if ox * ox + oy * oy >= 1 then ofr[key] = false elseif lc.Z < -0.2 then ofr[key] = true end
				if not ofr[key] then
					past = false
					near = false
					rootIn = false
				end
				if past or (near and approaching) then api.claimHole(P, 0.5) end

				-- how much of its body (by volume) is already through the portal surface
				local frac = 0
				if ofr[key] and (past or near) then
					local tv, pv = 0, 0
					for _, bp in ipairs(group) do
						if bp.Parent then
							local sz = bp.Size
							local v = sz.X * sz.Y * sz.Z
							local lo, hi = depthRange(bp, pcf)
							local f = (hi - lo) > 1e-3 and math.clamp(hi / (hi - lo), 0, 1) or (hi > 0 and 1 or 0)
							tv = tv + v
							pv = pv + v * f
						end
					end
					if tv > 0 then frac = pv / tv end
				end

				-- close to the portal and heading in: no collision, so nothing blocks it
				if tpEnabled and ofr[key] and (past or (near and (approaching or isFloor))) then
					collideOff(key, group, P, now, isFloor)
				elseif ncOff[key] and ncOff[key].P == P then
					collideOn(key)
				end

				if tpEnabled and rootIn and ofr[key] and frac >= 0.75 and now - (lockT[root] or 0) > 0 then
					-- 75% of it is through: it now lives on the other side
					lockT[root] = now
					collideOn(key)
					openHole(Q, true)
					api.claimHole(Q, 0.6)
					dropObjGhost(P, key)
					moveSubject(M, key, model ~= nil, root, Q.part.CFrame.LookVector, P, Q)
					if now - lastFx > 0.25 then
						lastFx = now
						ripple(P)
						ripple(Q)
						playEnter()
					end
				elseif past and (rootIn or near) then
					seen[key] = true
					local g = list[key]
					if g and not g.model.Parent then
						dropObjGhost(P, key)
						g = nil
					end
					if not g then
						g = buildObjGhost(key, model ~= nil, group)
						if g then
							g.model.Parent = ghostFolder
							list[key] = g
							api.version = api.version + 1
						end
					end
					if g then
						for orig, cl in pairs(g.map) do
							if orig.Parent then
								cl.CFrame = M * orig.CFrame
								local _, back = depthRange(orig, pcf)
								local t = (back > 0.05) and orig.Transparency or 1
								if cl.Transparency ~= t then cl.Transparency = t end
							elseif cl.Transparency ~= 1 then
								cl.Transparency = 1
							end
						end
					end
				end
			end
		end
		for key in pairs(list) do
			if not seen[key] then dropObjGhost(P, key) end
		end
		for key, st in pairs(ncOff) do
			if st.P == P and st.seen ~= now then collideOn(key) end
		end
	end

	local warnedObj = false
	local netT = 0
	track(RunService.Heartbeat:Connect(function(hdt)
		netT = netT + (hdt or 0)
		if netT > 1.5 then netT = 0; pcall(claimNetwork) end  -- keep ownership of far parts / npcs
		local char = lp.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hrp then pcall(softLanding, hrp) end

		-- forget portals that were closed or replaced
		for P in pairs(api.ghosts) do if portals[P.key] ~= P then removeGhost(P) end end
		for P in pairs(holeOwners) do if portals[P.key] ~= P then closeHole(P) end end
		for P in pairs(oghosts) do if portals[P.key] ~= P then clearObjGhosts(P) end end
		for P in pairs(holdUntil) do if portals[P.key] ~= P then holdUntil[P] = nil end end

		local b, y = portals.blue, portals.yellow
		if not tpEnabled or not (b and y) then
			clearAll()
			return
		end

		local now = os.clock()
		for _, pair in ipairs({ { b, y }, { y, b } }) do
			local okO, errO = pcall(stepObjects, pair[1], pair[2], now)
			if not okO and not warnedObj then
				warnedObj = true
				warn("[Portal objects] " .. tostring(errO))
			end
		end

		if not (hrp and hum) or hum.Health <= 0 then
			playerNoclip(false)
			for P in pairs(api.ghosts) do removeGhost(P) end
			for P in pairs(holeOwners) do
				if not (holdUntil[P] and holdUntil[P] > now) then closeHole(P) end
			end
			return
		end

		local body = getBody(char)
		local camPos = C().CFrame.Position
		local wantNC, wantFloor = false, false
		for _, pair in ipairs({ { b, y }, { y, b } }) do
			local P, Q = pair[1], pair[2]
			local pcf = P.part.CFrame
			local lc = pcf:PointToObjectSpace(hrp.Position)
			local nx, ny = lc.X / (PW / 2 + 0.4), lc.Y / (PH / 2 + 0.4)
			local speed = hrp.AssemblyLinearVelocity.Magnitude
			local inOval = nx * nx + ny * ny < 1 and lc.Z > -4.5 - math.min(speed * 0.1, 20) and lc.Z < 6 + math.min(speed * 0.15, 30)
			-- floor portal you just came out of: landing next to it must not open the floor under you.
			-- It only opens if you really fall into it.
			if pcf.LookVector.Y > 0.7 and P == lastExit and now - lastTP < 2.5 then
				local sx, sy = lc.X / (PW / 2), lc.Y / (PH / 2)
				if not (sx * sx + sy * sy < 1 and hrp.AssemblyLinearVelocity.Y < -3) then inOval = false end
			end
			local fx, fy = lc.X / (PW / 2 + 1.5), lc.Y / (PH / 2 + 1.5)
			if fx * fx + fy * fy >= 1 then front[P] = false elseif lc.Z < -0.2 then front[P] = true end
			if not front[P] then inOval = false end

			-- fast movers can jump over the whole portal box in one frame: test the path, not just the spot
			local pl0 = prevLc[P]
			prevLc[P] = lc
			local crossed = false
			if pl0 and pl0.Z < 0 and lc.Z >= 0 then
				local k = pl0.Z / (pl0.Z - lc.Z)
				local ax = (pl0.X + (lc.X - pl0.X) * k) / (PW / 2 + 0.4)
				local ay = (pl0.Y + (lc.Y - pl0.Y) * k) / (PH / 2 + 0.4)
				crossed = ax * ax + ay * ay < 1
			end
			if inOval or crossed then lastEvent = now end

			if inOval then
				wantNC = true
				if pcf.LookVector.Y > 0.7 then wantFloor = true end
			end

			local anyIn, allIn = false, #body > 0
			for _, part in ipairs(body) do
				local front, back = depthRange(part, pcf)
				if back > 0.05 then anyIn = true end
				if front < 0 then allIn = false end
			end

			local cz = pcf:PointToObjectSpace(camPos)
			local prev = prevCamZ[P]
			prevCamZ[P] = cz.Z
			local cx, cy = cz.X / (PW / 2 + 0.4), cz.Y / (PH / 2 + 0.4)
			local camIn = front[P] and prev and cz.Z > prev and cz.Z >= -0.2 and cz.Z < 4 and cx * cx + cy * cy < 1  -- camera reaches the portal: go now, before you can see inside the wall

			local ready = allIn or (camIn and anyIn)
			if inOval and ready then
				inSince[P] = inSince[P] or now
			else
				inSince[P] = nil
			end
			local waited = inSince[P] and now - inSince[P] >= TP_DELAY
			if (inOval or crossed or camIn) and os.clock() - lastTP >= 0 and (waited or camIn or (crossed and speed > 50)) then
				inSince[P], inSince[Q] = nil, nil
				removeGhost(P)
				pnc.hold = os.clock() + 0.5   -- keep your body clear of the wall you come out of
				playerNoclip(true, false)
				lastExit = Q
				teleport(P, Q, hrp, true)
				lastTP = os.clock()
				lastEvent = lastTP
				prevCamZ[P], prevCamZ[Q] = nil, nil
				prevLc[P], prevLc[Q] = nil, nil
				front[P], front[Q] = nil, nil
				return
			end

			if inOval and anyIn then setGhost(P, Q, char) else removeGhost(P) end
		end
		playerNoclip(wantNC or now < pnc.hold, wantFloor)

		-- safety net: if you end up under the floor right after using a portal, put you back on the last ground
		local holeOpen = next(holeOwners) ~= nil
		if not holeOpen and hum.FloorMaterial ~= Enum.Material.Air then
			lastGround = hrp.Position
		elseif not holeOpen and lastGround and now - lastEvent < 3 and hrp.Position.Y < lastGround.Y - 30
			and hrp.AssemblyLinearVelocity.Y < -40 then
			hrp.CFrame = CFrame.new(lastGround + Vector3.new(0, 4, 0)) * (hrp.CFrame - hrp.CFrame.Position)
			hrp.AssemblyLinearVelocity = Vector3.zero
			lastEvent = 0
		end
	end))

	api.stop = function()
		clearAll()
		pcall(function() ghostFolder:Destroy() end)
	end
	return api
end
local okPT, passThrough = pcall(setupPassThrough)
if not okPT then
	-- if the pass-through part fails, the gun still loads (no teleporting) and the real error is printed
	warn("[PortalGun] pass-through failed to start: " .. tostring(passThrough))
	passThrough = {
		ghosts = {}, oghosts = {}, version = 0, lastTP = {},
		cloneCharacter = function() return nil end, claimHole = function() end, stop = function() end,
	}
end

local gui = Instance.new("ScreenGui")
gui.Name = "PortalGunUI"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 50
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
do
	local ok, h = pcall(function() return gethui and gethui() end)
	gui.Parent = (ok and h) or lp:WaitForChild("PlayerGui")
end

local cross = Instance.new("Frame")
cross.Name = "Frame"
cross.AnchorPoint = Vector2.new(0.5, 0.5)
cross.BackgroundTransparency = 1
cross.BorderSizePixel = 0
cross.Position = UDim2.fromScale(0.5, 0.5)
cross.Size = UDim2.fromScale(0.063, 0.115)
cross.Interactable = false
cross.Visible = false
cross.Parent = gui
Instance.new("UIAspectRatioConstraint").Parent = cross

local states = {}
for name, img in pairs({
	OnlyOrange = "rbxassetid://13683371140",
	OnlyBlue = "rbxassetid://13683350503",
	NoPortals = "rbxassetid://13683282532",
	BothPortals = "rbxassetid://13683216197",
}) do
	local l = Instance.new("ImageLabel")
	l.Name = name
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	l.BackgroundTransparency = 1
	l.BorderSizePixel = 0
	l.Position = UDim2.fromScale(0.5, 0.5)
	l.Size = UDim2.fromScale(1, 1)
	l.Image = img
	l.ScaleType = Enum.ScaleType.Fit
	l.Interactable = false
	l.Visible = false
	l.Parent = cross
	states[name] = l
end

-- teleport on/off pill (keyboard / mouse players; touch players get the on-screen TP button)
local tpPill = Instance.new("TextButton")
tpPill.Name = "TeleportToggle"
tpPill.AnchorPoint = Vector2.new(0, 0.5)
tpPill.Position = UDim2.new(0, 12, 0.5, 0)
tpPill.Size = UDim2.fromOffset(132, 34)
tpPill.BackgroundColor3 = Color3.fromRGB(28, 31, 38)
tpPill.BackgroundTransparency = 0.12
tpPill.BorderSizePixel = 0
tpPill.Font = Enum.Font.GothamMedium
tpPill.TextSize = 14
tpPill.TextColor3 = Color3.fromRGB(235, 238, 245)
tpPill.AutoButtonColor = true
tpPill.Visible = false
tpPill.Parent = gui
do
	local pc = Instance.new("UICorner")
	pc.CornerRadius = UDim.new(0, 8)
	pc.Parent = tpPill
end
local tpStroke = Instance.new("UIStroke")
tpStroke.Thickness = 1.5
tpStroke.Parent = tpPill
local function refreshTpPill()
	tpPill.Text = tpEnabled and "Teleport: ON" or "Teleport: OFF"
	tpStroke.Color = tpEnabled and Color3.fromRGB(80, 220, 130) or Color3.fromRGB(235, 90, 90)
end
refreshTpPill()

hud = function()
	local b, y = portals.blue ~= nil, portals.yellow ~= nil
	cross.Visible = equipped and not holding
	tpPill.Visible = equipped and not (UIS.TouchEnabled and not UIS.KeyboardEnabled)
	states.NoPortals.Visible = not b and not y
	states.OnlyBlue.Visible = b and not y
	states.OnlyOrange.Visible = y and not b
	states.BothPortals.Visible = b and y
end

local netT = 0
track(RunService.Heartbeat:Connect(function()
	if portals.blue and portals.yellow and os.clock() - netT > 0.5 then
		netT = os.clock()
		claimNetwork()
	end
end))

local ACT_YELLOW, ACT_BLUE, ACT_REMOVE = "PortalGun_Yellow", "PortalGun_Blue", "PortalGun_Remove"
local ACT_FLASH, ACT_GRAB, ACT_TP = "PortalGun_Flash", "PortalGun_Grab", "PortalGun_TP"
local buttonsBound = false
local buttonsToken = 0

local buttonConns = {}
local SLOT_OF = { [ACT_YELLOW] = "yellow", [ACT_BLUE] = "blue", [ACT_REMOVE] = "remove", [ACT_FLASH] = "flash", [ACT_GRAB] = "grab", [ACT_TP] = "tp" }

local function buttonSize(vp)
	return math.clamp(math.floor(math.min(vp.X, vp.Y) * 0.13), 50, 80)
end

local function slotCenter(slot, S, vp)
	local gap = math.max(6, math.floor(S * 0.12))
	local margin = math.max(8, math.floor(S * 0.2))
	local jumpZone = math.max(110, vp.Y * 0.32)
	local rowY = vp.Y - jumpZone - S / 2 - gap
	rowY = math.max(rowY, S * 1.5 + gap + margin)
	local rightX = vp.X - margin - S / 2
	if slot == "blue" then
		return Vector2.new(rightX, rowY)
	elseif slot == "yellow" then
		return Vector2.new(rightX - S - gap, rowY)
	end
	local row2 = rowY - S - gap
	if slot == "flash" then
		return Vector2.new(rightX - S - gap, row2)
	elseif slot == "grab" then
		return Vector2.new(rightX - (S + gap) * 2, row2)
	elseif slot == "tp" then
		return Vector2.new(rightX - (S + gap) * 3, row2)
	end
	return Vector2.new(rightX, row2)
end

local function layoutButton(name, token)
	local btn = ContextActionService:GetButton(name)
	if not btn or token ~= buttonsToken then return end
	local cam = C()
	if not cam then return end
	local vp = cam.ViewportSize
	local S = buttonSize(vp)
	btn.AnchorPoint = Vector2.new(0.5, 0.5)
	btn.Size = UDim2.fromOffset(S, S)

	local label = btn:FindFirstChild("ActionTitle")
	if label and label:IsA("TextLabel") then
		pcall(function()
			label.TextScaled = true
			label.TextWrapped = false
			if not label:FindFirstChildOfClass("UITextSizeConstraint") then
				local limit = Instance.new("UITextSizeConstraint")
				limit.MinTextSize = 8
				limit.MaxTextSize = 14
				limit.Parent = label
			end
		end)
	end

	local target = slotCenter(SLOT_OF[name], S, vp)
	local frame = btn.Parent
	local off = frame and frame:IsA("GuiBase2d") and (target - frame.AbsolutePosition) or target
	for _ = 1, 3 do
		if token ~= buttonsToken then return end
		ContextActionService:SetPosition(name, UDim2.fromOffset(off.X, off.Y))
		task.wait()
		if not btn.Parent then return end
		local actual = btn.AbsolutePosition + btn.AbsoluteSize / 2
		local diff = target - actual
		if diff.Magnitude < 2 then break end
		off = off + diff
	end
end

local function styleButton(name, text, token)
	local btn
	for _ = 1, 60 do
		if token ~= buttonsToken then return end
		btn = ContextActionService:GetButton(name)
		if btn then break end
		task.wait(0.05)
	end
	if not btn or token ~= buttonsToken then return end
	ContextActionService:SetTitle(name, text)
	layoutButton(name, token)
end

local relayoutPending = false
local function relayoutAll(token)
	if relayoutPending then return end
	relayoutPending = true
	task.delay(0.15, function()
		relayoutPending = false
		if token ~= buttonsToken or not buttonsBound then return end
		for name in pairs(SLOT_OF) do
			task.spawn(function() pcall(layoutButton, name, token) end)
		end
	end)
end

local function watchScreen(token)
	for _, c in ipairs(buttonConns) do pcall(function() c:Disconnect() end) end
	buttonConns = {}
	local function hook(cam)
		if not cam then return end
		buttonConns[#buttonConns + 1] = cam:GetPropertyChangedSignal("ViewportSize"):Connect(function() relayoutAll(token) end)
	end
	hook(C())
	buttonConns[#buttonConns + 1] = workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		hook(C())
		relayoutAll(token)
	end)
end

local function unbindButtons()
	if not buttonsBound then return end
	buttonsBound = false
	buttonsToken += 1
	for _, c in ipairs(buttonConns) do pcall(function() c:Disconnect() end) end
	buttonConns = {}
	for _, n in ipairs({ ACT_YELLOW, ACT_BLUE, ACT_REMOVE, ACT_FLASH, ACT_GRAB, ACT_TP }) do
		pcall(function() ContextActionService:UnbindAction(n) end)
	end
end

local function setGrabTitle()
	if not buttonsBound then return end
	pcall(function() ContextActionService:SetTitle(ACT_GRAB, holding and "Drop" or "Grab") end)
end

local function tpTitle() return tpEnabled and "TP: On" or "TP: Off" end

-- turns portal teleporting on / off (you, loose parts and NPCs). Portals, views and shots stay.
local function toggleTP()
	tpEnabled = not tpEnabled
	refreshTpPill()
	if buttonsBound then pcall(function() ContextActionService:SetTitle(ACT_TP, tpTitle()) end) end
	playSound(SND_CLICK, tpEnabled and 1.15 or 0.8, 0.5)
end
track(tpPill.Activated:Connect(toggleTP))

local function toggleFlash()
	if gun and not holding then
		gun.click:Play()
		gun.light.Enabled = not gun.light.Enabled
	end
end

local function bindButtons()
	if buttonsBound then return end
	buttonsBound = true
	buttonsToken += 1
	local token = buttonsToken

	local function act(fn)
		return function(_, state)
			if state == Enum.UserInputState.Begin then fn() end
			return Enum.ContextActionResult.Sink
		end
	end
	ContextActionService:BindAction(ACT_YELLOW, act(function() shoot("yellow") end), true)
	ContextActionService:BindAction(ACT_BLUE, act(function() shoot("blue") end), true)
	ContextActionService:BindAction(ACT_REMOVE, act(function() clearPortals() end), true)
	ContextActionService:BindAction(ACT_FLASH, act(function() toggleFlash() end), true)
	ContextActionService:BindAction(ACT_GRAB, act(function()
		if holding then releaseGrab() else startGrab(true) end
	end), true)
	ContextActionService:BindAction(ACT_TP, act(function() toggleTP() end), true)

	watchScreen(token)
	for _, d in ipairs({
		{ ACT_YELLOW, "Yellow" },
		{ ACT_BLUE, "Blue" },
		{ ACT_REMOVE, "Remove" },
		{ ACT_FLASH, "Flash" },
		{ ACT_GRAB, "Grab" },
		{ ACT_TP, tpTitle() },
	}) do
		task.spawn(function()
			local ok, err = pcall(styleButton, d[1], d[2], token)
			if not ok then warn("[PortalGun] button style: " .. tostring(err)) end
		end)
	end
end

track(UIS.InputBegan:Connect(function(input, gp)
	if gp or not equipped then return end
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		shoot("blue", UIS:GetMouseLocation())
	elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
		shoot("yellow", UIS:GetMouseLocation())
	elseif input.KeyCode == Enum.KeyCode.R then
		if not holding then clearPortals() end
	elseif input.KeyCode == Enum.KeyCode.F then
		toggleFlash()
	elseif input.KeyCode == Enum.KeyCode.E then
		if holding then releaseGrab() else startGrab() end
	elseif input.KeyCode == Enum.KeyCode.T then
		toggleTP()
	end
end))

local mouse = lp:GetMouse()
local dragger = nil
local grabHum = nil
local grabFX = nil
local GRAB_RANGE = 14
local GRAB_TEX = "rbxassetid://18463948969" -- beam texture (swap the id to restyle the beams)

local function humanoidOf(part)
	local m = part:FindFirstAncestorOfClass("Model")
	while m do
		local h = m:FindFirstChildOfClass("Humanoid")
		if h then return h end
		m = m:FindFirstAncestorOfClass("Model")
	end
	return nil
end

-- only real players are off limits; NPCs / dummies can be grabbed
local function isPlayerPart(part)
	local m = part:FindFirstAncestorOfClass("Model")
	while m do
		if Players:GetPlayerFromCharacter(m) then return true end
		m = m:FindFirstAncestorOfClass("Model")
	end
	return false
end

local function grabbable(part)
	if not part or not part:IsA("BasePart") or part:IsA("Terrain") then return false end
	if part.Anchored then return false end
	local root = part.AssemblyRootPart
	if root and root.Anchored then return false end
	if isPlayerPart(part) then return false end
	return true
end

-- ray (or sphere) through the middle of the screen (or the mouse) that follows linked portals,
-- so you can grab things you see through a portal. Unlike the portal shot it does NOT skip loose parts.
-- returns the same things followPath does
local function aimTrace(extra, radius, fromCenter)
	local cam = C()
	if not cam then return nil end
	local sp
	if fromCenter then
		local vp = cam.ViewportSize
		sp = Vector2.new(vp.X / 2, vp.Y / 2)
	else
		sp = UIS:GetMouseLocation()
	end
	local ray = cam:ViewportPointToRay(sp.X, sp.Y)
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.IgnoreWater = true
	local ign = { fxFolder }
	if lp.Character then ign[#ign + 1] = lp.Character end
	if dragger then ign[#ign + 1] = dragger end
	if extra then ign[#ign + 1] = extra end
	rp.FilterDescendantsInstances = ign
	local calls = 0
	return followPath(ray.Origin, ray.Direction, 600, function(o, v)
		calls += 1
		if radius and calls == 1 then  -- the fat ray only on the first piece (it would hit the exit wall)
			local ok, r = pcall(function() return workspace:Spherecast(o, radius, v, rp) end)
			return ok and r or nil
		end
		return workspace:Raycast(o, v, rp)
	end)
end

local GRAB_RANGE_VIA = 42  -- how far (along the path) you can grab through a portal

local function firstHop(pts, jumps)
	for i = 1, #pts do
		if jumps[i] then return jumps[i] end
	end
	return nil
end

-- returns part, hit position, and the portal pair ({ P, Q }) the aim went through (nil if none)
local function pickTarget(fromCenter, head)
	local function good(hit, pts, jumps)
		if not (hit and grabbable(hit.Instance)) then return false end
		if firstHop(pts, jumps) then
			local len = 0
			for i = 1, #pts - 1 do
				if not jumps[i] then len += (pts[i + 1] - pts[i]).Magnitude end
			end
			return len < GRAB_RANGE_VIA
		end
		return (hit.Position - head.Position).Magnitude < GRAB_RANGE
	end
	local hit, pts, jumps = aimTrace(nil, nil, fromCenter)
	if good(hit, pts, jumps) then return hit.Instance, hit.Position, firstHop(pts, jumps) end
	if fromCenter then
		hit, pts, jumps = aimTrace(nil, 1.5, true) -- forgiving aim for touch
		if good(hit, pts, jumps) then return hit.Instance, hit.Position, firstHop(pts, jumps) end
	end
	return nil
end

local function ggVisible(on)
	if not gun then return end
	for _, p in ipairs(gun.gg) do
		p.Transparency = on and 0 or 1
		if on then pcall(function() p.Color = COLORS[lastKey].edge end) end
	end
end

local function destroyGrabFX()
	if not grabFX then return end
	for _, o in ipairs(grabFX.objs) do pcall(function() o:Destroy() end) end
	grabFX = nil
end

-- three energy strands, one from each prong of the gun, that converge on the held object
local function buildGrabFX(ball)
	destroyGrabFX()
	if not (gun and gun.gg) then return end
	local key = lastKey
	local col = COLORS[key]
	local objs, beams = {}, {}

	local endAtt = Instance.new("Attachment")
	endAtt.Name = "GrabEnd"
	endAtt.Parent = ball
	objs[#objs + 1] = endAtt
	pulse(makeEmitter("Flash2", key, endAtt, 0.6), 99999)
	pulse(makeEmitter("Flash", key, endAtt, 0.5), 99999)

	for i = 1, 3 do
		local prong = gun.gg[3 + i]
		if prong and prong.Parent then
			local a0 = Instance.new("Attachment")
			a0.Name = "GrabStart"
			a0.Parent = prong
			objs[#objs + 1] = a0

			local b = Instance.new("Beam")
			b.Name = "GrabBeam" .. i
			b.Attachment0 = a0
			b.Attachment1 = endAtt
			b.Texture = GRAB_TEX
			b.TextureMode = Enum.TextureMode.Wrap
			b.TextureLength = 3
			b.TextureSpeed = -3
			b.Color = ColorSequence.new(col.edge, Color3.new(1, 1, 1))
			b.Transparency = NumberSequence.new({ K(0, 0.1), K(0.5, 0.25), K(1, 0.05) })
			b.LightEmission = 1
			b.LightInfluence = 0
			b.Width0 = 0.12
			b.Width1 = 0.5
			b.Segments = 30
			b.FaceCamera = true
			b.Parent = prong
			objs[#objs + 1] = b
			beams[#beams + 1] = { beam = b, phase = i * 2.1 }
		end
	end
	grabFX = { objs = objs, beams = beams, t0 = os.clock() }
end

local function animateGrabFX()
	if not grabFX then return end
	local t = os.clock() - grabFX.t0
	for _, s in ipairs(grabFX.beams) do
		local w = math.sin(t * 5 + s.phase)
		pcall(function()
			s.beam.CurveSize0 = w * 1.2
			s.beam.CurveSize1 = -w * 1.2
			s.beam.Width1 = 0.5 + 0.08 * math.sin(t * 9 + s.phase)
		end)
	end
end

releaseGrab = function()
	holding = false
	if dragger then dragger:Destroy() dragger = nil end
	destroyGrabFX()
	pcall(function() mouse.TargetFilter = nil end)
	if grabHum then
		local g = grabHum
		grabHum = nil
		pcall(function()
			g.hum.PlatformStand = g.ps
			if not g.ps then g.hum:ChangeState(Enum.HumanoidStateType.GettingUp) end
		end)
	end
	if gun and gun.grav then gun.grav:Stop() end
	ggVisible(false)
	setGrabTitle()
	if hud then hud() end
end

startGrab = function(fromCenter)
	if holding then return end
	local char = lp.Character
	local head = char and char:FindFirstChild("Head")
	if not head then return end
	local target, hitPos, hop0 = pickTarget(fromCenter, head)
	if not target then return end

	holding = true
	claimNetwork()
	if gun then gun.grav:Play() end
	ggVisible(true)
	muzzleBurst(lastKey)

	-- NPCs: stop their balance / get-up logic from fighting the drag
	local hum = humanoidOf(target)
	if hum then
		grabHum = { hum = hum, ps = hum.PlatformStand }
		pcall(function() hum.PlatformStand = true end)
		pcall(function() hum:ChangeState(Enum.HumanoidStateType.Physics) end)
	end

	local mass = 1
	pcall(function() mass = math.max(target.AssemblyMass, 1) end)
	local force = math.max(40000, mass * workspace.Gravity * 6)
	local torque = math.max(3000, mass * 300)

	local ball = Instance.new("Part")
	ball.Name = "DragBall"
	ball.Transparency = 1
	ball.CanCollide = false
	ball.CanQuery = false
	ball.CanTouch = false
	ball.Size = Vector3.new(.2, .2, .2)
	ball.Shape = Enum.PartType.Ball
	ball.CFrame = CFrame.new(hitPos)
	ball.Parent = workspace
	dragger = ball
	pcall(function() mouse.TargetFilter = target end)
	setGrabTitle()

	local weld = Instance.new("ManualWeld", ball)
	weld.C0 = ball.CFrame:Inverse() * target.CFrame
	weld.Part0 = ball
	weld.Part1 = target

	local mover = Instance.new("BodyPosition")
	mover.Name = "Mover"
	mover.MaxForce = Vector3.new(force, force, force)
	mover.P = 40000
	mover.D = 1000
	mover.Position = ball.Position
	mover.Parent = ball
	local rot = Instance.new("BodyGyro")
	rot.Name = "RotMover"
	rot.MaxTorque = Vector3.new(torque, torque, torque)
	rot.P = 3000
	rot.D = 500
	rot.CFrame = C().CFrame
	rot.Parent = ball

	buildGrabFX(ball)
	hud()

	-- through-portal grabbing. side 0 = the object is on your side, 1 = it is on the far side of the pair.
	-- When the object and where you want it are on different sides, it is pulled into the right portal first
	-- (the portal then swaps it over) and carried on from there.
	local side = hop0 and 1 or 0
	local pair = hop0
	local seenTP = 0
	do
		local rec0 = passThrough.lastTP[target.AssemblyRootPart or target]
		if rec0 then seenTP = rec0.t end
	end

	task.spawn(function()
		local lastClaim = os.clock()
		while dragger == ball and ball.Parent do
			local h = lp.Character and lp.Character:FindFirstChild("Head")
			if not h or not target.Parent then break end
			local cam = C()

			-- it went through a portal since last frame: it is on the other side now
			local rec = passThrough.lastTP[target.AssemblyRootPart or target]
			if rec and rec.t ~= seenTP then
				seenTP = rec.t
				side = 1 - side
				pair = pair or { P = rec.P, Q = rec.Q }
			end
			if pair and (portals[pair.P.key] ~= pair.P or portals[pair.Q.key] ~= pair.Q) then
				pair = nil
				side = 0
			end

			local hitR, pts, jumps, _, acc = aimTrace(target, nil, fromCenter)
			local hop = pts and firstHop(pts, jumps)
			if hop then pair = hop end
			local goal, rotCF = nil, cam.CFrame
			if hop then
				local mp, done = pathPointAt(pts, jumps, (cam.CFrame.Position - h.Position).Magnitude + 10)
				if done % 2 == side then
					goal = mp
					if side == 1 then rotCF = acc * cam.CFrame end
				else
					local R = (side == 1) and hop.Q or hop.P
					goal = R.part.Position - R.part.CFrame.LookVector * 1.5
				end
			elseif side == 1 and pair then
				goal = pair.Q.part.Position - pair.Q.part.CFrame.LookVector * 1.5
			end
			if not goal then
				local aim = (hitR and hitR.Position) or (pts and pts[#pts]) or (cam.CFrame.Position + cam.CFrame.LookVector * 100)
				if (aim - h.Position).Magnitude < 0.1 then aim = h.Position + cam.CFrame.LookVector end
				local cf = CFrame.new(h.Position, aim)
				goal = (cf + cf.LookVector * 10).Position
			end
			mover.Position = goal
			rot.CFrame = rotCF
			animateGrabFX()
			if os.clock() - lastClaim > 0.5 then
				lastClaim = os.clock()
				claimNetwork()
			end
			task.wait()
		end
		if dragger == ball then releaseGrab() end
	end)
end

local function noCollide(t)
	for _, d in ipairs(t:GetDescendants()) do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
		end
	end
end

local function buildTool(rig)
	local t = Instance.new("Tool")
	local handle = Instance.new("Part")
	handle.CanCollide = false
	t.TextureId = "rbxassetid://13684639970"
	t.CanBeDropped = false
	local mesh = Instance.new("SpecialMesh", handle)
	mesh.MeshId = "rbxassetid://10017565642"
	mesh.TextureId = "rbxassetid://10017566144"
	mesh.Scale = Vector3.new(0.2, 0.2, 0.2)

	local function neon(p, shape, pos, size, brick)
		p.Shape = shape
		p.Position = pos
		p.Size = size
		p.Material = Enum.Material.Neon
		p.BrickColor = BrickColor.new(brick)
		p.CanCollide = false
	end

	local cylinder1 = Instance.new("Part", handle)
	cylinder1.Shape = Enum.PartType.Cylinder
	cylinder1.Orientation = Vector3.new(0, 90, 0)
	cylinder1.Position = Vector3.new(0, -0.1, 0)
	cylinder1.Size = Vector3.new(2, .5, .5)
	cylinder1.Material = Enum.Material.SmoothPlastic
	cylinder1.Color = Color3.fromRGB(50, 50, 50)
	cylinder1.CanCollide = false
	local cylinder2 = Instance.new("Part", handle)
	cylinder2.Shape = Enum.PartType.Cylinder
	cylinder2.Position = Vector3.new(0, 0, 0.88)
	cylinder2.Orientation = Vector3.new(0, 0, -90)
	cylinder2.Size = Vector3.new(1, .2, .2)
	cylinder2.Material = Enum.Material.Neon
	cylinder2.BrickColor = BrickColor.new("Really black")
	cylinder2.CanCollide = false

	local GGblock1 = Instance.new("Part", handle)
	GGblock1.BrickColor = BrickColor.new("Pastel Blue")
	GGblock1.Material = Enum.Material.Neon
	GGblock1.Position = Vector3.new(0.025, 0.355, -2.277)
	GGblock1.Size = Vector3.new(0.05, 0.743, 0.05)
	GGblock1.CanCollide = false
	local GGblock2 = Instance.new("Part", handle)
	GGblock2.BrickColor = BrickColor.new("Pastel Blue")
	GGblock2.Material = Enum.Material.Neon
	GGblock2.Position = Vector3.new(-0.433, -0.377, -2.26)
	GGblock2.Orientation = Vector3.new(39.204, -86.193, -4.388)
	GGblock2.Size = Vector3.new(0.05, 0.05, 1.222)
	GGblock2.CanCollide = false
	local GGblock3 = Instance.new("Part", handle)
	GGblock3.BrickColor = BrickColor.new("Pastel Blue")
	GGblock3.Material = Enum.Material.Neon
	GGblock3.Position = Vector3.new(0.486, -0.37, -2.258)
	GGblock3.Orientation = Vector3.new(37.547, 86.861, 176.758)
	GGblock3.Size = Vector3.new(0.05, 0.05, 1.222)
	GGblock3.CanCollide = false
	local GGBall1 = Instance.new("Part", handle)
	GGBall1.Shape = Enum.PartType.Ball
	GGBall1.Material = Enum.Material.Neon
	GGBall1.BrickColor = BrickColor.new("Pastel Blue")
	GGBall1.Size = Vector3.new(0.224, 0.224, 0.224)
	GGBall1.Position = Vector3.new(0.051, 0.699, -2.306)
	GGBall1.CanCollide = false
	local GGBall2 = Instance.new("Part", handle)
	GGBall2.Shape = Enum.PartType.Ball
	GGBall2.Material = Enum.Material.Neon
	GGBall2.BrickColor = BrickColor.new("Pastel Blue")
	GGBall2.Size = Vector3.new(0.224, 0.224, 0.224)
	GGBall2.Position = Vector3.new(-0.93, -0.765, -2.23)
	GGBall2.CanCollide = false
	local GGBall3 = Instance.new("Part", handle)
	GGBall3.Shape = Enum.PartType.Ball
	GGBall3.Material = Enum.Material.Neon
	GGBall3.BrickColor = BrickColor.new("Pastel Blue")
	GGBall3.Size = Vector3.new(0.224, 0.224, 0.224)
	GGBall3.Position = Vector3.new(0.931, -0.743, -2.23)
	GGBall3.CanCollide = false

	local gg = { GGblock1, GGblock2, GGblock3, GGBall1, GGBall2, GGBall3 }
	local weldList = { cylinder2, cylinder1, GGblock1, GGblock2, GGblock3, GGBall1, GGBall2, GGBall3 }
	for _, p in ipairs(weldList) do
		local w = Instance.new("WeldConstraint", t)
		w.Part0 = handle
		w.Part1 = p
	end
	for _, p in ipairs(gg) do p.Transparency = 1 end

	local grav = Instance.new("Sound", handle)
	grav.Looped = true
	grav.SoundId = SND_GRAVITY

	handle.Name = "Handle"
	handle.Color = Color3.fromRGB(255, 255, 255)
	handle.Size = Vector3.new(1.1, 1.1, 2.8)
	handle.Material = Enum.Material.SmoothPlastic
	handle.Parent = t
	t.Name = "Portal Gun"
	t.Grip = CFrame.new(-0.0499999896, -0.5, 0.25, 1, 0, 0, 0, 1, 0, 0, 0, 1)

	local light = Instance.new("SpotLight", handle)
	light.Angle = 45
	light.Brightness = 2
	light.Range = 60
	light.Enabled = false
	local click = Instance.new("Sound", handle)
	click.SoundId = SND_CLICK

	local muzzle = Instance.new("Attachment")
	muzzle.Name = "Muzzle"
	muzzle.Position = Vector3.new(0, -0.1, -2.3)
	muzzle.Parent = handle

	local me = { handle = handle, cyl1 = cylinder1, cyl2 = cylinder2, gg = gg, light = light, click = click, grav = grav, muzzle = muzzle }
	gun = gun or me

	t.Equipped:Connect(function()
		gun = me
		equipped = true
		noCollide(t)
		task.delay(0.5, function() noCollide(t) end)
		bindButtons()
		hud()
	end)
	t.Unequipped:Connect(function()
		if gun ~= me then return end
		equipped = false
		unbindButtons()
		releaseGrab()
		hud()
	end)
	t.AncestryChanged:Connect(function()
		if not t.Parent and gun == me then
			equipped = false
			unbindButtons()
			releaseGrab()
			hud()
		end
	end)
	return t
end

local function giveTool()
	local bp = lp:WaitForChild("Backpack")
	for _, t in ipairs(tools) do pcall(function() t:Destroy() end) end
	tools = {}
	gun = nil
	equipped = false
	unbindButtons()
	local hum = lp.Character and lp.Character:FindFirstChildOfClass("Humanoid")
	for i = 1, GUN_COUNT do
		local t = buildTool(hum and hum.RigType or Enum.HumanoidRigType.R6)
		if INST > 1 or i > 1 then t.Name = "Portal Gun " .. INST .. (i > 1 and ("-" .. i) or "") end
		t.Parent = bp
		tools[#tools + 1] = t
	end
	tool = tools[1]
	if hum then
		hum.Died:Connect(function()
			releaseGrab()  -- portals stay when you die
			for _, t in ipairs(tools) do pcall(function() t:Destroy() end) end
		end)
	end
	hud()
end

do
	local function gunOff()
		for _, t in ipairs(tools) do
			if t.Parent then
				for _, d in ipairs(t:GetDescendants()) do
					if d:IsA("BasePart") then
						if d.CanCollide then d.CanCollide = false end
						if d.CanTouch then d.CanTouch = false end
						if d.CanQuery then d.CanQuery = false end
						if not d.Massless then d.Massless = true end
					end
				end
			end
		end
	end
	local okS, pre = pcall(function() return RunService.PreSimulation end)
	track((okS and pre or RunService.Stepped):Connect(gunOff))
	track(RunService.Heartbeat:Connect(gunOff))
end

track(lp.CharacterRemoving:Connect(function()
	unbindButtons()
	releaseGrab()
end))

track(lp.CharacterAdded:Connect(function()
	releaseGrab()
	task.wait(0.6)
	giveTool()
end))
giveTool()

task.spawn(function()
	local StarterGui = game:GetService("StarterGui")
	local icon
	local done = false
	task.spawn(function()
		pcall(function()
			local id = Players:GetUserIdFromNameAsync("DuaKNo")
			icon = Players:GetUserThumbnailAsync(id, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
		end)
		done = true
	end)
	local t0 = os.clock()
	while not done and os.clock() - t0 < 3 do task.wait(0.05) end
	local function notify(title, text, img)
		for _ = 1, 10 do
			if pcall(function()
				StarterGui:SetCore("SendNotification", { Title = title, Text = text, Icon = img, Duration = 3 })
			end) then return end
			task.wait(0.2)
		end
	end
	task.spawn(notify, "Portal Gun", "Mobile version by DuaKNo", icon)
	task.spawn(notify, "Portal Gun", "Join Discord server for more\ndiscord.gg/empgqd5qpq")
end)

-- ===== PORTAL RENDERER (from the second script): real clones cut to the portal cone =====
local function setupPortalWindows()
local Lighting = game:GetService("Lighting")
local player = lp
local camera = workspace.CurrentCamera
local mine = {}
local function on(signal, fn) local c = signal:Connect(fn) table.insert(mine, c) return c end
local function ours(d)
	if d:IsDescendantOf(fxFolder) then return true end
	local top = d
	while top and top.Parent ~= workspace do top = top.Parent end
	return top ~= nil and (top.Name == "PortalLocal" or top.Name == "PortalGunGhosts" or top == fxFolder)
end
local function keepLight(d)
	return d:IsDescendantOf(fxFolder) or d:FindFirstAncestorOfClass("Tool") ~= nil
end
local saved = {}
for _, k in {"GlobalShadows", "Brightness", "EnvironmentDiffuseScale", "EnvironmentSpecularScale", "ColorShift_Top",
	"ColorShift_Bottom", "FogEnd", "Ambient", "OutdoorAmbient", "ExposureCompensation"} do saved[k] = Lighting[k] end

local DEPTH = 1       -- portals seen inside portals (2 = on, but much slower)
local SIDES = 12      -- roundness
local RANGE = 120 -- only parts this close to a portal are touched; math.huge = everything
local CUT_BIG = true  -- false = never cut, hide big walls/floors whole too
local RATE = 1 / 30 -- least seconds between rebuilds
local FLIP = CFrame.Angles(0, math.pi, 0)
-- flat lighting: no shadows, sun shading, lights or effects (only on your screen)
local FLAT = {GlobalShadows = false, Brightness = 0, EnvironmentDiffuseScale = 0, EnvironmentSpecularScale = 0,
	ColorShift_Top = Color3.new(), ColorShift_Bottom = Color3.new(), FogEnd = 1e6}
for prop, value in FLAT do
	Lighting[prop] = value
	on(Lighting:GetPropertyChangedSignal(prop), function() Lighting[prop] = value end)
end
local function flatten(d)
	if d:IsA("Light") and keepLight(d) then return end -- gun flashlight and portal effects stay
	if d.Name ~= "PortalColor" and (d:IsA("Light") or d:IsA("PostEffect")) then
		d.Enabled = false
		on(d:GetPropertyChangedSignal("Enabled"), function() if d.Enabled then d.Enabled = false end end)
	elseif d:IsA("Atmosphere") then
		d.Density, d.Haze, d.Glare = 0, 0, 0
	end
end
for _, root in {workspace, Lighting, camera} do
	for _, d in root:GetDescendants() do flatten(d) end
	on(root.DescendantAdded, flatten)
end

local vivid = Instance.new("ColorCorrectionEffect")
vivid.Name, vivid.Saturation, vivid.Contrast = "PortalColor", 0.3, 0.05
vivid.Parent = Lighting
local function daylight()
	local day = math.clamp(math.sin((Lighting.ClockTime - 6) / 12 * math.pi) * 1.5, 0, 1)
	local color = Color3.fromRGB(75, 80, 110):Lerp(Color3.fromRGB(225, 222, 215), day)
	Lighting.Ambient, Lighting.OutdoorAmbient = color, color
	Lighting.ExposureCompensation = 0.25 * day
end
on(Lighting:GetPropertyChangedSignal("ClockTime"), daylight)
daylight()
local folder = Instance.new("Folder")
folder.Name = "PortalLocal"
folder.Parent = workspace

local function passive(p)
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
end
local function cloneOf(obj)
	local was = obj.Archivable
	obj.Archivable = true
	local c = obj:Clone()
	obj.Archivable = was
	return c
end
local function shadowOf(p)
	local s = p:GetAttribute("Shadow")
	if s == nil then return p.CastShadow end
	return s
end
local gunPortals = portals

local RADIUS = PH / 2
local WIDE = PW / PH
local portals, surface = {}, {A = true, B = true}
local function wideOf() return WIDE end
local hidden = {}
local function showDisc(P, show)
	if not (P.part and P.part.Parent) then return end
	P.part.Transparency = show and 0 or 1
	P.inner.Transparency = show and 0 or 1
	local hl = P.part:FindFirstChildOfClass("Highlight")
	if hl then hl.Enabled = show end
end
local function syncPortals()
	local b, y = gunPortals.blue, gunPortals.yellow
	portals.A = b and b.part.CFrame or nil
	portals.B = y and y.part.CFrame or nil
	local linked = b ~= nil and y ~= nil
	for _, P in {b, y} do
		if linked then hidden[P] = true showDisc(P, false)
		elseif hidden[P] then hidden[P] = nil showDisc(P, true) end
	end
end

-- sling ring sparks
local rings = {}
local TAU = math.pi * 2
local rng = Random.new()
local function gradient(a, b, c)
	return ColorSequence.new({ColorSequenceKeypoint.new(0, a), ColorSequenceKeypoint.new(0.35, b), ColorSequenceKeypoint.new(1, c)})
end
local HOT = gradient(Color3.fromRGB(255, 245, 200), Color3.fromRGB(255, 150, 25), Color3.fromRGB(170, 40, 0))

local function makeRing(bare)
	local part = Instance.new("Part")
	passive(part)
	part.Transparency = 1
	part.Size = Vector3.one

	local atts = {} -- sparks slung off the spinning edge
	for i = 1, bare and 0 or 8 do
		local a = Instance.new("Attachment", part)
		local e = Instance.new("ParticleEmitter")
		e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		e.Color = HOT
		e.LightEmission, e.LightInfluence, e.Brightness, e.Rate = 1, 0, 10, 30
		e.Size = NumberSequence.new(0.45, 0)
		e.Lifetime = NumberRange.new(0.2, 0.8)
		e.Speed = NumberRange.new(14, 32)
		e.SpreadAngle = Vector2.new(9, 9)
		e.Acceleration = Vector3.new(0, -45, 0)
		e.Drag = 1.5
		e.Squash = NumberSequence.new(3)
		e.Orientation = Enum.ParticleOrientation.VelocityParallel
		e.Parent = a
		atts[i] = a
	end

	local streaks = {} -- overlapping arcs that make the thick swirling band
	for i = 1, 16 do
		local head, tail = Instance.new("Attachment", part), Instance.new("Attachment", part)
		local beam = Instance.new("Beam")
		beam.Attachment0, beam.Attachment1 = head, tail
		beam.Color = HOT
		beam.LightEmission, beam.LightInfluence, beam.Brightness = 1, 0, 7
		beam.Width0, beam.Width1 = rng:NextNumber(0.08, 0.22), 0
		beam.Transparency = NumberSequence.new(0, 0.8)
		beam.FaceCamera = true
		beam.Parent = part
		streaks[i] = {beam = beam, head = head, tail = tail, start = rng:NextNumber(0, TAU), speed = rng:NextNumber(4, 9),
			length = rng:NextNumber(0.15, 0.45), r = rng:NextNumber(-0.25, 0.35), flare = rng:NextNumber(-0.1, 0.45)}
	end

	local rim = {} -- unbroken glowing circle
	for i = 1, 24 do
		local head, tail = Instance.new("Attachment", part), Instance.new("Attachment", part)
		local beam = Instance.new("Beam")
		beam.Attachment0, beam.Attachment1 = head, tail
		beam.Color = ColorSequence.new(Color3.fromRGB(255, 165, 45))
		beam.LightEmission, beam.LightInfluence, beam.Brightness = 1, 0, 6
		beam.Width0, beam.Width1 = 0.35, 0.35
		beam.Transparency = NumberSequence.new(0)
		beam.FaceCamera = true
		beam.Parent = part
		rim[i] = {beam = beam, head = head, tail = tail}
	end

	part.Parent = folder
	return {rim = rim, part = part, atts = atts, streaks = streaks, open = 0, radius = 0}
end

local BLUE = ColorSequence.new(Color3.fromRGB(0, 120, 230))
local ORANGE = ColorSequence.new(Color3.fromRGB(240, 120, 0))
local function tint(ring, key)
	local color = HOT
	if surface[key] then color = key == "A" and BLUE or ORANGE end
	if ring.color == color then return end
	ring.color = color
	for _, d in ring.part:GetDescendants() do
		if d:IsA("Beam") or d:IsA("ParticleEmitter") then d.Color = color end
	end
	local gun = surface[key] ~= nil
	for _, d in ring.part:GetDescendants() do
		if d:IsA("ParticleEmitter") then d.Transparency = NumberSequence.new(gun and 1 or 0) end
	end
	for _, seg in ring.streaks do
		seg.beam.Transparency = gun and NumberSequence.new(1) or NumberSequence.new(0, 0.8)
	end
	for _, seg in ring.rim do
		local beam = seg.beam
		beam.LightEmission, beam.Brightness = gun and 0 or 1, gun and 1 or 6
		beam.Width0, beam.Width1 = 0.35, 0.35
	end
end
local function onCircle(t, r)
	return Vector3.new(math.cos(t) * r, math.sin(t) * r, 0)
end
local function trim(w, p, q) -- the piece of a line that is inside a window
	for _, plane in w.planes do
		local dp, dq = (p - plane[2]):Dot(plane[1]), (q - plane[2]):Dot(plane[1])
		if dp < 0 and dq < 0 then return nil end
		if dp < 0 then p = p:Lerp(q, dp / (dp - dq))
		elseif dq < 0 then q = q:Lerp(p, dq / (dq - dp)) end
	end
	return p, q
end
local function lay(seg, p, q, cf, parent)
	if parent then
		local a, b = trim(parent, cf * p, cf * q)
		seg.beam.Enabled = a ~= nil
		if not a then return end
		p, q = cf:PointToObjectSpace(a), cf:PointToObjectSpace(b)
	end
	seg.head.Position, seg.tail.Position = p, q
end
local function updateRing(ring, cf, dt, parent)
	if ring.cf ~= cf then
		ring.cf, ring.open = cf, 0
		for _, d in ring.part:GetDescendants() do
			if d:IsA("ParticleEmitter") then d:Emit(12) end -- opening burst
		end
	end
	ring.open = math.min(1, ring.open + dt * 1.5)
	ring.radius = RADIUS * (1 - (1 - ring.open) ^ 3)
	ring.part.CFrame = cf
	local now = os.clock()
	local oval = Vector3.new(ring.wide or 1, 1, 1)
	for i, a in ring.atts do
		local t = now * 4 + i / #ring.atts * TAU
		local radial = onCircle(t, 1)
		local tangent = Vector3.new(-radial.Y, radial.X, 0)
		local fling = tangent
		a.CFrame = CFrame.fromMatrix(radial * ring.radius, fling:Cross(Vector3.zAxis), fling)
		a.Position = radial * ring.radius * oval
	end
	for i, seg in ring.rim do
		local step = TAU / #ring.rim
		lay(seg, onCircle((i - 1) * step, ring.radius) * oval, onCircle(i * step, ring.radius) * oval, cf, parent)
	end
	for _, s in ring.streaks do
		local t = s.start + now * s.speed
		local flare = surface[ring.key] and s.flare * 0.3 or s.flare
		lay(s, onCircle(t, ring.radius + s.r + flare) * oval, onCircle(t - s.length, ring.radius + s.r) * oval, cf, parent)
	end
end

-- hiding originals
local function isEffect(c)
	return c:IsA("SurfaceGui") or c:IsA("BillboardGui") or c:IsA("ParticleEmitter") or c:IsA("Beam")
		or c:IsA("Trail") or c:IsA("Fire") or c:IsA("Smoke") or c:IsA("Sparkles")
end
local function setHidden(part, hidden)
	if not hidden and not part:GetAttribute("Hid") then return end
	local was = part:GetAttribute("Hid")
	part:SetAttribute("Hid", hidden)
	part.LocalTransparencyModifier = hidden and 1 or 0
	if hidden then
		if part:GetAttribute("Shadow") == nil then part:SetAttribute("Shadow", part.CastShadow) end
		part.CastShadow = false
	elseif part:GetAttribute("Shadow") ~= nil then
		part.CastShadow = part:GetAttribute("Shadow")
	end
	if was == hidden then return end -- decals and effects already set
	for _, c in part:GetDescendants() do
		if c:IsA("Decal") then
			if c:GetAttribute("Shown") == nil then c:SetAttribute("Shown", c.Transparency) end
			c.Transparency = hidden and 1 or c:GetAttribute("Shown")
		elseif isEffect(c) then
			if c:GetAttribute("On") == nil then c:SetAttribute("On", c.Enabled) end
			c.Enabled = not hidden and c:GetAttribute("On")
		end
	end
end

local records = {}
local regather = false
local function newSet() return {meshes = {}} end
local function dropSet(set)
	for _, m in set.meshes do
		m.dead = true
		if m.part then m.part:Destroy() end
		m.em:Destroy()
	end
	if set.whole then set.whole:Destroy() end
end
local function release(src, rec)
	setHidden(src, false)
	local list = {rec.real}
	for _, set in rec.sets do table.insert(list, set) end
	for _, set in list do dropSet(set) end
	records[src] = nil
end
local function isCharacter(obj)
	local m = obj:FindFirstAncestorOfClass("Model")
	while m do
		if m:FindFirstChildOfClass("Humanoid") then return true end
		m = m:FindFirstAncestorOfClass("Model")
	end
	return false
end

-- track every part and humanoid, including CanQuery = false ones
local all, humans = {}, {}
-- meshes can't show surface studs, so swap them for stud Textures, which the portals can cut
local STUD_IMAGES = {
	[Enum.SurfaceType.Studs] = "rbxassetid://2881013914",
	[Enum.SurfaceType.Inlet] = "rbxassetid://2881469226",
	[Enum.SurfaceType.Universal] = "rbxassetid://2881487862",
	[Enum.SurfaceType.Weld] = "rbxassetid://3447813050",
	[Enum.SurfaceType.Glue] = "rbxassetid://3527578761",
}
local function studify(part)
	for _, face in Enum.NormalId:GetEnumItems() do
		local prop = face.Name .. "Surface"
		local image = STUD_IMAGES[part[prop]]
		if image then
			local t = Instance.new("Texture")
			t.Face, t.Texture, t.Transparency = face, image, part.Transparency
			t.StudsPerTileU, t.StudsPerTileV = 2, 4
			t.Parent = part
			part[prop] = Enum.SurfaceType.Smooth
		end
	end
end

local function track(d)
	if ours(d) then return end
	if d:IsA("Part") then studify(d) end
	if d:IsA("BasePart") and not d:IsA("Terrain") then all[d] = true
	elseif d:IsA("Humanoid") then humans[d] = true end
end
for _, d in workspace:GetDescendants() do track(d) end
local function changed(d) -- a part, decal or effect was added or removed
	local part = records[d] and d or d.Parent
	if part and records[part] then
		release(part, records[part])
		regather = true
	end
end
on(workspace.DescendantAdded, function(d)
	track(d)
	if ours(d) then return end
	regather = regather or d:IsA("BasePart")
	if not d:IsA("BasePart") then changed(d) end
end)
on(workspace.DescendantRemoving, function(d)
	all[d], humans[d] = nil, nil
	if not ours(d) then changed(d) end
end)

local function closest(cf, size, point)
	local p, h = cf:PointToObjectSpace(point), size / 2
	return cf * Vector3.new(math.clamp(p.X, -h.X, h.X), math.clamp(p.Y, -h.Y, h.Y), math.clamp(p.Z, -h.Z, h.Z))
end

local function gather(a, b)
	local seen = {}
	for p in all do
		if p.Transparency >= 1 or p:IsDescendantOf(folder) or p:IsDescendantOf(camera) or isCharacter(p) then continue end
		for _, cf in {a, b} do
			if (closest(p.CFrame, p.Size, cf.Position) - cf.Position).Magnitude <= RANGE then
				seen[p] = true
				records[p] = records[p] or {real = newSet(), sets = {}}
				break
			end
		end
	end
	for src, rec in records do
		if not seen[src] then release(src, rec) end
	end
end

local function onScreen(pos, r)
	local rel = camera.CFrame:PointToObjectSpace(pos)
	local v = math.tan(math.rad(camera.FieldOfView / 2))
	local h = v * camera.ViewportSize.X / camera.ViewportSize.Y
	local d = -rel.Z
	return d > -r and math.abs(rel.X) < d * h + r * math.sqrt(1 + h * h) and math.abs(rel.Y) < d * v + r * math.sqrt(1 + v * v)
end

local seenAt, rayAt = {}, {}
local function visible(cf, key)
	if not cf then return false end
	local eye = camera.CFrame.Position
	if surface[key] and cf:PointToObjectSpace(eye).Z > 0 then return false end -- behind the wall
	if not onScreen(cf.Position, RADIUS) then return false end
	local now = os.clock()
	if (eye - cf.Position).Magnitude < RADIUS * 2 then seenAt[key] = now return true end
	if now - (rayAt[key] or 0) < 0.07 then return now - (seenAt[key] or 0) < 0.2 end
	rayAt[key] = now
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = {folder, fxFolder, player.Character, workspace:FindFirstChild("PortalGunGhosts")}
	local wide = wideOf(key)
	for i = 0, 8 do -- centre and eight points round the rim
		local r = i == 0 and 0 or RADIUS * 0.9
		local point = cf * Vector3.new(math.cos(i * math.pi / 4) * r * wide, math.sin(i * math.pi / 4) * r, 0)
		local goal = point + (eye - point).Unit * 0.3
		local blocked = false
		for _ = 1, 4 do -- look past see-through parts
			local hit = workspace:Raycast(eye, goal - eye, params)
			if not hit then break end
			if hit.Instance:IsA("Terrain") or hit.Instance.Transparency < 0.3 then blocked = true break end
			params:AddToFilter(hit.Instance)
		end
		if not blocked then seenAt[key] = now return true end
	end
	return now - (seenAt[key] or 0) < 0.2 -- short grace so it doesn't flicker
end

-- round cone from your eye through a portal
local function makeWindow(here, there, radius, wide)
	local eye = camera.CFrame.Position
	local normal = here.LookVector * ((eye - here.Position):Dot(here.LookVector) >= 0 and 1 or -1)
	local planes = {{-normal, here.Position}}
	local prev = here * Vector3.new(radius * wide, 0, 0)
	for i = 1, SIDES do
		local t = i / SIDES * math.pi * 2
		local v = here * Vector3.new(math.cos(t) * radius * wide, math.sin(t) * radius, 0)
		local n = (prev - eye):Cross(v - eye)
		if n.Magnitude > 1e-6 then
			n = n.Unit
			if n:Dot(here.Position - eye) < 0 then n = -n end
			table.insert(planes, {n, eye})
		end
		prev = v
	end
	return {planes = planes, center = here.Position, normal = normal, eye = eye,
		radius = radius, map = here * FLIP * there:Inverse(), there = there}
end

local function mayTouch(w, pos, r)
	for _, plane in w.planes do
		if (pos - plane[2]):Dot(plane[1]) < -r then return false end
	end
	return true
end
local function pointInside(w, p)
	for _, plane in w.planes do
		if (p - plane[2]):Dot(plane[1]) < 0 then return false end
	end
	return true
end
local function overlaps(w, cf, size)
	if pointInside(w, cf.Position) then return true end
	local toPortal = w.center - w.eye
	for _, d in {1, 5, 12, 25, 45, 80, 150, 300, 600, 1200, 2500, 5000, 10000, 15000} do
		local point = w.eye + toPortal.Unit * (toPortal.Magnitude + d)
		if pointInside(w, closest(cf, size, point)) then return true end
	end
	return false
end
local function half(poly, n, o) -- the part of a polygon on the n side of a plane
	local out = {}
	local a = poly[#poly]
	local da = (a - o):Dot(n)
	for _, b in poly do
		local db = (b - o):Dot(n)
		if (da >= 0) ~= (db >= 0) then table.insert(out, a:Lerp(b, da / (da - db))) end
		if db >= 0 then table.insert(out, b) end
		a, da = b, db
	end
	if #out >= 3 then return out end
	return nil
end
local function clip(poly, w) -- inside the window
	for _, plane in w.planes do
		poly = half(poly, plane[1], plane[2])
		if not poly then return nil end
	end
	return poly
end
local function subtract(poly, w, out) -- outside the window, as non-overlapping pieces
	if not clip(poly, w) then table.insert(out, poly) return end
	for _, plane in w.planes do
		local outside = half(poly, -plane[1], plane[2])
		if outside then table.insert(out, outside) end
		poly = half(poly, plane[1], plane[2])
		if not poly then return end
	end
end

local faceDefs = { -- face, outward, texture right, texture down
	{Enum.NormalId.Front, -Vector3.zAxis, -Vector3.xAxis, -Vector3.yAxis},
	{Enum.NormalId.Back, Vector3.zAxis, Vector3.xAxis, -Vector3.yAxis},
	{Enum.NormalId.Right, Vector3.xAxis, -Vector3.zAxis, -Vector3.yAxis},
	{Enum.NormalId.Left, -Vector3.xAxis, Vector3.zAxis, -Vector3.yAxis},
	{Enum.NormalId.Top, Vector3.yAxis, Vector3.xAxis, Vector3.zAxis},
	{Enum.NormalId.Bottom, -Vector3.yAxis, Vector3.xAxis, -Vector3.zAxis},
}
local function abs(v) return Vector3.new(math.abs(v.X), math.abs(v.Y), math.abs(v.Z)) end
local function faces(cf, size, eye)
	local out = {}
	for index, d in faceDefs do
		local n = cf:VectorToWorldSpace(d[2])
		local c = cf.Position + n * (abs(d[2]):Dot(size) / 2)
		if (eye - c):Dot(n) > 0 then
			local w, h = abs(d[3]):Dot(size), abs(d[4]):Dot(size)
			local U, V = cf:VectorToWorldSpace(d[3]), cf:VectorToWorldSpace(d[4])
			local u, v = U * (w / 2), V * (h / 2)
			table.insert(out, {index = index, def = d, n = n, U = U, V = V, o = c - u - v, w = w, h = h,
				rot = cf.Rotation, poly = {c + u + v, c - u + v, c - u - v, c + u - v}})
		end
	end
	return out
end

-- one generated mesh per part and texture
local AssetService = game:GetService("AssetService")
local warned = false

local function apply(m)
	local part = m.part
	if not m.used then part.Parent = nil return end
	part.CFrame = m.cf + (m.shift or Vector3.zero)
	local image = m.texture ~= "" and m.texture or nil
	if image and m.applied ~= image then
		part.Parent = nil -- textures must be set before the part is in the world
		local ok, err = pcall(function() part.TextureID = image end)
		if not ok then warn("Portal texture failed: " .. tostring(err)) end
		m.applied = image
	end
	if m.overlay then
		local t = m.overlay:GetAttribute("Shown") or m.overlay.Transparency
		part.Material = Enum.Material.SmoothPlastic
		part.Transparency = math.max(t, 0.02) -- above 0 so image alpha is see-through
	end
	if part.Parent ~= folder then part.Parent = folder end
end

local function newMesh(src)
	local ok, em = pcall(AssetService.CreateEditableMesh, AssetService)
	if not ok or not em then
		if not warned then warned = true warn("Portal meshes unavailable (enable Allow Mesh/Image APIs, or out of mesh memory)") end
		return nil
	end
	-- placeholder covering the whole box, so mesh space = part space
	local h = src.Size / 2
	local a, b = em:AddVertex(-h), em:AddVertex(h)
	em:AddTriangle(a, b, em:AddVertex(Vector3.new(h.X, -h.Y, -h.Z)))
	em:AddTriangle(a, b, em:AddVertex(Vector3.new(-h.X, h.Y, h.Z)))
	local m = {em = em}
	task.spawn(function()
		local made, part = pcall(AssetService.CreateMeshPartAsync, AssetService, Content.fromObject(em),
			{CollisionFidelity = Enum.CollisionFidelity.Box})
		if not made then warn(part) return end
		if m.dead then part:Destroy() return end
		passive(part)
		part.CastShadow = shadowOf(src)
		part.Color, part.Material, part.MaterialVariant = src.Color, src.Material, src.MaterialVariant
		part.Transparency, part.Reflectance = src.Transparency, src.Reflectance
		if m.surface then m.surface:Clone().Parent = part end
		part.CFrame = m.cf or src.CFrame
		m.part = part
		if m.used then apply(m) end
	end)
	return m
end

local function addPoly(m, cf, poly, n, uvOf, tint)
	local em = m.em
	if not m.open then
		m.open = true
		for _, id in em:GetFaces() do em:RemoveFace(id) end
	end
	m.cf = cf
	local verts, uvs = {}, {}
	local normal = em:AddNormal(cf:VectorToObjectSpace(n))
	for i, p in poly do
		verts[i] = em:AddVertex(cf:PointToObjectSpace(p - (m.shift or Vector3.zero)))
		uvs[i] = em:AddUV(uvOf(p))
	end
	for i = 2, #poly - 1 do
		local j, k = i, i + 1
		if (poly[j] - poly[1]):Cross(poly[k] - poly[1]):Dot(n) < 0 then j, k = k, j end
		local id = em:AddTriangle(verts[1], verts[j], verts[k])
		em:SetFaceNormals(id, {normal, normal, normal})
		em:SetFaceUVs(id, {uvs[1], uvs[j], uvs[k]})
		if tint then
			local col = em:AddColor(tint, 1)
			em:SetFaceColors(id, {col, col, col})
		end
	end
end

local function meshFor(set, src, key)
	local m = set.meshes[key]
	if not m then
		m = newMesh(src)
		set.meshes[key] = m
	end
	return m
end

local function emit(set, src, f, cf, poly)
	local base = meshFor(set, src, "base") -- plain color and material
	if not base then return false end
	addPoly(base, cf, poly, f.n, function() return Vector2.zero end)

	set.decals = set.decals or {}
	local decals = set.decals[f.index]
	if not decals then -- found once; the set is rebuilt if the part changes
		decals = {}
		for _, c in src:GetChildren() do
			if c:IsA("Decal") and c.Face == f.def[1] then table.insert(decals, c) end
		end
		table.sort(decals, function(x, y) return x.ZIndex < y.ZIndex end)
		set.decals[f.index] = decals
	end
	for layer, c in decals do
		local m = meshFor(set, src, c) -- one see-through layer per decal/texture
		if not m then continue end
		m.texture, m.overlay = c.Texture, c
		local tiled = c:IsA("Texture")
		local lift = f.n * (0.004 * layer)
		m.shift = f.n * (0.05 * layer) -- moves the sort centre, not the picture
		local raised = {}
		for i, p in poly do raised[i] = p + lift end
		addPoly(m, cf, raised, f.n, function(p)
			local rel = p - f.o
			local u, v = rel:Dot(f.U), rel:Dot(f.V)
			if tiled then
				return Vector2.new((u + c.OffsetStudsU) / c.StudsPerTileU, (v + c.OffsetStudsV) / c.StudsPerTileV)
			end
			return Vector2.new(u / f.w, v / f.h)
		end, c.Color3)
	end
	return true
end

-- MeshPart triangles, loaded once per mesh
local MAX_TRIS = 3000
local cache = {}
local function meshData(id, content)
	if id == "" then return nil end
	if cache[id] == nil then
		cache[id] = false -- loading or unavailable
		task.spawn(function()
			local ok, em = pcall(AssetService.CreateEditableMeshAsync, AssetService, content)
			if not ok or not em then warn("Can't cut mesh " .. id .. ": " .. tostring(em)) return end
			local faceIds = em:GetFaces()
			if #faceIds <= MAX_TRIS then
				local tris, lo, hi = {}, Vector3.one * math.huge, Vector3.one * -math.huge
				for _, f in faceIds do
					local v, t = em:GetFaceVertices(f), em:GetFaceUVs(f)
					local tri = {p = {}, uv = {}}
					for i = 1, 3 do
						tri.p[i] = em:GetPosition(v[i])
						tri.uv[i] = t[i] and em:GetUV(t[i]) or Vector2.zero
						lo, hi = lo:Min(tri.p[i]), hi:Max(tri.p[i])
					end
					table.insert(tris, tri)
				end
				cache[id] = {tris = tris, center = (lo + hi) / 2, size = (hi - lo):Max(Vector3.one * 0.001)}
			else
				warn("Mesh too detailed to cut: " .. id)
			end
			em:Destroy()
		end)
	end
	return cache[id] or nil
end

local function worldTris(data, cf, size)
	local scale, out = size / data.size, {}
	for i, tri in data.tris do
		local p = {}
		for k = 1, 3 do p[k] = cf * ((tri.p[k] - data.center) * scale) end
		out[i] = {p = p, uv = tri.uv}
	end
	return out
end

-- triangles for shapes that aren't blocks or MeshParts, built inside a 1x1x1 box
local function shapeData(tris)
	return {tris = tris, center = Vector3.zero, size = Vector3.one}
end
local function addFace(tris, ...) -- a flat face, as a fan of triangles
	local p = {...}
	for i = 2, #p - 1 do
		table.insert(tris, {p = {p[1], p[i], p[i + 1]}, uv = {Vector2.zero, Vector2.zero, Vector2.zero}})
	end
end
local SHAPES = {}
do
	local function v(x, y, z) return Vector3.new(x, y, z) / 2 end
	local lbf, rbf, lbb, rbb = v(-1, -1, -1), v(1, -1, -1), v(-1, -1, 1), v(1, -1, 1)
	local ltf, rtf, ltb, rtb = v(-1, 1, -1), v(1, 1, -1), v(-1, 1, 1), v(1, 1, 1)

	local box = {}
	addFace(box, lbf, rbf, rbb, lbb)
	addFace(box, ltf, ltb, rtb, rtf)
	addFace(box, lbf, ltf, rtf, rbf)
	addFace(box, lbb, rbb, rtb, ltb)
	addFace(box, lbf, lbb, ltb, ltf)
	addFace(box, rbf, rtf, rtb, rbb)
	SHAPES.box = shapeData(box)

	local wedge = {}
	addFace(wedge, lbf, rbf, rbb, lbb)
	addFace(wedge, lbb, rbb, rtb, ltb)
	addFace(wedge, lbf, ltb, rtb, rbf)
	addFace(wedge, lbf, lbb, ltb)
	addFace(wedge, rbf, rtb, rbb)
	SHAPES.wedge = shapeData(wedge)

	local corner = {}
	addFace(corner, lbf, rbf, rbb, lbb)
	addFace(corner, rbf, rtf, rbb)
	addFace(corner, lbf, rtf, rbf)
	addFace(corner, lbb, rbb, rtf)
	addFace(corner, lbf, lbb, rtf)
	SHAPES.corner = shapeData(corner)

	local function cylinder(point) -- point(angle, end) picks the axis
		local tris, low, high = {}, {}, {}
		for i = 1, 10 do
			local a, b = (i - 1) / 10 * math.pi * 2, i / 10 * math.pi * 2
			low[i], high[i] = point(a, -0.5), point(a, 0.5)
			addFace(tris, point(a, -0.5), point(b, -0.5), point(b, 0.5), point(a, 0.5))
		end
		addFace(tris, table.unpack(low))
		addFace(tris, table.unpack(high))
		return shapeData(tris)
	end
	SHAPES.cylinderX = cylinder(function(a, e) return Vector3.new(e, math.cos(a) / 2, math.sin(a) / 2) end)
	SHAPES.cylinderY = cylinder(function(a, e) return Vector3.new(math.cos(a) / 2, e, math.sin(a) / 2) end)

	local ball = {}
	local function point(i, j)
		local a, b = i / 10 * math.pi * 2, j / 6 * math.pi
		return Vector3.new(math.sin(b) * math.cos(a), math.cos(b), math.sin(b) * math.sin(a)) / 2
	end
	for i = 0, 9 do
		for j = 0, 5 do addFace(ball, point(i, j), point(i + 1, j), point(i + 1, j + 1), point(i, j + 1)) end
	end
	SHAPES.ball = shapeData(ball)
end

-- returns (is a plain block, triangles to cut otherwise); neither means it can't be cut
local function geometry(src)
	local mesh = src:FindFirstChildOfClass("SpecialMesh")
	if mesh then
		local k, offset, kind = mesh.Scale, mesh.Offset, mesh.MeshType
		if k.X == 0 or k.Y == 0 or k.Z == 0 then return false, nil end
		if kind == Enum.MeshType.FileMesh then
			local raw = meshData(mesh.MeshId, Content.fromUri(mesh.MeshId))
			return false, raw and {tris = raw.tris, center = -offset / k, size = src.Size / k} or nil
		end
		local shape = SHAPES.box
		if kind == Enum.MeshType.Sphere then shape = SHAPES.ball
		elseif kind == Enum.MeshType.Wedge then shape = SHAPES.wedge
		elseif kind == Enum.MeshType.Cylinder then shape = SHAPES.cylinderX
		elseif kind == Enum.MeshType.Head then
			shape = SHAPES.cylinderY
			local d = k.Y * src.Size.Y
			k = Vector3.new(d / src.Size.X, k.Y, d / src.Size.Z)
		end
		return false, {tris = shape.tris, center = -offset / (src.Size * k), size = Vector3.one / k}
	end
	if src:IsA("MeshPart") then return false, meshData(src.MeshId, src.MeshContent) end
	if src:IsA("WedgePart") then return false, SHAPES.wedge end
	if src:IsA("CornerWedgePart") then return false, SHAPES.corner end
	if src:IsA("Part") or src:IsA("SpawnLocation") or src:IsA("Seat") or src:IsA("VehicleSeat") then
		if not src:IsA("Part") or src.Shape == Enum.PartType.Block then return true, nil end
		if src.Shape == Enum.PartType.Ball then return false, SHAPES.ball end
		if src.Shape == Enum.PartType.Cylinder then return false, SHAPES.cylinderX end
		if src.Shape == Enum.PartType.Wedge then return false, SHAPES.wedge end
		if src.Shape == Enum.PartType.CornerWedge then return false, SHAPES.corner end
	end
	return false, nil -- unions and trusses
end

local function textureOf(src)
	local mesh = src:FindFirstChildOfClass("SpecialMesh")
	if mesh then return mesh.TextureId end
	return src:IsA("MeshPart") and src.TextureID or ""
end

local function tileMesh(set, src, cf, poly, normal)
	local o = cf:VectorToObjectSpace(normal)
	local index, best = 1, -math.huge
	for i, d in faceDefs do
		if o:Dot(d[2]) > best then index, best = i, o:Dot(d[2]) end
	end
	local d = faceDefs[index]
	local U, V = cf:VectorToWorldSpace(d[3]), cf:VectorToWorldSpace(d[4])
	local origin = cf.Position - U * (abs(d[3]):Dot(src.Size) / 2) - V * (abs(d[4]):Dot(src.Size) / 2)
	set.keys = set.keys or {}
	for _, c in src:GetChildren() do
		if not c:IsA("Texture") or c.Face ~= d[1] then continue end
		set.keys[c] = set.keys[c] or {}
		local m = meshFor(set, src, set.keys[c])
		if not m then continue end
		m.texture, m.overlay = c.Texture, c
		local raised = {}
		for i, p in poly do raised[i] = p + normal * 0.004 end
		addPoly(m, cf, raised, normal, function(p)
			local rel = p - origin
			return Vector2.new((rel:Dot(U) + c.OffsetStudsU) / c.StudsPerTileU, (rel:Dot(V) + c.OffsetStudsV) / c.StudsPerTileV)
		end, c.Color3)
	end
end

local function emitTri(set, src, cf, tri, poly)
	local m = set.meshes.mesh
	if not m then
		m = newMesh(src)
		if not m then return false end
		m.texture, m.surface = textureOf(src), src:FindFirstChildOfClass("SurfaceAppearance")
		set.meshes.mesh = m
	end
	local a, b, c = tri.p[1], tri.p[2], tri.p[3]
	local e0, e1 = b - a, c - a
	local cross = e0:Cross(e1)
	if cross.Magnitude < 1e-6 then return true end
	local d00, d01, d11 = e0:Dot(e0), e0:Dot(e1), e1:Dot(e1)
	local den = d00 * d11 - d01 * d01
	if den == 0 then return true end
	addPoly(m, cf, poly, cross.Unit, function(p)
		local e2 = p - a
		local d20, d21 = e2:Dot(e0), e2:Dot(e1)
		local v, w = (d11 * d20 - d01 * d21) / den, (d00 * d21 - d01 * d20) / den
		return tri.uv[1] * (1 - v - w) + tri.uv[2] * v + tri.uv[3] * w
	end)
	tileMesh(set, src, cf, poly, cross.Unit)
	return true
end

local function finish(set)
	for _, m in set.meshes do
		m.used = m.open == true
		m.open = false
		if m.used then m.em:RemoveUnused() end
		if m.part then apply(m) end
	end
end

local function showWhole(set, src, cf)
	local p = set.whole
	if not cf then
		if p and p.Parent then p.Parent = nil end
		return
	end
	if not p then
		p = cloneOf(src)
		for _, c in p:GetDescendants() do
			if c:IsA("Decal") then
				c.Transparency = c:GetAttribute("Shown") or c.Transparency
			elseif isEffect(c) then
				local on = c:GetAttribute("On")
				if on ~= nil then c.Enabled = on end
			elseif c:IsA("BasePart") or c:IsA("LuaSourceContainer") or c:IsA("Sound") or c:IsA("Light")
				or c:IsA("JointInstance") or c:IsA("WeldConstraint") or c:IsA("ProximityPrompt") or c:IsA("ClickDetector") then
				c:Destroy()
			end
		end
		passive(p)
		p.CastShadow = shadowOf(src)
		p.LocalTransparencyModifier = 0
		set.whole = p
	end
	p.CFrame = cf
	if p.Parent ~= folder then p.Parent = folder end
end

local function allInside(w, cf, size)
	local h = size / 2
	for x = -1, 1, 2 do
		for y = -1, 1, 2 do
			for z = -1, 1, 2 do
				if not pointInside(w, cf * Vector3.new(h.X * x, h.Y * y, h.Z * z)) then return false end
			end
		end
	end
	return true
end

-- windows seen inside windows: each level keeps all the planes before it
local function makeChain(here, there, radius, wide)
	local list = {makeWindow(here, there, radius, wide)}
	list[1].disk = here
	local M = list[1].map
	for k = 2, DEPTH do
		local prev = list[k - 1]
		local disk = M * prev.disk
		if disk:PointToObjectSpace(camera.CFrame.Position).Z >= 0 then break end -- only when its front faces you
		if (disk.Position - prev.center):Dot(prev.normal) > -0.5 or not mayTouch(prev, disk.Position, radius) then break end
		local w = makeWindow(disk, there, radius, wide)
		for _, plane in prev.planes do table.insert(w.planes, plane) end
		w.map, w.disk = M * prev.map, disk
		list[k] = w
	end
	return list
end

local function ready(set)
	for _, m in set.meshes do
		if m.open and not m.part then return false end
	end
	return true
end

-- draws src placed at cf, only within `inside` (nil = anywhere) and outside every hole.
-- returns "whole", "none" or "cut"
local function render(set, src, cf, inside, holes, data, block)
	local reach, pos = src.Size.Magnitude / 2, cf.Position
	if inside and not mayTouch(inside, pos, reach) then return "none" end
	local touching = {}
	for _, h in holes do
		if mayTouch(h, pos, reach) then
			if allInside(h, cf, src.Size) then return "none" end
			table.insert(touching, h)
		end
	end
	local entirely = not inside or allInside(inside, cf, src.Size)
	if entirely and #touching == 0 then return "whole" end

	if not (block or data) or (not inside and not CUT_BIG) then -- can't or won't cut
		-- inside a portal nothing may stick out, so hide what can't be sliced
		if inside and not entirely then return "none" end
		for _, h in touching do
			if inside or CUT_BIG then
				if pointInside(h, pos) then return "none" end
			elseif overlaps(h, cf, src.Size) then
				return "none"
			end
		end
		return "whole"
	end

	local shapes = block and faces(cf, src.Size, camera.CFrame.Position) or worldTris(data, cf, src.Size)
	if entirely then
		local hit = false
		for _, shape in shapes do
			for _, h in touching do hit = hit or clip(shape.poly or shape.p, h) ~= nil end
			if hit then break end
		end
		if not hit then return "whole" end
	end
	for _, shape in shapes do
		local first = shape.poly or shape.p
		if inside then first = clip(first, inside) end
		local pieces = {first}
		for _, h in touching do
			local out = {}
			for _, poly in pieces do subtract(poly, h, out) end
			pieces = out
		end
		for _, poly in pieces do
			local ok
			if block then
				ok = emit(set, src, shape, cf, poly)
			else
				ok = emitTri(set, src, cf, shape, poly)
			end
			-- no mesh memory: uncut in the real world, hidden inside a portal so it can't stick out
			if not ok then return inside and "none" or "whole" end
		end
	end
	return "cut"
end

-- can any of a part be seen through the exit portal, or is something in the way?
local BIG = 30 -- walls and floors this long are always drawn
local SAMPLES = {Vector3.zero}
for x = -1, 1 do
	for y = -1, 1 do
		for z = -1, 1 do
			local n = math.abs(x) + math.abs(y) + math.abs(z)
			if n == 1 or n == 3 then table.insert(SAMPLES, Vector3.new(x, y, z) * 0.45) end
		end
	end
end
local function inSight(src, w, cf, rec, id)
	local size = src.Size
	if math.max(size.X, size.Y, size.Z) >= BIG then return true end
	rec.sight = rec.sight or {}
	local last, now = rec.sight[id], os.clock()
	if last and now - last.t < 0.2 then return last.ok end

	local there = w.there
	local eye = w.map:Inverse() * camera.CFrame.Position
	local n = there.LookVector
	local wide = (there == portals.A and wideOf("A")) or (there == portals.B and wideOf("B")) or 1
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = {folder, fxFolder, player.Character, src}
	local tested, ok = 0, false
	for _, sample in SAMPLES do
		local point = cf * (sample * size)
		local dir = point - eye
		local along = dir:Dot(n)
		if math.abs(along) < 1e-3 then continue end
		local t = (there.Position - eye):Dot(n) / along
		if t <= 0 or t >= 1 then continue end
		local start = eye + dir * t
		local q = there:PointToObjectSpace(start)
		if (q.X / (RADIUS * wide)) ^ 2 + (q.Y / RADIUS) ^ 2 > 1.1 then continue end
		tested += 1
		start += dir.Unit * 0.1
		local blocked = false
		for _ = 1, 4 do -- look past see-through parts
			local hit = workspace:Raycast(start, point - start, params)
			if not hit then break end
			if hit.Instance:IsA("Terrain") or hit.Instance.Transparency < 0.3 then blocked = true break end
			params:AddToFilter(hit.Instance)
		end
		if not blocked then ok = true break end
	end
	ok = ok or tested == 0 -- no sample lined up with the portal: draw it to be safe
	rec.sight[id] = {t = now, ok = ok}
	return ok
end

local function updatePart(src, rec, chains, view)
	local cf, reach = src.CFrame, src.Size.Magnitude / 2
	local relevant = false
	for _, chain in chains do
		relevant = relevant or mayTouch(chain[1], cf.Position, reach)
		for _, w in chain do relevant = relevant or mayTouch(w, w.map * cf.Position, reach) end
	end
	if not relevant and not rec.active then return end -- nothing to do for this part
	rec.active = relevant

	-- only slice what you can see, here or through a portal
	local inView = onScreen(cf.Position, reach)
	for _, chain in chains do
		for _, w in chain do inView = inView or onScreen(w.map * cf.Position, reach) end
	end
	-- out of view can be skipped, unless the portals or the part changed since the last slice
	if not inView and rec.view == view and rec.seen == cf then return end
	rec.view, rec.seen = view, cf

	local block, data = geometry(src)

	local holes = {}
	for _, chain in chains do table.insert(holes, chain[1]) end
	local result = render(rec.real, src, cf, nil, holes, data, block)
	-- keep the original until its cut mesh exists, so nothing blinks
	setHidden(src, result == "none" or (result == "cut" and ready(rec.real)))
	finish(rec.real)

	for _, key in {"a", "b"} do
		local chain = chains[key]
		for k = 1, DEPTH do
			local id = key .. k
			local w, set = chain and chain[k], rec.sets[id]
			if w then
				if not set then set = newSet() rec.sets[id] = set end
				local mapped = w.map * cf
				local wanted = onScreen(mapped.Position, reach) and (k > 1 or inSight(src, w, cf, rec, id))
				local state = wanted and render(set, src, mapped, w, {chain[k + 1]}, data, block) or "none"
				finish(set) -- with nothing drawn, this hides the old copy
				local back = (mapped.Position - camera.CFrame.Position).Unit * 0.03 - Vector3.yAxis * 0.03
				showWhole(set, src, state == "whole" and mapped + back or nil) -- never flush with the real one
			elseif set then
				finish(set)
				showWhole(set, src, nil)
			end
		end
	end
end

-- characters (players and NPCs)
local function setLimb(part, hidden)
	part.LocalTransparencyModifier = hidden and 1 or 0
	for _, c in part:GetChildren() do
		if c:IsA("Decal") then c.LocalTransparencyModifier = hidden and 1 or 0 end
	end
end

local ghosts, hiddenLimbs = {}, {}
local function makeGhost(char)
	local model = cloneOf(char)
	local list, effects = {}, {}
	local function pair(original, copy)
		local used = {}
		local others = copy:GetChildren()
		for _, d in original:GetChildren() do
			for i, c in others do
				if not used[i] and c.Name == d.Name and c.ClassName == d.ClassName then
					used[i] = true
					if d:IsA("BasePart") then table.insert(list, {d, c})
					elseif isEffect(d) and not d:IsA("SurfaceGui") then table.insert(effects, {d, c}) end
					pair(d, c)
					break
				end
			end
		end
	end
	pair(char, model)
	local hum = model:FindFirstChildOfClass("Humanoid")
	hum.RequiresNeck, hum.BreakJointsOnDeath = false, false
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	for _, d in model:GetDescendants() do
		if d:IsA("LuaSourceContainer") or d:IsA("JointInstance") or d:IsA("WeldConstraint") or d:IsA("Sound") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			passive(d)
		end
	end
	local g = {model = model, parts = list, effects = effects, char = char, made = os.clock()}
	local function stale(d)
		if d:IsA("BasePart") or d:IsA("Decal") or isEffect(d) or d:IsA("Attachment") or d:IsA("Accessory")
			or d:IsA("Clothing") or d:IsA("DataModelMesh") or d:IsA("SurfaceAppearance") then
			g.stale = true
		end
	end
	g.links = {on(char.DescendantAdded, stale), on(char.DescendantRemoving, stale)}
	return g
end

on(RunService.PreSimulation, function()
	for _, set in ghosts do
		for _, g in set do
			for _, pr in g.parts do pr[2].CanCollide = false end
		end
	end
end)

local said = {} -- newest chat message per user
on(game:GetService("TextChatService").MessageReceived, function(msg)
	if msg.TextSource and msg.Status == Enum.TextChatMessageStatus.Success then
		said[msg.TextSource.UserId] = {text = msg.Text, t = os.clock()}
	end
end)

local TextChatService = game:GetService("TextChatService")
local function makeTag() -- our own name and health bar, drawn where the copy is
	local model = Instance.new("Model")
	local root, head = Instance.new("Part"), Instance.new("Part")
	root.Name, head.Name = "HumanoidRootPart", "Head"
	for _, p in {root, head} do
		p.Size, p.Transparency = Vector3.one, 0.99 -- not fully clear, so the name has something to sit on
		p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow, p.Massless = false, false, false, false, true
		p.Parent = model
	end
	head.Size, head.CanCollide = Vector3.one * 0.05, true
	root.Anchored = true
	local mouth = Instance.new("Part") -- bubbles hang from this, lower than the name
	mouth.Name, mouth.Size, mouth.Transparency, mouth.Anchored = "Bubble", Vector3.one * 0.05, 1, true
	mouth.CanCollide, mouth.CanQuery, mouth.CanTouch, mouth.CastShadow = false, false, false, false
	mouth.Parent = model
	local neck = Instance.new("Motor6D")
	neck.Name, neck.Part0, neck.Part1, neck.Parent = "Neck", root, head, root
	local hum = Instance.new("Humanoid")
	hum.RequiresNeck, hum.BreakJointsOnDeath = false, false
	hum.Parent = model
	model.PrimaryPart = root
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	local gui = Instance.new("BillboardGui")
	gui.Size, gui.StudsOffsetWorldSpace = UDim2.fromOffset(200, 30), Vector3.new(0, 1.7, 0)
	gui.AlwaysOnTop, gui.LightInfluence = true, 0
	local label = Instance.new("TextLabel")
	label.Size, label.BackgroundTransparency = UDim2.new(1, 0, 0, 20), 1
	label.TextSize, label.Font = 16, Enum.Font.GothamMedium
	label.TextColor3, label.TextStrokeTransparency = Color3.new(1, 1, 1), 0.4
	label.Parent = gui
	local bar = Instance.new("Frame")
	bar.AnchorPoint, bar.Position, bar.Size = Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 22), UDim2.fromOffset(70, 6)
	bar.BackgroundColor3, bar.BorderSizePixel = Color3.fromRGB(40, 40, 40), 0
	bar.Parent = gui
	local fill = Instance.new("Frame")
	fill.BackgroundColor3, fill.BorderSizePixel = Color3.fromRGB(80, 220, 90), 0
	fill.Parent = bar
	gui.Parent = root
	return {model = model, root = root, mouth = mouth, gui = gui, label = label, bar = bar, fill = fill}
end

local charactersIdle, lastError = false, nil
local hiddenNames = {} -- humanoid -> the setting to put back
local function updateCharacters(windows)
	local empty = not (windows.a or windows.b)
	if empty and charactersIdle then return end
	charactersIdle = empty
	for _, set in ghosts do
		for hum, g in set do
			if (g.stale and os.clock() - g.made > 0.5) or not humans[hum] or hum.Parent ~= g.char then
				for _, link_ in g.links do link_:Disconnect() end
				g.model:Destroy()
				if g.tag then g.tag.model:Destroy() end
				set[hum] = nil
			end
		end
	end
	for part in hiddenLimbs do
		local model = part:FindFirstAncestorOfClass("Model")
		if not (model and model:FindFirstChildOfClass("Humanoid")) then
			setLimb(part, false)
			hiddenLimbs[part] = nil
		end
	end
	for hum in humans do
		local char = hum.Parent
		if not char or not char:IsA("Model") or ours(char) then continue end
		local root = char:FindFirstChild("HumanoidRootPart")
		if not root then continue end

		-- near a portal the whole body stays visible (no missing arms)
		local touching = false
		for _, cf in {portals.A, portals.B} do
			local p = cf:PointToObjectSpace(root.Position)
			touching = touching or (math.abs(p.Z) < 6 and Vector2.new(p.X, p.Y).Magnitude < RADIUS + 3)
		end
		local top = char:FindFirstChild("Head") or root
		local covered = false
		for _, chain in windows do covered = covered or pointInside(chain[1], top.Position) end
		if covered and not hiddenNames[hum] then
			hiddenNames[hum] = hum.DisplayDistanceType
			hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		elseif not covered and hiddenNames[hum] then
			hum.DisplayDistanceType = hiddenNames[hum]
			hiddenNames[hum] = nil
		end

		local behind = false
		for _, chain in windows do behind = behind or pointInside(chain[1], root.Position) end

		local parts = {} -- listed once per character per frame
		for _, d in char:GetDescendants() do
			if d:IsA("BasePart") then table.insert(parts, d) end
		end

		for _, part in parts do
				local hide = false
				if behind and not touching then
					for _, chain in windows do hide = hide or pointInside(chain[1], part.Position) end
				end
				if hide then
					setLimb(part, true)
					hiddenLimbs[part] = true
				elseif hiddenLimbs[part] then
					setLimb(part, false)
					hiddenLimbs[part] = nil
				end
		end

		for _, key in {"a", "b"} do
			local chain = windows[key]
			for k = 1, DEPTH do
				local id = key .. k
				ghosts[id] = ghosts[id] or {}
				local w, g = chain and chain[k], ghosts[id][hum]
				local rootIn = w and pointInside(w, w.map * root.Position)
				local any = rootIn
				if w and not any then
					for _, part in parts do
						if pointInside(w, w.map * part.Position) then any = true break end
					end
				end
				if any then
					g = g or makeGhost(char)
					ghosts[id][hum] = g
					local nextW = chain[k + 1]
					for _, pr in g.parts do
						local cf = w.map * pr[1].CFrame
						pr[2].CFrame = cf
						pr[2].Transparency = pr[1].Transparency
						local shown = rootIn or pointInside(w, cf.Position)
						if nextW and pointInside(nextW, cf.Position) then shown = false end
						setLimb(pr[2], not shown)
					end
					for _, pr in g.effects do pr[2].Enabled = pr[1].Enabled end -- trails, particles, tags
					local head = char:FindFirstChild("Head")
					local headCopy = g.model:FindFirstChild("Head")
					if head and headCopy then
						local at = w.map * head.Position
						local seen = pointInside(w, at) and not (nextW and pointInside(nextW, at))
						for _, pr in g.effects do
							if pr[2]:IsA("BillboardGui") then pr[2].Enabled, pr[2].AlwaysOnTop = seen and pr[1].Enabled, true end
						end
						g.tag = g.tag or makeTag()
						local tag = g.tag
						local owner = Players:GetPlayerFromCharacter(char)
						local msg = owner and said[owner.UserId]
						local talking = msg ~= nil and os.clock() - msg.t < 15
						local fresh = talking and seen and g.said ~= msg
						tag.root.CFrame = w.map * head.CFrame
						tag.mouth.CFrame = tag.root.CFrame - Vector3.yAxis * 0.3 -- lower this if bubbles sit high
						tag.model.Name = char.Name
						local off = Enum.HumanoidDisplayDistanceType.None
						local mine = char == player.Character
						tag.gui.Enabled = not mine and (hiddenNames[hum] or hum.DisplayDistanceType) ~= off
						tag.gui.MaxDistance = hum.NameDisplayDistance
						tag.label.Text = hum.DisplayName ~= "" and hum.DisplayName or char.Name
						local health = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
						tag.bar.Visible = hum.HealthDisplayType ~= Enum.HumanoidHealthDisplayType.AlwaysOff
							and (health < 1 or hum.HealthDisplayType == Enum.HumanoidHealthDisplayType.AlwaysOn)
						tag.fill.Size = UDim2.fromScale(health, 1)
						tag.model.Parent = seen and folder or nil
						if fresh then -- the copy has to be in the world before it can talk
							g.said = msg
							TextChatService:DisplayBubble(tag.mouth, msg.text)
						end
					end
					if g.model.Parent ~= folder then g.model.Parent = folder end
				elseif g then
					g.model.Parent = nil
					if g.tag then g.tag.model.Parent = nil end
				end
				ghosts[id][hum] = g
			end
		end
	end
end

local function crossing(from, p0, p1, was)
	local a, b = (was or from):PointToObjectSpace(p0), from:PointToObjectSpace(p1)
	if (a.Z < 0) == (b.Z < 0) then return false end
	if a.Z > 0 and ((surface.A and from == portals.A) or (surface.B and from == portals.B)) then return false end
	local x = a:Lerp(b, a.Z / (a.Z - b.Z))
	local wide = (from == portals.A and wideOf("A")) or (from == portals.B and wideOf("B")) or 1
	return Vector2.new(x.X / wide, x.Y).Magnitude < RADIUS
end
local realCamera
RunService:BindToRenderStep("PortalRestore" .. INST, Enum.RenderPriority.Input.Value - 1, function()
	if realCamera then camera.CFrame = realCamera realCamera = nil end
end)
local nextGather, nextDraw, lastEye, lastKey = 0, 0, nil, nil
local lastLook, lastA, lastB
local nextLook = 0
RunService:BindToRenderStep("PortalDraw" .. INST, Enum.RenderPriority.Camera.Value + 1, function(dt)
	syncPortals()
	local a, b = portals.A, portals.B
	local head = player.Character and player.Character:FindFirstChild("Head")
	if head and a and b then
		local from, to, total = head.Position, camera.CFrame.Position, CFrame.identity
		for hop = 1, DEPTH do
			local enter, exit, best = nil, nil, math.huge
			for _, pr in {{a, b}, {b, a}} do
				if crossing(pr[1], from, to) then
					local p0, p1 = pr[1]:PointToObjectSpace(from), pr[1]:PointToObjectSpace(to)
					local t = p0.Z / (p0.Z - p1.Z)
					if t < best then enter, exit, best = pr[1], pr[2], t end
				end
			end
			if not enter then break end
			local T = exit * FLIP * enter:Inverse()
			local hit = T * from:Lerp(to, best)
			to, total = T * to, T * total
			from = hit + (to - hit).Unit * 0.05
		end
		if total ~= CFrame.identity then
			realCamera = camera.CFrame
			camera.CFrame = total * realCamera
		end
	end

	local see = {A = visible(a, "A"), B = visible(b, "B")}
	for key, cf in {a = a, b = b} do
		rings[key] = rings[key] or makeRing()
		rings[key].key, rings[key].wide = key:upper(), wideOf(key:upper())
		if see[key:upper()] then
			updateRing(rings[key], cf, dt)
			tint(rings[key], key:upper())
		end
	end
	for _, key in {"A", "B"} do
		local ring, cf = rings[key:lower()], portals[key]
		if ring then ring.part.Parent = see[key] and (not surface[key] or (a and b)) and folder or nil end
	end
	if not (a and b) then
		for src, rec in records do release(src, rec) end
		pcall(updateCharacters, {})
		for id, ring in rings do
			if #id > 1 then ring.part.Parent = nil end
		end
		return
	end

	local now = os.clock()
	local dirty = false
	if now > nextGather or (regather and now > nextGather - 1.5) then
		regather = false
		nextGather, dirty = now + 2, true
		gather(a, b)
	end

	local seeA, seeB = see.A, see.B
	local windows = {
		a = seeA and makeChain(a, b, rings.a.radius, wideOf("A")) or nil,
		b = seeB and makeChain(b, a, rings.b.radius, wideOf("B")) or nil,
	}
	local ok, err = pcall(updateCharacters, windows)
	if not ok and err ~= lastError then lastError = err warn("Portal characters: " .. tostring(err)) end

	if now > nextLook then nextLook, dirty = now + 0.25, true end -- things in the way can move

	-- rims for the portals seen inside portals
	for _, key in {"a", "b"} do
		for k = 2, DEPTH do
			local id = key .. k
			local w, ring = windows[key] and windows[key][k], rings[id]
			if w then
				ring = ring or makeRing(true)
				rings[id] = ring
				ring.cf, ring.open, ring.part.Parent = w.disk, 1, folder
				ring.key, ring.wide = key:upper(), wideOf(key:upper())
				updateRing(ring, w.disk, 0, windows[key][k - 1])
				tint(ring, key:upper())
			elseif ring then
				ring.part.Parent = nil
			end
		end
	end

	local eye = camera.CFrame.Position
	local key = tostring(a) .. tostring(b) .. tostring(seeA) .. tostring(seeB)
		.. rings.a.radius .. rings.b.radius
	local moved = key ~= lastKey or not lastEye or (eye - lastEye).Magnitude > 0.001
		or camera.CFrame.LookVector:Dot(lastLook) < 0.99999 -- turning changes what's in view
	local jumped = lastEye and (eye - lastEye).Magnitude > 8
	-- anything that moves redraws every frame; only camera movement is rate limited
	local carried = a ~= lastA or b ~= lastB
	lastA, lastB = a, b
	local wait = moved and now < nextDraw and not jumped and not carried
	if moved and not wait then lastEye, lastKey, nextDraw, lastLook = eye, key, now + RATE, camera.CFrame.LookVector end

	for src, rec in records do
		if not src.Parent then
			release(src, rec)
		elseif rec.cf ~= src.CFrame or (not wait and (moved or dirty)) then
			rec.cf = src.CFrame
			updatePart(src, rec, windows, key)
		end
	end
end)

return function()
	pcall(function() RunService:UnbindFromRenderStep("PortalDraw" .. INST) end)
	pcall(function() RunService:UnbindFromRenderStep("PortalRestore" .. INST) end)
	if realCamera then camera.CFrame = realCamera end
	for _, c in mine do c:Disconnect() end
	for src, rec in records do release(src, rec) end
	pcall(updateCharacters, {})
	for _, set in ghosts do for _, g in set do g.model:Destroy() if g.tag then g.tag.model:Destroy() end end end
	for P in hidden do showDisc(P, true) end
	vivid:Destroy()
	folder:Destroy()
	for k, v in saved do Lighting[k] = v end
end
end
local okPW, stopPortalWindows = pcall(setupPortalWindows)
if not okPW then
	warn("[PortalGun] portal windows failed to start: " .. tostring(stopPortalWindows))
	stopPortalWindows = function() end
end

local function cleanupThis()
	pcall(stopTumble)
	for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
	pcall(stopPortalWindows)
	pcall(passThrough.stop)
	unbindButtons()
	clearPortals()
	releaseGrab()
	pcall(function() if r6.rs then r6.rs.C0, r6.ls.C0, r6.nk.C0 = r6.rs0, r6.ls0, r6.nk0 end end)
	pcall(function() gui:Destroy() end)
	pcall(function() fxFolder:Destroy() end)
	for _, t in ipairs(tools) do pcall(function() t:Destroy() end) end
end
_G.PortalGunCleanups = _G.PortalGunCleanups or {}
table.insert(_G.PortalGunCleanups, cleanupThis)
_G.PortalGunCleanup = function()
	for _, f in ipairs(_G.PortalGunCleanups) do pcall(f) end
	_G.PortalGunCleanups = {}
	_G.PortalGunCount = 0
	_G.PortalGunCleanup = nil
end

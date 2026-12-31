local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local RADIUS = 5
local DEPTH = 1       -- portals seen inside portals (2 = on, but much slower)
local SIDES = 12      -- roundness
local RANGE = 120 -- only parts this close to a portal are touched; math.huge = everything
local CUT_BIG = true  -- false = never cut, hide big walls/floors whole too
local RATE = 1 / 30 -- least seconds between rebuilds
local FLIP = CFrame.Angles(0, math.pi, 0)

local snap = false
local ride -- the part you are standing on or just jumped from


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

player.CameraMaxZoomDistance = 128

-- buttons on the right
local gui = Instance.new("ScreenGui")
gui.Name = "PortalOptions"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

local function button(order, onTap)
	local b = Instance.new("TextButton")
	b.AnchorPoint = Vector2.new(1, 0)
	b.Position = UDim2.new(1, -10 - (order % 2) * 116, 0, 4 + math.floor(order / 2) * 36) -- two columns, top right
	b.Size = UDim2.fromOffset(110, 32)
	b.BackgroundColor3 = Color3.fromRGB(30, 30, 35)
	b.TextColor3 = Color3.fromRGB(255, 180, 80)
	b.TextSize = 12
	b.Font = Enum.Font.GothamBold
	Instance.new("UICorner", b)
	b.Activated:Connect(onTap)
	b.Parent = gui
	return b
end

local snapB
snapB = button(0, function() snap = not snap snapB.Text = "Snap 90°: " .. (snap and "ON" or "OFF") end)
snapB.Text = "Snap 90°: OFF"

-- item
local portals, slot = {}, "A"
local surface = {} -- wall part under each portal gun portal
local mount, prevCF, portalVel = {}, {}, {} -- for portals on moving parts
local rebuildHoles = function() end
local WIDE = 0.6 -- gun portals are tall ovals
local function wideOf(key) return surface[key] and WIDE or 1 end
local function place(hit)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root or not hit then return end
	local center = hit + Vector3.new(0, RADIUS + 0.2, 0)
	local look = (root.Position - center) * Vector3.new(1, 0, 1)
	if look.Magnitude < 0.1 then return end
	if snap then
		local yaw = math.round(math.atan2(look.X, look.Z) / (math.pi / 2)) * (math.pi / 2)
		look = Vector3.new(math.sin(yaw), 0, math.cos(yaw))
	end
	portals[slot] = CFrame.lookAt(center, center + look)
	surface[slot] = nil
	for _, key in {"A", "B"} do
		if surface[key] then portals[key], surface[key] = nil, nil end
	end
	rebuildHoles()
	slot = slot == "A" and "B" or "A"
end
local function giveTool(backpack)
	local tool = Instance.new("Tool")
	tool.Name = "Sling Ring"
	tool.CanBeDropped = false
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.6, 0.2, 0.6)
	handle.Color = Color3.fromRGB(212, 175, 55)
	handle.Parent = tool
	tool.Activated:Connect(function()
		local mouse = player:GetMouse()
		local ray = camera:ScreenPointToRay(mouse.X, mouse.Y)
		local params = RaycastParams.new()
		params.FilterDescendantsInstances = {folder, player.Character}
		local result = workspace:Raycast(ray.Origin, ray.Direction * 15000, params) -- engine maximum
		place(result and result.Position)
	end)
	tool.Parent = backpack
end
player.ChildAdded:Connect(function(c) if c:IsA("Backpack") then giveTool(c) end end)
if player:FindFirstChildOfClass("Backpack") then giveTool(player:FindFirstChildOfClass("Backpack")) end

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
local function track(d)
	if d:IsDescendantOf(folder) then return end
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
workspace.DescendantAdded:Connect(function(d)
	track(d)
	if d:IsDescendantOf(folder) then return end
	regather = regather or d:IsA("BasePart")
	if not d:IsA("BasePart") then changed(d) end
end)
workspace.DescendantRemoving:Connect(function(d)
	all[d], humans[d] = nil, nil
	if not d:IsDescendantOf(folder) then changed(d) end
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
	params.FilterDescendantsInstances = {folder, player.Character}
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
	params.FilterDescendantsInstances = {folder, player.Character, src}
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
	g.links = {char.DescendantAdded:Connect(stale), char.DescendantRemoving:Connect(stale)}
	return g
end

RunService.PreSimulation:Connect(function()
	for _, set in ghosts do
		for _, g in set do
			for _, pr in g.parts do pr[2].CanCollide = false end
		end
	end
end)

local said = {} -- newest chat message per user
game:GetService("TextChatService").MessageReceived:Connect(function(msg)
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
		if not char or not char:IsA("Model") or char:IsDescendantOf(folder) then continue end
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

-- walking, momentum, camera
local last, realCamera
local steady, offsetToFocus = 0, Vector3.new(0, 0, -12)
local onTeleport = function() end
local carry -- keeps the humanoid from braking your momentum in the air
RunService.PreSimulation:Connect(function()
	if not carry then return end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not root or not hum then carry = nil return end
	local age, v = os.clock() - carry.t, root.AssemblyLinearVelocity
	local want = Vector3.new(carry.v.X, 0, carry.v.Z)
	local have = Vector3.new(v.X, 0, v.Z)
	if want.Magnitude <= hum.WalkSpeed or age > 8
		or (age > 0.2 and (hum.FloorMaterial ~= Enum.Material.Air or (want - have).Magnitude > want.Magnitude * 0.6)) then
		carry = nil
		return
	end
	root.AssemblyLinearVelocity = want + Vector3.yAxis * v.Y
end)
local function crossing(from, p0, p1, was)
	local a, b = (was or from):PointToObjectSpace(p0), from:PointToObjectSpace(p1)
	if (a.Z < 0) == (b.Z < 0) then return false end
	if a.Z > 0 and ((surface.A and from == portals.A) or (surface.B and from == portals.B)) then return false end
	local x = a:Lerp(b, a.Z / (a.Z - b.Z))
	local wide = (from == portals.A and wideOf("A")) or (from == portals.B and wideOf("B")) or 1
	return Vector2.new(x.X / wide, x.Y).Magnitude < RADIUS
end
RunService:BindToRenderStep("PortalRestore", Enum.RenderPriority.Input.Value - 1, function()
	if realCamera then camera.CFrame = realCamera realCamera = nil end
end)
RunService:BindToRenderStep("PortalWalk", Enum.RenderPriority.Camera.Value - 1, function()
	local a, b = portals.A, portals.B
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not root or not hum then last = nil return end
	local now = root.Position
	if a and b and last and (now - last).Magnitude < 40 then
		for _, pr in {{a, b}, {b, a}} do
			local enter, leave = pr[1] == a and "A" or "B", pr[1] == a and "B" or "A"
			if crossing(pr[1], last, now, surface[enter] and prevCF[enter]) then
				local T = pr[2] * FLIP * pr[1]:Inverse()
				local velocity = T:VectorToWorldSpace(root.AssemblyLinearVelocity - (portalVel[enter] or Vector3.zero))
					+ (portalVel[leave] or Vector3.zero)
				local spin = T:VectorToWorldSpace(root.AssemblyAngularVelocity)
				local airborne = hum.FloorMaterial == Enum.Material.Air
				local pos = T * root.Position
				local look = T:VectorToWorldSpace(root.CFrame.LookVector) * Vector3.new(1, 0, 1)
				if look.Magnitude < 0.1 then look = (pr[2].LookVector + pr[2].UpVector) * Vector3.new(1, 0, 1) end
				if look.Magnitude < 0.1 then look = Vector3.zAxis end
				root.CFrame = CFrame.lookAt(pos, pos + look)
				local view = T * camera.CFrame
				camera.CFrame = CFrame.lookAt(view.Position, view.Position + view.LookVector)
				local out = pr[2].LookVector -- floor exits need enough speed to clear the hole
				if out.Y > 0.7 and velocity:Dot(out) < 30 then velocity += out * (30 - velocity:Dot(out)) end
				carry = {v = velocity, t = os.clock()}
				onTeleport(T)
				ride = nil
				steady = 6
				root.AssemblyLinearVelocity, root.AssemblyAngularVelocity = velocity, spin
				local heading = T:VectorToWorldSpace(hum.MoveDirection)
				hum:Move(heading)
				RunService:BindToRenderStep("PortalHeading", Enum.RenderPriority.Character.Value + 1, function()
					hum:Move(heading)
					RunService:UnbindFromRenderStep("PortalHeading")
				end)
				if airborne then hum:ChangeState(Enum.HumanoidStateType.Freefall) end
				RunService.Heartbeat:Once(function() root.AssemblyLinearVelocity = velocity end)
				now = root.Position
				break
			end
		end
	end
	last = now
end)

local nextGather, nextDraw, lastEye, lastKey = 0, 0, nil, nil
local lastLook, lastA, lastB
local nextLook = 0
local fills = {}
for key, color in {A = Color3.fromRGB(40, 150, 255), B = Color3.fromRGB(255, 135, 20)} do
	local part = Instance.new("Part")
	passive(part)
	part.Transparency = 1
	part.Size = Vector3.new(RADIUS * 2 * WIDE, RADIUS * 2, 0.05)
	local face = Instance.new("SurfaceGui", part)
	face.Face, face.LightInfluence, face.CanvasSize = Enum.NormalId.Front, 0, Vector2.new(300, 500)
	for i = 0, 49 do -- thin rows that add up to an oval
		local y = (i + 0.5) / 25 - 1
		local row = Instance.new("Frame", face)
		row.AnchorPoint, row.Position = Vector2.new(0.5, 0), UDim2.fromScale(0.5, i / 50)
		row.Size = UDim2.new(math.sqrt(1 - y * y), 0, 0.02, 1)
		row.BorderSizePixel = 0
		row.BackgroundColor3 = color
	end
	fills[key] = {part = part}
end

RunService:BindToRenderStep("PortalDraw", Enum.RenderPriority.Camera.Value + 1, function(dt)
	if steady > 0 then -- keep the same zoom and framing as before the teleport
		steady -= 1
		local rot = camera.CFrame.Rotation
		camera.CFrame = rot + (camera.Focus.Position - rot * offsetToFocus)
	else
		offsetToFocus = camera.CFrame:PointToObjectSpace(camera.Focus.Position)
	end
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
		local fill = fills[key]
		if see[key] and surface[key] and not (a and b) then
			fill.part.CFrame = cf
			fill.part.Parent = folder
		else
			fill.part.Parent = nil
		end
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

	for src in records do
		if src:GetAttribute("Hid") then src.LocalTransparencyModifier = 1 end
	end
	for src, rec in records do
		if not src.Parent then
			release(src, rec)
		elseif rec.cf ~= src.CFrame or (not wait and (moved or dirty)) then
			rec.cf = src.CFrame
			updatePart(src, rec, windows, key)
		end
	end
end)

-- client-side cubes and gravity gun
local cubes = {}
local held, link = nil, CFrame.identity
onTeleport = function(T) link = link * T:Inverse() end

local twins = {} -- cube -> its solid copy at the other portal

local function release_()
	if held and twins[held] then held.Anchored = true end -- let go halfway: it stays put
	held = nil
	link = CFrame.identity
end

-- the move to the other side if the cube is partway through a portal, else nil
local function straddle(c)
	local a, b = portals.A, portals.B
	if not (a and b) then return nil end
	for _, info in {{a, b, "A"}, {b, a, "B"}} do
		local from, to, key = info[1], info[2], info[3]
		local p = from:PointToObjectSpace(c.Position)
		local h, n = c.Size / 2, from.LookVector
		local depth = math.abs(n:Dot(c.CFrame.RightVector)) * h.X + math.abs(n:Dot(c.CFrame.UpVector)) * h.Y
			+ math.abs(n:Dot(c.CFrame.LookVector)) * h.Z
		if math.abs(p.Z) < depth - 0.05 and Vector2.new(p.X / wideOf(key), p.Y).Magnitude < RADIUS
			and not (surface[key] and p.Z > 0.1) then
			return to * FLIP * from:Inverse()
		end
	end
	return nil
end

local function removeTwin(c)
	if twins[c] then twins[c]:Destroy() twins[c] = nil end
end

local function updateTwin(c)
	local T = straddle(c)
	if not T then
		removeTwin(c)
		c.Anchored = false
		return
	end
	local twin = twins[c]
	if not twin then
		twin = Instance.new("Part")
		twin.Name, twin.Anchored = "PortalCube", true
		twin.Size, twin.Material, twin.Color = c.Size, c.Material, c.Color
		local no = Instance.new("NoCollisionConstraint")
		no.Part0, no.Part1, no.Parent = c, twin, twin
		twin.CFrame = T * c.CFrame
		twin.Parent = workspace -- not in the folder, so portals draw and cut it
		twins[c] = twin
	end
	twin.CFrame = T * c.CFrame
	twin.AssemblyLinearVelocity = T:VectorToWorldSpace(c.AssemblyLinearVelocity) -- carries you along
end

button(1, function()
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root then return end
	local c = Instance.new("Part")
	c.Name = "PortalCube"
	c.Size = Vector3.one * 3
	c.Material = Enum.Material.Metal
	c.Color = Color3.fromRGB(150, 160, 170)
	c.CFrame = root.CFrame * CFrame.new(0, 2, -6)
	c.Parent = workspace
	cubes[c] = c.Position
end).Text = "Summon Cube"

-- aim ray that carries on through a portal
local function aim()
	local ray = camera:ViewportPointToRay(camera.ViewportSize.X / 2, camera.ViewportSize.Y / 2)
	local mouse = player:GetMouse()
	local origin, dir = camera.CFrame.Position, (mouse.Hit.Position - camera.CFrame.Position)
	dir = dir.Magnitude > 0 and dir.Unit * 80 or ray.Direction * 80
	for c in cubes do
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = {c}
		if workspace:Raycast(origin, dir, params) then return c, CFrame.identity end
		if portals.A and portals.B then
			for _, pr in {{portals.A, portals.B}, {portals.B, portals.A}} do
				if crossing(pr[1], origin, origin + dir) then
					local T = pr[2] * FLIP * pr[1]:Inverse()
					if workspace:Raycast(T * origin, T:VectorToWorldSpace(dir), params) then return c, T end
				end
			end
		end
	end
	return nil
end

local function giveGun(backpack)
	local tool = Instance.new("Tool")
	tool.Name = "Gravity Gun"
	tool.CanBeDropped = false
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.5, 0.5, 2)
	handle.Color = Color3.fromRGB(255, 140, 0)
	handle.Parent = tool
	tool.Activated:Connect(function()
		if held then release_() return end
		local c, T = aim()
		if c then c.Anchored = false held, link = c, T end
	end)
	tool.Unequipped:Connect(release_)
	tool.Parent = backpack
end
player.ChildAdded:Connect(function(c) if c:IsA("Backpack") then giveGun(c) end end)
if player:FindFirstChildOfClass("Backpack") then giveGun(player:FindFirstChildOfClass("Backpack")) end

RunService.Heartbeat:Connect(function()
	for c, was in cubes do
		if not c.Parent then
			cubes[c] = nil
			removeTwin(c)
			if held == c then release_() end
			continue
		end
		local now = c.Position
		if portals.A and portals.B and (now - was).Magnitude < 10 then
			for _, pr in {{portals.A, portals.B}, {portals.B, portals.A}} do
				local enter = pr[1] == portals.A and "A" or "B"
				if crossing(pr[1], was, now, surface[enter] and prevCF[enter]) then
					local T = pr[2] * FLIP * pr[1]:Inverse()
					local v, spin = T:VectorToWorldSpace(c.AssemblyLinearVelocity), T:VectorToWorldSpace(c.AssemblyAngularVelocity)
					c.CFrame = T * c.CFrame
					c.AssemblyLinearVelocity, c.AssemblyAngularVelocity = v, spin
					if held == c then link = T * link end
					now = c.Position
					break
				end
			end
		end
		cubes[c] = now
		updateTwin(c)
	end
	if held then
		local target = link * (camera.CFrame * Vector3.new(0, 0, -16))
		local v = (target - held.Position) * 15
		if v.Magnitude > 80 then v = v.Unit * 80 end
		held.AssemblyLinearVelocity = v
		held.AssemblyAngularVelocity *= 0.8
	end
end)

-- holes: the wall stops colliding and invisible blocks fill in around the opening
local cuts = {}
local HOLE_DEPTH = 12 -- how far behind a portal gun portal things stop being solid
local soft = {} -- shapes that can't be cut around: not solid only while you're in the opening
local owner, offsets, rels = {}, {}, {} -- block -> part and place on it; part -> portal places
local function syncCuts()
	for part, list in cuts do
		for _, p in list do
			p.CFrame = part.CFrame * offsets[p]
			p.AssemblyLinearVelocity = part.AssemblyLinearVelocity
		end
	end
end
-- has a portal shifted against something it cuts?
local function drifted(key)
	for part, list in rels do
		local rel = list[key]
		if rel then
			local now = part.CFrame:ToObjectSpace(portals[key])
			if (now.Position - rel.Position).Magnitude > 0.1 or now.LookVector:Dot(rel.LookVector) < 0.9999 then return true end
		end
	end
	return false
end
local function without(box, hole, out)
	local lo, hi = box[1], box[2]
	if lo.X >= hole[2].X or hi.X <= hole[1].X or lo.Y >= hole[2].Y or hi.Y <= hole[1].Y
		or lo.Z >= hole[2].Z or hi.Z <= hole[1].Z then
		table.insert(out, box)
		return
	end
	for _, axis in {"X", "Y", "Z"} do
		local unit = axis == "X" and Vector3.xAxis or axis == "Y" and Vector3.yAxis or Vector3.zAxis
		if lo[axis] < hole[1][axis] then
			table.insert(out, {lo, hi + unit * (hole[1][axis] - hi[axis])})
			lo += unit * (hole[1][axis] - lo[axis])
		end
		if hi[axis] > hole[2][axis] then
			table.insert(out, {lo + unit * (hole[2][axis] - lo[axis]), hi})
			hi += unit * (hole[2][axis] - hi[axis])
		end
	end
end
rebuildHoles = function()
	table.clear(rels)
	local active = portals.A and portals.B
	local boxes, newSoft = {}, {}
	local params = OverlapParams.new()
	params.FilterDescendantsInstances = {folder, player.Character}
	for _, key in {"A", "B"} do -- same order every time, so blocks keep their places
		if not (active and surface[key]) then continue end
		local cf = portals[key]
		-- from 1 stud in front of the portal to HOLE_DEPTH behind it
		local hole = cf * CFrame.new(0, 0, (HOLE_DEPTH - 1) / 2)
		local size = Vector3.new(RADIUS * WIDE * 1.8, RADIUS * 1.8, HOLE_DEPTH + 1)
		for _, part in workspace:GetPartBoundsInBox(hole, size, params) do
			if part.Name == "PortalCube" or part:IsA("Terrain") or not part.Anchored
				or not (part.CanCollide or cuts[part] or soft[part]) then continue end
			if not (part:IsA("Part") and part.Shape == Enum.PartType.Block) then newSoft[part] = true continue end
			local half_ = Vector3.zero -- the opening, measured along this part's own axes
			for axis, length in {[cf.RightVector] = size.X, [cf.UpVector] = size.Y, [cf.LookVector] = size.Z} do
				local o = part.CFrame:VectorToObjectSpace(axis)
				half_ += Vector3.new(math.abs(o.X), math.abs(o.Y), math.abs(o.Z)) * (length / 2)
			end
			local centre = part.CFrame:PointToObjectSpace(hole.Position)
			local list = {}
			for _, box in boxes[part] or {{-part.Size / 2, part.Size / 2}} do
				without(box, {centre - half_, centre + half_}, list)
			end
			boxes[part] = list
			rels[part] = rels[part] or {}
			rels[part][key] = part.CFrame:ToObjectSpace(cf)
		end
	end
	for part in soft do
		if not newSoft[part] then part.CanCollide = true end
	end
	soft = newSoft
	-- give back parts that no longer have a hole
	for part, list in cuts do
		if not boxes[part] then
			part.CanCollide = true
			for _, p in list do owner[p], offsets[p] = nil, nil p:Destroy() end
			cuts[part] = nil
		end
	end
	-- reuse the blocks already there, so the floor never disappears under you
	for part, list in boxes do
		local blocks = cuts[part] or {}
		cuts[part] = blocks
		part.CanCollide = false
		for i, box in list do
			local p = blocks[i]
			if not p then
				p = Instance.new("Part")
				p.Anchored, p.Transparency, p.CastShadow = true, 1, false
				p.CustomPhysicalProperties = part.CurrentPhysicalProperties
				blocks[i] = p
			end
			local size = box[2] - box[1]
			if (p.Size - size).Magnitude > 0.01 then p.Size = size end
			offsets[p], owner[p] = CFrame.new((box[1] + box[2]) / 2), part
			p.CFrame = part.CFrame * offsets[p]
			p.Parent = folder
		end
		for i = #blocks, #list + 1, -1 do
			local p = table.remove(blocks)
			owner[p], offsets[p] = nil, nil
			p:Destroy()
		end
	end
end

RunService.PreSimulation:Connect(function()
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local inside = false
	for _, key in {"A", "B"} do
		if root and portals.A and portals.B and surface[key] then
			local p = portals[key]:PointToObjectSpace(root.Position)
			inside = inside or (math.abs(p.X) < RADIUS * WIDE and math.abs(p.Y) < RADIUS and p.Z > -4 and p.Z < HOLE_DEPTH)
		end
	end
	for part in soft do part.CanCollide = not inside end
end)

-- portal gun
local function shoot(key)
	local ray = camera:ViewportPointToRay(camera.ViewportSize.X / 2, camera.ViewportSize.Y / 2)
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = {folder, player.Character}
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 1000, params)
	if not hit then return end
	local part, n = hit.Instance, hit.Normal
	if not part:IsA("Part") or part.Shape ~= Enum.PartType.Block or isCharacter(part) then return end
	local want = math.abs(n.Y) < 0.7 and Vector3.yAxis or camera.CFrame.LookVector
	local up, best = nil, -math.huge
	for _, axis in {part.CFrame.RightVector, part.CFrame.UpVector, part.CFrame.LookVector} do
		for _, v in {axis, -axis} do
			if math.abs(v:Dot(n)) < 0.1 and v:Dot(want) > best then up, best = v, v:Dot(want) end
		end
	end
	if not up then return end
	local point = hit.Position
	for _, axis in {up, n:Cross(up)} do -- slide the portal so it fits on the wall
		local o = part.CFrame:VectorToObjectSpace(axis)
		local half_ = (math.abs(o.X) * part.Size.X + math.abs(o.Y) * part.Size.Y + math.abs(o.Z) * part.Size.Z) / 2
		local room = math.max(half_ - (axis == up and RADIUS or RADIUS * WIDE), 0)
		local d = (point - part.Position):Dot(axis)
		point += axis * (math.clamp(d, -room, room) - d)
	end
	if math.abs(n.Y) < 0.7 then
		local floor = workspace:Raycast(point + n, Vector3.yAxis * -(RADIUS + 3), params)
		if floor then point += up * ((floor.Position.Y + RADIUS * 0.95 - point.Y) / up.Y) end
	end
	local centre = point + n * 0.06
	local other = key == "A" and "B" or "A"
	if portals[other] and not surface[other] then portals[other] = nil end -- remove a sling portal
	portals[key] = CFrame.lookAt(centre, centre + n, up)
	surface[key] = part
	mount[key] = {part = part, rel = part.CFrame:ToObjectSpace(portals[key])}
	prevCF[key], portalVel[key] = portals[key], Vector3.zero
	rebuildHoles()
end

local hud = Instance.new("ScreenGui")
hud.Name, hud.ResetOnSpawn, hud.IgnoreGuiInset, hud.Enabled = "PortalGunHud", false, true, false
hud.Parent = player:WaitForChild("PlayerGui")
local dot = Instance.new("Frame", hud)
dot.AnchorPoint, dot.Position, dot.Size = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(6, 6)
dot.BackgroundColor3 = Color3.new(1, 1, 1)
for i, info in {{"Blue", "A", Color3.fromRGB(30, 130, 255)}, {"Orange", "B", Color3.fromRGB(255, 130, 10)}} do
	local b = Instance.new("TextButton", hud)
	b.AnchorPoint = Vector2.new(1, 0.5)
	b.Position = UDim2.new(1, i == 1 and -100 or -10, 0.5, 0)
	b.Size = UDim2.fromOffset(80, 60)
	b.Text, b.TextSize, b.Font = info[1], 18, Enum.Font.GothamBold
	b.BackgroundColor3, b.TextColor3 = info[3], Color3.new(1, 1, 1)
	Instance.new("UICorner", b)
	b.Activated:Connect(function() shoot(info[2]) end)
end

local function givePortalGun(backpack)
	local tool = Instance.new("Tool")
	tool.Name = "Portal Gun"
	tool.CanBeDropped = false
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.8, 0.8, 2.4)
	handle.Color = Color3.fromRGB(235, 235, 240)
	handle.Parent = tool
	tool.Equipped:Connect(function() hud.Enabled = true end)
	tool.Unequipped:Connect(function() hud.Enabled = false end)
	tool.Destroying:Connect(function() hud.Enabled = false end)
	tool.Parent = backpack
end
player.ChildAdded:Connect(function(c) if c:IsA("Backpack") then givePortalGun(c) end end)
if player:FindFirstChildOfClass("Backpack") then givePortalGun(player:FindFirstChildOfClass("Backpack")) end

-- lighter base game (your screen only)

-- portals ride along with whatever they were shot onto
local builtAt = {}
RunService:BindToRenderStep("PortalFollow", Enum.RenderPriority.Input.Value, function(dt)
	local rebuild = false
	for _, key in {"A", "B"} do
		local m = mount[key]
		if not m or surface[key] ~= m.part then continue end
		if not m.part:IsDescendantOf(workspace) then
			portals[key], surface[key], mount[key] = nil, nil, nil
			rebuild = true
			continue
		end
		local old, cf = portals[key], m.part.CFrame * m.rel
		prevCF[key] = old
		portalVel[key] = (cf.Position - old.Position) / math.max(dt, 1 / 240)
		if cf ~= old then
			portals[key] = cf
			local ring = rings[key:lower()]
			if ring and ring.cf == old then ring.cf = cf end -- don't replay the opening
			local built = builtAt[key]
			if not built or (built.Position - cf.Position).Magnitude > 2 or drifted(key) then
				builtAt[key], rebuild = cf, true
			end
		end
	end
	if rebuild then rebuildHoles() end
	syncCuts()
end)

-- a wall that slides back and forth, for testing
local walls = {}
button(2, function()
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root then return end
	local flat = (root.CFrame.LookVector * Vector3.new(1, 0, 1)).Unit
	local centre = root.Position + flat * 25 + Vector3.new(0, 4, 0)
	local wall = Instance.new("Part")
	wall.Name, wall.Anchored = "PortalWall", true
	wall.Size = Vector3.new(14, 14, 2)
	wall.Material, wall.Color = Enum.Material.Concrete, Color3.fromRGB(190, 190, 195)
	wall.CFrame = CFrame.lookAt(centre, centre - flat)
	wall.Parent = workspace
	walls[wall] = {home = wall.CFrame, start = os.clock()}
end).Text = "Moving Wall"

RunService.PreSimulation:Connect(function()
	for wall, info in walls do
		if not wall.Parent then walls[wall] = nil continue end
		local t = os.clock() - info.start
		wall.CFrame = info.home * CFrame.new(math.sin(t) * 12, 0, 0) * CFrame.Angles(0, t * (info.spin or 0), 0)
			* (info.offset or CFrame.identity)
		-- no physics push for the one you ride, or you would be moved twice
		local riding = ride and (ride.part == wall or (info.group and table.find(info.group, ride.part)))
		wall.AssemblyLinearVelocity = riding and Vector3.zero or info.home.RightVector * (math.cos(t) * 12)
	end
	syncCuts() -- keep the solid blocks round each portal on the moving part
end)

-- a wall that stays put
button(3, function()
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root then return end
	local flat = (root.CFrame.LookVector * Vector3.new(1, 0, 1)).Unit
	local centre = root.Position + flat * 20 + Vector3.new(0, 4, 0)
	local wall = Instance.new("Part")
	wall.Name, wall.Anchored = "PortalWall", true
	wall.Size = Vector3.new(14, 14, 2)
	wall.Material, wall.Color = Enum.Material.Concrete, Color3.fromRGB(190, 190, 195)
	wall.CFrame = CFrame.lookAt(centre, centre - flat)
	wall.Parent = workspace
end).Text = "Place Wall"

-- a platform that slides and spins
button(4, function()
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root then return end
	local flat = (root.CFrame.LookVector * Vector3.new(1, 0, 1)).Unit
	local centre = root.Position + flat * 14 - Vector3.new(0, 2.5, 0)
	local pad = Instance.new("Part")
	pad.Name, pad.Anchored = "PortalPlatform", true
	pad.Size = Vector3.new(14, 1, 14)
	pad.Material, pad.Color = Enum.Material.Metal, Color3.fromRGB(120, 130, 145)
	pad.CFrame = CFrame.lookAt(centre, centre - flat)
	pad.Parent = workspace
	walls[pad] = {home = pad.CFrame, start = os.clock(), spin = 0.4}
end).Text = "Moving Platform"

-- ride along with whatever you stand on
local turned = 0 -- camera turn still to apply
RunService.Heartbeat:Connect(function(dt)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not root or not hum or hum.Health <= 0 or hum.SeatPart then ride = nil return end
	local state = hum:GetState()
	local grounded = hum.FloorMaterial ~= Enum.Material.Air and state ~= Enum.HumanoidStateType.Jumping

	if ride and not ride.part:IsDescendantOf(workspace) then ride = nil end
	if ride then
		local now = ride.part.CFrame
		if now ~= ride.cf then
			local delta = now * ride.cf:Inverse()
			local _, yaw = delta:ToEulerAnglesYXZ()
			local move = delta * root.Position - root.Position
			if grounded then -- physics may already be carrying you
				move -= ride.part:GetVelocityAtPosition(root.Position) * dt
			elseif not ride.part.Anchored then
				move = Vector3.zero
			end
			root.CFrame = CFrame.new(root.Position + move) * CFrame.Angles(0, yaw, 0) * root.CFrame.Rotation
			turned += yaw
			ride.cf = now
		end
	end

	local params = RaycastParams.new()
	params.FilterDescendantsInstances = {char}
	params.RespectCanCollide = true
	local feet = root.Size.Y / 2 + (hum.RigType == Enum.HumanoidRigType.R15 and hum.HipHeight or 2)
	local floor = grounded and workspace:Blockcast(root.CFrame, Vector3.new(1.6, 1, 0.8), Vector3.yAxis * -(feet + 0.2), params)
	-- a part with a portal on it is stood on through its stand-in blocks
	local under = floor and (owner[floor.Instance] or floor.Instance)
	if under and not under:IsDescendantOf(folder) then
		if not ride or ride.part ~= under then
			ride = {part = under, cf = under.CFrame}
		end
		ride.last = os.clock()
	elseif ride then
		if os.clock() - ride.last > 1 then
			ride = nil
		elseif not grounded then -- bumped into something else mid-air?
			local overlap = OverlapParams.new()
			local info = walls[ride.part]
			overlap.FilterDescendantsInstances = {folder, char, ride.part, table.unpack(info and info.group or {})}
			overlap.RespectCanCollide = true
			if #workspace:GetPartBoundsInBox(root.CFrame, root.Size + Vector3.one * 0.5, overlap) > 0 then ride = nil end
		end
	end
end)

RunService:BindToRenderStep("PortalRide", Enum.RenderPriority.Camera.Value - 2, function()
	if turned == 0 then return end
	local focus = camera.Focus.Position
	camera.CFrame = CFrame.new(focus) * CFrame.Angles(0, turned, 0) * CFrame.new(-focus) * camera.CFrame
	turned = 0
end)

-- a platform with a wall on its far edge (an L from the side), moving as one
button(5, function()
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root then return end
	local flat = (root.CFrame.LookVector * Vector3.new(1, 0, 1)).Unit
	local centre = root.Position + flat * 14 - Vector3.new(0, 2.5, 0)
	local home, start, group = CFrame.lookAt(centre, centre - flat), os.clock(), {}
	for _, info in {{Vector3.new(14, 1, 14), CFrame.identity}, {Vector3.new(14, 14, 2), CFrame.new(0, 7.5, 6)}} do
		local part = Instance.new("Part")
		part.Name, part.Anchored = "PortalPlatform", true
		part.Size = info[1]
		part.Material, part.Color = Enum.Material.Metal, Color3.fromRGB(120, 130, 145)
		part.CFrame = home * info[2]
		part.Parent = workspace
		table.insert(group, part)
		walls[part] = {home = home, start = start, spin = 0.4, offset = info[2], group = group}
	end
end).Text = "Platform + Wall"

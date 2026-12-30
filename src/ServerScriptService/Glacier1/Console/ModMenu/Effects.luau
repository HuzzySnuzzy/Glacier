-- ModuleScript: Effects (ModMenu)
--
-- WHAT THE MOD MENU DOES ON THIS SCREEN: the aimbot, ESP and wallhack,
-- visions, the FPS and position readout, and the server's shows -- fireworks,
-- lightning, an earthquake, messages, sounds for everyone, being blinded.
-- Moved out of ModMenu as it was, unchanged; ModMenu hands over what it
-- needs (ctx) and gets back what its pages and listener use.

return function(ctx)
	local ClientModules, Config, Glacier, Input, Players, ReplicatedStorage = ctx.ClientModules, ctx.Config, ctx.Glacier, ctx.Input, ctx.Players, ctx.ReplicatedStorage
	local RunService, SoundService, State, TITLE_FONT, Workspace, accent = ctx.RunService, ctx.SoundService, ctx.State, ctx.TITLE_FONT, ctx.Workspace, ctx.accent
	local allowed, feed, gui, hex, make, myPuppet = ctx.allowed, ctx.feed, ctx.gui, ctx.hex, ctx.make, ctx.myPuppet
	local plr, positionOf, scrollCue, text, ui = ctx.plr, ctx.positionOf, ctx.scrollCue, ctx.text, ctx.ui

	--=====================================================================
	-- WHAT IT DOES ON THIS SCREEN
	--=====================================================================
	-- Everything here is yours alone: the aimbot, ESP, visions, the FPS and
	-- position readout, and how the server's shows (fireworks, lightning,
	-- messages, an earthquake) are drawn.

	local Lighting          = game:GetService("Lighting")
	local CollectionService = game:GetService("CollectionService")
	local TweenService      = game:GetService("TweenService")
	local SoundKeys         = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("SoundKeys"))
	local UpsideDown        = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("UpsideDown"))

	local ExplosionsFX = nil
	task.spawn(function()
		local m = ClientModules:WaitForChild("Explosions", 10)
		if m then
			local ok, mod = pcall(require, m)
			if ok then ExplosionsFX = mod end
		end
	end)

	local Mods = {
		unfair = false, aimAt = "Head", autoShoot = false, adsOnly = true,
		visibleCheck = true, trickshot = false,
		wallhack = false, espBoxes = false, espNames = false,
		showFps = false, showCoords = false, vision = "default", proMod = false,
		ufo = false,
	}

	-- ---- UFO mode ----
	-- On, the grenade key (G; R1) is the UFO: held, you fly the way you
	-- look, through anything (Physics, State.ufoFlying); let go and you drop
	-- from where you are. It still throws: held, it cooks a grenade as you
	-- fly, and letting go throws it as you drop (Throwables). Off the
	-- moment cheats are.
	local function ufoStep()
		local on = Mods.ufo and allowed()
		if State.ufoMode ~= on then State.ufoMode = on end
		local flying = on and Input.IsDown("+grenade") and State.playerBody ~= nil
		if State.ufoFlying and not flying then
			State.velocity = Vector3.zero   -- a stop, not a fling
		end
		State.ufoFlying = flying
	end
	local function setUfo(on)
		Mods.ufo = on == true
		ufoStep()
	end

	local function fxFolder()
		local f = Workspace:FindFirstChild("ModMenuFX")
		if not f then
			f = Instance.new("Folder")
			f.Name = "ModMenuFX"
			f.Parent = Workspace
		end
		return f
	end

	local function localPart(props)
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Material = Enum.Material.Neon
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		for k, v in pairs(props) do p[k] = v end
		p.Parent = fxFolder()
		return p
	end

	-- ---- who there is to aim at, or see ----

	-- The bodies there are, as controller aim assist finds them: an NPC is
	-- its Puppet (tagged AimAssistTarget) hanging off its hull; a player's is
	-- the Puppet under their RawBody. `root` is the whole body, for sight.
	local function aimTargets()
		local out = {}
		local function living(model)
			return model:GetAttribute("Dead") ~= true and (tonumber(model:GetAttribute("Health")) or 1) > 0
		end
		for _, model in ipairs(CollectionService:GetTagged("AimAssistTarget")) do
			if model:IsA("Model") and model:IsDescendantOf(Workspace) and living(model) then
				table.insert(out, { model = model, root = model.Parent or model })
			end
		end
		for _, other in ipairs(Players:GetPlayers()) do
			if other ~= plr and other:GetAttribute("Invisible") ~= true then
				local body = Workspace:FindFirstChild(other.UserId .. "RawBody")
				local puppet = body and body:FindFirstChild("Puppet")
				if puppet and living(puppet) then
					table.insert(out, { model = puppet, root = body, player = other })
				end
			end
		end
		return out
	end

	-- Not one to aim at: on your side (a player or a bot), any other player in
	-- a co-op game, or an NPC that is nobody's enemy.
	local function friendly(t)
		return Glacier.Friendly(plr, t.player or t.model)
	end

	local AIM_PARTS = { Head = { "Head" }, Chest = { "Torso", "UpperTorso" }, Feet = { "Left Leg", "LeftFoot", "Right Leg" } }

	local function aimPartOf(model)
		for _, name in ipairs(AIM_PARTS[Mods.aimAt] or AIM_PARTS.Head) do
			local p = model:FindFirstChild(name)
			if p and p:IsA("BasePart") then return p end
		end
		return model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")
	end

	local function ownIgnore()
		local ignore = { fxFolder() }
		local body = Workspace:FindFirstChild(tostring(plr.UserId) .. "RawBody")
		if body then table.insert(ignore, body) end
		local puppet = myPuppet()
		if puppet then table.insert(ignore, puppet) end
		for _, name in ipairs({ "BulletFX", "Ragdolls", "WeaponDrops" }) do
			local f = Workspace:FindFirstChild(name)
			if f then table.insert(ignore, f) end
		end
		return ignore
	end

	local function canSee(from, part, root)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = ownIgnore()
		local hit = Workspace:Raycast(from, part.Position - from, params)
		return hit == nil or hit.Instance == root or hit.Instance:IsDescendantOf(root)
	end

	-- ---- the aimbot ----
	-- Aimbot (given by the server, the Aimbot attribute, so the host can give
	-- it): while you aim, the view snaps to the nearest enemy you can see near
	-- your crosshair. Unfair Aimbot: any of them, anywhere, through walls,
	-- aiming or not. Never a teammate, friendly fire or not. Auto Shoot pulls the trigger while it is locked on.

	local autoFiring = false
	local function releaseTrigger()
		if autoFiring then
			autoFiring = false
			State.triggerDown = false
		end
	end

	local function aimbotStep()
		local given = plr:GetAttribute("Aimbot") == true
		if not (given or Mods.unfair) or not allowed() or State.wheelOpen then return releaseTrigger() end
		if not State.currentWeaponStats then return releaseTrigger() end
		if not Mods.unfair and Mods.adsOnly and not Input.IsDown("+attack2") then return releaseTrigger() end
		-- Trickshot: only with your feet off the ground.
		if Mods.trickshot and State.isGrounded then return releaseTrigger() end
		local cam = Workspace.CurrentCamera
		if not cam then return end
		local from = cam.CFrame.Position
		local look = cam.CFrame.LookVector
		local best, bestScore = nil, math.huge
		for _, t in ipairs(aimTargets()) do
			local part = not friendly(t) and aimPartOf(t.model)
			if part then
				local d = part.Position - from
				local dist = d.Magnitude
				if dist > 1 and dist < (Mods.unfair and 3000 or 600) then
					local angle = math.acos(math.clamp(look:Dot(d.Unit), -1, 1))
					-- Visible Check (on): only what can be seen; off, it locks
					-- through walls too. (The unfair one always does.)
					local ok = Mods.unfair or (angle < math.rad(30)
						and (Mods.visibleCheck == false or canSee(from, part, t.root or t.model)))
					local score = Mods.unfair and dist or angle
					if ok and score < bestScore then best, bestScore = part, score end
				end
			end
		end
		if not best then return releaseTrigger() end
		local aimAt = best.Position
		if Mods.aimAt == "Feet" then aimAt -= Vector3.new(0, best.Size.Y * 0.4, 0) end
		local v = UpsideDown.Turn(aimAt - from, State.upsideDown == true)   -- (your view's own angles)
		local flat = Vector2.new(v.X, v.Z).Magnitude
		local yaw = math.deg(math.atan2(-v.X, -v.Z))
		local pitch = math.deg(math.atan2(v.Y, flat))
		local cur = State.cameraX or 0
		State.cameraX = cur + ((yaw - cur + 180) % 360 - 180)
		State.cameraY = math.clamp(pitch, -89, 89)
		if Mods.autoShoot then
			autoFiring = true
			-- Every other frame, so a semi-automatic's trigger is pulled again.
			State.triggerDown = not State.triggerDown
		else
			releaseTrigger()
		end
	end
	RunService:BindToRenderStep("GlacierModMenuAim", Enum.RenderPriority.Input.Value + 2, aimbotStep)

	-- ---- ESP, wallhack and thermal ----

	local espMarks = {}   -- [model] = { highlight, box, name }
	local function clearMark(model)
		local m = espMarks[model]
		if not m then return end
		for _, inst in pairs(m) do if typeof(inst) == "Instance" then inst:Destroy() end end
		espMarks[model] = nil
	end

	-- Names, as over heads (Player/NameTags): emblem, clan tag, name, FRIEND; your
	-- own side's in blue, the rest in red. Health and distance are under it.
	local NameTags = require(ClientModules:WaitForChild("NameTags"))

	local function espStep()
		local thermal = Mods.vision == "thermal"
		local want = (Mods.wallhack or Mods.espBoxes or Mods.espNames or thermal) and allowed()
		local seen = {}
		Glacier.EspNames = want and Mods.espNames == true
		if want then
			local cam = Workspace.CurrentCamera
			local from = cam and cam.CFrame.Position or Vector3.zero
			local list = aimTargets()
			table.sort(list, function(a, b)
				return (a.model:GetPivot().Position - from).Magnitude < (b.model:GetPivot().Position - from).Magnitude
			end)
			for i, t in ipairs(list) do
				if i > 28 then break end
				local model = t.model
				seen[model] = true
				local m = espMarks[model] or {}
				espMarks[model] = m
				local ours = friendly(t)
				local hot = thermal or Mods.wallhack
				if hot then
					if not m.highlight or not m.highlight.Parent then
						m.highlight = Instance.new("Highlight")
						m.highlight.Adornee = model
						m.highlight.Parent = fxFolder()
					end
					m.highlight.DepthMode = Mods.wallhack and Enum.HighlightDepthMode.AlwaysOnTop or Enum.HighlightDepthMode.Occluded
					m.highlight.FillColor = thermal and Color3.fromRGB(255, 120, 40) or (ours and Color3.fromRGB(80, 170, 255) or Color3.fromRGB(255, 60, 60))
					m.highlight.FillTransparency = thermal and 0.15 or 0.55
					m.highlight.OutlineColor = Color3.new(1, 1, 1)
				elseif m.highlight then
					m.highlight:Destroy()
					m.highlight = nil
				end
				if Mods.espBoxes then
					if not m.box or not m.box.Parent then
						m.box = Instance.new("SelectionBox")
						m.box.Adornee = model
						m.box.LineThickness = 0.05
						m.box.Parent = fxFolder()
					end
					m.box.Color3 = accent()
				elseif m.box then
					m.box:Destroy()
					m.box = nil
				end
				if Mods.espNames then
					local head = model:FindFirstChild("Head") or model.PrimaryPart
					if head and (not m.name or not m.name.Parent) then
						local bb = Instance.new("BillboardGui")
						bb.AlwaysOnTop = true
						bb.Size = UDim2.fromOffset(260, 40)
						bb.StudsOffsetWorldSpace = Vector3.new(0, 2.6, 0)
						bb.Adornee = head
						bb.LightInfluence = 0
						bb.Parent = fxFolder()
						m.line = NameTags.Line(bb, 22)
						m.line.label.TextStrokeTransparency = 0.35
						text(bb, { Position = UDim2.fromOffset(0, 22), Size = UDim2.new(1, 0, 0, 18), TextXAlignment = Enum.TextXAlignment.Center,
							TextSize = 14, Name = "Line", TextStrokeTransparency = 0.3 })
						m.name = bb
					end
					if m.name then
						local hp = tonumber(model:GetAttribute("Health"))
						local dist = (model:GetPivot().Position - from).Magnitude
						local who = t.player or model
						NameTags.Fill(m.line, who, Glacier.NameOf(who), ours, model:GetAttribute("Downed") == true or who:GetAttribute("Downed") == true)
						m.name.Line.Text = ("%s%dm"):format(hp and ("%d HP  ·  "):format(hp) or "", math.floor(dist * 0.28 + 0.5))
					end
				elseif m.name then
					m.name:Destroy()
					m.name = nil
				end
			end
		end
		for model in pairs(espMarks) do
			if not seen[model] then clearMark(model) end
		end
	end

	-- ---- other players the menu made invisible ----

	local hiddenPlayers = {}
	local function invisibleStep()
		for _, other in ipairs(Players:GetPlayers()) do
			if other ~= plr then
				local hide = other:GetAttribute("Invisible") == true
				if hide or hiddenPlayers[other] then
					local ok, puppet = pcall(Glacier.PuppetOf, other)
					if ok and puppet then
						for _, d in ipairs(puppet:GetDescendants()) do
							if d:IsA("BasePart") or d:IsA("Decal") then d.LocalTransparencyModifier = hide and 1 or 0 end
						end
					end
					hiddenPlayers[other] = hide or nil
				end
			end
		end
	end

	-- ---- visions ----

	local VISIONS = {
		default = { label = "Default" },
		thermal = { label = "Thermal", Saturation = -1, Contrast = 0.6, Brightness = -0.05, TintColor = Color3.fromRGB(150, 170, 255) },
		night = { label = "Night Vision", Saturation = -1, Contrast = 0.35, Brightness = 0.3, TintColor = Color3.fromRGB(90, 255, 110) },
		bw = { label = "Black & White", Saturation = -1, Contrast = 0.15 },
		blue = { label = "Blue Tint", TintColor = Color3.fromRGB(150, 190, 255) },
		red = { label = "Red Tint", TintColor = Color3.fromRGB(255, 150, 150) },
		green = { label = "Green Tint", TintColor = Color3.fromRGB(165, 255, 165) },
		fog = { label = "Low Visibility Fog", Saturation = -0.3, fog = true },
		rainbow = { label = "Rainbow Vision", rainbow = true },
		disco = { label = "Disco Fog", fog = true, disco = true },
		cartoon = { label = "Cartoon", Saturation = 1, Contrast = 0.35, Brightness = 0.05 },
		chrome = { label = "Chrome", Saturation = -0.85, Contrast = 0.6, Brightness = 0.12, TintColor = Color3.fromRGB(215, 230, 255) },
	}
	local VISION_ORDER = { "default", "thermal", "night", "bw", "blue", "red", "green", "fog", "rainbow", "disco", "cartoon", "chrome" }

	local visionFx = nil
	local fogWas = nil
	local function visionStep()
		local v = VISIONS[Mods.vision] or VISIONS.default
		local on = Mods.vision ~= "default" and allowed()
		if on and (not visionFx or not visionFx.Parent) then
			visionFx = Instance.new("ColorCorrectionEffect")
			visionFx.Name = "ModMenuVision"
			visionFx.Parent = Lighting
		end
		if visionFx then
			visionFx.Enabled = on
			if on then
				local t = os.clock()
				visionFx.Saturation = v.Saturation or 0
				visionFx.Contrast = v.Contrast or 0
				visionFx.Brightness = v.Brightness or 0
				visionFx.TintColor = v.rainbow and Color3.fromHSV((t * 0.25) % 1, 0.45, 1) or (v.TintColor or Color3.new(1, 1, 1))
			end
		end
		local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
		if on and v.fog then
			if not fogWas then
				fogWas = { start = Lighting.FogStart, finish = Lighting.FogEnd, color = Lighting.FogColor,
					density = atmosphere and atmosphere.Density, haze = atmosphere and atmosphere.Haze,
					acolor = atmosphere and atmosphere.Color, atmosphere = atmosphere }
			end
			local colour = v.disco and Color3.fromHSV((os.clock() * 0.6) % 1, 0.8, 0.9) or Color3.fromRGB(150, 155, 160)
			Lighting.FogStart, Lighting.FogEnd, Lighting.FogColor = 0, 70, colour
			if atmosphere then
				atmosphere.Density, atmosphere.Haze, atmosphere.Color = 0.7, 3, colour
			end
		elseif fogWas then
			Lighting.FogStart, Lighting.FogEnd, Lighting.FogColor = fogWas.start, fogWas.finish, fogWas.color
			local a = fogWas.atmosphere
			if a and a.Parent then a.Density, a.Haze, a.Color = fogWas.density, fogWas.haze, fogWas.acolor end
			fogWas = nil
		end
	end

	-- Pro Mod: no bob, no breathing -- the old competitive configs.
	local PRO_KEYS = { "cl_bobEnabled", "cl_bob_camera_amount", "cl_bob_idle", "cl_bob_tilt" }
	local proWas = nil
	local function setProMod(on)
		Mods.proMod = on
		if on and not proWas then
			proWas = {}
			for _, k in ipairs(PRO_KEYS) do proWas[k] = Config.Get(k) end
			Config.Set("cl_bobEnabled", false)
			Config.Set("cl_bob_camera_amount", 0)
			Config.Set("cl_bob_idle", 0)
			Config.Set("cl_bob_tilt", 0)
		elseif not on and proWas then
			for k, v in pairs(proWas) do Config.Set(k, v) end
			proWas = nil
		end
	end

	-- ---- FPS and where you are ----

	ui.info = text(gui, {
		Position = UDim2.fromOffset(18, 64), Size = UDim2.fromOffset(460, 48), TextSize = 18,
		TextYAlignment = Enum.TextYAlignment.Top, Visible = false, TextStrokeTransparency = 0.35,
	})
	local fpsAvg = 60
	local function infoStep(dt)
		if dt > 0 then fpsAvg = fpsAvg + (1 / dt - fpsAvg) * 0.08 end
		local lines = {}
		if Mods.showFps then table.insert(lines, ("FPS: %d"):format(math.floor(fpsAvg + 0.5))) end
		if Mods.showCoords then
			local at = positionOf(plr)
			if at then table.insert(lines, ("X %.1f   Y %.1f   Z %.1f"):format(at.X, at.Y, at.Z)) end
		end
		ui.info.Visible = #lines > 0
		if #lines > 0 then
			ui.info.Text = table.concat(lines, "\n")
			ui.info.TextColor3 = accent()
		end
	end

	-- ---- the server's shows ----

	local orbiting = {}   -- [userId] = { parts, angle }
	local function orbit(userId, on)
		local was = orbiting[userId]
		if was then
			for _, p in ipairs(was.parts) do p:Destroy() end
			orbiting[userId] = nil
		end
		if not on then return end
		local parts = {}
		for i = 1, 4 do
			parts[i] = localPart({ Size = Vector3.new(1.6, 1.6, 1.6), Color = Color3.fromHSV(i / 4, 0.8, 1), Shape = Enum.PartType.Block })
		end
		orbiting[userId] = { parts = parts, angle = 0 }
	end

	local function orbitStep(dt)
		for userId, o in pairs(orbiting) do
			local who = Players:GetPlayerByUserId(userId)
			local at = who and positionOf(who)
			if not at then
				orbit(userId, false)
			else
				o.angle += dt * 2.4
				for i, p in ipairs(o.parts) do
					local a = o.angle + i / #o.parts * math.pi * 2
					p.CFrame = CFrame.new(at + Vector3.new(math.cos(a) * 6, 1.5 + math.sin(o.angle * 2 + i) * 1.2, math.sin(a) * 6))
						* CFrame.Angles(o.angle * 2, o.angle, 0)
				end
			end
		end
	end

	local function burst(at, colour)
		local holder = localPart({ Size = Vector3.one, Transparency = 1, CFrame = CFrame.new(at) })
		local att = Instance.new("Attachment")
		att.Parent = holder
		local pe = Instance.new("ParticleEmitter")
		pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		pe.Color = ColorSequence.new(colour)
		pe.LightEmission = 1
		pe.Speed = NumberRange.new(18, 30)
		pe.SpreadAngle = Vector2.new(180, 180)
		pe.Lifetime = NumberRange.new(1, 1.6)
		pe.Drag = 2
		pe.Acceleration = Vector3.new(0, -8, 0)
		pe.Size = NumberSequence.new(1.2, 0)
		pe.Rate = 0
		pe.Parent = att
		pe:Emit(90)
		local light = Instance.new("PointLight")
		light.Color, light.Range, light.Brightness = colour, 40, 4
		light.Parent = holder
		TweenService:Create(light, TweenInfo.new(0.8), { Brightness = 0 }):Play()
		task.delay(2.5, function() holder:Destroy() end)
	end

	local function fireworks(pos)
		for i = 1, 7 do
			task.delay(i * 0.25 + math.random() * 0.2, function()
				local colour = Color3.fromHSV(math.random(), 0.85, 1)
				local from = pos + Vector3.new(math.random(-6, 6), 1, math.random(-6, 6))
				local to = from + Vector3.new(math.random(-10, 10), 45 + math.random() * 25, math.random(-10, 10))
				local rocket = localPart({ Size = Vector3.new(0.5, 0.5, 0.5), Color = colour, CFrame = CFrame.new(from), Shape = Enum.PartType.Ball })
				local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
				a0.Position, a1.Position = Vector3.new(0, 0.2, 0), Vector3.new(0, -0.2, 0)
				a0.Parent, a1.Parent = rocket, rocket
				local trail = Instance.new("Trail")
				trail.Attachment0, trail.Attachment1 = a0, a1
				trail.Color = ColorSequence.new(colour)
				trail.LightEmission = 1
				trail.Lifetime = 0.5
				trail.Parent = rocket
				local tween = TweenService:Create(rocket, TweenInfo.new(1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CFrame = CFrame.new(to) })
				tween:Play()
				tween.Completed:Connect(function()
					burst(to, colour)
					rocket:Destroy()
				end)
			end)
		end
	end

	local function bloodFountain(pos)
		local holder = localPart({ Size = Vector3.one, Transparency = 1, CFrame = CFrame.new(pos + Vector3.new(0, 0.5, 0)) })
		local att = Instance.new("Attachment")
		att.Parent = holder
		local pe = Instance.new("ParticleEmitter")
		pe.Color = ColorSequence.new(Color3.fromRGB(150, 0, 0), Color3.fromRGB(90, 0, 0))
		pe.Speed = NumberRange.new(28, 42)
		pe.SpreadAngle = Vector2.new(14, 14)
		pe.EmissionDirection = Enum.NormalId.Top
		pe.Acceleration = Vector3.new(0, -70, 0)
		pe.Lifetime = NumberRange.new(1.2, 1.8)
		pe.Size = NumberSequence.new(0.5, 0.2)
		pe.Rate = 160
		pe.Parent = att
		task.delay(5, function() pe.Enabled = false end)
		task.delay(7.5, function() holder:Destroy() end)
	end

	local function lightning(points)
		if type(points) ~= "table" then return end
		local parts = {}
		for i = 1, #points - 1 do
			local a, b = points[i], points[i + 1]
			if typeof(a) == "Vector3" and typeof(b) == "Vector3" then
				local last = a
				for s = 1, 7 do
					local p = a:Lerp(b, s / 7)
					if s < 7 then p += Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 2.2 end
					local len = (p - last).Magnitude
					if len > 1e-3 then
						table.insert(parts, localPart({ Size = Vector3.new(0.22, 0.22, len), Color = Color3.fromRGB(140, 220, 255),
							CFrame = CFrame.lookAt((last + p) / 2, p) }))
					end
					last = p
				end
			end
		end
		for _, p in ipairs(parts) do
			TweenService:Create(p, TweenInfo.new(0.35), { Transparency = 1 }):Play()
		end
		task.delay(0.4, function() for _, p in ipairs(parts) do p:Destroy() end end)
	end

	-- ---- messages ----

	ui.big = text(gui, {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.28), Size = UDim2.new(0.8, 0, 0, 60),
		TextXAlignment = Enum.TextXAlignment.Center, Font = TITLE_FONT, TextSize = 46, Visible = false,
		TextStrokeTransparency = 0.25, TextWrapped = true,
	})
	ui.tickerBar = make("Frame", gui, {
		AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, 0, 0, 30),
		BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.35, BorderSizePixel = 0,
		Visible = false, ClipsDescendants = true,
	})
	ui.ticker = text(ui.tickerBar, { Size = UDim2.new(0, 2000, 1, 0), TextSize = 20 })
	ui.blind = make("Frame", gui, {
		Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0,
		Visible = false, ZIndex = 50,
	})

	local bigToken = 0
	local function typewriter(message)
		bigToken += 1
		local mine = bigToken
		ui.big.Visible = true
		ui.big.TextTransparency = 0
		ui.big.TextColor3 = Color3.new(1, 1, 1)
		ui.big.TextStrokeColor3 = accent()
		for i = 1, #message do
			if bigToken ~= mine then return end
			ui.big.Text = message:sub(1, i)
			if message:sub(i, i) ~= " " then scrollCue() end
			task.wait(0.045)
		end
		task.wait(3)
		if bigToken ~= mine then return end
		for t = 0, 1, 0.1 do
			ui.big.TextTransparency = t
			task.wait(0.03)
		end
		if bigToken == mine then ui.big.Visible = false end
	end

	local function flashing(message)
		bigToken += 1
		local mine = bigToken
		ui.big.Visible = true
		ui.big.Text = message
		ui.big.TextTransparency = 0
		local stop = os.clock() + 4.5
		while os.clock() < stop and bigToken == mine do
			ui.big.TextColor3 = Color3.fromHSV((os.clock() * 2) % 1, 0.8, 1)
			ui.big.TextStrokeColor3 = Color3.new(0, 0, 0)
			ui.big.TextTransparency = (math.floor(os.clock() * 4) % 2 == 0) and 0 or 0.6
			task.wait(0.05)
		end
		if bigToken == mine then ui.big.Visible = false end
	end

	local tickerX = 0
	local function tickerStep(dt)
		if not ui.tickerBar.Visible then return end
		local w = ui.ticker.TextBounds.X + 40
		tickerX -= dt * 140
		if tickerX < -w then tickerX = ui.tickerBar.AbsoluteSize.X end
		ui.ticker.Position = UDim2.fromOffset(tickerX, 0)
		ui.ticker.Size = UDim2.new(0, math.max(w, 10), 1, 0)
	end

	local function showMessage(style, message, from)
		message = tostring(message or "")
		from = tostring(from or "")
		if style == "typewriter" then
			task.spawn(typewriter, message)
		elseif style == "flash" then
			task.spawn(flashing, message)
		elseif style == "ticker" then
			ui.ticker.Text = message
			ui.tickerBar.Visible = message ~= ""
			tickerX = ui.tickerBar.AbsoluteSize.X
		elseif style == "tickeroff" then
			ui.tickerBar.Visible = false
		else
			feed(('<font color="%s">[%s]</font> %s'):format(hex(accent()), from, message))
		end
	end

	local function blind(seconds)
		ui.blind.Visible = true
		ui.blind.BackgroundTransparency = 0
		task.delay(math.clamp(tonumber(seconds) or 5, 1, 20), function()
			for t = 0, 1, 0.05 do
				ui.blind.BackgroundTransparency = t
				task.wait(0.04)
			end
			ui.blind.Visible = false
		end)
	end

	-- ---- sounds the server plays for everyone ----

	local playing = {}
	local function playKey(key)
		if key == "stop" then
			for s in pairs(playing) do s:Stop() s:Destroy() end
			table.clear(playing)
			return
		end
		local def = SoundKeys.Defs[key]
		local id = def and def.ids and def.ids[1]
		if not id then return end
		local s = Instance.new("Sound")
		s.SoundId = id
		s.Volume = math.clamp((tonumber(def.volume) or 0.6) * 1.4, 0, 3)
		s.Looped = false
		s.Parent = SoundService
		playing[s] = true
		s.Ended:Connect(function() playing[s] = nil s:Destroy() end)
		s:Play()
		task.delay(30, function() if s.Parent then playing[s] = nil s:Destroy() end end)
	end

	RunService.RenderStepped:Connect(function(dt)
		ufoStep()
		infoStep(dt)
		tickerStep(dt)
		orbitStep(dt)
		visionStep()
	end)
	task.spawn(function()
		while true do
			task.wait(0.2)
			pcall(espStep)
			pcall(invisibleStep)
		end
	end)



	-- An earthquake on this screen (the server's "shake").
	local function quake(seconds)
		if ExplosionsFX and ExplosionsFX.Quake then ExplosionsFX.Quake(seconds, 2.5) end
	end

	return {
		Mods = Mods, VISIONS = VISIONS, VISION_ORDER = VISION_ORDER, setProMod = setProMod, setUfo = setUfo,
		fireworks = fireworks, bloodFountain = bloodFountain, lightning = lightning, orbit = orbit,
		showMessage = showMessage, playKey = playKey, blind = blind, quake = quake,
	}
end

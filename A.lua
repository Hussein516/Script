local UIS = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local CoreGui = game:GetService("CoreGui")
local Players = game:GetService("Players")

local DEFAULT_FOLDER = "iraq hope scripts"
local MIN_CODE_CHARS = 90
local MIN_CODE_LINES = 4

local SERVICE_NAMES = {
	"Workspace",
	"ReplicatedStorage",
	"ReplicatedFirst",
	"StarterGui",
	"StarterPack",
	"StarterPlayer",
	"Lighting",
	"SoundService",
	"Teams",
	"Players",
	"ServerScriptService",
	"ServerStorage",
	"MaterialService",
}

if CoreGui:FindFirstChild("IraqHopeDumper") then
	CoreGui.IraqHopeDumper:Destroy()
end

local state = "idle"
local alive = true
local results = {}
local seen = {}
local total = 0
local doneCount = 0
local failCount = 0
local dupCount = 0
local saving = false
local workerToken = 0

local COLOR_BG = Color3.fromRGB(24, 24, 28)
local COLOR_BAR = Color3.fromRGB(33, 33, 38)
local COLOR_BOX = Color3.fromRGB(33, 33, 38)
local COLOR_LINE = Color3.fromRGB(52, 52, 60)
local COLOR_TEXT = Color3.fromRGB(235, 235, 240)
local COLOR_MUTED = Color3.fromRGB(150, 150, 160)
local COLOR_BLUE = Color3.fromRGB(56, 112, 214)
local COLOR_ORANGE = Color3.fromRGB(205, 130, 40)
local COLOR_GREEN = Color3.fromRGB(46, 150, 90)
local COLOR_OFF = Color3.fromRGB(52, 52, 58)

local function sanitize(name)
	return (tostring(name):gsub("[^%w_%-]", "_")):sub(1, 40)
end

local function normalize(src)
	local out = {}
	for line in (src .. "\n"):gmatch("([^\n]*)\n") do
		line = line:gsub("\r", "")
		if line:find("%S") then
			out[#out + 1] = line
		end
	end
	return table.concat(out, "\n")
end

local function isFailed(src)
	for line in (src .. "\n"):gmatch("([^\n]*)\n") do
		local l = line:gsub("\r", ""):lower()
		if l:find("^%s*%-%-+%s*failed to get script bytecode") then
			return true
		end
	end
	return false
end

local function stripComments(src)
	local s = src:gsub("%-%-%[(=*)%[.-%]%1%]", "")
	s = s:gsub("%-%-[^\n]*", "")
	return s
end

local function isTrivial(src)
	local code = stripComments(src)
	local compact = code:gsub("%s+", "")
	if #compact < MIN_CODE_CHARS then
		return true
	end
	local lines = 0
	for line in (code .. "\n"):gmatch("([^\n]*)\n") do
		if line:find("%S") then
			lines += 1
		end
	end
	if lines < MIN_CODE_LINES and #compact < MIN_CODE_CHARS * 2 then
		return true
	end
	return false
end

local function buildChain(s, base)
	local chain = {}
	local cur = s
	while cur and cur ~= base do
		table.insert(chain, 1, cur)
		cur = cur.Parent
	end
	return chain
end

local function walkTemplate(root, chain, from, className)
	if not root or from > #chain then
		return false
	end
	local cur = root
	for i = from, #chain do
		cur = cur:FindFirstChild(chain[i].Name)
		if not cur then
			return false
		end
	end
	return cur.ClassName == className
end

local function isDeveloperScript(s, svc)
	local className = svc.ClassName
	if className == "Players" then
		local chain = buildChain(s, svc)
		if #chain < 3 then
			return false
		end
		local container = chain[2].Name
		local templateRoot
		if container == "PlayerScripts" then
			local sp = game:GetService("StarterPlayer")
			templateRoot = sp:FindFirstChild("StarterPlayerScripts")
		elseif container == "PlayerGui" then
			templateRoot = game:GetService("StarterGui")
		elseif container == "Backpack" then
			templateRoot = game:GetService("StarterPack")
		else
			return false
		end
		return walkTemplate(templateRoot, chain, 3, s.ClassName)
	end
	if className == "Workspace" then
		for _, p in ipairs(Players:GetPlayers()) do
			local char = p.Character
			if char and s:IsDescendantOf(char) then
				local chain = buildChain(s, char)
				if #chain == 0 then
					return false
				end
				if chain[1]:IsA("Tool") then
					return walkTemplate(game:GetService("StarterPack"), chain, 1, s.ClassName)
				end
				local sp = game:GetService("StarterPlayer")
				return walkTemplate(sp:FindFirstChild("StarterCharacterScripts"), chain, 1, s.ClassName)
			end
		end
	end
	return true
end

local gui = Instance.new("ScreenGui")
gui.Name = "IraqHopeDumper"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 999
pcall(function()
	if syn and syn.protect_gui then
		syn.protect_gui(gui)
	elseif protect_gui then
		protect_gui(gui)
	end
end)
gui.Parent = CoreGui

local main = Instance.new("Frame")
main.Size = UDim2.new(0, 360, 0, 346)
main.Position = UDim2.new(0.5, -180, 0.5, -173)
main.BackgroundColor3 = COLOR_BG
main.BorderSizePixel = 0
main.Active = true
main.Parent = gui
Instance.new("UICorner", main).CornerRadius = UDim.new(0, 8)

local mainStroke = Instance.new("UIStroke", main)
mainStroke.Color = COLOR_LINE
mainStroke.Thickness = 1

local header = Instance.new("Frame")
header.Size = UDim2.new(1, 0, 0, 38)
header.BackgroundColor3 = COLOR_BAR
header.BorderSizePixel = 0
header.Parent = main
Instance.new("UICorner", header).CornerRadius = UDim.new(0, 8)

local headerFix = Instance.new("Frame")
headerFix.Size = UDim2.new(1, 0, 0, 8)
headerFix.Position = UDim2.new(0, 0, 1, -8)
headerFix.BackgroundColor3 = COLOR_BAR
headerFix.BorderSizePixel = 0
headerFix.Parent = header

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -60, 1, 0)
title.Position = UDim2.new(0, 14, 0, 0)
title.BackgroundTransparency = 1
title.Text = "Iraq Hope Scripts"
title.Font = Enum.Font.GothamMedium
title.TextSize = 15
title.TextColor3 = COLOR_TEXT
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = header

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(0, 38, 0, 38)
closeBtn.Position = UDim2.new(1, -38, 0, 0)
closeBtn.BackgroundTransparency = 1
closeBtn.Text = "×"
closeBtn.Font = Enum.Font.GothamMedium
closeBtn.TextSize = 22
closeBtn.TextColor3 = COLOR_MUTED
closeBtn.AutoButtonColor = false
closeBtn.Parent = header

local baseColor = {}

local function makeButton(y)
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(1, -28, 0, 40)
	b.Position = UDim2.new(0, 14, 0, y)
	b.BackgroundColor3 = COLOR_BLUE
	b.BorderSizePixel = 0
	b.Text = ""
	b.AutoButtonColor = false
	b.Parent = main
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
	local t = Instance.new("TextLabel")
	t.Size = UDim2.new(1, 0, 1, 0)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.GothamMedium
	t.TextSize = 14
	t.TextColor3 = Color3.fromRGB(255, 255, 255)
	t.Text = ""
	t.Parent = b
	baseColor[b] = COLOR_BLUE
	return b, t
end

local toggleBtn, toggleText = makeButton(52)

local folderBox = Instance.new("TextBox")
folderBox.Size = UDim2.new(1, -28, 0, 36)
folderBox.Position = UDim2.new(0, 14, 0, 102)
folderBox.BackgroundColor3 = COLOR_BOX
folderBox.BorderSizePixel = 0
folderBox.Text = DEFAULT_FOLDER
folderBox.PlaceholderText = "اسم المجلد"
folderBox.PlaceholderColor3 = COLOR_MUTED
folderBox.TextColor3 = COLOR_TEXT
folderBox.Font = Enum.Font.Gotham
folderBox.TextSize = 14
folderBox.ClearTextOnFocus = false
folderBox.TextXAlignment = Enum.TextXAlignment.Left
folderBox.Parent = main
Instance.new("UICorner", folderBox).CornerRadius = UDim.new(0, 6)
local folderPad = Instance.new("UIPadding", folderBox)
folderPad.PaddingLeft = UDim.new(0, 12)
folderPad.PaddingRight = UDim.new(0, 12)
local folderStroke = Instance.new("UIStroke", folderBox)
folderStroke.Color = COLOR_LINE
folderStroke.Thickness = 1

folderBox.Focused:Connect(function()
	folderStroke.Color = COLOR_BLUE
end)
folderBox.FocusLost:Connect(function()
	folderStroke.Color = COLOR_LINE
end)

local saveBtn, saveText = makeButton(148)

local function paint(b, color)
	baseColor[b] = color
	b.BackgroundColor3 = color
end

local function hover(b)
	b.MouseEnter:Connect(function()
		TweenService:Create(b, TweenInfo.new(0.12), {BackgroundColor3 = baseColor[b]:Lerp(Color3.new(1, 1, 1), 0.12)}):Play()
	end)
	b.MouseLeave:Connect(function()
		TweenService:Create(b, TweenInfo.new(0.12), {BackgroundColor3 = baseColor[b]}):Play()
	end)
end
hover(toggleBtn)
hover(saveBtn)

local function getFolder()
	local n = folderBox.Text:gsub('[\\/:*?"<>|]', "")
	n = n:gsub("^%s+", ""):gsub("%s+$", "")
	if n == "" then
		n = DEFAULT_FOLDER
	end
	return n
end

local function makeStat(index, labelText, color)
	local w = 74
	local gap = 8
	local box = Instance.new("Frame")
	box.Size = UDim2.new(0, w, 0, 50)
	box.Position = UDim2.new(0, 14 + (index - 1) * (w + gap), 0, 202)
	box.BackgroundColor3 = COLOR_BOX
	box.BorderSizePixel = 0
	box.Parent = main
	Instance.new("UICorner", box).CornerRadius = UDim.new(0, 6)

	local value = Instance.new("TextLabel")
	value.Size = UDim2.new(1, 0, 0, 26)
	value.Position = UDim2.new(0, 0, 0, 4)
	value.BackgroundTransparency = 1
	value.Text = "0"
	value.Font = Enum.Font.GothamMedium
	value.TextSize = 17
	value.TextColor3 = color
	value.Parent = box

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 0, 16)
	label.Position = UDim2.new(0, 0, 0, 29)
	label.BackgroundTransparency = 1
	label.Text = labelText
	label.Font = Enum.Font.Gotham
	label.TextSize = 11
	label.TextColor3 = COLOR_MUTED
	label.Parent = box

	return value
end

local totalLabel = makeStat(1, "الإجمالي", COLOR_TEXT)
local doneLabel = makeStat(2, "تم فكه", Color3.fromRGB(90, 200, 130))
local dupLabel = makeStat(3, "مكرر", Color3.fromRGB(220, 170, 70))
local failLabel = makeStat(4, "فشل", Color3.fromRGB(225, 100, 100))

local barBg = Instance.new("Frame")
barBg.Size = UDim2.new(1, -28, 0, 6)
barBg.Position = UDim2.new(0, 14, 0, 268)
barBg.BackgroundColor3 = COLOR_LINE
barBg.BorderSizePixel = 0
barBg.Parent = main
Instance.new("UICorner", barBg).CornerRadius = UDim.new(1, 0)

local barFill = Instance.new("Frame")
barFill.Size = UDim2.new(0, 0, 1, 0)
barFill.BackgroundColor3 = COLOR_BLUE
barFill.BorderSizePixel = 0
barFill.Parent = barBg
Instance.new("UICorner", barFill).CornerRadius = UDim.new(1, 0)

local status = Instance.new("TextLabel")
status.Size = UDim2.new(1, -28, 0, 56)
status.Position = UDim2.new(0, 14, 0, 282)
status.BackgroundTransparency = 1
status.Text = "جاهز"
status.Font = Enum.Font.Gotham
status.TextSize = 13
status.TextColor3 = COLOR_MUTED
status.TextWrapped = true
status.TextXAlignment = Enum.TextXAlignment.Left
status.TextYAlignment = Enum.TextYAlignment.Top
status.Parent = main

local function setStatus(t)
	status.Text = t
end

local function refreshUI()
	totalLabel.Text = tostring(total)
	doneLabel.Text = tostring(doneCount)
	dupLabel.Text = tostring(dupCount)
	failLabel.Text = tostring(failCount)
	local p = 0
	if total > 0 then
		p = (doneCount + failCount + dupCount) / total
	end
	barFill.Size = UDim2.new(math.clamp(p, 0, 1), 0, 1, 0)
end

local function refreshButtons()
	if state == "idle" then
		toggleText.Text = "بدء التجميع وفك التشفير"
		paint(toggleBtn, COLOR_BLUE)
	elseif state == "running" then
		toggleText.Text = "إيقاف"
		paint(toggleBtn, COLOR_ORANGE)
	elseif state == "paused" then
		toggleText.Text = "إلغاء الإيقاف وإكمال"
		paint(toggleBtn, COLOR_BLUE)
	else
		toggleText.Text = "إعادة التجميع من جديد"
		paint(toggleBtn, COLOR_BLUE)
	end
	local canSave = (state == "paused" or state == "finished") and not saving
	saveText.Text = "حفظ الملفات في المجلد"
	saveText.TextTransparency = canSave and 0 or 0.5
	paint(saveBtn, canSave and COLOR_GREEN or COLOR_OFF)
	TweenService:Create(toggleBtn, TweenInfo.new(0.12), {BackgroundColor3 = baseColor[toggleBtn]}):Play()
	TweenService:Create(saveBtn, TweenInfo.new(0.12), {BackgroundColor3 = baseColor[saveBtn]}):Play()
end

local dragging, dragStart, startPos
header.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		dragging = true
		dragStart = input.Position
		startPos = main.Position
		input.Changed:Connect(function()
			if input.UserInputState == Enum.UserInputState.End then
				dragging = false
			end
		end)
	end
end)
UIS.InputChanged:Connect(function(input)
	if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
		local d = input.Position - dragStart
		main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
	end
end)

closeBtn.MouseButton1Click:Connect(function()
	alive = false
	workerToken += 1
	gui:Destroy()
end)

local budget = 0.008

local function frameWait()
	local dt = RunService.Heartbeat:Wait()
	if dt > 0.04 then
		budget = math.max(0.002, budget * 0.7)
	elseif dt < 0.025 then
		budget = math.min(0.014, budget * 1.12)
	end
	return dt
end

local function collect(token)
	local list, listSeen = {}, {}
	local counter = 0
	for _, serviceName in ipairs(SERVICE_NAMES) do
		local okSvc, svc = pcall(game.GetService, game, serviceName)
		if okSvc and svc then
			local okDesc, descendants = pcall(svc.GetDescendants, svc)
			if okDesc then
				for _, v in ipairs(descendants) do
					if token ~= workerToken then
						return nil
					end
					counter += 1
					if counter % 1500 == 0 then
						frameWait()
					end
					local okClass, isScript = pcall(function()
						return v:IsA("LuaSourceContainer")
					end)
					if okClass and isScript and not listSeen[v] then
						local okDev, isDev = pcall(isDeveloperScript, v, svc)
						if okDev and isDev then
							listSeen[v] = true
							list[#list + 1] = v
						end
					end
				end
			end
		end
	end
	return list
end

local function runWorker(token)
	state = "running"
	refreshButtons()
	setStatus("جاري جمع سكربتات صانع اللعبة...")
	local list = collect(token)
	if not list or token ~= workerToken then
		return
	end
	total = #list
	refreshUI()
	if total == 0 then
		state = "finished"
		refreshButtons()
		setStatus("لم يتم العثور على سكربتات")
		return
	end
	local index = 1
	setStatus("جاري فك التشفير...")
	while index <= total do
		if token ~= workerToken or not alive then
			return
		end
		if state == "paused" then
			task.wait(0.1)
		else
			local startClock = os.clock()
			while index <= total and state == "running" and os.clock() - startClock < budget do
				local s = list[index]
				local fullName = s.Name
				pcall(function()
					fullName = s:GetFullName()
				end)
				local ok, src = pcall(decompile, s)
				if ok and type(src) == "string" and src ~= "" and not isFailed(src) then
					local key = normalize(src)
					if key == "" or seen[key] or isTrivial(src) then
						dupCount += 1
					else
						seen[key] = true
						doneCount += 1
						results[#results + 1] = {
							name = s.Name,
							path = fullName,
							class = s.ClassName,
							source = src,
						}
					end
				else
					failCount += 1
				end
				index += 1
			end
			refreshUI()
			frameWait()
		end
	end
	if token ~= workerToken or not alive then
		return
	end
	state = "finished"
	refreshUI()
	refreshButtons()
	setStatus("اكتمل: " .. doneCount .. " فريد، " .. dupCount .. " مكرر، " .. failCount .. " فشل، من أصل " .. total)
end

toggleBtn.MouseButton1Click:Connect(function()
	if saving then
		return
	end
	if state == "idle" or state == "finished" then
		if not decompile then
			setStatus("الحاقن لا يدعم decompile")
			return
		end
		results = {}
		seen = {}
		total = 0
		doneCount = 0
		failCount = 0
		dupCount = 0
		refreshUI()
		workerToken += 1
		local token = workerToken
		task.spawn(runWorker, token)
	elseif state == "running" then
		state = "paused"
		refreshButtons()
		setStatus("متوقف: " .. doneCount .. " فريد، " .. dupCount .. " مكرر، " .. failCount .. " فشل. يمكنك الحفظ الآن")
	elseif state == "paused" then
		if total == 0 then
			return
		end
		state = "running"
		refreshButtons()
		setStatus("جاري فك التشفير...")
	end
end)

saveBtn.MouseButton1Click:Connect(function()
	if saving then
		return
	end
	if state ~= "paused" and state ~= "finished" then
		setStatus("أوقف العملية أولا ثم اضغط حفظ")
		return
	end
	if #results == 0 then
		setStatus("لا توجد سكربتات مفكوكة للحفظ")
		return
	end
	if not writefile then
		setStatus("الحاقن لا يدعم writefile")
		return
	end
	saving = true
	refreshButtons()
	local folder = getFolder()
	folderBox.Text = folder
	if makefolder and (not isfolder or not isfolder(folder)) then
		pcall(makefolder, folder)
	end
	local count = #results
	local i = 1
	while i <= count do
		if not alive then
			return
		end
		local startClock = os.clock()
		while i <= count and os.clock() - startClock < budget do
			local r = results[i]
			local head = "--[[ " .. r.class .. " | " .. r.path .. " ]]\n"
			pcall(writefile, folder .. "/" .. i .. "_" .. sanitize(r.name) .. ".lua", head .. r.source)
			i += 1
		end
		setStatus("جاري الحفظ " .. (i - 1) .. " / " .. count)
		barFill.Size = UDim2.new(math.clamp((i - 1) / count, 0, 1), 0, 1, 0)
		frameWait()
	end
	saving = false
	refreshUI()
	refreshButtons()
	setStatus("تم حفظ " .. count .. " سكربت فريد داخل مجلد " .. folder)
end)

refreshUI()
refreshButtons()

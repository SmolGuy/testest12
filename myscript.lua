-- Universal-ish Box ESP (LocalScript, e.g., StarterPlayerScripts)
-- Features: R6/R15 fallback, clean-up on respawn/leave, toggle, distance culling, team color option.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local LocalPlayer = Players.LocalPlayer

-- Settings
local ENABLE_FOR_LOCALPLAYER = false
local MAX_DISTANCE = 2000           -- studs; set nil to disable culling
local USE_TEAM_COLOR = true
local COLOR_DEFAULT = Color3.fromRGB(255, 0, 0)
local BOX_FILL_TRANSPARENCY = 0.85
local BOX_OUTLINE_THICKNESS = 2

-- UI container in PlayerGui (client-only)
local containerGui = Instance.new("ScreenGui")
containerGui.Name = "UniversalESP_Container"
containerGui.ResetOnSpawn = false
containerGui.IgnoreGuiInset = true
containerGui.Parent = LocalPlayer:WaitForChild("PlayerGui")

-- Utilities
local function getAdornee(character: Model): BasePart?
    -- Prefer Head; fall back to HumanoidRootPart; else first BasePart
    local head = character:FindFirstChild("Head")
    if head and head:IsA("BasePart") then return head end
    local hrp = character:FindFirstChild("HumanoidRootPart")
    if hrp and hrp:IsA("BasePart") then return hrp end
    for _, d in ipairs(character:GetDescendants()) do
        if d:IsA("BasePart") then return d end
    end
    return nil
end

local function getTeamColorForPlayer(plr: Player): Color3
    if USE_TEAM_COLOR and plr.Team and plr.Team.TeamColor then
        -- TeamColor is a BrickColor; use .Color to get Color3
        return plr.Team.TeamColor.Color
    end
    return COLOR_DEFAULT
end

-- ESP state
local espByCharacter = {} :: {[Model]: BillboardGui}

local function destroyESP(character: Model)
    local bb = espByCharacter[character]
    if bb then
        espByCharacter[character] = nil
        bb:Destroy()
    end
end

local function makeBoxESPForCharacter(character: Model, owner: Player)
    destroyESP(character) -- ensure unique

    local adornee = getAdornee(character)
    if not adornee then return end

    -- Build BillboardGui under container (not under character)
    local bb = Instance.new("BillboardGui")
    bb.Name = "BoxESP"
    bb.Adornee = adornee
    bb.AlwaysOnTop = true
    bb.Size = UDim2.new(4, 0, 5, 0)             -- tweak as desired
    bb.StudsOffset = Vector3.new(0, 2, 0)
    bb.ResetOnSpawn = false
    bb.Parent = containerGui

    local box = Instance.new("Frame")
    box.Name = "Fill"
    box.AnchorPoint = Vector2.new(0.5, 0.5)
    box.Position = UDim2.fromScale(0.5, 0.5)
    box.Size = UDim2.new(1, 0, 1, 0)
    box.BackgroundTransparency = BOX_FILL_TRANSPARENCY
    box.BackgroundColor3 = getTeamColorForPlayer(owner)
    box.BorderSizePixel = 0
    box.Parent = bb

    local outline = Instance.new("UIStroke")
    outline.Thickness = BOX_OUTLINE_THICKNESS
    outline.Color = box.BackgroundColor3
    outline.Transparency = 0
    outline.Parent = box

    -- Optional: live distance culling per-frame
    if MAX_DISTANCE then
        local cam = workspace.CurrentCamera
        local conn
        conn = RunService.RenderStepped:Connect(function()
            if not bb.Parent then conn:Disconnect() return end
            local charOk = character.Parent ~= nil
            local partOk = adornee.Parent ~= nil
            if not (charOk and partOk) then
                destroyESP(character)
                conn:Disconnect()
                return
            end
            local root = getAdornee(character)
            if not root then
                bb.Enabled = false
                return
            end
            local dist = (cam.CFrame.Position - root.Position).Magnitude
            bb.Enabled = dist <= MAX_DISTANCE
        end)
    end

    espByCharacter[character] = bb

    -- Clean up if character is destroyed
    task.defer(function()
        local hum = character:FindFirstChildOfClass("Humanoid")
        if hum then
            hum.Died:Once(function()
                destroyESP(character)
            end)
        end
        character.AncestryChanged:Connect(function(_, parent)
            if not parent then
                destroyESP(character)
            end
        end)
    end)
end

-- Toggle support
local espEnabled = true
local function setESPEnabled(state: boolean)
    espEnabled = state
    for _, bb in pairs(espByCharacter) do
        if bb then bb.Enabled = state end
    end
end

-- Wiring
local function onCharacterAdded(character: Model, plr: Player)
    task.wait(0.25) -- ensure parts exist
    if not espEnabled then return end
    if not ENABLE_FOR_LOCALPLAYER and plr == LocalPlayer then return end
    makeBoxESPForCharacter(character, plr)
end

local function onPlayerAdded(plr: Player)
    if plr.Character then
        onCharacterAdded(plr.Character, plr)
    end
    plr.CharacterAdded:Connect(function(char) onCharacterAdded(char, plr) end)
end

-- Existing + future players
for _, plr in ipairs(Players:GetPlayers()) do
    onPlayerAdded(plr)
end
Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(function(plr)
    if plr.Character then destroyESP(plr.Character) end
end)

-- Example toggle (press RightShift to toggle ESP on/off)
local UIS = game:GetService("UserInputService")
UIS.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.KeyCode == Enum.KeyCode.RightShift then
        setESPEnabled(not espEnabled)
    end
end)

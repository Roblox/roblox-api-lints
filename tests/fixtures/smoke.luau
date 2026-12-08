local Players = game:GetService("Players")
local Plyers = game:GetService("Plyers")
local notService = game:GetService("Part")

local part = Instance.new("Part")
part.Anchored = true
part.Ancored = true
part:Destory()
part:Touched()
part.Parent = workspace
local _ = workspace.Baseplate
local _ = workspace.Gravty
part.archivable = false

local p2 = Instance.new("BasePart")
local p3 = Instance.new("Prat")
local svc = Instance.new("Players")

local m = Enum.Material.Plastik
local ok = Enum.Material.Plastic
local e = Enum.Matrial.Plastic
local items = Enum.Material:GetEnumItems()
local items2 = Enum.Material:GetItems()

local v = Vector3.nwe(1, 2, 3)
local z = Vector3.zero
local c = CFrame.Identity
task.wiat(1)
local pi = math.pi

Players.PlayerAdded:Connect(function(player: Player)
	player:Kick()
	player:LoadCharacterr()
	player.CharacterAdded:Connect(function() end)
	if player.Character and player.Character:IsA("Modle") then
	end
end)

part:GetPropertyChangedSignal("Colr"):Connect(print)
part:GetPropertyChangedSignal("Color"):Connect(print)

local function f(x: BasePart)
	x:SetNetworkOwner(nil)
	x:ApplyImpulse(Vector3.one)
	x:NotAThing()
end

local reassigned = Instance.new("Part")
reassigned = {}
reassigned:Whatever()

local cs = game:GetService("CoreGui")
local _ = game:GetService("StudioService"):GetUserId()

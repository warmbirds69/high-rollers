--!strict
-- Client side of the network layer. Looks up remotes created by the server.
-- The client only sends intents; the server decides what happens.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Definitions = require(script.Parent.Definitions)

local FOLDER_NAME = "HR_Remotes"
local WAIT_TIMEOUT = 30

local NetClient = {}

local folder: Instance? = nil

local function getFolder(): Instance
	if folder then
		return folder
	end
	local found = ReplicatedStorage:WaitForChild(FOLDER_NAME, WAIT_TIMEOUT)
	assert(found, "HR_Remotes folder did not appear; is the server running its bootstrap?")
	folder = found
	return found
end

local function getRemote(name: string): Instance?
	local def = Definitions[name]
	assert(def, `unknown remote {name}`)
	-- Studio-only remotes may be absent in live servers.
	if def.studioOnly then
		return getFolder():FindFirstChild(name)
	end
	return getFolder():WaitForChild(name, WAIT_TIMEOUT)
end

function NetClient.fire(name: string, ...: any)
	local remote = getRemote(name)
	if remote and remote:IsA("RemoteEvent") then
		remote:FireServer(...)
	end
end

function NetClient.invoke(name: string, ...: any): ...any
	local remote = getRemote(name)
	if remote and remote:IsA("RemoteFunction") then
		return remote:InvokeServer(...)
	end
	return nil
end

-- Returns a disconnect function. Returns a no-op if the remote is absent.
function NetClient.on(name: string, handler: (...any) -> ()): () -> ()
	local remote = getRemote(name)
	if remote and remote:IsA("RemoteEvent") then
		local conn = remote.OnClientEvent:Connect(handler)
		return function()
			conn:Disconnect()
		end
	end
	return function() end
end

return NetClient

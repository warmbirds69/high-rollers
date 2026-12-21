--!strict
-- Small declarative helper for building instances.
--   Create("Frame", { Size = ..., Children = { ... }, Events = { MouseEnter = fn }, Parent = p })
-- Properties are applied first, then children, then events, and Parent is set last.

export type Props = { Children: { any }?, Events: { [string]: (...any) -> () }?, [string]: any }

local function Create(className: string, props: Props?): any
	local instance = Instance.new(className :: any)
	local children: { Instance }? = nil
	local events: { [string]: (...any) -> () }? = nil
	local parent: Instance? = nil
	if props then
		for key, value in props do
			if key == "Children" then
				children = value
			elseif key == "Events" then
				events = value
			elseif key == "Parent" then
				parent = value
			else
				(instance :: any)[key] = value
			end
		end
	end
	if children then
		for _, child in children do
			child.Parent = instance
		end
	end
	if events then
		for eventName, handler in events do
			(instance :: any)[eventName]:Connect(handler)
		end
	end
	if parent then
		instance.Parent = parent
	end
	return instance
end

return Create

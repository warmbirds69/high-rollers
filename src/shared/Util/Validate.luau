--!strict
-- Validators for data arriving from clients. Every remote argument passes through one.
-- A validator returns (true) when the value is acceptable, or (false, reason).
-- Clients are untrusted: reject anything unexpected rather than trying to repair it.

export type Validator = (value: unknown) -> (boolean, string?)

local Validate = {}

local function fail(reason: string): (boolean, string?)
	return false, reason
end

function Validate.boolean(): Validator
	return function(value)
		if type(value) ~= "boolean" then
			return fail(`expected boolean, got {typeof(value)}`)
		end
		return true
	end
end

export type NumberOptions = { min: number?, max: number?, integer: boolean? }

function Validate.number(options: NumberOptions?): Validator
	local opts: NumberOptions = options or {}
	return function(value)
		if type(value) ~= "number" then
			return fail(`expected number, got {typeof(value)}`)
		end
		local n = value :: number
		if n ~= n then
			return fail("NaN is not allowed")
		end
		if n == math.huge or n == -math.huge then
			return fail("infinity is not allowed")
		end
		if opts.integer and n % 1 ~= 0 then
			return fail("expected an integer")
		end
		if opts.min and n < opts.min then
			return fail(`number below minimum {opts.min}`)
		end
		if opts.max and n > opts.max then
			return fail(`number above maximum {opts.max}`)
		end
		return true
	end
end

export type StringOptions = { minLength: number?, maxLength: number, pattern: string? }

-- maxLength is required and counts UTF-8 characters; invalid UTF-8 is rejected.
function Validate.string(options: StringOptions): Validator
	return function(value)
		if type(value) ~= "string" then
			return fail(`expected string, got {typeof(value)}`)
		end
		local s = value :: string
		-- Cheap byte guard first so huge payloads are refused before utf8 scanning.
		if #s > options.maxLength * 4 then
			return fail("string too long")
		end
		local length = utf8.len(s)
		if length == nil then
			return fail("invalid UTF-8")
		end
		if length > options.maxLength then
			return fail("string too long")
		end
		if options.minLength and length < options.minLength then
			return fail("string too short")
		end
		if options.pattern and not string.match(s, options.pattern) then
			return fail("string has invalid format")
		end
		return true
	end
end

-- Value must equal one of the given primitives (string, number or boolean).
function Validate.oneOf(allowed: { any }): Validator
	local set = {}
	for _, v in allowed do
		set[v] = true
	end
	return function(value)
		local t = type(value)
		if t ~= "string" and t ~= "number" and t ~= "boolean" then
			return fail(`expected one of the allowed values, got {typeof(value)}`)
		end
		if not set[value] then
			return fail("value is not one of the allowed options")
		end
		return true
	end
end

function Validate.optional(inner: Validator): Validator
	return function(value)
		if value == nil then
			return true
		end
		return inner(value)
	end
end

local function isArray(t: { [any]: any }): (boolean, number)
	local count = 0
	for key in t do
		if type(key) ~= "number" or key < 1 or key % 1 ~= 0 then
			return false, 0
		end
		count += 1
	end
	for i = 1, count do
		if t[i] == nil then
			return false, 0
		end
	end
	return true, count
end

function Validate.array(item: Validator, maxItems: number): Validator
	return function(value)
		if type(value) ~= "table" then
			return fail(`expected array, got {typeof(value)}`)
		end
		local t = value :: { [any]: any }
		if getmetatable(t :: any) ~= nil then
			return fail("tables with metatables are not allowed")
		end
		local ok, count = isArray(t)
		if not ok then
			return fail("expected a plain array")
		end
		if count > maxItems then
			return fail(`array has more than {maxItems} items`)
		end
		for i = 1, count do
			local itemOk, reason = item(t[i])
			if not itemOk then
				return fail(`item {i}: {reason}`)
			end
		end
		return true
	end
end

-- A table with exactly the given string keys (missing keys are checked as nil,
-- so wrap optional fields with Validate.optional). Unknown keys are rejected.
function Validate.struct(shape: { [string]: Validator }): Validator
	return function(value)
		if type(value) ~= "table" then
			return fail(`expected table, got {typeof(value)}`)
		end
		local t = value :: { [any]: any }
		if getmetatable(t :: any) ~= nil then
			return fail("tables with metatables are not allowed")
		end
		for key in t do
			if type(key) ~= "string" or shape[key] == nil then
				return fail(`unexpected field {tostring(key)}`)
			end
		end
		for key, validator in shape do
			local ok, reason = validator(t[key])
			if not ok then
				return fail(`{key}: {reason}`)
			end
		end
		return true
	end
end

-- Validates a list of remote arguments against a list of validators.
-- Extra arguments are rejected.
function Validate.args(validators: { Validator }, ...: unknown): (boolean, string?)
	local count = select("#", ...)
	if count > #validators then
		return fail(`expected at most {#validators} arguments, got {count}`)
	end
	for i, validator in validators do
		local ok, reason = validator((select(i, ...)))
		if not ok then
			return fail(`argument {i}: {reason}`)
		end
	end
	return true
end

return table.freeze(Validate)

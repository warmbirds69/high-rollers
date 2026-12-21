--!strict
-- Tiny test harness for Lune. Run all suites with: lune run tests/unit/run

local Harness = {}

local passed, failed = 0, 0
local failures: { string } = {}
local currentSuite = ""

function Harness.suite(name: string, body: () -> ())
	currentSuite = name
	body()
end

function Harness.test(name: string, body: () -> ())
	local ok, err = pcall(body)
	if ok then
		passed += 1
	else
		failed += 1
		table.insert(failures, `{currentSuite} > {name}: {err}`)
	end
end

function Harness.expect(condition: boolean, message: string?)
	if not condition then
		error(message or "expectation failed", 2)
	end
end

function Harness.equal(actual: any, expected: any, message: string?)
	if actual ~= expected then
		error(`{message or "values differ"}: expected {tostring(expected)}, got {tostring(actual)}`, 2)
	end
end

function Harness.finish(): boolean
	for _, line in failures do
		print("FAIL  " .. line)
	end
	print(`\n{passed} passed, {failed} failed`)
	return failed == 0
end

return Harness

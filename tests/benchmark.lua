-- Appended to a private copy of main.gui_script by scripts/build_windows.py.
-- Measure the full Lua update, including calls into the native Defold GUI.
local ffi = package.loaded.ffi or package.preload.ffi()
ffi.cdef[[
	int __stdcall QueryPerformanceCounter(int64_t *value);
	int __stdcall QueryPerformanceFrequency(int64_t *value);
]]
local kernel, ticks = ffi.load("kernel32"), ffi.new("int64_t[1]")
assert(kernel.QueryPerformanceFrequency(ticks) ~= 0)
local frequency = tonumber(ticks[0])
local function clock()
	kernel.QueryPerformanceCounter(ticks)
	return tonumber(ticks[0])
end

local cases = {
	{0, "map"}, {0, "first"},
	{1, "map"}, {1, "first"}, {1, "turn"},
	{2, "map"}, {2, "first"}, {2, "turn"},
	{3, "map"}, {3, "first"}
}
local step, index, frame, times = update, 1, 0, {}
local warmup, frames = 60, 360
function update(host, dt)
	local self = host.game or host
	local case = cases[index]
	if not case then return end
	self.focused, self.iconified, self.muted = true, false, true
	if frame == 0 then
		self.pulse = 0
		load_scene(self, case[1])
		self.first_person_view = case[2] ~= "map"
		self.input.right = case[2] == "turn"
		local p = self.player
		p.facing_x, p.facing_y = 1, 0
		if case[1] == 1 then p.x, p.y, p.facing_x = 640, 320, -1 end
		if case[1] == 3 then p.x, p.y = 560, 365 end
	end
	local start = clock()
	step(host, 1 / 60)
	local elapsed = (clock() - start) * 1000 / frequency
	frame = frame + 1
	if frame > warmup then times[frame - warmup] = elapsed end
	if frame == warmup + frames then
		table.sort(times)
		local file = assert(io.open("update.csv", "a"))
		file:write(string.format("%d,%s,%d,%.5f,%.5f\n", case[1], case[2], #times,
			times[math.ceil(frames / 2)], times[math.ceil(frames * 0.95)]))
		file:close()
		index, frame, times = index + 1, 0, {}
		if not cases[index] then msg.post("@system:", "exit", {code = 0}) end
	end
end

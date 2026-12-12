-- Gameplay uses physical key bindings and has no text fields. Detach the
-- game's own Win32 input context so a composing IME cannot consume WASD/Q/E.
local function noop() end
if not sys or sys.get_sys_info().system_name ~= "Windows"
		or not (package and package.preload and package.preload.ffi) then
	return {detach = noop, restore = noop}
end

local ffi = package.loaded.ffi or package.preload.ffi()
ffi.cdef[[
	void * __stdcall GetActiveWindow(void);
	void * __stdcall ImmAssociateContext(void *window, void *context);
]]
local user32 = ffi.load("user32")
local imm32 = ffi.load("imm32")
local game_window, previous_context
local M = {}

function M.detach()
	if game_window ~= nil then return end
	-- GetActiveWindow only sees windows belonging to the calling thread.
	local window = user32.GetActiveWindow()
	if window ~= nil then
		previous_context = imm32.ImmAssociateContext(window, nil)
		game_window = window
	end
end

function M.restore()
	if game_window ~= nil then
		imm32.ImmAssociateContext(game_window, previous_context)
		game_window, previous_context = nil, nil
	end
end

return M

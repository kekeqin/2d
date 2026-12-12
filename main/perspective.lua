-- A flatlander's image has one sample per horizontal screen pixel.
local M = {LEFT = 24, WIDTH = 1232, HORIZON = 356}
local cached_lens

function M.lens(fov)
	if cached_lens and cached_lens.fov == fov then return cached_lens end
	local focal = M.WIDTH * 0.5 / math.tan(fov * 0.5)
	local center = (M.WIDTH + 1) * 0.5
	local lens = {fov = fov, focal = focal, center = center, slopes = {}, lengths = {}}
	for column = 1, M.WIDTH do
		local slope = (column - center) / focal
		lens.slopes[column] = slope
		lens.lengths[column] = math.sqrt(1 + slope * slope)
	end
	cached_lens = lens
	return lens
end

function M.coordinates(player, x, y)
	local dx, dy = x - player.x, y - player.y
	return dx * player.facing_x + dy * player.facing_y,
		dy * player.facing_x - dx * player.facing_y
end

return M

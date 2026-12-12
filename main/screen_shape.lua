-- Convex image geometry. A representative stroke is fitted to the visible
-- projected shape; its direction never depends on the entity's kind.
local M={}
local EPS=0.000001
local function cross(a,b,c)
	return (b.x-a.x)*(c.y-a.y)-(b.y-a.y)*(c.x-a.x)
end

function M.hull(points)
	local sorted={}
	for _,p in ipairs(points) do sorted[#sorted+1]={x=p.x,y=p.y} end
	table.sort(sorted,function(a,b) return a.x<b.x or (a.x==b.x and a.y<b.y) end)
	local unique={}
	for _,p in ipairs(sorted) do
		local last=unique[#unique]
		if not last or math.abs(p.x-last.x)>EPS or math.abs(p.y-last.y)>EPS then unique[#unique+1]=p end
	end
	if #unique<3 then return unique end
	local lower,upper={},{}
	for _,p in ipairs(unique) do
		while #lower>=2 and cross(lower[#lower-1],lower[#lower],p)<=EPS do table.remove(lower) end
		lower[#lower+1]=p
	end
	for i=#unique,1,-1 do
		local p=unique[i]
		while #upper>=2 and cross(upper[#upper-1],upper[#upper],p)<=EPS do table.remove(upper) end
		upper[#upper+1]=p
	end
	table.remove(lower); table.remove(upper)
	for _,p in ipairs(upper) do lower[#lower+1]=p end
	return lower
end

-- All image hulls have positive signed area. Keep one side of a clip edge.
local function half_plane(poly,a,b,inside)
	local result={}
	if #poly==0 then return result end
	local previous=poly[#poly]
	local dp=cross(a,b,previous)*(inside and 1 or -1)
	for _,current in ipairs(poly) do
		local dc=cross(a,b,current)*(inside and 1 or -1)
		local previous_in,current_in=dp>=-EPS,dc>=-EPS
		if previous_in~=current_in then
			local t=dp/(dp-dc)
			result[#result+1]={x=previous.x+(current.x-previous.x)*t,y=previous.y+(current.y-previous.y)*t}
		end
		if current_in then result[#result+1]=current end
		previous,dp=current,dc
	end
	return result
end

function M.intersect(poly,clip)
	for i,a in ipairs(clip) do
		poly=half_plane(poly,a,clip[i%#clip+1],true)
		if #poly==0 then break end
	end
	return poly
end

function M.subtract(poly,clip)
	local pieces={}
	for i,a in ipairs(clip) do
		local b=clip[i%#clip+1]
		local outside=half_plane(poly,a,b,false)
		if M.moments(outside) then pieces[#pieces+1]=outside end
		poly=half_plane(poly,a,b,true)
		if #poly<3 then break end
	end
	return pieces
end

-- Exact area moments avoid pixel-grid jitter while moving or turning.
function M.moments(poly)
	if #poly<3 then return nil end
	local twice_area,sx,sy,sxx,syy,sxy=0,0,0,0,0,0
	for i,p in ipairs(poly) do
		local q=poly[i%#poly+1]
		local c=p.x*q.y-q.x*p.y
		twice_area=twice_area+c
		sx,sy=sx+(p.x+q.x)*c,sy+(p.y+q.y)*c
		sxx=sxx+(p.x*p.x+p.x*q.x+q.x*q.x)*c
		syy=syy+(p.y*p.y+p.y*q.y+q.y*q.y)*c
		sxy=sxy+(2*p.x*p.y+p.x*q.y+q.x*p.y+2*q.x*q.y)*c
	end
	if twice_area<EPS then return nil end
	local area=twice_area*0.5
	return {area=area,x=sx/(6*area),y=sy/(6*area),
		xx=sxx/(12*area),yy=syy/(12*area),xy=sxy/(24*area)}
end

local function principal(regions)
	local weight,x,y,xx,yy,xy=0,0,0,0,0,0
	for _,region in ipairs(regions) do
		local m=M.moments(region)
		if m then
			local w=m.area
			weight,x,y=weight+w,x+m.x*w,y+m.y*w
			xx,yy,xy=xx+m.xx*w,yy+m.yy*w,xy+m.xy*w
		end
	end
	if weight<EPS then return nil end
	x,y=x/weight,y/weight
	local vx,vy,cov=math.max(0,xx/weight-x*x),math.max(0,yy/weight-y*y),xy/weight-x*y
	local angle=0.5*math.atan2(2*cov,vx-vy)
	return x,y,math.cos(angle),math.sin(angle),weight
end

-- Intersect the principal axis with the visible image polygons. Keep a single
-- continuous interval so a line cannot bridge an occluding foreground object.
local function axis_interval(regions,x,y,dx,dy)
	local intervals={}
	for _,poly in ipairs(regions) do
		local lo,hi=-math.huge,math.huge
		for i,a in ipairs(poly) do
			local b=poly[i%#poly+1]
			local c=(b.x-a.x)*(y-a.y)-(b.y-a.y)*(x-a.x)
			local d=(b.x-a.x)*dy-(b.y-a.y)*dx
			if math.abs(d)<EPS then
				if c< -EPS then lo,hi=1,0; break end
			elseif d>0 then lo=math.max(lo,-c/d)
			else hi=math.min(hi,-c/d) end
			if lo>hi then break end
		end
		if lo<=hi and lo> -math.huge and hi<math.huge then intervals[#intervals+1]={lo,hi} end
	end
	table.sort(intervals,function(a,b) return a[1]<b[1] end)
	local merged={}
	for _,interval in ipairs(intervals) do
		local last=merged[#merged]
		if last and interval[1]<=last[2]+EPS then last[2]=math.max(last[2],interval[2])
		else merged[#merged+1]={interval[1],interval[2]} end
	end
	local best
	for _,interval in ipairs(merged) do
		if not best or interval[2]-interval[1]>best[2]-best[1] then best=interval end
	end
	if best then return best[1],best[2] end
end

function M.fit(regions)
	local x,y,dx,dy,area=principal(regions)
	if not x then return nil end
	local lo,hi=axis_interval(regions,x,y,dx,dy)
	if not lo or hi-lo<1 then
		-- A centroid may fall inside an occlusion hole. Refit the largest
		-- surviving region rather than joining disconnected visible pieces.
		local largest,best_area=nil,0
		for _,poly in ipairs(regions) do
			local m=M.moments(poly)
			if m and m.area>best_area then largest,best_area=poly,m.area end
		end
		if not largest then return nil end
		x,y,dx,dy=principal({largest})
		lo,hi=axis_interval({largest},x,y,dx,dy)
	end
	if not lo then return nil end
	return {x1=x+dx*lo,y1=y+dy*lo,x2=x+dx*hi,y2=y+dy*hi,
		length=hi-lo,point=hi-lo<=4,area=area}
end

return M

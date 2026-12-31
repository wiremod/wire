-- Compatibility Global

if not WireLib then return end

WireAddon = 1

local ents = ents
local timer = timer
local string = string
local math_clamp = math.Clamp
local table = table
local hook = hook
local concommand = concommand
local Msg = Msg
local MsgN = MsgN
local pairs = pairs
local ipairs = ipairs
local IsValid = IsValid
local tostring = tostring
local Vector = Vector
local Color = Color

local isvector, isnumber, istable, isstring, isangle, isentity, IsColor = isvector, isnumber, istable, isstring, isangle, isentity, IsColor

local HasPorts = WireLib.HasPorts -- Very important for checks!
local entIsValid = FindMetaTable("Entity").IsValid
local entGetTable = FindMetaTable("Entity").GetTable

function WireLib.PortComparator(a,b)
	return a.Num < b.Num
end

-- Allow to specify the description and type, like "Name (Description) [TYPE]"
local function ParsePortName(namedesctype, fbtype, fbdesc)
	local namedesc, tp = string.match(namedesctype, "^(.+) %[(.+)%]$")
	if not namedesc then
		namedesc = namedesctype
		tp = fbtype
	end

	local name, desc = string.match(namedesc, "^(.+) %((.*)%)$")
	if not name then
		name = namedesc
		desc = fbdesc
	end
	return name, desc, tp
end

local CurLink = {}
local CurTime = CurTime

-- helper function that pcalls an input
function WireLib.TriggerInput(ent, name, value, ...)
	if not entIsValid(ent) or not HasPorts(ent) then return end

	local entTbl = entGetTable(ent)
	local inputs = entTbl.Inputs

	if not inputs then return end

	local input = inputs[name]
	if not input then return end

	local ty = WireLib.DT[input.Type]
	if ty and not ty.Validator(value) then
		-- Not copying here is fine since data types are immutable outside E2.
		value = ty.Zero()
	end

	input.Value = value
	local triggerInput = entTbl.TriggerInput
	if not triggerInput then return end

	-- Limit inputs the same way outputs are limited.
	-- This is in case a wire input would somehow trigger itself and stack overflow.
	-- Notably this happens with E2 (postexecute hook), but adding this here in case other wire components do it in the future.
	local now = CurTime()
	if input.TriggerTime ~= now then
		input.TriggerTime = now
		input.TriggerLimit = 8
	elseif input.TriggerLimit <= 0 then
		return
	else
		input.TriggerLimit = input.TriggerLimit - 1
	end

	local ok = ProtectedCall(triggerInput, ent, name, value, ...)

	if not ok then
		local ply = WireLib.GetOwner(ent)

		if IsValid(ply) then
			WireLib.ClientError("Wire error (" .. tostring(ent) .. ")", ply)
		end
	end
end

local newE2Table = WireLib.E2Table.New

--- Array of data types for Wiremod.
---@type table<string, { Zero: (fun(): any), Validator: (fun(val: any): boolean) }>
WireLib.DT = {
	NORMAL = {
		Zero = function()
			return 0
		end,
		Validator = isnumber
	},	-- Numbers
	VECTOR = {
		Zero = Vector,
		Validator = isvector
	},
	VECTOR2 = {
		Zero = function()
			return { 0, 0 }
		end,
		Validator = function(v2)
			return istable(v2)
				and isnumber(v2[1])
				and isnumber(v2[2])
		end
	},
	VECTOR4 = {
		Zero = function()
			return { 0, 0, 0, 0 }
		end,
		Validator = function(v4)
			return istable(v4)
				and isnumber(v4[1])
				and isnumber(v4[2])
				and isnumber(v4[3])
				and isnumber(v4[4])
		end
	},
	ANGLE = {
		Zero = Angle,
		Validator = isangle
	},
	COLOR = {
		Zero = function()
			return Color(0, 0, 0)
		end,
		Validator = IsColor
	},
	ENTITY = {
		Zero = function()
			return NULL
		end,
		Validator = isentity
	},
	STRING = {
		Zero = function()
			return ""
		end,
		Validator = isstring
	},
	TABLE = {
		Zero = function()
			return newE2Table()
		end,
		Validator = function(t)
			return istable(t)
				and istable(t.n)
				and istable(t.ntypes)
				and istable(t.s)
				and istable(t.stypes)
				and isnumber(t.size)
		end
	},
	BIDIRTABLE = {
		Zero = function()
			return { n = {}, ntypes = {}, s = {}, stypes = {}, size = 0 }
		end,
		Validator = function(t)
			return istable(t)
				and istable(t.n)
				and istable(t.ntypes)
				and istable(t.s)
				and istable(t.stypes)
				and isnumber(t.size)
		end,
		BiDir = true
	},
	ANY = {
		Zero = function()
			return 0
		end,
		Validator = function()
			return true
		end
	},
	ARRAY = {
		Zero = function()
			return {}
		end,
		Validator = istable
	},
	BIDIRARRAY = {
		Zero = function()
			return {}
		end,
		Validator = istable,
		BiDir = true
	},
	QUATERNION = {
	Zero = function()
		return {0, 0, 0, 0} -- identity quaternion
	end,
	Validator = function(q)
		return istable(q)
			and isnumber(q[1])
			and isnumber(q[2])
			and isnumber(q[3])
			and isnumber(q[4])
	end
	},
}

WireLib.Quaternion = {}

do
	local Q = WireLib.Quaternion

	local abs = math.abs
	local Round = math.Round
	local sqrt = math.sqrt
	local exp = math.exp
	local log = math.log
	local sin = math.sin
	local cos = math.cos
	local acos = math.acos

	local deg2rad = math.pi / 180
	local rad2deg = 180 / math.pi

	local function qnew(r, i, j, k)
		return { r or 0, i or 0, j or 0, k or 0 }
	end

	local function format(value)
		local r = ""
		local i = ""
		local j = ""
		local k = ""
		local dbginfo

		if abs(value[1]) > 0.0005 then
			r = Round(value[1] * 1000) / 1000
		end
		dbginfo = r

		if abs(value[2]) > 0.0005 then
			i = tostring(Round(value[2] * 1000) / 1000)
			if string.sub(i, 1, 1) ~= "-" and dbginfo ~= "" then i = "+" .. i end
			i = i .. "i"
		end
		dbginfo = dbginfo .. i

		if abs(value[3]) > 0.0005 then
			j = tostring(Round(value[3] * 1000) / 1000)
			if string.sub(j, 1, 1) ~= "-" and dbginfo ~= "" then j = "+" .. j end
			j = j .. "j"
		end
		dbginfo = dbginfo .. j

		if abs(value[4]) > 0.0005 then
			k = tostring(Round(value[4] * 1000) / 1000)
			if string.sub(k, 1, 1) ~= "-" and dbginfo ~= "" then k = "+" .. k end
			k = k .. "k"
		end
		dbginfo = dbginfo .. k

		if dbginfo == "" then dbginfo = "0" end
		return dbginfo
	end

	local function qmul(lhs, rhs)
		local lhs1, lhs2, lhs3, lhs4 = lhs[1], lhs[2], lhs[3], lhs[4]
		local rhs1, rhs2, rhs3, rhs4 = rhs[1], rhs[2], rhs[3], rhs[4]
		return {
			lhs1 * rhs1 - lhs2 * rhs2 - lhs3 * rhs3 - lhs4 * rhs4,
			lhs1 * rhs2 + lhs2 * rhs1 + lhs3 * rhs4 - lhs4 * rhs3,
			lhs1 * rhs3 + lhs3 * rhs1 + lhs4 * rhs2 - lhs2 * rhs4,
			lhs1 * rhs4 + lhs4 * rhs1 + lhs2 * rhs3 - lhs3 * rhs2
		}
	end

	local function qexp(q)
		local m = sqrt(q[2] * q[2] + q[3] * q[3] + q[4] * q[4])
		local u
		if m ~= 0 then
			u = { q[2] * sin(m) / m, q[3] * sin(m) / m, q[4] * sin(m) / m }
		else
			u = { 0, 0, 0 }
		end
		local r = exp(q[1])
		return { r * cos(m), r * u[1], r * u[2], r * u[3] }
	end

	local function qlog(q)
		local l = sqrt(q[1] * q[1] + q[2] * q[2] + q[3] * q[3] + q[4] * q[4])
		if l == 0 then return { -1e+100, 0, 0, 0 } end
		local u = { q[1] / l, q[2] / l, q[3] / l, q[4] / l }
		local a = acos(u[1])
		local m = sqrt(u[2] * u[2] + u[3] * u[3] + u[4] * u[4])
		if abs(m) > 0 then
			return { log(l), a * u[2] / m, a * u[3] / m, a * u[4] / m }
		else
			return { log(l), 0, 0, 0 }
		end
	end

	local function qdot(q1, q2)
		return q1[1] * q2[1] + q1[2] * q2[2] + q1[3] * q2[3] + q1[4] * q2[4]
	end

	local function qgetnormalized(q)
		local len = sqrt(q[1] ^ 2 + q[2] ^ 2 + q[3] ^ 2 + q[4] ^ 2)
		if len == 0 then return qnew(0, 0, 0, 0) end
		return { q[1] / len, q[2] / len, q[3] / len, q[4] / len }
	end

	local function qnormalize(q)
		local len = sqrt(q[1] ^ 2 + q[2] ^ 2 + q[3] ^ 2 + q[4] ^ 2)
		if len == 0 then
			q[1], q[2], q[3], q[4] = 0, 0, 0, 0
			return q
		end
		q[1] = q[1] / len
		q[2] = q[2] / len
		q[3] = q[3] / len
		q[4] = q[4] / len
		return q
	end

	function Q.New(r, i, j, k)
		return qnew(r, i, j, k)
	end

	function Q.Zero()
		return qnew(0, 0, 0, 0)
	end

	function Q.Identity()
		return qnew(1, 0, 0, 0)
	end

	function Q.FromComplex(c)
		return { c[1], c[2], 0, 0 }
	end

	function Q.FromVector(v)
		return { 0, v[1], v[2], v[3] }
	end

	function Q.ToVector(q)
		return Vector(q[2], q[3], q[4])
	end

	function Q.Add(a, b)
		return { a[1] + b[1], a[2] + b[2], a[3] + b[3], a[4] + b[4] }
	end

	function Q.Sub(a, b)
		return { a[1] - b[1], a[2] - b[2], a[3] - b[3], a[4] - b[4] }
	end

	function Q.Neg(q)
		return { -q[1], -q[2], -q[3], -q[4] }
	end

	function Q.Scale(q, n)
		return { q[1] * n, q[2] * n, q[3] * n, q[4] * n }
	end

	function Q.Mul(a, b)
		return qmul(a, b)
	end

	function Q.DivideByNumber(q, n)
		return { q[1] / n, q[2] / n, q[3] / n, q[4] / n }
	end

	function Q.NumberDivide(n, q)
		local q1, q2, q3, q4 = q[1], q[2], q[3], q[4]
		local l = q1 * q1 + q2 * q2 + q3 * q3 + q4 * q4
		return {
			(n * q1) / l,
			(-n * q2) / l,
			(-n * q3) / l,
			(-n * q4) / l
		}
	end

	function Q.Divide(a, b)
		local a1, a2, a3, a4 = a[1], a[2], a[3], a[4]
		local b1, b2, b3, b4 = b[1], b[2], b[3], b[4]
		local l = b1 * b1 + b2 * b2 + b3 * b3 + b4 * b4
		return {
			(a1 * b1 + a2 * b2 + a3 * b3 + a4 * b4) / l,
			(-a1 * b2 + a2 * b1 - a3 * b4 + a4 * b3) / l,
			(-a1 * b3 + a3 * b1 - a4 * b2 + a2 * b4) / l,
			(-a1 * b4 + a4 * b1 - a2 * b3 + a3 * b2) / l
		}
	end

	function Q.NumberPower(base, exponent)
		if base == 0 then return qnew(0, 0, 0, 0) end
		local l = log(base)
		return qexp({ l * exponent[1], l * exponent[2], l * exponent[3], l * exponent[4] })
	end

	function Q.Power(base, exponent)
		local l = qlog(base)
		return qexp({ l[1] * exponent, l[2] * exponent, l[3] * exponent, l[4] * exponent })
	end

	function Q.Dot(q1, q2)
		return qdot(q1, q2)
	end

	function Q.GetNormalized(q)
		return qgetnormalized(q)
	end

	function Q.Normalize(q)
		return qnormalize(q)
	end

	--- Converts angle table {p, y, r} to a quaternion
	function Q.Quat(ang)
		local p, y, r = ang[1], ang[2], ang[3]
		p = p * deg2rad * 0.5
		y = y * deg2rad * 0.5
		r = r * deg2rad * 0.5
		local qr = { cos(r), sin(r), 0, 0 }
		local qp = { cos(p), 0, sin(p), 0 }
		local qy = { cos(y), 0, 0, sin(y) }
		return qmul(qy, qmul(qp, qr))
	end

	function Q.QuatFromVectors(forward, up)
		local x = Vector(forward[1], forward[2], forward[3])
		local z = Vector(up[1], up[2], up[3])
		local y = z:Cross(x):GetNormalized()

		local ang = x:Angle()
		if ang.p > 180 then ang.p = ang.p - 360 end
		if ang.y > 180 then ang.y = ang.y - 360 end

		local yyaw = Vector(0, 1, 0)
		yyaw:Rotate(Angle(0, ang.y, 0))

		local roll = acos(math_clamp(y:Dot(yyaw), -1, 1)) * rad2deg

		local dot = y.z
		if dot < 0 then roll = -roll end

		local p, yy, r = ang.p, ang.y, roll
		p = p * deg2rad * 0.5
		yy = yy * deg2rad * 0.5
		r = r * deg2rad * 0.5
		local qr = { cos(r), sin(r), 0, 0 }
		local qp = { cos(p), 0, sin(p), 0 }
		local qy = { cos(yy), 0, 0, sin(yy) }
		return qmul(qy, qmul(qp, qr))
	end

	--- Converts angle of an entity to a quaternion
	function Q.QuatFromEntity(ent)
		if not IsValid(ent) then
			return qnew(0, 0, 0, 0)
		end
		local ang = ent:GetAngles()
		local p, y, r = ang.p, ang.y, ang.r
		p = p * deg2rad * 0.5
		y = y * deg2rad * 0.5
		r = r * deg2rad * 0.5
		local qr = { cos(r), sin(r), 0, 0 }
		local qp = { cos(p), 0, sin(p), 0 }
		local qy = { cos(y), 0, 0, sin(y) }
		return qmul(qy, qmul(qp, qr))
	end

	--- Returns absolute value (magnitude) of quaternion
	function Q.Abs(q)
		return sqrt(q[1] * q[1] + q[2] * q[2] + q[3] * q[3] + q[4] * q[4])
	end

	--- Returns the conjugate of a quaternion
	function Q.Conj(q)
		return { q[1], -q[2], -q[3], -q[4] }
	end

	--- Returns the inverse of a quaternion
	function Q.Inv(q)
		local l = q[1] * q[1] + q[2] * q[2] + q[3] * q[3] + q[4] * q[4]
		if l == 0 then return qnew(0, 0, 0, 0) end
		return { q[1] / l, -q[2] / l, -q[3] / l, -q[4] / l }
	end

	--- Raises Euler's constant e to the power of quaternion q
	function Q.Exp(q)
		return qexp(q)
	end

	--- Calculates natural logarithm of quaternion q
	function Q.Log(q)
		return qlog(q)
	end

	--- Changes quaternion so that the represented rotation is by an angle between 0 and 180 degrees
	function Q.Mod(q)
		if q[1] < 0 then
			return { -q[1], -q[2], -q[3], -q[4] }
		end
		return { q[1], q[2], q[3], q[4] }
	end

	--- Performs spherical linear interpolation between q0 and q1
	function Q.Slerp(q0, q1, t)
		local dot = qdot(q0, q1)

		if dot < 0 then
			q1 = { -q1[1], -q1[2], -q1[3], -q1[4] }
			dot = -dot
		end

		if dot > 0.9995 then
			local lerped = {
				q0[1] + t * (q1[1] - q0[1]),
				q0[2] + t * (q1[2] - q0[2]),
				q0[3] + t * (q1[3] - q0[3]),
				q0[4] + t * (q1[4] - q0[4]),
			}
			qnormalize(lerped)
			return lerped
		end

		local theta_0 = acos(dot)
		local theta = theta_0 * t
		local sin_theta = sin(theta)
		local sin_theta_0 = sin(theta_0)

		local s0 = cos(theta) - dot * sin_theta / sin_theta_0
		local s1 = sin_theta / sin_theta_0

		local slerped = {
			q0[1] * s0 + q1[1] * s1,
			q0[2] * s0 + q1[2] * s1,
			q0[3] * s0 + q1[3] * s1,
			q0[4] * s0 + q1[4] * s1,
		}
		qnormalize(slerped)
		return slerped
	end

	--- Performs normalized linear interpolation between q0 and q1
	function Q.Nlerp(q0, q1, t)
		local t1 = 1 - t
		local q2
		if qdot(q0, q1) < 0 then
			q2 = { q0[1] * t1 - q1[1] * t, q0[2] * t1 - q1[2] * t, q0[3] * t1 - q1[3] * t, q0[4] * t1 - q1[4] * t }
		else
			q2 = { q0[1] * t1 + q1[1] * t, q0[2] * t1 + q1[2] * t, q0[3] * t1 + q1[3] * t, q0[4] * t1 + q1[4] * t }
		end
		qnormalize(q2)
		return q2
	end

	function Q.Forward(q)
		local q1, q2, q3, q4 = q[1], q[2], q[3], q[4]
		local t3, t4 = q3 * 2, q4 * 2
		return Vector(
			q1 * q1 + q2 * q2 - q3 * q3 - q4 * q4,
			t3 * q2 + t4 * q1,
			t4 * q2 - t3 * q1
		)
	end

	function Q.Right(q)
		local q1, q2, q3, q4 = q[1], q[2], q[3], q[4]
		local t2, t3, t4 = q2 * 2, q3 * 2, q4 * 2
		return Vector(
			t4 * q1 - t2 * q3,
			q2 * q2 - q1 * q1 + q4 * q4 - q3 * q3,
			- t2 * q1 - t3 * q4
		)
	end

	function Q.Up(q)
		local q1, q2, q3, q4 = q[1], q[2], q[3], q[4]
		local t2, t3 = q2 * 2, q3 * 2
		return Vector(
			t3 * q1 + t2 * q4,
			t3 * q4 - t2 * q1,
			q1 * q1 - q2 * q2 - q3 * q3 + q4 * q4
		)
	end

	--- Returns quaternion for rotation about axis by angle (in degrees)
	function Q.Rotation(axis, ang)
		local ax = Vector(axis[1], axis[2], axis[3])
		ax:Normalize()
		local ang2 = ang * deg2rad * 0.5
		return { cos(ang2), ax.x * sin(ang2), ax.y * sin(ang2), ax.z * sin(ang2) }
	end

	function Q.RotationFromVector(rv1)
		local angSquared = rv1[1] * rv1[1] + rv1[2] * rv1[2] + rv1[3] * rv1[3]
		if angSquared == 0 then return qnew(1, 0, 0, 0) end
		local len = sqrt(angSquared)
		local ang = (len + 180) % 360 - 180
		local ang2 = ang * deg2rad * 0.5
		local sang2len = sin(ang2) / len
		return { cos(ang2), rv1[1] * sang2len, rv1[2] * sang2len, rv1[3] * sang2len }
	end

	function Q.RotationAngle(q)
		local l2 = q[1] * q[1] + q[2] * q[2] + q[3] * q[3] + q[4] * q[4]
		if l2 == 0 then return 0 end
		local l = sqrt(l2)
		local ang = 2 * acos(math_clamp(q[1] / l, -1, 1)) * rad2deg
		if ang > 180 then ang = ang - 360 end
		return ang
	end

	function Q.RotationAxis(q)
		local m2 = q[2] * q[2] + q[3] * q[3] + q[4] * q[4]
		if m2 == 0 then return Vector(0, 0, 1) end
		local m = sqrt(m2)
		return Vector(q[2] / m, q[3] / m, q[4] / m)
	end

	function Q.RotationVector(q)
		local l2 = q[1] * q[1] + q[2] * q[2] + q[3] * q[3] + q[4] * q[4]
		local m2 = math.max(q[2] * q[2] + q[3] * q[3] + q[4] * q[4], 0)
		if l2 == 0 or m2 == 0 then return Vector(0, 0, 0) end
		local s = 2 * acos(math_clamp(q[1] / sqrt(l2), -1, 1)) * rad2deg
		if s > 180 then s = s - 360 end
		s = s / sqrt(m2)
		return Vector(q[2] * s, q[3] * s, q[4] * s)
	end

	function Q.ToMatrix(q)
		local w, x, y, z = q[1], q[2], q[3], q[4]
		return {
			1 - 2 * y * y - 2 * z * z, 2 * x * y - 2 * z * w, 2 * x * z + 2 * y * w,
			2 * x * y + 2 * z * w, 1 - 2 * x * x - 2 * z * z, 2 * y * z - 2 * x * w,
			2 * x * z - 2 * y * w, 2 * y * z + 2 * x * w, 1 - 2 * x * x - 2 * y * y
		}
	end

	function Q.ToAngle(q)
		local l = sqrt(q[1] * q[1] + q[2] * q[2] + q[3] * q[3] + q[4] * q[4])
		if l == 0 then return Angle(0, 0, 0) end
		local q1, q2, q3, q4 = q[1] / l, q[2] / l, q[3] / l, q[4] / l

		local x = Vector(
			q1 * q1 + q2 * q2 - q3 * q3 - q4 * q4,
			2 * q3 * q2 + 2 * q4 * q1,
			2 * q4 * q2 - 2 * q3 * q1
		)

		local y = Vector(
			2 * q2 * q3 - 2 * q4 * q1,
			q1 * q1 - q2 * q2 + q3 * q3 - q4 * q4,
			2 * q2 * q1 + 2 * q3 * q4
		)

		local ang = x:Angle()
		if ang.p > 180 then ang.p = ang.p - 360 end
		if ang.y > 180 then ang.y = ang.y - 360 end

		local yyaw = Vector(0, 1, 0)
		yyaw:Rotate(Angle(0, ang.y, 0))

		local roll = acos(math_clamp(y:Dot(yyaw), -1, 1)) * rad2deg

		local dot = q2 * q1 + q3 * q4
		if dot < 0 then roll = -roll end

		return Angle(ang.p, ang.y, roll)
	end

	function Q.Normalized(q)
		return qgetnormalized(q)
	end

	function Q.ToString(q)
		return format(q)
	end
end

--- Conversion factors for unit conversion gates and E2 functions.
--- Each value represents the factor to convert from natural units to this unit.
--- Natural units: inches for length/speed, kilograms for weight.
---
--- Unit abbreviations:
---   u   - Source unit (1 Source Unit = 0.75 inches)
---         See: http://developer.valvesoftware.com/wiki/Dimensions#Map_Grid_Units:_quick_reference
---   mm  - millimeter
---   cm  - centimeter
---   dm  - decimeter
---   m   - meter
---   km  - kilometer
---   in  - inch
---   ft  - foot
---   yd  - yard
---   mi  - mile
---   nmi - nautical mile
---   g   - gram
---   kg  - kilogram
---   t   - tonne
---   oz  - ounce
---   lb  - pound
---@type table<string, table<string, number>>
WireLib.UnitConv = {
    --- Speed units (natural unit: in/s)
    speed = {
        ["u/s"]   = 1 / 0.75,
        ["u/m"]   = 60 * (1 / 0.75),
        ["u/h"]   = 3600 * (1 / 0.75),
        ["mm/s"]  = 25.4,
        ["cm/s"]  = 2.54,
        ["dm/s"]  = 0.254,
        ["m/s"]   = 0.0254,
        ["km/s"]  = 0.0000254,
        ["in/s"]  = 1,
        ["ft/s"]  = 1 / 12,
        ["yd/s"]  = 1 / 36,
        ["mi/s"]  = 1 / 63360,
        ["nmi/s"] = 127 / 9260000,
        ["mm/m"]  = 60 * 25.4,
        ["cm/m"]  = 60 * 2.54,
        ["dm/m"]  = 60 * 0.254,
        ["m/m"]   = 60 * 0.0254,
        ["km/m"]  = 60 * 0.0000254,
        ["in/m"]  = 60,
        ["ft/m"]  = 60 / 12,
        ["yd/m"]  = 60 / 36,
        ["mi/m"]  = 60 / 63360,
        ["nmi/m"] = 60 * 127 / 9260000,
        ["mm/h"]  = 3600 * 25.4,
        ["cm/h"]  = 3600 * 2.54,
        ["dm/h"]  = 3600 * 0.254,
        ["m/h"]   = 3600 * 0.0254,
        ["km/h"]  = 3600 * 0.0000254,
        ["in/h"]  = 3600,
        ["ft/h"]  = 3600 / 12,
        ["yd/h"]  = 3600 / 36,
        ["mi/h"]  = 3600 / 63360,
        ["nmi/h"] = 3600 * 127 / 9260000,
        ["mph"]   = 3600 / 63360,
        ["knots"] = 3600 * 127 / 9260000,
        ["mach"]  = 0.0254 / 295,
    },
    --- Length units (natural unit: inches)
    length = {
        ["u"]   = 1 / 0.75,
        ["mm"]  = 25.4,
        ["cm"]  = 2.54,
        ["dm"]  = 0.254,
        ["m"]   = 0.0254,
        ["km"]  = 0.0000254,
        ["in"]  = 1,
        ["ft"]  = 1 / 12,
        ["yd"]  = 1 / 36,
        ["mi"]  = 1 / 63360,
        ["nmi"] = 127 / 9260000,
    },
    --- Weight units (natural unit: kilograms)
    weight = {
        ["g"]  = 1000,
        ["kg"] = 1,
        ["t"]  = 0.001,
        ["oz"] = 1 / 0.028349523125,
        ["lb"] = 1 / 0.45359237,
    },
}

--- Converts a value from Source units to the specified unit.
--- Returns nil if the unit is unknown.
---@param unit string
---@param value number
---@return number|nil
function WireLib.ToUnit(unit, value)
    for category, factors in pairs(WireLib.UnitConv) do
        if factors[unit] then
            if category == "length" or category == "speed" then
                value = value * 0.75
            end

            return value * factors[unit]
        end
    end
end

--- Converts a value from the specified unit to Source units.
--- Returns nil if the unit is unknown.
---@param unit string
---@param value number
---@return number|nil
function WireLib.FromUnit(unit, value)
    for category, factors in pairs(WireLib.UnitConv) do
        if factors[unit] then
            if category == "length" or category == "speed" then
                value = value / 0.75
            end

            return value / factors[unit]
        end
    end
end

--- Returns the conversion factor between two units.
--- Returns nil if units are unknown or of different types.
---@param from string
---@param to string
---@return number|nil
function WireLib.ConvertUnit(from, to)
    for _, tbl in pairs(WireLib.UnitConv) do
        if tbl[from] and tbl[to] then
            return tbl[to] / tbl[from]
        end
    end
    return nil
end

--- Gets default value of a WireLib type.
--- Assumes `type` is a valid string type in the WireLib.DT table.
--- For example `VECTOR` / `NORMAL` / `ARRAY`
---@param type string
function WireLib.GetDefaultForType(type)
	return WireLib.DT[type].Zero()
end

function WireLib.CreateSpecialInputs(ent, names, types, descs)
	types = types or {}
	descs = descs or {}
	local ent_ports = {}
	ent.Inputs = ent_ports
	for n,v in pairs(names) do
		local name, desc, tp = ParsePortName(v, types[n] or "NORMAL", descs and descs[n])

		local port = {
			Entity = ent,
			Name = name,
			Desc = desc,
			Type = tp,
			Value = WireLib.GetDefaultForType(tp),
			Material = "tripmine_laser",
			Color = Color(255, 255, 255, 255),
			Width = 1,
			Num = n,
		}

		ent_ports[name] = port
	end

	WireLib._SetInputs(ent)

	return ent_ports
end

function WireLib.CreateSpecialOutputs(ent, names, types, descs)
	types = types or {}
	descs = descs or {}
	local ent_ports = {}
	ent.Outputs = ent_ports
	for n,v in pairs(names) do
		local name, desc, tp = ParsePortName(v, types[n] or "NORMAL", descs and descs[n])

		local port = {
			Entity = ent,
			Name = name,
			Desc = desc,
			Type = tp,
			Value = WireLib.GetDefaultForType(tp),
			Connected = {},
			TriggerLimit = 8,
			Num = n,
		}

		ent_ports[name] = port
	end

	WireLib._SetOutputs(ent)

	return ent_ports
end

function WireLib.AdjustSpecialInputs(ent, names, types, descs)
	types = types or {}
	descs = descs or {}

	local ent_ports = ent.Inputs
	if not ent_ports then ent_ports = {} ent.Inputs = ent_ports end

	for n,v in ipairs(names) do
		local name, desc, tp = ParsePortName(v, types[n] or "NORMAL", descs and descs[n])

		if (ent_ports[name]) then
			if tp ~= ent_ports[name].Type then
				timer.Simple(0, function() WireLib.Link_Clear(ent, name) end)
				ent_ports[name].Value = WireLib.GetDefaultForType(tp)
				ent_ports[name].Type = tp
			end
			ent_ports[name].Keep = true
			ent_ports[name].Num = n
			ent_ports[name].Desc = desc
		else
			local port = {
				Entity = ent,
				Name = name,
				Desc = desc,
				Type = tp,
				Value = WireLib.GetDefaultForType(tp),
				Material = "tripmine_laser",
				Color = Color(255, 255, 255, 255),
				Width = 1,
				Keep = true,
				Num = n,
			}

			ent_ports[name] = port
		end
	end

	for portname,port in pairs(ent_ports) do
		if (port.Keep) then
			port.Keep = nil
		else
			WireLib.Link_Clear(ent, portname)

			ent_ports[portname] = nil
		end
	end

	WireLib._SetInputs(ent)

	return ent_ports
end


function WireLib.AdjustSpecialOutputs(ent, names, types, descs)
	types = types or {}
	descs = descs or {}

	local ent_ports = ent.Outputs
	if not ent_ports then ent_ports = {} ent.Outputs = ent_ports end

	local ent_mods = ent.EntityMods
	if ent_mods then
		local n = #names
		if ent_mods.CreateEntityOutput then
			n = n + 1

			names[n] = "entity"
			types[n] = "ENTITY"
		end
		if ent_mods.CreateWirelinkOutput then
			n = n + 1

			names[n] = "wirelink"
			types[n] = "WIRELINK"
		end
	end


	for n, v in ipairs(names) do
		local name, desc, tp = ParsePortName(v, types[n] or "NORMAL", descs and descs[n])

		local port = ent_ports[name]
		if port then
			if tp ~= port.Type then
				WireLib.DisconnectOutput(ent, name)
				port.Type = tp
			end
			port.Keep = true
			port.Num = n
			port.Desc = desc
		else
			port = {
				Keep = true,
				Name = name,
				Desc = desc,
				Type = tp,
				Value = WireLib.GetDefaultForType(tp),
				Connected = {},
				TriggerLimit = 8,
				Num = n,
			}

			ent_ports[name] = port
		end
	end

	for portname,port in pairs(ent_ports) do
		if (port.Keep) then
			port.Keep = nil
		else
			WireLib.DisconnectOutput(ent, portname)
			WireLib.RemoveOutPort(ent, portname)
			ent_ports[portname] = nil
		end
	end

	WireLib._SetOutputs(ent)

	return ent_ports
end

--- Disconnects all wires from the given output.
function WireLib.DisconnectOutput(entity, output_name)
	local output = entity.Outputs[output_name]
	if output == nil then return end
	for _, input in pairs_consume(output.Connected) do
		if IsValid(input.Entity) then
			WireLib.Link_Clear(input.Entity, input.Name)
		end
	end
end

function WireLib.RetypeInputs(ent, iname, itype, descs)
	if not HasPorts(ent) then return end

	local ent_ports = ent.Inputs
	if (not ent_ports[iname]) or (not itype) then return end
	if itype ~= ent_ports[iname].Type then
		WireLib.Link_Clear(ent, iname)
		ent_ports[iname].Type = itype
	end
	ent_ports[iname].Desc = descs
	ent_ports[iname].Value = WireLib.GetDefaultForType(itype)

	WireLib._SetInputs(ent)
end


function WireLib.RetypeOutputs(ent, oname, otype, descs)
	if not HasPorts(ent) then return end

	local ent_ports = ent.Outputs
	if (not ent_ports[oname]) or (not otype) then return end
	if otype ~= ent_ports[oname].Type then
		WireLib.DisconnectOutput(ent, oname)
		ent_ports[oname].Type = otype
	end
	ent_ports[oname].Desc = descs
	ent_ports[oname].Value = WireLib.GetDefaultForType(otype)

	WireLib._SetOutputs(ent)
end


-- force_outputs is only needed for existing components to allow them to be updated
function WireLib.Restored(ent, force_outputs)
	if not HasPorts(ent) then return end

	local ent_ports = ent.Inputs
	if (ent_ports) then
		for name,port in pairs(ent_ports) do
			if (not port.Material) then  -- Must be an old save
				port.Name = name

				if (port.Ropes) then
					for _,rope in pairs(port.Ropes) do
						rope:Remove()
					end
					port.Ropes = nil
				end
			end

			port.Entity = ent
			port.Type = port.Type or "NORMAL"
			port.Material = port.Material or "cable/blue_elec"
			port.Color = port.Color or Color(255, 255, 255, 255)
			port.Width = port.Width or 2
			port.StartPos = port.StartPos or Vector(0, 0, 0)
			if port.Src and (not port.Path) then
				port.Path = { { Entity = port.Src, Pos = Vector(0, 0, 0) } }
			end
		end
	end

	local ent_ports = ent.Outputs
	if (ent_ports) then
		for _,port in pairs(ent_ports) do
			port.Entity = ent
			port.Type = port.Type or "NORMAL"
		end
	elseif (force_outputs) then
		ent.Outputs = WireLib.CreateOutputs(ent, force_outputs)
	end
end

local function ClearPorts(ports, ConnectEnt, DontSendToCL, Removing)
	local Valid, EmergencyBreak = true, 0

	-- There is a strange bug, not all the links get removed at once.
	-- It works when you run it multiple times.
	while (Valid and (EmergencyBreak < 32)) do
		local newValid = nil

		for k,v in ipairs(ports) do
			local Ent, Name = v.Entity, v.Name
			if (IsValid(Ent) and (not ConnectEnt or (ConnectEnt == Ent))) then
				local ports = Ent.Inputs
				if (ports) then
					local port = ports[Name]
					if (port) then
						WireLib.Link_Clear(Ent, Name, DontSendToCL, Removing)
						newValid = true
					end
				end
			end
		end

		Valid = newValid
		EmergencyBreak = EmergencyBreak + 1 -- Prevents infinite loops if something goes wrong.
	end
end

-- Set DontUnList to true, if you want to call WireLib._RemoveWire(eid) manually.
-- Usually, you don't need to call this manually

function WireLib.Remove(ent, DontUnList)
	-- Clear the inputs
	local inputs = ent.Inputs

	if inputs then
		for _, inport in pairs(inputs) do
			local source = inport.Src

			if IsValid(source) then
				local outputs = source.Outputs

				if outputs then
					local outport = outputs[inport.SrcId]

					if outport then
						ClearPorts(outport.Connected, ent, true, true)
					end
				end
			end
		end

		ent.Inputs = nil
	end

	-- Clear the outputs
	local outputs = ent.Outputs

	if outputs then
		for _, outport in pairs(outputs) do
			ClearPorts(outport.Connected)
		end

		ent.Outputs = nil
	end

	if not DontUnList then
		WireLib._RemoveWire(ent:EntIndex()) -- Remove entity from the list, so it doesn't count as a wire able entity anymore. Very important for IsWire checks!
	end
end

local function Wire_Link(dst, dstid, src, srcid, path)
	if (not IsValid(dst) or not HasPorts(dst) or not dst.Inputs or not dst.Inputs[dstid]) then
		Msg("Wire_link: Invalid destination!\n")
		return
	end
	if (not IsValid(src) or not HasPorts(src) or not src.Outputs or not src.Outputs[srcid]) then
		Msg("Wire_link: Invalid source!\n")
		return
	end

	local input = dst.Inputs[dstid]
	local output = src.Outputs[srcid]

	if (IsValid(input.Src)) then
		if (input.Src.Outputs) then
			local oldOutput = input.Src.Outputs[input.SrcId]
			if (oldOutput) then
				for k,v in ipairs(oldOutput.Connected) do
					if (v.Entity == dst) and (v.Name == dstid) then
						table.remove(oldOutput.Connected, k)
					end
				end
			end
		end
	end

	input.Src = src
	input.SrcId = srcid
	input.Path = path

	WireLib.Paths.Add(input)
	WireLib._SetLink(input)

	table.insert(output.Connected, { Entity = dst, Name = dstid })

	if dst.OnInputWireLink then
		-- ENT:OnInputWireLink(iName, iType, oEnt, oName, oType)
		dst:OnInputWireLink(dstid, input.Type, src, srcid, output.Type)
	end

	if src.OnOutputWireLink then
		-- ENT:OnOutputWireLink(oName, oType, iEnt, iName, iType)
		src:OnOutputWireLink(srcid, output.Type, dst, dstid, input.Type)
	end

	WireLib.TriggerInput(dst, dstid, output.Value)
end

function WireLib.TriggerOutput(ent, oname, value, iter, force)
	if not entIsValid(ent) then return end
	if not HasPorts(ent) then return end

	local entTbl = entGetTable(ent)
	if not entTbl.Outputs then return end

	local output = entTbl.Outputs[oname]
	if not output then return end

	local ty = WireLib.DT[output.Type]
	if ty and not ty.Validator(value) then
		-- Not copying here is fine since data types are immutable outside E2.
		value = ty.Zero()
	end

	if value ~= output.Value or output.Type == "ARRAY" or output.Type == "TABLE" or (output.Type == "ENTITY" and not rawequal(value, output.Value) --[[Covers the NULL==NULL case]]) or force then
		local timeOfFrame = CurTime()
		if timeOfFrame ~= output.TriggerTime then
			-- Reset the TriggerLimit every frame
			output.TriggerLimit = 8
			output.TriggerTime = timeOfFrame
		elseif output.TriggerLimit <= 0 then
			return
		end
		output.TriggerLimit = output.TriggerLimit - 1

		output.Value = value
		local outputConnected = output.Connected

		if iter then
			for _, dst in ipairs(outputConnected) do
				local dstEnt = dst.Entity
				if entIsValid(dstEnt) then
					iter:Add(dstEnt, dst.Name, value)
				end
			end
			return
		end

		iter = WireLib.CreateOutputIterator()

		for _, dst in ipairs(outputConnected) do
			local dstEnt = dst.Entity
			if entIsValid(dstEnt) then
				WireLib.TriggerInput(dstEnt, dst.Name, value, iter)
			end
		end

		iter:Process()
	end
end

local function Wire_Unlink(ent, iname, DontSendToCL, Removing)
	if not HasPorts(ent) then return end

	local input = ent.Inputs[iname]
	if (input) then
		if (IsValid(input.Src)) then
			local outputs = input.Src.Outputs or {}
			local output = outputs[input.SrcId]
			if (output) then
				for k,v in ipairs(output.Connected) do
					if (v.Entity == ent) and (v.Name == iname) then
						table.remove(output.Connected, k)
					end
				end
				-- untested
				if input.Src.OnOutputWireLink then
					-- ENT:OnOutputWireLink(oName, oType, iEnt, iName, iType)
					input.Src:OnOutputWireLink(input.SrcId, outputs[input.SrcId].Type, ent, iname, input.Type)
				end
			end
			-- untested
			if ent.OnInputWireUnlink then
				-- ENT:OnInputWireUnlink(iName, iType, oEnt, oName, oType)
				ent:OnInputWireUnlink(iname, input.Type, input.Src, input.SrcId, outputs[input.SrcId].Type)
			end
		end

		input.Src = nil
		input.SrcId = nil
		input.Path = nil

		if (Removing) then return end
		WireLib.TriggerInput(ent, iname, WireLib.GetDefaultForType(input.Type), nil)

		if (DontSendToCL) then return end
		WireLib._SetLink(input)
	end
end

function WireLib.Link_Start(idx, ent, pos, iname, material, color, width)
	if not IsValid(ent) then return end
	if not HasPorts(ent) then return end
	if (not ent.Inputs or not ent.Inputs[iname]) then return end

	local input = ent.Inputs[iname]

	if not input.Path then input.Path = {} end

	CurLink[idx] = {
		Dst = ent,
		DstId = iname,
		Path = input.Path,
		OldPath = {}
	}
	for i=1, #input.Path do
		CurLink[idx].OldPath[i] = input.Path[i]
		input.Path[i] = nil
	end

	input.StartPos = pos
	input.Material = material
	input.Color = color
	input.Width = math_clamp(width, 0, 5)

	return true
end


function WireLib.Link_Node(idx, ent, pos)
	if not CurLink[idx] then return end
	if not IsValid(CurLink[idx].Dst) then return end
	if not IsValid(ent) then return end -- its the world, give up

	table.insert(CurLink[idx].Path, { Entity = ent, Pos = pos })
	WireLib.Paths.Add(CurLink[idx].Dst.Inputs[CurLink[idx].DstId])
end


function WireLib.Link_End(idx, ent, pos, oname, pl)
	if not CurLink[idx] then return end

	if not IsValid(CurLink[idx].Dst) then return end
	if not HasPorts(CurLink[idx].Dst) then return end

	if not IsValid(ent) then return end
	if not HasPorts(ent) then return end
	if not ent.Outputs then return end

	if (CurLink[idx].Dst:GetClass() == "gmod_wire_sensor") and (ent:GetClass() ~= "gmod_wire_target_finder") then
		MsgN("Wire_link: Beacon Sensor can only be wired to a Target Finder!")
		if pl then
			WireLib.AddNotify(pl, "Beacon Sensor can only be wired to a Target Finder!", NOTIFY_GENERIC, 7)
		end
		WireLib.Link_Cancel(idx)
		return
	end

	local input = CurLink[idx].Dst.Inputs[CurLink[idx].DstId]
	local output = ent.Outputs[oname]
	if not output then
		--output = { Type = "NORMAL" }
		local text = "Selected output not found or no output present."
		MsgN(text)
		if pl then WireLib.AddNotify(pl, text, NOTIFY_GENERIC, 7) end
		WireLib.Link_Cancel(idx)
		return
	end
	--Msg("input type= " .. input.Type .. "  output type= " .. (output.Type or "NIL") .. "\n")	-- I bet that was getting anoying (TAD2020)
	if (input.Type ~= output.Type) and (input.Type ~= "ANY") and (output.Type ~= "ANY") then
		local text = "Data Type Mismatch! Input takes "..input.Type.." and Output gives "..output.Type
		MsgN(text)
		if pl then WireLib.AddNotify(pl, text, NOTIFY_GENERIC, 7) end
		WireLib.Link_Cancel(idx)
		return
	end

	table.insert(CurLink[idx].Path, { Entity = ent, Pos = pos })
	Wire_Link(CurLink[idx].Dst, CurLink[idx].DstId, ent, oname, CurLink[idx].Path)

	if (WireLib.DT[input.Type].BiDir) then
		Wire_Link(ent, oname, CurLink[idx].Dst, CurLink[idx].DstId, {})
	end

	CurLink[idx] = nil
end


function WireLib.Link_Cancel(idx)
	if not CurLink[idx] then return end
	if not IsValid(CurLink[idx].Dst) then return end

	if CurLink[idx].input then
		CurLink[idx].Path = CurLink[idx].input.Path
	else
		WireLib.Paths.Add({Entity = CurLink[idx].Dst, Name = CurLink[idx].DstId, Width = 0})
	end
	CurLink[idx] = nil
end


function WireLib.Link_Clear(ent, iname, DontSendToCL, Removing)
	WireLib.Paths.Add({Entity = ent, Name = iname, Width = 0})
	Wire_Unlink(ent, iname, DontSendToCL, Removing)
end

function WireLib.WireAll(ply, ient, oent, ipos, opos, material, color, width)
	if not IsValid(ient) or not IsValid(oent) or not ient.Inputs or not oent.Outputs then return false end

	for iname, _ in pairs(ient.Inputs) do
		if oent.Outputs[iname] then
			WireLib.Link_Start(ply:UniqueID(), ient, ipos, iname, material or "arrowire/arrowire2", color or Color(255,255,255), width or 0)
			WireLib.Link_End(ply:UniqueID(), oent, opos, iname, ply)
		end
	end
end

do -- class OutputIterator
	local OutputIterator = {}
	OutputIterator.__index = OutputIterator

	function OutputIterator:Add(ent, iname, value)
		local last = self.last + 1

		self.last = last
		self[last] = { Entity = ent, IName = iname, Value = value }
	end

	function OutputIterator:Process()
		if self.Processing then return end -- should not occur
		self.Processing = true

		while self.first <= self.last do
			local first = self.first
			local nextelement = self[first]

			self[first] = nil
			self.first = first + 1

			WireLib.TriggerInput(nextelement.Entity, nextelement.IName, nextelement.Value, self)
		end

		self.first = 1
		self.last = 0

		self.Processing = nil
	end

	function WireLib.CreateOutputIterator()
		return setmetatable({ first = 1, last = 0 }, OutputIterator)
	end
end -- class OutputIterator


duplicator.RegisterEntityModifier("WireDupeInfo", function(ply, Ent, DupeInfo)
	-- this does nothing for now, we need the blank function to get the duplicator to copy the WireDupeInfo into the pasted ent
end)


-- used for welding wired stuff, if trace is world, the ent is not welded and is frozen instead
function WireLib.Weld(ent, traceEntity, tracePhysicsBone, DOR, collision, AllowWorldWeld)
	if (not ent or not traceEntity or traceEntity:IsNPC() or traceEntity:IsPlayer()) then return end
	local phys = ent:GetPhysicsObject()
	if ( traceEntity:IsValid() ) or ( traceEntity:IsWorld() and AllowWorldWeld ) then
		local const = constraint.Weld( ent, traceEntity, 0, tracePhysicsBone, 0, not collision, DOR )
		-- Don't disable collision if it's not attached to anything
		if (not collision) then
			if phys:IsValid() then phys:EnableCollisions( false ) end
			ent.nocollide = true
		end
		return const
	else
		if phys:IsValid() then ent:GetPhysicsObject():EnableMotion( false ) end
		return nil
	end
end

local function LookupEntityByIdOrWmiId(entIdx, spawnId, GetEntByID)
	local ent = GetEntByID(entIdx)

	if IsValid(ent) then
		return ent
	end

	-- Used for the Wire Map Interface.
	-- Linked entities might be part of the map but not of the dupe/save file ("createdEntities"),
	-- because the linked entity might be not duplicatable, but still belongs to the contraption.
	-- In this case lookup the entity in an additional list aswell. This fixes wire entities not connecting to Wire Map Interface entities on paste/startup.

	if not spawnId then
		return nil
	end

	ent = WireLib.WireMapInterfaceLookup:getBySpawnIDDuped(spawnId)
	if ent then
		-- The spawnId is a custom id similar to ent:MapCreationID(), but it mostly survives duping.
		return ent
	end

	ent = WireLib.WireMapInterfaceLookup:getBySpawnID(spawnId)
	if ent then
		return ent
	end

	return nil
end

function WireLib.BuildDupeInfo( Ent )
	if not Ent.Inputs then return {} end

	local info = { Wires = {} }
	for portname,input in pairs(Ent.Inputs) do
		local SrcEntity = input.Src

		if IsValid(SrcEntity) then
			info.Wires[portname] = {
				StartPos = input.StartPos,
				Material = input.Material,
				Color = input.Color,
				Width = input.Width,
				Src = SrcEntity:EntIndex(),
				SrcWmiSpawnId = SrcEntity._IsWireMapInterfaceSubEntity and SrcEntity:_WMI_GetSpawnId() or nil,
				SrcId = input.SrcId,
				SrcPos = Vector(0, 0, 0),
			}

			if input.Path then
				info.Wires[portname].Path = {}

				for _,v in ipairs(input.Path) do
					local vEntity = v.Entity

					if IsValid(vEntity) then
						table.insert(info.Wires[portname].Path, {
							Entity = vEntity:EntIndex(),
							EntityWmiSpawnId = vEntity._IsWireMapInterfaceSubEntity and vEntity:_WMI_GetSpawnId() or nil,
							Pos = v.Pos
						})
					end
				end

				local n = #info.Wires[portname].Path
				if (n > 0) and (info.Wires[portname].Path[n].Entity == info.Wires[portname].Src) then
					info.Wires[portname].SrcPos = info.Wires[portname].Path[n].Pos
					table.remove(info.Wires[portname].Path, n)
				end
			end
		end
	end

	return info
end

hook.Add("Wire_ApplyDupeInfo", "Wire_AddWirelink", function(ply, inputEnt, outputEnt, inputData)
	-- Wirelink and entity outputs

	-- These are required if whichever duplicator you're using does not do entity modifiers before it runs PostEntityPaste
	-- because if so, the wirelink and entity outputs may not have been created yet

	if inputData.SrcId == "link" or inputData.SrcId == "wirelink" then -- If the target entity has no wirelink output, create one (& more old dupe compatibility)
		inputData.SrcId = "wirelink"
		if not outputEnt.extended then
			WireLib.CreateWirelinkOutput( ply, outputEnt, {true} )
		end
	elseif inputData.SrcId == "entity" and ((outputEnt.Outputs and not outputEnt.Outputs.entity) or not outputEnt.Outputs) then -- if the input name is 'entity', and the target entity doesn't have that output...
		WireLib.CreateEntityOutput( ply, outputEnt, {true} )
	end
end)

function WireLib.ApplyDupeInfo( ply, inputEnt, info, GetEntByID )
	if info.extended and not inputEnt.extended then
		WireLib.CreateWirelinkOutput( ply, inputEnt, {true} ) -- old dupe compatibility; use the new function
	end

	if not istable(info.Wires) then
		return
	end

	local idx = 0
	if IsValid(ply) then
		-- Map Save loading does not have a ply
		idx = ply:UniqueID()
	end

	for k, inputData in pairs(info.Wires) do
		k = tostring(k) -- For some reason duplicator will parse strings containing numbers as numbers?
		local outputEnt = LookupEntityByIdOrWmiId(inputData.Src, inputData.SrcWmiSpawnId, GetEntByID)

		-- Input alias
		if inputEnt.Inputs and not inputEnt.Inputs[k] then -- if the entity has any inputs and the input 'k' is not one of them...
			if inputEnt.InputAliases and inputEnt.InputAliases[k] then
				k = inputEnt.InputAliases[k]
			else
				Msg("ApplyDupeInfo: Error, Could not find input '" .. k .. "' on entity type: '" .. inputEnt:GetClass() .. "'\n")
				continue
			end
		end

		if IsValid( outputEnt ) then
			-- Sometimes you have to prepair the connection entities, before actually linking them during duplication.
			-- Such cases are the Wire Map Interface and Wirelink support.
			hook.Run("Wire_ApplyDupeInfo", ply, inputEnt, outputEnt, inputData)

			-- Output alias
			if outputEnt.Outputs and not outputEnt.Outputs[inputData.SrcId] then -- if the target entity has any outputs and the output 'inputData.SrcId' is not one of them...
				if outputEnt.OutputAliases and outputEnt.OutputAliases[inputData.SrcId] then
					inputData.SrcId = outputEnt.OutputAliases[inputData.SrcId]
				else
					Msg("ApplyDupeInfo: Error, Could not find output '" .. inputData.SrcId .. "' on entity type: '" .. outputEnt:GetClass() .. "'\n")
					continue
				end
			end
		end

		WireLib.Link_Start(idx, inputEnt, inputData.StartPos, k, inputData.Material, inputData.Color, inputData.Width)

		if inputData.Path then
			for _,v in ipairs(inputData.Path) do
				local outputEnt = LookupEntityByIdOrWmiId(v.Entity, v.EntityWmiSpawnId, GetEntByID)
				if IsValid(outputEnt) then
					WireLib.Link_Node(idx, outputEnt, v.Pos)
				else
					Msg("ApplyDupeInfo: Error, Could not find the entity for wire path\n")
				end
			end
		end

		if IsValid(outputEnt) then
			WireLib.Link_End(idx, outputEnt, inputData.SrcPos, inputData.SrcId)
		else
			Msg("ApplyDupeInfo: Error, Could not find the output entity\n")
		end
	end
end

function WireLib.RefreshSpecialOutputs(ent)
	local names = {}
	local types = {}
	local descs = {}

	if ent.Outputs then
		for _,output in pairs(ent.Outputs) do
			local index = output.Num
			names[index] = output.Name
			types[index] = output.Type
			descs[index] = output.Desc
		end

		ent.Outputs = WireLib.AdjustSpecialOutputs(ent, names, types, descs)
	else
		ent.Outputs = WireLib.CreateSpecialOutputs(ent, names, types, descs)
	end

	WireLib.TriggerOutput(ent, "link", ent)
end

function WireLib.CreateInputs(ent, names, descs)
	return WireLib.CreateSpecialInputs(ent, names, {}, descs)
end


function WireLib.CreateOutputs(ent, names, descs)
	return WireLib.CreateSpecialOutputs(ent, names, {}, descs)
end


function WireLib.AdjustInputs(ent, names, descs)
	return WireLib.AdjustSpecialInputs(ent, names, {}, descs)
end


function WireLib.AdjustOutputs(ent, names, descs)
	return WireLib.AdjustSpecialOutputs(ent, names, {}, descs)
end

-- Backwards compatibility
Wire_CreateInputs				= WireLib.CreateInputs
Wire_CreateOutputs				= WireLib.CreateOutputs
Wire_AdjustInputs				= WireLib.AdjustInputs
Wire_AdjustOutputs				= WireLib.AdjustOutputs
Wire_Restored					= WireLib.Restored
Wire_Remove						= WireLib.Remove
Wire_TriggerOutput				= WireLib.TriggerOutput
Wire_Link_Start					= WireLib.Link_Start
Wire_Link_Node					= WireLib.Link_Node
Wire_Link_End					= WireLib.Link_End
Wire_Link_Cancel				= WireLib.Link_Cancel
Wire_Link_Clear					= WireLib.Link_Clear
Wire_CreateOutputIterator		= WireLib.CreateOutputIterator
Wire_BuildDupeInfo				= WireLib.BuildDupeInfo
Wire_ApplyDupeInfo				= WireLib.ApplyDupeInfo

function WireLib.GetOwner(ent)
	return E2Lib.getOwner({}, ent)
end

function WireLib.NumModelSkins(model)
	if NumModelSkins then
		return NumModelSkins(model)
	end
	local info = util.GetModelInfo(model)
	return info and info.SkinCount
end

--- @return Whether the given player can spawn an object with the given model and skin
function WireLib.CanModel(ply, model, skin)
	if not util.IsValidModel(model) then return false end
	if IsValid(ply) and ply:IsPlayer() and not hook.Run("PlayerSpawnObject", ply, model, skin or 0) then return false end

	return true
end

function WireLib.MakeWireEnt( pl, Data, ... )
	Data.Class = scripted_ents.Get(Data.Class).ClassName
	if IsValid(pl) and not pl:CheckLimit(Data.Class:sub(6).."s") then return false end
	if Data.Model and not WireLib.CanModel(pl, Data.Model, Data.Skin) then return false end

	local ent = ents.Create( Data.Class )
	if not IsValid(ent) then return false end

	duplicator.DoGeneric( ent, Data )
	ent:Spawn()
	ent:Activate()
	duplicator.DoGenericPhysics( ent, pl, Data ) -- Is deprecated, but is the only way to access duplicator.EntityPhysics.Load (its local)

	ent:SetPlayer(pl)
	if ent.Setup then ent:Setup(...) end

	if IsValid(pl) then pl:AddCount( Data.Class:sub(6).."s", ent ) end

	local phys = ent:GetPhysicsObject()
	if IsValid(phys) then
		if Data.frozen then phys:EnableMotion(false) end
		if Data.nocollide then phys:EnableCollisions(false) end
	end

	return ent
end

-- Adds an input alias so that we can rename inputs on entities without breaking old dupes
-- Usage: WireLib.AddInputAlias( old, new ) works if used in the entity's file
-- or WireLib.AddInputAlias( class, old, new ) if used elsewhere
-- or WireLib.AddInputAlias( entity, old, new ) for a specific entity
function WireLib.AddInputAlias( class, old, new )
	if not new then
		new = old
		old = class
		class = nil
	end

	local ENT_table

	if not class and ENT then
		ENT_table = ENT
	elseif isstring( class ) then
		ENT_table = scripted_ents.GetStored( class )
	elseif isentity( class ) and IsValid( class ) then
		ENT_table = class
	else
		error( "Invalid class or entity specified" )
		return
	end

	if not ENT_table.InputAliases then ENT_table.InputAliases = {} end
	ENT_table.InputAliases[old] = new
end

-- Adds an output alias so that we can rename outputs on entities without breaking old dupes
-- Usage: WireLib.AddOutputAlias( old, new ) works if used in the entity's file
-- or WireLib.AddOutputAlias( class, old, new ) if used elsewhere
-- or WireLib.AddOutputAlias( entity, old, new ) for a specific entity
function WireLib.AddOutputAlias( class, old, new )
	if not new then
		new = old
		old = class
		class = nil
	end

	local ENT_table

	if not class and ENT then
		ENT_table = ENT
	elseif isstring( class ) then
		ENT_table = scripted_ents.GetStored( class )
	elseif isentity( class ) and IsValid( class ) then
		ENT_table = class
	else
		error( "Invalid class or entity specified" )
		return
	end

	if not ENT_table.OutputAliases then ENT_table.OutputAliases = {} end
	ENT_table.OutputAliases[old] = new
end

local function effectiveMass(ent)
	if not isentity(ent) then return 1 end
	if ent:IsWorld() then return 99999 end
	if not IsValid(ent) or not IsValid(ent:GetPhysicsObject()) then return 1 end
	return ent:GetPhysicsObject():GetMass()
end

function WireLib.CalcElasticConsts(Ent1, Ent2)
	local minMass = math.min(effectiveMass(Ent1), effectiveMass(Ent2))
	local const = minMass * 100
	local damp = minMass * 20

	return const, damp
end


local version
local version_string
--- Returns the current Wiremod version
---@return number version The version as a number formatted YYMMDD
---@return string version_string A verbose version for printing
function WireLib.GetVersion()
	-- If we've already found our version just return that again
	if version then return version, version_string end

	local wirefolder = "addons/wire"
	-- Brute force find the wire folder if it's not named wire
	if not file.Exists(wirefolder, "GAME") then
		for _, folder in pairs(({file.Find("addons/*", "GAME")})[2]) do
			if folder:find("wire") and not folder:find("extra") then
				wirefolder = "addons/"..folder
				break
			end
		end
	end

	if file.Exists(wirefolder, "GAME") then
		wirefolder = wirefolder .. "/.git"
		if file.Exists(wirefolder, "GAME") then
			-- Find where git HEAD is
			local head = file.Open(wirefolder .. "/HEAD", "r", "GAME")
			if head then
				local ref
				while not head:EndOfFile() do
					local line = head:ReadLine()
					if line:StartsWith("ref: ") then
						ref = line:sub(6, -2)
					end
				end
				head:Close()
				if ref then
					-- Generate version string
					local path = wirefolder .. "/" .. ref
					local name = ref:StartsWith("refs/heads/") and ref:sub(12) or ref
					local time = -1
					local time_str = "Unknown"
					local hash = ""
					if file.Exists(path, "GAME") then
						local t = file.Time(path, "GAME")
						time =  tonumber(os.date("%y%m%d", t))
						time_str = os.date("%Y.%m.%d", t)
						hash = file.Read(path, "GAME"):sub(1, 7)
					end

					version_string = string.format("Local %s (%s:%s)", time_str, name, hash)
					version = time
				end
			end
		end
	end

	if not version then
		version = -1
		version_string = "Unknown"
	end

	return version, version_string
end
concommand.Add("wireversion", function(ply)
	local text = "Wiremod version: " .. select(2, WireLib.GetVersion())
	if IsValid(ply) then
		ply:ChatPrint(text)
	else
		print(text)
	end
end, nil, "Prints the server's Wiremod version")

local material_blacklist = {
	["pp/copy"] = true,
	["engine/writez"] = true,
	["debug/debugluxels"] = true, -- Crashes linux client
	["effects/ar2_altfire1"] = true
}
function WireLib.IsValidMaterial(material)
	material = string.sub(material, 1, 260)
	local path = string.StripExtension(string.GetNormalizedFilepath(string.lower(material)))
	if material_blacklist[path] then return "" end
	return material
end

local ENTITY = FindMetaTable("Entity")

if CPPI and ENTITY.CPPICanTool then
	--- Returns if given player can tool the given entity.
	---@param player Player
	---@param entity Entity
	---@param toolname string
	function WireLib.CanTool(player, entity, toolname) ---@return boolean
		return entity:CPPICanTool(player, toolname)
	end
else
	local zero = Vector(0, 0, 0)
	local norm = Vector(1, 0, 0)

	local tr = { ---@type TraceResult
		Hit = true, HitNonWorld = true, HitNoDraw = false, HitSky = false, AllSolid = true,
		HitNormal = zero, Normal = norm,

		Fraction = 1, FractionLeftSolid = 0,
		HitBox = 0, HitGroup = 0, HitTexture = "**studio**",
		MatType = 0, PhysicsBone = 0, SurfaceProps = 0, DispFlags = 0, Contents = 0,

		Entity = NULL, HitPos = zero, StartPos = zero,
	}

	--- Returns if given player can tool the given entity.
	---@param player Player
	---@param entity Entity
	---@param toolname string
	function WireLib.CanTool(player, entity, toolname) ---@return boolean
		local pos = entity:GetPos()
		tr.Entity, tr.HitPos, tr.StartPos = entity, pos, pos
		return hook.Run("CanTool", player, tr, toolname) ~= false
	end
end

if CPPI and ENTITY.CPPICanPhysgun then
	--- Returns if given player can physgun the given entity.
	---@param player Player
	---@param target Entity
	function WireLib.CanPhysgun(player, target) ---@return boolean
		return target:CPPICanPhysgun(player)
	end
else
	--- Returns if given player can physgun the given entity.
	---@param player Player
	---@param target Entity
	function WireLib.CanPhysgun(player, target) ---@return boolean
		return hook.Run("PhysgunPickup", player, target) ~= false
	end
end

if CPPI and ENTITY.CPPICanPickup then
	--- Returns if given player can pickup the given entity.
	---@param player Player
	---@param target Entity
	function WireLib.CanPickup(player, target) ---@return boolean
		return target:CPPICanPickup(player)
	end
else
	--- Returns if given player can pickup the given entity.
	---@param player Player
	---@param target Entity
	function WireLib.CanPickup(player, target) ---@return boolean
		return hook.Run("GravGunPickupAllowed", player, target) ~= false
	end
end

if CPPI and ENTITY.CPPICanPunt then
	--- Returns if given player can punt the given entity.
	---@param player Player
	---@param target Entity
	function WireLib.CanPunt(player, target) ---@return boolean
		return target:CPPICanPunt(player)
	end
else
	--- Returns if given player can punt the given entity.
	---@param player Player
	---@param target Entity
	function WireLib.CanPunt(player, target) ---@return boolean
		return hook.Run("GravGunPunt", player, target) ~= false
	end
end

if CPPI and ENTITY.CPPICanUse then
	--- Returns if given player can use the given entity.
	---@param player Player
	---@param target Entity
	function WireLib.CanUse(player, target) ---@return boolean
		return target:CPPICanUse(player)
	end
else
	--- Returns if given player can use the given entity.
	---@param player Player
	---@param target Entity
	function WireLib.CanUse(player, target) ---@return boolean
		return hook.Run("PlayerUse", player, target) ~= false
	end
end

if CPPI and ENTITY.CPPICanDamage then
	--- Returns if given player can damage the given entity.
	---@param player Player
	---@param target Entity
	function WireLib.CanDamage(player, target) ---@return boolean
		return target:CPPICanDamage(player)
	end
else
	--- Returns if given player can damage the given entity.
	--- Uses PlayerShouldTakeDamage for players, CanTool for entities.
	---@param player Player
	---@param target Entity
	function WireLib.CanDamage(player, target) ---@return boolean
		if target:IsPlayer() then
			return hook.Run("PlayerShouldTakeDamage", target, player) ~= false
		else
			return WireLib.CanTool(player, target, "")
		end
	end
end

if CPPI and ENTITY.CPPIDrive then -- why is this not CPPICanDrive?
	--- Returns if given player can prop drive the given entity.
	---@param player Player
	---@param target Entity
	function WireLib.CanDrive(player, target) ---@return boolean
		return target:CPPIDrive(player)
	end
else
	--- Returns if given player can prop drive the given entity.
	---@param player Player
	---@param target Entity
	function WireLib.CanDrive(player, target) ---@return boolean
		return hook.Run("CanDrive", player, target) ~= false
	end
end

if CPPI and ENTITY.CPPICanProperty then
	--- Returns if the player can apply the given property to the target.
	---@param player Player
	---@param target Entity
	---@param property string
	function WireLib.CanProperty(player, target, property) ---@return boolean
		return target:CPPICanProperty(player, property)
	end
else
	--- Returns if the player can apply the given property to the target.
	---@param player Player
	---@param target Entity
	---@param property string
	function WireLib.CanProperty(player, target, property) ---@return boolean
		return hook.Run("CanProperty", player, property, target) ~= false
	end
end

if CPPI and ENTITY.CPPICanEditVariable then
	--- Returns if the player can modify the target's editable values.
	---@param self Entity
	---@param ply Player
	---@param key string
	---@param val string
	---@param editor table
	WireLib.CanEditVariable = ENTITY.CPPICanEditVariable ---@return boolean
else
	--- Returns if the player can modify the target's editable values.
	---@param self Entity
	---@param ply Player
	---@param key string
	---@param val string
	---@param editor table
	function WireLib.CanEditVariable(self, ply, key, val, editor) ---@return boolean
		return hook.Run("CanEditVariable", self, ply, key, val, editor) ~= false
	end
end

function WireLib.SetColor(ent, color)
	color.r = math_clamp(color.r, 0, 255)
	color.g = math_clamp(color.g, 0, 255)
	color.b = math_clamp(color.b, 0, 255)
	color.a = ent:IsPlayer() and ent:GetColor().a or math_clamp(color.a, 0, 255)

	local rendermode = ent:GetRenderMode()
	if rendermode == RENDERMODE_NORMAL or rendermode == RENDERMODE_TRANSALPHA then
		rendermode = color.a == 255 and RENDERMODE_NORMAL or RENDERMODE_TRANSALPHA
		ent:SetRenderMode(rendermode)
	else
		rendermode = nil -- Don't modify the current stored modifier
	end

	ent:SetColor(color)
	duplicator.StoreEntityModifier(ent, "colour", { Color = color, RenderMode = rendermode })
end

if not WireLib.PatchedDuplicator then
	WireLib.PatchedDuplicator = true

	local localPos

	local oldSetLocalPos = duplicator.SetLocalPos
	function duplicator.SetLocalPos(pos, ...)
		localPos = pos
		return oldSetLocalPos(pos, ...)
	end

	local oldPaste = duplicator.Paste
	function duplicator.Paste(player, entityList, constraintList, ...)
		local result = { oldPaste(player, entityList, constraintList, ...) }
		local createdEntities, createdConstraints = result[1], result[2]
		local data = {
			EntityList = entityList, ConstraintList = constraintList,
			CreatedEntities = createdEntities, CreatedConstraints = createdConstraints,
			Player = player, HitPos = localPos,
		}
		hook.Run("AdvDupe_FinishPasting", {data}, 1)
		return unpack(result)
	end
end

local uniqueSoundsTbl = setmetatable({}, {__index=function(t,k) local r={[1]=0} t[k]=r return r end})
local maxUniqueSounds = CreateConVar("wire_sounds_unique_max", "200", FCVAR_ARCHIVE, "The maximum number of sound paths a player is allowed to cache", 0)
local maxSoundLevel = CreateConVar("wire_sound_max_level", "255", FCVAR_ARCHIVE, "The maximum sounds volume (0 to disable)", 0, 255)

function WireLib.ClampSoundLevel(level)
	local max_level = maxSoundLevel:GetInt()

	if max_level > 0 then
		return level <= 0 and max_level or math.min(level, max_level)
	else
		return level
	end
end

function WireLib.SoundExists(path, ply)
	-- Limit length and remove invalid chars
	path = string.GetNormalizedFilepath(string.gsub(string.sub(path, 1, 260), "[\"?']", ""))

	-- Extract sound flags. See https://developer.valvesoftware.com/wiki/Soundscripts#Sound_characters
	local flags, checkpath = string.match(path, "^([^%w_/%.]*)(.*)")

	if #flags > 2 or string.match(flags, "[^#@<>%^%)}]") then
		path = checkpath
	end

	-- Disallow too loud sounds
	local max_level = maxSoundLevel:GetInt()

	if max_level > 0 then
		local sound_data = sound.GetProperties(checkpath)

		if sound_data then
			local sound_level = sound_data.level

			-- We can't clamp soundlevel of soundscript, take it's sound directly
			if sound_level <= 0 or sound_level > max_level then
				local sounds = sound_data.sound
				path = istable(sounds) and sounds[math.random(#sounds)] or sounds
			end
		end
	end

	if ply then
		-- A player can only use a certain number of unique sound paths
		local playerSounds = uniqueSoundsTbl[ply:SteamID()]

		if not playerSounds[checkpath] then
			if playerSounds[1] >= maxUniqueSounds:GetInt() then
				return
			end

			playerSounds[checkpath] = true
			playerSounds[1] = playerSounds[1] + 1
		end
	elseif not sound.GetProperties(checkpath) and not file.Exists("sound/" .. checkpath, "GAME") then
		return
	end

	return path
end

local uniqueFontsTbl = setmetatable({}, {__index=function(t,k) local r={[1]=0} t[k]=r return r end})
local maxUniqueFonts = CreateConVar("wire_fonts_unique_max", "50", FCVAR_ARCHIVE, "The maximum number of fonts a player is allowed to create", 0)

function WireLib.CheckFont(font, ply)
	if ply then
		-- A player can only create a certain number of fonts
		local playerFonts = uniqueFontsTbl[ply:SteamID()]

		if not playerFonts[font] then
			if playerFonts[1] >= maxUniqueFonts:GetInt() then
				return
			end

			playerFonts[font] = true
			playerFonts[1] = playerFonts[1] + 1
		end
	end

	return font
end

-- Notify --

local triv_start = WireLib.Net.Trivial.Start

--- Sends a colored message to the player's chat.
--- When used serverside, setting the player as nil will only inform the server.
--- When used clientside, the first argument is ignored and only the local player is informed.
---@param ply Player | Player[]?
---@param msg string
---@param severity WireLib.NotifySeverity?
---@param chatprint boolean?
---@param color Color?
local function notify(ply, msg, severity, chatprint, color)
	if not severity then severity = 1 end
	if chatprint == nil then chatprint = severity < 2 end

	if not ply or severity > 2 then
		if game.SinglePlayer() then
			ply = Entity(1)
		else
			local arg = WireLib.NotifyBuilder(msg, severity, color)
			if isentity(ply) then
				table.insert(arg, 2, ": ")
				table.insert(arg, 2, ply)
			end
			MsgC(unpack(arg))
		end
	end
	if ply then
		triv_start("notify")
			net.WriteUInt(severity, 4)
			net.WriteBool(color ~= nil)
			if color ~= nil then net.WriteColor(color, false) end
			local data = util.Compress(string.sub(msg, 1, 2048))
			local datal = #data
			net.WriteUInt(datal, 11)
			net.WriteData(data, datal)
			net.WriteBool(chatprint)
		net.Send(ply)
	end
end
WireLib.Notify = notify

--- Sends a colored message to all players in a usergroup.
---@param group string | string[]
---@param msg string
---@param severity WireLib.NotifySeverity? A value from WireLib.NotifySeverity
---@param chatprint boolean?
---@param color Color?
function WireLib.NotifyGroup(group, msg, severity, chatprint, color)
	local plys = {}

	if isstring(group) then
		for _, p in player.Iterator() do
			if p:GetUserGroup() == group then
				plys[#plys + 1] = p
			end
		end
	else
		for _, p in player.Iterator() do
			if table.HasValue(group, p:GetUserGroup()) then
				plys[#plys + 1] = p
			end
		end
	end

	notify(plys, msg, severity, chatprint, color)
end

--- Sends a colored message to all players' chats. Equivalent to the first argument of WireLib.Notify being nil
---@param msg string
---@param severity WireLib.NotifySeverity? A value from WireLib.NotifySeverity
---@param chatprint boolean?
---@param color Color?
function WireLib.NotifyAll(msg, severity, chatprint, color)
	notify(player.GetAll(), msg, severity, chatprint, color)
end

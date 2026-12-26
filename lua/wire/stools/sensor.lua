WireToolSetup.setCategory( "Detection/Beacon" )
WireToolSetup.open( "sensor", "Beacon Sensor", "gmod_wire_sensor", nil, "Beacon Sensors" )

if ( CLIENT ) then
	language.Add( "Tool.wire_sensor.name", "Beacon Sensor Tool (Wire)" )
	language.Add( "Tool.wire_sensor.desc", "Returns distance and/or bearing to a beacon" )

	WireToolSetup.setToolMenuIcon( "icon16/map_magnify.png" )
end
WireToolSetup.BaseLang()
WireToolSetup.SetupMax( 20 )

if SERVER then
	function TOOL:GetConVars()
		return self:GetClientNumber("xyz_mode") ~= 0, self:GetClientNumber("outdist") ~= 0, self:GetClientNumber("outbrng") ~= 0,
			self:GetClientNumber("gpscord") ~= 0, self:GetClientNumber("direction_vector") ~= 0, self:GetClientNumber("direction_normalized") ~= 0,
			self:GetClientNumber("target_velocity") ~= 0, self:GetClientNumber("velocity_normalized") ~= 0
	end

	-- Uses default WireToolObj:MakeEnt's WireLib.MakeWireEnt function
end

TOOL.ClientConVar[ "xyz_mode" ] = "0"
TOOL.ClientConVar[ "outdist" ] = "1"
TOOL.ClientConVar[ "outbrng" ] = "0"
TOOL.ClientConVar[ "gpscord" ] = "0"
TOOL.ClientConVar[ "direction_vector" ] = "0"
TOOL.ClientConVar[ "direction_normalized" ] = "0"
TOOL.ClientConVar[ "target_velocity" ] = "0"
TOOL.ClientConVar[ "velocity_normalized" ] = "0"

TOOL.Model = "models/props_lab/huladoll.mdl"

WireToolSetup.SetupLinking(true, "beacon")

function TOOL.BuildCPanel( panel )
	panel:CheckBox("Output distance", "wire_sensor_outdist")
	panel:CheckBox("Output bearing", "wire_sensor_outbrng")
	panel:CheckBox("Output local position, relative to beacon", "wire_sensor_xyz_mode")
	panel:CheckBox("Output world position ('split XYZ')", "wire_sensor_gpscord")
	panel:CheckBox("Output direction Vector", "wire_sensor_direction_vector")
	panel:CheckBox("Normalize direction Vector", "wire_sensor_direction_normalized")
	panel:CheckBox("Output target's velocity", "wire_sensor_target_velocity")
	panel:CheckBox("Normalize velocity", "wire_sensor_velocity_normalized")
end

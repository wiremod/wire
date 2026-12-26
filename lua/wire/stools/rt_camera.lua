WireToolSetup.setCategory("Visuals")
WireToolSetup.open("rt_camera", "RT Camera", "gmod_wire_rt_camera", nil, "RT Cameras")

if CLIENT then
    language.Add("tool.wire_rt_camera.name", "Render-Target Camera")
    language.Add("tool.wire_rt_camera.desc", "Provides a live camera feed for RT Screens")
    TOOL.Information = { { name = "left", text = "Create/Update " .. TOOL.Name } }

    WireToolSetup.setToolMenuIcon( "icon16/camera.png" )
end

WireToolSetup.BaseLang()
WireToolSetup.SetupMax( 20 )

TOOL.ClientConVar = {
    default_fov = "80",
    model = "models/maxofs2d/camera.mdl"
}

local MODELS = {
    ["models/maxofs2d/camera.mdl"] = true,
    ["models/dav0r/camera.mdl"] = true
}

if SERVER then
	function TOOL:GetConVars()
        return  --self:GetClientInfo("model"),
                self:GetClientInfo("default_fov")
    end
end

function TOOL.BuildCPanel(panel)
    panel:Help("Following settings are server-side, they are stored during duplication and changes to them are visible to all clients")

    WireDermaExts.ModelSelect(panel, "wire_rt_camera_model", MODELS, 1)
    panel:NumSlider("Initial Field-Of-View", "wire_rt_camera_default_fov", 10, 120)

    panel:Help("Following settings are client-side, they are player-specific, not stored via duplication and not visible by other players")
    panel:NumSlider("Camera resolution: height", "wire_rt_camera_resolution_h", 128, 2048, 0)
    panel:NumSlider("Camera resolution: width", "wire_rt_camera_resolution_w", 128, 2048, 0)
    panel:CheckBox("Enable HDR (overbright effects)", "wire_rt_camera_hdr")
    local filtering = { [0] = "Pixelized (no filtering)", "Trilinear", "Anisotropic" }
    local cl_filtering_slider = panel:NumSlider("Image filtering mode", "wire_rt_camera_filtering", 0, 2, 0)
    local cl_filtering_desc = panel:Help(filtering[GetConVar("wire_rt_camera_filtering"):GetInt()] or "")

    do
        local old_callback = cl_filtering_slider.OnValueChanged

        cl_filtering_slider.OnValueChanged = function(self, value)
            cl_filtering_desc:SetText(filtering[math.Round(value)] or "")
            old_callback(self, value)
        end
    end

    panel:Button("Apply player-specific changes", "wire_rt_camera_recreate")
    panel:NumSlider("Rendering slowdown", "wire_rt_camera_skip_frame_per_camera", 0, 3, 2)
    panel:Help("The greater this value, the greater your FPS is and the lesser FPS of the cameras is.\n"..
        "Technically, it is amount of camera renders to skip per one rendered camera.\n"..
        "Fractional values work too. Set to 0 to disable.")
end

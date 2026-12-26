WireToolSetup.setCategory("Visuals")
WireToolSetup.open("rt_screen", "RT Screen", "gmod_wire_rt_screen", nil, "RT Screens")

if CLIENT then
    language.Add("tool.wire_rt_screen.name", "Render-Target Screen")
    language.Add("tool.wire_rt_screen.desc", "Displays the live feed from a connected RT Camera")
    TOOL.Information = { { name = "left", text = "Create/Update " .. TOOL.Name } }

    WireToolSetup.setToolMenuIcon( "icon16/camera.png" )
end

WireToolSetup.BaseLang()
WireToolSetup.SetupMax( 20 )

TOOL.ClientConVar = {
    model = "models/kobilica/wiremonitorbig.mdl",
    screenmaterial = "normal"
}

if SERVER then
    function TOOL:GetConVars()
        return  --self:GetClientInfo("model"),
                self:GetClientInfo("screenmaterial")
    end
end

function TOOL.BuildCPanel(panel)
    panel:Help("Following settings are server-side, they are stored during duplication and changes to them are visible to all clients")
    WireDermaExts.ModelSelect(panel, "wire_rt_screen_model", list.Get( "WireScreenModels" ), 5)
    local materials = panel:ComboBox("Screen effect", "wire_rt_screen_screenmaterial")

    local files = file.Find("materials/improvedrt_screen/monitor_*.vmt", "GAME")

    for _, mtlfile in ipairs(files) do
        local name = mtlfile:match("monitor_(.+)%.vmt")
        if name ~= nil then materials:AddChoice(name) end
    end

    panel:Help("Following settings are client-side, they are player-specific, not stored via duplication and not visible by other players")
    panel:NumSlider("Render range", "wire_rt_screen_renderdistance", 0, 999999, 0)
end

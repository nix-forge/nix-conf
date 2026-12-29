if hl.plugin.hyprglass then
    local glass = hl.plugin.hyprglass

    glass.config({
        enabled = false,
        events = { geometry = false },
        layers = { enabled = true, live_resample_fps = 30 },
    })

    for name, material in pairs(liquidGlass.materials) do
        glass.material(name, material)
    end

    -- Every popup is a menu, whatever surface it opens from.
    local function layer(namespace, material)
        glass.layer(namespace, {
            material = material,
            mask = liquidGlass.mask,
            popups = { material = liquidGlass.popups, mask = liquidGlass.mask },
        })
    end
    for namespace, material in pairs(liquidGlass.layers) do
        layer(namespace, material)
    end

    if glass.window then
        for _, rule in ipairs(liquidGlass.windows) do
            local class = rule.class
            rule.class = nil
            glass.window(class, rule)
        end
    else
        -- A plugin from before hg.window() stays loaded until the next login. Applications
        -- already paint for glass, so blur and darken what shows through their menus.
        hl.config({ decoration = { blur = { popups = true, popups_ignorealpha = 0.2, brightness = 0.5 } } })
    end

    -- The menu bar has no glass. The plugin only recolours its text for the backdrop.
    glass.preset("menu-ink", {
        inherits = "clear",
        blur_strength = 0.75,
        blur_iterations = 2,
        glass_opacity = 0,
    })
    glass.layer("noctalia-bar-default", {
        preset = "menu-ink",
        mask_mode = "alpha",
        adaptive_foreground = true,
        live_resample = true,
        popups = { material = liquidGlass.popups, mask = liquidGlass.mask },
    })
    -- The picture has no glass either, but its context menu is one.
    glass.layer("noctalia-screenshot-thumbnail", {
        preset = "menu-ink",
        mask_mode = "alpha",
        popups = { material = liquidGlass.popups, mask = liquidGlass.mask },
    })
end

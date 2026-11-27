local constants = require("constants")
local format = require("scripts.format")
local util = require("util")
local hit_effects = require("__base__/prototypes/entity/hit-effects")
local item_sounds = require("__base__.prototypes.item_sounds")
local sounds = require("__base__/prototypes/entity/sounds")
local icon = "__logistic-cannon-assets__/graphics/icons/launcher.png"
local health = 800
local range = settings.startup[constants.setting_launcher_base_range].value --[[@as integer]]
local energy_consumption = settings.startup[constants.setting_launcher_base_consumption].value --[[@as integer]]
local inventory_size = 39
local launcher_simulation = [[
    game.simulation.camera_zoom = 2
    game.simulation.camera_position = {0.5, 0.25}
    game.surfaces[1].create_entity{name = "]] .. constants.entity_launcher_base .. [[",
        position = {0.5, 0.5}, force = "player", direction = defines.direction.east}
    game.surfaces[1].create_entity{name = "]] .. constants.entity_launcher_turret .. [[",
        position = {0.5, 0.5}, force = "player", direction = defines.direction.east}
]]

if settings.startup[constants.setting_capsule_consumption_mode].value == "no-consumption" then
    energy_consumption = energy_consumption * constants.capsule_no_consumption_energy_modifier
end

local base_animation_direction = function(frame_index)
    return {
        util.sprite_load("__logistic-cannon-assets__/graphics/entity/launcher/launcher-base", {
            frame_index = frame_index,
            priority = "high",
            multiply_shift = 0.5,
            scale = 0.5,
        }),
        util.sprite_load("__logistic-cannon-assets__/graphics/entity/launcher/launcher-base-shadow", {
            frame_index = frame_index,
            draw_as_shadow = true,
            priority = "high",
            multiply_shift = 0.5,
            scale = 0.5,
        }),
    }
end

local base_animation = {
    north = { layers = base_animation_direction(0), },
    east = { layers = base_animation_direction(1), },
    south = { layers = base_animation_direction(2), },
    west = { layers = base_animation_direction(3), },
} --[[@as data.Animation4Way]]

local launcher_animation = function(frame_count, run_mode)
    local launcher = util.sprite_load("__logistic-cannon-assets__/graphics/entity/launcher/launcher-raising", {
        frame_count = frame_count and math.abs(frame_count) or 4,
        run_mode = run_mode,
        direction_count = 64,
        priority = "high",
        multiply_shift = 0.5,
        scale = 0.5,
        stripes = {
            {
                filename = "__logistic-cannon-assets__/graphics/entity/launcher/launcher-raising-0.png",
                width_in_frames = frame_count and math.abs(frame_count) or 4,
                height_in_frames = 16
            },
            {
                filename = "__logistic-cannon-assets__/graphics/entity/launcher/launcher-raising-1.png",
                width_in_frames = frame_count and math.abs(frame_count) or 4,
                height_in_frames = 16
            },
            {
                filename = "__logistic-cannon-assets__/graphics/entity/launcher/launcher-raising-2.png",
                width_in_frames = frame_count and math.abs(frame_count) or 4,
                height_in_frames = 16
            },
            {
                filename = "__logistic-cannon-assets__/graphics/entity/launcher/launcher-raising-3.png",
                width_in_frames = frame_count and math.abs(frame_count) or 4,
                height_in_frames = 16
            },
        },
    })
    local shadow = util.sprite_load(
    "__logistic-cannon-assets__/graphics/entity/launcher/launcher-raising-shadow", {
        frame_count = frame_count and math.abs(frame_count) or 4,
        draw_as_shadow = true,
        run_mode = run_mode,
        direction_count = 64,
        priority = "high",
        multiply_shift = 0.5,
        scale = 0.5,
        stripes = {
            {
                filename = "__logistic-cannon-assets__/graphics/entity/launcher/launcher-raising-shadow-0.png",
                width_in_frames = frame_count and math.abs(frame_count) or 4,
                height_in_frames = 16
            },
            {
                filename = "__logistic-cannon-assets__/graphics/entity/launcher/launcher-raising-shadow-1.png",
                width_in_frames = frame_count and math.abs(frame_count) or 4,
                height_in_frames = 16
            },
            {
                filename = "__logistic-cannon-assets__/graphics/entity/launcher/launcher-raising-shadow-2.png",
                width_in_frames = frame_count and math.abs(frame_count) or 4,
                height_in_frames = 16
            },
            {
                filename = "__logistic-cannon-assets__/graphics/entity/launcher/launcher-raising-shadow-3.png",
                width_in_frames = frame_count and math.abs(frame_count) or 4,
                height_in_frames = 16
            },
        },
    })
    if frame_count and frame_count < 0 then
        launcher.x = launcher.width * (4 + frame_count)
        shadow.x = shadow.width * (4 + frame_count)
    end
    return { launcher, shadow }
end

data.raw["mod-data"][constants.data_launcher_properties].data[constants.entity_launcher_inventory] = {
    range = range,
    energy_consumption = energy_consumption,
    turret_name = constants.entity_launcher_turret,
    base_name = constants.entity_launcher_base,
    electric_interface_name = constants.entity_launcher_energy_interface,
    gui_proxy_name = constants.entity_launcher_gui_proxy,
} --[[@as LauncherProperties]]

data:extend {
    {
        type = "item",
        name = constants.item_launcher,
        icon = icon,
        icon_size = 64,
        subgroup = constants.item_subgroup,
        order = "a[launcher]",
        place_result = constants.entity_launcher_inventory,
        inventory_move_sound = item_sounds.mechanical_large_inventory_move,
        pick_sound = item_sounds.mechanical_large_inventory_pickup,
        drop_sound = item_sounds.mechanical_large_inventory_move,
        stack_size = 5,
        custom_tooltip_fields = {
            {
                name = { "description.range" },
                value = { "", tostring(range) },
                quality_base_value = range,
                quality_multiplier = "range_multiplier",
                order = 1,
            },
            {
                -- item tooltips are static: show the base value; placed launchers show the researched value
                name = { "logistic-cannon-transportation.launcher-base-max-consumption" },
                value = { "", format.energy(energy_consumption, "W") },
                quality_base_value = energy_consumption,
                quality_multiplier = "default_multiplier",
                quality_formatting = setmetatable({}, { __call = function(self, value) return format.energy(value, "W") end }),
                order = 2,
            },
        },
    },
    {
        type = "recipe",
        name = constants.item_launcher,
        enabled = false,
        energy_required = 10,
        ingredients = {
            { type = "item", name = "radar",           amount = 1 },
            { type = "item", name = "steel-plate",     amount = 20 },
            { type = "item", name = "concrete",        amount = 10 },
            { type = "item", name = "iron-gear-wheel", amount = 20 },
            { type = "item", name = "engine-unit",     amount = 10 },
        },
        results = {
            { type = "item", name = constants.item_launcher, amount = 1 },
        }
    },
    {
        type = "container",
        name = constants.entity_launcher_inventory,
        icon = icon,
        flags = { "player-creation", "placeable-player", "not-rotatable" },
        map_color = { 0.9, 0.1, 0.1 },
        minable = { mining_time = 0.5, result = constants.item_launcher },
        placeable_by = { item = constants.item_launcher, count = 1 },
        collision_box = { { -1.2, -1.2 }, { 1.2, 1.2 } },
        selection_box = { { -1.5, -1.5 }, { 1.5, 1.5 } },
        selection_priority = 50,
        max_health = health,
        circuit_wire_max_distance = 9,
        circuit_connector = {
            {
                points = {
                    wire = { red = util.by_pixel(35, 13), green = util.by_pixel(30, 18) },
                    shadow = { red = util.by_pixel(55, 33), green = util.by_pixel(50, 38) },
                },
            },
        },
        corpse = "medium-remnants",
        dying_explosion = "medium-explosion",
        inventory_type = "with_filters_and_bar",
        inventory_size = inventory_size,
        quality_affects_inventory_size = true,
        render_not_in_network_icon = false,
        is_military_target = false,
        damaged_trigger_effect = hit_effects.entity(),
        mined_sound = sounds.deconstruct_large(0.8),
        open_sound = { filename = "__base__/sound/open-close/silo-open.ogg", volume = 0.7 },
        close_sound = { filename = "__base__/sound/open-close/silo-close.ogg", volume = 0.7 },
        integration_patch_render_layer = "object-under",
        integration_patch = base_animation,
        factoriopedia_simulation = { init = launcher_simulation },
    },
    {
        type = "proxy-container",
        name = constants.entity_launcher_gui_proxy,
        icon = icon,
        flags = { "not-on-map", "placeable-off-grid", "hide-alt-info", "no-automated-item-removal", "no-automated-item-insertion" },
        localised_name = { "entity-name." .. constants.entity_launcher_inventory },
        localised_description = { "entity-description." .. constants.entity_launcher_inventory },
        collision_box = { { -1.2, -1.2 }, { 1.2, 1.2 } },
        collision_mask = { layers = {} },
        quality_indicator_scale = 0,
        draw_inventory_content = false,
        is_military_target = false,
        selectable_in_game = false,
        hidden = true,
        selection_priority = 1,
        max_health = health,
        open_sound = { filename = "__base__/sound/open-close/silo-open.ogg", volume = 0.7 },
        close_sound = { filename = "__base__/sound/open-close/silo-close.ogg", volume = 0.7 },
        stateless_visualisation = {
            render_layer = "zero",
            animation = {
                sheets = {
                    util.merge { base_animation.north.layers[2], {
                        draw_as_shadow = false,
                        variation_count = 1,
                        line_length = 1,
                        frame_count = 1,
                        repeat_count = 64,
                        animation_speed = 0.35,
                    } },
                    util.sprite_load("__logistic-cannon-assets__/graphics/entity/launcher/launcher-folded-shadow", {
                        draw_as_shadow = false,
                        variation_count = 1,
                        frame_count = 64,
                        multiply_shift = 0.5,
                        scale = 0.5,
                        animation_speed = 0.35,
                    }),
                    util.merge { base_animation.north.layers[1], {
                        variation_count = 1,
                        line_length = 1,
                        frame_count = 1,
                        repeat_count = 64,
                        animation_speed = 0.35,
                    } },
                    util.sprite_load("__logistic-cannon-assets__/graphics/entity/launcher/launcher-folded", {
                        variation_count = 1,
                        frame_count = 64,
                        multiply_shift = 0.5,
                        scale = 0.5,
                        animation_speed = 0.35,
                    }),
                }
            }
        },
    },
    {
        type = "proxy-container",
        name = constants.entity_launcher_ammo_proxy,
        icon = icon,
        flags = { "not-on-map", "placeable-off-grid", "hide-alt-info" },
        localised_name = { "entity-name." .. constants.entity_launcher_inventory },
        localised_description = { "entity-description." .. constants.entity_launcher_inventory },
        selection_box = { { -0.5, -0.5 }, { 0.5, 0.5 } },
        quality_indicator_scale = 0,
        draw_inventory_content = false,
        is_military_target = false,
        selectable_in_game = false,
        hidden = true,
        selection_priority = 1,
        max_health = health,
    },
    {
        type = "simple-entity-with-owner",
        name = constants.entity_launcher_base,
        icon = icon,
        flags = { "not-on-map", "placeable-off-grid" },
        localised_name = { "entity-name." .. constants.entity_launcher_inventory },
        localised_description = { "entity-description." .. constants.entity_launcher_inventory },
        quality_indicator_scale = 0,
        draw_inventory_content = false,
        is_military_target = false,
        selectable_in_game = false,
        hidden = true,
        selection_priority = 1,
        render_layer = "object",
        picture = base_animation,
    },
    {
        type = "electric-energy-interface",
        name = constants.entity_launcher_energy_interface,
        icon = icon,
        flags = { "not-on-map", "placeable-off-grid", "hide-alt-info" },
        localised_name = { "entity-name." .. constants.entity_launcher_inventory },
        localised_description = { "entity-description." .. constants.entity_launcher_inventory },
        selection_box = { { -1.5, -1.5 }, { 1.5, 1.5 } },
        quality_indicator_scale = 0,
        selectable_in_game = false,
        hidden = true,
        selection_priority = 1,
        energy_source = {
            type = "electric",
            buffer_capacity = "0J",
            -- "dynamic" is required for runtime input_flow_limit writes to take effect (charging speed research);
            -- script sets electric_interface_mode to secondary_input to keep the original priority
            usage_priority = "dynamic",
            input_flow_limit = energy_consumption .. "W",
            output_flow_limit = "0W",
            -- drain = "50kW",
        }
    },
    {
        type = "ammo-turret",
        name = constants.entity_launcher_turret,
        icon = icon,
        -- icon_size = 64,
        flags = { "not-on-map", "placeable-off-grid", "hide-alt-info" },
        localised_name = { "entity-name.logistic-cannon-launcher" },
        localised_description = { "entity-description.logistic-cannon-launcher" },
        quality_indicator_scale = 0,
        selectable_in_game = false,
        is_military_target = false,
        shoot_in_prepare_state = true,
        hidden = true,
        max_health = health,
        circuit_wire_max_distance = 1,
        draw_circuit_wires = false,
        selection_priority = 1,
        prepare_range = 2,
        attack_target_mask = { constants.entity_target },
        rotation_speed = 0.3 / 60,
        preparing_speed = 0.12,
        preparing_sound = sounds.gun_turret_activate,
        folding_speed = 0.12,
        folding_sound = sounds.gun_turret_deactivate,
        attacking_speed = 0.08,
        inventory_size = 1,
        automated_ammo_count = 5,
        alert_when_attacking = false,
        turret_base_has_direction = false,
        gun_animation_render_layer = "above-inserters",
        graphics_set = {},
        folded_animation = {
            layers = launcher_animation(1),
        },
        folding_animation = {
            layers = launcher_animation(nil, "backward"),
        },
        prepared_animation = {
            layers = launcher_animation(-1),
        },
        preparing_animation = {
            layers = launcher_animation(),
        },
        attacking_animation = {
            layers = launcher_animation(-1),
        },
        attack_parameters = {
            type = "projectile",
            ammo_category = constants.ammo_category,
            cooldown = 60,
            movement_slow_down_factor = 0,
            health_penalty = 0,
            rotate_penalty = 0,
            ammo_consumption_modifier = 0,
            range = 0,
            sound = {
                filename = "__logistic-cannon-assets__/sounds/launcher-shoot.ogg",
                category = "weapon",
                volume = 0.5,
                aggregation = {
                    max_count = 1,
                    remove = false,
                },
            }
        },
        call_for_help_radius = 0,
    },
}

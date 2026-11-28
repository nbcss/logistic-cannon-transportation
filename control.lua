local constants = require("constants")
local BucketSet = require("scripts.bucket_set")
local CannonNetwork = require("scripts.cannon_network")
local LauncherStation = require("scripts.launcher_station")
local ScheduledDelivery = require("scripts.scheduled_delivery")
local ReceiverStation = require("scripts.receiver_station")
local launcher_gui = require("scripts.gui.launcher_gui")
local receiver_gui = require("scripts.gui.receiver_gui")
local bonus_control = require("scripts.bonus_control")
local visualization_control = require("scripts.visualization_control")
local signal_condition = require("scripts.gui.signal_condition")
local migrations       = require("scripts.migrations")
local settings_cache   = require("scripts.settings_cache")

LauncherStation.load_deps()
ReceiverStation.load_deps()
visualization_control.load_deps()
signal_condition.load_deps()

script.register_metatable("BucketSet.prototype", BucketSet.prototype)
script.register_metatable("CannonNetwork.prototype", CannonNetwork.prototype)
script.register_metatable("LauncherStation.prototype", LauncherStation.prototype)
script.register_metatable("ReceiverStation.prototype", ReceiverStation.prototype)
script.register_metatable("ScheduledDelivery.prototype", ScheduledDelivery.prototype)

script.on_init(function()
    CannonNetwork.on_init()
    LauncherStation.on_init()
    ReceiverStation.on_init()
    ScheduledDelivery.on_init()
    visualization_control.on_init()
    bonus_control.on_init()
end)

script.on_configuration_changed(function(event)
    CannonNetwork.on_init()
    LauncherStation.on_init()
    ReceiverStation.on_init()
    ScheduledDelivery.on_init()
    visualization_control.on_init()
    bonus_control.on_init()
    migrations.on_configuration_changed(event)
end)

script.on_event(defines.events.on_research_finished, function(event) bonus_control.update_bonus(event.research.force) end)
script.on_event(defines.events.on_research_reversed, function(event) bonus_control.update_bonus(event.research.force) end)
script.on_event(defines.events.on_force_reset, function(event) bonus_control.update_bonus(event.force) end)
script.on_event(defines.events.on_technology_effects_reset, function(event) bonus_control.update_bonus(event.force) end)

-- Capsule trigger effects raise their own custom events (see prototypes/base.lua).
---@param event EventData.on_script_trigger_effect
script.on_event(constants.capsule_launched_effect_id, function(event)
    if event.source_position and event.source_entity and event.source_entity.valid then
        local launcher = LauncherStation.get(event.source_entity)
        if launcher then launcher:launch() end
    end
end)
---@param event EventData.on_script_trigger_effect
script.on_event(constants.capsule_landed_effect_id, function(event)
    if not event.cause_entity or not event.cause_entity.valid then return end
    if event.cause_entity.name == constants.entity_capsule_inventory then
        local delivery = ScheduledDelivery.get(event.cause_entity.unit_number)
        if delivery then delivery:deliver() end
    end
end)

script.on_event(defines.events.on_object_destroyed, function(event)
    if event.type == defines.target_type.entity then
        if event.useful_id then
            LauncherStation.on_object_destroyed(event.useful_id)
            ReceiverStation.on_object_destroyed(event.useful_id)
        end
        ScheduledDelivery.on_object_destroyed(event.registration_number, event.useful_id)
    end
end)

script.on_event({
        defines.events.on_built_entity,
        defines.events.on_robot_built_entity,
        defines.events.on_space_platform_built_entity,
        defines.events.script_raised_revive,
    },
    ---@param event
    ---| EventData.on_built_entity
    ---| EventData.on_robot_built_entity
    ---| EventData.on_space_platform_built_entity
    ---| EventData.script_raised_revive
    function(event)
        if LauncherStation.is_station_entity(event.entity.name) then
            local settings = LauncherStation.read_settings(event.tags)
            LauncherStation.create(event.entity, settings)
        end
        if ReceiverStation.is_station_entity(event.entity.name) then
            local settings = ReceiverStation.read_settings(event.tags)
            ReceiverStation.create(event.entity, settings)
        end
    end)

local function transfer_ammo(station, ammo_inventory, target)
    local force = station.turret_entity.force
    station.turret_entity.force = "enemy"
    target.transfer_from_inventory(ammo_inventory)
    station.turret_entity.force = force
end
script.on_event(defines.events.on_space_platform_pre_mined, function(event)
    if LauncherStation.is_station_entity(event.entity.name) then
        local station = LauncherStation.get(event.entity)
        if station then
            local ammo_inventory = station:get_ammo_inventory()
            if not ammo_inventory.is_empty() then
                local target = event.platform.hub.get_inventory(defines.inventory.hub_main) --[[@as LuaInventory]]
                transfer_ammo(station, ammo_inventory, target)
            end
        end
    end
end)
script.on_event(defines.events.on_pre_player_mined_item, function(event)
    local player = game.players[event.player_index]
    if LauncherStation.is_station_entity(event.entity.name) then
        local station = LauncherStation.get(event.entity)
        if station then
            local ammo_inventory = station:get_ammo_inventory()
            if not ammo_inventory.is_empty() then
                local target = player.get_main_inventory() --[[@as LuaInventory]]
                transfer_ammo(station, ammo_inventory, target)
            end
        end
    end
end)
script.on_event(defines.events.on_robot_pre_mined, function(event)
    if LauncherStation.is_station_entity(event.entity.name) then
        local station = LauncherStation.get(event.entity)
        if station then
            local ammo_inventory = station:get_ammo_inventory()
            if not ammo_inventory.is_empty() then
                local target = event.robot.get_inventory(defines.inventory.robot_cargo) --[[@as LuaInventory]]
                transfer_ammo(station, ammo_inventory, target)
            end
        end
    end
end)

-- Undo/redo: keep station settings when a removal is undone. The settings are attached as a tag to the
-- player's "removed-entity" undo action, and written onto the restored ghost when the undo is applied
-- (2.1 always reports undo action tags).
local undo_settings_tag = "lct_station_settings"

---@param entity LuaEntity
---@return Tags? tags Settings in the same tag format used for blueprints/ghosts.
local function station_settings_tags(entity)
    local tags = {}
    if LauncherStation.is_station_entity(entity.name) then
        local launcher = LauncherStation.get(entity)
        if not launcher then return nil end
        LauncherStation.write_settings(tags, launcher.settings)
    elseif ReceiverStation.is_station_entity(entity.name) then
        local receiver = ReceiverStation.get(entity)
        if not receiver then return nil end
        ReceiverStation.write_settings(tags, receiver.settings)
    else
        return nil
    end
    return tags
end

---@class PendingUndoTag
---@field player_index uint
---@field name string
---@field position MapPosition
---@field surface_index uint
---@field tags Tags

---The undo action is recorded only after the mined/marked event, so capture the settings now
---and attach them on the next tick (see apply_pending_undo_tags).
---@param player LuaPlayer
---@param entity LuaEntity
local function tag_undo_removal(player, entity)
    local tags = station_settings_tags(entity)
    if not tags then return end
    storage.pending_undo_tags = storage.pending_undo_tags or {}
    table.insert(storage.pending_undo_tags, {
        player_index = player.index,
        name = entity.name,
        position = entity.position,
        surface_index = entity.surface_index,
        tags = tags,
    } --[[@as PendingUndoTag]])
end

local function apply_pending_undo_tags()
    local pending_list = storage.pending_undo_tags
    if not pending_list then return end
    storage.pending_undo_tags = nil
    for _, pending in ipairs(pending_list) do
        local player = game.get_player(pending.player_index)
        local stack = player and player.undo_redo_stack
        if stack then
            -- the removal is in one of the newest undo items
            for item_index = 1, math.min(3, stack.get_undo_item_count()) do
                local found = false
                for action_index, action in pairs(stack.get_undo_item(item_index)) do
                    local target = action.target
                    if action.type == "removed-entity" and target and target.name == pending.name
                        and target.position.x == pending.position.x and target.position.y == pending.position.y
                        and (action.surface_index == nil or action.surface_index == pending.surface_index)
                    then
                        stack.set_undo_tag(item_index, action_index, undo_settings_tag, pending.tags)
                        found = true
                        break
                    end
                end
                if found then break end
            end
        end
    end
end

script.on_event(defines.events.on_player_mined_entity, function(event)
    tag_undo_removal(game.players[event.player_index], event.entity)
end)
script.on_event(defines.events.on_marked_for_deconstruction, function(event)
    if event.player_index then
        tag_undo_removal(game.players[event.player_index], event.entity)
    end
end)
script.on_event(defines.events.on_undo_applied, function(event)
    for _, action in pairs(event.actions) do
        local tags = action.tags and action.tags[undo_settings_tag] --[[@as Tags?]]
        if action.type == "removed-entity" and tags and action.target then
            local surface = game.surfaces[action.surface_index or game.players[event.player_index].surface_index]
            local target = action.target
            -- restored as a ghost: settings apply when it is built
            local ghost = surface and surface.find_entities_filtered {
                name = "entity-ghost", ghost_name = target.name, position = target.position, limit = 1,
            }[1]
            -- (if the entity itself still exists, e.g. a cancelled deconstruction, its station kept its settings)
            if ghost then
                local ghost_tags = ghost.tags or {}
                for key, value in pairs(tags) do ghost_tags[key] = value end
                ghost.tags = ghost_tags
            end
        end
    end
end)

script.on_event(defines.events.on_entity_settings_pasted, function(event)
    -- Launcher
    local launcher_settings = nil
    if LauncherStation.is_station_entity(event.source.name) then
        local source = LauncherStation.get(event.source)
        if source then
            launcher_settings = source.settings
        end
    end
    if event.source.name == "entity-ghost" and LauncherStation.is_station_entity(event.source.ghost_name) then
        launcher_settings = LauncherStation.read_settings(event.source.tags)
    end
    if launcher_settings then
        if LauncherStation.is_station_entity(event.destination.name) then
            local destination = LauncherStation.get(event.destination)
            if destination then
                destination:set_settings(launcher_settings)
            end
        end
        if event.destination.name == "entity-ghost" and LauncherStation.is_station_entity(event.destination.ghost_name) then
            local tags = event.destination.tags or {}
            LauncherStation.write_settings(tags, launcher_settings)
            event.destination.tags = tags
        end
    end
    -- Receiver
    local receiver_settings = nil
    if ReceiverStation.is_station_entity(event.source.name) then
        local source = ReceiverStation.get(event.source)
        if source then
            receiver_settings = source.settings
        end
    end
    if event.source.name == "entity-ghost" and ReceiverStation.is_station_entity(event.source.ghost_name) then
        receiver_settings = ReceiverStation.read_settings(event.source.tags)
    end
    if receiver_settings then
        if ReceiverStation.is_station_entity(event.destination.name) then
            local destination = ReceiverStation.get(event.destination)
            if destination then
                destination:set_settings(receiver_settings)
            end
        end
        if event.destination.name == "entity-ghost" and ReceiverStation.is_station_entity(event.destination.ghost_name) then
            local tags = event.destination.tags or {}
            ReceiverStation.write_settings(tags, receiver_settings)
            event.destination.tags = tags
        end
    end
end)
---Blueprint pasted over an existing entity or ghost: apply the settings carried in the blueprint tags.
script.on_event(defines.events.on_blueprint_settings_pasted, function(event)
    local entity = event.entity
    if not entity or not entity.valid then return end
    if entity.name == "entity-ghost" then
        if LauncherStation.is_station_entity(entity.ghost_name) or ReceiverStation.is_station_entity(entity.ghost_name) then
            local launcher_settings = LauncherStation.read_settings(event.tags)
            local receiver_settings = ReceiverStation.read_settings(event.tags)
            if launcher_settings or receiver_settings then
                local tags = entity.tags or {}
                if launcher_settings then LauncherStation.write_settings(tags, launcher_settings) end
                if receiver_settings then ReceiverStation.write_settings(tags, receiver_settings) end
                entity.tags = tags
            end
        end
        return
    end
    if LauncherStation.is_station_entity(entity.name) then
        local launcher = LauncherStation.get(entity)
        if launcher and launcher:valid() then
            local launcher_settings = LauncherStation.read_settings(event.tags)
            if launcher_settings then launcher:set_settings(launcher_settings) end
            launcher:on_direction_changed()
        end
    elseif ReceiverStation.is_station_entity(entity.name) then
        local receiver = ReceiverStation.get(entity)
        local receiver_settings = ReceiverStation.read_settings(event.tags)
        if receiver and receiver:valid() and receiver_settings then
            receiver:set_settings(receiver_settings)
        end
    end
end)

script.on_event(defines.events.on_post_entity_died, function(event)
    if not event.ghost then return end
    -- Launcher
    if LauncherStation.is_station_entity(event.ghost.ghost_name) then
        local launcher = LauncherStation.get(event.unit_number)
        if launcher then
            local tags = event.ghost.tags or {}
            LauncherStation.write_settings(tags, launcher.settings)
            event.ghost.tags = tags
        end
    end
    -- Receiver
    if ReceiverStation.is_station_entity(event.ghost.ghost_name) then
        local receiver = ReceiverStation.get(event.unit_number)
        if receiver then
            local tags = event.ghost.tags or {}
            ReceiverStation.write_settings(tags, receiver.settings)
            event.ghost.tags = tags
        end
    end
end)
script.on_event(defines.events.on_player_setup_blueprint, function(event)
    local blueprint = event.stack or event.record
    if not blueprint then return end
    local entities = blueprint.get_blueprint_entities() --[[@as BlueprintEntity[]]
    if not entities then return end
    local updated = false
    for index, entity in ipairs(entities) do
        -- Launcher
        if LauncherStation.is_station_entity(entity.name) then
            local source = event.mapping.get()[index] --[[@as LuaEntity?]]
            if source then
                local launcher_settings = nil
                if source.name == "entity-ghost" then
                    launcher_settings = LauncherStation.read_settings(source.tags)
                else
                    local launcher = LauncherStation.get(source)
                    launcher_settings = launcher and launcher.settings
                end
                if launcher_settings then
                    local tags = entity.tags or {}
                    LauncherStation.write_settings(tags, launcher_settings)
                    entity.tags = tags
                    updated = true
                end
            end
        end
        -- Receiver
        if ReceiverStation.is_station_entity(entity.name) then
            local source = event.mapping.get()[index] --[[@as LuaEntity?]]
            if source then
                local receiver_settings = nil
                if source.name == "entity-ghost" then
                    receiver_settings = ReceiverStation.read_settings(source.tags)
                else
                    local receiver = ReceiverStation.get(source)
                    receiver_settings = receiver and receiver.settings
                end
                if receiver_settings then
                    local tags = entity.tags or {}
                    ReceiverStation.write_settings(tags, receiver_settings)
                    entity.tags = tags
                    updated = true
                end
            end
        end
    end
    if updated then blueprint.set_blueprint_entities(entities) end
end)

script.on_event(defines.events.on_entity_cloned, function(event)
    LauncherStation.on_entity_cloned(event.source, event.destination)
    ReceiverStation.on_entity_cloned(event.source, event.destination)
    ScheduledDelivery.on_entity_cloned(event.source, event.destination)
end)
script.on_event(defines.events.script_raised_teleported, function(event)
    LauncherStation.on_entity_teleported(event.entity)
    ReceiverStation.on_entity_teleported(event.entity)
end)

-- The launcher container is natively rotatable (2.1); keep the turret/ammo proxy in sync.
script.on_event({ defines.events.on_player_rotated_entity, defines.events.on_player_flipped_entity },
    ---@param event EventData.on_player_rotated_entity|EventData.on_player_flipped_entity
    function(event)
        if not LauncherStation.is_station_entity(event.entity.name) then return end
        local launcher = LauncherStation.get(event.entity)
        if launcher then launcher:on_direction_changed() end
    end)

script.on_event(defines.events.on_forces_merging, function(event)
    bonus_control.on_forces_merging(event)
    for network in CannonNetwork.all() do
        if network.force == event.source then
            local target_network = CannonNetwork.get_or_create(event.destination, network.surface, network.signal)
            for launcher in network.launchers:all() do
                launcher:set_network(target_network)
            end
            for receiver in network.receivers:all() do
                receiver:set_network(target_network)
            end
        end
    end
end)

script.on_event(defines.events.on_runtime_mod_setting_changed, function(event)
    settings_cache.on_runtime_mod_setting_changed(event)
    if event.setting_type == "runtime-global" and event.setting == constants.setting_entity_update_interval then
        CannonNetwork.resize_buckets()
    end
end)

---@param player LuaPlayer
local function update_player_selected_diode_status(player)
    if player.selected then
        if LauncherStation.is_station_entity(player.selected.name) then
            local launcher = LauncherStation.get(player.selected)
            if launcher then launcher:update_diode_status() end
        elseif ReceiverStation.is_station_entity(player.selected.name) then
            local receiver = ReceiverStation.get(player.selected)
            if receiver then receiver:update_diode_status() end
        end
    end
end
script.on_event(defines.events.on_tick, function(event)
    apply_pending_undo_tags()
    -- update network schedules
    for network in CannonNetwork.all() do
        network:update(event.tick)
    end
    local tick_index = event.tick % settings_cache.global[constants.setting_gui_update_interval]
    -- update station custom states
    for _, player in ipairs(game.connected_players) do
        update_player_selected_diode_status(player)
        if tick_index == 0 and player.opened and player.opened.object_name == "LuaEntity" then
            if LauncherStation.is_gui_entity(player.opened.name) then
                local entity = player.opened --[[@as LuaEntity]]
                local launcher = LauncherStation.get(entity)
                if launcher then
                    launcher:update_diode_status()
                    launcher_gui.refresh(player, launcher)
                end
            end
            if ReceiverStation.is_gui_entity(player.opened.name) then
                local entity = player.opened --[[@as LuaEntity]]
                local receiver = ReceiverStation.get(entity)
                if receiver then
                    receiver:update_diode_status()
                    receiver_gui.refresh(player, receiver)
                end
            end
        end
    end
end)

-- Visualization control events
script.on_event(defines.events.on_player_cursor_stack_changed, function(event)
    visualization_control.on_cursor_stack_changed(event)
end)
script.on_event(defines.events.on_selected_entity_changed, function(event)
    visualization_control.on_selected_entity_changed(event)
    update_player_selected_diode_status(game.players[event.player_index])
end)
script.on_event(defines.events.on_player_changed_surface, function(event)
    visualization_control.on_cursor_stack_changed(event)
end)
script.on_event(defines.events.on_player_left_game, function(event)
    visualization_control.on_player_left_game(event)
end)

-- GUI events
script.on_event({
    defines.events.on_gui_opened,
    defines.events.on_gui_closed,
    defines.events.on_player_controller_changed,
    ---@param event
    ---| EventData.on_gui_opened
    ---| EventData.on_gui_closed
    ---| EventData.on_player_controller_changed
}, function(event)
    local player = game.get_player(event.player_index) --[[@as LuaPlayer]]
    receiver_gui.destroy(player)
    launcher_gui.destroy(player)
    if player.opened_gui_type ~= defines.gui_type.entity then return end
    local entity = player.opened --[[@as LuaEntity]]

    if ReceiverStation.is_station_entity(entity.name) then
        local receiver = ReceiverStation.get(entity)
        player.opened = receiver and receiver:valid() and receiver:get_gui_proxy() or nil
    elseif LauncherStation.is_station_entity(entity.name) then
        local launcher = LauncherStation.get(entity)
        player.opened = launcher and launcher:valid() and launcher:get_gui_proxy() or nil
    elseif ReceiverStation.is_gui_entity(entity.name) then
        local receiver = ReceiverStation.get(entity)
        if receiver and receiver:valid() then
            receiver:update_diode_status()
            receiver_gui.refresh(player, receiver)
        end
    elseif LauncherStation.is_gui_entity(entity.name) then
        local launcher = LauncherStation.get(entity)
        if launcher and launcher:valid() then
            launcher:update_diode_status()
            launcher_gui.refresh(player, launcher)
        end
    end
end)
---@param event
---| EventData.on_gui_click
---| EventData.on_gui_elem_changed
---| EventData.on_gui_text_changed
---| EventData.on_gui_confirmed
---| EventData.on_gui_checked_state_changed
---| EventData.on_gui_value_changed
---| EventData.on_gui_text_changed
---| EventData.on_gui_selection_state_changed
---| EventData.on_gui_hover
---| EventData.on_gui_leave
local function delegate_gui_event_handler(event)
    local handlers = event.element.tags[constants.gui_tag_event_handlers] --[[@as {[string]: string?}]]
    if not handlers then return end
    local handler_name
    for k, v in pairs(handlers) do
        if defines.events[k] == event.name then
            handler_name = v
            break
        end
    end
    if handler_name then
        local sep = string.find(handler_name, ".", 0, true)
        local handler_module = string.sub(handler_name, 0, sep - 1)
        local handler_func = string.sub(handler_name, sep + 1)
        if handler_module == "receiver_gui" then
            receiver_gui[handler_func](game.get_player(event.player_index), event)
        elseif handler_module == "launcher_gui" then
            launcher_gui[handler_func](game.get_player(event.player_index), event)
        elseif handler_module == "signal_condition" then
            signal_condition[handler_func](game.get_player(event.player_index), event)
        else
            error("Invalid GUI event handler: " .. handler_name)
        end
    end
end
script.on_event({
    defines.events.on_gui_click,
    defines.events.on_gui_elem_changed,
    defines.events.on_gui_text_changed,
    defines.events.on_gui_confirmed,
    defines.events.on_gui_checked_state_changed,
    defines.events.on_gui_value_changed,
    defines.events.on_gui_text_changed,
    defines.events.on_gui_selection_state_changed,
    defines.events.on_gui_inventory_action,
}, delegate_gui_event_handler)

script.on_event({
    defines.events.on_gui_hover,
    defines.events.on_gui_leave,
    ---@param event
    ---| EventData.on_gui_hover
    ---| EventData.on_gui_leave
}, function(event)
    -- Track hover state in a tag if such tag already exists
    if event.element.tags[constants.gui_tag_tracked_hover_state] ~= nil then
        local tags = event.element.tags
        tags[constants.gui_tag_tracked_hover_state] = event.name == defines.events.on_gui_hover
        event.element.tags = tags
    end

    delegate_gui_event_handler(event)
end)

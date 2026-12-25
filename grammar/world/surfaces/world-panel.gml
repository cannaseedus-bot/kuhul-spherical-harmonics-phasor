graph [
  schema "gml-registry/1"
  graph_id "registry/gml-entity-world-panel"
  extension [ schema_id "kuhul.world.entity/1" owner "kuhul.world" ]

  requires [ schema_id "kuhul.world.projection/1"
             reason "lwFace/rwFace perspective formulas project panel corners in wall space." ]
  requires [ schema_id "kuhul.world.surface/1"
             reason "WorldPanel is mounted onto a WorldSurface. surface_ref must name a declared surface." ]

  # WORLD PANEL ENTITY
  #
  # A WorldPanel is a semantic object mounted onto a WorldSurface (or floating as a hologram).
  # It is NOT a wall texture — it is an interactive display, sign, terminal, or dialogue surface.
  #
  # Separation of responsibilities from WorldSurface:
  #   WorldSurface  = Continuous physical geometry (wall, floor, ceiling — always visible)
  #   WorldPanel    = Mounted object with content, interaction, and semantic ownership
  #
  # Three panel_mode values:
  #   surface_mounted  — attached to wall geometry; corners follow wall perspective projection
  #   world_billboard  — exists in world space but face toward camera at all times
  #   screen_overlay   — fixed to player display; no world-space projection applied

  field [ name "entity_type"   value "WorldPanel" ]
  field [ name "schema_version" value "1" ]

  # ==========================================================
  # PANEL MODES
  # ==========================================================

  node [ id 1  kind "PanelMode"  name "surface_mounted"
         description "Panel corners computed by lwFace() or rwFace() — follows wall perspective projection exactly."
         projection_fn "lwFace(z, hL, hR, v1, v2)"
         note "The 8-pt polygon output from lwFace/rwFace becomes the panel bounding region. Inner content clips to this polygon." ]

  node [ id 2  kind "PanelMode"  name "world_billboard"
         description "Panel exists at a world_position but always faces the camera. Use for holograms, floating markers, NPC labels."
         projection_fn "screenCenter(world_position) + fixed_size_at_depth(depth)"
         note "The panel does not rotate with the wall. Scales with depth (smaller at distance)." ]

  node [ id 3  kind "PanelMode"  name "screen_overlay"
         description "Panel is fixed to the player's display surface. Not affected by world_distance."
         projection_fn "identity — position is in screen coordinates"
         note "Use for HUD elements, mission objectives, inventory. Not a world entity; no depth projection." ]

  # ==========================================================
  # CONTENT TYPES
  # ==========================================================

  node [ id 10  kind "ContentType"  name "npc_dialogue"
         description "Text or sequence owned by an NPC entity."
         required_fields "source, message"
         note "source is an entity id (npc_merchant_001). message is the initial greeting. Full dialogue tree lives in the NPC entity, not here." ]

  node [ id 11  kind "ContentType"  name "mission_objective"
         description "Waypoint, quest marker, or progress display."
         required_fields "objective_id, status"
         note "Panel updates when objective_id changes state." ]

  node [ id 12  kind "ContentType"  name "game_terminal"
         description "Interactive terminal: inventory, map, equipment."
         required_fields "terminal_type"
         note "terminal_type: inventory | map | equipment | comms" ]

  node [ id 13  kind "ContentType"  name "environmental_sign"
         description "Static or animated sign, advertisement, or hologram."
         required_fields "text"
         note "No interaction trigger required. Rendered as SVG text or image inside the panel polygon." ]

  node [ id 14  kind "ContentType"  name "cssc_display"
         description "Live CSS-C or SH-wave data display. Shows band values, coherence, or computed field outputs."
         required_fields "data_source"
         note "data_source: cssc.bands[n], world.distance, world.coherence, etc. Useful for debug or in-world field monitors." ]

  # ==========================================================
  # INTERACTION TRIGGERS
  # ==========================================================

  node [ id 20  kind "InteractionTrigger"  name "player_proximity"
         description "Activates when player world_position is within trigger_radius."
         parameter "trigger_radius"
         note "Proximity is measured in world-space depth units. Default radius = 2.0." ]

  node [ id 21  kind "InteractionTrigger"  name "look_at"
         description "Activates when player camera direction is within angle_threshold of the panel normal."
         parameter "angle_threshold_deg" ]

  node [ id 22  kind "InteractionTrigger"  name "always_on"
         description "Panel content is always visible. No player action required."
         note "Used for environmental_sign and cssc_display content types." ]

  # ==========================================================
  # RENDERER CONTRACT
  # ==========================================================
  #
  # For panel_mode = surface_mounted on the left wall:
  #   z = depth_from_world_position(world_position.depth, world.distance)
  #   polygon = lwFace(z, hL=0.28, hR=1.0, v1, v2)
  #   content is rendered clipped to polygon bounds
  #   opacity = fade_formula(z) * content_visibility(interaction.state)
  #
  # For panel_mode = surface_mounted on the right wall:
  #   polygon = rwFace(z, fL=0.0, fR=0.68, v1, v2)
  #
  # WorldPanels are rendered ABOVE WorldSurface geometry (higher z-order in SVG).
  # They do NOT replace or modify WorldSurface elements.

  operator [
    name "RENDER_WORLD_PANEL"
    signature "world_position + panel_mode → polygon + content_region"
    authority "render_only"
    motion_source "world.distance"
    note "Panel position in world space is fixed. world.distance scrolls the world around it; the panel appears to move toward/away from the camera. When depth = world.distance, the panel is at z≈1 (at camera). Use world_position.depth to set the panel's initial distance ahead."
  ]

  # ==========================================================
  # EXAMPLE NODE — NPC message panel (from world-panel design spec)
  # ==========================================================

  node [
    id 200
    kind "WorldPanel"
    name "npc-message-panel"

    surface_ref "wall-left"
    panel_mode "surface_mounted"
    anchor_mode "world_space"

    world_position [
      u 0.5
      v 0.45
      depth 24.0
    ]

    orientation "surface_aligned"

    content [
      type "npc_dialogue"
      source "npc_merchant_001"
      message "Welcome to Sector 7."
    ]

    interaction [
      trigger "player_proximity"
      trigger_radius 3.0
      action "open_dialogue"
    ]

    render [
      mode "svg"
      perspective true
      persistent true
      cssc_binding "bands[1]"
      note "Panel illumination modulated by wall-left band_1 (amber neon). Panel dims as lattice energy drops."
    ]
  ]
]

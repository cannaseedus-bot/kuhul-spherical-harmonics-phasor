graph [
  schema "gml-registry/1"
  graph_id "registry/gml-world-projection"
  extension [ schema_id "kuhul.world.projection/1" owner "kuhul.world" ]

  requires [ schema_id "kuhul.world.grammar/1"
             reason "world_declaration provides VP, scene_width, scene_height, motion parameters" ]

  # THE SHARED PROJECTION CONTRACT
  #
  # This contract is the authority for how world-space coordinates map to screen space.
  # Every surface (floor, roof, wall-left, wall-right) uses these formulas.
  # The renderer reads world.distance from the motion runtime and calls these
  # projection operators. No surface may define its own competing projection.
  #
  # World coordinate system:
  #   z_norm: 0.0 = at VP (maximum depth, far), 1.0 = at camera (minimum depth, near)
  #   The VP sits at screen (320, 126) for cyber_tunnel-v1.
  #
  # World.distance is the single input that drives ALL surfaces:
  #   phase(tile_i, n_tiles) = (world.distance / TILE_DEPTH + i / n_tiles) % 1.0
  #   z_norm = phase
  #   Each surface feeds its tile phases into these projection formulas.
  #   No surface maintains its own independent motion counter.
  #
  # This contract eliminates the synchronization problem: when all surfaces read
  # from world.distance, the road cannot scroll faster than the wall,
  # and the ceiling cannot drift relative to the floor.

  contract [ name "projection_params"
             required "scene_w" required "scene_h"
             required "vp_x" required "vp_y"
             required "road_left_near" required "road_right_near" ]

  contract [ name "surface_projection"
             required "surface" required "z_norm" required "u" required "v" ]

  # ── Declared constants for cyber_tunnel-v1 ──
  field [ name "scene_w"          value 640   applies_to "projection_params" ]
  field [ name "scene_h"          value 360   applies_to "projection_params" ]
  field [ name "vp_x"             value 320   applies_to "projection_params" ]
  field [ name "vp_y"             value 126   applies_to "projection_params" ]
  field [ name "road_left_near"   value 100   applies_to "projection_params"
          note "Road left edge x at z_norm=1 (viewer level)." ]
  field [ name "road_right_near"  value 540   applies_to "projection_params"
          note "Road right edge x at z_norm=1 (viewer level)." ]
  field [ name "road_left_far"    value 295   applies_to "projection_params"
          note "Road left edge x at z_norm=0 (VP level). Derived: vp_x - (vp_x - road_left_near)." ]
  field [ name "road_right_far"   value 345   applies_to "projection_params"
          note "Road right edge x at z_norm=0 (VP level). Derived: vp_x + (road_right_near - vp_x)." ]

  field [ name "TILE_DEPTH"  value 1.0   applies_to "projection_params"
          note "World units per tile cycle. At TILE_DEPTH=1.0: a full depth cycle [0,1] per world unit. Increasing TILE_DEPTH spaces tiles further apart in world space (tiles appear less frequently)." ]

  # ==========================================================
  # PROJECTION FORMULAS (authoritative, implemented in renderer)
  # ==========================================================

  # Road left edge x at depth z_norm:
  #   Lx(z) = 295 - 195*z
  #   At z=0 (VP): Lx = 295  (road meets VP on left side)
  #   At z=1 (viewer): Lx = 100  (road left edge at viewer level)
  note "Lx(z) = road_left_far - (road_left_far - road_left_near) * z  =  295 - 195*z"
  note "Rx(z) = road_right_far + (road_right_near - road_right_far) * z  =  345 + 195*z"

  # Wall top y at depth z_norm (the ceiling line = where ceiling meets wall):
  #   Ty(z) = vp_y * (1 - z)
  #   At z=0: Ty = 126 (at VP height, wall has zero height)
  #   At z=1: Ty = 0   (wall extends full height at viewer level)
  note "Ty(z) = vp_y * (1 - z)  =  126 * (1 - z)"

  # Wall bottom y at depth z_norm (the floor line = where wall meets road):
  #   By(z) = vp_y + (scene_h - vp_y) * z
  #   At z=0: By = 126 (at VP, same as ceiling — zero height)
  #   At z=1: By = 360 (extends to bottom of frame at viewer level)
  note "By(z) = vp_y + (scene_h - vp_y) * z  =  126 + 234*z"

  # Wall height at depth z:
  #   WallH(z) = By(z) - Ty(z) = vp_y*(1-z) + (scene_h-vp_y)*z - vp_y*(1-z) = scene_h*z
  #   = 360*z
  #   At z=0: WallH = 0 (walls have no visible height at VP)
  #   At z=1: WallH = 360px (full frame height at viewer level)
  note "WallH(z) = scene_h * z  =  360*z"

  # LEFT WALL surface projection:
  #   UV space: U=depth(0=far,1=near), V=vertical(0=ceiling,1=floor)
  #   Given (u, v): screen_x = Lx(u), screen_y = Ty(u) + v * WallH(u)
  #   For a panel occupying horizontal fraction [w1, w2] of the wall:
  #     screen_x_right = Lx(u)
  #     screen_x_left  = Lx(u) * (1 - w2)   (scales toward 0 as u→1)
  note "left_wall(u, v) → screen_x = Lx(u), screen_y = Ty(u) + v * WallH(u)"
  note "left_wall panel right edge = Lx(u), left edge = Lx(u) * (1 - panel_width_norm)"

  # RIGHT WALL surface projection:
  #   Mirror of left wall.
  note "right_wall(u, v) → screen_x = Rx(u), screen_y = Ty(u) + v * WallH(u)"
  note "right_wall panel left edge = Rx(u), right edge = Rx(u) + (scene_w - Rx(u)) * panel_width_norm"

  # FLOOR surface projection:
  #   UV space: U=depth(0=VP,1=viewer), V=lateral(0=left edge, 1=right edge)
  #   screen_y = By(u) = Ty(u) + WallH(u) = 126 + 234*u
  #   screen_x = Lx(u) + v * (Rx(u) - Lx(u))
  note "floor(u, v) → screen_y = By(u), screen_x = Lx(u) + v * (Rx(u) - Lx(u))"
  note "floor width at depth u: Rx(u) - Lx(u) = 345+195u - 295+195u = 50 + 390*u"
  note "Floor width: 50px at VP (u=0), 440px at viewer (u=1) ✓"

  # ROOF surface projection:
  #   UV space: U=depth(0=VP,1=viewer), V=lateral(0=left ceiling, 1=right ceiling)
  #   screen_y = Ty(u)
  #   screen_x for ceiling: spans from left-ceiling-line to right-ceiling-line
  #   Left ceiling line: goes from VP(295,145) to screen-left(0,0)
  #   At depth u: left ceiling x = 295 * (1-u), y = 126*(1-u)
  #   Right ceiling x = 345 + 295*(u) ... hmm: goes from (345,145) to (640, 0)
  #   At depth u: right ceiling x = 345 + 295*u, y = 126*(1-u)
  note "roof(u, v) → screen_y = Ty(u), screen_x = left_ceil_x(u) + v * ceil_width(u)"
  note "left_ceil_x(u) = 295*(1-u)         [from VP(295) to left(0)]"
  note "right_ceil_x(u) = 345 + 295*u      [from VP(345) to right(640)]"
  note "ceil_width(u) = right_ceil_x - left_ceil_x = 50 + 590*u"

  # ==========================================================
  # WORLD.DISTANCE → TILE PHASE
  # ==========================================================

  note "phase(world_distance, tile_period, tile_index, n_tiles)"
  note "  = (world_distance / tile_period + tile_index / n_tiles) % 1.0"
  note "  = z_norm for this tile slot at this distance"
  note ""
  note "This is the ONLY formula that maps world.distance to tile depth."
  note "No surface adds an independent speed multiplier to world.distance."
  note "All surfaces share the same world.distance value."
  note "If a surface appears to scroll faster visually (e.g., nearby ceiling details"
  note "vs. distant VP geometry), that is because nearby tiles have higher z_norm"
  note "and their projected positions change more per unit of world.distance — "
  note "perspective does the work, not independent speeds."

  # ==========================================================
  # OPERATORS
  # ==========================================================

  operator [
    name "PROJECT_SURFACE_POINT"
    signature "surface_id + u + v → screen_x + screen_y"
    authority "render_only"
    note "Applies the declared surface projection formula for the given surface. Returns exact screen-space coordinates. Called once per corner per visible tile per frame."
  ]

  operator [
    name "PHASE_TO_Z"
    signature "world_distance + tile_period + tile_index + n_tiles → z_norm"
    authority "render_only"
    note "The phase formula. This is the single motion bridge between world.distance and all surface projections."
  ]

  operator [
    name "Z_TO_SCALE"
    signature "z_norm → perspective_scale"
    authority "render_only"
    note "perspective_scale = z_norm. All sizes (tile width, height, detail element sizes) multiply by z_norm. At VP (z=0): all sizes → 0. At viewer (z=1): full declared size."
  ]
]

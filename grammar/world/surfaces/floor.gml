graph [
  schema "gml-registry/1"
  graph_id "registry/gml-surface-floor"
  extension [ schema_id "kuhul.world.surface/1" owner "kuhul.world" ]

  requires [ schema_id "kuhul.world.projection/1" ]

  # FLOOR SURFACE — asphalt road
  #
  # The floor is the most visible surface in a tunnel. It carries the strongest
  # forward-motion signal because the viewer's eye naturally tracks the road.
  #
  # Three independent floor layers:
  #   LAYER 1 — base road surface (static gradient, no tiling)
  #   LAYER 2 — road seam lines (tiled, world.distance driven)
  #   LAYER 3 — center dashes (tiled, world.distance driven)
  #
  # Screen space:
  #   Left edge at depth z:   Lx(z) = 295 - 195*z
  #   Right edge at depth z:  Rx(z) = 345 + 195*z
  #   Y at depth z:           By(z) = 126 + 234*z
  #   Road width at depth z:  Rx(z) - Lx(z) = 50 + 390*z

  field [ name "surface_id"    value "floor" ]
  field [ name "motion_source" value "world.distance" ]

  # ==========================================================
  # LAYER 1 — base asphalt (static)
  # ==========================================================

  node [ id 1  kind "Material"  name "asphalt"
         base_color   "#101018"
         near_color   "#181820"
         far_color    "#0a0a10"
         note "Slight warm-to-cool gradient: lighter near viewer (z=1), darker at VP (z=0). The road feels like it recedes into shadow." ]

  node [ id 2  kind "StaticElement"  name "road-gradient"
         element "rect"
         x 0  y 126  w 640  h 234
         fill "url(#road-depth-gradient)"
         note "Full road trapezoid fill. The clip-path and gradient together define the visible asphalt. Static — no per-frame update needed for the base fill." ]

  node [ id 3  kind "StaticElement"  name "road-neon-glow"
         element "ellipse"
         cx 320  cy 310  rx 180  ry 50
         fill "url(#road-neon-glow)"
         opacity 0.3
         note "Warm neon reflection from the tunnel frame lights. Stationary because it represents ambient light pooling in the center of the lane. The position tracks roughly with road-center anchor." ]

  # ==========================================================
  # LAYER 2 — road seam lines (depth tiles)
  # ==========================================================
  #
  # Horizontal seam lines span the full road width at a given depth.
  # They look like expansion joints in the asphalt.
  # 10 slots, each a horizontal stripe at some depth z.
  #
  # projectFloorSeam(z) → {x, y, w, h}:
  #   y = 126 + 234*z
  #   x = 295 - 195*z
  #   w = 390*z + 50       (road width at this depth)
  #   h = max(0.4, 1.8*z)  (seam is very thin far away, ~2px near)

  field [ name "seam_slots"   value 10 ]
  field [ name "seam_period"  value 0.9  note "Seams appear slightly more frequently than wall tiles." ]

  node [ id 10  kind "Material"  name "road-seam"
         fill        "#0a0a14"
         note "Seam is slightly darker and cooler than the base asphalt." ]

  field [ name "seam_fade_formula"  value "min(1, z*3.0) * 0.6"
          note "Seams fade in sharply from VP and are most visible near the viewer." ]

  # ==========================================================
  # LAYER 3 — center dashes
  # ==========================================================
  #
  # Center lane dashes. Classic road marking: broken white/yellow line.
  # 8 slots.
  #
  # projectCenterDash(z) → {x, y, w, h}:
  #   y = 126 + 234*z - dashH/2
  #   x = 320 - dashW/2    (center of road at any depth — x=320 is VP x)
  #   dashW = max(1, 8*z)
  #   dashH = max(0.5, 20*z)

  field [ name "dash_slots"   value 8 ]
  field [ name "dash_period"  value 0.75  note "Dashes are more closely spaced than seams." ]

  node [ id 20  kind "Material"  name "road-dash"
         fill    "#ffffee"
         opacity 0.55
         note "Slightly warm white. At full opacity the dash would be too bright vs the dark tunnel." ]

  field [ name "dash_fade_formula"  value "min(1, z*2.5) * 0.55" ]

  # ==========================================================
  # LAYER 4 — edge lines (static, one per side)
  # ==========================================================
  #
  # The road edge lines run from VP to viewer as static polygons.
  # They were in v2 (lane-left, lane-right elements). Keep them.
  # They are NOT tiled — they are drawn once and do not scroll.

  node [ id 30  kind "StaticElement"  name "left-lane-line"
         element "polygon"
         points "295,126 100,360 107,360 297,126"
         fill "#eeeecc"
         opacity 0.45
         note "2px wide at viewer, converges to 0 at VP. Same as v2 fix." ]

  node [ id 31  kind "StaticElement"  name "right-lane-line"
         element "polygon"
         points "345,126 533,360 540,360 348,126"
         fill "#eeeecc"
         opacity 0.45 ]

  # ==========================================================
  # RENDERER CONTRACT
  # ==========================================================
  #
  # for i in 0..seam_slots-1:
  #   z = (world.distance / seam_period + i / seam_slots) % 1.0
  #   {x, y, w, h} = projectFloorSeam(z)
  #   opacity = seam_fade_formula(z)
  #   update: frs-{i} rect
  #
  # for i in 0..dash_slots-1:
  #   z = (world.distance / dash_period + i / dash_slots) % 1.0
  #   {x, y, w, h} = projectCenterDash(z)
  #   opacity = dash_fade_formula(z)
  #   update: frd-{i} rect

  operator [
    name "RENDER_FLOOR"
    signature "world_distance → 10×seam + 8×dash"
    authority "render_only"
    motion_source "world.distance"
    note "SVG elements: frs-0..frs-9 (seams), frd-0..frd-7 (dashes). Static elements (gradient, neon glow, edge lines) drawn once at init."
  ]
]

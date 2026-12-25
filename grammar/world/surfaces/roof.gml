graph [
  schema "gml-registry/1"
  graph_id "registry/gml-surface-roof"
  extension [ schema_id "kuhul.world.surface/1" owner "kuhul.world" ]

  requires [ schema_id "kuhul.world.projection/1" ]

  # ROOF SURFACE — structural ceiling
  #
  # The roof is the second-most-noticed surface. It frames the top of the tunnel
  # and closes the space. Without it the tunnel feels open-topped and fake.
  #
  # The ceiling occupies screen space ABOVE the vanishing point:
  #   The road VP is at (320, 126). The ceiling converges from screen top toward VP.
  #   At depth z:
  #     Screen y:          Ty(z) = 126 * (1-z)   (from 126 at VP to 0 at viewer)
  #     Left ceiling x:    295 * (1-z)             (from VP-left at 295 to screen-left at 0)
  #     Right ceiling x:   345 + 295*z             (from VP-right at 345 to screen-right at 640)
  #     Ceiling width:     50 + 590*z
  #
  # Two independent ceiling layers:
  #   LAYER 1 — ceiling panels (depth tiled, 6 slots)
  #   LAYER 2 — structural I-beams (depth tiled, 4 slots, spaced further apart)

  field [ name "surface_id"    value "roof" ]
  field [ name "motion_source" value "world.distance" ]

  # ==========================================================
  # MATERIAL
  # ==========================================================

  node [ id 1  kind "Material"  name "structural-ceiling"
         base_fill       "#0c0d1e"
         panel_fill      "#0e0f22"
         beam_fill       "#141628"
         beam_edge_color "#1a1c30"
         light_fixture   "#ccddff"
         light_glow      "#aabbee"
         note "Ceiling is slightly cooler/bluer than the walls. The structural beams are darker than panels (they recede). Light fixtures emit cool-white/blue (indoor fluorescent, not neon amber)." ]

  # ==========================================================
  # LAYER 1 — ceiling panels (depth tiles)
  # ==========================================================
  #
  # Ceiling panels are horizontal strips that span the ceiling width at their depth.
  # They look like overhead acoustic panels or metal decking.
  #
  # projectCeilingPanel(z) → {x, y, w, h}:
  #   y     = 126*(1-z) - panelH/2         (centered on ceiling line Ty(z))
  #   x     = 295*(1-z)                     (left ceiling edge)
  #   w     = 50 + 590*z                    (ceiling width)
  #   panelH = max(1, 20*z)                 (panel depth in screen px — grows near viewer)
  #
  # Note: at z=1 (viewer), ceiling width=640, y≈-10 to +10 — the ceiling is fully visible.
  # At z=0.3 (mid-depth), ceiling width=227, y≈88 — small panel approaching VP.

  field [ name "panel_slots"   value 6 ]
  field [ name "panel_period"  value 1.1  note "Ceiling panels spaced slightly further apart than wall tiles." ]

  node [ id 10  kind "VectorElement"  name "ceiling-panel"
         element "rect"
         fill "material.panel_fill"
         stroke "material.beam_edge_color"
         stroke_width_px 0.6
         note "Full-width ceiling panel at depth z. Width and position derived from projection.gml roof formulas." ]

  node [ id 11  kind "VectorElement"  name "ceiling-light-left"
         element "rect"
         fill "material.light_fixture"
         filter "blur(2*z)  color: material.light_glow"
         bounds [ x_norm 0.08  y 0.0  w_norm 0.12  h 1.0 ]
         opacity_formula "min(1, z*1.8) * 0.65"
         note "Light fixture strip on left third of panel. Runs the full panel height (a strip of illumination, not a spot)." ]

  node [ id 12  kind "VectorElement"  name "ceiling-light-right"
         element "rect"
         fill "material.light_fixture"
         filter "blur(2*z)  color: material.light_glow"
         bounds [ x_norm 0.80  y 0.0  w_norm 0.12  h 1.0 ]
         opacity_formula "min(1, z*1.8) * 0.65"
         note "Matching light strip on right third. The two strips flank the center, reinforcing bilateral symmetry of the tunnel." ]

  field [ name "panel_fade_formula"  value "min(1, z*1.8) * 0.80" ]

  # ==========================================================
  # LAYER 2 — structural I-beams (depth tiles)
  # ==========================================================
  #
  # I-beams are thicker, darker horizontal bars that span the ceiling at regular
  # depth intervals. They look like structural transverse beams.
  #
  # projectCeilingBeam(z) → {x, y, w, h}:
  #   y     = 126*(1-z) - beamH/2
  #   x     = 295*(1-z)
  #   w     = 50 + 590*z
  #   beamH = max(2, 36*z)                  (beams are thicker than panels)
  #
  # Beams should appear BEHIND (lower z-order than) panels so panels sit between beams.

  field [ name "beam_slots"   value 4 ]
  field [ name "beam_period"  value 1.4  note "Beams are more widely spaced than panels (structural members)." ]

  node [ id 20  kind "VectorElement"  name "i-beam"
         element "rect"
         fill "material.beam_fill"
         stroke "material.beam_edge_color"
         stroke_width_px 1.0
         note "Transverse structural beam. Wider and darker than ceiling panels. z-order: beams below panels." ]

  node [ id 21  kind "VectorElement"  name "beam-flange"
         element "rect"
         fill "material.beam_edge_color"
         bounds [ x 0.0  y_norm 0.0  w 1.0  h_norm 0.08 ]
         note "Top flange of I-beam (the flat cap). Slightly lighter than web, emphasizes structural depth." ]

  field [ name "beam_fade_formula"  value "min(1, z*1.5) * 0.90" ]

  # ==========================================================
  # RENDERER CONTRACT
  # ==========================================================
  #
  # for i in 0..panel_slots-1:
  #   z = (world.distance / panel_period + i / panel_slots) % 1.0
  #   {x, y, w, h} = projectCeilingPanel(z)
  #   opacity = panel_fade_formula(z)
  #   update: rcp-{i}-panel, rcp-{i}-lightL, rcp-{i}-lightR
  #
  # for i in 0..beam_slots-1:
  #   z = (world.distance / beam_period + i / beam_slots) % 1.0
  #   {x, y, w, h} = projectCeilingBeam(z)
  #   opacity = beam_fade_formula(z)
  #   update: rcb-{i}-beam, rcb-{i}-flange

  operator [
    name "RENDER_ROOF"
    signature "world_distance → 6×panel(3 elements each) + 4×beam(2 elements each)"
    authority "render_only"
    motion_source "world.distance"
    note "SVG elements: rcp-{0..5}-{panel,lightL,lightR}, rcb-{0..3}-{beam,flange}. Z-order: beams below panels. Both above static ceiling fill."
  ]

  # ==========================================================
  # STATIC BACKGROUND
  # ==========================================================

  node [ id 30  kind "StaticElement"  name "ceiling-fill"
         element "polygon"
         points "295,126 345,126 640,0 0,0"
         fill "#0a0b1c"
         note "Static base ceiling polygon. The tiled panels and beams slide in front of this." ]

  node [ id 31  kind "StaticElement"  name "ceiling-convergence-lines"
         element "lines"
         count 5
         from_point "VP (320, 126)"
         to_line "screen top edge y=0, spread across x=[0, 640]"
         stroke "#12142c"
         stroke_width 0.5
         opacity 0.7 ]
]

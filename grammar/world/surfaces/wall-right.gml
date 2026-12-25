graph [
  schema "gml-registry/1"
  graph_id "registry/gml-surface-wall-right"
  extension [ schema_id "kuhul.world.surface/1" owner "kuhul.world" ]

  requires [ schema_id "kuhul.world.projection/1" ]

  # RIGHT WALL SURFACE
  #
  # Mirror geometry of wall-left but with distinct material and vector map.
  # The right wall suggests machinery/infrastructure panels — KUHUL semantic color
  # (cyan, channel B) rather than the amber structural color of the left wall.
  #
  # Screen space:
  #   Left boundary:  Rx(z) = 345 + 195*z
  #   Right boundary: Rx(z) + (640 - Rx(z)) * panel_width_norm
  #   Vertical span:  Ty(z) to By(z)

  field [ name "surface_id"      value "wall-right" ]
  field [ name "motion_source"   value "world.distance" ]
  field [ name "tile_slots"      value 8 ]
  field [ name "tile_period"     value 1.0 ]
  field [ name "panel_width_norm" value 0.68
          note "Slightly narrower than left wall (68%) to suggest asymmetric industrial design." ]

  # ==========================================================
  # MATERIAL — machinery/infrastructure theme
  # ==========================================================

  node [ id 1  kind "Material"  name "machinery-panel"
         base_fill       "#0c1218"
         panel_fill      "#0f1522"
         seam_color      "#080c14"
         rivet_fill      "#283040"
         neon_color      "#00aadd"
         neon_glow_color "#00ccff"
         note "Cyan accent — KUHUL semantic color for active output (channel B, Wo-phase binding). The right wall is the 'active output' wall; left wall is 'structural amber'." ]

  # ==========================================================
  # VECTOR MAP
  # ==========================================================

  field [ name "panel_height_norm"  value 0.40
          note "Slightly taller panels than left wall (40% vs 36%) for visual asymmetry." ]

  field [ name "tile_v_positions"
          value "[0.20, 0.55, 0.35, 0.72, 0.16, 0.48, 0.65, 0.84]"
          note "Staggered V positions for right wall tiles, offset from left wall for depth parallax." ]

  node [ id 10  kind "VectorElement"  name "panel-background"
         element "rect"
         fill "material.panel_fill"
         stroke "material.seam_color"
         stroke_width_px 0.8
         bounds [ x 0.0  y 0.0  w 1.0  h 1.0 ] ]

  node [ id 11  kind "VectorElement"  name "vertical-seam"
         element "rect"
         fill "material.seam_color"
         bounds [ x 0.35  y 0.04  w_px 1.0  h 0.92
                  note "w_px: 1px × z. Vertical seam — right wall panels have vertical rather than horizontal divisions. Infrastructure racks run top-to-bottom." ]
         note "Vertical panel division line, suggesting equipment rack column." ]

  node [ id 12  kind "VectorElement"  name "horizontal-seam"
         element "rect"
         fill "material.seam_color"
         bounds [ x 0.04  y 0.52  w 0.92  h_px 1.0 ]
         note "One horizontal seam (vs left wall's two) — simpler grid on the right side." ]

  node [ id 13  kind "VectorElement"  name "neon-accent-strip"
         element "rect"
         fill "material.neon_color"
         filter "blur(1.5*z)  color: material.neon_glow_color"
         bounds [ x 0.06  y 0.88  w 0.88  h_norm 0.045 ]
         opacity_formula "min(1, z*2.0) * 0.70"
         note "Cyan neon accent at BOTTOM of panel (vs top on left wall). The asymmetric position creates the visual difference between the two walls without requiring different tile geometry." ]

  node [ id 14  kind "VectorElement"  name "indicator-light"
         element "circle"
         fill "#00ff88"
         cx_norm 0.88  cy_norm 0.22
         r_px 1.2
         opacity_formula "min(1, z*3.0) * 0.6 * (0.8 + 0.2 * sin(world.idleTime * 3.1 + tileIndex))"
         note "Small green indicator light — appears only near viewer. Pulses gently via idle time. Reinforces the machinery/active-system theme." ]

  node [ id 15  kind "VectorElement"  name "rivet-top-left"
         element "circle"  fill "material.rivet_fill"
         cx_norm 0.07  cy_norm 0.14  r_px 1.5 ]

  node [ id 16  kind "VectorElement"  name "rivet-top-right"
         element "circle"  fill "material.rivet_fill"
         cx_norm 0.93  cy_norm 0.14  r_px 1.5 ]

  node [ id 17  kind "VectorElement"  name "rivet-bottom-left"
         element "circle"  fill "material.rivet_fill"
         cx_norm 0.07  cy_norm 0.86  r_px 1.5 ]

  node [ id 18  kind "VectorElement"  name "rivet-bottom-right"
         element "circle"  fill "material.rivet_fill"
         cx_norm 0.93  cy_norm 0.86  r_px 1.5 ]

  # ==========================================================
  # STATIC CONVERGENCE LINES
  # ==========================================================

  node [ id 20  kind "StaticElement"  name "right-wall-convergence-lines"
         element "lines"
         count 5
         from_point "VP (320, 126)"
         to_line "screen right edge x=640, spread across y=[0, 360]"
         stroke "#141828"
         stroke_width 0.5
         opacity 0.7 ]

  # ==========================================================
  # PROJECTION (mirror of wall-left)
  # ==========================================================
  #
  # projectRightWallTile(z, v_center, pw, ph) → {x, y, w, h, opacity}:
  #   xLeft  = 345 + 195*z
  #   yCeil  = 126*(1-z)
  #   wallH  = 360*z
  #   yCenter = yCeil + v_center * wallH
  #   h = wallH * ph
  #   availW = 640 - xLeft
  #   w = availW * pw
  #   x = xLeft
  #   y = yCenter - h/2

  field [ name "fade_formula"  value "min(1, z * 2.0) * 0.85" ]

  operator [
    name "RENDER_RIGHT_WALL"
    signature "world_distance → 8×(x,y,w,h,opacity,sub-elements)"
    authority "render_only"
    motion_source "world.distance"
    note "SVG elements: rwt-0..rwt-7. Each slot: bg + vert-seam + horiz-seam + neon + indicator + 4 rivets."
  ]
]
